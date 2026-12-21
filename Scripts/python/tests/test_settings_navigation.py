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


class SettingsNavigationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.builder = load_builder()
        cls.settings_content = (SETTINGS_DIR / "SettingsContent.qml").read_text()
        (
            cls.type_to_index,
            cls.type_to_label,
            cls.type_to_section,
        ) = cls.builder.build_tab_mappings(cls.settings_content)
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
                self.type_to_index,
                self.type_to_label,
                self.type_to_section,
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
        labels = set(self.type_to_label.values())
        for entry in published:
            self.assertIn(entry["tabLabel"], labels)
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
            if qml_file.parent == TABS_DIR:
                page_type = qml_file.stem
            else:
                page_type = f"{qml_file.parent.name}Tab"
            page_label = self.type_to_label.get(page_type)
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

    def test_umbriel_is_an_expandable_category_of_independent_pages(self):
        tabs = self.builder.parse_tabs_model_order(self.settings_content)
        entries = [item for item in tabs if item[2] == "panels.umbriel.title"]
        self.assertEqual(
            [label for _, label, _ in entries],
            [
                "panels.umbriel.tab-keybinds",
                "panels.umbriel.tab-overview",
                "panels.umbriel.tab-workspaces",
                "panels.umbriel.tab-focus",
                "panels.umbriel.tab-switcher",
                "panels.umbriel.tab-interaction",
                "panels.umbriel.tab-corners",
                "panels.umbriel.tab-sharing",
                "studio.tab-layout",
                "studio.tab-input",
                "studio.tab-rules",
                "studio.tab-scratchpads",
                "studio.tab-animation",
                "studio.tab-appearance",
                "studio.tab-layers",
                "studio.tab-permissions",
                "studio.tab-diagnostics",
            ],
        )
        match = re.search(r"function updateTabsModel\(\)\s*\{", self.settings_content)
        self.assertIsNotNone(match)
        func_body = self.settings_content[match.end():]
        array_match = re.search(r"let\s+newTabs\s*=\s*\[", func_body)
        body = self.builder._extract_balanced(func_body, array_match.end() - 1, "[", "]")
        icons = []
        for block in self.builder._split_top_level_objects(body):
            if '"section": "panels.umbriel.title"' in block:
                icon = re.search(r'"icon":\s*"([^"]+)"', block)
                self.assertIsNotNone(icon, block)
                icons.append(icon.group(1))
        self.assertEqual(len(icons), 17)
        self.assertEqual(len(set(icons)), 17)
        self.assertIn('"panels.umbriel.title": "app-window"', self.settings_content)
        self.assertIn('t.section !== "panels.umbriel.title" || CompositorService.isUmbriel', self.settings_content)
        legacy = re.search(r"legacyUmbrielTabs:\s*\[(.*?)\]", self.settings_content, re.S)
        self.assertIsNotNone(legacy)
        self.assertEqual(
            re.findall(r"SettingsPanel\.Tab\.(\w+)", legacy.group(1)),
            ["Umbriel", "UmbrielOverview", "UmbrielSwitcher", "UmbrielInteraction",
             "UmbrielHotCorners", "UmbrielSharing"],
        )
        self.assertFalse((TABS_DIR / "Umbriel" / "UmbrielTab.qml").exists())

    def test_umbriel_index_entries_route_to_independent_pages_without_groups(self):
        published = json.loads(INDEX_PATH.read_text())
        by_label = {entry["labelKey"]: entry for entry in published}
        expected = {
            "panels.umbriel.overview-titles": "panels.umbriel.tab-overview",
            "panels.umbriel.overview-close-buttons": "panels.umbriel.tab-overview",
            "panels.umbriel.overview-right-button-pan": "panels.umbriel.tab-overview",
            "panels.umbriel.overview-spread-workspace-strip": "panels.umbriel.tab-overview",
            "panels.umbriel.overview-spread-all-workspaces": "panels.umbriel.tab-overview",
            "panels.umbriel.overview-spread-all-outputs": "panels.umbriel.tab-overview",
            "panels.umbriel.workspaces-empty-above": "panels.umbriel.tab-workspaces",
            "panels.umbriel.workspaces-back-and-forth": "panels.umbriel.tab-workspaces",
            "panels.umbriel.workspaces-cross-output": "panels.umbriel.tab-workspaces",
            "panels.umbriel.focus-follows-mouse": "panels.umbriel.tab-focus",
            "panels.umbriel.focus-hover-raises": "panels.umbriel.tab-focus",
            "panels.umbriel.focus-hover-raise-delay": "panels.umbriel.tab-focus",
            "panels.umbriel.focus-refocus-raises": "panels.umbriel.tab-focus",
            "panels.umbriel.focus-max-scroll-enabled": "panels.umbriel.tab-focus",
        }
        for label_key, tab_label in expected.items():
            with self.subTest(label=label_key):
                entry = by_label.get(label_key)
                self.assertIsNotNone(entry)
                self.assertEqual(entry["tabLabel"], tab_label)
                self.assertEqual(entry["sectionLabel"], "panels.umbriel.title")
                self.assertIsNone(entry["subTab"])
                self.assertNotIn("group", entry)
                self.assertIn("CompositorService.isUmbriel", entry["visibleWhen"])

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
    def js(self, expression):
        runner = (
            "const fs=require('fs'),vm=require('vm');"
            "const ctx=vm.createContext({});"
            "vm.runInContext(fs.readFileSync(process.argv[1],'utf8').replace(/^\\.pragma library\\s*/,''),ctx);"
            "console.log(JSON.stringify(vm.runInContext(process.argv[2],ctx)));"
        )
        return json.loads(subprocess.check_output(["node", "-e", runner, str(NAVIGATION_JS), expression], text=True))

    def test_legacy_umbriel_ipc_routes_keep_old_order_and_other_tabs_unchanged(self):
        legacy = [23, 24, 27, 28, 29, 30]
        for index, expected in enumerate(legacy):
            with self.subTest(index=index):
                expression = (
                    f"resolveUmbrielRoute(23, {index}, 23, {json.dumps(legacy)})"
                )
                self.assertEqual(self.js(expression), {"tab": expected, "subTab": -1})
        self.assertEqual(
            self.js(f"resolveUmbrielRoute(23, -1, 23, {json.dumps(legacy)})"),
            {"tab": 23, "subTab": -1},
        )
        self.assertEqual(
            self.js(f"resolveUmbrielRoute(23, 99, 23, {json.dumps(legacy)})"),
            {"tab": 23, "subTab": -1},
        )
        self.assertEqual(
            self.js(f"resolveUmbrielRoute(20, 1, 23, {json.dumps(legacy)})"),
            {"tab": 20, "subTab": 1},
        )

    def test_ipc_tab_destination_parses_index_and_normalizes_tab_names(self):
        tab_map = {
            "general": 10,
            "umbriel": 23,
            "userinterface": 20,
            "wallpaper": 21,
        }
        cases = [
            ("umbriel/1", {"tab": 23, "subTab": 1}),
            ("user-interface/2", {"tab": 20, "subTab": 2}),
            ("WALLPAPER", {"tab": 21, "subTab": -1}),
            ("wallpaper/", {"tab": 21, "subTab": -1}),
            ("wallpaper/bad", {"tab": 21, "subTab": -1}),
            ("unknown/3", {"tab": 10, "subTab": 3}),
            ("", {"tab": 10, "subTab": -1}),
        ]
        for arg, expected in cases:
            with self.subTest(arg=arg):
                expression = f"parseTabArg({json.dumps(arg)}, {json.dumps(tab_map)}, 10)"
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
        published = json.loads(INDEX_PATH.read_text())
        compact = []
        seen = set()
        for entry in published:
            tab = entry["tabLabel"]
            if tab in seen:
                continue
            seen.add(tab)
            compact.append({
                "tab": entry["tab"],
                "tabLabel": tab,
                "sectionLabel": entry.get("sectionLabel", ""),
            })
        umbriel = sorted(tab for tab in seen if tab.startswith(("panels.umbriel.tab-", "studio.tab-")))
        self.assertEqual(
            umbriel,
            [
                "panels.umbriel.tab-corners",
                "panels.umbriel.tab-focus",
                "panels.umbriel.tab-interaction",
                "panels.umbriel.tab-keybinds",
                "panels.umbriel.tab-overview",
                "panels.umbriel.tab-sharing",
                "panels.umbriel.tab-switcher",
                "panels.umbriel.tab-workspaces",
                "studio.tab-animation",
                "studio.tab-appearance",
                "studio.tab-diagnostics",
                "studio.tab-input",
                "studio.tab-layers",
                "studio.tab-layout",
                "studio.tab-permissions",
                "studio.tab-rules",
                "studio.tab-scratchpads",
            ],
        )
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
        matched = self.js(
            f"exactPageEntry('Overview', {json.dumps(pages)}, {translate})"
        )
        self.assertIsNotNone(matched)
        self.assertTrue(matched["pageMatch"])
        self.assertEqual(matched["tabLabel"], "panels.umbriel.tab-overview")

        hidden_pages = self.js(
            f"pagesFromEntries({json.dumps(compact)}, {translate}, "
            "entry => !entry.tabLabel.startsWith('panels.umbriel.'))"
        )
        by_label = {page["label"]: page for page in hidden_pages}
        self.assertFalse(by_label["panels.umbriel.tab-overview"]["visible"])
        self.assertTrue(by_label["common.general"]["visible"])
        self.assertIsNone(
            self.js(f"exactPageEntry('Overview', {json.dumps(hidden_pages)}, {translate})")
        )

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
