"""Pure launcher geometry checks for responsive, content-proportional sizing."""
import json
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
GEOMETRY = ROOT / "Modules/Panels/Launcher/Helpers/LauncherGeometry.js"


def load_geometry():
    source = GEOMETRY.read_text()
    runner = (
        "const fs=require('fs'),vm=require('vm');const ctx=vm.createContext({});"
        "vm.runInContext(fs.readFileSync(process.argv[1],'utf8').replace(/^\\.pragma library\\s*/,''),ctx);"
        "console.log(JSON.stringify(vm.runInContext(process.argv[2],ctx)));"
    )
    return lambda expression: json.loads(
        subprocess.check_output(["node", "-e", runner, str(GEOMETRY), expression], text=True)
    )


@unittest.skipUnless(shutil.which("node"), "Node required for QML geometry helpers")
class LauncherGeometryTests(unittest.TestCase):
    def setUp(self):
        self.js = load_geometry()

    def test_1788_by_948_panels_are_reduced_from_legacy_sizes(self):
        home = self.js("panelWidth(1788, 1, 24, 'default', false)")
        catalog = self.js("panelWidth(1788, 1, 24, 'default', true)")
        catalog_height = self.js("panelHeight(948, 1, 24, 0, 'default', 'catalog')")
        # Legacy home was ~59%/66% wide, catalog ~78%x88% on this display.
        self.assertLess(home, 1060)
        self.assertGreater(home, 700)
        self.assertLess(catalog, 1330)
        self.assertGreater(catalog, home)
        self.assertLess(catalog_height, round(948 * 0.88))
        self.assertGreaterEqual(catalog_height, round(948 * 0.76))
        self.assertLessEqual(self.js("panelWidth(800, 1, 24, 'default', false)"), 800 - 48)
        self.assertLessEqual(self.js("panelWidth(800, 1, 24, 'default', true)"), 800 - 48)

    def test_height_grows_with_content_and_caps_by_mode(self):
        small = self.js("panelHeight(948, 1, 24, 220, 'default', 'home')")
        medium = self.js("panelHeight(948, 1, 24, 420, 'default', 'home')")
        huge = self.js("panelHeight(948, 1, 24, 4000, 'default', 'home')")
        catalog = self.js("panelHeight(948, 1, 24, 4000, 'default', 'catalog')")
        self.assertEqual(small, 220)
        self.assertEqual(medium, 420)
        self.assertGreater(huge, medium)
        self.assertLess(huge, round(948 * 0.80))
        self.assertLessEqual(catalog, round(948 * 0.80))
        self.assertGreaterEqual(huge, round(160))
        self.assertLess(small, medium)
        self.assertGreater(self.js("panelHeight(800, 1, 24, 120, 'default', 'search')"), 120 - 1)
        self.assertLessEqual(self.js("panelHeight(800, 1, 24, 4000, 'default', 'search')"), round(800 * 0.78))

    def test_folder_expansion_is_proportional_to_count(self):
        empty = self.js("folderExpansionHeight(0, 3, 80, 60, 46, 9)")
        one = self.js("folderExpansionHeight(1, 3, 80, 60, 46, 9)")
        many = self.js("folderExpansionHeight(46, 3, 80, 60, 46, 9)")
        self.assertLess(empty, one)
        self.assertLess(one, many)
        self.assertEqual(self.js("expandedRows(46, 3)"), 16)
        self.assertEqual(self.js("expandedRows(0, 3)"), 1)
        self.assertEqual(self.js("expandedRows(5, 0)"), 5)

    def test_density_scaling_preserves_compact_and_comfortable_ordering(self):
        compact = self.js("panelWidth(1788, 1, 24, 'compact', false)")
        default = self.js("panelWidth(1788, 1, 24, 'default', false)")
        comfortable = self.js("panelWidth(1788, 1, 24, 'comfortable', false)")
        self.assertLess(compact, default)
        self.assertLess(default, comfortable)


if __name__ == "__main__":
    unittest.main()
