# yforce

Personal collection of skills and plugins that are useful for development. Each skill is a single `SKILL.md` tree under `plugins/<plugin>/skills/<skill>/`. Harness-specific manifests point at that tree; the skill text is not copied per tool.

## Catalog

| Plugin | Skill | Description | Source |
| --- | --- | --- | --- |
| `verification-loop` | `verification-loop` | Audit and tighten a repo's verification loop for coding agents: lean tests, fast checks, and robust coverage. | Ben Holmes (Warp), [It's time to fix your agent's verification loop](https://x.com/BHolmesDev/status/2138010573598032078) |

Add a row here when a new plugin or skill lands.

## Layout

```
.claude-plugin/marketplace.json     Claude Code marketplace
.agents/plugins/marketplace.json    Codex marketplace
.grok-plugin/marketplace.json       Grok Build marketplace
plugins/<name>/
  .claude-plugin/plugin.json
  .codex-plugin/plugin.json
  .antigravity-plugin/plugin.json
  .grok-plugin/plugin.json
  skills/<skill>/SKILL.md           single source of truth
install.sh / install.ps1            skill-directory installer
scripts/validate.py                 manifest and frontmatter check
```

## Supported harnesses

### Claude Code

Confirmed from [Claude Code plugin marketplaces](https://code.claude.com/docs/en/plugin-marketplaces) and [skills](https://code.claude.com/docs/en/skills).

Marketplace install:

```
/plugin marketplace add CLYEH/yforce
/plugin install verification-loop@yforce
```

Skill directories if you install without the plugin:

- User: `~/.claude/skills/<skill>/SKILL.md`
- Project: `.claude/skills/<skill>/SKILL.md`

```
./install.sh --claude --user
./install.sh --claude --project
```

### OpenAI Codex CLI

Confirmed from [Codex skills](https://developers.openai.com/codex/skills) and [build plugins](https://developers.openai.com/codex/plugins/build). Codex also accepts a legacy `.claude-plugin/marketplace.json`.

Marketplace install:

```
codex plugin marketplace add CLYEH/yforce
codex plugin add verification-loop@yforce
```

Restart Codex after install. Mention a skill with `$verification-loop` or `/skills`.

Skill directories:

- User: `~/.agents/skills/<skill>/SKILL.md`
- Project: `.agents/skills/<skill>/SKILL.md` (also parent folders up to the repo root)
- Admin: `/etc/codex/skills`

```
./install.sh --codex --user
./install.sh --codex --project
```

Codex supports symlinked skill folders.

### Grok (Grok Build / Grok CLI)

Grok CLI was renamed Grok Build. Docs below are for the `grok` CLI / Grok Build TUI: [skills](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/08-skills.md), [plugins](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/09-plugins.md), [SpaceXSI skills/plugins](https://docs.grok.com/build/features/skills-plugins-marketplaces).

Marketplace install:

```
grok plugin marketplace add CLYEH/yforce
grok plugin install verification-loop --trust
```

Grok reads `.grok-plugin/marketplace.json` and also accepts the `.claude-plugin/` equivalent. Plugins stay off until enabled; `--trust` is required for skills from a marketplace install.

Skill directories:

- User: `~/.grok/skills/<skill>/SKILL.md`
- Project: `.grok/skills/<skill>/SKILL.md` (also walked up to the repo root)
- Also scanned: `.agents/skills/`, and Claude/Cursor skill dirs unless compat is disabled
- Agents Window: `.agents/skills/` and `~/.agents/skills/`

```
./install.sh --grok --user
./install.sh --grok --project
```

Unconfirmed: whether a separately branded "Grok CLI" binary, if still shipped under that name, uses a different command than `grok`. An unaffiliated npm package also calls itself grok-cli; that is a different tool.

### Antigravity (`agy`)

Based only on Google's official docs: [skills](https://antigravity.google/docs/skills/), [customization discovery](https://antigravity.google/docs/customization-discovery/), [plugins](https://antigravity.google/docs/plugins/), [build plugins](https://antigravity.google/docs/build-plugins/), [rules](https://antigravity.google/docs/rules/), [marketplace](https://antigravity.google/docs/marketplace/). `agy-harnessless` is a Claude/Codex plugin that calls `agy`; it is not the reference for how `agy` itself loads skills.

Skill directories:

- Project: `<workspace>/.agents/skills/<skill>/SKILL.md` (parents up to the repo root; legacy `.agent/skills/`)
- User, App + CLI + IDE: `~/.gemini/config/skills/<skill>/SKILL.md`
- User, cross-tool: `~/.agents/skills/<skill>/SKILL.md`
- CLI only: `~/.gemini/antigravity-cli/skills/` and `~/.gemini/skills/`
- Extra folders: `.agents/skills.json` or `~/.gemini/config/skills.json`

`install.sh --agy` uses `~/.gemini/config/skills` for user scope (works in the App, CLI, and IDE) and `.agents/skills` for project scope.

```
./install.sh --agy --user
./install.sh --agy --project
```

After a live CLI session, run `/skills reload`.

Plugin install, confirmed for a **plugin directory**:

```
agy plugin validate ./plugins/verification-loop
agy plugin install ./plugins/verification-loop
```

That directory ships `.antigravity-plugin/plugin.json` and `skills/verification-loop/`. You can also place the plugin folder in `~/.gemini/config/plugins/` (user) or `.agents/plugins/` (workspace).

Rules / `AGENTS.md`: workspace `AGENTS.md` or `GEMINI.md`, `.agents/AGENTS.md`, and `.agents/rules/*.md`. Global files include `~/.gemini/AGENTS.md` and `~/.gemini/config/AGENTS.md`. yforce does not install rules; skills stay in `SKILL.md`.

Unconfirmed:

- `agy plugin install https://github.com/CLYEH/yforce` — official docs say a GitHub URL installs a plugin, and a plugin root needs `plugin.json` or `.antigravity-plugin/plugin.json`. yforce is a multi-plugin marketplace; the repo root is not a plugin. Whether `agy` walks `plugins/` is not documented.
- GitHub subdirectory URLs for one plugin inside this marketplace.
- Third-party marketplace catalogs. Documented `@marketplace` installs are `antigravity-plugins-official` and `antigravity-plugins-partners` only.

Until those are confirmed, use `install.sh --agy` or `agy plugin install` on a cloned `plugins/<name>` directory.

## Install script

```
./install.sh --all --user
./install.sh --claude --codex --project /path/to/repo
./install.sh --all --user --uninstall
```

Windows:

```
pwsh -File install.ps1 -All -User
```

The script links each `plugins/*/skills/*` directory into the harness path. If the link fails, it copies and writes a `.yforce-install` marker. Re-running is safe. It will not overwrite a skill directory it did not install.

`--codex --project` and `--agy --project` both target `.agents/skills`. Installing both is still idempotent.

## Validate

```
python3 scripts/validate.py
```

CI runs the same check on push and pull request. It verifies the Claude, Codex, and Grok marketplace files, each plugin's Claude/Codex/Antigravity/Grok manifests, and every `SKILL.md` `name` and `description`.

## Add a plugin

1. Create `plugins/<name>/` with the four plugin manifests and `skills/<skill>/SKILL.md`.
2. List the plugin in the three marketplace files.
3. Add a catalog row above.
4. Run `python3 scripts/validate.py`.
