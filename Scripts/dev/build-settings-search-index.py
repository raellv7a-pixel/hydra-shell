#!/usr/bin/env python3
"""
Build settings search index from QML source files.

Parses settings tab QML files to extract searchable metadata
(i18n keys, widget types, tab/sub-tab locations, visibility conditions).

Output: Assets/settings-search-index.json

Usage:
  python Scripts/dev/build-settings-search-index.py
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SETTINGS_DIR = ROOT / "Modules" / "Panels" / "Settings"
TABS_DIR = SETTINGS_DIR / "Tabs"
OUTPUT = ROOT / "Assets" / "settings-search-index.json"

# Widget types that have searchable label/description
WIDGET_TYPES = (
    "NToggle",
    "NComboBox",
    "NValueSlider",
    "NSpinBox",
    "NSearchableComboBox",
    "NTextInputButton",
    "NTextInput",
    "NCheckbox",
    "NLabel",
    "NKeybindRecorder",
    "NSettingsSection",
    "NColorChoice",
    "HookRow",
    "UmbrielActionPicker",
    "UmbrielSearchField",
    "UmbrielLayoutModePicker",
    "UmbrielLayoutWorkspaceEditor",
    "UmbrielOutputPicker",
    "UmbrielTargetPicker",
    "UmbrielRuleNamespacePicker",
    "UmbrielFieldKeyboard",
    "UmbrielFieldScrollFactor",
    "UmbrielFieldCurveNumber",
    "UmbrielFieldTextValue",
    "UmbrielFieldDeviceSection",
    "UmbrielGeneralListField",
    "UmbrielGeneralCommandField",
    "UmbrielGeneralEnvironment",
    "UmbrielIncludesCard",
)

# Regex patterns
RE_WIDGET_OPEN = re.compile(
    r"^\s*(" + "|".join(WIDGET_TYPES) + r")\s*\{", re.MULTILINE
)
RE_LABEL = re.compile(r'label:\s*I18n\.tr\("([^"]+)"')
RE_SECTION_TITLE = re.compile(r'title:\s*I18n\.tr\("([^"]+)"')
RE_DESCRIPTION = re.compile(r'description:\s*I18n\.tr\("([^"]+)"')
RE_VISIBLE = re.compile(r'^\s*visible:\s*(.+?)(?:\s*;)?\s*$')

# Prefixes that indicate externally-resolvable conditions (singleton services or globals).
# Conditions referencing local variables (root., parent., model, index, etc.) are skipped.
RESOLVABLE_PREFIXES = (
    "CompositorService.",
    "Settings.data.",
    "Quickshell.",
    "IdleService.",
    "SystemStatService.",
    "SoundService.",
    "BluetoothService.",
    "LocationService.",
    "false",
)

# Umbriel pages are independent sidebar entries, so their cards map directly
# to the page wrapper declared in SettingsContent.qml instead of internal tabs.
UMBRIEL_CARD_PAGES = {
    "UmbrielKeybindsCard": "UmbrielKeybindsPage",
    "UmbrielOverviewCard": "UmbrielOverviewPage",
    "UmbrielWorkspacesCard": "UmbrielWorkspacesPage",
    "UmbrielFocusCard": "UmbrielFocusPage",
    "UmbrielSwitcherCard": "UmbrielSwitcherPage",
    "UmbrielInteractionCard": "UmbrielOverviewPage",
    "UmbrielHotCornersCard": "UmbrielHotCornersPage",
    "UmbrielSharingCard": "UmbrielSharingPage",
}

# Studio pages keep their editors in reusable components beside the page
# wrappers. Map those component files to the page that hosts their fields.
UMBRIEL_COMPONENT_PAGES = {
    "UmbrielLayoutModePicker": "UmbrielLayoutPage",
    "UmbrielLayoutWorkspaceEditor": "UmbrielLayoutPage",
    "UmbrielOutputPicker": "UmbrielLayoutPage",
    "UmbrielRuleEditor": "UmbrielRulesPage",
    "UmbrielRuleCriteria": "UmbrielRulesPage",
    "UmbrielRuleActions": "UmbrielRulesPage",
    "UmbrielTargetPicker": "UmbrielRulesPage",
    "UmbrielRuleLayerEditor": "UmbrielLayersPage",
    "UmbrielRuleNamespacePicker": "UmbrielLayersPage",
    "UmbrielPadCard": "UmbrielScratchpadsPage",
    "UmbrielPadEditor": "UmbrielScratchpadsPage",
    "UmbrielPadAdvanced": "UmbrielScratchpadsPage",
    "UmbrielPadShortcutRow": "UmbrielScratchpadsPage",
    "UmbrielMotionPresets": "UmbrielAnimationPage",
    "UmbrielMotionPreview": "UmbrielAnimationPage",
    "UmbrielMotionShellGroup": "UmbrielAnimationPage",
    "UmbrielFieldBezierCurves": "UmbrielAnimationPage",
    "UmbrielFieldSpringCurves": "UmbrielAnimationPage",
    "UmbrielFieldBezierControls": "UmbrielAnimationPage",
    "UmbrielFieldSpringControls": "UmbrielAnimationPage",
    "UmbrielFieldEffectPresets": "UmbrielEffectsPage",
    "UmbrielFieldEffectPools": "UmbrielEffectsPage",
    "UmbrielFieldPresetEditor": "UmbrielEffectsPage",
    "UmbrielFieldPoolEditor": "UmbrielEffectsPage",
    "UmbrielFieldEffect": "UmbrielEffectsPage",
    "UmbrielLookPreview": "UmbrielAppearancePage",
    "UmbrielFieldKeyboard": "UmbrielInputPage",
    "UmbrielFieldButtonOrder": "UmbrielAppearancePage",
    "UmbrielFieldScrollFactor": "InputMouse",
    "UmbrielFieldGestureGrid": "InputTouchpad",
    "UmbrielFieldDeviceSection": "InputSpecial",
    "UmbrielAccessInputPermission": "UmbrielPermissionsPage",
    "UmbrielAccessSecurityRules": "UmbrielPermissionsPage",
    "UmbrielAccessShortcutOverrides": "UmbrielPermissionsPage",
    "UmbrielAccessCaptureGrants": "UmbrielPermissionsPage",
    "UmbrielAccessRuntimeShortcuts": "UmbrielPermissionsPage",
    "UmbrielAccessRuleEditor": "UmbrielPermissionsPage",
    "UmbrielAccessDiagnosticsContent": "UmbrielDiagnosticsPage",
    "UmbrielAccessDiagnosticCard": "UmbrielDiagnosticsPage",
    "UmbrielGeneralNote": "UmbrielGeneralPage",
    "UmbrielGeneralListField": "UmbrielGeneralPage",
    "UmbrielGeneralCommandField": "UmbrielGeneralPage",
    "UmbrielGeneralEnvironment": "UmbrielGeneralPage",
    "UmbrielIncludesCard": "UmbrielGeneralPage",
    "ShortcutActionPicker": "UmbrielKeybindsPage",
    "ShortcutBehavior": "UmbrielKeybindsPage",
    "ShortcutCapture": "UmbrielKeybindsPage",
    "ShortcutEditor": "UmbrielKeybindsPage",
    "ShortcutImportPreview": "UmbrielKeybindsPage",
    "ShortcutListDiff": "UmbrielKeybindsPage",
    "ShortcutListRow": "UmbrielKeybindsPage",
    "ShortcutProfiles": "UmbrielKeybindsPage",
    "ShortcutToolbar": "UmbrielKeybindsPage",
}

# Components hosted by a grouped settings page outside their own tab folder.
# Resolve the real group/sub-tab from the hosting page instead of assuming a
# standalone tab; visibility follows the host group's Umbriel condition.
UMBRIEL_GROUPED_COMPONENT_HOSTS = {
    "UmbrielOutputPage": "UmbrielOutputPage",
    "UmbrielOutputFields": "UmbrielOutputPage",
    "UmbrielOutputField": "UmbrielOutputPage",
    "UmbrielOutputBitDepth": "UmbrielOutputPage",
    "UmbrielOutputColorProfile": "UmbrielOutputPage",
    "UmbrielOutputWorkspaces": "UmbrielOutputPage",
}

# Logical destination keys for QML page types instantiated by more than one tab.
TAB_SOURCE_TYPES = {
    "umbrielInputTab": "UmbrielInputPage",
    "inputMouseTab": "InputMouse",
    "inputTouchpadTab": "InputTouchpad",
    "inputCursorTab": "InputCursor",
    "inputSpecialTab": "InputSpecial",
    "umbrielKeybindsTab": "UmbrielKeybindsPage",
    "customShortcutsTab": "CustomShortcuts",
}

UMBRIEL_INPUT_DEVICE_TYPES = {
    "keyboard": "UmbrielInputPage",
    "mouse": "InputMouse",
    "touchpad": "InputTouchpad",
    "cursor": "InputCursor",
    "special": "InputSpecial",
}

UMBRIEL_INPUT_LABEL_TYPES = {
    "studioFields.ui.input.keyboardTitle": "UmbrielInputPage",
    "studioFields.ui.input.mouseTitle": "InputMouse",
    "studioFields.ui.input.touchpadTitle": "InputTouchpad",
    "studioFields.ui.input.cursorTitle": "InputCursor",
    "studioFields.ui.input.pointerTitle": "InputCursor",
    "studioFields.ui.input.tabletTitle": "InputSpecial",
    "studioFields.ui.input.touchTitle": "InputSpecial",
    "studioFields.ui.input.tabletOutputLabel": "InputSpecial",
    "studioFields.ui.input.touchOutputLabel": "InputSpecial",
}

UMBRIEL_INPUT_FILE_TYPES = {
    "UmbrielInputPage": "UmbrielInputPage",
    "UmbrielFieldKeyboard": "UmbrielInputPage",
    "UmbrielFieldScrollFactor": "InputMouse",
    "UmbrielFieldDeviceSection": "InputSpecial",
}

UMBRIEL_ANIMATION_COMPONENT_GROUPS = {
    "UmbrielMotionShellGroup": "shell",
    "UmbrielMotionPresets": "general",
    "UmbrielMotionPreview": "general",
    "UmbrielFieldBezierCurves": "curves",
    "UmbrielFieldSpringCurves": "curves",
    "UmbrielFieldBezierControls": "curves",
    "UmbrielFieldSpringControls": "curves",
}


def parse_component_declarations(content: str) -> dict[str, str]:
    """
    Parse Component declarations from SettingsContent.qml.

    Returns: component_id -> QML type name (e.g. "generalTab" -> "GeneralTab")
    """
    components = {}
    # Match patterns like:
    #   Component {
    #     id: generalTab
    #     GeneralTab {}
    #   }
    pattern = re.compile(
        r"Component\s*\{\s*\n\s*id:\s*(\w+)\s*\n\s*(\w+)\s*\{",
        re.MULTILINE,
    )
    for m in pattern.finditer(content):
        comp_id = m.group(1)
        type_name = m.group(2)
        components[comp_id] = type_name

    return components


def _extract_balanced(text: str, start: int, opener: str = "[", closer: str = "]") -> str | None:
    """Return the contents between matching delimiters, ignoring quoted strings."""
    depth = 0
    quote = None
    escape = False
    for index in range(start, len(text)):
        char = text[index]
        if quote is not None:
            if escape:
                escape = False
            elif char == "\\":
                escape = True
            elif char == quote:
                quote = None
            continue
        if char in ('"', "'"):
            quote = char
            continue
        if char == opener:
            depth += 1
        elif char == closer:
            depth -= 1
            if depth == 0:
                return text[start + 1:index]
    return None


def _split_top_level_objects(body: str) -> list[str]:
    """Split a QML list body into the contents of its top-level objects."""
    blocks = []
    depth = 0
    start = None
    quote = None
    escape = False
    for index, char in enumerate(body):
        if quote is not None:
            if escape:
                escape = False
            elif char == "\\":
                escape = True
            elif char == quote:
                quote = None
            continue
        if char in ('"', "'"):
            quote = char
            continue
        if char == "{":
            if depth == 0:
                start = index
            depth += 1
        elif char == "}":
            if depth > 0:
                depth -= 1
                if depth == 0 and start is not None:
                    blocks.append(body[start + 1:index])
                    start = None
    return blocks


def parse_tabs_model_entries(content: str) -> list[dict]:
    """Parse updateTabsModel() into ordered source/label/section/umbrielOnly entries."""
    match = re.search(r"function updateTabsModel\(\)\s*\{", content)
    if not match:
        return []

    func_body = content[match.end():]
    array_match = re.search(r"let\s+newTabs\s*=\s*\[", func_body)
    if not array_match:
        return []
    body = _extract_balanced(func_body, array_match.end() - 1, "[", "]")
    if body is None:
        return []

    entries = []
    for block in _split_top_level_objects(body):
        label = re.search(r'"label":\s*"([^"]+)"', block)
        section = re.search(r'"section":\s*"([^"]*)"', block)
        source = re.search(r'"source":\s*(\w+)', block)
        if label and source:
            entries.append({
                "source": source.group(1),
                "label": label.group(1),
                "section": section.group(1) if section else "",
                "umbrielOnly": bool(re.search(r'"umbrielOnly":\s*true', block)),
            })
    return entries


def parse_tabs_model_order(content: str) -> list[tuple[str, str, str]]:
    """
    Parse updateTabsModel() to get ordered (source_id, label_key, section_key) tuples.
    """
    return [(entry["source"], entry["label"], entry["section"])
            for entry in parse_tabs_model_entries(content)]


def build_tab_mappings(content: str) -> tuple[dict[str, int], dict[str, str], dict[str, str], dict[str, bool]]:
    """
    Build mappings from logical destination type to tabsModel index, label key,
    section key and umbrielOnly flag.
    """
    components = parse_component_declarations(content)
    entries = parse_tabs_model_entries(content)

    type_counts = {}
    for entry in entries:
        type_name = components.get(entry["source"])
        if type_name:
            type_counts[type_name] = type_counts.get(type_name, 0) + 1

    type_to_index = {}
    type_to_label = {}
    type_to_section = {}
    type_to_umbriel = {}
    for idx, entry in enumerate(entries):
        source_id = entry["source"]
        type_name = components.get(source_id)
        if not type_name:
            continue
        logical_type = type_name
        if type_counts.get(type_name, 0) > 1:
            logical_type = TAB_SOURCE_TYPES.get(source_id)
            if not logical_type:
                logical_type = source_id[:-3] if source_id.endswith("Tab") else source_id
                logical_type = logical_type[:1].upper() + logical_type[1:]
        type_to_index[logical_type] = idx
        type_to_label[logical_type] = entry["label"]
        type_to_section[logical_type] = entry["section"]
        type_to_umbriel[logical_type] = entry["umbrielOnly"]

    return type_to_index, type_to_label, type_to_section, type_to_umbriel


def get_subtab_info(parent_tab_file: Path) -> tuple[list[str], list[str | None], list[str | None]]:
    """Return content type, label key, and group key in page order."""
    content = parent_tab_file.read_text()

    if "NSettingsGroupPage {" in content:
        components = dict(re.findall(
            r"Component\s*\{\s*id:\s*(\w+)\s*;?\s*([A-Z]\w*)\s*\{", content
        ))
        groups_match = re.search(r"\bgroups:\s*\[", content)
        group_body = _extract_balanced(content, groups_match.end() - 1, "[", "]") if groups_match else None
        mapped = []
        if group_body is not None:
            for block in _split_top_level_objects(group_body):
                key_match = re.search(r'\bkey:\s*"([^"]+)"', block)
                label_match = re.search(r'\blabelKey:\s*"([^"]+)"', block)
                content_match = re.search(r"\bcontent:\s*(\w+)", block)
                if not (key_match and label_match and content_match):
                    continue
                component = content_match.group(1)
                if component in components:
                    mapped.append((components[component], label_match.group(1), key_match.group(1)))
        return ([type_name for type_name, _, _ in mapped],
                [label for _, label, _ in mapped],
                [key for _, _, key in mapped])

    # Legacy NTabBar/NTabView pages remain readable during block migrations.
    labels = []
    in_tabbar = False
    tabbar_depth = 0

    for line in content.splitlines():
        stripped = line.strip()

        if not in_tabbar:
            if re.match(r"NTabBar\s*\{", stripped):
                in_tabbar = True
                tabbar_depth = 1
                continue
            continue

        tabbar_depth += stripped.count("{") - stripped.count("}")

        if tabbar_depth <= 0:
            break

        # Match text: I18n.tr("...") inside NTabButton
        m = re.search(r'text:\s*I18n\.tr\("([^"]+)"', stripped)
        if m:
            labels.append(m.group(1))

    # Extract subtab component names from NTabView
    subtabs = []
    in_tabview = False
    tabview_depth = 0

    for line in content.splitlines():
        stripped = line.strip()

        if not in_tabview:
            if re.match(r"NTabView\s*\{", stripped):
                in_tabview = True
                tabview_depth = 1
                continue
            continue

        tabview_depth += stripped.count("{") - stripped.count("}")

        if tabview_depth <= 0:
            break

        # Match component instantiations like "VolumesSubTab {}" or "VolumesSubTab {"
        m = re.match(r"(\w+SubTab)\s*\{", stripped)
        if m:
            subtabs.append(m.group(1))

    # Pad labels list if shorter than subtabs (shouldn't happen, but safety)
    while len(labels) < len(subtabs):
        labels.append(None)

    return subtabs, labels[:len(subtabs)], [None] * len(subtabs)


def get_group_key_for_line(content: str, line_number: int) -> str | None:
    """Return the NSettingsGroupPage group whose Component covers a 0-based line."""
    if "NSettingsGroupPage {" not in content:
        return None
    groups_match = re.search(r"\bgroups:\s*\[", content)
    if not groups_match:
        return None
    group_body = _extract_balanced(content, groups_match.end() - 1, "[", "]")
    if group_body is None:
        return None

    content_to_key = {}
    for block in _split_top_level_objects(group_body):
        key_match = re.search(r'\bkey:\s*"([^"]+)"', block)
        content_match = re.search(r"\bcontent:\s*(\w+)", block)
        if key_match and content_match:
            content_to_key[content_match.group(1)] = key_match.group(1)
    if not content_to_key:
        return None

    for match in re.finditer(r"Component\s*\{", content):
        open_idx = match.end() - 1
        comp_body = _extract_balanced(content, open_idx, "{", "}")
        if comp_body is None:
            continue
        id_match = re.match(r"\s*id:\s*(\w+)", comp_body)
        if not id_match or id_match.group(1) not in content_to_key:
            continue
        start_line = content.count("\n", 0, open_idx)
        end_line = content.count("\n", 0, min(open_idx + len(comp_body) + 2, len(content)))
        if start_line <= line_number <= end_line:
            return content_to_key[id_match.group(1)]
    return None


def resolve_input_destination_type(qml_file: Path, label_key: str,
                                   conditions: list[str]) -> str | None:
    """Route an Input page entry to its device tab from context, label key and file."""
    if qml_file.stem not in UMBRIEL_INPUT_FILE_TYPES:
        return None
    for condition in conditions:
        match = re.search(
            r'page\.device\s*===\s*"(keyboard|mouse|touchpad|cursor|special)"',
            condition,
        )
        if match:
            return UMBRIEL_INPUT_DEVICE_TYPES[match.group(1)]
    if label_key in UMBRIEL_INPUT_LABEL_TYPES:
        return UMBRIEL_INPUT_LABEL_TYPES[label_key]
    if label_key.startswith("studioFields.ui.input.scrollFactor"):
        return "InputMouse"
    if label_key.startswith(("studioFields.ui.input.tablet",
                             "studioFields.ui.input.touchOutput",
                             "studioFields.ui.input.touchTitle")):
        return "InputSpecial"
    return UMBRIEL_INPUT_FILE_TYPES[qml_file.stem]


_GROUPED_COMPONENT_ROUTES: dict[str, tuple[str, int, str | None, str | None]] | None = None


def grouped_component_routes() -> dict[str, tuple[str, int, str | None, str | None]]:
    """Map component types used as NSettingsGroupPage content to their tab/group."""
    global _GROUPED_COMPONENT_ROUTES
    if _GROUPED_COMPONENT_ROUTES is not None:
        return _GROUPED_COMPONENT_ROUTES
    routes: dict[str, tuple[str, int, str | None, str | None]] = {}
    for tab_file in sorted(TABS_DIR.glob("*/*Tab.qml")):
        subtabs, labels, keys = get_subtab_info(tab_file)
        for index, type_name in enumerate(subtabs):
            if type_name in routes:
                continue
            label = labels[index] if index < len(labels) else None
            key = keys[index] if index < len(keys) else None
            routes[type_name] = (tab_file.stem, index, label, key)
    _GROUPED_COMPONENT_ROUTES = routes
    return routes


def resolve_tab_info(
    qml_file: Path,
    type_to_index: dict[str, int],
    type_to_label: dict[str, str],
    type_to_section: dict[str, str],
) -> tuple[int | None, str | None, int | None, str | None, str | None, str | None]:
    """Return tab index, title key, subtab index, title key, group key and section key."""
    parent = qml_file.parent
    stem = qml_file.stem

    # Hydra shortcuts hosts the shared General keybinds sub-tab.
    if stem == "KeybindsSubTab" and parent == TABS_DIR / "General":
        page_type = "HydraShortcutsPage"
        return (type_to_index.get(page_type), type_to_label.get(page_type),
                None, None, None, type_to_section.get(page_type, ""))

    # Any QML type declared as a SettingsContent page is a tab destination.
    if stem in type_to_index:
        return (type_to_index[stem], type_to_label[stem], None, None, None,
                type_to_section.get(stem, ""))

    # Umbriel category cards live beside their independent page wrappers.
    if stem in UMBRIEL_CARD_PAGES:
        page_type = UMBRIEL_CARD_PAGES[stem]
        return (type_to_index.get(page_type), type_to_label.get(page_type),
                None, None, None, type_to_section.get(page_type, ""))

    # Reusable Studio editor components belong to their hosting page.
    if stem in UMBRIEL_COMPONENT_PAGES:
        page_type = UMBRIEL_COMPONENT_PAGES[stem]
        return (type_to_index.get(page_type), type_to_label.get(page_type),
                None, None, None, type_to_section.get(page_type, ""))

    # Components hosted inside a grouped page outside their own tab folder.
    host = UMBRIEL_GROUPED_COMPONENT_HOSTS.get(stem)
    if host:
        route = grouped_component_routes().get(host)
        if route:
            parent_type, sub_tab, sub_label, group_key = route
            tab_index = type_to_index.get(parent_type)
            if tab_index is not None:
                return (tab_index, type_to_label.get(parent_type), sub_tab,
                        sub_label, group_key, type_to_section.get(parent_type, ""))

    # Top-level tab files (directly in Tabs/)
    if parent == TABS_DIR:
        tab_index = type_to_index.get(stem)
        tab_label = type_to_label.get(stem)
        return tab_index, tab_label, None, None, None, type_to_section.get(stem, "")

    # Sub-directory files
    dir_name = parent.name  # e.g. "Audio", "Bar"
    parent_type = f"{dir_name}Tab"  # e.g. "AudioTab"
    tab_index = type_to_index.get(parent_type)
    tab_label = type_to_label.get(parent_type)
    section_label = type_to_section.get(parent_type, "")

    if tab_index is None:
        return None, None, None, None, None, None

    # Skip the parent tab file itself (e.g. AudioTab.qml) — still scan for widgets
    if stem.endswith("Tab") and not stem.endswith("SubTab"):
        return tab_index, tab_label, None, None, None, section_label

    # Determine sub-tab index and label from parent tab's groups or legacy tabs
    parent_tab_file = parent / f"{dir_name}Tab.qml"
    if not parent_tab_file.exists():
        parent_tab_file = TABS_DIR / f"{dir_name}Tab.qml"
    if not parent_tab_file.exists():
        return tab_index, tab_label, None, None, None, section_label

    subtab_names, subtab_labels, group_keys = get_subtab_info(parent_tab_file)
    try:
        idx = subtab_names.index(stem)
        return tab_index, tab_label, idx, subtab_labels[idx], group_keys[idx], section_label
    except ValueError:
        # File doesn't map to any subtab (e.g. a dialog). If the parent tab
        # has subtabs, the focus ring can't reach widgets inside dialogs, so
        # exclude them from the index.
        if subtab_names:
            return None, None, None, None, None, None
        return tab_index, tab_label, None, None, None, section_label


def is_resolvable_condition(cond: str) -> bool:
    """Check if a visibility condition can be resolved at runtime by the shell."""
    # Strip negation for prefix checking
    check = cond.lstrip("!").lstrip(" ").lstrip("(").lstrip(" ")
    return any(check.startswith(p) for p in RESOLVABLE_PREFIXES)


def build_scope_visibility(content: str) -> dict[int, list[str]]:
    """
    For each line number, compute the list of inherited visibility conditions
    from all enclosing QML scopes.

    Tracks brace-depth to maintain a scope stack. When a ``visible:`` property
    is found, it is associated with the innermost scope. The conditions are
    inherited by all lines within that scope.

    Returns: line_number -> list of condition strings
    """
    lines = content.splitlines()
    # Each entry: visibility condition string or None
    scope_stack: list[str | None] = []
    result: dict[int, list[str]] = {}

    for line_num, raw_line in enumerate(lines):
        stripped = raw_line.strip()

        # Record inherited conditions BEFORE processing this line's braces.
        # This means a widget opening on this line inherits from parent scopes,
        # not from its own scope (which hasn't been populated yet).
        result[line_num] = [c for c in scope_stack if c is not None]

        # Process opening braces — push new scopes
        n_opens = stripped.count("{")
        for _ in range(n_opens):
            scope_stack.append(None)

        # Check for visible: property — assign to the innermost scope
        vis_match = RE_VISIBLE.match(stripped)
        if vis_match and scope_stack:
            cond = vis_match.group(1).strip()
            if cond != "true":
                scope_stack[-1] = cond

        # Process closing braces — pop scopes
        n_closes = stripped.count("}")
        for _ in range(n_closes):
            if scope_stack:
                scope_stack.pop()

    return result


def extract_widget_blocks(content: str) -> list[tuple[str, str, int]]:
    """
    Extract (widget_type, block_text, start_line) tuples from QML content.

    Uses brace-depth tracking to capture the full widget block.
    """
    results = []
    lines = content.splitlines()
    i = 0

    while i < len(lines):
        m = RE_WIDGET_OPEN.match(lines[i])
        if m:
            widget_type = m.group(1)
            depth = 0
            block_lines = []
            start_line = i
            j = i

            while j < len(lines):
                line = lines[j]
                block_lines.append(line)
                depth += line.count("{") - line.count("}")
                if depth <= 0:
                    break
                j += 1

            block_text = "\n".join(block_lines)
            results.append((widget_type, block_text, start_line))
            # Sections are containers: their controls remain individually searchable.
            i = i + 1 if widget_type == "NSettingsSection" else j + 1
        else:
            i += 1

    return results


def extract_entries(
    qml_file: Path,
    type_to_index: dict[str, int],
    type_to_label: dict[str, str],
    type_to_section: dict[str, str],
    type_to_umbriel: dict[str, bool] | None = None,
) -> list[dict]:
    """Extract all searchable settings entries from a QML file."""
    # Picker internals are transient, shared by keybinds and corners, and have
    # no stable Settings card or highlight target in the global search.
    if qml_file.name == "UmbrielActionPicker.qml":
        return []
    tab_index, tab_label, sub_tab, sub_tab_label, group_key, section_label = resolve_tab_info(
        qml_file, type_to_index, type_to_label, type_to_section
    )
    if tab_index is None:
        return []

    content = qml_file.read_text()
    scope_vis = build_scope_visibility(content)
    entries = []

    umbriel_by_label = {}
    if type_to_umbriel is not None:
        for type_name, label in type_to_label.items():
            umbriel_by_label[label] = bool(type_to_umbriel.get(type_name))

    is_animation_file = (qml_file.name == "UmbrielAnimationPage.qml"
                         or qml_file.stem in UMBRIEL_ANIMATION_COMPONENT_GROUPS)
    animation_subtabs = None
    if is_animation_file:
        animation_page = TABS_DIR / "Umbriel" / "UmbrielAnimationPage.qml"
        if animation_page.exists():
            animation_subtabs = get_subtab_info(animation_page)

    # These custom editors label controls with NText rather than widget.label.
    # Limit extraction to their headings, not choices, hints or status text.
    text_labels = []
    if qml_file.stem == "DefaultAppsTab":
        for key in re.findall(r'"labelKey":\s*"(panels\.default-apps\.roles\.\w+\.label)"', content):
            entries.append({
                "labelKey": key, "descriptionKey": key.removesuffix("label") + "description",
                "widget": "NSettingsSection", "tab": tab_index, "tabLabel": tab_label,
                "subTab": None, "sectionLabel": section_label,
            })
    if qml_file.stem == "UmbrielFieldGestureGrid":
        text_labels = re.findall(
            r'(?:titleKey|labelKey):\s*"(studioFields\.ui\.input\.(?:gestures|direction)\w+)"'
            r'(?:,\s*descriptionKey:\s*"([^"]+)")?', content
        )
    elif qml_file.stem == "UmbrielAccessRuleEditor":
        text_labels = [
            (key, key.removesuffix("-label") + "-desc")
            for key in re.findall(r'text:\s*I18n\.tr\("(studioConsent\.rule-\w+-label)"\)', content)
        ]
    for key, description in text_labels:
        entries.append({
            "labelKey": key, "descriptionKey": description or None, "widget": "NText",
            "tab": tab_index, "tabLabel": tab_label, "subTab": None,
            "sectionLabel": section_label, "visibleWhen": ["CompositorService.isUmbriel"],
        })

    for widget_type, block, start_line in extract_widget_blocks(content):
        label_match = (RE_SECTION_TITLE if widget_type == "NSettingsSection" else RE_LABEL).search(block)
        if not label_match:
            continue

        label_key = label_match.group(1)
        # Dynamic key prefixes cannot be resolved to one translated destination.
        if label_key.endswith(("-", ".")):
            continue
        # Repeated generic headings are wayfinding, not new settings results.
        if widget_type == "NSettingsSection" and label_key.startswith("settings.content."):
            continue
        desc_match = RE_DESCRIPTION.search(block)
        desc_key = desc_match.group(1) if desc_match else None
        if desc_key and desc_key.endswith(("-", ".")):
            desc_key = None

        # Collect visibility conditions: ancestor scopes + widget's own visible:
        conditions = list(scope_vis.get(start_line, []))
        widget_vis = re.search(
            r'^\s*visible:\s*(.+?)(?:\s*;)?\s*$', block, re.MULTILINE
        )
        if widget_vis:
            cond = widget_vis.group(1).strip()
            if cond != "true" and cond not in conditions:
                conditions.append(cond)
        raw_conditions = list(conditions)

        # Keep only externally-resolvable conditions
        conditions = [c for c in conditions if is_resolvable_condition(c)]

        dest_index = tab_index
        dest_label = tab_label
        dest_sub_tab = sub_tab
        dest_sub_tab_label = sub_tab_label
        dest_group = group_key
        dest_section = section_label

        input_type = resolve_input_destination_type(qml_file, label_key, raw_conditions)
        if input_type and input_type in type_to_index:
            dest_index = type_to_index[input_type]
            dest_label = type_to_label[input_type]
            dest_sub_tab = None
            dest_sub_tab_label = None
            dest_group = None
            dest_section = type_to_section.get(input_type, "")

        if is_animation_file:
            animation_group = None
            if qml_file.name == "UmbrielAnimationPage.qml":
                animation_group = get_group_key_for_line(content, start_line)
            else:
                animation_group = UMBRIEL_ANIMATION_COMPONENT_GROUPS.get(qml_file.stem)
            if animation_group and animation_subtabs is not None:
                anim_types, anim_labels, anim_keys = animation_subtabs
                if animation_group in anim_keys:
                    idx = anim_keys.index(animation_group)
                    dest_sub_tab = idx
                    dest_sub_tab_label = anim_labels[idx]
                    dest_group = animation_group

        if type_to_umbriel is not None:
            destination_umbriel = umbriel_by_label.get(dest_label, False)
        else:
            destination_umbriel = dest_section == "panels.umbriel.title"
        if (destination_umbriel or
                (is_animation_file and dest_group not in (None, "shell")) or
                qml_file.stem in UMBRIEL_GROUPED_COMPONENT_HOSTS):
            if "CompositorService.isUmbriel" not in conditions:
                conditions.append("CompositorService.isUmbriel")

        entry = {
            "labelKey": label_key,
            "descriptionKey": desc_key,
            "widget": widget_type,
            "tab": dest_index,
            "tabLabel": dest_label,
            "subTab": dest_sub_tab,
        }
        # A grouped settings page has one scroll, not an NTabView. Its
        # search results must reveal the card before the highlight scroll.
        if dest_group:
            entry["group"] = dest_group
        if dest_sub_tab_label is not None:
            entry["subTabLabel"] = dest_sub_tab_label
        if dest_section:
            entry["sectionLabel"] = dest_section
        if conditions:
            entry["visibleWhen"] = conditions

        entries.append(entry)

    if qml_file.name == "UmbrielKeybindsPage.qml":
        custom_index = type_to_index.get("CustomShortcuts")
        custom_label = type_to_label.get("CustomShortcuts")
        if custom_index is not None and custom_label:
            custom_conditions = []
            if type_to_umbriel is not None:
                if type_to_umbriel.get("CustomShortcuts"):
                    custom_conditions.append("CompositorService.isUmbriel")
            elif type_to_section.get("CustomShortcuts", "") == "panels.umbriel.title":
                custom_conditions.append("CompositorService.isUmbriel")
            custom_entry = {
                "labelKey": custom_label,
                "descriptionKey": None,
                "widget": "",
                "tab": custom_index,
                "tabLabel": custom_label,
                "subTab": None,
                "sectionLabel": type_to_section.get("CustomShortcuts", ""),
            }
            if custom_conditions:
                custom_entry["visibleWhen"] = custom_conditions
            entries.append(custom_entry)

    return entries


def main():
    if not TABS_DIR.exists():
        print(f"Error: Tabs directory not found: {TABS_DIR}", file=sys.stderr)
        sys.exit(1)

    settings_content = SETTINGS_DIR / "SettingsContent.qml"
    if not settings_content.exists():
        print(f"Error: SettingsContent.qml not found: {settings_content}", file=sys.stderr)
        sys.exit(1)

    # Build type -> tabsModel index/label/section mappings from SettingsContent.qml
    content = settings_content.read_text()
    type_to_index, type_to_label, type_to_section, type_to_umbriel = build_tab_mappings(content)

    if not type_to_index:
        print("Error: Could not parse tab model from SettingsContent.qml", file=sys.stderr)
        sys.exit(1)

    print(f"Parsed {len(type_to_index)} tab types from SettingsContent.qml")

    all_entries = []
    seen_labels = set()

    # Scan all QML files in Tabs/ (recursive)
    for qml_file in sorted(TABS_DIR.rglob("*.qml")):
        entries = extract_entries(qml_file, type_to_index, type_to_label, type_to_section, type_to_umbriel)
        for entry in entries:
            if entry["labelKey"] not in seen_labels:
                seen_labels.add(entry["labelKey"])
                all_entries.append(entry)

    # Write output
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with open(OUTPUT, "w") as f:
        json.dump(all_entries, f, indent=2)

    print(f"Generated {len(all_entries)} entries -> {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
