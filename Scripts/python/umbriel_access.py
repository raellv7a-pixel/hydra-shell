#!/usr/bin/env python3
"""Command bridge and system sources for Umbriel's permission pages.

The GUI never parses compositor IPC or exposes raw JSON. This helper invokes
the installed Umbriel CLI, validates arguments, and returns normalized JSON.
"""
import argparse
import json
import shutil
import subprocess
import sys


class AccessError(Exception):
    pass


# Supplementary Wayland globals offered by the security context rule editor.
# The base set always allowed to restricted clients is intentionally omitted.
GLOBAL_CATALOG = (
    {"name": "ext_data_control_manager_v1", "category": "clipboard", "risk": "high"},
    {"name": "zwlr_data_control_manager_v1", "category": "clipboard", "risk": "high"},
    {"name": "zwlr_screencopy_manager_v1", "category": "capture", "risk": "high"},
    {"name": "ext_output_image_capture_source_manager_v1", "category": "capture", "risk": "high"},
    {"name": "ext_image_copy_capture_manager_v1", "category": "capture", "risk": "high"},
    {"name": "ext_foreign_toplevel_image_capture_source_manager_v1", "category": "capture", "risk": "high"},
    {"name": "zwlr_foreign_toplevel_manager_v1", "category": "control", "risk": "medium"},
    {"name": "ext_foreign_toplevel_list_v1", "category": "control", "risk": "medium"},
    {"name": "ext_workspace_manager_v1", "category": "control", "risk": "medium"},
    {"name": "zwlr_layer_shell_v1", "category": "desktop", "risk": "high"},
    {"name": "zwlr_session_lock_manager_v1", "category": "desktop", "risk": "high"},
    {"name": "zwlr_gamma_control_manager_v1", "category": "display", "risk": "medium"},
    {"name": "zwlr_output_manager_v1", "category": "display", "risk": "high"},
    {"name": "zwp_virtual_keyboard_manager_v1", "category": "input", "risk": "high"},
    {"name": "zwlr_virtual_pointer_manager_v1", "category": "input", "risk": "high"},
    {"name": "umbriel_global_shortcuts_manager_v1", "category": "private", "risk": "high"},
    {"name": "umbriel_input_capture_manager_v1", "category": "private", "risk": "high"},
    {"name": "umbriel_capture_scale_manager_v1", "category": "private", "risk": "medium"},
    {"name": "umbriel_output_region_capture_manager_v1", "category": "private", "risk": "high"},
    {"name": "umbriel_toplevel_icon_manager_v1", "category": "private", "risk": "low"},
)

SANDBOX_ENGINES = (
    {"id": "org.flatpak", "label": "Flatpak", "probe": "flatpak"},
    {"id": "org.snap", "label": "Snap", "probe": "snap"},
)


def _run(arguments):
    try:
        return subprocess.run(
            ["umbriel", *arguments], capture_output=True, text=True, timeout=10
        )
    except FileNotFoundError:
        raise AccessError("The umbriel command is not installed or not on PATH") from None
    except subprocess.TimeoutExpired:
        raise AccessError("The umbriel command did not respond in time") from None


def _error_text(result, fallback):
    text = (result.stderr or "").strip() or (result.stdout or "").strip()
    if not text:
        return fallback
    first = text.splitlines()[-1].strip()
    if first.lower().startswith("error:"):
        first = first[6:].strip()
    return first or fallback


def _json_output(result, label):
    if result.returncode != 0:
        raise AccessError(_error_text(result, f"umbriel {label} failed (exit {result.returncode})"))
    text = (result.stdout or "").strip()
    if not text:
        raise AccessError(f"umbriel {label} returned no data")
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        raise AccessError(f"umbriel {label} returned an unexpected response") from None


def _valid_id(value, limit=256):
    if not isinstance(value, str) or not value or "\x00" in value:
        return False
    try:
        return len(value.encode("utf-8")) <= limit
    except UnicodeEncodeError:
        return False


def _valid_chord(value):
    return _valid_id(value, 256) if value else value == ""


def _shortcut_string(value):
    return value if isinstance(value, str) and value != "" else None


def _normalize_application(entry):
    application = entry.get("application") if isinstance(entry, dict) else ""
    shortcuts = entry.get("shortcuts") if isinstance(entry, dict) else []
    rows = []
    for shortcut in shortcuts if isinstance(shortcuts, list) else []:
        if not isinstance(shortcut, dict):
            continue
        source = shortcut.get("source")
        conflict = shortcut.get("conflict")
        if source not in ("config", "stored", "preferred", "none"):
            source = "none"
        if conflict not in ("none", "unassigned", "disabled", "reserved", "in_use"):
            conflict = "unassigned"
        session = shortcut.get("session")
        if isinstance(session, bool) or not isinstance(session, int):
            session = None
        rows.append(
            {
                "id": shortcut.get("id") if isinstance(shortcut.get("id"), str) else "",
                "description": shortcut.get("description")
                if isinstance(shortcut.get("description"), str)
                else "",
                "trigger": _shortcut_string(shortcut.get("trigger")),
                "candidate": _shortcut_string(shortcut.get("candidate")),
                "source": source,
                "conflict": conflict,
                "session": session,
                "pending": shortcut.get("pending") is True,
            }
        )
    return {
        "application": application if isinstance(application, str) else "",
        "live": entry.get("live") is True if isinstance(entry, dict) else False,
        "shortcuts": rows,
    }


