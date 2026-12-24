#!/usr/bin/env python3
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import tomllib
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import umbriel_shortcut_runtime as runtime


def row(**overrides):
    base = {
        "id": "shell.launcher",
        "label": "Lançador",
        "category": "Hydra",
        "chord": "Mod+Space",
        "type": "hydra",
        "action": "launcher toggle",
        "enabled": True,
        "source": "original",
        "custom": False,
        "favorite": False,
        "repeat": False,
        "release": "",
        "submap": "",
        "allow_when_locked": False,
        "allow_when_inhibited": False,
        "cooldown_ms": 0,
        "compact": False,
    }
    base.update(overrides)
    return base


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.base = self.root / "config"
        self.base.mkdir()
        self.master = self.base / "config.toml"
        self.required = self.base / "required.toml"
        self.child = self.base / "nested" / "child.toml"
        self.optional = self.base / "optional.toml"
        self.child.parent.mkdir()

    def tearDown(self):
        self.temp.cleanup()

    def sources(self):
        self.master_text = (
            'title = "Hydra"\n'
            'when = 2024-01-02T03:04:05+00:00\n'
            'ratio = 1.5\n'
            'tags = ["a", "b"]\n'
            '\n[general]\n'
            'autostart = ["qs -c hydra-shell -d"]\n'
            '\n[[scratchpad]]\n'
            'name = "hydra-default"\n'
            '\n[include]\n'
            'files = ["required.toml"]\n'
            '\n[include.optional]\n'
            'files = ["optional.toml", "missing.toml"]\n'
            '\n[keybinds]\n'
            '"Mod+Space" = "spawn old"\n'
        )
        self.required_text = (
            '[include]\n'
            'files = ["nested/child.toml"]\n'
            '\n[required]\n'
            'keep = "yes"\n'
        )
        self.child_text = (
            '[keybinds]\n'
            '"Mod+X" = "spawn old-child"\n'
            '\n[child]\n'
            'keep = true\n'
            '\n[[scratchpad]]\n'
            'name = "child-pad"\n'
        )
        self.optional_text = '[optional]\nkeep = "opt"\n'
        texts = {
            self.master.resolve(): self.master_text,
            self.required.resolve(): self.required_text,
            self.child.resolve(): self.child_text,
            self.optional.resolve(): self.optional_text,
        }
        return texts

    def test_build_strips_old_binds_and_preserves_domains(self):
        sources = self.sources()
        for path, text in sources.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
        rows = [
            row(),
            row(
                id="app.terminal", label="Terminal", category="Aplicativos",
                chord="Mod+Return", type="command", action="kitty",
                source="custom", custom=True, repeat=True, compact=True,
            ),
            row(
                id="window.close", label="Fechar janela", category="Janelas",
                chord="Mod+Q", type="umbriel", action="window-close",
                release="window-toggle-floating", submap="resize", cooldown_ms=150,
            ),
            row(
                id="disabled.app", label="Desativado", chord="", type="command",
                action="true", enabled=False,
            ),
        ]
        dest = self.root / "candidate"
        candidate = runtime.build(self.master, sources, rows, dest)
        self.assertTrue(candidate.is_absolute())
        self.assertEqual(candidate, dest.resolve() / "config.toml")
        master = tomllib.loads(candidate.read_text())
        self.assertNotIn("keybinds", master)
        self.assertEqual(master["general"]["autostart"], ["qs -c hydra-shell -d"])
        self.assertEqual(master["scratchpad"], [{"name": "hydra-default"}])
        self.assertEqual(master["title"], "Hydra")
        self.assertEqual(master["ratio"], 1.5)
        self.assertEqual(master["tags"], ["a", "b"])
        generated = dest.resolve() / "hydra" / "shortcut-studio.toml"
        self.assertEqual(master["include"]["files"], [str(dest.resolve() / "required.toml"), str(generated)])
        self.assertEqual(
            master["include"]["optional"]["files"],
            [str(self.optional.resolve()), str((self.base / "missing.toml").resolve())],
        )
        required = tomllib.loads((dest.resolve() / "required.toml").read_text())
        self.assertNotIn("keybinds", required)
        self.assertEqual(required["required"], {"keep": "yes"})
        self.assertEqual(required["include"]["files"], [str(dest.resolve() / "nested" / "child.toml")])
        child = tomllib.loads((dest.resolve() / "nested" / "child.toml").read_text())
        self.assertNotIn("keybinds", child)
        self.assertEqual(child["child"], {"keep": True})
        self.assertEqual(child["scratchpad"], [{"name": "child-pad"}])
        self.assertFalse((dest / "optional.toml").exists())
        binds = tomllib.loads(generated.read_text())["keybinds"]
        self.assertEqual(binds["Mod+Space"], {
            "action": "spawn qs -c hydra-shell ipc call launcher toggle",
            "repeat": False,
        })
        self.assertEqual(binds["Mod+Return"], "spawn kitty")
        self.assertEqual(binds["submap[resize],Mod+Q"], {
            "action": "window-close", "release": "window-toggle-floating",
            "repeat": False, "cooldown_ms": 150, "submap": "resize",
        })
        self.assertNotIn("", binds)
        self.assertEqual(self.master.read_text(), self.master_text)
        self.assertEqual(self.child.read_text(), self.child_text)

    def test_missing_required_include_rejected(self):
        sources = self.sources()
        del sources[self.required.resolve()]
        with self.assertRaises(ValueError):
            runtime.build(self.master, sources, [row()], self.root / "candidate")

    def test_touched_include_outside_config_dir_rejected(self):
        outside = self.root / "outside.toml"
        sources = self.sources()
        sources[outside.resolve()] = '[keybinds]\n"Mod+Z" = "spawn z"\n'
        sources[self.master.resolve()] = (
            '[include]\nfiles = ["../outside.toml"]\n'
        )
        with self.assertRaises(ValueError):
            runtime.build(self.master, sources, [row()], self.root / "candidate")

    def test_symlink_destination_rejected(self):
        sources = self.sources()
        real = self.root / "real"
        real.mkdir()
        dest = self.root / "link"
        os.symlink(real, dest)
        with self.assertRaises(ValueError):
            runtime.build(self.master, sources, [row()], dest)

    def test_cycle_rejected(self):
        sources = self.sources()
        sources[self.required.resolve()] = '[include]\nfiles = ["../config.toml"]\n'
        sources[self.master.resolve()] = '[include]\nfiles = ["required.toml"]\n'
        with self.assertRaises(ValueError):
            runtime.build(self.master, sources, [row()], self.root / "candidate")

    def test_missing_master_with_empty_sources_uses_memory_base(self):
        fresh = self.root / "fresh" / "config.toml"
        dest = self.root / "candidate"
        candidate = runtime.build(fresh, {}, [row()], dest)
        self.assertFalse(fresh.exists())
        master = tomllib.loads(candidate.read_text())
        self.assertEqual(master["include"]["files"], [str(dest.resolve() / "hydra" / "shortcut-studio.toml")])

    def test_destination_equal_master_parent_rejected(self):
        with self.assertRaises(ValueError):
            runtime.build(self.master, self.sources(), [row()], self.base)

    def test_hardlink_candidate_collision_rejected(self):
        sources = self.sources()
        for path, text in sources.items():
            path.write_text(text, encoding="utf-8")
        dest = self.root / "candidate"
        dest.mkdir()
        os.link(self.master, dest / "config.toml")
        with self.assertRaises(ValueError):
            runtime.build(self.master, sources, [row()], dest)


