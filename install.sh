#!/usr/bin/env bash
# Link or copy yforce skills into a harness skill directory.
# Idempotent. Prefers symlinks; falls back to copies when links fail.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MARKER=".yforce-install"
SCOPE="user"
MODE="link"
ACTION="install"
PROJECT_DIR=""
DO_CLAUDE=0
DO_CODEX=0
DO_GROK=0
DO_AGY=0

usage() {
  cat <<'EOF'
Usage: ./install.sh [harness flags] [--user|--project [DIR]] [--copy] [--uninstall]

Harness flags (at least one, or --all):
  --claude    Claude Code skill dirs
  --codex     Codex / Agent Skills dirs (.agents/skills)
  --grok      Grok Build skill dirs
  --agy       Antigravity skill dirs
  --all       All of the above

Scope:
  --user              User-level install (default)
  --project [DIR]     Project-level install (default: current directory)

Other:
  --copy              Copy instead of symlink
  --uninstall         Remove skills this script installed
  -h, --help          Show this help
EOF
}

die() {
  echo "install.sh: $*" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --claude) DO_CLAUDE=1 ;;
    --codex) DO_CODEX=1 ;;
    --grok) DO_GROK=1 ;;
    --agy) DO_AGY=1 ;;
    --all) DO_CLAUDE=1; DO_CODEX=1; DO_GROK=1; DO_AGY=1 ;;
    --user) SCOPE="user" ;;
    --project)
      SCOPE="project"
      if [[ $# -gt 1 && "$2" != --* ]]; then
        PROJECT_DIR="$2"
        shift
      fi
      ;;
    --copy) MODE="copy" ;;
    --uninstall) ACTION="uninstall" ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

if [[ "$DO_CLAUDE$DO_CODEX$DO_GROK$DO_AGY" == "0000" ]]; then
  usage >&2
  die "choose at least one harness flag or --all"
fi

if [[ "$SCOPE" == "project" ]]; then
  PROJECT_DIR="${PROJECT_DIR:-$(pwd)}"
  PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"
fi

home_dir() {
  if [[ -n "${HOME:-}" ]]; then
    printf '%s\n' "$HOME"
  elif [[ -n "${USERPROFILE:-}" ]]; then
    printf '%s\n' "$USERPROFILE"
  else
    die "HOME or USERPROFILE is not set"
  fi
}

skill_dirs_for() {
  local harness="$1"
  local home
  home="$(home_dir)"
  case "$harness:$SCOPE" in
    claude:user) printf '%s\n' "$home/.claude/skills" ;;
    claude:project) printf '%s\n' "$PROJECT_DIR/.claude/skills" ;;
    codex:user) printf '%s\n' "$home/.agents/skills" ;;
    codex:project) printf '%s\n' "$PROJECT_DIR/.agents/skills" ;;
    grok:user) printf '%s\n' "$home/.grok/skills" ;;
    grok:project) printf '%s\n' "$PROJECT_DIR/.grok/skills" ;;
    agy:user) printf '%s\n' "$home/.gemini/config/skills" ;;
    agy:project) printf '%s\n' "$PROJECT_DIR/.agents/skills" ;;
    *) die "unknown harness/scope: $harness/$SCOPE" ;;
  esac
}

list_skills() {
  local plugin skill
  for plugin in "$ROOT"/plugins/*; do
    [[ -d "$plugin/skills" ]] || continue
    for skill in "$plugin"/skills/*; do
      [[ -f "$skill/SKILL.md" ]] || continue
      printf '%s\n' "$skill"
    done
  done
}

is_ours() {
  local dest="$1"
  local src="$2"
  if [[ -L "$dest" ]]; then
    local target
    target="$(readlink "$dest" || true)"
    [[ "$target" == "$src" ]] && return 0
  fi
  [[ -f "$dest/$MARKER" ]] && grep -qx "$src" "$dest/$MARKER"
}

install_one() {
  local src="$1"
  local dest_root="$2"
  local name dest
  name="$(basename "$src")"
  dest="$dest_root/$name"
  mkdir -p "$dest_root"

  if [[ -e "$dest" || -L "$dest" ]]; then
    if is_ours "$dest" "$src"; then
      echo "ok  $dest"
      return 0
    fi
    die "refusing to overwrite existing $dest (not installed by yforce)"
  fi

  if [[ "$MODE" == "link" ]]; then
    if ln -s "$src" "$dest" 2>/dev/null; then
      echo "link $dest -> $src"
      return 0
    fi
    echo "warn symlink failed for $dest; copying instead" >&2
  fi

  mkdir -p "$dest"
  cp -R "$src"/. "$dest"/
  printf '%s\n' "$src" > "$dest/$MARKER"
  echo "copy $dest"
}

uninstall_one() {
  local src="$1"
  local dest_root="$2"
  local name dest
  name="$(basename "$src")"
  dest="$dest_root/$name"
  if [[ ! -e "$dest" && ! -L "$dest" ]]; then
    echo "skip $dest (absent)"
    return 0
  fi
  if ! is_ours "$dest" "$src"; then
    echo "skip $dest (not installed by yforce)"
    return 0
  fi
  rm -rf "$dest"
  echo "rm   $dest"
}

run_harness() {
  local harness="$1"
  local dest_root skill
  dest_root="$(skill_dirs_for "$harness")"
  echo "== $harness ($SCOPE) -> $dest_root"
  while IFS= read -r skill; do
    if [[ "$ACTION" == "uninstall" ]]; then
      uninstall_one "$skill" "$dest_root"
    else
      install_one "$skill" "$dest_root"
    fi
  done < <(list_skills)
}

[[ "$DO_CLAUDE" -eq 1 ]] && run_harness claude
[[ "$DO_CODEX" -eq 1 ]] && run_harness codex
[[ "$DO_GROK" -eq 1 ]] && run_harness grok
[[ "$DO_AGY" -eq 1 ]] && run_harness agy
