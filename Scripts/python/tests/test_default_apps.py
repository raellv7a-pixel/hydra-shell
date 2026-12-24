import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "default_apps.py"
ROLE_ORDER = [
    "browser",
    "files",
    "mail",
    "text",
    "pdf",
    "image",
    "audio",
    "video",
]


def parse_mimeapps(path):
    sections = {}
    current = None
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1]
            sections.setdefault(current, {})
        elif current is not None and "=" in line:
            key, value = line.split("=", 1)
            sections[current][key] = value
    return sections


class DefaultAppsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        self.home = root / "home"
        self.config = root / "config"
        self.config_dirs = root / "config-dirs"
        self.data = root / "data"
        self.data_dirs = root / "data-dirs"
        self.cache = root / "cache"
        self.state = root / "state"
        self.runtime = root / "runtime"
        for directory in (
            self.home,
            self.config,
            self.config_dirs,
            self.data,
            self.data_dirs,
            self.cache,
            self.state,
            self.runtime,
        ):
            directory.mkdir(parents=True)
        self.apps = self.data / "applications"
        self.apps.mkdir()
        self.env = {
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.config),
            "XDG_CONFIG_DIRS": str(self.config_dirs),
            "XDG_DATA_HOME": str(self.data),
            "XDG_DATA_DIRS": str(self.data_dirs),
            "XDG_CACHE_HOME": str(self.cache),
            "XDG_STATE_HOME": str(self.state),
            "XDG_RUNTIME_DIR": str(self.runtime),
            "XDG_CURRENT_DESKTOP": "testdesktop",
            "PATH": "/usr/bin:/bin",
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
        }

    def write_app(self, filename, name, mime_types, *, extra="", exec_line="/bin/true %U"):
        lines = [
            "[Desktop Entry]",
            "Type=Application",
            f"Name={name}",
            f"Exec={exec_line}",
        ]
        if mime_types:
            lines.append("MimeType=" + ";".join(mime_types) + ";")
        if extra:
            lines.append(extra.rstrip("\n"))
        (self.apps / filename).write_text("\n".join(lines) + "\n", encoding="utf-8")

    def write_mimeapps(self, text, name="mimeapps.list"):
        path = self.config / name
        path.write_text(text, encoding="utf-8")
        return path

    def run_cli(self, *args, env=None):
        completed = subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            env=env or self.env,
            capture_output=True,
            text=True,
            check=False,
        )
        try:
            payload = json.loads(completed.stdout)
        except json.JSONDecodeError:
            self.fail(
                f"CLI did not return JSON for {args!r}: "
                f"stdout={completed.stdout!r} stderr={completed.stderr!r}"
            )
        return completed.returncode, payload

    def role_map(self, payload):
        return {role["id"]: role for role in payload["roles"]}

    def test_list_reports_exact_roles_visible_candidates_and_uniform_currents(self):
        returncode, initial = self.run_cli("list")
        self.assertEqual(returncode, 0)
        self.assertTrue(initial["ok"])
        self.assertEqual([role["id"] for role in initial["roles"]], ROLE_ORDER)
        types = {role["id"]: role["types"] for role in initial["roles"]}
        self.assertEqual(
            types["browser"],
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        )
        self.assertEqual(types["files"], ["inode/directory"])
        self.assertEqual(types["mail"], ["x-scheme-handler/mailto"])
        self.assertIn("application/pdf", types["pdf"])
        self.assertIn("text/plain", types["text"])
        self.assertIn("image/png", types["image"])
        self.assertIn("image/jpeg", types["image"])
        self.assertIn("audio/mpeg", types["audio"])
        self.assertIn("video/mp4", types["video"])

        self.write_app("firefox.desktop", "Firefox", types["browser"] + types["mail"] + types["pdf"])
        self.write_app("chromium.desktop", "Chromium", types["browser"])
        self.write_app("luciole.desktop", "Luciole", types["files"])
        self.write_app("nautilus.desktop", "Nautilus", types["files"])
        self.write_app("writer.desktop", "Writer", types["text"])
        self.write_app("imageapp.desktop", "Image App", types["image"])
        self.write_app("audioapp.desktop", "Audio App", types["audio"])
        self.write_app("videoapp.desktop", "Video App", types["video"])
        self.write_app("hidden.desktop", "Hidden Files", types["files"], extra="NoDisplay=true")
        self.write_app("masked.desktop", "Masked Files", types["files"], extra="Hidden=true")
        self.write_app("unrelated.desktop", "Unrelated", ["application/zip"])
        self.write_app(
            "invalid.desktop",
            "Invalid Files",
            types["files"],
            exec_line="/definitely/missing/hydra-executable %U",
        )

        chosen = {
            "browser": "firefox.desktop",
            "files": "luciole.desktop",
            "mail": "firefox.desktop",
            "text": "writer.desktop",
            "pdf": "firefox.desktop",
            "image": "imageapp.desktop",
            "audio": "audioapp.desktop",
            "video": "videoapp.desktop",
        }
        lines = ["[Default Applications]"]
        for role_id in ROLE_ORDER:
            for type_name in types[role_id]:
                lines.append(f"{type_name}={chosen[role_id]}")
        self.write_mimeapps("\n".join(lines) + "\n")

        returncode, payload = self.run_cli("list")
        self.assertEqual(returncode, 0)
        self.assertTrue(payload["ok"])
        roles = self.role_map(payload)
        self.assertEqual([role["id"] for role in payload["roles"]], ROLE_ORDER)
        for role_id, desktop_id in chosen.items():
            self.assertEqual(roles[role_id]["current"], desktop_id, role_id)
            option_ids = [option["id"] for option in roles[role_id]["options"]]
            self.assertIn(desktop_id, option_ids, role_id)

        browser_options = roles["browser"]["options"]
        self.assertIn({"id": "firefox.desktop", "name": "Firefox"}, browser_options)
        self.assertIn({"id": "chromium.desktop", "name": "Chromium"}, browser_options)
        browser_ids = [option["id"] for option in browser_options]
        for excluded in ("hidden.desktop", "masked.desktop", "unrelated.desktop", "invalid.desktop"):
            self.assertNotIn(excluded, browser_ids)

        files_ids = [option["id"] for option in roles["files"]["options"]]
        self.assertEqual(files_ids[0], "luciole.desktop")
        self.assertIn("nautilus.desktop", files_ids)
        self.assertNotIn("hidden.desktop", files_ids)
        self.assertNotIn("masked.desktop", files_ids)
        self.assertNotIn("invalid.desktop", files_ids)

    def test_conflicting_and_hidden_defaults_do_not_report_a_current(self):
        self.write_app(
            "a.desktop",
            "A",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        )
        self.write_app(
            "b.desktop",
            "B",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        )
        self.write_app(
            "hidden.desktop",
            "Hidden",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
            extra="NoDisplay=true",
        )
        self.write_mimeapps(
            "[Default Applications]\n"
            "x-scheme-handler/http=a.desktop\n"
            "x-scheme-handler/https=b.desktop\n"
            "text/html=a.desktop\n"
        )
        returncode, payload = self.run_cli("list")
        self.assertEqual(returncode, 0)
        browser = self.role_map(payload)["browser"]
        self.assertIsNone(browser["current"])
        self.assertEqual(
            {option["id"] for option in browser["options"]},
            {"a.desktop", "b.desktop"},
        )

        self.write_mimeapps(
            "[Default Applications]\n"
            "x-scheme-handler/http=a.desktop\n"
        )
        returncode, payload = self.run_cli("list")
        self.assertEqual(returncode, 0)
        self.assertEqual(self.role_map(payload)["browser"]["current"], "a.desktop")

        self.write_mimeapps(
            "[Default Applications]\n"
            "x-scheme-handler/http=hidden.desktop\n"
            "x-scheme-handler/https=hidden.desktop\n"
            "text/html=hidden.desktop\n"
        )
        returncode, payload = self.run_cli("list")
        self.assertEqual(returncode, 0)
        browser = self.role_map(payload)["browser"]
        self.assertIsNone(browser["current"])
        self.assertEqual(
            {option["id"] for option in browser["options"]},
            {"a.desktop", "b.desktop"},
        )

    def test_set_updates_every_role_type_and_preserves_other_associations(self):
        self.write_app(
            "firefox.desktop",
            "Firefox",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/pdf"],
        )
        self.write_app(
            "chromium.desktop",
            "Chromium",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        )
        self.write_app("luciole.desktop", "Luciole", ["inode/directory"])
        mimeapps = self.write_mimeapps(
            "[Default Applications]\n"
            "x-scheme-handler/http=firefox.desktop\n"
            "x-scheme-handler/https=firefox.desktop\n"
            "text/html=firefox.desktop\n"
            "inode/directory=luciole.desktop\n"
            "application/pdf=firefox.desktop\n"
            "x-custom/keep=firefox.desktop\n"
            "\n"
            "[Added Associations]\n"
            "application/pdf=firefox.desktop;\n"
            "x-custom/keep=firefox.desktop;\n"
            "\n"
            "[Removed Associations]\n"
            "application/x-removed=firefox.desktop;\n"
        )

        returncode, payload = self.run_cli("set", "browser", "chromium.desktop")
        self.assertEqual(returncode, 0)
        self.assertTrue(payload["ok"])
        roles = self.role_map(payload)
        self.assertEqual(roles["browser"]["current"], "chromium.desktop")
        self.assertEqual(roles["files"]["current"], "luciole.desktop")
        self.assertEqual(roles["pdf"]["current"], "firefox.desktop")

        sections = parse_mimeapps(mimeapps)
        defaults = sections["Default Applications"]
        for type_name in roles["browser"]["types"]:
            self.assertEqual(defaults[type_name], "chromium.desktop")
        self.assertEqual(defaults["inode/directory"], "luciole.desktop")
        self.assertEqual(defaults["application/pdf"], "firefox.desktop")
        self.assertEqual(defaults["x-custom/keep"], "firefox.desktop")
        added = sections["Added Associations"]
        self.assertEqual(added["application/pdf"], "firefox.desktop;")
        self.assertEqual(added["x-custom/keep"], "firefox.desktop;")
        self.assertEqual(
            sections["Removed Associations"]["application/x-removed"],
            "firefox.desktop;",
        )

        returncode, payload = self.run_cli("list")
        self.assertEqual(returncode, 0)
        roles = self.role_map(payload)
        self.assertEqual(roles["browser"]["current"], "chromium.desktop")
        self.assertEqual(roles["files"]["current"], "luciole.desktop")

    def test_set_rejects_invalid_inputs_without_changing_defaults(self):
        self.write_app(
            "firefox.desktop",
            "Firefox",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        )
        self.write_app(
            "hidden.desktop",
            "Hidden",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
            extra="NoDisplay=true",
        )
        mimeapps = self.write_mimeapps(
            "[Default Applications]\n"
            "x-scheme-handler/http=firefox.desktop\n"
            "x-scheme-handler/https=firefox.desktop\n"
            "text/html=firefox.desktop\n"
        )
        original = mimeapps.read_bytes()
        cases = [
            ("set", "unknown", "firefox.desktop"),
            ("set", "browser", "missing.desktop"),
            ("set", "browser", "hidden.desktop"),
            ("set", "browser", "../firefox.desktop"),
            ("set", "browser", "firefox"),
            ("set", "browser"),
            ("unknown",),
            (),
        ]
        for args in cases:
            with self.subTest(args=args):
                returncode, payload = self.run_cli(*args)
                self.assertNotEqual(returncode, 0)
                self.assertFalse(payload["ok"])
                self.assertTrue(payload["error"])
                self.assertEqual(mimeapps.read_bytes(), original)

    def test_selection_only_changes_supported_formats(self):
        self.write_app("editor.desktop", "Editor", ["text/html", "image/png"])
        self.write_app("photos.desktop", "Photos", ["image/heic"])
        path = self.write_mimeapps("[Default Applications]\nimage/heic=photos.desktop\n")
        code, result = self.run_cli("set", "image", "editor.desktop")
        self.assertEqual(code, 0, result)
        defaults = parse_mimeapps(path)["Default Applications"]
        self.assertEqual(defaults["image/png"], "editor.desktop")
        self.assertEqual(defaults["image/heic"], "photos.desktop")
        self.assertNotIn("image/jpeg", defaults)
        self.assertNotIn("editor.desktop", [app["id"] for app in self.role_map(result)["browser"]["options"]])

    def test_set_harmonizes_higher_priority_desktop_mimeapps(self):
        self.write_app(
            "firefox.desktop",
            "Firefox",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        )
        self.write_app(
            "chromium.desktop",
            "Chromium",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        )
        self.write_mimeapps(
            "[Default Applications]\n"
            "x-scheme-handler/http=firefox.desktop\n"
            "x-scheme-handler/https=firefox.desktop\n"
            "text/html=firefox.desktop\n"
            "x-custom/keep=firefox.desktop\n"
        )
        desktop_mimeapps = self.write_mimeapps(
            "[Default Applications]\n"
            "x-scheme-handler/http=firefox.desktop\n"
            "text/html=firefox.desktop\n"
            "x-custom/desktop-keep=chromium.desktop\n",
            name="testdesktop-mimeapps.list",
        )

        returncode, payload = self.run_cli("set", "browser", "chromium.desktop")
        self.assertEqual(returncode, 0)
        self.assertTrue(payload["ok"])
        self.assertEqual(self.role_map(payload)["browser"]["current"], "chromium.desktop")

        sections = parse_mimeapps(desktop_mimeapps)
        self.assertEqual(sections["Default Applications"]["x-scheme-handler/http"], "chromium.desktop")
        self.assertEqual(sections["Default Applications"]["text/html"], "chromium.desktop")
        self.assertEqual(
            sections["Default Applications"]["x-custom/desktop-keep"],
            "chromium.desktop",
        )
        self.assertEqual(
            parse_mimeapps(self.config / "mimeapps.list")["Default Applications"]["x-custom/keep"],
            "firefox.desktop",
        )

        returncode, payload = self.run_cli("list")
        self.assertEqual(returncode, 0)
        self.assertEqual(self.role_map(payload)["browser"]["current"], "chromium.desktop")

    def test_write_failure_returns_json_error(self):
        self.write_app(
            "firefox.desktop",
            "Firefox",
            ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        )
        bad_config = Path(self.temp.name) / "config-is-a-file"
        bad_config.write_text("not a directory\n", encoding="utf-8")
        env = dict(self.env, XDG_CONFIG_HOME=str(bad_config))
        returncode, payload = self.run_cli("set", "browser", "firefox.desktop", env=env)
        self.assertNotEqual(returncode, 0)
        self.assertFalse(payload["ok"])
        self.assertTrue(payload["error"])
        self.assertEqual(bad_config.read_text(encoding="utf-8"), "not a directory\n")


if __name__ == "__main__":
    unittest.main()
