#!/usr/bin/env python3
"""Read-only effect discovery and safe candidate validation for Umbriel Studio.

Discovers effects installed under /usr/share/umbriel/effects, Hydra's bundled
effects under Assets/Umbriel/Effects, and external preset definitions
referenced by the user's Umbriel config includes. Shader files are only
inspected as files on disk; their contents are never parsed or executed.

The `test` command builds a temporary candidate config and validates it with
`umbriel config validate`. The temporary file is always removed and no saved
configuration or running compositor state is changed.
"""
from __future__ import annotations

import json
import math
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import tomllib

import umbriel_config


DEFAULT_SYSTEM_DIR = Path("/usr/share/umbriel/effects")
DEFAULT_BUNDLED_DIR = Path(__file__).resolve().parents[2] / "Assets" / "Umbriel" / "Effects"
EFFECT_KINDS = ("animation", "border", "window", "backdrop", "screen", "cursor")
SLOT_KINDS = {
    "border": "border",
    "window": "window",
    "screen": "screen",
    "screen_cast": "screen",
    "cursor": "cursor",
}
MAX_FILE_BYTES = 512 * 1024
MAX_INCLUDE_FILES = 64
VALIDATOR_TIMEOUT_SECONDS = 12
PRESET_FIELDS = ("kind", "shader", "palette", "padding", "speed", "animated", "overlay", "radius")
LIGHT_FIELDS = ("spread", "intensity", "threshold")


class EffectsError(Exception):
    pass


def _read_text(path: Path, limit: int = MAX_FILE_BYTES) -> str:
    try:
        info = path.stat()
    except OSError as error:
        raise ValueError(f"cannot read {path}: {error.strerror or error}") from None
    if not stat.S_ISREG(info.st_mode):
        raise ValueError(f"{path} is not a regular file")
    if info.st_size > limit:
        raise ValueError(f"{path} is too large")
    try:
        with path.open("rb") as handle:
            raw = handle.read(limit + 1)
    except OSError as error:
        raise ValueError(f"cannot read {path}: {error.strerror or error}") from None
    if len(raw) > limit:
        raise ValueError(f"{path} is too large")
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        raise ValueError(f"{path} is not valid UTF-8") from None


def _number(value):
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float) and math.isfinite(value):
        return value
    return None


def _clamped(value, minimum, maximum, integer):
    number = _number(value)
    if number is None:
        return None
    number = max(minimum, min(maximum, number))
    return int(round(number)) if integer else float(number)


def _summary(text: str) -> str:
    lines = []
    for raw in text.splitlines():
        stripped = raw.strip()
        if stripped.startswith("["):
            break
        if stripped.startswith("#"):
            content = stripped[1:].strip()
            if content:
                lines.append(content)
        elif stripped and lines:
            break
    summary = " ".join(lines).strip()
    if len(summary) > 260:
        summary = summary[:257].rstrip() + "..."
    return summary


def _preset_tables(data):
    if not isinstance(data, dict):
        return {}
    effects = data.get("effects")
    if not isinstance(effects, dict):
        return {}
    presets = effects.get("preset")
    if not isinstance(presets, dict):
        return {}
    return presets


def sanitize_preset(raw):
    if not isinstance(raw, dict):
        return None
    kind = raw.get("kind")
    if kind not in EFFECT_KINDS:
        return None
    preset = {"kind": kind}
    shader = raw.get("shader")
    if isinstance(shader, str) and shader.strip():
        preset["shader"] = shader.strip()
    if isinstance(raw.get("palette"), bool):
        preset["palette"] = raw["palette"]
    if kind == "border":
        for key in ("padding", "speed"):
            if key in raw:
                value = _clamped(raw[key], 0, 1024, True) if key == "padding" else _clamped(raw[key], 0.0, 10.0, False)
                if value is not None:
                    preset[key] = value
        if isinstance(raw.get("animated"), bool):
            preset["animated"] = raw["animated"]
        if isinstance(raw.get("overlay"), str) and raw["overlay"] != "":
            preset["overlay"] = raw["overlay"]
        light = raw.get("light")
        if isinstance(light, dict):
            clean = {}
            if "spread" in light:
                value = _clamped(light["spread"], 1, 256, True)
                if value is not None:
                    clean["spread"] = value
            if "intensity" in light:
                value = _clamped(light["intensity"], 0.0, 4.0, False)
                if value is not None:
                    clean["intensity"] = value
            if "threshold" in light:
                value = _clamped(light["threshold"], 0.0, 1.0, False)
                if value is not None:
                    clean["threshold"] = value
            if clean:
                preset["light"] = clean
    if kind == "cursor" and "radius" in raw:
        value = _clamped(raw["radius"], 0, 4096, True)
        if value is not None:
            preset["radius"] = value
    return preset


