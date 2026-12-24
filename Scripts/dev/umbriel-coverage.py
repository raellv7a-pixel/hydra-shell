#!/usr/bin/env python3
"""Static coverage audit: installed Umbriel config schema vs Hydra GUI editors.

This script is deliberately read-only and reproducible: it reads the installed
`umbriel config schema --json` (or `--schema FILE`), evaluates the REAL
UmbrielFieldSchema.js filters through Node (Scripts/dev/umbriel-schema-filters.mjs),
parses every `UmbrielStudioFields` route/exclusion in the Hydra Umbriel pages,
matches evidenced manual/template/other-page editors, and reports every schema
option path by path.

It is an evidence audit, not a functional/runtime proof: a path in category
"editor", "manual" or "dynamic" means static source evidence exists in the
working tree. See --json for the complete machine-readable report.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UMBRIEL_DIR = ROOT / "Modules/Panels/Settings/Tabs/Umbriel"
SCHEMA_JS = UMBRIEL_DIR / "UmbrielFieldSchema.js"
FILTER_HELPER = Path(__file__).resolve().parent / "umbriel-schema-filters.mjs"
CONTAINER_TYPES = {"table", "map", "array_of_tables"}

CATEGORIES = [
    ("editor", "leaf covered by UmbrielStudioFields through real UmbrielFieldSchema.js filters"),
    ("manual", "fixed schema path covered only by an evidenced manual/template/other-page Hydra editor"),
    ("dynamic", "name-dependent, wildcard or conditionally rendered schema path covered through a template/dynamic editor"),
    ("structural", "container option (table/map/array_of_tables) excluded from leaf editors"),
    ("no-interface", "leaf schema option with no editor evidence found"),
    ("uncertain", "editor evidence is ambiguous, stale or contradicts the real filter/domain ownership"),
    ("out-of-scope", "infrastructure/system option intentionally outside Hydra GUI editing scope"),
]


def rel(path: Path) -> str:
    try:
        return path.relative_to(ROOT).as_posix()
    except ValueError:
        return str(path)


def sha256(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def load_schema(schema_file: str | None):
    if schema_file:
        source = {"kind": "file", "value": schema_file}
        text = Path(schema_file).read_text(encoding="utf-8")
    else:
        command = ["umbriel", "config", "schema", "--json"]
        result = subprocess.run(command, capture_output=True, text=True)
        if result.returncode != 0:
            message = (result.stderr or result.stdout).strip()
            raise SystemExit(f"umbriel config schema --json failed ({result.returncode}): {message}")
        source = {"kind": "command", "value": " ".join(command)}
        text = result.stdout
    try:
        data = json.loads(text)
    except json.JSONDecodeError as error:
        raise SystemExit(f"Invalid Umbriel schema JSON: {error}")
    if not isinstance(data, dict) or not isinstance(data.get("options"), list):
        raise SystemExit("Umbriel schema JSON has no options array")
    return data, source, sha256(text)


def js_unescape(text: str) -> str:
    try:
        return json.loads('"' + text + '"')
    except json.JSONDecodeError:
        return text


def decode_js_string(expr: str):
    expr = expr.strip()
    if len(expr) >= 2 and expr[0] == '"' and expr[-1] == '"':
        try:
            return json.loads(expr)
        except json.JSONDecodeError:
            return None
    return None


def balanced_end(text: str, start: int, open_char: str = "{", close_char: str = "}") -> int:
    """Return index of matching close_char, ignoring comments and strings."""
    depth = 0
    i = start
    quote = None
    escape = False
    line_comment = False
    block_comment = False
    length = len(text)
    while i < length:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < length else ""
        if line_comment:
            if ch == "\n":
                line_comment = False
            i += 1
            continue
        if block_comment:
            if ch == "*" and nxt == "/":
                block_comment = False
                i += 2
                continue
            i += 1
            continue
        if quote:
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == quote:
                quote = None
            i += 1
            continue
        if ch == "/" and nxt == "/":
            line_comment = True
            i += 2
            continue
        if ch == "/" and nxt == "*":
            block_comment = True
            i += 2
            continue
        if ch in ('"', "'", "`"):
            quote = ch
            i += 1
            continue
        if ch == open_char:
            depth += 1
        elif ch == close_char:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def extract_property(block: str, name: str):
    match = re.search(r"(?m)^[ \t]*" + re.escape(name) + r"\s*:\s*", block)
    if not match:
        return None
    i = match.end()
    depth = 0
    quote = None
    escape = False
    out = []
    length = len(block)
    while i < length:
        ch = block[i]
        if quote:
            out.append(ch)
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == quote:
                quote = None
            i += 1
            continue
        if ch in ('"', "'", "`"):
            quote = ch
            out.append(ch)
            i += 1
            continue
        if ch in "[({":
            depth += 1
        elif ch in "])}":
            depth = max(0, depth - 1)
        if ch == "\n" and depth == 0:
            break
        out.append(ch)
        i += 1
    return "".join(out).strip().rstrip(";")


def animation_event_keys():
    source = (UMBRIEL_DIR / "UmbrielFieldAnimation.js").read_text(encoding="utf-8")
    match = re.search(r"const\s+EVENTS\s*=\s*\[(.*?)\];", source, re.S)
    if not match:
        return [], f"{rel(UMBRIEL_DIR / 'UmbrielFieldAnimation.js')}: EVENTS array not found"
    keys = re.findall(r'key\s*:\s*"([^"]+)"', match.group(1))
    return keys, None


def parse_exclude_expression(expr: str | None, event_keys):
    if expr is None or expr.strip() in ("", "[]"):
        return [], None, None
    if "excludeForRule" in expr:
        return [], "device-types", None
    core = expr.strip()
    use_events = False
    match = re.match(r"^(.*?)\.concat\(\s*Animation\.eventKeys\(\)\s*\)$", core, re.S)
    if match:
        core = match.group(1).strip()
        use_events = True
    if not core.startswith("[") or not core.endswith("]"):
        return None, None, f"unresolved exclude expression: {expr.strip()[:120]}"
    items = [js_unescape(item) for item in re.findall(r'"((?:\\.|[^"\\])*)"', core)]
    if use_events:
        items.extend(event_keys)
    return items, None, None


def resolve_path_expression(expr: str | None, event_keys, file_rel: str):
    if expr is None:
        return None, None, f"{file_rel}: UmbrielStudioFields without path expression"
    literal = decode_js_string(expr)
    if literal is not None:
        return [literal], None, None
    dynamic = re.match(
        r'^"([^"]*)\."\s*\+\s*(?:root\.)?(?:eventKey|eventSection\.modelData\.key|event\.key|modelData\.key)$',
        expr.strip(),
    )
    if dynamic and dynamic.group(1) == "animation":
        page = (UMBRIEL_DIR / "UmbrielAnimationPage.qml").read_text(encoding="utf-8")
        motion = (UMBRIEL_DIR / "UmbrielMotionEventSection.qml").read_text(encoding="utf-8")
        if "model: Animation.EVENTS" not in page and "Animation.EVENTS" not in page:
            return None, None, f"{file_rel}: animation event resolver lost Animation.EVENTS evidence"
        if "eventKey" not in motion and "eventSection.modelData.key" not in expr:
            return None, None, f"{file_rel}: animation event resolver lost eventKey evidence"
        return [f"animation.{key}" for key in event_keys], {
            "kind": "animation-events",
            "expression": expr.strip(),
            "keys_source": rel(UMBRIEL_DIR / "UmbrielFieldAnimation.js"),
            "keys": event_keys,
        }, None
    return None, None, f"{file_rel}: unresolved dynamic path expression: {expr.strip()[:120]}"


def discover_studio_routes(event_keys):
    routes = []
    routes_with_dynamic_excludes = []
    unresolved = []
    files_scanned = []
    for path in sorted(UMBRIEL_DIR.rglob("*.qml")):
        qml = path.read_text(encoding="utf-8")
        if "UmbrielStudioFields" not in qml:
            continue
        files_scanned.append(rel(path))
        for match in re.finditer(r"\bUmbrielStudioFields\s*\{", qml):
            open_brace = match.end() - 1
            close_brace = balanced_end(qml, open_brace)
            if close_brace < 0:
                unresolved.append({"source": rel(path), "error": "unbalanced UmbrielStudioFields block"})
                continue
            block = qml[open_brace : close_brace + 1]
            line = qml.count("\n", 0, match.start()) + 1
            path_expr = extract_property(block, "path")
            exclude_expr = extract_property(block, "exclude")
            prefixes, resolver, error = resolve_path_expression(path_expr, event_keys, rel(path))
            if error:
                unresolved.append({"source": rel(path), "line": line, "error": error})
                continue
            excludes, dynamic_exclude, error = parse_exclude_expression(exclude_expr, event_keys)
            if error:
                unresolved.append({"source": rel(path), "line": line, "error": error})
                continue
            for prefix in prefixes:
                route = {
                    "id": f"{rel(path)}:{line}:{prefix}",
                    "source": rel(path),
                    "line": line,
                    "prefix": prefix,
                    "path_expression": path_expr,
                    "exclude": excludes,
                    "exclude_expression": exclude_expr,
                    "dynamic_path": bool(resolver),
                    "dynamic_exclude": dynamic_exclude,
                    "resolver": resolver,
                }
                if dynamic_exclude == "device-types":
                    routes_with_dynamic_excludes.append(route)
                else:
                    route["_query_id"] = route["id"]
                    routes.append(route)
    return routes, routes_with_dynamic_excludes, unresolved, files_scanned


def parse_device_ui():
    path = UMBRIEL_DIR / "UmbrielFieldDeviceSection.qml"
    text = path.read_text(encoding="utf-8")

    def function_body(name):
        match = re.search(r"function\s+" + re.escape(name) + r"\s*\([^)]*\)\s*\{", text)
        if not match:
            return None
        end = balanced_end(text, match.end() - 1)
        return text[match.end() : end] if end >= 0 else None

    def first_array(body, pattern):
        if not body:
            return []
        match = re.search(pattern, body, re.S)
        return re.findall(r'"([^"]+)"', match.group(1)) if match else []

    allowed_body = function_body("allowedFields")
    all_body = function_body("allDeviceFields")
    exclude_body = function_body("excludeForRule")
    common = first_array(allowed_body, r"const\s+common\s*=\s*\[(.*?)\]")
    keyboard = first_array(allowed_body, r"const\s+keyboard\s*=\s*\[(.*?)\]")
    mouse = first_array(allowed_body, r"const\s+mouse\s*=\s*\[(.*?)\]")
    touchpad = first_array(allowed_body, r"const\s+touchpad\s*=\s*\[(.*?)\]")
    all_fields = first_array(all_body, r"return\s*\[(.*?)\]")
    verified = bool(
        allowed_body
        and all_body
        and exclude_body
        and '["name"]' in exclude_body
        and "root.allDeviceFields()" in exclude_body
        and common
        and keyboard
        and mouse
        and touchpad
        and all_fields
    )
    allowed_by_type = {
        "keyboard": sorted(set(common) | set(keyboard)),
        "mouse": sorted(set(common) | set(mouse)),
        "touchpad": sorted(set(common) | set(touchpad)),
    }
    allowed_union = sorted(set(common) | set(keyboard) | set(mouse) | set(touchpad))
    all_set = set(all_fields)
    always_excluded = ["name"]
    untyped_allowed = sorted(set(common) | set(keyboard) | set(mouse) | set(touchpad))
    scenarios = {
        "untyped": {
            "types": [],
            "allowed": untyped_allowed,
            "exclude": ["name"] + [field for field in all_fields if field not in set(untyped_allowed)],
        },
    }
    for kind, allowed in allowed_by_type.items():
        scenarios[kind] = {
            "types": [kind],
            "allowed": allowed,
            "exclude": ["name"] + [field for field in all_fields if field not in set(allowed)],
        }
    return {
        "source": rel(path),
        "verified": verified,
        "common": common,
        "keyboard": keyboard,
        "mouse": mouse,
        "touchpad": touchpad,
        "all_fields": all_fields,
        "allowed_by_type": allowed_by_type,
        "allowed_union": allowed_union,
        "unexpected_allowed_not_in_all_fields": sorted(set(allowed_union) - all_set),
        "unexpected_all_fields_not_allowed": sorted(all_set - set(allowed_union) - set(always_excluded)),
        "scenarios": scenarios,
        "lines": {
            "allowedFields": text.count("\n", 0, text.find("function allowedFields")) + 1,
            "excludeForRule": text.count("\n", 0, text.find("function excludeForRule")) + 1,
            "allDeviceFields": text.count("\n", 0, text.find("function allDeviceFields")) + 1,
        },
    }


def run_real_filters(options, queries):
    payload = json.dumps({"options": options, "queries": queries}, ensure_ascii=False)
    result = subprocess.run(
        ["node", str(FILTER_HELPER), str(SCHEMA_JS)],
        input=payload,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        message = (result.stderr or result.stdout).strip()
        raise SystemExit(f"Node filter helper failed ({result.returncode}): {message}")
    return json.loads(result.stdout)


def is_excluded(relative_key: str, exclude: list[str]) -> bool:
    for raw in exclude or []:
        entry = str(raw or "").strip(".")
        if not entry:
            continue
        if relative_key in (entry, entry + "[]") or relative_key.startswith((entry + ".", entry + "[].")):
            return True
    return False


def relative_key(path: str, prefix: str) -> str:
    if prefix and path.startswith(prefix + "."):
        return path[len(prefix) + 1 :]
    return path


def template_matches(template: str, path: str) -> bool:
    template_parts = template.split(".")
    path_parts = path.split(".")
    if len(template_parts) != len(path_parts):
        return False
    for expected, actual in zip(template_parts, path_parts):
        if expected == "<name>":
            if not actual:
                return False
            continue
        if expected != actual:
            return False
    return True


def manual_evidence_specs():
    """Evidenced Hydra GUI editors outside schema-driven UmbrielStudioFields.

    Each source needle is checked against the working tree at runtime; stale
    evidence is reported as a warning and does not silently count as coverage.
    """
    def src(relative, *needles):
        return {"file": relative, "needles": list(needles)}

    up = "Modules/Panels/Settings/Tabs/Umbriel/"
    specs = [
        {
            "id": "appearance-title-bar-buttons",
            "kind": "manual",
            "summary": "Title-bar button ordering (generic appearance.title_bar route excludes buttons)",
            "paths": ["appearance.title_bar.buttons"],
            "sources": [
                src(up + "UmbrielAppearancePage.qml", 'exclude: ["buttons"]', "UmbrielFieldButtonOrder"),
                src(up + "UmbrielFieldButtonOrder.qml", "appearance.title_bar.buttons"),
            ],
        },
        {
            "id": "input-keyboard-presets",
            "kind": "manual",
            "summary": "Keyboard layout/variant/model/options pickers with custom fallback",
            "paths": ["input.keyboard.layout", "input.keyboard.variant", "input.keyboard.model", "input.keyboard.options"],
            "sources": [
                src(up + "UmbrielInputPage.qml", "UmbrielFieldKeyboard", 'exclude: ["layout", "variant", "model", "options"]'),
                src(up + "UmbrielFieldKeyboard.qml", 'changed("layout"', 'changed("variant"', 'changed("model"', 'changed("options"'),
            ],
        },
        {
            "id": "input-scroll-factor",
            "kind": "manual",
            "summary": "Uniform or per-axis mouse/touchpad scroll_factor editor (float_or_table union)",
            "paths": [
                "input.mouse.scroll_factor", "input.mouse.scroll_factor.horizontal", "input.mouse.scroll_factor.vertical",
                "input.touchpad.scroll_factor", "input.touchpad.scroll_factor.horizontal", "input.touchpad.scroll_factor.vertical",
            ],
            "sources": [
                src(up + "UmbrielInputPage.qml", "UmbrielFieldScrollFactor", 'page.setPath("input.mouse.scroll_factor"', 'page.setPath("input.touchpad.scroll_factor"'),
                src(up + "UmbrielFieldScrollFactor.qml", 'setAxis("horizontal"', 'setAxis("vertical"', "horizontal: root.uniformValue", "vertical: root.uniformValue"),
            ],
        },
        {
            "id": "input-touchpad-gestures",
            "kind": "manual",
            "summary": "Three/four-finger gesture direction grid",
            "paths": [
                f"input.touchpad.gestures.{fingers}.{direction}"
                for fingers in ("three_finger", "four_finger")
                for direction in ("up", "down", "left", "right")
            ],
            "sources": [
                src(up + "UmbrielInputPage.qml", "UmbrielFieldGestureGrid", 'page.setPath("input.touchpad.gestures."'),
                src(up + "UmbrielFieldGestureGrid.qml", 'key: "three_finger"', 'key: "four_finger"', 'key: "up"', 'key: "down"', 'key: "left"', 'key: "right"'),
            ],
        },
        {
            "id": "input-map-to-output",
            "kind": "manual",
            "summary": "Tablet/touch output picker (generic routes exclude map_to_output)",
            "paths": ["input.tablet.map_to_output", "input.touch.map_to_output"],
            "sources": [
                src(up + "UmbrielInputPage.qml", 'page.setPath("input.tablet.map_to_output"', 'page.setPath("input.touch.map_to_output"', "UmbrielOutputPicker"),
            ],
        },
        {
            "id": "input-device-name",
            "kind": "manual",
            "summary": "Per-device rule name selected from hardware inventory / manual name input",
            "paths": ["input.device[].name"],
            "sources": [
                src(up + "UmbrielFieldDeviceSection.qml", 'result = ["name"]', 'root.store.set("input.device"', "function excludeForRule", "manualDeviceInput"),
            ],
        },
        {
            "id": "overview-settings",
            "kind": "manual",
            "summary": "Overview page settings (Hydra settings fragment, not Studio draft)",
            "paths": [
                "overview.zoom", "overview.scroll_factor_horizontal", "overview.scroll_factor_vertical",
                "overview.background_blur", "overview.workspace_wallpaper", "overview.shortcuts",
                "overview.shortcut_keys", "overview.titles", "overview.close_buttons", "overview.right_button_pan",
                "overview.spread.workspace_strip", "overview.spread.all_workspaces", "overview.spread.all_outputs",
            ],
            "sources": [
                src(
                    up + "UmbrielOverviewCard.qml",
                    *[f'updateOverview("{field}"' for field in (
                        "zoom", "scroll_factor_horizontal", "scroll_factor_vertical", "background_blur",
                        "workspace_wallpaper", "shortcuts", "shortcut_keys", "titles", "close_buttons", "right_button_pan",
                    )],
                    *[f'updateOverviewSpread("{field}"' for field in ("workspace_strip", "all_workspaces", "all_outputs")],
                ),
                src("Scripts/python/umbriel_settings.py", "OVERVIEW = {", "SPREAD = {", "'zoom': 0.5", "'right_button_pan': False", "'shortcut_keys': '1234567890'"),
            ],
        },
        {
            "id": "workspaces-settings",
            "kind": "manual",
            "summary": "Named-workspace behavior page (plural workspaces domain)",
            "paths": ["workspaces.empty_above", "workspaces.back_and_forth", "workspaces.cross_output_switch"],
            "sources": [
                src(
                    up + "UmbrielWorkspacesCard.qml",
                    'updateWorkspaces("empty_above"', 'updateWorkspaces("back_and_forth"', 'updateWorkspaces("cross_output_switch"',
                ),
                src("Scripts/python/umbriel_settings.py", "WORKSPACES = {", "'cross_output_switch': 'focus'"),
            ],
        },
        {
            "id": "focus-settings",
            "kind": "manual",
            "summary": "Mouse focus behavior page, including optional follows_mouse_max_scroll",
            "paths": [
                "input.focus.follows_mouse", "input.focus.hover_raises", "input.focus.hover_raise_delay_ms",
                "input.focus.refocus_raises", "input.focus.follows_mouse_max_scroll",
            ],
            "sources": [
                src(
                    up + "UmbrielFocusCard.qml",
                    'updateInputFocus("follows_mouse"', 'updateInputFocus("hover_raises"', 'updateInputFocus("hover_raise_delay_ms"',
                    'updateInputFocus("refocus_raises"', 'updateInputFocus("follows_mouse_max_scroll"', 'clearInputFocusField("follows_mouse_max_scroll"',
                ),
                src("Scripts/python/umbriel_settings.py", "INPUT_FOCUS = {", "INPUT_FOCUS_OPTIONAL", 'follows_mouse_max_scroll'),
            ],
        },
        {
            "id": "hot-corners-settings",
            "kind": "manual",
            "summary": "Four hot corners with enable/delay/action",
            "paths": [
                f"hot_corners.{corner}.{field}"
                for corner in ("top_left", "top_right", "bottom_left", "bottom_right")
                for field in ("enabled", "delay_ms", "action")
            ],
            "sources": [
                src(
                    up + "UmbrielHotCornersCard.qml",
                    'key: "top_left"', 'key: "top_right"', 'key: "bottom_left"', 'key: "bottom_right"',
                    'updateCorner(cornerBlock.modelData.key, "enabled"', 'updateCorner(cornerBlock.modelData.key, "delay_ms"',
                    'updateCorner(cornerBlock.modelData.key, "action"', "UmbrielActionPicker",
                ),
                src("Scripts/python/umbriel_settings.py", "CORNERS = (", "CORNER = {", "'delay_ms': 500", "'action': ''"),
            ],
        },
        {
            "id": "sharing-confirmation",
            "kind": "manual",
            "summary": "Screencast confirmation toggle on Sharing page",
            "paths": ["screencast.disable_dynamic_confirmation"],
            "sources": [
                src(up + "UmbrielSharingCard.qml", "UmbrielSettingsStore.updateSharingConfirmation"),
                src("Scripts/python/umbriel_settings.py", "disable_dynamic_confirmation"),
            ],
        },
        {
            "id": "layout-mode",
            "kind": "manual",
            "summary": "Global layout mode picker (generic layout route excludes mode)",
            "paths": ["layout.mode"],
            "sources": [
                src(up + "UmbrielLayoutPage.qml", "UmbrielLayoutModePicker", 'root.store.set("layout.mode", mode)'),
            ],
        },
        {
            "id": "workspace-editor",
            "kind": "manual",
            "summary": "Workspace entry identity/output/order/layout mode; layout sub-route excludes mode",
            "paths": [
                "workspace[].name", "workspace[].index", "workspace[].output", "workspace[].home_output",
                "workspace[].order", "workspace[].persistent", "workspace[].layout.mode",
            ],
            "sources": [
                src(
                    up + "UmbrielLayoutWorkspaceEditor.qml",
                    'applyField("name"', 'applyField("index"', 'applyField("output"', 'applyField("home_output"',
                    'applyField("order"', 'applyField("persistent"', 'applyField("layout.mode"', 'exclude: ["mode"]',
                ),
            ],
        },
        {
            "id": "scratchpad-fields",
            "kind": "manual",
            "summary": "Scratchpad name/behavior/launch rules; layout fields are schema-driven separately",
            "paths": [
                "scratchpad[].name", "scratchpad[].modal", "scratchpad[].sticky",
                "scratchpad[].proportional_size", "scratchpad[].capture_launches",
                "scratchpad[].hide_when_empty", "scratchpad[].spawn_when_empty",
            ],
            "sources": [
                src(
                    up + "UmbrielPadAdvanced.qml",
                    'updatePadField(root.padIndex, "modal"', 'updatePadField(root.padIndex, "sticky"',
                    'updatePadField(root.padIndex, "proportional_size"', 'updatePadField(root.padIndex, "capture_launches"',
                    'updatePadField(root.padIndex, "hide_when_empty"',
                ),
                src(up + "UmbrielScratchpadsPage.qml", 'root.updatePadField(index, "spawn_when_empty"', "PadLogic.createPad", "PadLogic.renamePad", "PadLogic.deletePad"),
                src(up + "UmbrielPadLogic.js", "function createPad", "function renamePad", '"name": check.name'),
            ],
        },
        {
            "id": "rules-guided-fields",
            "kind": "manual",
            "summary": "Guided window-rule criteria/actions (also reachable through generic window_rule[] route)",
            "paths": [
                "window_rule[].match.app_id", "window_rule[].match.title", "window_rule[].match.output",
                "window_rule[].match.layout", "window_rule[].default_floating", "window_rule[].default_maximize",
                "window_rule[].default_fullscreen", "window_rule[].default_output", "window_rule[].default_workspace",
                "window_rule[].default_scratchpad", "window_rule[].opacity", "window_rule[].blur",
                "window_rule[].block_capture",
            ],
            "sources": [
                src(up + "UmbrielRuleCriteria.qml", 'applyMatch("app_id"', 'applyMatch("title"', 'applyMatch("output"', 'applyMatch("layout"'),
                src(
                    up + "UmbrielRuleActions.qml",
                    'apply("default_workspace"', 'apply("default_scratchpad"', 'apply("default_floating"',
                    'apply("default_maximize"', 'apply("default_fullscreen"', 'apply("default_output"',
                    'apply("opacity"', 'apply("blur"', 'apply("block_capture"',
                ),
                src(up + "UmbrielRulesPage.qml", 'root.store.set("window_rule"'),
            ],
        },
        {
            "id": "layers-guided-fields",
            "kind": "manual",
            "summary": "Guided layer-rule criteria/effects (also reachable through generic layer_rule[] route)",
            "paths": [
                "layer_rule[].match.namespace", "layer_rule[].match.layer", "layer_rule[].blur",
                "layer_rule[].blur_popups", "layer_rule[].blur_optimized",
                "layer_rule[].block_capture", "layer_rule[].dim_behind",
            ],
            "sources": [
                src(
                    up + "UmbrielRuleLayerEditor.qml",
                    'applyMatch("namespace"', 'applyMatch("layer"', 'applyEffect("blur"', 'applyEffect("blur_popups"',
                    'applyEffect("blur_optimized"', 'applyEffect("block_capture"', 'applyEffect("dim_behind"',
                ),
                src(up + "UmbrielLayersPage.qml", 'root.store.set("layer_rule"'),
            ],
        },
        {
            "id": "effects-preset-template",
            "kind": "template",
            "summary": "Named effect preset map template (all preset fields, including light sub-table)",
            "paths": [
                f"effects.preset.<name>.{field}"
                for field in (
                    "animated", "kind", "overlay", "padding", "palette", "radius", "shader", "speed",
                    "light.intensity", "light.spread", "light.threshold",
                )
            ],
            "sources": [
                src(
                    up + "UmbrielFieldPresetEditor.qml",
                    'setField("kind"', 'setField("shader"', 'setField("palette"', 'setField("padding"', 'setField("speed"',
                    'setField("animated"', 'setField("overlay"', 'setField("light"',
                    'setLightField("spread"', 'setLightField("intensity"', 'setLightField("threshold"',
                ),
                src(up + "UmbrielFieldEffectPresets.qml", 'root.store.set("effects.preset."'),
            ],
        },
        {
            "id": "effects-pool-template",
            "kind": "template",
            "summary": "Named effect pool map template (kind/selection/choose)",
            "paths": ["effects.pool.<name>.choose", "effects.pool.<name>.kind", "effects.pool.<name>.selection"],
            "sources": [
                src(up + "UmbrielFieldPoolEditor.qml", 'setField("kind"', 'setField("selection"', 'setField("choose"'),
                src(up + "UmbrielFieldEffectPools.qml", 'root.store.set("effects.pool."'),
            ],
        },
        {
            "id": "animation-bezier-template",
            "kind": "template",
            "summary": "Named bezier curve map template (animation.beziers.<name>)",
            "paths": ["animation.beziers.<name>"],
            "sources": [
                src(up + "UmbrielFieldBezierCurves.qml", 'store.set("animation.beziers."', "function updateCurve", "function renameCurve"),
                src(up + "UmbrielFieldAnimation.js", "bezierNames"),
            ],
        },
        {
            "id": "animation-spring-template",
            "kind": "template",
            "summary": "Named spring curve map template (animation.springs.<name> damping/stiffness)",
            "paths": ["animation.springs.<name>.damping", "animation.springs.<name>.stiffness"],
            "sources": [
                src(up + "UmbrielFieldSpringCurves.qml", 'store.set("animation.springs."', "function updateSpring", "function renameSpring", "damping", "stiffness"),
                src(up + "UmbrielFieldAnimation.js", "springNames"),
            ],
        },
        {
            "id": "animation-motion-preset",
            "kind": "manual",
            "summary": "Motion preset buttons write global duration/curve (also reachable through generic animation route)",
            "paths": ["animation.duration_ms", "animation.curve"],
            "sources": [
                src(up + "UmbrielAnimationPage.qml", "function applyPreset", 'page.store.set("animation.duration_ms"', 'page.store.set("animation.curve"'),
                src(up + "UmbrielMotionPresets.qml", "root.applied"),
            ],
        },
        {
            "id": "access-security-rules",
            "kind": "manual",
            "summary": "Security-context rule editor (match.app_id/sandbox_engine and allow_globals)",
            "paths": [
                "security_context_rule[].allow_globals",
                "security_context_rule[].match.app_id",
                "security_context_rule[].match.sandbox_engine",
            ],
            "sources": [
                src(up + "UmbrielAccessSecurityRules.qml", 'root.store.set("security_context_rule"', "UmbrielAccessRuleEditor"),
                src(up + "UmbrielAccessRuleEditor.qml", '"app_id"', '"sandbox_engine"'),
                src(up + "UmbrielAccessPatterns.js", "allow_globals"),
            ],
        },
        {
            "id": "access-shortcut-overrides",
            "kind": "dynamic-manual",
            "summary": "Application shortcut override map (global_shortcuts.<application>.<id> chord)",
            "paths": ["global_shortcuts.<name>.<name>"],
            "sources": [
                src(up + "UmbrielAccessShortcutOverrides.qml", 'draft["global_shortcuts"]', "next[application][id] = String(chord", 'root.store.set("global_shortcuts"'),
            ],
        },
        {
            "id": "access-x11-input",
            "kind": "manual",
            "summary": "X11 input permission toggle (also reachable through generic input route)",
            "paths": ["input.x11_input_allow"],
            "sources": [
                src(up + "UmbrielAccessInputPermission.qml", 'root.store.set("input.x11_input_allow"', "store.draft.input", "NToggle"),
            ],
        },
        {
            "id": "general-advanced-commands",
            "kind": "manual",
            "summary": "General advanced section edits autostart, lid commands and DRM lists through Studio draft -> studio.toml",
            "paths": [
                "general.autostart", "events.lid_close", "events.lid_open",
                "drm.ignored_devices", "drm.ignored_pci_addresses",
            ],
            "sources": [
                src(
                    up + "UmbrielGeneralPage.qml",
                    "function setPath(path, value)",
                    "page.store.set(path, value)",
                    'onEdited: value => page.setPath("general.autostart", value)',
                    'onEdited: value => page.setPath("events.lid_close", value)',
                    'onEdited: value => page.setPath("events.lid_open", value)',
                    'onEdited: value => page.setPath("drm.ignored_devices", value)',
                    'onEdited: value => page.setPath("drm.ignored_pci_addresses", value)',
                    "UmbrielGeneralListField {",
                    "UmbrielGeneralCommandField {",
                ),
                src(
                    up + "UmbrielGeneralListField.qml",
                    "signal edited(var value)",
                    "root.edited(next.length === 0 && fallbackItems.length === 0 ? undefined : next)",
                ),
                src(
                    up + "UmbrielGeneralCommandField.qml",
                    "signal edited(var value)",
                    "root.edited(result.value)",
                ),
                src("Modules/Panels/Settings/SettingsContent.qml", "UmbrielGeneralPage {}"),
                src(
                    "Services/Compositor/UmbrielStudioStore.qml",
                    "function set(path, value)",
                    "function save()",
                    'writeProcess.command = ["python3", root.script, "save", JSON.stringify(root.draft), root.revision]',
                ),
                src(
                    "Scripts/python/umbriel_studio.py",
                    "STUDIO_DOMAINS = (",
                    "'keybinds', 'general', 'events', 'drm',",
                    "'environment', 'output',",
                    "def validate_draft(draft):",
                    "def save_state(draft, expected_revision=None, reload=True):",
                    "umbriel_config.commit('studio', content, reload=reload, expected_revision=expected_revision)",
                ),
            ],
            "notes": "General page is mounted in SettingsContent; autostart/command/list controls write the draft then persist studio.toml after native validation.",
        },
        {
            "id": "general-environment-map",
            "kind": "manual",
            "summary": "General advanced environment editor writes environment.<name> through Studio draft -> studio.toml",
            "paths": ["environment.<name>"],
            "sources": [
                src(
                    up + "UmbrielGeneralPage.qml",
                    "UmbrielGeneralEnvironment {",
                    'path: "environment"',
                    "UmbrielIncludesCard {",
                ),
                src(
                    up + "UmbrielGeneralEnvironment.qml",
                    'root.store.set(root.path + "." + key, value)',
                    'root.store.set(root.path + "." + newKey, currentValue)',
                    'root.store.set(root.path + "." + oldKey, undefined)',
                    'root.store.set(root.path + "." + name, value)',
                    'root.store.set(root.path + "." + key, undefined)',
                ),
                src("Modules/Panels/Settings/SettingsContent.qml", "UmbrielGeneralPage {}"),
                src(
                    "Services/Compositor/UmbrielStudioStore.qml",
                    "function _updateEnvironmentPath(key, value)",
                    "root.draft = Studio.updated(root.draft, \"environment\"",
                    "function save()",
                    'writeProcess.command = ["python3", root.script, "save", JSON.stringify(root.draft), root.revision]',
                ),
                src(
                    "Scripts/python/umbriel_studio.py",
                    "STUDIO_DOMAINS = (",
                    "'environment', 'output',",
                    "def validate_draft(draft):",
                    "def save_state(draft, expected_revision=None, reload=True):",
                    "umbriel_config.commit('studio', content, reload=reload, expected_revision=expected_revision)",
                ),
            ],
            "notes": "Each environment key is written individually into the draft map; empty maps are pruned by the Studio backend.",
        },
        {
            "id": "includes-master-lists",
            "kind": "manual",
            "summary": "General advanced IncludesCard edits include.files and include.optional.files through UmbrielIncludesStore -> umbriel_includes.py",
            "paths": ["include.files", "include.optional.files"],
            "sources": [
                src(
                    up + "UmbrielIncludesCard.qml",
                    "root.store.addPath(requiredInput.text, true)",
                    "root.store.addPath(optionalInput.text, false)",
                    "root.store.removePath(",
                    "root.store.movePath(",
                    "root.store.apply()",
                ),
                src(up + "UmbrielGeneralPage.qml", "UmbrielIncludesCard {"),
                src("Modules/Panels/Settings/SettingsContent.qml", "UmbrielGeneralPage {}"),
                src(
                    "Services/Compositor/UmbrielIncludesStore.qml",
                    'Quickshell.shellDir + "/Scripts/python/umbriel_includes.py"',
                    "function startApply(required, optional, mode)",
                    "writeProcess.command = [",
                    '"apply",',
                    'JSON.stringify({ "required": required, "optional": optional })',
                ),
                src(
                    "Scripts/python/umbriel_includes.py",
                    "TARGETS = (('include', 'files'), ('include', 'optional', 'files'))",
                    "def _render_master(text, data, plan, required, optional, newline):",
                    "include['files'] = list(required)",
                    "optional_table['files'] = list(optional)",
                    "_validate_native(candidate, directory, master)",
                    "atomic(master, candidate)",
                    "def apply(required, optional, expected_revision=None, *, reload=True):",
                    "result = apply(required, optional, sys.argv[3])",
                ),
            ],
            "notes": "Includes are intentionally outside the Studio draft; UmbrielIncludesCard is mounted in General advanced and writes the master config include lists via the validated include backend.",
        },
        {
            "id": "keybinds-page",
            "kind": "other-page",
            "summary": "Shortcuts Studio (Umbriel > Atalhos) edits the complete keybind row set through ShortcutStudioStore and umbriel_shortcut_studio.py, writing [keybinds] tables or compact action strings into a private candidate activated by umbriel config-replace with a 20-second provisional watchdog.",
            "paths": [
                "keybinds.<name>", "keybinds.<name>.action", "keybinds.<name>.release",
                "keybinds.<name>.submap", "keybinds.<name>.repeat",
                "keybinds.<name>.allow_when_locked", "keybinds.<name>.allow_when_inhibited",
                "keybinds.<name>.cooldown_ms",
            ],
            "sources": [
                src(
                    up + "UmbrielKeybindsCard.qml",
                    "ShortcutStudioStore",
                    "property string profileMode",
                    "s.refresh()",
                ),
                src(
                    up + "ShortcutEditor.qml",
                    "property var row: null",
                    "property bool customOnly: false",
                    "signal accepted(var item, string resolution)",
                    "signal cancelled()",
                    "Chords.effective(root.draft.chord",
                    "store.canSwap(root.draft)",
                ),
                src(
                    up + "ShortcutProfiles.qml",
                    'property string mode: "consent"',
                    "signal closed()",
                    "signal started()",
                    "readonly property var store: ShortcutStudioStore",
                    "function onPreviewReady(items)",
                ),
                src(
                    "Services/Compositor/ShortcutStudioStore.qml",
                    "function request(op, args)",
                    "function begin(list, draftName, draftId)",
                    "function update(row, resolution)",
                    "function apply()",
                    'root.request("resume", {})',
                    'return root.request("apply", {',
                    "readonly property var conflicts: {",
                    "signal previewReady(var items)",
                ),
                src(
                    up + "Chords.js",
                    "function normalize(value)",
                    "function conflicts(rows, mod)",
                    "function fromEvent(event)",
                ),
                src(
                    "Scripts/python/umbriel_shortcut_studio.py",
                    "TTL_SECONDS = 20",
                    "def _op_status(request):",
                    "def _op_resume(request):",
                    "def _op_apply(request):",
                    "def _op_confirm(request):",
                    "def _op_rollback(request):",
                    "def _op_original(request):",
                    "def _op_preview(request):",
                    "def _op_history(request):",
                    "def _op_import(request):",
                    "def _op_export(request):",
                    "candidate, tree = _build_candidate(inv, rows, \"apply\")",
                    "def _spawn_watchdog(token):",
                    "pending = _pending_or_none()",
                    "live = _rows_match_live(rows, _live_result())",
                    "response = {",
                ),
                src(
                    "Scripts/python/umbriel_shortcut_runtime.py",
                    "ROW_FIELDS = {",
                    "def validate_rows(rows, mod_key=\"Super\"):",
                    "def _generate_keybinds(rows):",
                    'lines = ["[keybinds]"]',
                    "def build(master, sources, rows, dest):",
                    "generated_text = _generate_keybinds(rows)",
                    "def activate(path):",
                    '["umbriel", "config", "validate", "-c", str(candidate)],',
                    '["umbriel", "config-replace", str(candidate)],',
                    "def live_rows():",
                    '["umbriel", "config", "get", "keybinds"],',
                ),
                src(
                    "Scripts/python/umbriel_shortcut_import.py",
                    "def catalog_rows():",
                    "return [_catalog_row(entry) for entry in binds.CATALOG]",
                    "def _read_regular(path, *, required=True):",
                    "stat.S_ISLNK(info.st_mode)",
                ),
                src(
                    "Scripts/python/umbriel_keybinds.py",
                    "CATALOG = [",
                    "IPC = {",
                    "def chord(value):",
                    "def compact_blockers(row):",
                    "def validate_state(state):",
                ),
            ],
            "notes": "Schema type is string_or_table; the Studio writes both the table form with release/submap/repeat/locked/inhibited/cooldown options and the explicit compact action string when no table-only option is set. Profiles are stored separately, the original config is preserved, apply is always provisional for 20 seconds with an independent watchdog, and legacy generate/commit are not used for new profiles.",
        },
        {
            "id": "output-monitor-layout",
            "kind": "other-page",
            "summary": "Display > MonitorLayout edits output geometry through umbriel_config.py outputs fragment",
            "paths": [
                "output.<name>.enabled", "output.<name>.mode", "output.<name>.position",
                "output.<name>.scale", "output.<name>.transform",
            ],
            "sources": [
                src("Scripts/python/umbriel_config.py", "def output_config", "[output.", "'enabled = '", "'mode = '", "'position = '", "'scale = '", "'transform = '"),
                src("Services/Hardware/MonitorService.qml", "backendConfig"),
                src("Modules/Panels/Settings/Tabs/Display/MonitorLayout/backends/UmbrielBackend.js", "function buildApplyCommand", "[output."),
                src("Modules/Panels/Settings/Tabs/Display/DisplayTab.qml", "MonitorLayoutSubTab {}", "UmbrielOutputPage {}"),
            ],
            "notes": "Display > Monitor layout writes only enabled/mode/position/scale/transform through outputs.toml; the remaining 18 output leaves are covered by output-studio-advanced in the Display Studio tab.",
        },
        {
            "id": "output-studio-advanced",
            "kind": "manual",
            "summary": "Display > Output Studio page edits the 18 advanced output.<name> options through Studio draft -> studio.toml",
            "paths": [
                f"output.<name>.{field}"
                for field in (
                    "bit_depth", "color_profile", "direct_scanout", "focus_at_startup",
                    "cyclic_workspaces", "tearing", "hdr", "sdr_gamut", "sdr_transfer",
                    "sdr_white", "vrr", "screen_effect", "screen_cast_effect",
                    "layout.mode", "layout.scrolling.default_extent_fraction",
                    "workspaces", "min_workspaces", "workspace_axis",
                )
            ],
            "sources": [
                src(
                    up + "UmbrielOutputPage.qml",
                    "UmbrielOutputFields {",
                    '"direct_scanout", "focus_at_startup", "cyclic_workspaces", "tearing"',
                    '"hdr", "bit_depth", "color_profile", "sdr_gamut", "sdr_transfer", "sdr_white"',
                    '"vrr", "screen_effect", "screen_cast_effect"',
                    '"layout.mode", "layout.scrolling.default_extent_fraction", "workspaces"',
                    '"min_workspaces", "workspace_axis"',
                    "function resetOutput()",
                    'root.store.setOutput(name, "", undefined)',
                ),
                src(
                    up + "UmbrielOutputFields.qml",
                    "function applyEdit(descriptor, value)",
                    'root.store.setOutput(root.outputName, descriptor.key, value)',
                ),
                src(
                    up + "UmbrielOutputField.qml",
                    "function editorComponent(desc)",
                    'if (root.key === "bit_depth")',
                    'if (root.key === "color_profile")',
                    'if (root.key === "workspaces")',
                    "id: boolComponent",
                    "id: numberComponent",
                    "id: enumComponent",
                    "id: textComponent",
                    "id: arrayComponent",
                    "id: effectComponent",
                    "id: bitDepthComponent",
                    "id: colorProfileComponent",
                    "id: workspacesComponent",
                ),
                src(
                    up + "UmbrielOutputSchema.js",
                    "var ADVANCED_KEYS = [",
                    "function descriptors(options, outputName, keys)",
                    'const prefix = "output.<name>.";',
                    "function fieldIssue(descriptor, value)",
                    "function dynamicWorkspaces(value)",
                ),
                src(
                    up + "UmbrielOutputBitDepth.qml",
                    "root.field.edited(parseInt(key, 10))",
                    "root.field.edited(undefined)",
                ),
                src(
                    up + "UmbrielOutputColorProfile.qml",
                    "root.field.edited(key)",
                    "root.field.edited(String(paths[0]))",
                ),
                src(
                    up + "UmbrielOutputWorkspaces.qml",
                    "root.field.edited(root.countValue())",
                    'root.field.edited(list.length > 0 ? list : ["1"])',
                    "root.field.edited(list)",
                ),
                src("Modules/Panels/Settings/Tabs/Display/DisplayTab.qml", "Component { id: umbrielOutputContent; UmbrielOutputPage {} }"),
                src(
                    "Services/Compositor/UmbrielStudioStore.qml",
                    "function set(path, value)",
                    "function setOutput(name, suffix, value)",
                    "Studio.updated(existing, suffix, value)",
                    "function _outputLayoutConflict(path, value)",
                    "function save()",
                    'writeProcess.command = ["python3", root.script, "save", JSON.stringify(root.draft), root.revision]',
                ),
                src(
                    "Scripts/python/umbriel_studio.py",
                    "STUDIO_DOMAINS = (",
                    "'environment', 'output',",
                    "OUTPUT_LAYOUT_FIELDS = ('enabled', 'mode', 'position', 'scale', 'transform')",
                    "def _output_layout_error(draft):",
                    "def validate_draft(draft):",
                    "def generate_toml(draft):",
                    "def save_state(draft, expected_revision=None, reload=True):",
                    "umbriel_config.commit('studio', content, reload=reload, expected_revision=expected_revision)",
                ),
            ],
            "notes": "Monitor layout retains the five basic output leaves; the Display Studio tab writes the other 18 leaves to studio.toml while ownership conflicts and layout-only fields are rejected by the store/backend.",
        },
    ]
    return specs


def verify_manual_evidence(specs, options_by_path):
    warnings = []
    verified_specs = []
    matched_by_path = defaultdict(list)
    for spec in specs:
        all_ok = True
        sources_out = []
        for source in spec["sources"]:
            path = ROOT / source["file"]
            if not path.exists():
                all_ok = False
                sources_out.append({"file": source["file"], "verified": False, "missing": ["<file>"], "line": None})
                warnings.append(f"manual evidence {spec['id']}: missing file {source['file']}")
                continue
            text = path.read_text(encoding="utf-8")
            missing = [needle for needle in source["needles"] if needle not in text]
            line = None
            if source["needles"]:
                found_at = text.find(source["needles"][0])
                if found_at >= 0:
                    line = text.count("\n", 0, found_at) + 1
            ok = not missing
            all_ok = all_ok and ok
            sources_out.append({
                "file": source["file"],
                "needles": source["needles"],
                "verified": ok,
                "missing": missing,
                "line": line,
            })
            if missing:
                warnings.append(f"manual evidence {spec['id']}: {source['file']} missing needles: {missing}")
        matched = sorted(path for path in options_by_path if any(template_matches(template, path) for template in spec["paths"]))
        if not matched:
            all_ok = False
            warnings.append(f"manual evidence {spec['id']}: no schema path matched {spec['paths']}")
        entry = {
            "id": spec["id"],
            "kind": spec.get("kind", "manual"),
            "summary": spec.get("summary", ""),
            "paths": spec["paths"],
            "sources": sources_out,
            "verified": all_ok,
            "matched_paths": matched,
            "notes": spec.get("notes", ""),
        }
        verified_specs.append(entry)
        if all_ok:
            for path in matched:
                matched_by_path[path].append({
                    "rule": spec["id"],
                    "kind": spec.get("kind", "manual"),
                    "summary": spec.get("summary", ""),
                })
    return verified_specs, matched_by_path, warnings


def build_audit(schema_data, schema_source, schema_digest):
    options = [option for option in schema_data.get("options", []) if isinstance(option, dict) and isinstance(option.get("path"), str)]
    options_by_path = {option["path"]: option for option in options}
    warnings = []

    event_keys, event_error = animation_event_keys()
    if event_error:
        warnings.append(event_error)

    routes, dynamic_routes, unresolved, qml_files = discover_studio_routes(event_keys)
    warnings.extend(f"{item.get('source')}:{item.get('line', '?')} {item['error']}" for item in unresolved)

    device_ui = parse_device_ui()
    if not device_ui["verified"]:
        warnings.append(f"device UI dynamic exclusion could not be fully verified in {device_ui['source']}")

    for route in dynamic_routes:
        route["dynamic"] = True
        route["scenarios"] = device_ui["scenarios"]
        route["allowed_by_type"] = device_ui["allowed_by_type"]

    queries = []
    for route in routes:
        queries.append({"id": route["_query_id"], "prefix": route["prefix"], "exclude": route["exclude"]})
    for scenario_name, scenario in device_ui["scenarios"].items():
        queries.append({"id": f"device:{scenario_name}", "prefix": "input.device[]", "exclude": scenario["exclude"]})

    filter_result = run_real_filters(options, queries)
    excluded_types = filter_result.get("excluded_types", [])
    advanced_paths_all = set(filter_result.get("advanced_paths", []))

    # Verify the helper really used the JS filter semantics before trusting results.
    filter_checks = {"no_wildcard_descriptors": True, "no_excluded_container_types": True, "exclude_entries_respected": True}
    path_routes = defaultdict(list)
    path_advanced = {}
    array_exclusion_leaks = []

    for route in routes:
        descriptors = filter_result["queries"].get(route["_query_id"], [])
        route["descriptor_paths"] = [descriptor["path"] for descriptor in descriptors]
        route["advanced_paths"] = sorted(
            descriptor["path"] for descriptor in descriptors if descriptor.get("advanced")
        )
        for descriptor in descriptors:
            path = descriptor["path"]
            if "<name>" in path:
                filter_checks["no_wildcard_descriptors"] = False
            if descriptor.get("type") in excluded_types:
                filter_checks["no_excluded_container_types"] = False
            relative = relative_key(path, route["prefix"])
            if is_excluded(relative, route["exclude"]):
                filter_checks["exclude_entries_respected"] = False
            path_routes[path].append(route["id"])
            path_advanced[path] = bool(descriptor.get("advanced"))
        for entry in route["exclude"]:
            leaked = sorted(
                path
                for path in route["descriptor_paths"]
                if relative_key(path, route["prefix"]) == entry + "[]"
                or relative_key(path, route["prefix"]).startswith(entry + "[].")
            )
            if leaked:
                array_exclusion_leaks.append({
                    "route_id": route["id"],
                    "source": route["source"],
                    "line": route["line"],
                    "prefix": route["prefix"],
                    "exclude_entry": entry,
                    "paths": leaked,
                    "reason": (
                        f"exclude entry '{entry}' does not match array-of-tables relative paths "
                        f"'{entry}[]...' under isExcluded() (which checks exact match or '{entry}.' descendants)"
                    ),
                })

    device_route = None
    device_visible_for = {}
    if dynamic_routes:
        device_route = dynamic_routes[0]
        device_route["id"] = f"{device_route['source']}:{device_route['line']}:input.device[]:dynamic-exclude"
        scenario_results = {}
        all_device_paths = set()
        for scenario_name, scenario in device_ui["scenarios"].items():
            descriptors = filter_result["queries"].get(f"device:{scenario_name}", [])
            paths = [descriptor["path"] for descriptor in descriptors]
            for descriptor in descriptors:
                if descriptor.get("type") in excluded_types:
                    filter_checks["no_excluded_container_types"] = False
                if "<name>" in descriptor["path"]:
                    filter_checks["no_wildcard_descriptors"] = False
            scenario_results[scenario_name] = {
                "types": scenario["types"],
                "allowed": scenario["allowed"],
                "exclude": scenario["exclude"],
                "descriptors": paths,
            }
            all_device_paths.update(paths)
        device_route["scenarios"] = scenario_results
        device_route["descriptor_paths"] = sorted(all_device_paths)
        device_route["advanced_paths"] = sorted(
            path for path in all_device_paths if path in advanced_paths_all
        )
        for path in all_device_paths:
            visible = [scenario for scenario in device_ui["scenarios"] if path in scenario_results[scenario]["descriptors"]]
            device_visible_for[path] = visible
            path_routes[path].append(device_route["id"])
            path_advanced[path] = path in advanced_paths_all

    # Manual/template/other-page evidence.
    manual_specs_raw = manual_evidence_specs()
    manual_specs, manual_matches, manual_warnings = verify_manual_evidence(manual_specs_raw, options_by_path)
    warnings.extend(manual_warnings)
    filter_checks["manual_evidence_verified"] = not manual_warnings

    # Uncertain paths with concrete, verifiable evidence in the current tree.
    uncertain = {}
    device_lines = device_ui["lines"]
    for field in device_ui["unexpected_allowed_not_in_all_fields"]:
        path = f"input.device[].{field}"
        if path in options_by_path:
            uncertain[path] = {
                "reason": (
                    "allowedFields() includes this field for mouse/touchpad, but excludeForRule() iterates "
                    "allDeviceFields(), which omits it; real descriptors keep it visible even for keyboard-only devices."
                ),
                "evidence": [
                    f"{device_ui['source']}:{device_lines['allowedFields']} allowedFields()",
                    f"{device_ui['source']}:{device_lines['allDeviceFields']} allDeviceFields()",
                    f"{device_ui['source']}:{device_lines['excludeForRule']} excludeForRule()",
                ],
                "visible_for": device_visible_for.get(path, []),
                "device_filter_mismatch": True,
            }

    leaks_by_path = defaultdict(list)
    for leak in array_exclusion_leaks:
        for path in leak["paths"]:
            leaks_by_path[path].append(leak)
    for path, leaks in leaks_by_path.items():
        if path not in options_by_path:
            continue
        leak_reasons = [leak["reason"] for leak in leaks]
        evidence = [
            f"{route['source']}:{route['line']} prefix '{route['prefix']}' excludes '{entry}'"
            for route in routes
            for entry in route["exclude"]
            if any(leak["route_id"] == route["id"] and leak["exclude_entry"] == entry for leak in leaks)
        ]
        existing = uncertain.get(path)
        if existing:
            existing["reason"] = existing["reason"] + " Additionally, " + "; ".join(leak_reasons) + "."
            existing["evidence"] = existing["evidence"] + evidence
            existing["filter_leaks"] = leaks
        else:
            details = {
                "reason": (
                    "Real descriptor leak: " + "; ".join(leak_reasons) + ". The field is also conditionally "
                    "rendered by the dedicated device-type route."
                    if path.startswith("input.device[].")
                    else "Real descriptor leak: " + "; ".join(leak_reasons) + "."
                ),
                "evidence": evidence,
                "filter_leaks": leaks,
            }
            if path.startswith("input.device[]."):
                details["visible_for"] = device_visible_for.get(path, [])
                details["conditional"] = len(details["visible_for"]) < len(device_ui["scenarios"])
            uncertain[path] = details

    # Path-by-path classification. Every installed non-structural option stays
    # in scope: former infrastructure exemptions must surface as no-interface
    # if their editor/persistence evidence goes stale.
    paths_out = []
    category_counts = Counter()
    domain_counts = defaultdict(Counter)
    domain_totals = Counter()
    out_of_scope_reasons = {}

    path_notes = {
        "keybinds.<name>": "Schema allows string_or_table; Hydra keybind editor supports the table form and the explicit compact action string when no table-only metadata is set.",
        "input.mouse.scroll_factor": "float_or_table union; manual editor supports scalar and per-axis object.",
        "input.touchpad.scroll_factor": "float_or_table union; manual editor supports scalar and per-axis object.",
    }

    for option in options:
        path = option["path"]
        kind = option.get("type", "")
        domain = path.split(".", 1)[0]
        routes_for_path = path_routes.get(path, [])
        manual_for_path = manual_matches.get(path, [])
        details = {}

        if kind in CONTAINER_TYPES:
            category = "structural"
            if manual_for_path:
                details["container_editor_note"] = "children are edited through dedicated/manual templates; this option is a container"
        elif path in uncertain:
            category = "uncertain"
            details.update(uncertain[path])
        elif routes_for_path:
            if path.startswith("input.device[]."):
                visible = device_visible_for.get(path, [])
                scenario_names = list(device_ui["scenarios"])
                details["visible_for_device_types"] = visible
                details["conditional"] = len(visible) < len(scenario_names)
                category = "editor" if len(visible) == len(scenario_names) else "dynamic"
            else:
                category = "editor"
        elif manual_for_path:
            category = "dynamic" if "<name>" in path else "manual"
        else:
            category = "no-interface"

        if path in path_notes:
            details.setdefault("notes", []).append(path_notes[path])

        record = {}
        for key in ("path", "type", "format", "values", "min", "max", "default"):
            if key in option:
                record[key] = option[key]
        record["category"] = category
        record["editor_routes"] = routes_for_path
        record["advanced"] = bool(path_advanced.get(path, False))
        if manual_for_path:
            record["manual_evidence"] = manual_for_path
        if details:
            record["details"] = details
        paths_out.append(record)

        category_counts[category] += 1
        domain_counts[domain][category] += 1
        domain_totals[domain] += 1

    # Route output cleanup: remove private query ids and sort deterministically.
    routes_out = []
    for route in routes:
        routes_out.append({
            "id": route["id"],
            "source": route["source"],
            "line": route["line"],
            "prefix": route["prefix"],
            "path_expression": route.get("path_expression"),
            "exclude": route["exclude"],
            "exclude_expression": route.get("exclude_expression"),
            "dynamic_path": bool(route.get("dynamic_path")),
            "dynamic_exclude": route.get("dynamic_exclude"),
            "resolver": route.get("resolver"),
            "descriptor_paths": route["descriptor_paths"],
            "advanced_paths": route["advanced_paths"],
        })
    if device_route:
        routes_out.append({
            "id": device_route["id"],
            "source": device_route["source"],
            "line": device_route["line"],
            "prefix": device_route["prefix"],
            "path_expression": device_route.get("path_expression"),
            "exclude": device_route["exclude"],
            "exclude_expression": device_route.get("exclude_expression"),
            "dynamic_path": False,
            "dynamic_exclude": {
                "mechanism": "device type allowlist (excludeForRule)",
                "verified": device_ui["verified"],
                "always_excluded": ["name"],
                "common": device_ui["common"],
                "allowed_by_type": device_ui["allowed_by_type"],
                "all_fields": device_ui["all_fields"],
                "unexpected_allowed_not_in_all_fields": device_ui["unexpected_allowed_not_in_all_fields"],
                "unexpected_all_fields_not_allowed": device_ui["unexpected_all_fields_not_allowed"],
                "scenarios": device_route["scenarios"],
            },
            "descriptor_paths": device_route["descriptor_paths"],
            "advanced_paths": device_route["advanced_paths"],
        })
    routes_out.sort(key=lambda route: (route["source"], route["line"], route["prefix"], route["id"]))

    # Priority gaps: only real uncovered/uncertain/integration gaps, not structural/out-of-scope noise.
    no_interface = [record for record in paths_out if record["category"] == "no-interface"]
    uncertain_records = [record for record in paths_out if record["category"] == "uncertain"]
    no_interface_by_domain = defaultdict(list)
    for record in no_interface:
        no_interface_by_domain[record["path"].split(".", 1)[0]].append(record["path"])

    domain_priority = {"output": 0, "keybinds": 1, "general": 2, "events": 3}
    gap_notes = {
        "output": "Monitor layout covers enabled/mode/position/scale/transform; the Display Studio tab covers the remaining 18 output leaves. Any listed path is newly uncovered.",
        "keybinds": "Keybind editor covers action/release/submap/repeat/allow_when_locked/allow_when_inhibited/cooldown_ms in table form and the explicit compact action string when no table-only metadata is set.",
        "general": "General page covers all general.* leaves; any listed path is newly uncovered.",
        "events": "General advanced covers lid_close/lid_open; any listed path is newly uncovered.",
    }
    priority_gaps = []
    uncertain_by_area = defaultdict(list)
    for record in uncertain_records:
        path = record["path"]
        area = "input.device[]" if path.startswith("input.device[].") else path.split(".", 1)[0]
        uncertain_by_area[area].append(record)
    for area in sorted(uncertain_by_area):
        records = sorted(uncertain_by_area[area], key=lambda item: item["path"])
        reasons = []
        evidence = []
        for record in records:
            reason = record.get("details", {}).get("reason", "")
            if reason and reason not in reasons:
                reasons.append(reason)
            for item in record.get("details", {}).get("evidence", []):
                if item not in evidence:
                    evidence.append(item)
        priority_gaps.append({
            "priority": "high",
            "kind": "uncertain",
            "area": area,
            "count": len(records),
            "paths": [record["path"] for record in records],
            "reasons": reasons,
            "evidence": evidence,
        })
    ordered_domains = sorted(
        no_interface_by_domain,
        key=lambda domain: (domain_priority.get(domain, 9), -len(no_interface_by_domain[domain]), domain),
    )
    for domain in ordered_domains:
        domain_paths = sorted(no_interface_by_domain[domain])
        if domain == "output" or domain == "keybinds" or domain == "general" or domain == "events":
            priority = "high" if domain in ("output", "keybinds") else "medium"
            note = gap_notes[domain]
        else:
            priority = "medium" if len(domain_paths) >= 3 else "low"
            note = "Schema leaves without GUI editor evidence in the audited tree."
        priority_gaps.append({
            "priority": priority,
            "kind": "no-interface",
            "area": domain,
            "count": len(domain_paths),
            "paths": domain_paths,
            "note": note,
        })
    by_category = {name: category_counts.get(name, 0) for name, _ in CATEGORIES}
    by_domain = {}
    for domain in sorted(domain_totals):
        entry = {"total": domain_totals[domain]}
        for name, _ in CATEGORIES:
            value = domain_counts[domain].get(name, 0)
            if value:
                entry[name] = value
        by_domain[domain] = entry

    filter_checks["all_routes_resolved"] = not unresolved
    filter_checks["container_types_excluded"] = CONTAINER_TYPES.issubset(excluded_types)

    warnings = sorted(set(warnings))
    report = {
        "audit": {
            "name": "umbriel-coverage",
            "method": "static source evidence + installed schema JSON + real UmbrielFieldSchema.js filters via Node",
            "functional_proof": False,
            "scope": rel(UMBRIEL_DIR),
            "schema_source": schema_source,
            "schema_sha256": schema_digest,
            "schema_js": rel(SCHEMA_JS),
            "schema_js_sha256": sha256(SCHEMA_JS.read_text(encoding="utf-8")),
            "filter_helper": rel(FILTER_HELPER),
            "categories": {name: description for name, description in CATEGORIES},
        },
        "schema": {
            "version": schema_data.get("version"),
            "revision": schema_data.get("revision"),
            "option_count": len(options_by_path),
            "type_counts": dict(sorted(Counter(option.get("type", "") for option in options).items())),
        },
        "filters": {
            "source": rel(SCHEMA_JS),
            "excluded_types": excluded_types,
            "wildcard_paths_skipped": filter_checks["no_wildcard_descriptors"],
            "root_rule": "descriptors(options, prefix, exclude) requires prefix or root-level path; paths containing <name> are skipped; exclude matches relative key or descendants",
            "advanced_path_count": len(advanced_paths_all),
            "verification": filter_checks,
        },
        "routes": {
            "qml_files_scanned": qml_files,
            "count": len(routes_out),
            "dynamic_prefix_routes": sum(1 for route in routes_out if route["dynamic_path"]),
            "dynamic_exclude_routes": sum(1 for route in routes_out if route["dynamic_exclude"]),
            "items": routes_out,
        },
        "filter_findings": {
            "array_exclusion_leaks": array_exclusion_leaks,
            "device_filter_mismatches": {
                "allowed_not_in_all_fields": device_ui["unexpected_allowed_not_in_all_fields"],
                "all_fields_not_allowed": device_ui["unexpected_all_fields_not_allowed"],
                "source": device_ui["source"],
                "lines": device_ui["lines"],
            },
        },
        "manual_evidence": {
            "verified_rules": sum(1 for spec in manual_specs if spec["verified"]),
            "total_rules": len(manual_specs),
            "matched_paths": sum(1 for record in paths_out if record.get("manual_evidence")),
            "items": manual_specs,
        },
        "warnings": warnings,
        "summary": {
            "options_total": len(options_by_path),
            "by_category": by_category,
            "by_domain": by_domain,
            "editor_covered": by_category["editor"],
            "covered_non_structural": by_category["editor"] + by_category["manual"] + by_category["dynamic"],
            "no_interface": by_category["no-interface"],
            "uncertain": by_category["uncertain"],
            "out_of_scope": by_category["out-of-scope"],
        },
        "paths": paths_out,
        "out_of_scope_reasons": out_of_scope_reasons,
        "priority_gaps": priority_gaps,
    }
    return report


def print_summary(report, json_out: str | None):
    schema = report["schema"]
    summary = report["summary"]
    filters = report["filters"]
    routes = report["routes"]
    manual = report["manual_evidence"]
    print("Umbriel schema coverage audit (static; NOT functional proof)")
    print(f"Schema: {schema['version']} ({schema['revision']}) — {schema['option_count']} options; source: {report['audit']['schema_source']['value']}")
    print(f"Filters: real {filters['source']} via Node; excluded types: {', '.join(filters['excluded_types'])}; verification: {filters['verification']}")
    print(
        "Coverage: "
        + ", ".join(f"{name}={summary['by_category'][name]}" for name, _ in CATEGORIES)
    )
    print(
        f"Routes: {routes['count']} descriptors-bearing routes from {len(routes['qml_files_scanned'])} QML files "
        f"(dynamic path={routes['dynamic_prefix_routes']}, dynamic exclude={routes['dynamic_exclude_routes']}); "
        f"manual evidence: {manual['verified_rules']}/{manual['total_rules']} rules, {manual['matched_paths']} paths"
    )
    print("By domain:")
    print(f"  {'domain':<22} {'total':>5} " + " ".join(f"{name[:8]:>8}" for name, _ in CATEGORIES))
    for domain, counts in sorted(summary["by_domain"].items()):
        cells = " ".join(f"{counts.get(name, 0):>8}" for name, _ in CATEGORIES)
        print(f"  {domain:<22} {counts['total']:>5} {cells}")
    if report["warnings"]:
        print(f"Warnings ({len(report['warnings'])}):")
        for warning in report["warnings"][:20]:
            print(f"  - {warning}")
        if len(report["warnings"]) > 20:
            print(f"  … {len(report['warnings']) - 20} more in JSON")
    else:
        print("Warnings: none")
    print("Real priority gaps:")
    for gap in report["priority_gaps"]:
        paths = gap.get("paths", [])
        shown = ", ".join(paths[:8])
        if len(paths) > 8:
            shown += f", … (+{len(paths) - 8})"
        if gap["kind"] == "uncertain":
            print(f"  - [{gap['priority']}] uncertain {gap['area']} ({gap['count']} paths): {shown} — {gap.get('reasons', [''])[0]}")
        elif gap["kind"] == "partial":
            print(f"  - [{gap['priority']}] partial {shown}: {gap.get('note', '')}")
        else:
            print(f"  - [{gap['priority']}] {gap['area']} ({gap['count']} paths): {shown} — {gap.get('note', '')}")
    if report["out_of_scope_reasons"]:
        print(f"Out of scope ({len(report['out_of_scope_reasons'])} paths): " + ", ".join(sorted(report["out_of_scope_reasons"])))
    if json_out:
        print(f"Full JSON written to {json_out}.")
    else:
        print("Full JSON: rerun with --json (or --json-out FILE). Paths and route/exclusion evidence are complete there.")


def main(argv=None):
    parser = argparse.ArgumentParser(description="Audit installed Umbriel schema coverage against Hydra GUI editors (read-only).")
    parser.add_argument("--schema", help="read schema JSON from FILE instead of running umbriel config schema --json")
    parser.add_argument("--json", action="store_true", help="print the complete JSON report to stdout")
    parser.add_argument("--json-out", metavar="FILE", help="write the complete JSON report to FILE")
    args = parser.parse_args(argv)

    schema_data, schema_source, schema_digest = load_schema(args.schema)
    report = build_audit(schema_data, schema_source, schema_digest)
    serialized = json.dumps(report, indent=2, ensure_ascii=False, sort_keys=False) + "\n"
    if args.json_out:
        Path(args.json_out).write_text(serialized, encoding="utf-8")
    if args.json:
        sys.stdout.write(serialized)
    else:
        print_summary(report, args.json_out)
    return 1 if report["warnings"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
