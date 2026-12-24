#!/usr/bin/env python3
"""Temporary, native-validated effect try-on for the running Umbriel compositor.

A short-lived wrapper configuration includes the user's existing Umbriel master
config and selects one canonical preset from the trusted installed effect tree.
The wrapper is loaded with `umbriel config-replace`; configuration files are
never edited. A detached watchdog restores the original configuration file at
the deadline even when Hydra exits or crashes, and the wrapper is removed unless
restoration has to be retried.
"""
from __future__ import annotations

import fcntl
import json
import math
import os
from pathlib import Path
import signal
import stat
import subprocess
import sys
import tempfile
import time
import uuid

import umbriel_config
import umbriel_effects
import umbriel_studio


DEFAULT_TIMEOUT_SECONDS = 20
MIN_TIMEOUT_SECONDS = 1
MAX_TIMEOUT_SECONDS = 120
APPLY_GRACE_SECONDS = 10
PROBE_TIMEOUT_SECONDS = 5
VALIDATE_TIMEOUT_SECONDS = 15
REPLACE_TIMEOUT_SECONDS = 12
SLOT_NAMES = {
    "border": "border",
    "window": "window",
    "screen": "screen",
    "screen_cast": "screen",
    "cursor": "cursor",
}
TRUSTED_PREFIX = "hydra-tryon-"


class TryOnError(Exception):
    pass


def _clean_message(text: str) -> str:
    lines = [line.strip() for line in str(text or "").splitlines() if line.strip()]
    return lines[-1] if lines else ""


def _state_root(state_root=None, create: bool = True) -> Path:
    if state_root is not None:
        base = Path(state_root)
    else:
        xdg_state = os.environ.get("XDG_STATE_HOME", "")
        base = (Path(xdg_state) if xdg_state.startswith("/")
                else Path.home() / ".local" / "state") / "hydra" / "effects-tryon"
    if base.is_symlink():
        raise TryOnError("Refusing to use a symlinked try-on state directory.")
    if create:
        base.mkdir(parents=True, exist_ok=True, mode=0o700)
        try:
            os.chmod(base, 0o700)
        except OSError:
            pass
    return base


def _state_file(directory: Path) -> Path:
    return directory / "session.json"


def _lock(directory: Path):
    lock_path = directory / ".lock"
    if lock_path.is_symlink():
        raise TryOnError("Refusing to use a symlinked try-on lock.")
    handle = lock_path.open("a")
    fcntl.flock(handle, fcntl.LOCK_EX)
    return handle


def _atomic_write(path: Path, text: str, mode: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.is_symlink():
        raise TryOnError("Refusing to replace a symlinked file: " + str(path))
    stage = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", newline="",
                                         dir=path.parent, prefix=".hydra-tryon-",
                                         suffix=".tmp", delete=False) as stream:
            stage = Path(stream.name)
            os.fchmod(stream.fileno(), mode)
            stream.write(text)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(stage, path)
    finally:
        if stage is not None:
            stage.unlink(missing_ok=True)


def _read_state(directory: Path):
    path = _state_file(directory)
    if path.is_symlink():
        raise TryOnError("Refusing to read a symlinked try-on session.")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return None
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise TryOnError("Could not read the try-on session: " + str(error)) from None
    if not isinstance(data, dict) or not isinstance(data.get("active"), bool):
        raise TryOnError("Invalid try-on session state.")
    if data["active"] and data.get("socketIdentity"):
        # A new compositor may reuse the old socket name. Its configuration
        # must never be replaced by the previous session's watchdog.
        path, device, inode = data["socketIdentity"]
        if _socket_identity(path) != [path, device, inode]:
            data.update(active=False, reason="session-ended", restoreError="", watchdogPid=0)
            _write_state(directory, data)
            _safe_remove_wrapper(data, directory)
    if data["active"] and data.get("compositor") not in (None, _compositor_id()):
        raise TryOnError("The active try-on belongs to another Umbriel session.")
    return data


