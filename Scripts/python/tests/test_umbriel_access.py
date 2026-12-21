import io
import json
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import umbriel_access as access


def result(stdout="", stderr="", code=0, command=None):
    return subprocess.CompletedProcess(command or ["umbriel"], code, stdout, stderr)


class UmbrielAccessTests(unittest.TestCase):
    def test_shortcuts_invokes_json_and_normalizes_defaults(self):
        payload = [{
            "application": "org.example.App",
            "live": True,
            "shortcuts": [{
                "id": "toggle",
                "description": "Toggle panel",
                "trigger": "Mod+Shift+T",
                "candidate": None,
                "source": "unexpected",
                "conflict": "weird",
                "session": True,
                "pending": True,
            }],
        }]
        with patch.object(access.subprocess, "run", return_value=result(json.dumps(payload))) as run:
            data = access.shortcuts()
        self.assertEqual(run.call_args.args[0], ["umbriel", "global-shortcuts", "--json"])
        self.assertEqual(data, {"applications": [{
            "application": "org.example.App",
            "live": True,
            "shortcuts": [{
                "id": "toggle",
                "description": "Toggle panel",
                "trigger": "Mod+Shift+T",
                "candidate": None,
                "source": "none",
                "conflict": "unassigned",
                "session": None,
                "pending": True,
            }],
        }]})

    def test_command_errors_are_clean_and_missing_json_is_rejected(self):
        with patch.object(access.subprocess, "run", return_value=result(
            stderr="error: cannot connect to umbriel socket (is the compositor running?)\n", code=1)), \
                self.assertRaisesRegex(access.AccessError, "^cannot connect to umbriel socket"):
            access._json_output(access._run(["global-shortcuts", "--json"]), "global-shortcuts")
        with patch.object(access.subprocess, "run", return_value=result("not json")), \
                self.assertRaisesRegex(access.AccessError, "unexpected response"):
            access.capture_permissions()
        with patch.object(access.subprocess, "run", return_value=result("{}")), \
                self.assertRaisesRegex(access.AccessError, "unexpected response"):
            access.shortcuts()

    def test_shortcut_edit_keeps_empty_chords_and_validates_arguments(self):
        with patch.object(access.subprocess, "run", return_value=result()) as run:
            data = access.edit_shortcuts("org.example.App", [("toggle", "Mod+Shift+M"), ("other", "")])
        self.assertEqual(data, {"ok": True, "changed": 2})
        self.assertEqual(run.call_args.args[0], [
            "umbriel", "global-shortcuts-edit", "org.example.App",
            "toggle", "Mod+Shift+M", "other", "",
        ])
        for application, entries in [("", [("id", "Mod+M")]), ("app", []),
                                      ("app", [("", "Mod+M")]), ("app", [("id", "x" * 257)]),
                                      ("app", [("id\x00", "Mod+M")])]:
            with self.subTest(application=application, entries=entries), self.assertRaises(access.AccessError):
                access.edit_shortcuts(application, entries)

    def test_shortcut_and_capture_revoke_validate_targets(self):
        with patch.object(access.subprocess, "run", return_value=result()) as run:
            self.assertEqual(access.revoke_shortcuts("all"), {"ok": True})
            self.assertEqual(access.revoke_capture("grant-id"), {"ok": True})
        self.assertEqual(run.call_args_list[0].args[0], ["umbriel", "global-shortcuts-revoke", "all"])
        self.assertEqual(run.call_args_list[1].args[0], ["umbriel", "input-capture-revoke", "grant-id"])
        for target in ["", "has space", "line\nbreak"]:
            with self.assertRaises(access.AccessError):
                access.revoke_capture(target)
        with self.assertRaises(access.AccessError):
            access.revoke_shortcuts("")

    def test_capture_permissions_preserve_masks_and_persist_modes(self):
        payload = [{"id": "grant", "application": "Deskflow", "capabilities": 3, "persist_mode": 2}]
        with patch.object(access.subprocess, "run", return_value=result(json.dumps(payload))) as run:
            data = access.capture_permissions()
        self.assertEqual(run.call_args.args[0], ["umbriel", "input-capture-permissions", "--json"])
        self.assertEqual(data, {"permissions": payload})

    def test_sources_use_installed_engines_and_never_offer_blocked_manager(self):
        with patch.object(access.shutil, "which", side_effect=lambda name: "/usr/bin/flatpak" if name == "flatpak" else None):
            data = access.sources()
        self.assertEqual(data["sandbox_engines"], [
            {"id": "org.flatpak", "label": "Flatpak", "available": True},
            {"id": "org.snap", "label": "Snap", "available": False},
        ])
        names = [entry["name"] for entry in data["globals"]]
        self.assertIn("ext_data_control_manager_v1", names)
        self.assertIn("zwlr_data_control_manager_v1", names)
        self.assertNotIn("wp_security_context_manager_v1", names)
        self.assertEqual(len(names), len(set(names)))
        self.assertTrue(all(entry["category"] and entry["risk"] in ("low", "medium", "high") for entry in data["globals"]))

    def test_main_prints_json_and_reports_errors_without_traceback(self):
        stdout = io.StringIO()
        with patch.object(access.subprocess, "run", return_value=result(json.dumps([]))), patch("sys.stdout", stdout):
            self.assertEqual(access.main(["capture-list"]), 0)
        self.assertEqual(stdout.getvalue(), '{"permissions": []}\n')
        stderr = io.StringIO()
        with patch.object(access.subprocess, "run", return_value=result(stderr="error: nope\n", code=1)), patch("sys.stderr", stderr):
            self.assertEqual(access.main(["shortcuts"]), 1)
        self.assertEqual(stderr.getvalue(), "nope\n")
        stderr = io.StringIO()
        with patch("sys.stderr", stderr):
            self.assertEqual(access.main(["shortcut-edit", "app", "id"]), 1)
        self.assertEqual(stderr.getvalue(), "Each shortcut change needs an identifier and a chord\n")


if __name__ == "__main__":
    unittest.main()