class ValidateRowsTests(unittest.TestCase):
    def test_accepts_catalogue_style_rows(self):
        runtime.validate_rows([
            row(),
            row(
                id="media.volume_up", label="Volume", category="Mídia",
                chord="XF86AudioRaiseVolume", type="hydra", action="volume increase",
                allow_when_locked=True, repeat=True,
            ),
            row(
                id="disabled", label="Off", chord="", type="command",
                action="kitty", enabled=False,
            ),
        ])

    def test_rejects_conflicts_but_allows_distinct_submap(self):
        with self.assertRaises(ValueError):
            runtime.validate_rows([row(), row(id="other", chord="Mod+Space")])
        runtime.validate_rows([
            row(),
            row(id="other", chord="Mod+Space", submap="resize"),
        ])

    def test_rejects_invalid_fields_and_actions(self):
        cases = [
            row(type="hydra", action="launcher explode"),
            row(type="umbriel", action="Bad Action"),
            row(type="command", action="echo\nrm"),
            row(type="unknown", action="x"),
            row(chord="Mod+NotAKey"),
            row(chord=""),
            row(enabled="yes"),
            row(cooldown_ms=-1),
            row(cooldown_ms=True),
            row(extra_field=1),
            row(review="yes"),
            row(review=True),
            row(compact=True, repeat=False),
            row(release="!invalid", chord="Mod+Space"),
            row(allow_when_inhibited="no"),
        ]
        for case in cases:
            with self.subTest(case=case):
                with self.assertRaises(ValueError):
                    runtime.validate_rows([case])

    def test_disabled_review_allowed(self):
        runtime.validate_rows([row(review=True, enabled=False, chord="", action="kitty", type="command")])

    def test_unsafe_locked_actions(self):
        with self.assertRaises(ValueError):
            runtime.validate_rows([row(
                id="cmd", type="command", action="kitty", allow_when_locked=True,
            )])
        with self.assertRaises(ValueError):
            runtime.validate_rows([row(allow_when_locked=True)])
        runtime.validate_rows([
            row(
                id="media", chord="XF86AudioMute", type="hydra",
                action="volume muteOutput", allow_when_locked=True,
            ),
            row(
                id="lock", chord="Mod+Alt+L", type="hydra",
                action="lockScreen lock", allow_when_locked=True,
            ),
        ])

    def test_duplicate_id_rejected(self):
        with self.assertRaises(ValueError):
            runtime.validate_rows([row(), row(chord="Mod+K")])

    def test_release_rejects_wheel(self):
        with self.assertRaises(ValueError):
            runtime.validate_rows([row(
                id="wheel", chord="Mod+WheelUp", type="umbriel", action="workspace-next",
                release="window-close", cooldown_ms=150,
            )])

    def test_command_control_characters_rejected(self):
        with self.assertRaises(ValueError):
            runtime.validate_rows([row(type="command", action="echo\x00hi")])

    def test_locked_release_must_be_safe(self):
        with self.assertRaises(ValueError):
            runtime.validate_rows([row(
                type="hydra", action="volume muteOutput", chord="Mod+M",
                allow_when_locked=True, release="window-close",
            )])

    def test_mod_key_changes_real_collisions(self):
        runtime.validate_rows([
            row(chord="Mod+Tab"),
            row(id="alt.tab", chord="Alt+Tab"),
        ], mod_key="Super")
        with self.assertRaises(ValueError):
            runtime.validate_rows([
                row(chord="Mod+Tab"),
                row(id="alt.tab", chord="Alt+Tab"),
            ], mod_key="Alt")
        with self.assertRaises(ValueError):
            runtime.validate_rows([
                row(chord="Mod+X", submap="resize"),
                row(id="alt.x", chord="Alt+X", submap="resize"),
            ], mod_key="Alt")
        runtime.validate_rows([
            row(chord="Mod+X", submap="resize"),
            row(id="alt.x", chord="Alt+X", submap="other"),
        ], mod_key="Alt")


