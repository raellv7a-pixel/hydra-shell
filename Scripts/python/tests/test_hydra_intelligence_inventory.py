"""Isolated tests for real system inventory maps in the Hydra vault."""
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "Scripts/python/hydra_intelligence.py"
sys.path.insert(0, str(ROOT / "Scripts/python"))

import hydra_inventory  # noqa: E402


class SystemInventoryMapTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.home = self.root / "home"
        self.home.mkdir()
        self.sysroot = self.root / "sysroot"
        self.repo = self.root / "repo"
        self.vault = self.root / "data/hydra-intelligence"
        self.env = {
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.root / "config"),
            "XDG_DATA_HOME": str(self.root / "data"),
            "XDG_STATE_HOME": str(self.root / "state"),
            "XDG_CACHE_HOME": str(self.root / "cache"),
            "PATH": str(self.root / "empty-bin"),
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
            "UMBRIEL_SOCKET": "wayland-umbriel-test",
            "XDG_CURRENT_DESKTOP": "Hydra",
            "XDG_SESSION_DESKTOP": "umbriel",
        }
        (self.root / "empty-bin").mkdir()
        self.make_fake_system()
        self.make_fake_repo()
        self.make_desktop_state()

    def write(self, path: Path, text: str):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def make_fake_system(self):
        root = self.sysroot
        self.write(root / "etc/os-release",
                   'PRETTY_NAME="Hydra Test Linux"\nID=hydratest\nVERSION_ID="1"\n')
        self.write(root / "proc/sys/kernel/osrelease", "6.12.0-test\n")
        self.write(root / "proc/version", "Linux version 6.12.0-test (test@hydra)\n")
        self.write(root / "proc/cpuinfo",
                   "processor\t: 0\nvendor_id\t: HydraVendor\nmodel name\t: Hydra Test CPU\n"
                   "cpu cores\t: 4\ncache size\t: 2048 KB\n\n"
                   "processor\t: 1\nmodel name\t: Hydra Test CPU\n")
        self.write(root / "proc/meminfo",
                   "MemTotal:       16777216 kB\nMemAvailable:    8388608 kB\n"
                   "SwapTotal:       2097152 kB\nSwapFree:        1048576 kB\n")
        self.write(root / "proc/uptime", "12345.00 999.00\n")
        card = root / "sys/class/drm/card0/device"
        self.write(card / "vendor", "0x10de\n")
        self.write(card / "device", "0x1234\n")
        self.write(card / "product_name", "Hydra Test GPU\n")
        self.write(card / "mem_info_vram_total", str(8 * 1024 ** 3))
        connector = root / "sys/class/drm/card0-DP-1"
        self.write(connector / "status", "connected\n")
        self.write(connector / "enabled", "enabled\n")
        self.write(connector / "modes", "1920x1080\n1024x768\n")
        self.write(connector / "edid", "edid-bytes")
        self.write(root / "var/lib/pacman/local/hydra-shell-1.2.3-1/desc",
                   "%NAME%\nhydra-shell\n\n%VERSION%\n1.2.3-1\n")
        self.write(root / "usr/lib/systemd/system/hydra-custom.service", "[Unit]\n")
        self.write(root / "usr/lib/xdg-desktop-portal/xdg-desktop-portal-umbriel", "")
        self.write(root / "usr/share/xdg-desktop-portal/portals/umbriel.portal", "[portal]\n")
        self.write(root / "var/log/journal/readme", "journal metadata")

    def make_fake_repo(self):
        self.write(self.repo / ".git/HEAD", "ref: refs/heads/test-branch\n")
        self.write(self.repo / ".git/refs/heads/test-branch", "a" * 40 + "\n")
        self.write(self.repo / "shell.qml", "// hydra\n")
        self.write(self.repo / "Scripts/python/hydra_intelligence.py", "# intelligence\n")
        self.write(self.repo / "Scripts/python/hydra_inventory.py", "# inventory\n")
        self.write(self.repo / "Scripts/python/hydra_tasks.py", "# tasks\n")
        self.write(self.repo / ".agents/skills/hydra-intelligence/SKILL.md", "# skill\n")
        self.write(self.repo / ".gitignore", ".prowl/\n")
        self.write(self.repo / ".bash_history", "HISTORY_SECRET_SHOULD_NOT_APPEAR\n")
        self.write(self.repo / ".env", "ENV_SECRET_SHOULD_NOT_APPEAR=1\n")
        self.write(self.repo / ".ssh/id_rsa", "SSH_SECRET_SHOULD_NOT_APPEAR\n")
        self.write(self.repo / "credentials.json", "CREDENTIAL_SECRET_SHOULD_NOT_APPEAR\n")

    def make_desktop_state(self):
        config = Path(self.env["XDG_CONFIG_HOME"])
        state = Path(self.env["XDG_STATE_HOME"])
        self.write(config / "umbriel/config.toml", "active = true\n")
        self.write(config / "umbriel/.env", "CONFIG_ENV_SECRET_SHOULD_NOT_APPEAR=1\n")
        self.write(config / "umbriel/credentials.json", "CONFIG_CREDENTIAL_SECRET_SHOULD_NOT_APPEAR\n")
        self.write(config / "xdg-desktop-portal-umbriel/config.toml", 'portals = ["umbriel"]\n')
        self.write(config / "systemd/user/hydra-intelligence.service", "[Service]\n")
        self.write(config / "systemd/user/hydra-intelligence.timer", "[Timer]\n")
        (config / "hypr/hydra-shell-backup-test").mkdir(parents=True)
        (config / "quickshell").mkdir(parents=True)
        (config / "quickshell/hydra-shell").symlink_to(self.repo)
        self.write(state / "hydra/last.log", "LOG_CONTENT_SECRET_SHOULD_NOT_APPEAR\n")
        cli = self.home / ".local/bin/hydra-intelligence"
        self.write(cli, "#!/usr/bin/env bash\nexec python3 "
                        f"{self.repo / 'Scripts/python/hydra_intelligence.py'} \"$@\"\n")
        cli.chmod(0o755)

    def generate(self):
        return hydra_inventory.generate_maps(
            self.vault, repo_root=self.repo, env=self.env, root=self.sysroot)

    def all_text(self):
        return "\n".join(path.read_text() for path in (self.vault / "docs").glob("*.md"))

    def test_generates_complete_private_maps_and_excludes_secrets_and_history(self):
        generated = self.generate()
        self.assertEqual(set(generated), set(hydra_inventory.MAP_KEYS))
        self.assertEqual(stat.S_IMODE(self.vault.stat().st_mode), 0o700)
        self.assertEqual(stat.S_IMODE((self.vault / "docs").stat().st_mode), 0o700)
        for key in hydra_inventory.MAP_KEYS:
            path = self.vault / "docs" / f"{key}.md"
            self.assertTrue(path.is_file(), key)
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600, key)

        system = (self.vault / "docs/system.md").read_text()
        self.assertIn("Hydra Test Linux", system)
        self.assertIn("6.12.0-test", system)
        self.assertIn("Hydra Test CPU", system)
        self.assertIn("Total: 16.00 GiB", system)
        self.assertIn("Hydra Test GPU", system)
        self.assertIn("DP-1", system)
        self.assertIn("connected", system)
        self.assertIn("1920x1080", system)
        packages = (self.vault / "docs/packages.md").read_text()
        self.assertIn("`hydra-shell` `1.2.3-1`", packages)
        self.assertIn("Installed packages: 1", packages)
        services = (self.vault / "docs/services.md").read_text()
        self.assertIn("hydra-custom.service", services)
        self.assertIn("hydra-intelligence.timer: present", services)
        desktop = (self.vault / "docs/desktop.md").read_text()
        self.assertIn("UMBRIEL_SOCKET", desktop)
        self.assertIn(str(Path(self.env["XDG_CONFIG_HOME"]) / "umbriel/config.toml"), desktop)
        self.assertIn("xdg-desktop-portal-umbriel", desktop)
        ownership = (self.vault / "docs/ownership.md").read_text()
        self.assertIn(str(Path(self.env["XDG_CONFIG_HOME"]) / "umbriel/config.toml"), ownership)
        self.assertIn(str(self.vault), ownership)
        logs = (self.vault / "docs/logs.md").read_text()
        self.assertIn(str(Path(self.env["XDG_STATE_HOME"]) / "hydra/last.log"), logs)
        self.assertIn("hydra-shell-backup-test", logs)
        self.assertIn("rollback", logs)
        self.assertIn("install.sh --rollback", logs)
        sources = (self.vault / "docs/sources.md").read_text()
        self.assertIn("a" * 40, sources)
        self.assertIn("test-branch", sources)
        self.assertIn("development checkout is the active shell", sources)
        self.assertIn("installed CLI points to this checkout", sources)
        self.assertIn("digest", sources.lower())

        combined = self.all_text()
        for forbidden in (
            "HISTORY_SECRET_SHOULD_NOT_APPEAR",
            "ENV_SECRET_SHOULD_NOT_APPEAR",
            "SSH_SECRET_SHOULD_NOT_APPEAR",
            "CREDENTIAL_SECRET_SHOULD_NOT_APPEAR",
            "CONFIG_ENV_SECRET_SHOULD_NOT_APPEAR",
            "CONFIG_CREDENTIAL_SECRET_SHOULD_NOT_APPEAR",
            "LOG_CONTENT_SECRET_SHOULD_NOT_APPEAR",
        ):
            self.assertNotIn(forbidden, combined)

    def test_reindex_preserves_manual_text_and_refreshes_managed_section(self):
        self.generate()
        system = self.vault / "docs/system.md"
        begin, end = hydra_inventory.map_markers("system")
        original = system.read_text()
        edited = original + "\nMy durable manual note.\n"
        edited = edited.replace(f"{begin}\n", f"{begin}\nold generated line\n", 1)
        system.write_text(edited)
        os.chmod(system, 0o644)
        self.generate()
        refreshed = system.read_text()
        self.assertIn("My durable manual note.", refreshed)
        self.assertNotIn("old generated line", refreshed)
        self.assertIn("Hydra Test Linux", refreshed)
        self.assertEqual(stat.S_IMODE(system.stat().st_mode), 0o600)

    def test_cli_index_wires_maps_into_agents_and_health_liveness_is_offline_safe(self):
        env = dict(self.env)
        env.update({
            "HYDRA_INTELLIGENCE_VAULT": str(self.vault),
            "HYDRA_INVENTORY_SYSROOT": str(self.sysroot),
            "HYDRA_INTELLIGENCE_NO_PROWL": "1",
            "HYDRA_INTELLIGENCE_NO_SYSTEMD": "1",
        })
        result = subprocess.run([sys.executable, str(SCRIPT), "index", "--quiet"],
                                env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

        vault_agents = (self.vault / "AGENTS.md").read_text()
        self.assertIn("docs/system.md", vault_agents)
        self.assertIn("docs/sources.md", vault_agents)
        self.assertIn("docs/system.md", (self.vault / "README.md").read_text())

        codex_file = self.home / ".codex/AGENTS.md"
        codex_file.parent.mkdir()
        codex_file.write_text("user codex text\n")
        wired = subprocess.run([sys.executable, str(SCRIPT), "wire", "codex"],
                               env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(wired.returncode, 0, wired.stderr + wired.stdout)
        wire_text = codex_file.read_text()
        self.assertIn("user codex text", wire_text)
        self.assertIn("hydra-intelligence:begin id=codex", wire_text)
        self.assertIn("docs/system.md", wire_text)
        self.assertIn("docs/packages.md", wire_text)

        status = subprocess.run([sys.executable, str(SCRIPT), "status", "--json"],
                                env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(status.returncode, 0, status.stderr + status.stdout)
        payload = json.loads(status.stdout)
        self.assertTrue(payload["ready"], payload)
        checks = {row["name"]: row for row in payload["health"]}
        self.assertTrue(checks["maps"]["ok"], checks["maps"])
        self.assertTrue(checks["liveness"]["ok"], checks["liveness"])
        self.assertIn("offline", checks["liveness"]["detail"].lower())

        # A later-installed agent is detected on the next update without reinstall.
        (self.home / ".claude").mkdir()
        again = subprocess.run([sys.executable, str(SCRIPT), "index", "--quiet"],
                               env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(again.returncode, 0, again.stderr + again.stdout)
        readme = (self.vault / "README.md").read_text()
        self.assertIn("claude", readme)

        doctor = subprocess.run([sys.executable, str(SCRIPT), "doctor", "--json"],
                                env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(doctor.returncode, 0, doctor.stderr + doctor.stdout)
        report = json.loads(doctor.stdout)
        names = {row["name"] for row in report["checks"]}
        self.assertTrue({"maps", "liveness"} <= names)


class ProwlMirrorIsolationTests(unittest.TestCase):
    def test_mirror_copies_instead_of_hardlinking_and_skips_secret_and_history(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location("hydra_intelligence_mirror_test", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        repo = root / "repo"
        mirror = root / "mirror"
        repo.mkdir()
        (repo / ".gitignore").write_text(".prowl/\n")
        (repo / "AGENTS.md").write_text("# agents\n")
        (repo / "Scripts/python").mkdir(parents=True)
        (repo / "Scripts/python/hydra_intelligence.py").write_text("# code\n")
        (repo / ".env").write_text("SECRET=1\n")
        (repo / ".bash_history").write_text("history secret\n")
        (repo / ".ssh").mkdir()
        (repo / ".ssh/id_rsa").write_text("key\n")
        (repo / "credentials.json").write_text("secret\n")
        (repo / ".prowl").mkdir()
        (repo / ".prowl/index.db").write_text("secret-index\n")

        count = module.sync_public_mirror(repo, mirror)
        self.assertEqual(count, 3)
        self.assertTrue((mirror / ".gitignore").is_file())
        self.assertTrue((mirror / "AGENTS.md").is_file())
        self.assertTrue((mirror / "Scripts/python/hydra_intelligence.py").is_file())
        self.assertFalse((mirror / ".env").exists())
        self.assertFalse((mirror / ".bash_history").exists())
        self.assertFalse((mirror / ".ssh").exists())
        self.assertFalse((mirror / "credentials.json").exists())
        self.assertFalse((mirror / ".prowl/index.db").exists())
        # Prowl may rewrite .gitignore or instruction files; the source must never change.
        self.assertNotEqual((repo / ".gitignore").stat().st_ino,
                            (mirror / ".gitignore").stat().st_ino)
        self.assertNotEqual((repo / "AGENTS.md").stat().st_ino,
                            (mirror / "AGENTS.md").stat().st_ino)
        (mirror / ".gitignore").write_text("mutated mirror only\n")
        self.assertEqual((repo / ".gitignore").read_text(), ".prowl/\n")

        for blocked in (".env", ".bash_history", "fish_history", "notes_history",
                        "id_rsa", "credentials.json", ".git/config"):
            self.assertFalse(module.public_path_allowed(blocked), blocked)


if __name__ == "__main__":
    unittest.main()