def _compositor_id() -> str:
    return os.environ.get("UMBRIEL_SOCKET") or os.environ.get("WAYLAND_DISPLAY", "")


def _socket_identity(name: str):
    if not name:
        return None
    path = Path(name)
    if not path.is_absolute():
        runtime = os.environ.get("XDG_RUNTIME_DIR", "")
        if not runtime.startswith("/"):
            return None
        path = Path(runtime) / path
    try:
        info = path.stat()
    except FileNotFoundError:
        return None
    if not stat.S_ISSOCK(info.st_mode):
        return None
    return [str(path), info.st_dev, info.st_ino]


def _write_state(directory: Path, state: dict) -> None:
    _atomic_write(_state_file(directory), json.dumps(state, ensure_ascii=False, indent=2) + "\n", 0o600)


def _safe_remove_wrapper(state: dict, directory: Path) -> None:
    raw = state.get("wrapper")
    if not isinstance(raw, str) or raw == "":
        return
    wrapper = Path(raw)
    if wrapper.parent != directory or wrapper.name != "tryon-" + str(state.get("sessionId")) + ".toml":
        return
    try:
        if wrapper.is_symlink():
            return
        wrapper.unlink(missing_ok=True)
    except OSError:
        pass


def _cleanup_inactive_wrappers(directory: Path) -> None:
    try:
        entries = list(directory.glob("tryon-*.toml"))
    except OSError:
        return
    for wrapper in entries:
        try:
            if wrapper.is_symlink() or not wrapper.is_file():
                continue
            wrapper.unlink(missing_ok=True)
        except OSError:
            continue


def _run_umbriel(arguments, timeout: int):
    try:
        return subprocess.run(
            ["umbriel", *arguments],
            capture_output=True, text=True, timeout=timeout,
        )
    except FileNotFoundError:
        raise TryOnError("The umbriel command is not installed or not on PATH.") from None
    except subprocess.TimeoutExpired:
        raise TryOnError("The Umbriel command did not respond in time.") from None
    except OSError as error:
        raise TryOnError(f"The umbriel command could not run: {error.strerror or error}") from None


def _probe_compositor() -> str:
    try:
        result = _run_umbriel(["effects"], PROBE_TIMEOUT_SECONDS)
    except TryOnError as error:
        return str(error)
    if result.returncode != 0:
        message = _clean_message(result.stderr or result.stdout)
        return message or "No running Umbriel compositor responded."
    return ""


def _validate_config(path: Path) -> tuple[bool, str, list]:
    result = _run_umbriel(
        ["config", "validate", "-c", str(path), "--json"],
        VALIDATE_TIMEOUT_SECONDS,
    )
    diagnostics = []
    parsed = None
    text = (result.stdout or "").strip()
    if text:
        try:
            parsed = json.loads(text)
        except json.JSONDecodeError:
            parsed = None
    if isinstance(parsed, dict) and isinstance(parsed.get("diagnostics"), list):
        for item in parsed["diagnostics"]:
            if isinstance(item, dict) and str(item.get("message") or "").strip():
                diagnostics.append({
                    "severity": str(item.get("severity") or "warning"),
                    "message": str(item["message"]).strip(),
                })
    if umbriel_effects._validation_passed(result.returncode, parsed):
        return True, "", diagnostics
    messages = [item["message"] for item in diagnostics if item.get("severity") == "error"]
    if not messages:
        messages = [item["message"] for item in diagnostics]
    message = "; ".join(messages[:3])
    if not message:
        message = _clean_message(result.stderr or result.stdout) or "Umbriel rejected the temporary candidate."
    return False, message, diagnostics


def _config_replace(path: Path) -> str:
    try:
        result = _run_umbriel(["config-replace", str(path.resolve())], REPLACE_TIMEOUT_SECONDS)
    except TryOnError as error:
        return str(error)
    if result.returncode != 0:
        return _clean_message(result.stderr or result.stdout) or "Umbriel could not replace its active configuration."
    return ""


