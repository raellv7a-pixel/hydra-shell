import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import tomllib
import unittest


SCRIPTS = Path(__file__).resolve().parents[1]
ROOT = SCRIPTS.parents[1]
SESSION_SCRIPT = ROOT / "Scripts/bash/hydra-session.sh"

FAKE_UMBRIEL = '''#!/usr/bin/env python3
import os, sys, tomllib
from pathlib import Path

args = sys.argv[1:]
if args[:1] == ["--version"]:
    print("umbriel 1.1.0")
    sys.exit(0)
if args[:2] == ["msg", "config-reload"]:
    sys.exit(0)
if args[:2] == ["msg"]:
    sys.exit(0)
if args[:2] == ["config", "validate"]:
    path = None
    if "-c" in args:
        path = Path(args[args.index("-c") + 1])
    else:
        base = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
        path = base / "umbriel/config.toml"
    if not path.exists():
        sys.exit(0)
    try:
        data = tomllib.loads(path.read_text(encoding="utf-8"))
    except Exception as error:
        print(error, file=sys.stderr)
        sys.exit(1)
    def check(node, directory):
        include = node.get("include", {}) if isinstance(node, dict) else {}
        if not isinstance(include, dict):
            return
        lists = []
        if isinstance(include.get("files"), list):
            lists.append(include["files"])
        optional = include.get("optional")
        if isinstance(optional, dict) and isinstance(optional.get("files"), list):
            lists.append(optional["files"])
        for entries in lists:
            for raw in entries:
                target = Path(os.path.expandvars(os.path.expanduser(raw)))
                if not target.is_absolute():
                    target = directory / target
                if not target.is_file():
                    raise FileNotFoundError(str(target))
                check(tomllib.loads(target.read_text(encoding="utf-8")), target.parent)
    reserved = {"XDG_CURRENT_DESKTOP", "XDG_SESSION_DESKTOP", "XDG_SESSION_TYPE",
                "DISPLAY", "WAYLAND_DISPLAY", "UMBRIEL_SOCKET"}
    def check_env(node):
        env = node.get("environment") if isinstance(node, dict) else None
        if isinstance(env, dict) and reserved & set(env):
            raise ValueError("reserved environment key")
    try:
        for path_value in [path]:
            doc = tomllib.loads(path_value.read_text(encoding="utf-8")) if path_value.exists() else {}
            check(doc, path_value.parent)
        # includes are checked for reserved keys too
        def walk_includes(doc, directory):
            check_env(doc)
            inc = doc.get("include", {}) if isinstance(doc, dict) else {}
            if not isinstance(inc, dict):
                return
            lists = []
            if isinstance(inc.get("files"), list):
                lists.append(inc["files"])
            opt = inc.get("optional")
            if isinstance(opt, dict) and isinstance(opt.get("files"), list):
                lists.append(opt["files"])
            for entries in lists:
                for raw in entries:
                    target = Path(os.path.expandvars(os.path.expanduser(raw)))
                    if not target.is_absolute():
                        target = directory / target
                    sub = tomllib.loads(target.read_text(encoding="utf-8"))
                    walk_includes(sub, target.parent)
        walk_includes(data, path.parent)
    except Exception as error:
        print(error, file=sys.stderr)
        sys.exit(1)
    sys.exit(0)
print("started", *args, file=sys.stderr)
sys.exit(0)
'''

FAKE_START_UMBRIEL = '''#!/usr/bin/env bash
printf '%s\\n' "$*" > "$HOME/start-arguments"
env | sort > "$HOME/start-environment"
exit "${START_UMBRIEL_STATUS:-0}"
'''

