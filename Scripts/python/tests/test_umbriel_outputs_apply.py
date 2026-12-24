import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import umbriel_config as config


def raw_umbriel_outputs(scale=1.0, transform="normal"):
    return [
        {
            "name": "WL-1", "enabled": True, "scale": 1.0, "transform": "normal",
            "position": {"x": 0, "y": 0},
            "modes": [{"current": True, "width": 1788, "height": 948, "refresh_mhz": 0}],
        },
        {
            "name": "HYDRA-UX", "enabled": True, "scale": scale, "transform": transform,
            "position": {"x": 1788, "y": 0},
            "modes": [{"current": True, "width": 1920, "height": 1080, "refresh_mhz": 60000}],
        },
    ]


def draft_outputs(scale=1.25):
    return [
        {"outputId": "WL-1", "name": "WL-1", "active": True, "disabled": False,
         "width": 1788, "height": 948, "refresh": 0, "x": 0, "y": 0, "scale": 1.0, "transform": "0"},
        {"outputId": "HYDRA-UX", "name": "HYDRA-UX", "active": True, "disabled": False,
         "width": 1920, "height": 1080, "refresh": 60, "x": 1788, "y": 0, "scale": scale, "transform": "0"},
    ]


class OutputMatchTests(unittest.TestCase):
    def test_matches_requested_geometry_after_reload(self):
        self.assertTrue(config.outputs_match_request(draft_outputs(), raw_umbriel_outputs(scale=1.25)))

    def test_detects_scale_position_mode_and_transform_divergence(self):
        self.assertFalse(config.outputs_match_request(draft_outputs(), raw_umbriel_outputs(scale=1.0)))
        moved = raw_umbriel_outputs(scale=1.25)
        moved[1]["position"]["x"] = 1900
        self.assertFalse(config.outputs_match_request(draft_outputs(), moved))
        rotated = raw_umbriel_outputs(scale=1.25, transform="90")
        self.assertFalse(config.outputs_match_request(draft_outputs(), rotated))
        mode = raw_umbriel_outputs(scale=1.25)
        mode[1]["modes"][0]["width"] = 2560
        self.assertFalse(config.outputs_match_request(draft_outputs(), mode))

    def test_tolerances_and_disabled_outputs_match_monitor_geometry(self):
        near = raw_umbriel_outputs(scale=1.2505)
        near[1]["position"]["x"] = 1789
        near[1]["modes"][0]["refresh_mhz"] = 60001
        self.assertTrue(config.outputs_match_request(draft_outputs(), near))
        draft = draft_outputs()
        draft[1]["active"] = False
        self.assertFalse(config.outputs_match_request(draft, raw_umbriel_outputs(scale=1.25)))
        disabled_raw = raw_umbriel_outputs(scale=1.25)
        disabled_raw[1]["enabled"] = False
        self.assertTrue(config.outputs_match_request(draft, disabled_raw))


class IpcTableTests(unittest.TestCase):
    def test_merges_active_output_options_and_preserves_other_outputs(self):
        current = {
            "HYDRA-UX": {"enabled": True, "vrr": "fullscreen", "hdr": "auto", "scale": 1.0,
                         "mode": "1920x1080@60", "position": [1788, 0], "transform": "normal"},
            "DP-9": {"enabled": True, "scale": 1.5, "mode": "2560x1440@144", "position": [0, 1080],
                     "transform": "normal"},
        }
        table = config.outputs_ipc_table(draft_outputs(1.25), current)
        self.assertEqual(table["HYDRA-UX"]["scale"], 1.25)
        self.assertEqual(table["HYDRA-UX"]["vrr"], "fullscreen")
        self.assertEqual(table["HYDRA-UX"]["hdr"], "auto")
        self.assertEqual(table["HYDRA-UX"]["transform"], "normal")
        self.assertEqual(table["WL-1"]["mode"], "1788x948@0")
        self.assertEqual(table["DP-9"]["scale"], 1.5)

    def test_disabled_output_only_flips_enabled_and_keeps_user_options(self):
        current = {"HYDRA-UX": {"enabled": True, "vrr": "fullscreen", "scale": 1.0}}
        draft = draft_outputs()
        draft[1]["active"] = False
        draft[1]["disabled"] = True
        table = config.outputs_ipc_table(draft, current)
        self.assertFalse(table["HYDRA-UX"]["enabled"])
        self.assertEqual(table["HYDRA-UX"]["vrr"], "fullscreen")
        self.assertEqual(table["HYDRA-UX"]["scale"], 1.0)

    def test_rejects_invalid_scale_or_transform(self):
        draft = draft_outputs()
        draft[1]["scale"] = float("nan")
        with self.assertRaises(ValueError) as error:
            config.outputs_ipc_table(draft)
        self.assertIn("Escala inválida", str(error.exception))
        draft = draft_outputs()
        draft[1]["transform"] = "sideways"
        with self.assertRaises(ValueError) as error:
            config.outputs_ipc_table(draft)
        self.assertIn("Transformação Umbriel inválida", str(error.exception))

    def test_toml_inline_serializes_nested_tables_arrays_and_bools(self):
        text = config.toml_inline({"HYDRA-UX": {"enabled": True, "scale": 1.25,
                                               "position": [1788, 0], "mode": "1920x1080@60"}})
        parsed = __import__("tomllib").loads("output = " + text)["output"]
        self.assertEqual(parsed["HYDRA-UX"]["scale"], 1.25)
        self.assertEqual(parsed["HYDRA-UX"]["position"], [1788, 0])
        self.assertTrue(parsed["HYDRA-UX"]["enabled"])


