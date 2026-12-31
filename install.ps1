# Link or copy yforce skills into a harness skill directory.
# Idempotent. Prefers junctions/symlinks; falls back to copies.

[CmdletBinding()]
param(
    [switch]$Claude,
    [switch]$Codex,
    [switch]$Grok,
    [switch]$Agy,
    [switch]$All,
    [switch]$User,
    [string]$Project,
    [switch]$Copy,
    [switch]$Uninstall
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Marker = ".yforce-install"

if ($All) { $Claude = $Codex = $Grok = $Agy = $true }
if (-not ($Claude -or $Codex -or $Grok -or $Agy)) {
    throw "Choose -Claude, -Codex, -Grok, -Agy, or -All"
}

$Scope = "user"
$ProjectDir = $null
if ($PSBoundParameters.ContainsKey("Project")) {
    $Scope = "project"
    $ProjectDir = if ($Project) { (Resolve-Path $Project).Path } else { (Get-Location).Path }
} elseif (-not $User) {
    $Scope = "user"
}

function Get-HomeDir {
    if ($HOME) { return $HOME }
    if ($env:USERPROFILE) { return $env:USERPROFILE }
    throw "HOME or USERPROFILE is not set"
}

function Get-SkillRoot([string]$Harness) {
    $homeDir = Get-HomeDir
    switch ("${Harness}:${Scope}") {
        "claude:user" { return Join-Path $homeDir ".claude/skills" }
        "claude:project" { return Join-Path $ProjectDir ".claude/skills" }
        "codex:user" { return Join-Path $homeDir ".agents/skills" }
        "codex:project" { return Join-Path $ProjectDir ".agents/skills" }
        "grok:user" { return Join-Path $homeDir ".grok/skills" }
        "grok:project" { return Join-Path $ProjectDir ".grok/skills" }
        "agy:user" { return Join-Path $homeDir ".gemini/config/skills" }
        "agy:project" { return Join-Path $ProjectDir ".agents/skills" }
        default { throw "Unknown harness/scope $Harness/$Scope" }
    }
}

function Get-Skills {
    Get-ChildItem -Path (Join-Path $Root "plugins") -Directory | ForEach-Object {
        $skills = Join-Path $_.FullName "skills"
        if (Test-Path $skills) {
            Get-ChildItem -Path $skills -Directory | Where-Object {
                Test-Path (Join-Path $_.FullName "SKILL.md")
            }
        }
    }
}

function Test-Ours([string]$Dest, [string]$Src) {
    $item = Get-Item -LiteralPath $Dest -Force -ErrorAction SilentlyContinue
    if (-not $item) { return $false }
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        $target = $item.Target
        if ($target -is [array]) { $target = $target[0] }
        if ($target -and ((Resolve-Path $target -ErrorAction SilentlyContinue).Path -eq (Resolve-Path $Src).Path)) {
            return $true
        }
    }
    $markerPath = Join-Path $Dest $Marker
    if (Test-Path $markerPath) {
        return ((Get-Content -LiteralPath $markerPath -Raw).Trim() -eq $Src)
    }
    return $false
}

function Install-One([string]$Src, [string]$DestRoot) {
    $name = Split-Path $Src -Leaf
    $dest = Join-Path $DestRoot $name
    New-Item -ItemType Directory -Force -Path $DestRoot | Out-Null
    if (Test-Path -LiteralPath $dest) {
        if (Test-Ours $dest $Src) {
            Write-Output "ok  $dest"
            return
        }
        throw "Refusing to overwrite existing $dest (not installed by yforce)"
    }
    if (-not $Copy) {
        try {
            New-Item -ItemType Junction -Path $dest -Target $Src | Out-Null
            Write-Output "link $dest -> $Src"
            return
        } catch {
            Write-Warning "Junction failed for $dest; copying instead"
        }
    }
    Copy-Item -Path $Src -Destination $dest -Recurse -Force
    Set-Content -LiteralPath (Join-Path $dest $Marker) -Value $Src -NoNewline
    Write-Output "copy $dest"
}

function Uninstall-One([string]$Src, [string]$DestRoot) {
    $name = Split-Path $Src -Leaf
    $dest = Join-Path $DestRoot $name
    if (-not (Test-Path -LiteralPath $dest)) {
        Write-Output "skip $dest (absent)"
        return
    }
    if (-not (Test-Ours $dest $Src)) {
        Write-Output "skip $dest (not installed by yforce)"
        return
    }
    Remove-Item -LiteralPath $dest -Recurse -Force
    Write-Output "rm   $dest"
}

function Invoke-Harness([string]$Harness) {
    $destRoot = Get-SkillRoot $Harness
    Write-Output "== $Harness ($Scope) -> $destRoot"
    foreach ($skill in Get-Skills) {
        if ($Uninstall) { Uninstall-One $skill.FullName $destRoot }
        else { Install-One $skill.FullName $destRoot }
    }
}

if ($Claude) { Invoke-Harness "claude" }
if ($Codex) { Invoke-Harness "codex" }
if ($Grok) { Invoke-Harness "grok" }
if ($Agy) { Invoke-Harness "agy" }