STUBS = {
    "umbriel": FAKE_UMBRIEL,
    "start-umbriel": FAKE_START_UMBRIEL,
    "qs": "#!/usr/bin/env bash\necho 'Quickshell 0.3.2'\nexit 0\n",
    "kitty": "#!/usr/bin/env bash\nexit 0\n",
    "pkexec": "#!/usr/bin/env bash\nexit 0\n",
    "umbriel-share-picker": "#!/usr/bin/env bash\nexit 0\n",
    "dbus-run-session": '''#!/usr/bin/env bash
[[ "${1:-}" == "--" ]] && shift
export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR:-/tmp}/test-bus"
exec "$@"
''',
    "dbus-update-activation-environment": "#!/usr/bin/env bash\nexit 0\n",
    "systemctl": "#!/usr/bin/env bash\nexit 1\n",
}


class HydraSessionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.home = self.root / "home"
        self.home.mkdir()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        for name, content in STUBS.items():
            path = self.bin / name
            path.write_text(content, encoding="utf-8")
            path.chmod(0o755)
        self.runtime = self.root / "runtime"
        self.runtime.mkdir(mode=0o700)
        self.env = {
            "HOME": str(self.home),
            "USER": "tester",
            "LANG": "C.UTF-8",
            "SHELL": "/bin/bash",
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "XDG_CONFIG_HOME": str(self.home / ".config"),
            "XDG_DATA_HOME": str(self.home / ".local/share"),
            "XDG_STATE_HOME": str(self.home / ".local/state"),
            "XDG_CACHE_HOME": str(self.home / ".cache"),
            "XDG_RUNTIME_DIR": str(self.runtime),
            "XKB_DEFAULT_LAYOUT": "de",
        }
        self.master = self.home / ".config/umbriel/config.toml"

    def run_session(self, *args, env=None, check=True):
        environment = dict(self.env)
        if env:
            environment.update(env)
        result = subprocess.run(
            ["bash", str(SESSION_SCRIPT), *args],
            cwd=str(ROOT), env=environment, capture_output=True, text=True, timeout=60)
        if check and result.returncode != 0:
            self.fail(f"hydra-session.sh {args} failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
        return result

    def write_master(self, text):
        self.master.parent.mkdir(parents=True, exist_ok=True)
        self.master.write_text(text, encoding="utf-8")

    def snapshot(self):
        result = {}
        for path in sorted(self.home.rglob("*")):
            if path.is_file() and not path.is_symlink():
                result[str(path)] = hashlib.sha256(path.read_bytes()).hexdigest()
        return result

    def test_install_is_idempotent_and_doctor_ready(self):
        user_master = (
            '# user config\n'
            '[general]\n'
            'autostart = ["notify-send ready"]\n'
            'show_cheatsheet = false\n'
            '\n'
            '[environment]\n'
            'MY_VAR = "kept"\n'
            '\n'
            '[input.keyboard]\n'
            'layout = "fr"\n'
            'numlock_toggle = false\n'
        )
        self.write_master(user_master)
        self.run_session("install")
        launcher = self.home / ".local/bin/start-hydra"
        self.assertTrue(launcher.is_file() and os.access(launcher, os.X_OK))
        launcher_text = launcher.read_text(encoding="utf-8")
        self.assertIn("XDG_CURRENT_DESKTOP=umbriel", launcher_text)
        self.assertIn("dbus-run-session", launcher_text)
        self.assertIn("--safe", launcher_text)
        desktop = self.home / ".local/share/wayland-sessions/hydra.desktop"
        desktop_text = desktop.read_text(encoding="utf-8")
        self.assertIn("Type=Application", desktop_text)
        self.assertIn(f"Exec={launcher}", desktop_text)
        self.assertIn("DesktopNames=umbriel;Hydra", desktop_text)
        master = tomllib.loads(self.master.read_text(encoding="utf-8"))
        self.assertEqual(master["general"]["show_cheatsheet"], False)
        self.assertIn("notify-send ready", master["general"]["autostart"])
        hydra_starts = [item for item in master["general"]["autostart"]
                        if "hydra-runtime.sh" in item and "exec -p" in item]
        self.assertEqual(len(hydra_starts), 1)
        self.assertEqual(master["environment"]["MY_VAR"], "kept")
        self.assertEqual(master["input"]["keyboard"], {"layout": "fr", "numlock_toggle": False})
        self.assertEqual(master["include"]["files"].count("hydra/keybinds.toml"), 1)
        self.assertEqual(master["include"]["optional"]["files"].count("hydra/session.toml"), 1)
        session_fragment = tomllib.loads((self.home / ".config/umbriel/hydra/session.toml").read_text())
        self.assertNotIn("MY_VAR", session_fragment.get("environment", {}))
        self.assertNotIn("layout", session_fragment.get("input", {}).get("keyboard", {}))
        self.assertIn(str(self.home / ".local/bin"), session_fragment["environment"]["PATH"])
        self.assertEqual(session_fragment["environment"]["TERMINAL"], "kitty")
        portal_prefs = self.home / ".config/xdg-desktop-portal/umbriel-portals.conf"
        self.assertIn("default=umbriel;gtk", portal_prefs.read_text(encoding="utf-8"))
        self.assertIn("org.freedesktop.impl.portal.FileChooser=luciole;gtk", portal_prefs.read_text())
        portal_config = self.home / ".config/xdg-desktop-portal-umbriel/config.toml"
        self.assertIn("hydra_share_picker.py", portal_config.read_text(encoding="utf-8"))
        security = json.loads((self.home / ".config/hydra/security.json").read_text(encoding="utf-8"))
        self.assertIs(security["enabled"], True)

        before = self.snapshot()
        self.run_session("install")
        self.assertEqual(self.snapshot(), before, "second install must not modify any file")

        doctor = self.run_session("doctor", "--json")
        payload = json.loads(doctor.stdout)
        self.assertTrue(payload["ready"])
        self.assertTrue(all(item["ok"] for item in payload["checks"]))
        names = {item["name"] for item in payload["checks"]}
        self.assertTrue({"launcher", "wayland-session", "umbriel-config", "keyboard",
                         "portal-preferences", "portal-picker", "polkit", "dbus",
                         "terminal", "output-recovery"} <= names)

    def test_launcher_environment_and_safe_recovery(self):
        self.run_session("install")
        launcher = self.home / ".local/bin/start-hydra"
        result = subprocess.run([str(launcher)], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.home / "start-arguments").read_text().strip(), "")
        environment = dict(
            line.split("=", 1) for line in (self.home / "start-environment").read_text().splitlines() if "=" in line
        )
        self.assertEqual(environment["XDG_CURRENT_DESKTOP"], "umbriel")
        self.assertEqual(environment["XDG_SESSION_DESKTOP"], "umbriel")
        self.assertEqual(environment["XDG_SESSION_TYPE"], "wayland")
        self.assertEqual(environment["TERMINAL"], "kitty")
        self.assertEqual(environment["XKB_DEFAULT_LAYOUT"], "de")
        self.assertTrue(environment["PATH"].startswith(f"{self.home}/.local/bin:"))
        self.assertTrue((self.home / ".local/state/hydra/session.log").is_file())

        self.write_master("broken = [\n")
        broken = subprocess.run([str(launcher)], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(broken.returncode, 0, broken.stderr)
        args = (self.home / "start-arguments").read_text().strip().split()
        self.assertEqual(args[0], "-c")
        safe_config = tomllib.loads(Path(args[1]).read_text(encoding="utf-8"))
        self.assertEqual(len(safe_config["general"]["autostart"]), 1)
        self.assertIn("hydra-runtime.sh exec -p", safe_config["general"]["autostart"][0])
        self.assertEqual(safe_config["input"]["keyboard"]["layout"], "de")

        explicit = subprocess.run([str(launcher), "--safe"], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(explicit.returncode, 0, explicit.stderr)
        args = (self.home / "start-arguments").read_text().strip().split()
        self.assertEqual(args[0], "-c")
        self.assertNotIn("--safe", args)

    def test_rollback_restores_exactly_and_is_idempotent(self):
        original = '[general]\nautostart = ["notify-send kept"]\nshow_cheatsheet = false\n'
        self.write_master(original)
        portal_prefs = self.home / ".config/xdg-desktop-portal/umbriel-portals.conf"
        portal_prefs.parent.mkdir(parents=True)
        portal_prefs.write_text("# personal\n[preferred]\ndefault=gtk\n", encoding="utf-8")
        security = self.home / ".config/hydra/security.json"
        security.parent.mkdir(parents=True)
        security.write_text('{"enabled": false}\n', encoding="utf-8")
        self.run_session("install")
        self.assertEqual(portal_prefs.read_text(encoding="utf-8"),
                         "# personal\n[preferred]\ndefault=gtk\n")
        self.assertEqual(json.loads(security.read_text(encoding="utf-8")), {"enabled": False})
        self.run_session("rollback")
        self.assertEqual(self.master.read_text(encoding="utf-8"), original)
        for path in (
            self.home / ".local/bin/start-hydra",
            self.home / ".local/share/wayland-sessions/hydra.desktop",
            self.home / ".local/share/applications/umbriel-mimeapps.list",
            self.home / ".config/umbriel/hydra/keybinds.toml",
            self.home / ".config/umbriel/hydra/keybinds.json",
            self.home / ".config/umbriel/hydra/session.toml",
            self.home / ".config/xdg-desktop-portal-umbriel/config.toml",
            self.home / ".local/state/hydra/session.json",
        ):
            self.assertFalse(path.exists(), str(path))
        self.assertEqual(portal_prefs.read_text(encoding="utf-8"),
                         "# personal\n[preferred]\ndefault=gtk\n")
        self.assertEqual(json.loads(security.read_text(encoding="utf-8")), {"enabled": False})
        doctor = self.run_session("doctor", check=False)
        self.assertNotEqual(doctor.returncode, 0)
        after = self.snapshot()
        again = self.run_session("rollback")
        self.assertEqual(again.returncode, 0)
        self.assertEqual(self.snapshot(), after)

    def test_upgrade_preserves_mime_choices_and_edited_portal(self):
        personal = self.home / ".config/mimeapps.list"
        personal.parent.mkdir()
        original = "[Default Applications]\ninode/directory=other.desktop;\n"
        personal.write_text(original)
        self.run_session("install")
        defaults = self.home / ".local/share/applications/umbriel-mimeapps.list"
        self.assertIn("inode/directory=dev.noctalia.luciole.desktop;", defaults.read_text())
        prefs = self.home / ".config/xdg-desktop-portal/umbriel-portals.conf"
        manifest = self.home / ".local/state/hydra/session.json"
        prior = prefs.read_text().replace("FileChooser=luciole;gtk", "FileChooser=gtk")
        prefs.write_text(prior)
        state = json.loads(manifest.read_text())
        state["files"][str(prefs)]["sha256"] = hashlib.sha256(prior.encode()).hexdigest()
        manifest.write_text(json.dumps(state))
        self.run_session("install")
        self.assertIn("FileChooser=luciole;gtk", prefs.read_text())
        prefs.write_text(prior + "# personal\n")
        self.run_session("install")
        self.assertEqual(prefs.read_text(), prior + "# personal\n")
        self.assertEqual(personal.read_text(), original)

    def test_install_refuses_unmanaged_launcher(self):
        launcher = self.home / ".local/bin/start-hydra"
        launcher.parent.mkdir(parents=True)
        launcher.write_text("#!/bin/sh\necho personal\n", encoding="utf-8")
        result = self.run_session("install", check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(launcher.read_text(encoding="utf-8"), "#!/bin/sh\necho personal\n")
        self.assertFalse(self.master.exists())


if __name__ == "__main__":
    unittest.main()
