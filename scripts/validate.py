#!/usr/bin/env python3
"""Validate yforce marketplace manifests, plugin manifests, and SKILL.md files."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ERRORS: list[str] = []

SKILL_NAME = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
FRONTMATTER = re.compile(r"\A---\r?\n(.*?)\r?\n---\r?\n", re.DOTALL)


def fail(message: str) -> None:
    ERRORS.append(message)


def load_json(relative: str) -> dict | None:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing required file: {relative}")
        return None
    raw = path.read_text(encoding="utf-8")
    if raw.startswith("\ufeff"):
        fail(f"{relative}: UTF-8 BOM is not allowed")
        return None
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        fail(f"{relative}: invalid JSON ({exc})")
        return None
    if not isinstance(data, dict):
        fail(f"{relative}: root must be an object")
        return None
    return data


def require_string(data: dict, key: str, label: str) -> str | None:
    value = data.get(key)
    if not isinstance(value, str) or not value.strip():
        fail(f"{label}: missing non-empty string `{key}`")
        return None
    return value


def resolve_plugin_dir(source: object, label: str) -> Path | None:
    path_value: str | None = None
    if isinstance(source, str):
        path_value = source
    elif isinstance(source, dict):
        if source.get("source") == "local" and isinstance(source.get("path"), str):
            path_value = source["path"]
        elif source.get("type") == "local" and isinstance(source.get("path"), str):
            path_value = source["path"]
    if not path_value or not path_value.startswith("./"):
        fail(f"{label}: source must be a ./ relative path")
        return None
    if ".." in Path(path_value).parts:
        fail(f"{label}: source must not contain '..'")
        return None
    resolved = (ROOT / path_value).resolve()
    if not resolved.is_dir():
        fail(f"{label}: plugin directory does not exist ({path_value})")
        return None
    return resolved


def parse_frontmatter(path: Path) -> dict[str, str] | None:
    text = path.read_text(encoding="utf-8")
    match = FRONTMATTER.match(text)
    if not match:
        fail(f"{path.relative_to(ROOT)}: missing YAML frontmatter")
        return None
    fields: dict[str, str] = {}
    for line in match.group(1).splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if ":" not in line:
            fail(f"{path.relative_to(ROOT)}: invalid frontmatter line: {line}")
            continue
        key, value = line.split(":", 1)
        fields[key.strip()] = value.strip().strip("\"'")
    return fields


def validate_skill(skill_dir: Path) -> None:
    skill_file = skill_dir / "SKILL.md"
    rel = skill_file.relative_to(ROOT)
    if not skill_file.is_file():
        fail(f"{skill_dir.relative_to(ROOT)}: missing SKILL.md")
        return
    fields = parse_frontmatter(skill_file)
    if fields is None:
        return
    name = fields.get("name", "")
    description = fields.get("description", "")
    if not name:
        fail(f"{rel}: frontmatter missing `name`")
    elif not SKILL_NAME.fullmatch(name):
        fail(f"{rel}: `name` must be lowercase kebab-case")
    elif name != skill_dir.name:
        fail(f"{rel}: `name` must match directory `{skill_dir.name}`")
    if not description:
        fail(f"{rel}: frontmatter missing `description`")
    elif len(description) > 1024:
        fail(f"{rel}: `description` exceeds 1024 characters")


def validate_plugin(plugin_dir: Path, expected_name: str) -> None:
    rel = plugin_dir.relative_to(ROOT)
    manifests = {
        "claude": plugin_dir / ".claude-plugin" / "plugin.json",
        "codex": plugin_dir / ".codex-plugin" / "plugin.json",
        "agy": plugin_dir / ".antigravity-plugin" / "plugin.json",
        "grok": plugin_dir / ".grok-plugin" / "plugin.json",
    }
    for kind, path in manifests.items():
        if not path.is_file():
            fail(f"{rel}: missing {path.relative_to(plugin_dir)}")
            continue
        data = load_json(str(path.relative_to(ROOT)))
        if data is None:
            continue
        name = require_string(data, "name", str(path.relative_to(ROOT)))
        require_string(data, "description", str(path.relative_to(ROOT)))
        if name and name != expected_name:
            fail(f"{path.relative_to(ROOT)}: name `{name}` != marketplace name `{expected_name}`")
        if kind == "codex":
            skills = data.get("skills")
            if skills != "./skills/":
                fail(f"{path.relative_to(ROOT)}: `skills` must be `./skills/`")
        if kind == "agy":
            require_string(data, "displayName", str(path.relative_to(ROOT)))
            require_string(data, "version", str(path.relative_to(ROOT)))

    skills_root = plugin_dir / "skills"
    if not skills_root.is_dir():
        fail(f"{rel}: missing skills/")
        return
    skill_dirs = sorted(p for p in skills_root.iterdir() if p.is_dir())
    if not skill_dirs:
        fail(f"{rel}: skills/ has no skill directories")
    for skill_dir in skill_dirs:
        validate_skill(skill_dir)


def validate_marketplace(relative: str, source_key: str = "source") -> list[tuple[str, Path]]:
    data = load_json(relative)
    found: list[tuple[str, Path]] = []
    if data is None:
        return found
    require_string(data, "name", relative)
    plugins = data.get("plugins")
    if not isinstance(plugins, list) or not plugins:
        fail(f"{relative}: `plugins` must be a non-empty array")
        return found
    if relative.startswith(".claude-plugin/"):
        owner = data.get("owner")
        if not isinstance(owner, dict) or not isinstance(owner.get("name"), str):
            fail(f"{relative}: missing owner.name")
    for index, entry in enumerate(plugins):
        label = f"{relative} plugins[{index}]"
        if not isinstance(entry, dict):
            fail(f"{label}: must be an object")
            continue
        name = require_string(entry, "name", label)
        plugin_dir = resolve_plugin_dir(entry.get(source_key), f"{label}.source")
        if name and plugin_dir:
            found.append((name, plugin_dir))
    return found


def main() -> int:
    claude = validate_marketplace(".claude-plugin/marketplace.json")
    codex = validate_marketplace(".agents/plugins/marketplace.json")
    grok = validate_marketplace(".grok-plugin/marketplace.json")

    names = {name for name, _ in claude}
    for label, entries in (("Codex", codex), ("Grok", grok)):
        other = {name for name, _ in entries}
        if names and other and names != other:
            fail(f"{label} marketplace plugin names {sorted(other)} != Claude names {sorted(names)}")

    seen: set[Path] = set()
    for name, plugin_dir in claude:
        if plugin_dir in seen:
            continue
        seen.add(plugin_dir)
        validate_plugin(plugin_dir, name)

    plugins_root = ROOT / "plugins"
    if plugins_root.is_dir():
        for plugin_dir in sorted(p for p in plugins_root.iterdir() if p.is_dir()):
            if plugin_dir not in seen:
                fail(f"plugins/{plugin_dir.name}: not listed in .claude-plugin/marketplace.json")

    if ERRORS:
        print(f"Validation failed ({len(ERRORS)} issue{'s' if len(ERRORS) != 1 else ''}):", file=sys.stderr)
        for error in ERRORS:
            print(f"- {error}", file=sys.stderr)
        return 1

    print(
        "Validation passed "
        f"({len(claude)} plugin(s), Claude/Codex/Grok marketplaces, plugin manifests, SKILL.md frontmatter)."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
