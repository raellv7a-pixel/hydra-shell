#!/usr/bin/env python3
"""List input devices usable by Umbriel per-device overrides without root."""
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

TYPE_PRIORITY = ("touchpad", "touchscreen", "tablet", "mouse", "keyboard", "other")
PROC_DEVICES = Path("/proc/bus/input/devices")
EVENT_DIR = Path("/dev/input")
SYSFS_INPUT = Path("/sys/class/input")


def event_index(path):
    match = re.fullmatch(r"event(\d+)", Path(path).name)
    return int(match.group(1)) if match else 10**9


def parse_udev_properties(text):
    props = {}
    for line in text.splitlines():
        if "=" not in line:
            continue
        key, value = line.split("=", 1)
        props[key.strip()] = value.strip()
    return props


def classes_from_udev(props):
    if not props or props.get("ID_INPUT") != "1":
        return []
    classes = []
    if props.get("ID_INPUT_TOUCHPAD") == "1":
        classes.append("touchpad")
    if props.get("ID_INPUT_TOUCHSCREEN") == "1":
        classes.append("touchscreen")
    if props.get("ID_INPUT_TABLET") == "1" or props.get("ID_INPUT_TABLET_PAD") == "1":
        classes.append("tablet")
    if props.get("ID_INPUT_MOUSE") == "1" or props.get("ID_INPUT_POINTINGSTICK") == "1":
        classes.append("mouse")
    if props.get("ID_INPUT_KEYBOARD") == "1":
        classes.append("keyboard")
    if props.get("ID_INPUT_JOYSTICK") == "1" and not classes:
        return []
    return sorted(set(classes), key=type_sort_key)


def type_sort_key(name):
    try:
        return (TYPE_PRIORITY.index(name), name)
    except ValueError:
        return (len(TYPE_PRIORITY), name)


def parse_proc_devices(text):
    entries = []
    current = None
    for line in text.splitlines():
        if not line.strip():
            if current:
                entries.append(current)
                current = None
            continue
        if len(line) < 2 or line[1] != ":":
            continue
        prefix, rest = line[0], line[2:].strip()
        if prefix == "I":
            if current:
                entries.append(current)
            current = {"raw": [], "handlers": [], "bus": "", "vendor": "", "product": ""}
            for pair in rest.split():
                if "=" in pair:
                    key, value = pair.split("=", 1)
                    if key in ("Bus", "Vendor", "Product"):
                        current[key.lower()] = value.lower()
            if current["bus"] == "":
                current["bus"] = ""
        elif current is None:
            continue
        if prefix == "N":
            match = re.match(r'Name="(.*)"$', rest)
            current["name"] = match.group(1) if match else rest
        elif prefix == "P":
            current["phys"] = rest.split("Phys=", 1)[-1]
        elif prefix == "S":
            current["sysfs"] = rest.split("Sysfs=", 1)[-1]
        elif prefix == "H":
            handlers = rest.split("Handlers=", 1)[-1].split()
            current["handlers"] = handlers
            for handler in handlers:
                match = re.fullmatch(r"event(\d+)", handler)
                if match:
                    current["event"] = "event" + match.group(1)
        elif prefix == "B":
            key, _, value = rest.partition("=")
            current["cap_" + key.strip().lower()] = value.strip()
        if prefix in ("I", "N", "P", "S", "H", "B"):
            current["raw"].append(line)
    if current:
        entries.append(current)
    return [entry for entry in entries if entry.get("event") and entry.get("name")]


def parse_capability(value):
    total = 0
    bits = 0
    if not value:
        return total, bits
    for word in value.split():
        try:
            integer = int(word, 16)
        except ValueError:
            continue
        total |= integer
        bits += integer.bit_count()
    return total, bits


def classify_proc(entry):
    handlers = set(entry.get("handlers") or [])
    prop, _ = parse_capability(entry.get("cap_prop"))
    ev, _ = parse_capability(entry.get("cap_ev"))
    rel, _ = parse_capability(entry.get("cap_rel"))
    _abs, abs_bits = parse_capability(entry.get("cap_abs"))
    _key, key_bits = parse_capability(entry.get("cap_key"))
    name = (entry.get("name") or "").lower()
    classes = set()
    has_abs = bool(ev & (1 << 3)) or abs_bits > 0
    has_rel = bool(ev & (1 << 2)) or rel != 0
    has_mouse_handler = "mouse" in handlers or any(handler.startswith("mouse") for handler in handlers)
    has_kbd_handler = "kbd" in handlers
    direct = bool(prop & 1 << 1)
    pointer = bool(prop & 1)
    if has_mouse_handler and direct and has_abs:
        classes.add("touchscreen")
    elif has_mouse_handler and pointer and has_abs and not name.endswith("mouse"):
        classes.add("touchpad")
    elif has_mouse_handler and has_rel:
        classes.add("mouse")
    if has_kbd_handler and key_bits > 20:
        classes.add("keyboard")
    if has_abs and key_bits > 1 and ("pen" in name or "tablet" in name or "stylus" in name):
        classes.add("tablet")
    if "joystick" in handlers or "gamepad" in name:
        classes = set()
    return sorted(classes, key=type_sort_key)


