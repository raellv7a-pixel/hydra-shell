import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
COVERAGE_SCRIPT = ROOT / "Scripts/dev/umbriel-coverage.py"


def load_coverage_module():
    spec = importlib.util.spec_from_file_location("umbriel_coverage", COVERAGE_SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


coverage = load_coverage_module()


class UmbrielCoverageEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def spec(self, paths, file_name="evidence.txt", needles=("control", "persist")):
        return {
            "id": "edge-rule",
            "kind": "manual",
            "summary": "edge evidence",
            "paths": list(paths),
            "sources": [{"file": file_name, "needles": list(needles)}],
        }

    def test_missing_needle_or_file_fails_closed(self):
        source = self.root / "evidence.txt"
        source.write_text("control only\n", encoding="utf-8")
        options = {"output.<name>.hdr": {}, "output.<name>.vrr": {}}

        verified, matches, warnings = coverage.verify_manual_evidence(
            [self.spec(["output.<name>.hdr"], file_name=str(source))], options)
        self.assertFalse(verified[0]["verified"])
        self.assertEqual(dict(matches), {})
        self.assertTrue(any("missing needles" in warning for warning in warnings))

        missing = self.root / "missing.txt"
        verified, matches, warnings = coverage.verify_manual_evidence(
            [self.spec(["output.<name>.hdr"], file_name=str(missing))], options)
        self.assertFalse(verified[0]["verified"])
        self.assertEqual(dict(matches), {})
        self.assertTrue(any("missing file" in warning for warning in warnings))

        source.write_text("control persist\n", encoding="utf-8")
        verified, matches, warnings = coverage.verify_manual_evidence(
            [self.spec(["output.<name>.hdr"], file_name=str(source))], options)
        self.assertTrue(verified[0]["verified"])
        self.assertEqual(sorted(matches), ["output.<name>.hdr"])
        self.assertEqual(warnings, [])

    def test_templates_match_exact_schema_paths_only(self):
        source = self.root / "evidence.txt"
        source.write_text("control persist\n", encoding="utf-8")
        options = {
            "output.<name>.hdr": {},
            "output.<name>.vrr": {},
            "output.<name>.layout.mode": {},
        }
        verified, matches, warnings = coverage.verify_manual_evidence(
            [self.spec(["output.<name>.hdr", "output.<name>.layout.mode"], file_name=str(source))],
            options,
        )
        self.assertTrue(verified[0]["verified"])
        self.assertEqual(
            sorted(matches),
            ["output.<name>.hdr", "output.<name>.layout.mode"],
        )
        self.assertEqual(warnings, [])
        self.assertFalse(coverage.template_matches("output.<name>", "output.DP-1.hdr"))
        self.assertFalse(coverage.template_matches("output.<name>.hdr", "output.DP-1.hdr.extra"))

        verified, matches, warnings = coverage.verify_manual_evidence(
            [self.spec(["output.<name>.missing"], file_name=str(source))],
            options,
        )
        self.assertFalse(verified[0]["verified"])
        self.assertEqual(dict(matches), {})
        self.assertTrue(any("no schema path matched" in warning for warning in warnings))

    def audit(self, options, specs):
        device_ui = {
            "source": "test",
            "verified": True,
            "scenarios": {},
            "allowed_by_type": {},
            "unexpected_allowed_not_in_all_fields": [],
            "unexpected_all_fields_not_allowed": [],
            "lines": {},
        }
        filter_result = {
            "excluded_types": sorted(coverage.CONTAINER_TYPES | {"float_or_table", "string_or_table"}),
            "advanced_paths": [],
            "queries": {},
        }
        with patch.object(coverage, "animation_event_keys", return_value=([], None)), \
                patch.object(coverage, "discover_studio_routes", return_value=([], [], [], [])), \
                patch.object(coverage, "parse_device_ui", return_value=device_ui), \
                patch.object(coverage, "manual_evidence_specs", return_value=specs), \
                patch.object(coverage, "run_real_filters", return_value=filter_result):
            return coverage.build_audit(
                {"version": "test", "revision": "test", "options": options},
                {"kind": "test", "value": "inline"},
                "digest",
            )

    def test_former_infrastructure_paths_stay_in_scope_without_evidence(self):
        paths = [
            "include.files", "include.optional.files",
            "drm.ignored_devices", "drm.ignored_pci_addresses",
            "environment.<name>", "general.autostart",
        ]
        options = [
            {"path": path, "type": "string" if path == "environment.<name>" else "string_array"}
            for path in paths
        ]
        report = self.audit(options, [])
        by_path = {record["path"]: record for record in report["paths"]}
        self.assertEqual(
            {path: by_path[path]["category"] for path in paths},
            {path: "no-interface" for path in paths},
        )
        self.assertEqual(report["summary"]["out_of_scope"], 0)
        self.assertEqual(report["out_of_scope_reasons"], {})

    def test_verified_evidence_covers_infrastructure_without_exemptions(self):
        source = self.root / "evidence.txt"
        source.write_text("control persist\n", encoding="utf-8")
        paths = [
            "include.files", "include.optional.files",
            "drm.ignored_devices", "drm.ignored_pci_addresses",
            "environment.<name>", "general.autostart",
        ]
        options = [
            {"path": path, "type": "string" if path == "environment.<name>" else "string_array"}
            for path in paths
        ]
        spec = self.spec(paths, file_name=str(source))
        report = self.audit(options, [spec])
        by_path = {record["path"]: record["category"] for record in report["paths"]}
        self.assertEqual(by_path["environment.<name>"], "dynamic")
        for path in paths:
            if path != "environment.<name>":
                self.assertEqual(by_path[path], "manual")
        self.assertEqual(report["summary"]["covered_non_structural"], len(paths))
        self.assertEqual(report["summary"]["out_of_scope"], 0)
        self.assertEqual(report["warnings"], [])


if __name__ == "__main__":
    unittest.main()
