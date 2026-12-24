#!/usr/bin/env python3
"""Isolated tests for the Shortcuts Studio CLI (synthetic files and fake runtime)."""
import copy
import json
import os
from pathlib import Path
import stat
import sys
import tempfile
import time
import types
import unittest
from unittest import mock

SCRIPT_DIR = Path(__file__).resolve().parents[1]
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import umbriel_shortcut_studio as studio


def make_row(row_id, label, chord, kind, action, **extra):
    row = {
        "id": row_id,
        "label": label,
        "category": extra.pop("category", "Hydra"),
        "chord": chord,
        "type": kind,
        "action": action,
        "enabled": extra.pop("enabled", True),
        "source": extra.pop("source", "hydra"),
        "custom": extra.pop("custom", False),
        "favorite": extra.pop("favorite", False),
        "repeat": extra.pop("repeat", False),
        "release": extra.pop("release", ""),
        "submap": extra.pop("submap", ""),
        "allow_when_locked": extra.pop("allow_when_locked", False),
        "allow_when_inhibited": extra.pop("allow_when_inhibited", False),
        "cooldown_ms": extra.pop("cooldown_ms", 0),
        "compact": extra.pop("compact", False),
    }
    row.update(extra)
    return row


class TestShortcutStudio(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.config = self.root / "config"
        self.master = self.config / "umbriel" / "config.toml"
        self.master.parent.mkdir(parents=True)
        self.master.write_text("# synthetic master\n", encoding="utf-8")
        self.shortcuts_dir = self.config / "umbriel" / "hydra" / "shortcuts"
        self.old_xdg = os.environ.get("XDG_CONFIG_HOME")
        os.environ["XDG_CONFIG_HOME"] = str(self.config)

        self.fake = {
            "rev": "rev-1",
            "original": [make_row("orig.launcher", "Lançador", "Mod+Space", "hydra", "launcher toggle")],
            "catalog": [make_row("catalog.terminal", "Terminal", "Mod+Return", "command", "kitty", source="catalog")],
            "live": [make_row("orig.launcher", "Lançador", "Mod+Space", "hydra", "launcher toggle")],
            "builds": [],
            "activations": [],
            "watchdogs": [],
            "actions_help": [],
            "imports": [],
            "inventory_error": False,
        }
        self._install_fake_modules()

        self.patcher_run = mock.patch.object(
            studio.subprocess, "run",
            side_effect=lambda *args, **kwargs: types.SimpleNamespace(stdout="Available actions\n", stderr="", returncode=0),
        )
        self.patcher_run.start()
        self.patcher_spawn = mock.patch.object(
            studio, "_spawn_watchdog", side_effect=lambda token: self.fake["watchdogs"].append(token)
        )
        self.patcher_spawn.start()

    def tearDown(self):
        self.patcher_spawn.stop()
        self.patcher_run.stop()
        self.patcher_sys.stop()
        if self.old_xdg is None:
            os.environ.pop("XDG_CONFIG_HOME", None)
        else:
            os.environ["XDG_CONFIG_HOME"] = self.old_xdg
        self.temp.cleanup()

    def _install_fake_modules(self):
        fake = self.fake

        def chord(value):
            if not isinstance(value, str):
                raise ValueError("chord inválido")
            parts = [part.strip() for part in value.split("+")]
            if not parts or any(not part for part in parts):
                raise ValueError("Atalho vazio ou incompleto: " + repr(value))
            mods = set()
            keys = []
            names = {
                "mod": "Mod", "super": "Mod", "ctrl": "Ctrl", "control": "Ctrl",
                "alt": "Alt", "shift": "Shift",
            }
            key_names = {
                "space": "Space", "escape": "Escape", "esc": "Escape", "return": "Return",
                "enter": "Return", "tab": "Tab", "comma": "Comma", "period": "Period",
            }
            for part in parts:
                lower = part.lower()
                if lower in names:
                    mods.add(names[lower])
                elif lower in key_names:
                    keys.append(key_names[lower])
                elif len(part) == 1 and part.isalnum():
                    keys.append(part.upper())
                elif lower.startswith("f") and lower[1:].isdigit():
                    keys.append(lower.upper())
                else:
                    keys.append(part)
            if len(keys) != 1:
                raise ValueError("Escolha uma tecla: " + value)
            ordered = [mod for mod in ("Mod", "Ctrl", "Alt", "Shift") if mod in mods]
            return "+".join(ordered + keys)

        def inventory(master):
            if fake.get("inventory_error"):
                raise ValueError("TOML inválido em fonte sintética")
            return {
                "original": copy.deepcopy(fake["original"]),
                "revision": "source-" + fake["rev"],
                "mod": "Super",
                "warnings": [],
                "sources": {Path(master): "synthetic-" + fake["rev"]},
            }

        def catalog_rows():
            return copy.deepcopy(fake["catalog"])

        def import_file(path):
            fake["imports"].append(str(path))
            data = json.loads(Path(path).read_text(encoding="utf-8"))
            rows = data["rows"] if isinstance(data, dict) else data
            return copy.deepcopy(rows)

        def validate_rows(rows):
            if not isinstance(rows, list):
                raise ValueError("rows inválido")
            seen = set()
            for row in rows:
                if not isinstance(row, dict) or not row.get("id"):
                    raise ValueError("linha sem id")
                if row["id"] in seen:
                    raise ValueError("id duplicado: " + row["id"])
                seen.add(row["id"])
                if row.get("enabled", True) and not row.get("chord"):
                    raise ValueError("linha ativa sem atalho")
                if row.get("type") not in ("hydra", "umbriel", "command"):
                    raise ValueError("tipo inválido")
                if not isinstance(row.get("cooldown_ms", 0), int) or row.get("cooldown_ms", 0) < 0:
                    raise ValueError("cooldown inválido")

        def build(master, sources, rows, dest):
            dest = Path(dest)
            dest.mkdir(parents=True, exist_ok=False)
            candidate = dest / "config.toml"
            candidate.write_text(json.dumps(rows, ensure_ascii=False), encoding="utf-8")
            fake["builds"].append({
                "master": str(master), "sources": dict(sources), "rows": copy.deepcopy(rows),
                "dest": str(dest), "candidate": str(candidate.resolve()),
            })
            return candidate.resolve()

        def activate(path):
            path = Path(path)
            if not path.is_absolute() or not path.exists():
                raise ValueError("candidato inválido")
            if path.resolve() == self.master.resolve():
                rows = copy.deepcopy(fake["original"])
            else:
                rows = json.loads(path.read_text(encoding="utf-8"))
            fake["activations"].append(str(path))
            fake["live"] = copy.deepcopy(rows)

        def runtime_action(row):
            kind = row.get("type")
            action = row.get("action", "")
            if kind == "hydra":
                return "spawn qs -c hydra-shell ipc call " + action
            if kind == "command":
                return "spawn " + action
            return action

        def rows_to_runtime(rows):
            table = {}
            for row in rows:
                if not row.get("enabled", True) or not row.get("chord"):
                    continue
                canonical = chord(row["chord"])
                submap = row.get("submap", "")
                key = ("submap[" + submap + "]," + canonical) if submap else canonical
                value = {"action": runtime_action(row), "repeat": bool(row.get("repeat", False))}
                if row.get("release"):
                    value["release"] = row["release"]
                if row.get("allow_when_locked"):
                    value["allow_when_locked"] = True
                if row.get("allow_when_inhibited"):
                    value["allow_when_inhibited"] = True
                if row.get("cooldown_ms"):
                    value["cooldown_ms"] = row["cooldown_ms"]
                if submap:
                    value["submap"] = submap
                if row.get("compact"):
                    value = value["action"]
                table[key] = value
            return {"keybinds": table}

        def toml_keybinds(data, source, imported=True):
            table = data.get("keybinds", {})
            rows = []
            for raw_key, value in table.items():
                scope = ""
                raw_chord = raw_key
                if raw_key.startswith("submap["):
                    end = raw_key.find("],")
                    if end != -1:
                        scope = raw_key[7:end]
                        raw_chord = raw_key[end + 2:].strip()
                if isinstance(value, str):
                    action_raw = value
                    repeat, release, submap = True, "", scope
                    locked = inhibited = False
                    cooldown, compact = 0, True
                else:
                    action_raw = value.get("action", "")
                    repeat = value.get("repeat", False)
                    release = value.get("release", "")
                    submap = value.get("submap", scope)
                    locked = value.get("allow_when_locked", False)
                    inhibited = value.get("allow_when_inhibited", False)
                    cooldown = value.get("cooldown_ms", 0)
                    compact = bool(value.get("compact", False))
                prefix = "spawn qs -c hydra-shell ipc call "
                if action_raw.startswith(prefix):
                    kind, action = "hydra", action_raw[len(prefix):]
                elif action_raw.startswith("spawn "):
                    kind, action = "command", action_raw[len("spawn "):]
                else:
                    kind, action = "umbriel", action_raw
                rows.append({
                    "id": "live." + str(len(rows)), "label": action, "category": "Runtime",
                    "chord": chord(raw_chord) if raw_chord else "", "type": kind,
                    "action": action, "enabled": True, "source": source, "custom": False,
                    "favorite": False, "repeat": bool(repeat), "release": release,
                    "submap": submap, "allow_when_locked": bool(locked),
                    "allow_when_inhibited": bool(inhibited),
                    "cooldown_ms": int(cooldown), "compact": compact,
                })
            return rows

        def live_rows():
            return rows_to_runtime(fake["live"])

        def actions_catalog(help_text):
            fake["actions_help"].append(help_text)
            return [{
                "key": "launch", "name": "Launch app", "category": "Aplicativos",
                "argument": "<app>", "required": True, "signature": "launch <app>",
            }]

        modules = {}
        runtime = types.ModuleType("umbriel_shortcut_runtime")
        runtime.build = build
        runtime.validate_rows = validate_rows
        runtime.activate = activate
        runtime.live_rows = live_rows
        modules["umbriel_shortcut_runtime"] = runtime

        importer = types.ModuleType("umbriel_shortcut_import")
        importer.inventory = inventory
        importer.import_file = import_file
        importer.catalog_rows = catalog_rows
        importer._toml_keybinds = toml_keybinds
        modules["umbriel_shortcut_import"] = importer

        keybinds = types.ModuleType("umbriel_keybinds")
        keybinds.chord = chord
        keybinds.IPC = {"launcher": ("toggle", "clipboard"), "bar": ("toggle",)}
        modules["umbriel_keybinds"] = keybinds

        actions = types.ModuleType("umbriel_actions")
        actions.catalog = actions_catalog
        modules["umbriel_actions"] = actions

        self.patcher_sys = mock.patch.dict(sys.modules, modules)
        self.patcher_sys.start()

    def request(self, **request):
        return studio.run_request(request)

    def status(self):
        return self.request(op="status")

    def apply(self, rows, name="Perfil", profile_id="", revision=None):
        if revision is None:
            revision = self.status()["revision"]
        return self.request(op="apply", rows=rows, name=name, id=profile_id, revision=revision)

    def pending_file(self):
        return self.shortcuts_dir / "pending.json"

    def state_file(self):
        return self.shortcuts_dir / "state.json"

    def test_status_is_read_only_and_reports_contract(self):
        response = self.status()

        self.assertEqual(response["rows"], self.fake["original"])
        self.assertEqual(response["original"], self.fake["original"])
        self.assertEqual(response["catalog"], self.fake["catalog"])
        self.assertEqual(response["ipc"], {"launcher": ["toggle", "clipboard"], "bar": ["toggle"]})
        self.assertEqual(response["actions"][0]["key"], "launch")
        self.assertEqual(response["active"], "")
        self.assertEqual(response["profileName"], "Original")
        self.assertEqual(response["pending"], "")
        self.assertEqual(response["remaining"], 0)
        self.assertEqual(response["mod"], "Super")
        self.assertTrue(response["live"])
        self.assertFalse(response["sourceChanged"])
        self.assertFalse(self.shortcuts_dir.exists())

    def test_apply_is_provisional_and_confirm_publishes_with_private_permissions(self):
        row = make_row("custom.game", "Jogo", "mod+space", "command", "launch game")
        provisional = self.apply([row], name="Jogo")

        self.assertNotEqual(provisional["pending"], "")
        self.assertEqual(provisional["remaining"], 20)
        self.assertEqual(provisional["active"], "")
        self.assertEqual(provisional["rows"], [studio._normalize_row(row)])
        self.assertTrue(provisional["live"])
        self.assertEqual(len(provisional["profiles"]), 1)
        profile_id = provisional["profiles"][0]["id"]
        self.assertEqual(self.fake["watchdogs"], [provisional["pending"]])
        self.assertEqual(self.fake["builds"][-1]["rows"], [studio._normalize_row(row)])
        self.assertTrue(self.pending_file().exists())

        confirmed = self.request(op="confirm", token=provisional["pending"])
        self.assertEqual(confirmed["active"], profile_id)
        self.assertEqual(confirmed["profileName"], "Jogo")
        self.assertEqual(confirmed["rows"], [studio._normalize_row(row)])
        self.assertEqual(confirmed["pending"], "")
        self.assertEqual(confirmed["remaining"], 0)
        self.assertTrue(confirmed["live"])
        self.assertFalse(self.pending_file().exists())

        self.assertEqual(stat.S_IMODE(self.shortcuts_dir.stat().st_mode), 0o700)
        self.assertEqual(stat.S_IMODE(self.state_file().stat().st_mode), 0o600)
        self.assertEqual(stat.S_IMODE((self.shortcuts_dir / "lock").stat().st_mode), 0o600)
        for build in self.fake["builds"]:
            tree = Path(build["dest"])
            self.assertEqual(stat.S_IMODE(tree.stat().st_mode), 0o700)
            self.assertEqual(stat.S_IMODE((tree / "config.toml").stat().st_mode), 0o600)

    def test_rollback_restores_original_and_discards_new_profile(self):
        provisional = self.apply([make_row("custom.game", "Jogo", "Mod+G", "command", "game")], name="Jogo")
        self.assertIn("Jogo", [item["name"] for item in provisional["profiles"]])
        self.assertTrue(self.status()["live"])

        response = self.request(op="rollback", token=provisional["pending"])

        self.assertEqual(response["active"], "")
        self.assertEqual(response["profiles"], [])
        self.assertEqual(response["rows"], self.fake["original"])
        self.assertEqual(response["pending"], "")
        self.assertTrue(response["live"])
        self.assertFalse(self.state_file().exists())
        self.assertFalse(self.pending_file().exists())

    def test_update_keeps_limited_history_and_rejects_stale_revision(self):
        first_row = make_row("custom.game", "Jogo", "Mod+G", "command", "game")
        first = self.apply([first_row], name="Jogo")
        profile_id = first["profiles"][0]["id"]
        self.request(op="confirm", token=first["pending"])

        before_second = self.status()
        second_row = make_row("custom.game", "Jogo", "Mod+H", "command", "game2", favorite=True)
        second = self.apply([second_row], name="Jogo 2", profile_id=profile_id,
                            revision=before_second["revision"])
        self.assertEqual(len(second["history"]), 1)
        self.assertEqual(second["history"][0]["name"], "Jogo")
        history_id = second["history"][0]["id"]

        preview = self.request(op="history", id=history_id)
        self.assertEqual(preview["preview"], [first_row])
        self.assertEqual(preview["rows"], [studio._normalize_row(second_row)])
        self.request(op="confirm", token=second["pending"])

        with self.assertRaisesRegex(ValueError, "alterada"):
            self.apply([second_row], name="Jogo 3", profile_id=profile_id,
                       revision=before_second["revision"])

        for index in range(35):
            base = self.status()
            updated = make_row("custom.game", "Jogo", "Mod+H", "command", "game" + str(index),
                               favorite=bool(index % 2))
            result = self.apply([updated], name="Versão " + str(index), profile_id=profile_id,
                                revision=base["revision"])
            self.request(op="confirm", token=result["pending"])
        self.assertLessEqual(len(self.status()["history"]), studio.MAX_HISTORY)

    def test_preview_delete_and_restore_original(self):
        row_a = make_row("custom.a", "A", "Mod+A", "command", "a")
        first = self.apply([row_a], name="A")
        id_a = first["profiles"][0]["id"]
        self.request(op="confirm", token=first["pending"])

        row_b = make_row("custom.b", "B", "Mod+B", "command", "b")
        second = self.apply([row_b], name="B")
        id_b = next(item["id"] for item in second["profiles"] if item["name"] == "B")
        self.request(op="confirm", token=second["pending"])

        preview = self.request(op="preview", id=id_a)
        self.assertEqual(preview["preview"], [row_a])
        self.assertEqual(preview["rows"], [row_b])

        current = self.status()
        deleted = self.request(op="delete", id=id_a, revision=current["revision"])
        self.assertEqual([item["id"] for item in deleted["profiles"]], [id_b])
        with self.assertRaisesRegex(ValueError, "ativo"):
            self.request(op="delete", id=id_b, revision=deleted["revision"])

        restored = self.request(op="original", revision=deleted["revision"])
        self.assertEqual(restored["active"], "")
        self.assertEqual(restored["rows"], self.fake["original"])
        self.assertTrue(restored["live"])
        remaining = self.request(op="delete", id=id_b, revision=restored["revision"])
        self.assertEqual(remaining["profiles"], [])

    def test_import_preview_skips_runtime_validation_but_apply_keeps_it(self):
        imported_row = make_row("custom.conflict", "Conflito", "Mod+C", "command", "conflict")
        source = self.root / "import-conflict.json"
        source.write_text(json.dumps({"rows": [imported_row]}), encoding="utf-8")
        runtime = sys.modules["umbriel_shortcut_runtime"]
        with mock.patch.object(runtime, "validate_rows",
                               side_effect=ValueError("conflito sintético")):
            imported = self.request(op="import", path=str(source))

            self.assertEqual(imported["preview"], [studio._normalize_row(imported_row)])
            self.assertEqual(imported["rows"], self.fake["original"])
            self.assertEqual(self.fake["activations"], [])
            self.assertEqual(self.fake["builds"], [])

            with self.assertRaisesRegex(ValueError, "conflito sintético"):
                self.apply([imported_row], name="Conflito")
        self.assertFalse(self.pending_file().exists())

    def test_import_previews_without_execution_and_export_is_exclusive(self):
        imported_row = make_row("custom.review", "Revisar", "Mod+R", "command",
                                "touch " + str(self.root / "must-not-exist"), review=True)
        source = self.root / "import.json"
        source.write_text(json.dumps({"rows": [imported_row]}), encoding="utf-8")
        imported = self.request(op="import", path=str(source))

        self.assertEqual(imported["preview"][0]["review"], True)
        self.assertEqual(imported["rows"], self.fake["original"])
        self.assertFalse((self.root / "must-not-exist").exists())
        self.assertEqual(self.fake["activations"], [])
        self.assertEqual(self.fake["imports"], [str(source)])

        target = self.root / "export.json"
        exported = self.request(op="export", path=str(target), rows=[imported_row], name="Revisão")
        payload = json.loads(target.read_text(encoding="utf-8"))
        self.assertEqual(payload["version"], 1)
        self.assertEqual(payload["name"], "Revisão")
        self.assertEqual(payload["rows"], [studio._normalize_row(imported_row)])
        self.assertEqual(stat.S_IMODE(target.stat().st_mode), 0o600)
        self.assertIn("exportado", exported["message"])
        self.assertFalse(self.shortcuts_dir.exists())

        with self.assertRaisesRegex(ValueError, "sobrescreve"):
            self.request(op="export", path=str(target), rows=[imported_row], name="Outra")
        self.assertEqual(json.loads(target.read_text(encoding="utf-8"))["name"], "Revisão")

        original_text = self.master.read_text(encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "sobrescreve"):
            self.request(op="export", path=str(self.master), rows=[imported_row], name="Original")
        self.assertEqual(self.master.read_text(encoding="utf-8"), original_text)

        link_target = self.root / "link-target.json"
        link_target.write_text("keep", encoding="utf-8")
        link = self.root / "export-link.json"
        link.symlink_to(link_target)
        with self.assertRaisesRegex(ValueError, "sobrescreve"):
            self.request(op="export", path=str(link), rows=[imported_row], name="Link")
        self.assertEqual(link_target.read_text(encoding="utf-8"), "keep")
        self.assertTrue(link.is_symlink())

    def test_resume_restarts_watchdog_for_live_pending_and_restores_confirmed_profile(self):
        row = make_row("custom.resume", "Retomar", "Mod+U", "command", "resume")
        pending_apply = self.apply([row], name="Retomar")
        profile_id = pending_apply["profiles"][0]["id"]
        token = pending_apply["pending"]
        self.fake["live"] = copy.deepcopy(self.fake["original"])

        resumed = self.request(op="resume")

        self.assertEqual(resumed["pending"], token)
        self.assertGreater(resumed["remaining"], 0)
        self.assertEqual(len(self.fake["watchdogs"]), 2)
        self.assertEqual(self.fake["live"], [studio._normalize_row(row)])

        confirmed = self.request(op="confirm", token=token)
        self.assertEqual(confirmed["active"], profile_id)
        self.fake["live"] = copy.deepcopy(self.fake["original"])
        restored = self.request(op="resume")
        self.assertEqual(restored["active"], profile_id)
        self.assertEqual(restored["rows"], [studio._normalize_row(row)])
        self.assertTrue(restored["live"])
        self.assertIn("restaurado", restored["message"])

    def test_resume_expired_or_source_changed_never_reactivates_blindly(self):
        row = make_row("custom.change", "Mudança", "Mod+M", "command", "change")
        first = self.apply([row], name="Mudança")
        self.request(op="confirm", token=first["pending"])
        profile_id = first["profiles"][0]["id"]
        activations_before = len(self.fake["activations"])

        self.fake["rev"] = "rev-2"
        self.fake["live"] = copy.deepcopy(self.fake["original"])
        changed = self.request(op="resume")
        self.assertTrue(changed["sourceChanged"])
        self.assertEqual(changed["active"], profile_id)
        self.assertEqual(len(self.fake["activations"]), activations_before)
        self.assertTrue(any("alterada" in warning for warning in changed["warnings"]))
        self.assertFalse(changed["live"])

        status = self.status()
        pending = self.apply([make_row("custom.pending", "Pendente", "Mod+P", "command", "p")],
                             name="Pendente", revision=status["revision"])
        journal = json.loads(self.pending_file().read_text(encoding="utf-8"))
        journal["expires"] = time.time() - 1
        self.pending_file().write_text(json.dumps(journal), encoding="utf-8")

        expired = self.request(op="resume")
        self.assertEqual(expired["pending"], "")
        self.assertEqual(expired["active"], profile_id)
        self.assertNotIn("Pendente", [item["name"] for item in expired["profiles"]])
        self.assertIn("expirada", expired["message"])

    def test_watchdog_fire_reverts_expired_pending_transaction(self):
        provisional = self.apply([make_row("custom.wd", "WD", "Mod+W", "command", "wd")], name="WD")
        token = provisional["pending"]
        journal = json.loads(self.pending_file().read_text(encoding="utf-8"))
        journal["expires"] = time.time() - 1
        self.pending_file().write_text(json.dumps(journal), encoding="utf-8")

        fired = studio._watchdog_fire(token)

        self.assertTrue(fired)
        self.assertEqual(self.status()["pending"], "")
        self.assertEqual(self.status()["profiles"], [])
        self.assertEqual(self.fake["live"], self.fake["original"])
        self.assertFalse(self.pending_file().exists())

    def test_watchdog_uses_prepared_fallback_when_inventory_invalid(self):
        provisional = self.apply([make_row("custom.fb", "FB", "Mod+F", "command", "fb")], name="FB")
        token = provisional["pending"]
        journal = json.loads(self.pending_file().read_text(encoding="utf-8"))
        journal["expires"] = time.time() - 1
        self.pending_file().write_text(json.dumps(journal), encoding="utf-8")
        self.fake["inventory_error"] = True

        fired = studio._watchdog_fire(token)

        self.assertTrue(fired)
        self.assertEqual(self.fake["live"], self.fake["original"])
        self.assertFalse(self.pending_file().exists())
        self.assertFalse(self.state_file().exists())

    def test_confirm_rejects_external_live_change_and_reverts(self):
        provisional = self.apply([make_row("custom.ext", "Ext", "Mod+E", "command", "ext")], name="Ext")
        self.fake["live"] = copy.deepcopy(self.fake["original"])

        with self.assertRaisesRegex(ValueError, "diferente"):
            self.request(op="confirm", token=provisional["pending"])

        status = self.status()
        self.assertEqual(status["pending"], "")
        self.assertEqual(status["profiles"], [])
        self.assertEqual(status["active"], "")
        self.assertEqual(self.fake["live"], self.fake["original"])
        self.assertFalse(self.pending_file().exists())

    def test_confirm_rejects_source_change_and_reverts(self):
        provisional = self.apply([make_row("custom.src", "Src", "Mod+S", "command", "src")], name="Src")
        self.fake["rev"] = "rev-2"

        with self.assertRaisesRegex(ValueError, "alterada"):
            self.request(op="confirm", token=provisional["pending"])

        self.assertFalse(self.pending_file().exists())
        self.assertEqual(self.fake["live"], self.fake["original"])
        self.assertEqual(self.status()["profiles"], [])

    def test_original_uses_master_directly_and_missing_master_builds_empty_base(self):
        first = self.apply([make_row("custom.orig", "Orig", "Mod+O", "command", "orig")], name="Orig")
        self.request(op="confirm", token=first["pending"])
        builds_before = len(self.fake["builds"])

        restored = self.request(op="original", revision=self.status()["revision"])

        self.assertEqual(self.fake["activations"][-1], str(self.master.resolve()))
        self.assertEqual(len(self.fake["builds"]), builds_before)
        self.assertTrue(restored["live"])

        self.master.unlink()
        self.fake["original"] = []
        self.fake["live"] = []
        status = self.status()
        missing = self.request(op="original", revision=status["revision"])
        self.assertEqual(self.fake["builds"][-1]["rows"], [])
        self.assertEqual(self.fake["live"], [])
        self.assertTrue(missing["live"])

    def test_lock_rejects_hardlink_without_changing_permissions(self):
        self.shortcuts_dir.mkdir(parents=True)
        personal = self.root / "personal.txt"
        personal.write_text("keep", encoding="utf-8")
        personal.chmod(0o644)
        lock = self.shortcuts_dir / "lock"
        os.link(personal, lock)

        with self.assertRaisesRegex(ValueError, "Lock"):
            self.apply([make_row("custom.lock", "Lock", "Mod+L", "command", "lock")], name="Lock")

        self.assertEqual(stat.S_IMODE(personal.stat().st_mode), 0o644)
        self.assertEqual(stat.S_IMODE(lock.stat().st_mode), 0o644)
        self.assertEqual(personal.read_text(encoding="utf-8"), "keep")

    def test_cleanup_tree_refuses_live_root_and_outside_paths(self):
        live = studio._live_dir()
        live.mkdir(parents=True)
        marker = live / "keep.txt"
        marker.write_text("x", encoding="utf-8")
        outside = self.root / "outside"
        outside.mkdir()
        kept = outside / "f.txt"
        kept.write_text("y", encoding="utf-8")

        studio._cleanup_tree(live)
        studio._cleanup_tree(outside)

        self.assertTrue(marker.exists())
        self.assertTrue(kept.exists())


if __name__ == "__main__":
    unittest.main()
