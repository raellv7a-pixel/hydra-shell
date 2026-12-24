"""Isolated Hydra Intelligence vault, wiring, permissions and delegation tests."""
import importlib.util
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "Scripts/python/hydra_intelligence.py"
INSTALL = ROOT / "Scripts/bash/hydra-intelligence.sh"


class HydraIntelligenceTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.home = self.root / "home"
        self.home.mkdir()
        self.env = dict(os.environ)
        self.env.update({
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.root / "config"),
            "XDG_DATA_HOME": str(self.root / "data"),
            "XDG_CACHE_HOME": str(self.root / "cache"),
            "XDG_STATE_HOME": str(self.root / "state"),
            "PATH": "/usr/bin:/bin",
            "PYTHON": sys.executable,
            "HYDRA_INTELLIGENCE_NO_SYSTEMD": "1",
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
        })
        for key in ("HYDRA_LANG", "HYDRA_INTELLIGENCE_VAULT", "HYDRA_INTELLIGENCE_NO_PROWL"):
            self.env.pop(key, None)
        self.vault = self.root / "data" / "hydra-intelligence"
        self.cli = self.home / ".local/bin/hydra-intelligence"

    def run_python(self, *arguments, script=SCRIPT, env=None):
        return subprocess.run(
            [sys.executable, str(script), *arguments],
            env=env or self.env, capture_output=True, text=True, timeout=60,
        )

    def run_wrapper(self, *arguments):
        return subprocess.run(
            [str(self.cli), *arguments],
            env=self.env, capture_output=True, text=True, timeout=60,
        )

    def run_install(self, command="install"):
        return subprocess.run(
            ["bash", str(INSTALL), command],
            env=self.env, capture_output=True, text=True, timeout=60,
        )

    def json_cli(self, *arguments, expected=0):
        result = self.run_python(*arguments)
        self.assertEqual(result.returncode, expected, result.stderr + result.stdout)
        return json.loads(result.stdout)

    def assert_private_tree(self):
        self.assertEqual(stat.S_IMODE(self.vault.stat().st_mode), 0o700)
        for path in self.vault.rglob("*"):
            if path.is_symlink():
                continue
            if path.is_dir():
                self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o700, path)
            elif path.is_file():
                self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600, path)

    def install(self):
        result = self.run_install("install")
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertTrue(self.cli.is_file())
        self.assertTrue(os.access(self.cli, os.X_OK))
        wrapper = self.cli.read_text()
        self.assertIn('"$@"', wrapper)
        self.assertIn(str(SCRIPT), wrapper)
        units = self.root / "config/systemd/user"
        self.assertTrue((units / "hydra-intelligence.service").is_file())
        self.assertTrue((units / "hydra-intelligence.timer").is_file())
        self.assertIn("index --quiet", (units / "hydra-intelligence.service").read_text())
        self.assertIn("WantedBy=timers.target", (units / "hydra-intelligence.timer").read_text())

    def test_fresh_status_shape_and_install_status_contract(self):
        fresh = self.json_cli("status", "--json")
        self.assertEqual(set(fresh), {"ready", "agents", "vault", "health", "prowl"})
        self.assertFalse(fresh["ready"])
        self.assertEqual([row["id"] for row in fresh["agents"]],
                         ["codex", "omp", "hermes", "claude", "opencode"])
        self.assertTrue(all(set(row) == {"id", "name", "present", "wired"} for row in fresh["agents"]))
        self.assertTrue(all(set(row) == {"name", "ok", "detail"} for row in fresh["health"]))
        self.assertEqual(fresh["vault"], str(self.vault))

        self.install()
        result = self.run_wrapper("status", "--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        status = json.loads(result.stdout)
        self.assertTrue(status["ready"])
        self.assertEqual(status["vault"], str(self.vault))
        self.assertIsInstance(status["prowl"], bool)
        self.assertTrue(all(row["ok"] for row in status["health"]
                            if row["name"] != "tasks"), status["health"])
        self.assertTrue((self.vault / "skills/hydra-intelligence/SKILL.md").is_file())
        self.assertTrue((self.vault / "consent.md").is_file())
        self.assertTrue((self.vault / "journal").is_dir())
        self.assertTrue((self.vault / "docs").is_dir())
        self.assertTrue((self.vault / "personal.md").is_file())
        self.assert_private_tree()

        doctor = self.run_wrapper("doctor")
        self.assertEqual(doctor.returncode, 0, doctor.stderr + doctor.stdout)
        report = json.loads(doctor.stdout)
        self.assertTrue(report["ok"])
        names = {check["name"] for check in report["checks"]}
        self.assertTrue({"vault", "permissions", "inventory", "skill", "consent"} <= names)

    def test_index_preserves_memory_and_tightens_permissions(self):
        vault = self.vault
        vault.mkdir(parents=True)
        (vault / "journal").mkdir()
        (vault / "docs").mkdir()
        (vault / "skills/hydra-intelligence").mkdir(parents=True)
        personal = vault / "personal.md"
        personal.write_text("PERSONAL KEEP\n")
        journal = vault / "journal/2026-01-01.md"
        journal.write_text("DIARY KEEP\n")
        document = vault / "docs/plano.md"
        document.write_text("DOC KEEP\n")
        skill = vault / "skills/hydra-intelligence/SKILL.md"
        skill.write_text("CUSTOM SKILL KEEP\n")
        consent = vault / "consent.md"
        consent.write_text("CONSENT KEEP\n")
        readme = vault / "README.md"
        readme.write_text(
            "PERSONAL README OUTSIDE\n"
            "<!-- hydra-intelligence:inventory:begin -->\nold\n<!-- hydra-intelligence:inventory:end -->\n"
            "TRAILING PERSONAL\n"
        )
        agents = vault / "AGENTS.md"
        agents.write_text("AGENTS OUTSIDE\n")

        os.chmod(personal, 0o644)
        os.chmod(vault / "journal", 0o755)
        result = self.run_python("index", "--quiet")
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(result.stdout, "")
        self.assertEqual(personal.read_text(), "PERSONAL KEEP\n")
        self.assertEqual(journal.read_text(), "DIARY KEEP\n")
        self.assertEqual(document.read_text(), "DOC KEEP\n")
        self.assertEqual(skill.read_text(), "CUSTOM SKILL KEEP\n")
        self.assertEqual(consent.read_text(), "CONSENT KEEP\n")
        readme_text = readme.read_text()
        self.assertIn("PERSONAL README OUTSIDE", readme_text)
        self.assertIn("TRAILING PERSONAL", readme_text)
        self.assertIn("personal.md", readme_text)
        self.assertNotIn("\nold\n", readme_text)
        self.assertIn("AGENTS OUTSIDE", agents.read_text())
        self.assertEqual(agents.read_text().count("hydra-intelligence:agents:begin"), 1)
        self.assert_private_tree()
        readme_before = readme.read_text()
        agents_before = agents.read_text()
        again = self.run_python("index", "--quiet")
        self.assertEqual(again.returncode, 0, again.stderr)
        self.assertEqual(readme.read_text(), readme_before)
        self.assertEqual(agents.read_text(), agents_before)

    def test_wire_and_unwire_are_reversible_and_detect_later_agents(self):
        codex_file = self.home / ".codex/AGENTS.md"
        codex_file.parent.mkdir()
        codex_file.write_text("user codex\n")
        opencode_file = self.root / "config/opencode/AGENTS.md"
        opencode_file.parent.mkdir(parents=True)
        opencode_file.write_text("user opencode\n")

        for agent_id, target, original in (
            ("codex", codex_file, "user codex\n"),
            ("opencode", opencode_file, "user opencode\n"),
        ):
            first = self.json_cli("wire", agent_id)
            self.assertTrue(first["ok"])
            self.assertTrue(first["wired"])
            second = self.json_cli("wire", agent_id)
            self.assertFalse(second["changed"])
            text = target.read_text()
            self.assertEqual(text.count(f"hydra-intelligence:begin id={agent_id}"), 1)
            self.assertIn(original, text)
            status = self.json_cli("status", "--json")
            row = next(item for item in status["agents"] if item["id"] == agent_id)
            self.assertTrue(row["present"])
            self.assertTrue(row["wired"])
            unwired = self.json_cli("unwire", agent_id)
            self.assertTrue(unwired["ok"])
            self.assertFalse(unwired["wired"])
            self.assertEqual(target.read_text(), original)

        # A later-installed agent is detected without re-running install.
        claude_dir = self.home / ".claude"
        claude_dir.mkdir()
        status = self.json_cli("status", "--json")
        claude = next(item for item in status["agents"] if item["id"] == "claude")
        self.assertTrue(claude["present"])
        self.assertFalse(claude["wired"])
        wired = self.json_cli("wire", "claude")
        self.assertTrue(wired["wired"])
        claude_file = claude_dir / "CLAUDE.md"
        self.assertIn("hydra-intelligence:begin id=claude", claude_file.read_text())
        self.json_cli("unwire", "claude")
        self.assertNotIn("hydra-intelligence", claude_file.read_text())

        # Wired target may be created before the agent's own config existed.
        hermes = self.json_cli("wire", "hermes")
        self.assertTrue(hermes["wired"])
        memory = self.home / ".hermes/memories/MEMORY.md"
        self.assertIn("hydra-intelligence:begin id=hermes", memory.read_text())
        self.assertEqual(stat.S_IMODE(memory.stat().st_mode), 0o600)

        invalid = self.run_python("wire", "not-an-agent")
        self.assertNotEqual(invalid.returncode, 0)
        self.assertFalse(json.loads(invalid.stdout)["ok"])

    def test_unwire_refuses_malformed_block(self):
        target = self.home / ".codex/AGENTS.md"
        target.parent.mkdir()
        target.write_text("user\n<!-- hydra-intelligence:begin id=codex -->\nno end\n")
        result = self.run_python("unwire", "codex")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Malformed", json.loads(result.stdout)["error"])
        self.assertEqual(target.read_text(),
                         "user\n<!-- hydra-intelligence:begin id=codex -->\nno end\n")

    def test_rollback_preserves_vault_memory(self):
        self.install()
        personal = self.vault / "personal.md"
        personal.write_text("MEMORY BEFORE ROLLBACK\n")
        journal = self.vault / "journal/day.md"
        journal.write_text("DIARY BEFORE ROLLBACK\n")
        indexed = self.run_python("index", "--quiet")
        self.assertEqual(indexed.returncode, 0, indexed.stderr + indexed.stdout)

        result = self.run_install("rollback")
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertFalse(self.cli.exists())
        units = self.root / "config/systemd/user"
        self.assertFalse((units / "hydra-intelligence.service").exists())
        self.assertFalse((units / "hydra-intelligence.timer").exists())
        self.assertEqual(personal.read_text(), "MEMORY BEFORE ROLLBACK\n")
        self.assertEqual(journal.read_text(), "DIARY BEFORE ROLLBACK\n")
        self.assertTrue((self.vault / "skills/hydra-intelligence/SKILL.md").is_file())
        self.assert_private_tree()

    def test_failed_install_restores_cli_and_keeps_vault(self):
        self.install()
        original_wrapper = self.cli.read_bytes()
        personal = self.vault / "personal.md"
        personal.write_text("KEEP ON FAILURE\n")
        # Force unit installation to fail after the CLI was rewritten.
        config_systemd = self.root / "config/systemd"
        import shutil
        shutil.rmtree(config_systemd)
        config_systemd.write_text("not a directory\n")
        result = self.run_install("install")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.cli.read_bytes(), original_wrapper)
        self.assertEqual(personal.read_text(), "KEEP ON FAILURE\n")
        self.assert_private_tree()

    def test_delegation_contract_uses_pathlib_vault_and_returns_code(self):
        tools = self.root / "tools"
        tools.mkdir()
        script = tools / "hydra_intelligence.py"
        script.write_text(SCRIPT.read_text())
        (tools / "hydra_tasks.py").write_text(textwrap.dedent("""
            import json
            from pathlib import Path

            def run(argv, vault):
                assert isinstance(vault, Path), type(vault)
                print(json.dumps({
                    "delegated": list(argv),
                    "vault": str(vault),
                    "pathlib": True,
                }))
                return 7
        """))
        result = self.run_python("tasks", "--json", script=script)
        self.assertEqual(result.returncode, 7, result.stderr)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["delegated"], ["tasks", "--json"])
        self.assertTrue(payload["pathlib"])
        self.assertEqual(payload["vault"], str(self.vault))

        result = self.run_python("ask", "resumo", "somente", "leitura", script=script)
        self.assertEqual(result.returncode, 7)
        self.assertEqual(json.loads(result.stdout)["delegated"],
                         ["ask", "resumo", "somente", "leitura"])

    def test_optional_prowl_indexes_only_sanitized_public_mirror(self):
        fake_bin = self.root / "bin"
        fake_bin.mkdir()
        log_dir = self.root / "prowl.cwd"
        log_args = self.root / "prowl.args"
        log_files = self.root / "prowl.files"
        fake = fake_bin / "prowl"
        fake.write_text(textwrap.dedent(f"""\
            #!/usr/bin/env bash
            printf '%s\\n' "$PWD" > {log_dir}
            printf '%s\\n' "$*" > {log_args}
            find . -type f -o -type l | sort > {log_files}
            exit 0
        """))
        fake.chmod(0o755)
        env = dict(self.env)
        env["PATH"] = f"{fake_bin}:/usr/bin:/bin"
        result = self.run_python("index", "--quiet", env=env)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

        mirror = self.root / "cache/hydra-intelligence/prowl-source"
        self.assertEqual(log_dir.read_text().strip(), str(mirror))
        self.assertEqual(log_args.read_text().strip(),
                         "init --yes --no-input --integrations none")
        frozen = (log_files.read_text())
        self.assertIn("Scripts/python/hydra_intelligence.py", frozen)
        self.assertNotIn(".prowl/index.db", frozen)
        self.assertNotIn(".beads", frozen)
        self.assertNotIn(str(self.vault), frozen)
        self.assertFalse((self.vault / ".git").exists())

        # Secret-like paths are rejected by the public allowlist.
        spec = importlib.util.spec_from_file_location("hydra_intelligence_under_test", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        for blocked in (".env", "config/.env.local", "keys/server.pem", "id_rsa",
                        "secrets.toml", "credentials.json", ".git/config",
                        ".prowl/index.db", ".beads/metadata.json", "vault/data.db"):
            self.assertFalse(module.public_path_allowed(blocked), blocked)
        for allowed in ("Scripts/python/hydra_intelligence.py", "README.md",
                        ".agents/skills/hydra-intelligence/SKILL.md"):
            self.assertTrue(module.public_path_allowed(allowed), allowed)

        status = self.run_python("status", "--json", env=env)
        self.assertEqual(status.returncode, 0, status.stderr)
        self.assertTrue(json.loads(status.stdout)["prowl"])

    def test_portuguese_locale_is_selected(self):
        env = dict(self.env)
        env["HYDRA_LANG"] = "pt_BR.UTF-8"
        result = self.run_python("--help", env=env)
        self.assertEqual(result.returncode, 0)
        self.assertIn("Uso:", result.stdout)
        self.assertIn("Cofre", result.stdout)


if __name__ == "__main__":
    unittest.main()