class ActivationTests(unittest.TestCase):
    def test_activate_validates_then_replaces(self):
        with tempfile.TemporaryDirectory() as temp:
            candidate = Path(temp) / "config.toml"
            candidate.write_text("[general]\n")
            calls = []

            def fake_run(command, **kwargs):
                calls.append(command)
                return subprocess.CompletedProcess(command, 0, "", "")

            with mock.patch.object(runtime.subprocess, "run", side_effect=fake_run):
                runtime.activate(candidate)
            self.assertEqual(calls, [
                ["umbriel", "config", "validate", "-c", str(candidate.resolve())],
                ["umbriel", "config-replace", str(candidate.resolve())],
            ])

    def test_activate_failure_stops_before_replace(self):
        with tempfile.TemporaryDirectory() as temp:
            candidate = Path(temp) / "config.toml"
            candidate.write_text("[general]\n")
            calls = []

            def fake_run(command, **kwargs):
                calls.append(command)
                return subprocess.CompletedProcess(command, 1, "", "config inválida")

            with mock.patch.object(runtime.subprocess, "run", side_effect=fake_run):
                with self.assertRaises(ValueError):
                    runtime.activate(candidate)
            self.assertEqual(len(calls), 1)

    def test_live_rows_json_and_toml(self):
        def run_with(stdout):
            return subprocess.CompletedProcess([], 0, stdout, "")

        with mock.patch.object(runtime.subprocess, "run", return_value=run_with(json.dumps({
            "keybinds": {"Mod+Space": "spawn qs"},
        }))):
            self.assertEqual(runtime.live_rows(), {"Mod+Space": "spawn qs"})
        with mock.patch.object(runtime.subprocess, "run", return_value=run_with(
                '[keybinds]\n"Mod+Space" = "spawn qs"\n')):
            self.assertEqual(runtime.live_rows(), {"Mod+Space": "spawn qs"})
        with mock.patch.object(runtime.subprocess, "run", return_value=run_with(
                '{"Mod+Space": "spawn qs"}')):
            self.assertEqual(runtime.live_rows(), {"Mod+Space": "spawn qs"})
        with mock.patch.object(runtime.subprocess, "run", return_value=run_with("not toml")):
            with self.assertRaises(ValueError):
                runtime.live_rows()
        with mock.patch.object(runtime.subprocess, "run", return_value=subprocess.CompletedProcess(
                [], 1, "", "falhou")):
            with self.assertRaises(ValueError):
                runtime.live_rows()


if __name__ == "__main__":
    unittest.main()