def _resolve_shader(value, base_dir: Path) -> str:
    if not isinstance(value, str) or not value.strip():
        return ""
    raw = Path(value.strip()).expanduser()
    if not raw.is_absolute():
        raw = base_dir / raw
    try:
        return str(raw.resolve(strict=False))
    except (OSError, RuntimeError):
        return str(raw)


def _shader_readable(path: str) -> bool:
    if not path:
        return False
    try:
        info = Path(path).stat()
    except OSError:
        return False
    return stat.S_ISREG(info.st_mode) and os.access(path, os.R_OK)


def _diagnostic(message: str, severity: str = "warning", source: str = "") -> dict:
    return {"severity": severity, "source": source, "message": message}


def _entry(kind, name, source, source_path, shader_path, summary, preset):
    return {
        "id": f"{source}:{kind}:{name}:{source_path}",
        "name": name,
        "kind": kind,
        "source": source,
        "sourcePath": str(source_path),
        "shader": shader_path,
        "shaderExists": _shader_readable(shader_path),
        "summary": summary,
        "preset": preset,
    }


def _discover_tree(root: Path, source: str, label: str):
    entries = []
    diagnostics = []
    try:
        exists = root.exists()
    except OSError:
        exists = False
    if not exists:
        return entries, diagnostics, False, root
    if not root.is_dir():
        diagnostics.append(_diagnostic(f"The {label} effects path is not a directory.", "warning", str(root)))
        return entries, diagnostics, False, root
    try:
        kind_dirs = sorted(root.iterdir(), key=lambda item: item.name)
    except OSError as error:
        diagnostics.append(_diagnostic(f"Cannot scan {label} effects: {error.strerror or error}", "warning", str(root)))
        return entries, diagnostics, True, root
    for kind_dir in kind_dirs:
        if kind_dir.name not in EFFECT_KINDS or not kind_dir.is_dir():
            continue
        try:
            effect_dirs = sorted(kind_dir.iterdir(), key=lambda item: item.name)
        except OSError as error:
            diagnostics.append(_diagnostic(f"Cannot scan {kind_dir.name} effects: {error.strerror or error}", "warning", str(kind_dir)))
            continue
        for effect_dir in effect_dirs:
            if not effect_dir.is_dir():
                continue
            toml_path = effect_dir / "effect.toml"
            try:
                if not toml_path.is_file():
                    continue
                if not _is_within(toml_path, root):
                    diagnostics.append(_diagnostic(
                        f"Skipped an effect definition outside the {label} effects folder.",
                        "warning", str(toml_path),
                    ))
                    continue
                text = _read_text(toml_path)
            except (OSError, RuntimeError, ValueError) as error:
                diagnostics.append(_diagnostic(str(error), "warning", str(toml_path)))
                continue
            try:
                data = tomllib.loads(text)
            except tomllib.TOMLDecodeError as error:
                diagnostics.append(_diagnostic(f"Invalid effect.toml: {error}", "warning", str(toml_path)))
                continue
            presets = _preset_tables(data)
            if not presets:
                continue
            summary = _summary(text)
            seen_names = set()
            for raw_name, raw in sorted(presets.items(), key=lambda item: str(item[0])):
                if not isinstance(raw_name, str) or not raw_name.strip():
                    continue
                name = raw_name.strip()
                if name in seen_names:
                    diagnostics.append(_diagnostic(
                        f"Skipped duplicate preset '{name}' after trimming its name.",
                        "warning", str(toml_path),
                    ))
                    continue
                seen_names.add(name)
                preset = sanitize_preset(raw)
                if preset is None:
                    diagnostics.append(_diagnostic(f"Skipped preset '{name}' with an unsupported kind.", "warning", str(toml_path)))
                    continue
                if preset["kind"] != kind_dir.name:
                    diagnostics.append(_diagnostic(
                        f"Preset '{name}' is stored under '{kind_dir.name}' but declares kind '{preset['kind']}'.",
                        "warning", str(toml_path),
                    ))
                shader_value = raw.get("shader") if isinstance(raw, dict) else ""
                shader_path = _resolve_shader(shader_value, toml_path.parent)
                if shader_path:
                    if not _is_within(Path(shader_path), root):
                        diagnostics.append(_diagnostic(
                            f"Skipped preset '{name}' whose shader is outside the {label} effects folder.",
                            "warning", str(toml_path),
                        ))
                        continue
                    preset["shader"] = shader_path
                entries.append(_entry(
                    preset["kind"], name, source, toml_path.resolve(strict=False),
                    shader_path, summary, preset,
                ))
    entries.sort(key=lambda item: (EFFECT_KINDS.index(item["kind"]), item["name"].lower(), item["name"]))
    return entries, diagnostics, True, root