def read_name(root, event_name):
    path = root / "sys/class/input" / event_name / "device/name"
    try:
        return path.read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return ""


def udev_properties(event_path):
    executable = shutil.which("udevadm")
    if not executable:
        return None
    try:
        result = subprocess.run(
            [executable, "info", "--query=property", "--name=" + str(event_path)],
            capture_output=True, text=True, timeout=2, check=False
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if result.returncode != 0:
        return None
    return parse_udev_properties(result.stdout)


def merge_devices(entries):
    merged = {}
    for entry in entries:
        name = entry.get("name", "").strip()
        if not name:
            continue
        types = sorted(set(entry.get("types") or []), key=type_sort_key)
        if not types:
            continue
        current = merged.setdefault(name, {"name": name, "types": set(), "paths": set(),
                                           "handlers": set(), "vendor": "", "product": "", "bus": ""})
        current["types"].update(types)
        if entry.get("path"):
            current["paths"].add(entry["path"])
        current["handlers"].update(entry.get("handlers") or [])
        for key in ("vendor", "product", "bus"):
            if not current[key] and entry.get(key):
                current[key] = entry[key]
    result = []
    for current in merged.values():
        types = sorted(current["types"], key=type_sort_key)
        paths = sorted(current["paths"], key=event_index)
        result.append({
            "name": current["name"],
            "type": types[0] if types else "other",
            "types": types,
            "path": paths[0] if paths else "",
            "paths": paths,
            "handlers": sorted(current["handlers"]),
            "vendor": current["vendor"],
            "product": current["product"],
            "bus": current["bus"],
        })
    result.sort(key=lambda item: (item["name"].casefold(), item["name"]))
    return result


def collect(root=Path("/"), udev_lookup=None, proc_path=None):
    root = Path(root)
    proc_file = Path(proc_path) if proc_path else root / "proc/bus/input/devices"
    proc_entries = []
    proc_by_event = {}
    try:
        proc_entries = parse_proc_devices(proc_file.read_text(encoding="utf-8", errors="replace"))
        proc_by_event = {entry["event"]: entry for entry in proc_entries}
    except OSError:
        proc_entries = []
    event_dir = root / "dev/input"
    entries = []
    used_udev = False
    event_paths = []
    if event_dir.is_dir():
        event_paths = sorted(event_dir.glob("event*"), key=event_index)
    for event_path in event_paths:
        event_name = event_path.name
        proc_entry = proc_by_event.get(event_name, {})
        name = read_name(root, event_name) or proc_entry.get("name", "")
        if not name:
            continue
        props = udev_lookup(event_path) if udev_lookup else udev_properties(event_path)
        if props is not None:
            used_udev = True
            classes = classes_from_udev(props)
        else:
            classes = classify_proc(proc_entry) if proc_entry else []
        if not classes:
            continue
        entries.append({
            "name": name,
            "types": classes,
            "path": "/dev/input/" + event_name,
            "handlers": proc_entry.get("handlers", []),
            "bus": props.get("ID_BUS", proc_entry.get("bus", "")) if props else proc_entry.get("bus", ""),
            "vendor": props.get("ID_VENDOR_ID", proc_entry.get("vendor", "")) if props else proc_entry.get("vendor", ""),
            "product": props.get("ID_MODEL_ID", proc_entry.get("product", "")) if props else proc_entry.get("product", ""),
        })
    if not event_paths or (not entries and not used_udev):
        for proc_entry in proc_entries:
            classes = classify_proc(proc_entry)
            if not classes:
                continue
            entries.append({
                "name": proc_entry["name"],
                "types": classes,
                "path": "/dev/input/" + proc_entry["event"],
                "handlers": proc_entry.get("handlers", []),
                "bus": proc_entry.get("bus", ""),
                "vendor": proc_entry.get("vendor", ""),
                "product": proc_entry.get("product", ""),
            })
    return merge_devices(entries)


def main():
    devices = collect()
    print(json.dumps({"devices": devices}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
