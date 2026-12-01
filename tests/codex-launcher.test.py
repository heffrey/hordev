#!/usr/bin/env python3
"""Launch behavior without invoking a model or changing user configuration."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import tomllib
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("launcher", ROOT / "scripts/launch-codex.py")
launcher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(launcher)


class Executed(BaseException):
    pass


class LauncherTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="hordev launch ")
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name).resolve()
        self.home = self.base / "personal"
        self.project = self.base / "project"
        self.project.mkdir()
        (self.project / ".git").mkdir()
        self.env = patch.dict(os.environ, {"HORDEV_DIR": str(ROOT)}, clear=True)
        self.env.start()
        self.addCleanup(self.env.stop)
        self.patches = [patch.object(launcher.Path, "home", return_value=self.home),
                        patch.object(launcher.Path, "cwd", return_value=self.project),
                        patch.object(launcher.shutil, "which", return_value="/codex"),
                        patch.object(launcher.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, json.dumps({"installed": [{"pluginId": launcher.PLUGIN}]}), "")),
                        patch.object(launcher.os, "execv", side_effect=Executed)]
        self.mocks = [p.start() for p in self.patches]
        for p in self.patches:
            self.addCleanup(p.stop)

    def write(self, path, content):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)

    def launch(self, args):
        with self.assertRaises(Executed):
            launcher.main(args)
        argv = self.mocks[-1].call_args.args[1]
        config = {}
        for i, arg in enumerate(argv[:-1]):
            if arg == "-c":
                parsed = tomllib.loads(argv[i + 1])
                self.merge(config, parsed)
        return argv, config

    def merge(self, dest, new):
        for k, v in new.items():
            if isinstance(v, dict):
                self.merge(dest.setdefault(k, {}), v)
            else:
                dest[k] = v

    def test_isolation_and_forwarding(self):
        self.write(self.home / ".codex/config.toml", '[plugins."browser@local"]\nenabled=true\n')
        self.write(self.home / ".agents/skills/personal/SKILL.md", 'personal')
        self.write(self.project / ".agents/skills/project/SKILL.md", 'project')
        args = ["exec", "--", "a prompt with spaces and $(literal)"]
        argv, config = self.launch(args)
        self.assertEqual(argv[-len(args):], args)
        self.assertFalse(config["plugins"]["browser@local"]["enabled"])
        self.assertTrue(config["plugins"][launcher.PLUGIN]["enabled"])
        rules = config["skills"]["config"]
        self.assertEqual(rules, [{"path": str(self.home / ".agents/skills/personal/SKILL.md"), "enabled": False}])
        self.assertFalse(config["skills"]["bundled"]["enabled"])
        self.assertNotIn("approval_policy", config)
        self.assertNotIn("sandbox_mode", config)
        self.assertEqual(os.environ["HORDEV_HOME"], str(self.home / ".codex/hordev"))
        self.assertEqual(os.environ["HORDEV_RUNTIME"], "codex")
        self.assertEqual(os.environ["HORDEV_VOLUME_MODEL"], "gpt-6-luna")
        self.assertNotIn("CODEX_HOME", os.environ)

    def test_keep_user_settings_and_overrides(self):
        os.environ.update(HORDEV_CODEX_KEEP_USER_SKILLS="1", HORDEV_MODEL="chosen-model", HORDEV_EFFORT="high", HORDEV_VOLUME_MODEL="chosen-worker")
        argv, config = self.launch(["resume", "--last"])
        self.assertNotIn("skills", config)
        self.assertNotIn("_default", config["plugins"])
        self.assertEqual(config["agents"]["default_subagent_model"], "chosen-worker")
        self.assertEqual(config["model_reasoning_effort"], "high")
        self.assertEqual(argv[argv.index("--model") + 1], "chosen-model")

    def test_cd_reads_destination_config(self):
        dest = self.base / 'destination with spaces'
        (dest / ".git").mkdir(parents=True)
        self.write(dest / '.codex/config.toml', '[plugins."other@local"]\nenabled=true\n')
        argv, config = self.launch(["--cd", str(dest), "resume", "--last"])
        self.assertFalse(config["plugins"]["other@local"]["enabled"])
        self.assertEqual(argv[-4:], ["--cd", str(dest), "resume", "--last"])

    def test_missing_install_fails_before_launch(self):
        self.mocks[-2].return_value.stdout = '{"installed":[]}'
        with self.assertRaisesRegex(RuntimeError, "--install once"):
            launcher.main([])
        self.mocks[-1].assert_not_called()

    def test_install_is_explicit_native_action(self):
        argv, config = self.launch(["--install"])
        self.assertEqual(argv[-3:], ["plugin", "add", launcher.PLUGIN])
        self.mocks[-2].assert_not_called()
        self.assertNotIn("skills", config)

    def test_linked_worktree_config_falls_back_to_main(self):
        linked = self.base / "linked"
        gitdir = self.project / ".git/worktrees/linked"
        gitdir.mkdir(parents=True)
        linked.mkdir()
        (linked / ".git").write_text(f"gitdir: {gitdir}\n")
        (gitdir / "commondir").write_text("../..\n")
        self.write(self.project / '.codex/config.toml', '[plugins."main@local"]\nenabled=true\n')
        _, config = self.launch(["-C" + str(linked)])
        self.assertFalse(config["plugins"]["main@local"]["enabled"])

    def test_invalid_config_reports_file(self):
        self.write(self.home / ".codex/config.toml", '[')
        with self.assertRaisesRegex(RuntimeError, "cannot read Codex configuration"):
            launcher.main([])

    def test_symlinked_user_skill_is_disabled_without_disabling_project_target(self):
        shared = self.base / "shared-skill"
        self.write(shared / "SKILL.md", "shared")
        personal = self.home / ".agents/skills/shared"
        project = self.project / ".agents/skills/shared"
        personal.parent.mkdir(parents=True)
        project.parent.mkdir(parents=True)
        personal.symlink_to(shared, target_is_directory=True)
        project.symlink_to(shared, target_is_directory=True)
        _, config = self.launch([])
        self.assertEqual(config["skills"]["config"],
                         [{"path": str(personal / "SKILL.md"), "enabled": False}])

    def test_timeout_propagates_before_launch(self):
        self.mocks[-2].side_effect = subprocess.TimeoutExpired("codex", 30)
        with self.assertRaises(subprocess.TimeoutExpired):
            launcher.main([])
        self.mocks[-1].assert_not_called()

    def test_missing_cli_has_actionable_error(self):
        self.mocks[-3].return_value = None
        with self.assertRaisesRegex(RuntimeError, "codex is not on PATH"):
            launcher.main([])

    def test_paths_with_quotes_and_backslashes_produce_valid_toml(self):
        self.write(self.home / '.agents/skills/🧪a"b\\c/SKILL.md', 'x')
        _, config = self.launch([])
        self.assertIn('🧪a"b\\c', config['skills']['config'][0]['path'])


if __name__ == "__main__":
    unittest.main()