def shortcuts():
    data = _json_output(_run(["global-shortcuts", "--json"]), "global-shortcuts")
    if not isinstance(data, list):
        raise AccessError("umbriel global-shortcuts returned an unexpected response")
    return {"applications": [_normalize_application(item) for item in data if isinstance(item, dict)]}


def edit_shortcuts(application, entries):
    if not _valid_id(application):
        raise AccessError("Invalid application identifier")
    if not entries:
        raise AccessError("No shortcut changes were provided")
    arguments = ["global-shortcuts-edit", application]
    for entry in entries:
        if not isinstance(entry, (list, tuple)) or len(entry) != 2:
            raise AccessError("Each shortcut change needs an identifier and a chord")
        shortcut_id, chord = entry
        if not _valid_id(shortcut_id):
            raise AccessError("Invalid shortcut identifier")
        if not _valid_chord(chord):
            raise AccessError("Invalid shortcut chord")
        arguments.extend([shortcut_id, chord])
    result = _run(arguments)
    if result.returncode != 0:
        raise AccessError(_error_text(result, "The compositor rejected the shortcut changes"))
    return {"ok": True, "changed": len(entries)}


def revoke_shortcuts(target):
    if target != "all" and not _valid_id(target):
        raise AccessError("Invalid application identifier")
    result = _run(["global-shortcuts-revoke", target])
    if result.returncode != 0:
        raise AccessError(_error_text(result, "Could not revoke the shortcut permission"))
    return {"ok": True}


def capture_permissions():
    data = _json_output(_run(["input-capture-permissions", "--json"]), "input-capture-permissions")
    if not isinstance(data, list):
        raise AccessError("umbriel input-capture-permissions returned an unexpected response")
    permissions = []
    for entry in data:
        if not isinstance(entry, dict):
            continue
        capabilities = entry.get("capabilities")
        persist = entry.get("persist_mode")
        permissions.append(
            {
                "id": entry.get("id") if isinstance(entry.get("id"), str) else "",
                "application": entry.get("application")
                if isinstance(entry.get("application"), str)
                else "",
                "capabilities": capabilities
                if isinstance(capabilities, int) and not isinstance(capabilities, bool)
                else 0,
                "persist_mode": persist
                if isinstance(persist, int) and not isinstance(persist, bool)
                else 0,
            }
        )
    return {"permissions": permissions}


def revoke_capture(target):
    if target != "all" and (
        not isinstance(target, str) or not target or any(character.isspace() for character in target)
    ):
        raise AccessError("Invalid input capture permission identifier")
    result = _run(["input-capture-revoke", target])
    if result.returncode != 0:
        raise AccessError(_error_text(result, "Could not revoke the input capture permission"))
    return {"ok": True}


def sources():
    engines = [
        {
            "id": engine["id"],
            "label": engine["label"],
            "available": shutil.which(engine["probe"]) is not None,
        }
        for engine in SANDBOX_ENGINES
    ]
    return {"sandbox_engines": engines, "globals": [dict(item) for item in GLOBAL_CATALOG]}


def main(argv=None):
    parser = argparse.ArgumentParser(description="Umbriel permission helper")
    subcommands = parser.add_subparsers(dest="command", required=True)
    subcommands.add_parser("sources")
    subcommands.add_parser("shortcuts")
    edit = subcommands.add_parser("shortcut-edit")
    edit.add_argument("application")
    edit.add_argument("changes", nargs=argparse.REMAINDER)
    revoke = subcommands.add_parser("shortcut-revoke")
    revoke.add_argument("target")
    subcommands.add_parser("capture-list")
    capture_revoke = subcommands.add_parser("capture-revoke")
    capture_revoke.add_argument("target")
    arguments = parser.parse_args(argv)

    try:
        if arguments.command == "sources":
            payload = sources()
        elif arguments.command == "shortcuts":
            payload = shortcuts()
        elif arguments.command == "shortcut-edit":
            changes = arguments.changes
            if not changes or len(changes) % 2 != 0:
                raise AccessError("Each shortcut change needs an identifier and a chord")
            entries = [(changes[index], changes[index + 1]) for index in range(0, len(changes), 2)]
            payload = edit_shortcuts(arguments.application, entries)
        elif arguments.command == "shortcut-revoke":
            payload = revoke_shortcuts(arguments.target)
        elif arguments.command == "capture-list":
            payload = capture_permissions()
        elif arguments.command == "capture-revoke":
            payload = revoke_capture(arguments.target)
        else:
            raise AccessError("Unknown permission helper command")
    except AccessError as error:
        print(str(error), file=sys.stderr)
        return 1
    print(json.dumps(payload, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
