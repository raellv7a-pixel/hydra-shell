import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import umbriel_shortcut_import as shortcuts


class ShortcutCatalogTests(unittest.TestCase):
    def test_catalog_rows_are_fresh_complete_and_stable(self):
        first = shortcuts.catalog_rows()
        second = shortcuts.catalog_rows()
        self.assertEqual(len(first), len(shortcuts.binds.CATALOG))
        self.assertEqual([row["id"] for row in first],
                         [entry["id"] for entry in shortcuts.binds.CATALOG])
        required = {
            "id", "label", "category", "chord", "type", "action", "enabled",
            "source", "custom", "favorite", "repeat", "release", "submap",
            "allow_when_locked", "allow_when_inhibited", "cooldown_ms", "compact",
        }
        for row, other in zip(first, second):
            self.assertTrue(required.issubset(row))
            self.assertEqual(row["chord"], shortcuts.binds.chord(row["chord"]))
            self.assertTrue(row["chord"])
            self.assertTrue(row["enabled"])
            self.assertFalse(row["custom"])
            self.assertEqual(row["source"], "catalog")
            self.assertNotIn("review", row)
            self.assertEqual(row, other)
        first[0]["label"] = "alterado"
        self.assertNotEqual(second[0]["label"], "alterado")
        self.assertEqual(shortcuts.catalog_rows()[0]["label"], second[0]["label"])


class ShortcutInventoryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.master = self.root / "config.toml"

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def test_inventory_recurses_includes_reports_mod_and_revision(self):
        leaf = self.write("hydra/leaf.toml", (
            '[keybinds]\n'
            '"Mod+Space" = "spawn qs -c hydra-shell ipc call launcher toggle"\n'
            '"Mod+Return" = { action = "spawn kitty", repeat = true }\n'
        ))
        branch = self.write("branch.toml", (
            '[include]\n'
            'files = [' + json.dumps(str(leaf)) + ']\n'
            '[keybinds]\n'
            '"submap[resize],Mod+E" = { action = "column-move-left", '
            'release = "window-close", submap = "resize", cooldown_ms = 150, '
            'allow_when_locked = true, allow_when_inhibited = true }\n'
        ))
        master = self.write("config.toml", (
            '[input]\nmod = "Alt"\n'
            '[include]\n'
            'files = ["branch.toml"]\n'
            '[include.optional]\n'
            'files = ["missing.toml"]\n'
        ))
        snapshot = shortcuts.inventory(master)
        self.assertEqual(snapshot["mod"], "Alt")
        self.assertEqual(set(snapshot["sources"]),
                         {master.resolve(), branch.resolve(), leaf.resolve()})
        self.assertEqual(len(snapshot["revision"]), 64)
        self.assertEqual(len(snapshot["warnings"]), 1)
        self.assertIn("missing.toml", snapshot["warnings"][0])
        self.assertTrue(all(isinstance(path, Path) and path.is_absolute()
                            for path in snapshot["sources"]))
        rows = {row["id"]: row for row in snapshot["original"]}
        self.assertEqual(rows["shell.launcher"]["type"], "hydra")
        self.assertEqual(rows["shell.launcher"]["action"], "launcher toggle")
        self.assertTrue(rows["shell.launcher"]["compact"])
        self.assertTrue(rows["shell.launcher"]["repeat"])
        self.assertNotIn("review", rows["shell.launcher"])
        self.assertEqual(rows["app.terminal"]["type"], "command")
        self.assertEqual(rows["app.terminal"]["action"], "kitty")
        self.assertNotIn("review", rows["app.terminal"])
        submap_rows = [row for row in snapshot["original"] if row["submap"] == "resize"]
        self.assertEqual(len(submap_rows), 1)
        resize = submap_rows[0]
        self.assertEqual(resize["chord"], "Mod+E")
        self.assertEqual(resize["release"], "window-close")
        self.assertEqual(resize["cooldown_ms"], 150)
        self.assertTrue(resize["allow_when_locked"])
        self.assertTrue(resize["allow_when_inhibited"])
        self.assertFalse(resize["compact"])
        self.assertEqual(resize["source"], str(branch.resolve()))

        leaf.write_text('[keybinds]\n"Mod+Space" = "spawn kitty"\n', encoding="utf-8")
        changed = shortcuts.inventory(master)
        self.assertNotEqual(snapshot["revision"], changed["revision"])
        self.assertEqual(len(changed["original"]), 2)

    def test_inventory_detects_cycles_and_rejects_missing_required_and_symlinks(self):
        a = self.write("a.toml", '[include]\nfiles = ["b.toml"]\n')
        b = self.write("b.toml", '[include]\nfiles = ["a.toml"]\n')
        with self.assertRaisesRegex(ValueError, "Ciclo"):
            shortcuts.inventory(a)
        self.write("missing.toml", "")
        master = self.write("config.toml", '[include]\nfiles = ["absent.toml"]\n')
        with self.assertRaisesRegex(ValueError, "obrigatório ausente"):
            shortcuts.inventory(master)
        target = self.write("target.toml", "[keybinds]\n")
        link = self.root / "link.toml"
        os.symlink(target, link)
        with self.assertRaisesRegex(ValueError, "não regular"):
            shortcuts.inventory(link)
        self.assertEqual(b.exists(), True)

    def test_inventory_missing_master_is_empty_with_warning(self):
        snapshot = shortcuts.inventory(self.root / "absent.toml")
        self.assertEqual(snapshot["original"], [])
        self.assertEqual(snapshot["sources"], {})
        self.assertEqual(snapshot["mod"], "Super")
        self.assertTrue(snapshot["warnings"])
        self.assertEqual(len(snapshot["revision"]), 64)

    def test_inventory_originals_never_require_review(self):
        master = self.write("config.toml", (
            '[keybinds]\n'
            '"Mod+Space" = "spawn qs -c hydra-shell ipc call launcher toggle"\n'
            '"Mod+K" = "spawn kitty"\n'
            '"Mod+E" = { action = "window-close", release = "window-close" }\n'
        ))
        snapshot = shortcuts.inventory(master)
        rows = {row["action"]: row for row in snapshot["original"]}
        self.assertEqual(len(rows), 3)
        for row in rows.values():
            self.assertNotIn("review", row)
        self.assertIn("Janelas", {rows["window-close"]["category"]})
        self.assertIn("Aplicativos", {rows["kitty"]["category"]})

    def test_inventory_honors_size_bound(self):
        master = self.write("config.toml", "[keybinds]\n" + "# padding\n" * 20)
        with patch.object(shortcuts, "MAX_BYTES", 16):
            with self.assertRaisesRegex(ValueError, "grande demais"):
                shortcuts.inventory(master)


class ShortcutImportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(text, str):
            path.write_text(text, encoding="utf-8")
        else:
            path.write_text(json.dumps(text), encoding="utf-8")
        return path

    def by_id(self, rows):
        return {row["id"]: row for row in rows}

    def test_umbriel_toml_preserves_options_compact_ipc_and_conversions(self):
        path = self.write("binds.toml", (
            '[keybinds]\n'
            '"Mod+Space" = "spawn qs -c hydra-shell ipc call launcher toggle"\n'
            '"submap[resize],Mod+E" = { action = "column-move-left", '
            'release = "window-close", repeat = false, submap = "resize", '
            'cooldown_ms = 150, allow_when_locked = true, allow_when_inhibited = true }\n'
            '"Mod+D" = "spawn rofi -show drun"\n'
            '"Mod+Return" = "spawn kitty"\n'
            '"Mod+U" = "spawn sh -c \'echo unknown\'"\n'
        ))
        rows = shortcuts.import_file(path)
        by_id = self.by_id(rows)
        launcher = by_id["shell.launcher"]
        self.assertEqual(launcher["type"], "hydra")
        self.assertEqual(launcher["action"], "launcher toggle")
        self.assertTrue(launcher["compact"])
        self.assertTrue(launcher["repeat"])
        self.assertNotIn("review", launcher)
        self.assertEqual(launcher["source"], str(path.resolve()))

        resize = [row for row in rows if row["submap"] == "resize"][0]
        self.assertEqual(resize["chord"], "Mod+E")
        self.assertEqual(resize["action"], "column-move-left")
        self.assertEqual(resize["type"], "umbriel")
        self.assertEqual(resize["release"], "window-close")
        self.assertFalse(resize["repeat"])
        self.assertFalse(resize["compact"])
        self.assertEqual(resize["cooldown_ms"], 150)
        self.assertTrue(resize["allow_when_locked"])
        self.assertTrue(resize["allow_when_inhibited"])
        self.assertTrue(resize["review"])
        self.assertTrue(resize["custom"])

        rofi = [row for row in rows if row["action"].startswith("rofi")][0]
        self.assertEqual(rofi["type"], "command")
        self.assertEqual(rofi["conversion"], "launcher toggle")
        self.assertTrue(rofi["review"])
        self.assertTrue(rofi["custom"])

        kitty = [row for row in rows if row["action"] == "kitty"][0]
        self.assertEqual(kitty["id"], "app.terminal")
        self.assertTrue(kitty["review"])

        unknown = [row for row in rows if "echo unknown" in row["action"]][0]
        self.assertEqual(unknown["type"], "command")
        self.assertNotIn("conversion", unknown)
        self.assertTrue(unknown["review"])

        self.assertEqual([row["id"] for row in rows],
                         [row["id"] for row in shortcuts.import_file(path)])

    def test_hydra_json_portable_preserves_ids_and_round_trips_commands(self):
        path = self.write("profile.json", {
            "version": 1,
            "name": "Perfil Sintético",
            "rows": [
                {
                    "id": "custom.one", "label": "Fechar", "category": "Janelas",
                    "chord": "mod+shift+q", "type": "umbriel", "action": "window-close",
                    "enabled": True, "custom": True, "favorite": True,
                    "repeat": False, "release": "", "submap": "",
                    "allow_when_locked": False, "allow_when_inhibited": False,
                    "cooldown_ms": 0, "compact": False,
                },
                {
                    "id": "custom.command", "label": "Menu", "category": "Aplicativos",
                    "chord": "Mod+X", "type": "command", "action": "rofi -show run",
                    "enabled": True, "custom": True, "favorite": False,
                    "repeat": False, "release": "", "submap": "",
                    "allow_when_locked": False, "allow_when_inhibited": False,
                    "cooldown_ms": 0, "compact": False,
                    "conversion": "launcher toggle",
                },
                {
                    "id": "custom.disabled", "label": "Desativado", "category": "Personalizados",
                    "chord": "", "type": "umbriel", "action": "window-close",
                    "enabled": False, "custom": True, "favorite": False,
                    "repeat": False, "release": "", "submap": "",
                    "allow_when_locked": False, "allow_when_inhibited": False,
                    "cooldown_ms": 0, "compact": False,
                },
            ],
        })
        rows = self.by_id(shortcuts.import_file(path))
        self.assertEqual(set(rows), {"custom.one", "custom.command", "custom.disabled"})
        self.assertEqual(rows["custom.one"]["chord"], "Mod+Shift+Q")
        self.assertEqual(rows["custom.one"]["label"], "Fechar")
        self.assertTrue(rows["custom.one"]["favorite"])
        self.assertNotIn("review", rows["custom.one"])
        self.assertTrue(rows["custom.command"]["review"])
        self.assertEqual(rows["custom.command"]["conversion"], "launcher toggle")
        self.assertFalse(rows["custom.disabled"]["enabled"])
        self.assertEqual(rows["custom.disabled"]["chord"], "")

        missing = self.write("missing-id.json", {
            "version": 1, "rows": [{"chord": "Mod+Y", "type": "umbriel",
                                     "action": "window-close"}],
        })
        first = shortcuts.import_file(missing)
        second = shortcuts.import_file(missing)
        self.assertEqual(first[0]["id"], second[0]["id"])
        self.assertTrue(first[0]["id"].startswith("import."))

        invalid = self.write("disabled-chord.json", {
            "version": 1, "rows": [{"id": "x", "chord": "", "type": "umbriel",
                                     "action": "window-close"}],
        })
        with self.assertRaisesRegex(ValueError, "desativado"):
            shortcuts.import_file(invalid)

    def test_legacy_v2_state_merges_overrides_and_custom_rows(self):
        path = self.write("keybinds.json", {
            "version": 2,
            "overrides": {"app.terminal": {"action": "alacritty"}},
            "custom": [{
                "id": "synthetic.custom", "label": "Sintético",
                "category": "Personalizados", "chord": "Mod+Ctrl+X",
                "type": "umbriel", "action": "window-close",
                "repeat": True, "release": "", "submap": "",
                "allow_when_locked": False, "allow_when_inhibited": False,
                "cooldown_ms": 0, "compact": False,
            }],
        })
        rows = self.by_id(shortcuts.import_file(path))
        self.assertEqual(rows["app.terminal"]["action"], "alacritty")
        self.assertEqual(rows["app.terminal"]["chord"], "Mod+Return")
        self.assertTrue(rows["app.terminal"]["review"])
        self.assertEqual(rows["synthetic.custom"]["id"], "synthetic.custom")
        self.assertTrue(rows["synthetic.custom"]["repeat"])
        self.assertEqual(len(rows), len(shortcuts.binds.CATALOG) + 1)

    def test_hyprland_bind_flags_variables_and_conversions(self):
        path = self.write("hyprland.conf", (
            "# synthetic hyprland config\n"
            "$mainMod = SUPER\n"
            "$terminal = kitty\n"
            "bind = $mainMod, Q, killactive\n"
            "bind = $mainMod SHIFT, E, exec, $terminal -e vim\n"
            "bind = $mainMod, D, exec, rofi -show drun\n"
            "bind = $mainMod, B, exec, qs -c hydra-shell ipc call launcher toggle\n"
            "bindl = , XF86AudioRaiseVolume, exec, wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+\n"
            "bindr = $mainMod, R, exec, notify-send hi\n"
            "bind = , Print, exec, grim -g \"$(slurp)\" - | wl-copy\n"
            "binde = $mainMod, Left, movefocus, l\n"
            "bind = $mainMod, 1, workspace, 1\n"
            "bind = $mainMod, 2, movetoworkspace, 2\n"
            "bind = $mainMod, F, fullscreen, 0\n"
            "bind = $mainMod, Z, unknown-dispatch, thing\n"
        ))
        rows = shortcuts.import_file(path)
        chords = {row["chord"]: row for row in rows if row["chord"]}
        self.assertEqual(chords["Mod+Q"]["id"], "window.close")
        self.assertEqual(chords["Mod+Q"]["action"], "window-close")
        self.assertEqual(chords["Mod+Shift+E"]["type"], "command")
        self.assertEqual(chords["Mod+Shift+E"]["action"], "kitty -e vim")
        self.assertTrue(chords["Mod+Shift+E"]["review"])
        self.assertEqual(chords["Mod+D"]["conversion"], "launcher toggle")
        self.assertEqual(chords["Mod+B"]["type"], "hydra")
        self.assertEqual(chords["Mod+B"]["action"], "launcher toggle")
        self.assertEqual(chords["XF86AudioRaiseVolume"]["allow_when_locked"], True)
        self.assertEqual(chords["XF86AudioRaiseVolume"]["type"], "command")
        self.assertTrue(chords["Mod+R"]["review"])
        self.assertIn("release", chords["Mod+R"]["issue"])
        self.assertEqual(chords["Print"]["action"], 'grim -g "$(slurp)" - | wl-copy')
        self.assertEqual(chords["Mod+Left"]["id"], "focus.left")
        self.assertTrue(chords["Mod+Left"]["repeat"])
        self.assertEqual(chords["Mod+1"]["id"], "workspace.1")
        self.assertEqual(chords["Mod+2"]["action"], "window-move-to-workspace 2")
        self.assertEqual(chords["Mod+F"]["action"], "window-toggle-fullscreen")
        self.assertTrue(chords["Mod+F"]["review"])
        self.assertEqual(chords["Mod+Z"]["type"], "umbriel")
        self.assertTrue(chords["Mod+Z"]["review"])
        self.assertIn("não reconhecido", chords["Mod+Z"]["issue"])
        self.assertEqual(rows, shortcuts.import_file(path))

    def test_niri_kdl_binds_options_and_actions(self):
        path = self.write("config.kdl", (
            "// synthetic niri\n"
            "binds {\n"
            '    Mod+Space { spawn "wofi" "--show"; }\n'
            "    Mod+Q { close-window; }\n"
            "    Mod+H { focus-column-left; }\n"
            "    Mod+WheelScrollDown { focus-workspace-down; }\n"
            "    Mod+1 { focus-workspace 1; }\n"
            "    Mod+Shift+1 { move-column-to-workspace 1; }\n"
            '    Mod+T repeat=false { spawn "kitty"; }\n'
            '    XF86AudioRaiseVolume allow-when-locked=true '
            '{ spawn "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%+"; }\n'
            '    Mod+Shift+E cooldown-ms=150 { spawn-sh "notify-send hi"; }\n'
            '    Mod+X { some-unknown-action "arg"; }\n'
            "}\n"
        ))
        rows = shortcuts.import_file(path)
        chords = {row["chord"]: row for row in rows}
        self.assertEqual(chords["Mod+Space"]["conversion"], "launcher toggle")
        self.assertTrue(chords["Mod+Space"]["review"])
        self.assertEqual(chords["Mod+Space"]["action"], "wofi --show")
        self.assertEqual(chords["Mod+Q"]["id"], "window.close")
        self.assertEqual(chords["Mod+H"]["id"], "focus.vim.left")
        self.assertEqual(chords["Mod+WheelDown"]["action"], "workspace-next")
        self.assertEqual(chords["Mod+1"]["action"], "workspace-switch 1")
        self.assertEqual(chords["Mod+Shift+1"]["action"], "window-move-to-workspace 1")
        self.assertFalse(chords["Mod+T"]["repeat"])
        self.assertEqual(chords["Mod+T"]["action"], "kitty")
        volume = chords["XF86AudioRaiseVolume"]
        self.assertTrue(volume["allow_when_locked"])
        self.assertTrue(volume["repeat"])
        self.assertEqual(volume["action"],
                         "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+")
        self.assertTrue(volume["review"])
        self.assertEqual(chords["Mod+Shift+E"]["cooldown_ms"], 150)
        self.assertEqual(chords["Mod+Shift+E"]["action"], "notify-send hi")
        self.assertEqual(chords["Mod+Shift+E"]["type"], "command")
        self.assertEqual(chords["Mod+X"]["type"], "umbriel")
        self.assertTrue(chords["Mod+X"]["review"])
        self.assertIn("não reconhecida", chords["Mod+X"]["issue"])
        self.assertEqual(rows, shortcuts.import_file(path))

    def test_json_review_false_still_requires_review_for_commands_and_release(self):
        path = self.write("review.json", {
            "version": 1,
            "rows": [
                {"id": "custom.cmd", "label": "Comando", "category": "Personalizados",
                 "chord": "Mod+1", "type": "command", "action": "sh -c true",
                 "enabled": True, "review": False},
                {"id": "custom.rel", "label": "Release", "category": "Janelas",
                 "chord": "Mod+2", "type": "umbriel", "action": "window-close",
                 "enabled": True, "release": "window-close", "review": False},
                {"id": "custom.plain", "label": "Simples", "category": "Janelas",
                 "chord": "Mod+3", "type": "umbriel", "action": "window-toggle-floating",
                 "enabled": True, "review": False},
            ],
        })
        rows = self.by_id(shortcuts.import_file(path))
        self.assertTrue(rows["custom.cmd"]["review"])
        self.assertTrue(rows["custom.rel"]["review"])
        self.assertNotIn("review", rows["custom.plain"])

    def test_categories_follow_action_intent_not_chord(self):
        path = self.write("categories.toml", (
            '[keybinds]\n'
            '"Mod+W" = { action = "window-close" }\n'
            '"Mod+WheelDown" = { action = "window-toggle-floating" }\n'
            '"Mod+F1" = "spawn rofi -show drun"\n'
            '"Mod+F2" = "spawn grim - | wl-copy"\n'
            '"Mod+F3" = "spawn playerctl play-pause"\n'
            '"Mod+F4" = "spawn kitty"\n'
            '"Mod+F5" = "spawn qs -c hydra-shell ipc call launcher toggle"\n'
            '"Mod+F6" = { action = "window-close", release = "window-close" }\n'
        ))
        rows = shortcuts.import_file(path)
        by_action = {}
        for row in rows:
            by_action.setdefault(row["action"], set()).add(row["category"])
        valid = {entry["category"] for entry in shortcuts.binds.CATALOG} | {"Personalizados"}
        for categories in by_action.values():
            self.assertTrue(categories.issubset(valid))
        self.assertIn("Janelas", by_action["window-close"])
        self.assertIn("Aplicativos", by_action["rofi -show drun"])
        self.assertIn("Captura", by_action["grim - | wl-copy"])
        self.assertIn("Mídia", by_action["playerctl play-pause"])
        self.assertIn("Aplicativos", by_action["kitty"])
        self.assertIn("Hydra", by_action["launcher toggle"])

    def test_unsupported_entries_are_preserved_disabled_with_issue(self):
        path = self.write("unsupported.toml", (
            '[keybinds]\n'
            '"Mod+Q" = "spawn kitty"\n'
            '"Mod+W" = { repeat = "yes", action = "window-close" }\n'
            '"Mod+E" = { action = "window-close", cooldown_ms = -1 }\n'
            '"Mod+R" = 123\n'
        ))
        rows = shortcuts.import_file(path)
        self.assertEqual(len(rows), 4)
        valid = [row for row in rows if row["enabled"]]
        self.assertEqual(len(valid), 1)
        self.assertEqual(valid[0]["action"], "kitty")
        for row in rows:
            if row is valid[0]:
                continue
            self.assertFalse(row["enabled"])
            self.assertEqual(row["chord"], "")
            self.assertTrue(row["issue"])

        niri = self.write("multi.kdl", 'binds { Mod+A { window-close; window-toggle-floating; } }\n')
        niri_rows = shortcuts.import_file(niri)
        self.assertEqual(len(niri_rows), 1)
        self.assertIn("adicionais", niri_rows[0]["issue"])
        self.assertTrue(niri_rows[0]["review"])

        unknown_type = self.write("unknown-type.json", {
            "version": 1,
            "rows": [{"id": "custom.unknown", "chord": "Mod+Z", "type": "weird",
                      "action": "window-close", "enabled": True}],
        })
        unknown_rows = shortcuts.import_file(unknown_type)
        self.assertEqual(len(unknown_rows), 1)
        self.assertEqual(unknown_rows[0]["id"], "custom.unknown")
        self.assertFalse(unknown_rows[0]["enabled"])
        self.assertIn("Tipo inválido", unknown_rows[0]["issue"])
        self.assertTrue(unknown_rows[0]["review"])

    def test_empty_kdl_binds_and_error_cases(self):
        empty = self.write("empty.kdl", "input { keyboard { } }\n")
        self.assertEqual(shortcuts.import_file(empty), [])
        broken = self.write("broken.kdl", 'binds { Mod+A { spawn "kitty"; }\n')
        with self.assertRaisesRegex(ValueError, "não fechado"):
            shortcuts.import_file(broken)
        bad_toml = self.write("bad.toml", "[keybinds\n")
        with self.assertRaisesRegex(ValueError, "TOML inválido"):
            shortcuts.import_file(bad_toml)
        bad_json = self.write("bad.json", '{"version": 99}')
        with self.assertRaisesRegex(ValueError, "não reconhecido"):
            shortcuts.import_file(bad_json)
        with self.assertRaisesRegex(ValueError, "obrigatório ausente"):
            shortcuts.import_file(self.root / "absent.conf")
        directory = self.root / "folder"
        directory.mkdir()
        with self.assertRaisesRegex(ValueError, "não regular"):
            shortcuts.import_file(directory)
        link = self.root / "link.conf"
        os.symlink(self.write("real.conf", "bind = SUPER, Q, killactive\n"), link)
        with self.assertRaisesRegex(ValueError, "não regular"):
            shortcuts.import_file(link)


if __name__ == "__main__":
    unittest.main()