def _parse_timeout(value) -> int:
    if value is None:
        return DEFAULT_TIMEOUT_SECONDS
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise TryOnError("The try-on timeout must be a number of seconds.")
    if not math.isfinite(value):
        raise TryOnError("The try-on timeout must be finite.")
    seconds = int(round(value))
    if seconds < MIN_TIMEOUT_SECONDS or seconds > MAX_TIMEOUT_SECONDS:
        raise TryOnError(
            f"The try-on timeout must be between {MIN_TIMEOUT_SECONDS} and {MAX_TIMEOUT_SECONDS} seconds."
        )
    return seconds


def _parse_request(payload) -> dict:
    if not isinstance(payload, dict):
        raise TryOnError("Expected a JSON object describing the effect to try on.")
    name = payload.get("name")
    kind = payload.get("kind")
    slot = payload.get("slot")
    if not isinstance(name, str) or not name.strip() or len(name) > 256 or any(ord(char) < 32 for char in name):
        raise TryOnError("The effect name is missing or invalid.")
    if not isinstance(kind, str) or kind not in umbriel_effects.EFFECT_KINDS:
        raise TryOnError("The effect kind is missing or unsupported.")
    if not isinstance(slot, str) or slot not in SLOT_NAMES:
        raise TryOnError("Choose a supported Active effects slot for temporary try-on.")
    if SLOT_NAMES[slot] != kind:
        raise TryOnError(f"Effect kind '{kind}' is not compatible with the {slot} slot.")
    return {
        "name": name,
        "kind": kind,
        "slot": slot,
        "timeoutSeconds": _parse_timeout(payload.get("timeoutSeconds")),
    }


def _trusted_installed_preset(name: str, kind: str, system_dir=None) -> dict:
    entries, diagnostics, available, root = umbriel_effects.discover_installed(system_dir)
    if not available:
        raise TryOnError(f"No installed Umbriel effects folder was found at {root}.")
    matches = [
        entry for entry in entries
        if entry.get("name") == name and entry.get("kind") == kind
        and entry.get("source") == "installed"
    ]
    if not matches:
        other = any(entry.get("name") == name for entry in entries)
        if other:
            raise TryOnError(f"The installed preset '{name}' does not match effect kind '{kind}'.")
        detail = ""
        if diagnostics:
            detail = " " + str(diagnostics[0].get("message") or "").strip()
        raise TryOnError(
            f"'{name}' is not an approved installed preset in Umbriel's trusted effects folder at {root}.{detail}"
        )
    if len(matches) > 1:
        raise TryOnError(f"Multiple installed presets named '{name}' match effect kind '{kind}'.")
    entry = matches[0]
    root_resolved = Path(root).resolve()
    source_path = Path(str(entry.get("sourcePath") or ""))
    shader_raw = str((entry.get("preset") or {}).get("shader") or entry.get("shader") or "")
    if not source_path.is_absolute() or not shader_raw:
        raise TryOnError("The installed preset is missing a trusted definition or shader path.")
    try:
        source_resolved = source_path.resolve(strict=True)
        shader_resolved = Path(shader_raw).resolve(strict=True)
        source_resolved.relative_to(root_resolved)
        shader_resolved.relative_to(root_resolved)
    except (OSError, ValueError):
        raise TryOnError("The installed preset or its shader is outside Umbriel's trusted effects tree.") from None
    for path in (source_resolved, shader_resolved):
        try:
            info = path.stat()
        except OSError:
            raise TryOnError("The installed preset files could not be read.") from None
        if not stat.S_ISREG(info.st_mode) or not os.access(path, os.R_OK):
            raise TryOnError("The installed preset files could not be read.")
    preset = {}
    source_preset = entry.get("preset")
    if not isinstance(source_preset, dict):
        raise TryOnError("The installed preset definition is invalid.")
    for key in umbriel_effects.PRESET_FIELDS:
        if key in source_preset and source_preset[key] is not None:
            preset[key] = source_preset[key]
    light = source_preset.get("light")
    if isinstance(light, dict):
        clean_light = {
            key: light[key] for key in umbriel_effects.LIGHT_FIELDS
            if key in light and light[key] is not None
        }
        if clean_light:
            preset["light"] = clean_light
    preset["kind"] = kind
    preset["shader"] = str(shader_resolved)
    return preset


