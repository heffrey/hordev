#!/usr/bin/env python3
"""Launch Codex with Hordev and project skills, using the user's normal login."""
from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

try:
    import tomllib
except ImportError:
    sys.exit("hordev-codex requires Python 3.11 or newer (for tomllib)")

PLUGIN = "hordev@hordev-local"


def setting(name: str, value: object) -> list[str]:
    # JSON strings and arrays of strings/bools are also valid inline TOML.
    if isinstance(value, list):
        encoded = "[" + ",".join(
            "{" + ",".join(f"{k}={json.dumps(v, ensure_ascii=False)}" for k, v in entry.items()) + "}"
            for entry in value
        ) + "]"
    else:
        encoded = json.dumps(value, ensure_ascii=False)
    return ["-c", f"{name}={encoded}"]


def read_config(path: Path) -> dict:
    if not path.is_file():
        return {}
    try:
        return tomllib.loads(path.read_text())
    except (OSError, tomllib.TOMLDecodeError) as error:
        raise RuntimeError(f"cannot read Codex configuration {path}: {error}") from error


def project_configs(cwd: Path) -> list[Path]:
    # Match repository ancestors without looking at unrelated parent projects.
    ancestors = [cwd, *cwd.parents]
    root = next((p for p in ancestors if (p / ".git").exists()), cwd)
    paths = []
    for folder in ancestors:
        paths.append(folder / ".codex" / "config.toml")
        if folder == root:
            break
    main_root = None
    gitfile = root / ".git"
    if gitfile.is_file():
        line = gitfile.read_text().strip()
        if line.startswith("gitdir: "):
            gitdir = (root / line[8:]).resolve()
            commondir_file = gitdir / "commondir"
            if commondir_file.is_file():
                common = (gitdir / commondir_file.read_text().strip()).resolve()
                if common.name == ".git":
                    main_root = common.parent
    # Linked worktrees use the main checkout's corresponding layer as fallback.
    return [p if p.is_file() or main_root is None else
            main_root / p.relative_to(root) for p in reversed(paths)]


def target_cwd(args: list[str]) -> Path:
    cwd = Path.cwd()
    i = 0
    while i < len(args):
        arg = args[i]
        if arg == "--":
            break
        if arg in ("-C", "--cd") and i + 1 < len(args):
            i += 1
            cwd = Path(args[i]).expanduser()
        elif arg.startswith("--cd="):
            cwd = Path(arg[5:]).expanduser()
        elif arg.startswith("-C") and len(arg) > 2:
            cwd = Path(arg[2:]).expanduser()
        i += 1
    return cwd.resolve()


def skill_files(root: Path) -> list[Path]:
    found = []
    seen = set()
    for folder, dirs, files in os.walk(root, followlinks=True):
        try:
            key = (os.stat(folder).st_dev, os.stat(folder).st_ino)
        except OSError:
            dirs[:] = []
            continue
        if key in seen:
            dirs[:] = []
            continue
        seen.add(key)
        dirs[:] = [d for d in dirs if d != ".git"]
        if "SKILL.md" in files:
            found.append(Path(folder) / "SKILL.md")
    return sorted(found)