def _run_result(returncode=0, stdout="", stderr=""):
    return subprocess.CompletedProcess([], returncode, stdout=stdout, stderr=stderr)


class EnsureAppliedTests(unittest.TestCase):
    def test_matching_outputs_skip_ipc_write(self):
        with patch.object(config.subprocess, "run", return_value=_run_result(stdout=json.dumps(raw_umbriel_outputs(scale=1.25)))) as run:
            self.assertFalse(config.ensure_outputs_applied(draft_outputs()))
        self.assertEqual(run.call_count, 1)
        self.assertEqual(run.call_args.args[0], ["umbriel", "outputs", "--json"])

    def test_mismatch_applies_merged_table_over_ipc(self):
        state = {"output": None}
        calls = []

        def fake_run(command, **kwargs):
            calls.append(command)
            if command[:2] == ["umbriel", "outputs"]:
                return _run_result(stdout=json.dumps(raw_umbriel_outputs(scale=1.0)))
            if command[:3] == ["umbriel", "config", "get"]:
                return _run_result(1, stderr="error: unknown config key: output\n")
            if command[:3] == ["umbriel", "config", "set"]:
                state["output"] = __import__("tomllib").loads("output = " + command[4])["output"]
                return _run_result()
            raise AssertionError(command)

        with patch.object(config.subprocess, "run", side_effect=fake_run):
            self.assertTrue(config.ensure_outputs_applied(draft_outputs()))
        self.assertEqual([call[:3] for call in calls], [
            ["umbriel", "outputs", "--json"],
            ["umbriel", "config", "get", "output"][:3],
            ["umbriel", "config", "set", "output"][:3],
        ])
        self.assertEqual(state["output"]["HYDRA-UX"]["scale"], 1.25)
        self.assertEqual(state["output"]["WL-1"]["mode"], "1788x948@0")

    def test_failed_reads_and_hotplug_never_replace_active_output_table(self):
        before = _run_result(stdout=json.dumps(raw_umbriel_outputs(scale=1.0)))
        for responses in (
            [_run_result(1, stderr="disconnected")],
            [_run_result(stdout="[]")],
            [_run_result(stdout=json.dumps(raw_umbriel_outputs(scale=1.0)[:1]))],
            [before, _run_result(1, stderr="permission denied")],
            [before, _run_result(stdout="invalid")],
            [before, _run_result(stdout="null")],
        ):
            with self.subTest(responses=responses), patch.object(config.subprocess, "run", side_effect=responses) as run:
                with self.assertRaises(ValueError):
                    config.ensure_outputs_applied(draft_outputs())
                self.assertFalse(any(call.args[0][:3] == ["umbriel", "config", "set"] for call in run.call_args_list))

    def test_config_set_failure_reports_reason(self):
        results = [
            _run_result(stdout=json.dumps(raw_umbriel_outputs(scale=1.0))),
            _run_result(0, stdout="{}"),
            _run_result(1, stderr="error: invalid output mode\n"),
        ]
        with patch.object(config.subprocess, "run", side_effect=results):
            with self.assertRaises(ValueError) as error:
                config.ensure_outputs_applied(draft_outputs())
        self.assertIn("IPC da Umbriel", str(error.exception))
        self.assertIn("invalid output mode", str(error.exception))


class CliFallbackTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.state = self.root / "state.json"
        self.calls = self.root / "calls.log"
        self.active_config = self.root / "active-config.toml"
        self.active_config.write_text("[general]\n")
        self.state.write_text(json.dumps(raw_umbriel_outputs(scale=1.0)))
        fake = self.bin / "umbriel"
        fake.write_text(f'''#!{sys.executable}
import json, os, sys, tomllib
from pathlib import Path
args = sys.argv[1:]
state = Path(os.environ["FAKE_STATE"])
calls = Path(os.environ["FAKE_CALLS"])
with calls.open("a") as log:
    log.write(" ".join(args) + "\\n")
if args[:2] == ["outputs", "--json"]:
    print(state.read_text())
    raise SystemExit(0)
if args[:2] == ["config", "validate"]:
    raise SystemExit(0)
if args[:3] == ["msg", "config-reload"]:
    raise SystemExit(0)
if args[:3] == ["config", "get", "output"]:
    print(os.environ.get("FAKE_OUTPUT_TABLE", "{{}}") if os.environ.get("FAKE_OUTPUT_TABLE") else "")
    if not os.environ.get("FAKE_OUTPUT_TABLE"):
        print("error: unknown config key: output", file=sys.stderr)
        raise SystemExit(1)
    raise SystemExit(0)
if args[:3] == ["config", "set", "output"]:
    if os.environ.get("FAKE_SET_FAIL"):
        print(os.environ["FAKE_SET_FAIL"], file=sys.stderr)
        raise SystemExit(1)
    table = tomllib.loads("output = " + args[3])["output"]
    outputs = json.loads(state.read_text())
    for entry in outputs:
        update = table.get(entry["name"])
        if not update:
            continue
        entry["enabled"] = update.get("enabled", entry["enabled"])
        if update.get("enabled", True):
            entry["scale"] = update["scale"]
            entry["transform"] = update["transform"]
            entry["position"] = {{"x": update["position"][0], "y": update["position"][1]}}
            width, rest = update["mode"].split("x")
            height, refresh = rest.split("@")
            entry["modes"][0]["width"] = int(width)
            entry["modes"][0]["height"] = int(height)
            entry["modes"][0]["refresh_mhz"] = round(float(refresh) * 1000)
    state.write_text(json.dumps(outputs))
    raise SystemExit(0)
print("unexpected: " + " ".join(args), file=sys.stderr)
raise SystemExit(2)
''')
        fake.chmod(fake.stat().st_mode | stat.S_IEXEC)
        self.env = {
            **os.environ,
            "PATH": str(self.bin) + os.pathsep + os.environ.get("PATH", ""),
            "HOME": str(self.root / "home"),
            "XDG_CONFIG_HOME": str(self.root / "shell-config"),
            "FAKE_STATE": str(self.state),
            "FAKE_CALLS": str(self.calls),
            "PYTHONDONTWRITEBYTECODE": "1",
        }
        config_dir = Path(self.env["XDG_CONFIG_HOME"]) / "umbriel"
        config_dir.mkdir(parents=True)
        (config_dir / "config.toml").write_text("[general]\n")

    def run_cli(self, draft, extra_env=None):
        env = dict(self.env)
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            [sys.executable, str(SCRIPTS / "umbriel_config.py"), "outputs", json.dumps(draft)],
            env=env, capture_output=True, text=True)

    def test_wrong_shell_config_root_falls_back_to_ipc_and_rolls_back(self):
        applied = self.run_cli(draft_outputs(1.25))
        self.assertEqual(applied.returncode, 0, applied.stderr)
        outputs = json.loads(self.state.read_text())
        self.assertEqual(outputs[1]["scale"], 1.25)
        self.assertIn("config set output", self.calls.read_text())
        restored = self.run_cli(draft_outputs(1.0))
        self.assertEqual(restored.returncode, 0, restored.stderr)
        outputs = json.loads(self.state.read_text())
        self.assertEqual(outputs[1]["scale"], 1.0)

    def test_matching_compositor_state_does_not_create_runtime_override(self):
        self.state.write_text(json.dumps(raw_umbriel_outputs(scale=1.25)))
        result = self.run_cli(draft_outputs(1.25))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("config set output", self.calls.read_text())

    def test_ipc_failure_is_reported_with_reason(self):
        result = self.run_cli(draft_outputs(1.25), {"FAKE_SET_FAIL": "error: invalid output mode"})
        self.assertEqual(result.returncode, 1)
        self.assertIn("invalid output mode", result.stderr)


if __name__ == "__main__":
    unittest.main()