def _wrapper_text(original: Path, alias: str, preset: dict, slot: str, timeout: int) -> str:
    include = (
        "# Hydra temporary effect try-on. Removed after " + str(timeout) + " seconds.\n"
        + "[include]\n"
        + "files = [" + json.dumps(str(original.resolve()), ensure_ascii=False) + "]\n\n"
    )
    return include + umbriel_effects._candidate_toml(alias, preset, slot)


def _alias(session_id: str) -> str:
    return TRUSTED_PREFIX + session_id[:12]


def _status_payload(state, now=None) -> dict:
    if not isinstance(state, dict):
        return {"active": False}
    payload = {
        "active": state.get("active") is True,
        "sessionId": str(state.get("sessionId") or ""),
        "presetName": str(state.get("presetName") or ""),
        "kind": str(state.get("kind") or ""),
        "slot": str(state.get("slot") or ""),
        "timeoutSeconds": int(state.get("timeoutSeconds") or DEFAULT_TIMEOUT_SECONDS),
    }
    if payload["active"]:
        current = time.time() if now is None else now
        deadline = float(state.get("deadline") or current)
        payload.update({
            "startedAt": float(state.get("startedAt") or 0),
            "deadline": deadline,
            "remainingMs": max(0, int(round((deadline - current) * 1000))),
            "applying": state.get("applying") is True,
            "watchdogPid": int(state.get("watchdogPid") or 0),
            "restoreError": str(state.get("restoreError") or ""),
        })
    else:
        payload.update({
            "reason": str(state.get("reason") or ""),
            "restoredAt": state.get("restoredAt"),
            "restoreError": str(state.get("restoreError") or ""),
        })
    return payload


def _pid_alive(pid) -> bool:
    if isinstance(pid, bool) or not isinstance(pid, int) or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except OSError:
        return False


def _spawn_watchdog(session_id: str) -> int:
    environment = os.environ.copy()
    process = subprocess.Popen(
        [sys.executable or "python3", str(Path(__file__).resolve()), "watch", session_id],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        close_fds=True,
        env=environment,
    )
    return int(process.pid)


def _restore_locked(directory: Path, state: dict, reason: str, session_id: str) -> dict:
    if not isinstance(state, dict) or state.get("active") is not True:
        return _status_payload(state)
    if session_id and str(state.get("sessionId") or "") != session_id:
        return _status_payload(state)
    original_raw = state.get("originalConfig")
    original = Path(original_raw) if isinstance(original_raw, str) else None
    if original is None or not original.is_absolute():
        raise TryOnError("The temporary try-on state is missing its original configuration path.")
    failure = _config_replace(original)
    if failure:
        # A timeout or failed probe cannot establish that the wrapper is gone.
        state["restoreError"] = failure
        state["applying"] = False
        state["deadline"] = time.time()
        _write_state(directory, state)
        return _status_payload(state)
    _safe_remove_wrapper(state, directory)
    state["active"] = False
    state["applying"] = False
    state["restoredAt"] = time.time()
    state["reason"] = reason
    state["restoreError"] = failure
    state["watchdogPid"] = 0
    _write_state(directory, state)
    return _status_payload(state, state["restoredAt"])


def _ensure_watchdog(directory: Path, state: dict) -> dict:
    if _pid_alive(state.get("watchdogPid")):
        return state
    try:
        state["watchdogPid"] = _spawn_watchdog(str(state.get("sessionId") or ""))
    except (OSError, subprocess.SubprocessError) as error:
        restored = _restore_locked(
            directory, state, "recovery", str(state.get("sessionId") or "")
        )
        if restored.get("active"):
            raise TryOnError(
                "Temporary try-on could not keep its restore watchdog alive: "
                + str(error) + "; " + str(restored.get("restoreError") or "")
            ) from None
        raise TryOnError(
            "Temporary try-on could not start its restore watchdog: " + str(error)
        ) from None
    _write_state(directory, state)
    return state