def main(args: list[str]) -> int:
    codex = shutil.which("codex")
    if not codex:
        raise RuntimeError("codex is not on PATH; install the Codex CLI first")
    default_root = Path(__file__).resolve().parents[1]
    root = Path(os.environ.get("HORDEV_DIR", str(default_root))).expanduser().resolve()
    manifest = root / ".codex-plugin" / "plugin.json"
    marketplace = root / ".agents" / "plugins" / "marketplace.json"
    if not manifest.is_file() or not marketplace.is_file():
        raise RuntimeError(f"Codex Hordev package not found at {root}; set HORDEV_DIR to its checkout")

    options = setting("marketplaces.hordev-local.source_type", "local")
    options += setting("marketplaces.hordev-local.source", str(root))
    options += setting(f'plugins."{PLUGIN}".enabled', True)
    codex_home = Path(os.environ.get("CODEX_HOME", str(Path.home() / ".codex"))).expanduser()
    os.environ["HORDEV_RUNTIME"] = "codex"
    os.environ.setdefault("HORDEV_HOME", str(codex_home / "hordev"))
    os.environ.setdefault("HORDEV_VOLUME_MODEL", "gpt-6-luna")
    if args == ["--install"]:
        # Explicit setup changes Codex's plugin registry/cache, never auth or permissions.
        os.execv(codex, [codex, *options, "plugin", "add", PLUGIN])
    if args and args[0] == "--install":
        raise RuntimeError("run --install separately, then launch again with your Codex arguments")

    # Catalog inspection is local-only: do not ask every remote marketplace.
    result = subprocess.run(
        [codex, *options, "plugin", "list", "--marketplace", "hordev-local", "--json"],
        text=True, capture_output=True, check=False, timeout=30,
    )
    if result.returncode:
        raise RuntimeError("cannot inspect Hordev's installed plugin: " + result.stderr.strip())
    try:
        catalog = json.loads(result.stdout)
    except json.JSONDecodeError as error:
        raise RuntimeError("codex plugin list returned invalid JSON; update the Codex CLI") from error
    if not any(p.get("pluginId") == PLUGIN for p in catalog.get("installed", [])):
        raise RuntimeError("Hordev is not installed for Codex. Run this launcher with --install once, then launch again. Review its hooks with /hooks inside Codex.")

    if os.environ.get("HORDEV_CODEX_KEEP_USER_SKILLS") != "1":
        configs = [read_config(codex_home / "config.toml")]
        configs += [read_config(p) for p in project_configs(target_cwd(args))]
        project_root = target_cwd(args)
        project_skills = set()
        for folder in [project_root, *project_root.parents]:
            project_skills.update(p.resolve() for p in skill_files(folder / ".agents" / "skills"))
            if (folder / ".git").exists():
                break
        plugin_names = set()
        rules = []
        for config in configs:
            plugin_names.update(config.get("plugins", {}))
            if "config" in config.get("skills", {}):
                rules = config["skills"]["config"]
        rules = list(rules)
        for skills_root in (Path.home() / ".agents" / "skills", codex_home / "skills"):
            for path in skill_files(skills_root):
                rules.append({"path": str(path.absolute()), "enabled": False})
                # Symlinked skills may be represented by their canonical paths.
                if (path.resolve() != path.absolute()
                        and path.resolve() not in project_skills
                        and not path.resolve().is_relative_to(root / "skills")):
                    rules.append({"path": str(path.resolve()), "enabled": False})
        options += setting("skills.config", rules)
        options += setting("skills.bundled.enabled", False)
        options += setting("plugins._default.enabled", False)
        for name in sorted(plugin_names - {PLUGIN, "_default"}):
            options += setting(f"plugins.{json.dumps(name, ensure_ascii=False)}.enabled", False)
        options += setting(f'plugins."{PLUGIN}".enabled', True)

    if os.environ.get("HORDEV_MODEL"):
        options += ["--model", os.environ["HORDEV_MODEL"]]
    if os.environ.get("HORDEV_EFFORT"):
        options += setting("model_reasoning_effort", os.environ["HORDEV_EFFORT"])
    options += setting("agents.default_subagent_model", os.environ.get("HORDEV_VOLUME_MODEL", "gpt-6-luna"))
    # Hook trust, approval policy, sandbox, normal settings and authentication stay native.
    os.execv(codex, [codex, *options, *args])
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except subprocess.TimeoutExpired:
        sys.exit("hordev-codex: local plugin inspection timed out after 30 seconds; retry codex plugin list --marketplace hordev-local --json")
    except (OSError, RuntimeError) as error:
        sys.exit(f"hordev-codex: {error}")