def discover_installed(system_dir: Path | dict | None = None):
    if isinstance(system_dir, dict):
        # Allow the CLI entry point to accept optional explicit paths in tests.
        system_dir = system_dir.get("systemDir")
    root = Path(system_dir) if system_dir is not None else DEFAULT_SYSTEM_DIR
    return _discover_tree(root, "installed", "installed")


def discover_bundled(bundled_dir: Path | dict | None = None):
    if isinstance(bundled_dir, dict):
        bundled_dir = bundled_dir.get("bundledDir")
    root = Path(bundled_dir) if bundled_dir is not None else DEFAULT_BUNDLED_DIR
    return _discover_tree(root, "bundled", "bundled")


def _include_targets(data, parent: Path):
    if not isinstance(data, dict):
        return []
    include = data.get("include")
    if not isinstance(include, dict):
        return []
    targets = []
    groups = [(include, False)]
    optional = include.get("optional")
    if isinstance(optional, dict):
        groups.append((optional, True))
    for table, is_optional in groups:
        files = table.get("files")
        if not isinstance(files, list):
            continue
        for entry in files:
            if not isinstance(entry, str):
                continue
            expanded = os.path.expandvars(os.path.expanduser(entry))
            target = Path(expanded)
            if not target.is_absolute():
                target = parent / target
            targets.append((target, is_optional))
    return targets


def _is_within(path: Path, directory: Path) -> bool:
    try:
        path.resolve().relative_to(directory.resolve())
        return True
    except (OSError, RuntimeError, ValueError):
        return False


def discover_external(config_root=None, system_dir=None):
    entries = []
    diagnostics = []
    root = Path(config_root) if config_root is not None else umbriel_config.config_dir()
    system = Path(system_dir) if system_dir is not None else DEFAULT_SYSTEM_DIR
    master = root / "config.toml"
    if not master.is_file():
        return entries, diagnostics
    owned_studio = (root / "hydra" / "studio.toml").resolve()
    queue = [master]
    seen = set()
    processed = 0
    while queue:
        path = queue.pop(0)
        if processed >= MAX_INCLUDE_FILES:
            diagnostics.append(_diagnostic("Stopped scanning includes after the safety limit.", "warning", str(master)))
            break
        try:
            resolved = path.resolve()
        except OSError:
            continue
        if resolved in seen:
            continue
        seen.add(resolved)
        processed += 1
        if resolved == owned_studio or _is_within(resolved, system):
            continue
        try:
            text = _read_text(resolved)
        except ValueError as error:
            diagnostics.append(_diagnostic(str(error), "warning", str(resolved)))
            continue
        try:
            data = tomllib.loads(text)
        except tomllib.TOMLDecodeError as error:
            diagnostics.append(_diagnostic(f"Invalid TOML include: {error}", "warning", str(resolved)))
            continue
        presets = _preset_tables(data)
        summary = _summary(text)
        seen_names = set()
        for raw_name, raw in sorted(presets.items(), key=lambda item: str(item[0])):
            if not isinstance(raw_name, str) or not raw_name.strip():
                continue
            name = raw_name.strip()
            if name in seen_names:
                diagnostics.append(_diagnostic(
                    f"Skipped duplicate external preset '{name}' after trimming its name.",
                    "warning", str(resolved),
                ))
                continue
            seen_names.add(name)
            preset = sanitize_preset(raw)
            if preset is None:
                diagnostics.append(_diagnostic(f"Skipped external preset '{name}' with an unsupported kind.", "warning", str(resolved)))
                continue
            shader_value = raw.get("shader") if isinstance(raw, dict) else ""
            shader_path = _resolve_shader(shader_value, resolved.parent)
            if shader_path:
                preset["shader"] = shader_path
            entries.append(_entry(
                preset["kind"], name, "external", resolved,
                shader_path, summary, preset,
            ))
        for target, optional in _include_targets(data, resolved.parent):
            try:
                exists = target.is_file()
            except OSError:
                exists = False
            if exists:
                queue.append(target)
            elif not optional:
                diagnostics.append(_diagnostic(f"Required include was not found: {target}", "warning", str(resolved)))
    entries.sort(key=lambda item: (EFFECT_KINDS.index(item["kind"]), item["name"].lower(), item["sourcePath"]))
    return entries, diagnostics


