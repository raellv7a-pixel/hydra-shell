"""Focused guarantees for Hydra settings navigation destinations, indexes and localization."""
import importlib.util
import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SETTINGS_DIR = ROOT / "Modules" / "Panels" / "Settings"
TABS_DIR = SETTINGS_DIR / "Tabs"
TRANSLATIONS = ROOT / "Assets" / "Translations"
INDEX_PATH = ROOT / "Assets" / "settings-search-index.json"
NAVIGATION_JS = ROOT / "Helpers" / "SettingsNavigation.js"
PENDING_JS = SETTINGS_DIR / "SettingsPendingChanges.js"
IPC_SERVICE = ROOT / "Services" / "Control" / "IPCService.qml"


def load_builder():
    spec = importlib.util.spec_from_file_location(
        "hydra_build_settings_search_index",
        ROOT / "Scripts" / "dev" / "build-settings-search-index.py",
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def flat_keys(value, prefix=""):
    result = set()
    for key, item in value.items():
        full = f"{prefix}.{key}" if prefix else key
        if isinstance(item, dict):
            result |= flat_keys(item, full)
        else:
            result.add(full)
    return result


def flatten_translations(value, prefix=""):
    result = {}
    for key, item in value.items():
        full = f"{prefix}.{key}" if prefix else key
        if isinstance(item, dict):
            result.update(flatten_translations(item, full))
        else:
            result[full] = item
    return result


def parse_tab_enum():
    content = (SETTINGS_DIR / "SettingsPanel.qml").read_text()
    match = re.search(r"enum\s+Tab\s*\{(.*?)\}", content, re.S)
    if not match:
        return {}
    names = re.findall(r"^\s*([A-Z]\w*)\s*,?\s*$", match.group(1), re.M)
    return {name: index for index, name in enumerate(names)}


def parse_legacy_tabs():
    content = (SETTINGS_DIR / "SettingsContent.qml").read_text()
    match = re.search(r"legacyUmbrielTabs:\s*\[(.*?)\]", content, re.S)
    if not match:
        return []
    return re.findall(r"SettingsPanel\.Tab\.(\w+)", match.group(1))


def parse_tabs_model(builder, content):
    match = re.search(r"function updateTabsModel\(\)\s*\{", content)
    if not match:
        return []
    func_body = content[match.end():]
    array_match = re.search(r"let\s+newTabs\s*=\s*\[", func_body)
    if not array_match:
        return []
    body = builder._extract_balanced(func_body, array_match.end() - 1, "[", "]")
    if body is None:
        return []
    tabs = []
    for block in builder._split_top_level_objects(body):
        fields = dict(re.findall(r'"(\w+)":\s*"([^"]*)"', block))
        id_match = re.search(r'"id":\s*SettingsPanel\.Tab\.(\w+)', block)
        source_match = re.search(r'"source":\s*(\w+)', block)
        if not fields.get("label") or not source_match:
            continue
        tabs.append({
            "id": id_match.group(1) if id_match else None,
            "label": fields.get("label", ""),
            "section": fields.get("section", ""),
            "icon": fields.get("icon", ""),
            "source": source_match.group(1),
            "umbrielOnly": bool(re.search(r'"umbrielOnly":\s*true', block)),
        })
    return tabs


def parse_ipc_tab_map():
    content = IPC_SERVICE.read_text()
    match = re.search(r"_settingsTabMap:\s*\(\{(.*?)\}\)", content, re.S)
    if not match:
        return {}
    return dict(re.findall(r'"([^"]+)":\s*SettingsPanel\.Tab\.(\w+)', match.group(1)))


def parse_component_instances(builder, content):
    pattern = re.compile(r"Component\s*\{\s*\n\s*id:\s*(\w+)\s*\n\s*([A-Z]\w*)\s*\{")
    components = {}
    for match in pattern.finditer(content):
        comp_id, type_name = match.group(1), match.group(2)
        body = builder._extract_balanced(content, match.end() - 1, "{", "}")
        props = {}
        if body is not None:
            for prop in re.finditer(r'^\s*([A-Za-z_]\w*)\s*:\s*(.+?)\s*$', body, re.M):
                name, raw = prop.group(1), prop.group(2).strip()
                if raw.startswith('"') and raw.endswith('"'):
                    props[name] = raw[1:-1]
                elif raw in ("true", "false"):
                    props[name] = raw == "true"
        components[comp_id] = {"type": type_name, "props": props}
    return components


class SettingsNavigationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.builder = load_builder()
        cls.settings_content = (SETTINGS_DIR / "SettingsContent.qml").read_text()
        cls.mapping_args = cls.builder.build_tab_mappings(cls.settings_content)
        cls.tabs = parse_tabs_model(cls.builder, cls.settings_content)
        cls.components = parse_component_instances(cls.builder, cls.settings_content)
        cls.english = json.loads((TRANSLATIONS / "en.json").read_text())
        cls.portuguese = json.loads((TRANSLATIONS / "pt.json").read_text())
        cls.english_keys = flat_keys(cls.english)
        cls.portuguese_keys = flat_keys(cls.portuguese)

    def all_index_entries(self):
        entries = []
        seen = set()
        for qml_file in sorted(TABS_DIR.rglob("*.qml")):
            for entry in self.builder.extract_entries(
                qml_file,
                *self.mapping_args,
            ):
                if entry["labelKey"] not in seen:
                    seen.add(entry["labelKey"])
                    entries.append(entry)
        return entries

    def test_published_search_index_matches_source_and_destinations_are_localized(self):
        expected = self.all_index_entries()
        published = json.loads(INDEX_PATH.read_text())
        self.assertEqual(published, expected)
        self.assertTrue(published)
        tabs_by_label = {tab["label"]: tab for tab in self.tabs}
        self.assertTrue(tabs_by_label)
        for entry in published:
            with self.subTest(label=entry.get("labelKey")):
                self.assertIn(entry["tabLabel"], tabs_by_label)
                tab = tabs_by_label[entry["tabLabel"]]
                self.assertEqual(entry.get("sectionLabel", ""), tab["section"])
                if tab["umbrielOnly"]:
                    self.assertIn("CompositorService.isUmbriel", entry.get("visibleWhen", []))
                for field in ("labelKey", "subTabLabel", "sectionLabel"):
                    value = entry.get(field)
                    if value:
                        self.assertIn(value, self.english_keys, (entry, field))
                        self.assertIn(value, self.portuguese_keys, (entry, field))
                description = entry.get("descriptionKey")
                if description:
                    self.assertIn(description, self.english_keys, entry)
                    self.assertIn(description, self.portuguese_keys, entry)

    def test_grouped_pages_reveal_matching_group_index_and_labels(self):
        for qml_file in sorted(TABS_DIR.rglob("*.qml")):
            if "NSettingsGroupPage {" not in qml_file.read_text():
                continue
            types, labels, keys = self.builder.get_subtab_info(qml_file)
            self.assertTrue(keys, qml_file)
            self.assertEqual(len(types), len(keys), qml_file)
            self.assertEqual(len(labels), len(keys), qml_file)
            self.assertEqual(len(set(keys)), len(keys), qml_file)
            page_label = None
            for tab in self.tabs:
                component = self.components.get(tab["source"], {})
                if component.get("type") == qml_file.stem:
                    page_label = tab["label"]
                    break
            if not page_label:
                continue
            page_entries = [
                entry
                for entry in self.all_index_entries()
                if entry["tabLabel"] == page_label
            ]
            for entry in page_entries:
                group = entry.get("group")
                if group is not None:
                    self.assertIn(group, keys, entry)
                    index = keys.index(group)
                    self.assertEqual(entry["subTab"], index, entry)
                    self.assertEqual(entry["subTabLabel"], labels[index], entry)

    def test_settings_model_sidebar_categories_and_independent_pages(self):
        tabs = self.tabs
        labels = {tab["label"] for tab in tabs}
        sections = {tab["section"] for tab in tabs if tab["section"]}
        model_keys = labels | sections
        expected_sidebar_keys = {
            "settings.sidebar.global",
            "settings.sidebar.hydra",
            "settings.sidebar.custom",
            "settings.sidebar.input",
            "settings.sidebar.windows",
            "settings.sidebar.keyboard",
            "settings.sidebar.mouse",
            "settings.sidebar.touchpad",
            "settings.sidebar.cursor",
            "settings.sidebar.special",
            "settings.sidebar.focus",
            "settings.sidebar.layout",
            "settings.sidebar.pads",
            "settings.sidebar.effects",
            "settings.sidebar.decoration",
            "settings.sidebar.layers",
            "settings.sidebar.sharing",
            "settings.sidebar.animations",
            "settings.sidebar.shortcuts",
            "settings.sidebar.media",
        }
        self.assertTrue(expected_sidebar_keys <= model_keys, expected_sidebar_keys - model_keys)
        by_label = {tab["label"]: tab for tab in tabs}
        for tab in tabs:
            self.assertTrue(tab["icon"], tab)
        umbriel_labels = {tab["label"] for tab in tabs if tab["section"] == "panels.umbriel.title"}
        self.assertEqual(
            umbriel_labels,
            {"panels.umbriel.general.tab", "settings.sidebar.layers", "studio.tab-diagnostics"},
        )
        for label in (
            "panels.umbriel.tab-overview",
            "panels.umbriel.tab-workspaces",
            "panels.umbriel.tab-switcher",
            "studio.tab-rules",
            "settings.sidebar.layout",
            "settings.sidebar.focus",
            "settings.sidebar.pads",
        ):
            self.assertIn(label, by_label)
            self.assertEqual(by_label[label]["section"], "settings.sidebar.windows")
        for label, section in (
            ("panels.umbriel.tab-corners", "settings.sidebar.shell-interface"),
            ("studio.tab-permissions", "settings.sidebar.session-security"),
            ("settings.sidebar.sharing", "settings.sidebar.session-security"),
            ("settings.sidebar.global", "settings.sidebar.shortcuts"),
            ("settings.sidebar.hydra", "settings.sidebar.shortcuts"),
            ("settings.sidebar.custom", "settings.sidebar.shortcuts"),
            ("settings.sidebar.keyboard", "settings.sidebar.input"),
            ("settings.sidebar.mouse", "settings.sidebar.input"),
            ("settings.sidebar.touchpad", "settings.sidebar.input"),
            ("settings.sidebar.cursor", "settings.sidebar.input"),
            ("settings.sidebar.special", "settings.sidebar.input"),
            ("settings.sidebar.decoration", "common.appearance"),
            ("settings.sidebar.animations", "common.appearance"),
            ("settings.sidebar.effects", "common.appearance"),
        ):
            self.assertIn(label, by_label)
            self.assertEqual(by_label[label]["section"], section)
        for label in (
            "panels.umbriel.general.tab",
            "panels.umbriel.tab-corners",
            "studio.tab-permissions",
            "settings.sidebar.sharing",
            "settings.sidebar.global",
            "settings.sidebar.custom",
            "settings.sidebar.keyboard",
            "settings.sidebar.mouse",
            "settings.sidebar.touchpad",
            "settings.sidebar.cursor",
            "settings.sidebar.special",
            "settings.sidebar.decoration",
            "settings.sidebar.effects",
            "settings.sidebar.layers",
            "studio.tab-diagnostics",
        ):
            self.assertTrue(by_label[label]["umbrielOnly"], label)
        self.assertFalse(by_label["settings.sidebar.hydra"]["umbrielOnly"])
        self.assertFalse(by_label["settings.sidebar.animations"]["umbrielOnly"])
        self.assertNotIn("UmbrielInteraction", {tab["id"] for tab in tabs})
        self.assertNotIn("panels.umbriel.tab-interaction", labels)
        self.assertFalse((TABS_DIR / "Umbriel" / "UmbrielTab.qml").exists())

    def test_multiple_page_instances_map_components_to_real_tabs(self):
        def tabs_for_type(type_name):
            return [
                tab for tab in self.tabs
                if self.components.get(tab["source"], {}).get("type") == type_name
            ]

        input_tabs = {
            tab["label"]: self.components[tab["source"]]["props"]
            for tab in tabs_for_type("UmbrielInputPage")
        }
        expected_devices = {
            "settings.sidebar.keyboard": "keyboard",
            "settings.sidebar.mouse": "mouse",
            "settings.sidebar.touchpad": "touchpad",
            "settings.sidebar.cursor": "cursor",
            "settings.sidebar.special": "special",
        }
        for label, device in expected_devices.items():
            self.assertIn(label, input_tabs)
            self.assertEqual(input_tabs[label].get("device", "keyboard"), device)
        for tab in tabs_for_type("UmbrielInputPage"):
            self.assertEqual(tab["section"], "settings.sidebar.input")
            self.assertTrue(tab["umbrielOnly"])

        keybind_tabs = {
            tab["label"]: self.components[tab["source"]]["props"]
            for tab in tabs_for_type("UmbrielKeybindsPage")
        }
        self.assertIn("settings.sidebar.global", keybind_tabs)
        self.assertIn("settings.sidebar.custom", keybind_tabs)
        self.assertFalse(bool(keybind_tabs["settings.sidebar.global"].get("customOnly", False)))
        self.assertTrue(bool(keybind_tabs["settings.sidebar.custom"].get("customOnly", False)))
        for tab in tabs_for_type("UmbrielKeybindsPage"):
            self.assertEqual(tab["section"], "settings.sidebar.shortcuts")
            self.assertTrue(tab["umbrielOnly"])

        hydra_tabs = tabs_for_type("HydraShortcutsPage")
        self.assertIn("settings.sidebar.hydra", {tab["label"] for tab in hydra_tabs})
        for tab in hydra_tabs:
            self.assertEqual(tab["section"], "settings.sidebar.shortcuts")
            self.assertFalse(tab["umbrielOnly"])

    def test_ipc_tab_map_exposes_umbrielgeneral_and_preserves_legacy_routes(self):
        tab_ids = parse_tab_enum()
        ipc = parse_ipc_tab_map()
        self.assertEqual(ipc.get("umbrielgeneral"), "UmbrielGeneral")
        self.assertIn("UmbrielGeneral", tab_ids)
        general_tab = next(tab for tab in self.tabs if tab["id"] == "UmbrielGeneral")
        self.assertEqual(general_tab["label"], "panels.umbriel.general.tab")
        self.assertEqual(general_tab["section"], "panels.umbriel.title")
        self.assertTrue(general_tab["umbrielOnly"])
        legacy = {
            "umbriel": "Umbriel",
            "umbrielkeybinds": "Umbriel",
            "umbrieloverview": "UmbrielOverview",
            "umbrielworkspaces": "UmbrielWorkspaces",
            "umbrielfocus": "UmbrielFocus",
            "umbrielswitcher": "UmbrielSwitcher",
            "umbrielinteraction": "UmbrielOverview",
            "umbrielcorners": "UmbrielHotCorners",
            "umbrielsharing": "UmbrielSharing",
        }
        for key, expected in legacy.items():
            with self.subTest(key=key):
                self.assertEqual(ipc.get(key), expected)

    def test_default_apps_tab_is_routed_in_system_and_exposed_to_ipc(self):
        tab_ids = parse_tab_enum()
        ipc = parse_ipc_tab_map()
        self.assertEqual(list(tab_ids)[-1], "DefaultApps")
        self.assertEqual(ipc.get("defaultapps"), "DefaultApps")
        tab = next((entry for entry in self.tabs if entry["id"] == "DefaultApps"), None)
        self.assertIsNotNone(tab)
        self.assertEqual(tab["label"], "panels.default-apps.title")
        self.assertEqual(tab["section"], "panels.system.title")
        self.assertEqual(tab["icon"], "apps")
        self.assertFalse(tab["umbrielOnly"])
        self.assertIn(tab["label"], self.english_keys)
        self.assertIn(tab["label"], self.portuguese_keys)

    def test_pending_changes_localization_is_complete_in_en_en_gb_and_pt(self):
        sections = {}
        for language in ("en", "en-GB", "pt"):
            data = json.loads((TRANSLATIONS / f"{language}.json").read_text())
            section = data.get("panels", {}).get("umbriel", {}).get("pending")
            self.assertIsInstance(section, dict, language)
            values = flatten_translations(section)
            for key, value in values.items():
                with self.subTest(language=language, key=key):
                    self.assertIsInstance(value, str)
                    self.assertTrue(value.strip())
            sections[language] = set(values)
        expected = {
            "summary",
            "unknown-area",
            "area.general",
            "area.commands",
            "area.drm",
            "area.environment",
            "area.output",
            "confirm-title",
            "confirm-action",
            "cancel-action",
            "risk.commands",
            "risk.drm",
            "risk.environment",
            "risk.restart",
        }
        for language, keys in sections.items():
            with self.subTest(language=language):
                self.assertEqual(keys, expected)

    def test_umbriel_index_entries_route_to_independent_pages_without_groups(self):
        published = json.loads(INDEX_PATH.read_text())
        by_label = {entry["labelKey"]: entry for entry in published}
        expected = {
            "panels.umbriel.general.behavior-title": ("panels.umbriel.general.tab", "panels.umbriel.title"),
            "panels.umbriel.general.commands-title": ("panels.umbriel.general.tab", "panels.umbriel.title"),
            "panels.umbriel.general.drm-title": ("panels.umbriel.general.tab", "panels.umbriel.title"),
            "panels.umbriel.general.environment-title": ("panels.umbriel.general.tab", "panels.umbriel.title"),
            "studioFields.labels.autostart": ("panels.umbriel.general.tab", "panels.umbriel.title"),
            "panels.umbriel.overview-titles": ("panels.umbriel.tab-overview", "settings.sidebar.windows"),
            "panels.umbriel.overview-close-buttons": ("panels.umbriel.tab-overview", "settings.sidebar.windows"),
            "panels.umbriel.overview-right-button-pan": ("panels.umbriel.tab-overview", "settings.sidebar.windows"),
            "panels.umbriel.overview-spread-workspace-strip": ("panels.umbriel.tab-overview", "settings.sidebar.windows"),
            "panels.umbriel.overview-spread-all-workspaces": ("panels.umbriel.tab-overview", "settings.sidebar.windows"),
            "panels.umbriel.overview-spread-all-outputs": ("panels.umbriel.tab-overview", "settings.sidebar.windows"),
            "panels.umbriel.workspaces-empty-above": ("panels.umbriel.tab-workspaces", "settings.sidebar.windows"),
            "panels.umbriel.workspaces-back-and-forth": ("panels.umbriel.tab-workspaces", "settings.sidebar.windows"),
            "panels.umbriel.workspaces-cross-output": ("panels.umbriel.tab-workspaces", "settings.sidebar.windows"),
            "panels.umbriel.focus-follows-mouse": ("settings.sidebar.focus", "settings.sidebar.windows"),
            "panels.umbriel.focus-hover-raises": ("settings.sidebar.focus", "settings.sidebar.windows"),
            "panels.umbriel.focus-hover-raise-delay": ("settings.sidebar.focus", "settings.sidebar.windows"),
            "panels.umbriel.focus-refocus-raises": ("settings.sidebar.focus", "settings.sidebar.windows"),
            "panels.umbriel.focus-max-scroll-enabled": ("settings.sidebar.focus", "settings.sidebar.windows"),
            "panels.umbriel.type-to-launch": ("panels.umbriel.tab-overview", "settings.sidebar.windows"),
            "panels.umbriel.submap-indicator": ("panels.osd.title", "settings.sidebar.shell-interface"),
            "studioPadGuide.create-title": ("settings.sidebar.pads", "settings.sidebar.windows"),
        }
        for label_key, (tab_label, section_label) in expected.items():
            with self.subTest(label=label_key):
                entry = by_label.get(label_key)
                self.assertIsNotNone(entry)
                self.assertEqual(entry["tabLabel"], tab_label)
                self.assertEqual(entry["sectionLabel"], section_label)
                self.assertIn("CompositorService.isUmbriel", entry.get("visibleWhen", []))
                if label_key != "panels.umbriel.submap-indicator":
                    self.assertIsNone(entry["subTab"])
                    self.assertNotIn("group", entry)

    def test_input_page_instances_route_entries_to_matching_device_pages(self):
        published = json.loads(INDEX_PATH.read_text())
        by_label = {}
        for entry in published:
            by_label.setdefault(entry["labelKey"], entry)
        expected = {
            "studioFields.ui.input.keyboardTitle": "settings.sidebar.keyboard",
            "studioFields.ui.input.mouseTitle": "settings.sidebar.mouse",
            "studioFields.ui.input.touchpadTitle": "settings.sidebar.touchpad",
            "studioFields.ui.input.cursorTitle": "settings.sidebar.cursor",
            "studioFields.ui.input.pointerTitle": "settings.sidebar.cursor",
            "studioFields.ui.input.tabletTitle": "settings.sidebar.special",
            "studioFields.ui.input.tabletOutputLabel": "settings.sidebar.special",
            "studioFields.ui.input.touchTitle": "settings.sidebar.special",
            "studioFields.ui.input.touchOutputLabel": "settings.sidebar.special",
        }
        for label_key, tab_label in expected.items():
            with self.subTest(label=label_key):
                entry = by_label.get(label_key)
                self.assertIsNotNone(entry)
                self.assertEqual(entry["tabLabel"], tab_label)
                self.assertEqual(entry.get("sectionLabel", ""), "settings.sidebar.input")
                self.assertIn("CompositorService.isUmbriel", entry.get("visibleWhen", []))

        input_devices = {
            tab["label"]: self.components.get(tab["source"], {}).get("props", {}).get("device", "keyboard")
            for tab in self.tabs
            if self.components.get(tab["source"], {}).get("type") == "UmbrielInputPage"
        }
        for label_key in (
            "studioFields.ui.input.scrollFactorPerAxis",
            "studioFields.ui.input.scrollFactorHorizontal",
            "studioFields.ui.input.scrollFactorUniform",
            "studioFields.ui.input.scrollFactorVertical",
        ):
            with self.subTest(label=label_key):
                entry = by_label.get(label_key)
                self.assertIsNotNone(entry)
                self.assertEqual(entry.get("sectionLabel", ""), "settings.sidebar.input")
                self.assertIn("CompositorService.isUmbriel", entry.get("visibleWhen", []))
                self.assertIn(entry["tabLabel"], {"settings.sidebar.mouse", "settings.sidebar.touchpad"})
                device = input_devices.get(entry["tabLabel"], "keyboard")
                self.assertIn(device, {"mouse", "touchpad"})
                self.assertNotEqual(device, "keyboard")

    def test_shared_keybinds_card_and_hydra_entries_route_to_shortcuts(self):
        published = json.loads(INDEX_PATH.read_text())
        by_label = {}
        for entry in published:
            by_label.setdefault(entry["labelKey"], entry)

        search_entry = by_label.get("panels.umbriel.keybind-search")
        self.assertIsNotNone(search_entry)
        self.assertIn(search_entry["tabLabel"], {"settings.sidebar.global", "settings.sidebar.custom"})
        self.assertEqual(search_entry.get("sectionLabel", ""), "settings.sidebar.shortcuts")
        self.assertIn("CompositorService.isUmbriel", search_entry.get("visibleWhen", []))

        for label_key in (
            "panels.general.keybinds-title",
            "panels.general.keybinds-up",
        ):
            with self.subTest(label=label_key):
                keybinds_entry = by_label.get(label_key)
                self.assertIsNotNone(keybinds_entry)
                self.assertEqual(keybinds_entry["tabLabel"], "settings.sidebar.hydra")
                self.assertEqual(keybinds_entry.get("sectionLabel", ""), "settings.sidebar.shortcuts")
                self.assertNotIn("CompositorService.isUmbriel", keybinds_entry.get("visibleWhen", []))

    def test_animation_page_groups_and_visibility_flags(self):
        published = json.loads(INDEX_PATH.read_text())
        by_label = {}
        for entry in published:
            by_label.setdefault(entry["labelKey"], entry)

        shell_entry = by_label.get("panels.user-interface.animation-disable-label")
        self.assertIsNotNone(shell_entry)
        self.assertEqual(shell_entry["tabLabel"], "settings.sidebar.animations")
        self.assertEqual(shell_entry.get("sectionLabel", ""), "common.appearance")
        self.assertEqual(shell_entry.get("group"), "shell")
        self.assertEqual(shell_entry.get("subTabLabel"), "settings.sidebar.motion-shell")
        self.assertNotIn("CompositorService.isUmbriel", shell_entry.get("visibleWhen", []))

        general_entry = by_label.get("studioFields.ui.animation.masterTitle")
        self.assertIsNotNone(general_entry)
        self.assertEqual(general_entry["tabLabel"], "settings.sidebar.animations")
        self.assertEqual(general_entry.get("sectionLabel", ""), "common.appearance")
        self.assertEqual(general_entry.get("group"), "general")
        self.assertEqual(general_entry.get("subTabLabel"), "settings.sidebar.motion-general")
        self.assertIn("CompositorService.isUmbriel", general_entry.get("visibleWhen", []))

        outside = [
            entry for entry in published
            if entry.get("sectionLabel", "") != "panels.umbriel.title"
        ]
        self.assertTrue(any("CompositorService.isUmbriel" in entry.get("visibleWhen", []) for entry in outside))
        self.assertTrue(any("CompositorService.isUmbriel" not in entry.get("visibleWhen", []) for entry in outside))

    def test_en_pt_translation_keys_match_and_settings_keys_exist(self):
        self.assertEqual(self.english_keys, self.portuguese_keys)
        key_pattern = re.compile(
            r'"((?:panels|settings|common|setup|toast|tooltips|positions|launcher-home|'
            r'system-monitor|session-menu|placeholders|actions|weather|system|lock-screen)'
            r'\.[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)*)"'
        )
        files = list((SETTINGS_DIR).rglob("*.qml"))
        files += list((ROOT / "Widgets").glob("NSettings*.qml"))
        files += list((ROOT / "Services" / "Compositor").glob("Umbriel*.qml"))
        files.append(ROOT / "Modules" / "Panels" / "Launcher" / "Providers" / "SettingsProvider.qml")
        missing = []
        for path in files:
            content = path.read_text()
            for match in key_pattern.finditer(content):
                key = match.group(1)
                if key.endswith((".", "-")):
                    continue
                if key in self.english_keys and key in self.portuguese_keys:
                    continue
                missing.append((path.relative_to(ROOT).as_posix(), key))
        self.assertEqual(missing, [])


@unittest.skipUnless(shutil.which("node"), "Node required to execute the QML JavaScript helper")
class SettingsDestinationTests(unittest.TestCase):
    def run_js(self, path, expression):
        runner = (
            "const fs=require('fs'),vm=require('vm');"
            "const ctx=vm.createContext({});"
            "vm.runInContext(fs.readFileSync(process.argv[1],'utf8').replace(/^\\.pragma library\\s*/,''),ctx);"
            "console.log(JSON.stringify(vm.runInContext(process.argv[2],ctx)));"
        )
        return json.loads(subprocess.check_output(["node", "-e", runner, str(path), expression], text=True))

    def js(self, expression):
        return self.run_js(NAVIGATION_JS, expression)

    def pending_js(self, expression):
        return self.run_js(PENDING_JS, expression)

    def test_pending_helper_labels_new_studio_domains_and_preserves_existing_areas(self):
        cases = [
            ({"general": {"xwayland": False}}, ["panels.umbriel.pending.area.general"]),
            ({"general": {"autostart": ["/usr/bin/foot"]}}, ["panels.umbriel.pending.area.commands"]),
            ({"events": {"lid_close": "lock"}}, ["panels.umbriel.pending.area.commands"]),
            ({"drm": {"ignored_devices": ["/dev/dri/card1"]}}, ["panels.umbriel.pending.area.drm"]),
            ({"environment": {"QT_SCALE_FACTOR": "1.25"}}, ["panels.umbriel.pending.area.environment"]),
            ({"output": {"DP.2": {"hdr": "on"}}}, ["panels.umbriel.pending.area.output"]),
            (
                {
                    "general": {"autostart": ["/usr/bin/foot"]},
                    "events": {"lid_open": "notify-send up"},
                },
                ["panels.umbriel.pending.area.commands"],
            ),
            ({"appearance": {"shadow": {"enabled": True}}}, ["settings.sidebar.effects"]),
            ({"input": {"keyboard": {"layout": "us"}}}, ["settings.sidebar.keyboard"]),
            ({"layout": {"gaps": 4}}, ["settings.sidebar.layout"]),
        ]
        for draft, expected in cases:
            with self.subTest(draft=draft):
                expression = (
                    "changedAreas({}, "
                    + json.dumps(draft)
                    + ", studioAreaLabels().areas, key => key)"
                )
                self.assertEqual(self.pending_js(expression), expected)
        self.assertEqual(
            self.pending_js(
                "changedAreas({environment: {A: 'one'}}, {}, studioAreaLabels().areas, key => key)"
            ),
            ["panels.umbriel.pending.area.environment"],
        )
        self.assertEqual(
            self.pending_js("changedAreas({}, {layout: {gaps: 4}}, {}, key => key)"),
            [],
        )

    def test_pending_helper_flags_command_and_restart_risks(self):
        cases = [
            ({}, {}, []),
            ({"layout": {"gaps": 4}}, {"layout": {"gaps": 4}}, []),
            ({"general": {"xwayland": False}}, {"general": {"xwayland": True}}, ["restart"]),
            (
                {},
                {"general": {"autostart": ["/usr/bin/foot"]}},
                ["commands", "restart"],
            ),
            ({}, {"events": {"lid_close": "lock"}}, ["commands", "restart"]),
            (
                {},
                {"drm": {"ignored_pci_addresses": ["0000:01:00.0"]}},
                ["drm", "restart"],
            ),
            (
                {},
                {"environment": {"QT_SCALE_FACTOR": "1.25"}},
                ["environment", "restart"],
            ),
            ({}, {"output": {"DP.2": {"hdr": "on"}}}, ["restart"]),
            (
                {"general": {"autostart": ["/usr/bin/foot"]}},
                {},
                ["commands", "restart"],
            ),
        ]
        for committed, draft, expected in cases:
            with self.subTest(draft=draft, committed=committed):
                expression = f"risks({json.dumps(committed)}, {json.dumps(draft)})"
                self.assertEqual(self.pending_js(expression), expected)
        self.assertFalse(self.pending_js("requiresConfirmation({}, {layout: {gaps: 4}})"))
        self.assertTrue(
            self.pending_js("requiresConfirmation({}, {general: {xwayland: false}})")
        )
        self.assertEqual(
            self.pending_js(
                "riskMessageKeys(['commands', 'drm', 'environment', 'restart'])"
            ),
            [
                "panels.umbriel.pending.risk.commands",
                "panels.umbriel.pending.risk.drm",
                "panels.umbriel.pending.risk.environment",
                "panels.umbriel.pending.risk.restart",
            ],
        )

    def test_legacy_umbriel_ipc_routes_keep_old_order_and_other_tabs_unchanged(self):
        tab_ids = parse_tab_enum()
        legacy_names = parse_legacy_tabs()
        self.assertEqual(
            legacy_names,
            ["Umbriel", "UmbrielOverview", "UmbrielSwitcher", "UmbrielOverview",
             "UmbrielHotCorners", "UmbrielSharing"],
        )
        legacy = [tab_ids[name] for name in legacy_names]
        umbriel = tab_ids["Umbriel"]
        self.assertEqual(legacy[3], tab_ids["UmbrielOverview"])
        for index, expected_name in enumerate(legacy_names):
            with self.subTest(index=index):
                expression = f"resolveUmbrielRoute({umbriel}, {index}, {umbriel}, {json.dumps(legacy)})"
                self.assertEqual(self.js(expression), {"tab": tab_ids[expected_name], "subTab": -1})
        self.assertEqual(
            self.js(f"resolveUmbrielRoute({umbriel}, -1, {umbriel}, {json.dumps(legacy)})"),
            {"tab": umbriel, "subTab": -1},
        )
        self.assertEqual(
            self.js(f"resolveUmbrielRoute({umbriel}, 99, {umbriel}, {json.dumps(legacy)})"),
            {"tab": umbriel, "subTab": -1},
        )
        general = tab_ids["General"]
        self.assertEqual(
            self.js(f"resolveUmbrielRoute({general}, 1, {umbriel}, {json.dumps(legacy)})"),
            {"tab": general, "subTab": 1},
        )

    def test_ipc_tab_destination_parses_index_and_normalizes_tab_names(self):
        tab_ids = parse_tab_enum()
        tab_map = {
            "general": tab_ids["General"],
            "umbriel": tab_ids["Umbriel"],
            "userinterface": tab_ids["UserInterface"],
            "wallpaper": tab_ids["Wallpaper"],
            "hydrashortcuts": tab_ids["HydraShortcuts"],
            "visualeffects": tab_ids["VisualEffects"],
        }
        general = tab_ids["General"]
        cases = [
            ("umbriel/1", {"tab": tab_ids["Umbriel"], "subTab": 1}),
            ("user-interface/2", {"tab": tab_ids["UserInterface"], "subTab": 2}),
            ("WALLPAPER", {"tab": tab_ids["Wallpaper"], "subTab": -1}),
            ("wallpaper/", {"tab": tab_ids["Wallpaper"], "subTab": -1}),
            ("wallpaper/bad", {"tab": tab_ids["Wallpaper"], "subTab": -1}),
            ("hydra-shortcuts/2", {"tab": tab_ids["HydraShortcuts"], "subTab": 2}),
            ("VISUAL_EFFECTS", {"tab": tab_ids["VisualEffects"], "subTab": -1}),
            ("unknown/3", {"tab": general, "subTab": 3}),
            ("", {"tab": general, "subTab": -1}),
        ]
        for arg, expected in cases:
            with self.subTest(arg=arg):
                expression = f"parseTabArg({json.dumps(arg)}, {json.dumps(tab_map)}, {general})"
                self.assertEqual(self.js(expression), expected)

    def test_search_destination_resolves_page_label_not_presentation_index(self):
        tabs = [
            {"id": 10, "label": "common.general"},
            {"id": 21, "label": "common.wallpaper"},
            {"id": 23, "label": "panels.umbriel.title"},
        ]
        self.assertEqual(self.js(f"findTabIndexByLabel({json.dumps(tabs)}, 'common.wallpaper')"), 1)
        filtered = [tabs[0], tabs[1]]
        self.assertEqual(self.js(f"findTabIndexById({json.dumps(filtered)}, 21)"), 1)
        self.assertEqual(self.js(f"findTabIndexByLabel({json.dumps(filtered)}, 'panels.umbriel.title')"), -1)

    def test_group_destination_index_skips_unavailable_groups_and_rejects_out_of_range(self):
        groups = [
            {"key": "basics"},
            {"key": "hidden", "available": False},
            {"key": "keybinds"},
        ]
        cases = [(0, "basics"), (1, "keybinds"), (2, ""), (-1, "")]
        for index, expected in cases:
            with self.subTest(index=index):
                expression = f"groupKeyForIndex({json.dumps(groups)}, {index})"
                self.assertEqual(self.js(expression), expected)

    def test_pending_destination_only_matches_target_page(self):
        cases = [(23, 23, True), (23, 10, False), (-1, -1, False), (23, None, False)]
        for pending, page, expected in cases:
            with self.subTest(pending=pending, page=page):
                expression = f"pendingTargetMatches({json.dumps(pending)}, {json.dumps(page)})"
                self.assertEqual(self.js(expression), expected)


    def test_exact_page_search_matches_translated_name_ignoring_case_and_spaces(self):
        pages = [
            {"id": 10, "label": "common.general", "section": ""},
            {"id": 21, "label": "common.wallpaper", "section": "common.appearance"},
            {"id": 23, "label": "panels.umbriel.title", "section": ""},
            {"id": 24, "label": "common.hidden", "section": "", "visible": False},
        ]
        translations = {
            "common.general": "Geral",
            "common.wallpaper": "Papel de parede",
            "panels.umbriel.title": "Umbriel",
            "common.hidden": "Oculto",
            "common.appearance": "Aparência",
        }
        translate = f"key => ({json.dumps(translations)})[key] ?? key"

        for query in ("papel de parede", "PAPEL   DE  PAREDE", "  Papel de Parede "):
            with self.subTest(query=query):
                expression = f"exactPageEntry({json.dumps(query)}, {json.dumps(pages)}, {translate})"
                result = self.js(expression)
                self.assertIsNotNone(result)
                self.assertTrue(result["pageMatch"])
                self.assertEqual(result["labelKey"], "common.wallpaper")
                self.assertEqual(result["tabLabel"], "common.wallpaper")
                self.assertIsNone(result["subTab"])
                self.assertEqual(result["group"], "")

        for query in ("papel", "wallpaper folder", "oculto"):
            with self.subTest(query=query):
                expression = f"exactPageEntry({json.dumps(query)}, {json.dumps(pages)}, {translate})"
                self.assertIsNone(self.js(expression))

        english = f"exactPageEntry('Wallpaper', {json.dumps(pages)}, key => ({json.dumps({**translations, 'common.wallpaper': 'Wallpaper'})})[key] ?? key)"
        self.assertEqual(self.js(english)["tabLabel"], "common.wallpaper")

    def test_exact_page_result_comes_first_and_preserves_option_ranking(self):
        pages = [
            {"id": 10, "label": "common.general", "section": ""},
            {"id": 21, "label": "common.wallpaper", "section": "common.appearance"},
        ]
        translations = {
            "common.general": "Geral",
            "common.wallpaper": "Papel de parede",
            "common.appearance": "Aparência",
            "common.general-tab": "Geral",
        }
        translate = f"key => ({json.dumps(translations)})[key] ?? key"
        options = [
            {"labelKey": "panels.wallpaper.settings-folder-label", "tabLabel": "common.wallpaper", "subTab": 0, "subTabLabel": "common.general-tab", "group": "general"},
            {"labelKey": "panels.wallpaper.look-feel-fill-mode-label", "tabLabel": "common.wallpaper", "subTab": 1, "subTabLabel": "common.look", "group": "look"},
        ]

        expression = f"prependExactPage('papel de parede', {json.dumps(pages)}, {json.dumps(options)}, {translate})"
        results = self.js(expression)
        self.assertTrue(results[0]["pageMatch"])
        self.assertEqual(results[0]["tabLabel"], "common.wallpaper")
        self.assertEqual([item["labelKey"] for item in results[1:]], [item["labelKey"] for item in options])

        option_expression = f"prependExactPage('wallpaper folder', {json.dumps(pages)}, {json.dumps(options)}, {translate})"
        self.assertEqual(self.js(option_expression), options)

        duplicate = options + [{"labelKey": "common.wallpaper", "tabLabel": "common.wallpaper", "subTab": None, "group": ""}]
        deduped_expression = f"prependExactPage('papel de parede', {json.dumps(pages)}, {json.dumps(duplicate)}, {translate})"
        self.assertEqual(len(self.js(deduped_expression)), len(options) + 1)

    def test_exact_translated_label_beats_fuzzy_even_outside_limit_in_pt_and_en(self):
        pages = [
            {"id": 1, "label": "panels.umbriel.tab-overview", "section": "panels.umbriel.title"},
            {"id": 2, "label": "panels.umbriel.tab-workspaces", "section": "panels.umbriel.title"},
        ]
        strip = {
            "labelKey": "panels.umbriel.overview-spread-workspace-strip",
            "tabLabel": "panels.umbriel.tab-overview",
            "subTab": None,
        }
        cross = {
            "labelKey": "panels.umbriel.workspaces-cross-output",
            "tabLabel": "panels.umbriel.tab-workspaces",
            "subTab": None,
        }
        overview_label = {
            "labelKey": "panels.umbriel.keybind-label-umbriel-overview",
            "tabLabel": "panels.umbriel.tab-overview",
            "subTab": None,
        }
        keys = [
            "panels.umbriel.title",
            "panels.umbriel.tab-overview",
            "panels.umbriel.tab-workspaces",
            "panels.umbriel.overview-spread-workspace-strip",
            "panels.umbriel.workspaces-cross-output",
            "panels.umbriel.keybind-label-umbriel-overview",
        ]
        for language in ("en", "pt"):
            translations = flatten_translations(
                json.loads((TRANSLATIONS / f"{language}.json").read_text())
            )
            language_map = {key: translations[key] for key in keys}
            translate = f"key => ({json.dumps(language_map, ensure_ascii=False)})[key] ?? key"
            items = [strip, cross, overview_label]
            exact_label = language_map["panels.umbriel.overview-spread-workspace-strip"]
            for query in (exact_label, exact_label.upper()):
                with self.subTest(language=language, query=query):
                    expression = (
                        f"prependExactMatches({json.dumps(query)}, {json.dumps(pages)}, "
                        f"{json.dumps(items)}, {json.dumps([cross])}, {translate})"
                    )
                    ranked = self.js(expression)
                    self.assertEqual(
                        [entry["labelKey"] for entry in ranked[:2]],
                        [strip["labelKey"], cross["labelKey"]],
                    )
                    self.assertFalse(ranked[0].get("pageMatch", False))

            page_query = language_map["panels.umbriel.tab-overview"]
            with self.subTest(language=language, page=page_query):
                expression = (
                    f"prependExactMatches({json.dumps(page_query)}, {json.dumps(pages)}, "
                    f"{json.dumps(items)}, {json.dumps([cross])}, {translate})"
                )
                ranked = self.js(expression)
                self.assertTrue(ranked[0]["pageMatch"])
                self.assertEqual(ranked[0]["labelKey"], "panels.umbriel.tab-overview")
                self.assertEqual(ranked[1]["labelKey"], overview_label["labelKey"])
                self.assertEqual(ranked[2]["labelKey"], cross["labelKey"])

            hidden_strip = dict(strip, visible=False)
            expression = (
                f"prependExactMatches({json.dumps(exact_label)}, {json.dumps(pages)}, "
                f"{json.dumps([hidden_strip, cross])}, {json.dumps([cross])}, {translate})"
            )
            self.assertEqual(self.js(expression), [cross])

    def test_launcher_page_catalog_matches_settings_pages_and_respects_visibility(self):
        builder = load_builder()
        settings_content = (SETTINGS_DIR / "SettingsContent.qml").read_text()
        model_by_label = {tab["label"]: tab for tab in parse_tabs_model(builder, settings_content)}
        published = json.loads(INDEX_PATH.read_text())
        compact = []
        seen = set()
        for entry in published:
            tab = entry["tabLabel"]
            seen.add(tab)
            self.assertIn(tab, model_by_label)
            compact.append({
                "tab": entry["tab"],
                "tabLabel": tab,
                "sectionLabel": entry.get("sectionLabel", ""),
                "visibleWhen": entry.get("visibleWhen", []),
            })
        self.assertTrue(compact)
        for item in compact:
            self.assertEqual(item["sectionLabel"], model_by_label[item["tabLabel"]]["section"])
        translations = flatten_translations(
            json.loads((TRANSLATIONS / "en.json").read_text())
        )
        language_map = {tab: translations[tab] for tab in seen}
        translate = f"key => ({json.dumps(language_map, ensure_ascii=False)})[key] ?? key"

        pages = self.js(
            f"pagesFromEntries({json.dumps(compact)}, {translate}, entry => true)"
        )
        self.assertEqual(len(pages), len(seen))
        self.assertEqual({page["label"] for page in pages}, seen)
        for page in pages:
            self.assertEqual(page["section"], model_by_label[page["label"]]["section"])
        overview_translation = language_map["panels.umbriel.tab-overview"]
        matched = self.js(
            f"exactPageEntry({json.dumps(overview_translation)}, {json.dumps(pages)}, {translate})"
        )
        self.assertIsNotNone(matched)
        self.assertTrue(matched["pageMatch"])
        self.assertEqual(matched["tabLabel"], "panels.umbriel.tab-overview")

        visible_without_umbriel = (
            "entry => !(entry.visibleWhen || []).includes('CompositorService.isUmbriel')"
        )
        hidden_pages = self.js(
            f"pagesFromEntries({json.dumps(compact)}, {translate}, {visible_without_umbriel})"
        )
        by_label = {page["label"]: page for page in hidden_pages}
        self.assertIn("panels.umbriel.tab-overview", by_label)
        self.assertIn("settings.sidebar.keyboard", by_label)
        self.assertIn("settings.sidebar.hydra", by_label)
        self.assertIn("settings.sidebar.animations", by_label)
        self.assertIn("common.general", by_label)
        self.assertFalse(by_label["panels.umbriel.tab-overview"]["visible"])
        self.assertFalse(by_label["settings.sidebar.keyboard"]["visible"])
        self.assertTrue(by_label["settings.sidebar.hydra"]["visible"])
        self.assertTrue(by_label["settings.sidebar.animations"]["visible"])
        self.assertTrue(by_label["common.general"]["visible"])
        self.assertIsNone(
            self.js(f"exactPageEntry({json.dumps(overview_translation)}, {json.dumps(hidden_pages)}, {translate})")
        )
        hydra_translation = language_map["settings.sidebar.hydra"]
        hydra_match = self.js(
            f"exactPageEntry({json.dumps(hydra_translation)}, {json.dumps(hidden_pages)}, {translate})"
        )
        self.assertIsNotNone(hydra_match)
        self.assertTrue(hydra_match["pageMatch"])
        self.assertEqual(hydra_match["tabLabel"], "settings.sidebar.hydra")

    def test_published_index_entries_resolve_to_real_tab_model_destinations(self):
        builder = load_builder()
        settings_content = (SETTINGS_DIR / "SettingsContent.qml").read_text()
        tabs = parse_tabs_model(builder, settings_content)
        model = [
            {"id": index, "label": tab["label"], "section": tab["section"]}
            for index, tab in enumerate(tabs)
        ]
        published = json.loads(INDEX_PATH.read_text())
        self.assertTrue(published)
        for entry in published:
            with self.subTest(label=entry.get("labelKey")):
                index = self.js(
                    f"findTabIndexByLabel({json.dumps(model)}, {json.dumps(entry['tabLabel'])})"
                )
                self.assertGreaterEqual(index, 0)
                self.assertEqual(model[index]["section"], entry.get("sectionLabel", ""))

    def test_result_path_uses_category_for_page_match_and_full_path_for_options(self):
        pages = [
            {"label": "common.general", "section": ""},
            {"label": "common.wallpaper", "section": "common.appearance"},
        ]
        translations = {
            "common.general": "Geral",
            "common.wallpaper": "Papel de parede",
            "common.appearance": "Aparência",
            "common.look": "Visual",
        }
        translate = f"key => ({json.dumps(translations)})[key] ?? key"
        page = {"labelKey": "common.wallpaper", "tabLabel": "common.wallpaper", "subTab": None, "subTabLabel": None, "pageMatch": True}
        option = {"labelKey": "panels.wallpaper.look-feel-fill-mode-label", "tabLabel": "common.wallpaper", "subTab": 1, "subTabLabel": "common.look", "pageMatch": False}
        general = {"labelKey": "common.general", "tabLabel": "common.general", "subTab": None, "subTabLabel": None, "pageMatch": True}

        self.assertEqual(self.js(f"searchResultPath({json.dumps(page)}, {json.dumps(pages)}, {translate})"), "Aparência")
        self.assertEqual(self.js(f"searchResultPath({json.dumps(option)}, {json.dumps(pages)}, {translate})"), "Aparência › Papel de parede › Visual")
        self.assertEqual(self.js(f"searchResultPath({json.dumps(general)}, {json.dumps(pages)}, {translate})"), "")

if __name__ == "__main__":
    unittest.main()