def start(payload, *, config_root=None, system_dir=None, state_root=None) -> dict:
    request = _parse_request(payload)
    directory = Path(config_root) if config_root is not None else umbriel_config.config_dir()
    system = Path(system_dir) if system_dir is not None else umbriel_effects.DEFAULT_SYSTEM_DIR
    master = directory / "config.toml"
    if master.is_symlink():
        raise TryOnError("Refusing to use a symlinked Umbriel configuration file.")
    if not master.is_file():
        raise TryOnError(f"Umbriel configuration file was not found at {master}.")
    _, ownership, _ = umbriel_studio.studio_ownership(master.read_text(encoding="utf-8"), directory)
    for path, owner in ownership["leaves"].items():
        if path == ("effects",) or path[:2] == ("effects", request["slot"]):
            raise TryOnError(f"The {request['slot']} slot is controlled by {owner}.")
    available_error = _probe_compositor()
    if available_error:
        raise TryOnError(available_error)
    preset = _trusted_installed_preset(request["name"], request["kind"], system)
    state_directory = _state_root(state_root)
    lock = _lock(state_directory)
    try:
        state = _read_state(state_directory)
        if isinstance(state, dict) and state.get("active") is True:
            now = time.time()
            deadline = float(state.get("deadline") or 0)
            if now >= deadline:
                restored = _restore_locked(
                    state_directory, state, "timeout", str(state.get("sessionId") or "")
                )
                if restored.get("active"):
                    raise TryOnError(
                        restored.get("restoreError")
                        or "An earlier temporary try-on could not be restored yet."
                    )
            else:
                raise TryOnError(
                    "A temporary try-on for ‘" + str(state.get("presetName") or "")
                    + "’ is already active. Restore it first."
                )
        elif isinstance(state, dict):
            _safe_remove_wrapper(state, state_directory)
        _cleanup_inactive_wrappers(state_directory)

        session_id = uuid.uuid4().hex
        alias = _alias(session_id)
        timeout = request["timeoutSeconds"]
        wrapper = state_directory / ("tryon-" + session_id + ".toml")
        wrapper_text = _wrapper_text(master, alias, preset, request["slot"], timeout)
        _atomic_write(wrapper, wrapper_text, 0o600)
        try:
            valid, message, _diagnostics = _validate_config(wrapper)
            if not valid:
                raise TryOnError("Umbriel rejected the temporary candidate: " + message)
        except Exception:
            wrapper.unlink(missing_ok=True)
            raise

        now = time.time()
        state = {
            "version": 1,
            "compositor": _compositor_id(),
            "socketIdentity": _socket_identity(_compositor_id()),
            "sessionId": session_id,
            "active": True,
            "applying": True,
            "presetName": request["name"],
            "kind": request["kind"],
            "slot": request["slot"],
            "alias": alias,
            "timeoutSeconds": timeout,
            "startedAt": now,
            "deadline": now + timeout + APPLY_GRACE_SECONDS,
            "originalConfig": str(master.resolve()),
            "wrapper": str(wrapper),
            "watchdogPid": 0,
            "restoreError": "",
        }
        _write_state(state_directory, state)
        try:
            state["watchdogPid"] = _spawn_watchdog(session_id)
        except (OSError, subprocess.SubprocessError) as error:
            # Nothing has been applied. Do not replace the live configuration.
            _state_file(state_directory).unlink(missing_ok=True)
            _safe_remove_wrapper(state, state_directory)
            raise TryOnError("Temporary try-on could not start its restore watchdog: " + str(error)) from None
        _write_state(state_directory, state)
        failure = _config_replace(wrapper)
        if failure:
            restored = _restore_locked(state_directory, state, "start-failed", session_id)
            if restored.get("active"):
                failure += "; restore failed: " + restored["restoreError"]
            raise TryOnError("Umbriel could not apply the temporary try-on: " + failure)
        state["applying"] = False
        state["startedAt"] = time.time()
        state["deadline"] = state["startedAt"] + timeout
        _write_state(state_directory, state)
        return _status_payload(state)
    finally:
        lock.close()