def catalog(system_dir=None, config_root=None, bundled_dir=None):
    installed, installed_diagnostics, available, root = discover_installed(system_dir)
    bundled, bundled_diagnostics, bundled_available, bundled_root = discover_bundled(bundled_dir)
    external, external_diagnostics = discover_external(config_root, root)
    return {
        "ok": True,
        "systemDir": str(root),
        "available": available,
        "bundledDir": str(bundled_root),
        "bundledAvailable": bundled_available,
        "installed": installed,
        "bundled": bundled,
        "external": external,
        "diagnostics": installed_diagnostics + bundled_diagnostics + external_diagnostics,
    }


def _toml_key(key: str) -> str:
    return json.dumps(str(key), ensure_ascii=False)


def _toml_value(value) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if not math.isfinite(value):
            raise EffectsError("The preset contains a non-finite number.")
        return repr(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        return "[" + ", ".join(_toml_value(item) for item in value) + "]"
    raise EffectsError("The preset contains an unsupported value type.")


def _test_shader_path(value) -> str:
    if not isinstance(value, str) or not value.strip():
        return ""
    path = Path(value.strip()).expanduser()
    if path.is_absolute():
        return str(path)
    base = Path(umbriel_config.config_dir())
    candidates = [base / path, base / "hydra" / path]
    for candidate in candidates:
        try:
            if candidate.exists():
                return str(candidate.resolve(strict=False))
        except OSError:
            continue
    try:
        return str((base / path).resolve(strict=False))
    except OSError:
        return str(base / path)


def _candidate_toml(name: str, preset: dict, slot: str) -> str:
    lines = [f"[effects.preset.{_toml_key(name)}]"]
    for key in PRESET_FIELDS:
        if key not in preset or preset[key] is None or key == "light":
            continue
        value = preset[key]
        if key == "shader" and isinstance(value, str):
            value = _test_shader_path(value)
        lines.append(f"{key} = {_toml_value(value)}")
    light = preset.get("light")
    if isinstance(light, dict):
        entries = []
        for key in LIGHT_FIELDS:
            if key in light and light[key] is not None:
                entries.append(f"{key} = {_toml_value(light[key])}")
        if entries:
            lines.append("")
            lines.append(f"[effects.preset.{_toml_key(name)}.light]")
            lines.extend(entries)
    if slot:
        lines.append("")
        lines.append("[effects]")
        lines.append(f"{slot} = {_toml_value(name)}")
    return "\n".join(lines) + "\n"


def _clean_error(text: str) -> str:
    lines = [line.strip() for line in str(text or "").splitlines() if line.strip()]
    if not lines:
        return ""
    line = lines[-1]
    if line.lower().startswith("error:"):
        line = line[6:].strip()
    return line


def _normalize_diagnostics(raw, temporary_path: str):
    result = []
    if not isinstance(raw, list):
        return result
    temp_text = str(temporary_path)
    for item in raw:
        if isinstance(item, dict):
            message = str(item.get("message") or "").strip()
            if not message:
                continue
            severity = str(item.get("severity") or "warning").lower()
            if severity not in ("error", "warning", "info"):
                severity = "warning"
            file_name = item.get("file")
            if isinstance(file_name, str) and temp_text:
                if file_name == temp_text:
                    file_name = "candidate.toml"
                elif temp_text in file_name:
                    file_name = file_name.replace(temp_text, "candidate.toml")
            line = item.get("line")
            column = item.get("column")
            result.append({
                "severity": severity,
                "message": message,
                "file": file_name if isinstance(file_name, str) else "",
                "line": line if isinstance(line, int) and not isinstance(line, bool) else 0,
                "column": column if isinstance(column, int) and not isinstance(column, bool) else 0,
            })
        elif isinstance(item, str) and item.strip():
            result.append({"severity": "warning", "message": item.strip(), "file": "", "line": 0, "column": 0})
    return result


def _validation_passed(returncode, parsed):
    return (
        returncode == 0 and isinstance(parsed, dict)
        and parsed.get("valid") is True
        and isinstance(parsed.get("diagnostics", []), list)
        and not any(isinstance(item, dict) and str(item.get("severity")).lower() == "error"
                    for item in parsed.get("diagnostics", []))
    )


def test_candidate(payload):
    if not isinstance(payload, dict):
        raise EffectsError("Expected a JSON object with a preset definition.")
    name = payload.get("name")
    if not isinstance(name, str) or not name.strip():
        name = "preview"
    name = name.strip()
    if len(name) > 128 or any(ord(char) < 32 for char in name):
        raise EffectsError("Invalid effect preset name.")
    raw_preset = payload.get("preset")
    if not isinstance(raw_preset, dict):
        raise EffectsError("The payload is missing the effect preset definition.")
    preset = {}
    for key in PRESET_FIELDS:
        if key in raw_preset and raw_preset[key] is not None:
            preset[key] = raw_preset[key]
    if isinstance(raw_preset.get("light"), dict):
        preset["light"] = {
            key: raw_preset["light"][key]
            for key in LIGHT_FIELDS
            if key in raw_preset["light"] and raw_preset["light"][key] is not None
        }
    slot = payload.get("slot")
    if slot is None:
        slot = ""
    if not isinstance(slot, str) or (slot not in ("",) and slot not in SLOT_KINDS):
        raise EffectsError("Unknown effect slot.")
    custom_diagnostics = []
    kind = preset.get("kind")
    if slot:
        expected = SLOT_KINDS[slot]
        if isinstance(kind, str) and kind in EFFECT_KINDS and kind != expected:
            custom_diagnostics.append({
                "severity": "error",
                "message": f"Effect kind '{kind}' cannot be applied to {slot}; it needs kind '{expected}'.",
                "file": "candidate.toml",
                "line": 0,
                "column": 0,
            })
            slot = ""
    candidate_text = _candidate_toml(name, preset, slot)
    shader = _test_shader_path(preset.get("shader")) if isinstance(preset.get("shader"), str) else ""
    checked = {
        "name": name,
        "kind": kind if isinstance(kind, str) else "",
        "shader": shader,
        "shaderExists": _shader_readable(shader),
        "slot": str(payload.get("slot") or ""),
        "temporary": True,
    }
    with tempfile.TemporaryDirectory(prefix="hydra-umbriel-effects-") as directory:
        candidate = Path(directory) / "candidate.toml"
        try:
            candidate.write_text(candidate_text, encoding="utf-8")
        except OSError as error:
            raise EffectsError(f"Could not prepare the temporary candidate: {error.strerror or error}") from None
        try:
            completed = subprocess.run(
                ["umbriel", "config", "validate", "-c", str(candidate), "--json"],
                capture_output=True, text=True, timeout=VALIDATOR_TIMEOUT_SECONDS,
            )
        except FileNotFoundError:
            raise EffectsError("The umbriel command is not installed or not on PATH.") from None
        except subprocess.TimeoutExpired:
            raise EffectsError("The umbriel validator did not respond in time.") from None
        except OSError as error:
            raise EffectsError(f"The umbriel validator could not run: {error.strerror or error}") from None
        stdout = (completed.stdout or "").strip()
        stderr = _clean_error(completed.stderr or "")
        if not stdout:
            raise EffectsError(stderr or f"umbriel config validate returned no data (exit {completed.returncode}).")
        try:
            parsed = json.loads(stdout)
        except json.JSONDecodeError:
            raise EffectsError(stderr or "umbriel config validate returned an unexpected response.") from None
        if not isinstance(parsed, dict):
            raise EffectsError("umbriel config validate returned an unexpected response.")
        diagnostics = _normalize_diagnostics(parsed.get("diagnostics"), str(candidate))
        diagnostics.extend(custom_diagnostics)
        valid = _validation_passed(completed.returncode, parsed) and not custom_diagnostics
        return {
            "ok": True,
            "valid": valid,
            "diagnostics": diagnostics,
            "checked": checked,
            "validator": "umbriel config validate",
            "temporary": True,
        }


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    command = args[0] if args else "catalog"
    try:
        if command == "catalog":
            result = catalog()
        elif command == "test":
            raw = args[1] if len(args) > 1 else sys.stdin.read()
            try:
                payload = json.loads(raw)
            except json.JSONDecodeError as error:
                raise EffectsError(f"Invalid JSON payload: {error.msg}") from None
            result = test_candidate(payload)
        else:
            raise EffectsError(f"Unknown command: {command}")
        print(json.dumps(result, ensure_ascii=False))
        return 0
    except EffectsError as error:
        print(json.dumps({"ok": False, "error": str(error)}, ensure_ascii=False))
        return 1
    except Exception as error:  # never leak a traceback into the GUI collector
        print(json.dumps({"ok": False, "error": str(error) or "Unexpected failure."}, ensure_ascii=False))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