def stop(*, state_root=None, session_id="") -> dict:
    state_directory = _state_root(state_root, create=False)
    if not state_directory.is_dir():
        return {"active": False}
    lock = _lock(state_directory)
    try:
        state = _read_state(state_directory)
        if not isinstance(state, dict):
            _cleanup_inactive_wrappers(state_directory)
            return {"active": False}
        if state.get("active") is not True:
            _safe_remove_wrapper(state, state_directory)
            _cleanup_inactive_wrappers(state_directory)
            return _status_payload(state)
        if session_id and state.get("sessionId") != session_id:
            raise TryOnError("Another temporary try-on is now active.")
        restored = _restore_locked(
            state_directory, state, "stop", str(state.get("sessionId") or "")
        )
        if restored.get("active"):
            raise TryOnError(
                restored.get("restoreError") or "Could not restore the previous Umbriel configuration."
            )
        return restored
    finally:
        lock.close()


def status(*, state_root=None) -> dict:
    state_directory = _state_root(state_root, create=False)
    if not state_directory.is_dir():
        return {"active": False}
    lock = _lock(state_directory)
    try:
        state = _read_state(state_directory)
        if not isinstance(state, dict):
            _cleanup_inactive_wrappers(state_directory)
            return {"active": False}
        if state.get("active") is not True:
            _safe_remove_wrapper(state, state_directory)
            _cleanup_inactive_wrappers(state_directory)
            return _status_payload(state)
        if time.time() >= float(state.get("deadline") or 0):
            restored = _restore_locked(
                state_directory, state, "timeout", str(state.get("sessionId") or "")
            )
            if not restored["active"]:
                return restored
        return _status_payload(_ensure_watchdog(state_directory, state))
    finally:
        lock.close()


def watch(session_id: str, *, state_root=None) -> int:
    state_directory = _state_root(state_root)
    stop_requested = {"value": False}

    def request_stop(signum, frame):
        stop_requested["value"] = True

    signal.signal(signal.SIGHUP, signal.SIG_IGN)
    signal.signal(signal.SIGTERM, request_stop)
    signal.signal(signal.SIGINT, request_stop)
    while True:
        with _lock(state_directory):
            state = _read_state(state_directory)
            if not state or state.get("sessionId") != session_id or not state["active"]:
                return 0
            remaining = float(state.get("deadline") or 0) - time.time()
            if stop_requested["value"] or remaining <= 0:
                reason = "terminated" if stop_requested["value"] else "timeout"
                restored = _restore_locked(state_directory, state, reason, session_id)
                if not restored["active"]:
                    return 0
                if stop_requested["value"]:
                    return 1
                delay = 5
            else:
                delay = min(0.5, max(0.05, remaining))
        time.sleep(delay)


def main(argv=None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    command = args[0] if args else "status"
    try:
        if command == "start":
            if len(args) < 2:
                raise TryOnError("Missing the try-on request payload.")
            try:
                payload = json.loads(args[1])
            except json.JSONDecodeError as error:
                raise TryOnError("Invalid try-on request payload: " + error.msg) from None
            result = start(payload)
        elif command == "stop":
            result = stop(session_id=args[1] if len(args) > 1 else "")
        elif command == "status":
            result = status()
        elif command == "watch":
            if len(args) < 2:
                return 1
            return watch(args[1])
        else:
            raise TryOnError("Unknown command: " + str(command))
        print(json.dumps({"ok": True, **result}, ensure_ascii=False))
        return 0
    except TryOnError as error:
        print(json.dumps({"ok": False, "error": str(error)}, ensure_ascii=False))
        return 1
    except Exception as error:  # never leak a traceback into the GUI collector
        print(json.dumps({"ok": False, "error": str(error) or "Unexpected failure."}, ensure_ascii=False))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
