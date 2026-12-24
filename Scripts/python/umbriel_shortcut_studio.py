#!/usr/bin/env python3
"""Transactional Shortcuts Studio CLI for Hydra Shell + Umbriel (JSON on stdin/stdout)."""
import copy
import fcntl
import hashlib
import json
import math
import os
import secrets
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import tomllib
from contextlib import contextmanager
from pathlib import Path

TTL_SECONDS = 20
MAX_HISTORY = 30
STATE_VERSION = 1
ROW_TYPES = {"hydra", "umbriel", "command"}


def _config_home():
    value = os.environ.get("XDG_CONFIG_HOME")
    return Path(value) if value else Path.home() / ".config"


def _umbriel_dir():
    return _config_home() / "umbriel"


def _master():
    return _umbriel_dir() / "config.toml"


def _state_dir():
    return _umbriel_dir() / "hydra" / "shortcuts"


def _state_path():
    return _state_dir() / "state.json"


def _pending_path():
    return _state_dir() / "pending.json"


def _lock_path():
    return _state_dir() / "lock"


def _live_dir():
    return _state_dir() / "live"


def _default_state():
    return {
        "version": STATE_VERSION,
        "active": "",
        "name": "Original",
        "profiles": [],
        "history": [],
        "candidate": "",
        "tree": "",
        "source_revision": "",
    }


def _fsync_dir(path):
    try:
        fd = os.open(str(path), os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
    except OSError:
        return
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def _ensure_private_dir(path):
    if path.is_symlink():
        raise ValueError("Diretório de estado não pode ser link simbólico: " + str(path))
    path.mkdir(parents=True, exist_ok=True, mode=0o700)
    os.chmod(path, 0o700)


def _atomic_write_bytes(path, data):
    if path.is_symlink():
        raise ValueError("Recusando substituir link simbólico: " + str(path))
    _ensure_private_dir(path.parent)
    fd, temp_name = tempfile.mkstemp(prefix=".studio-", suffix=".tmp", dir=str(path.parent))
    temp = Path(temp_name)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(str(temp), str(path))
        _fsync_dir(path.parent)
    finally:
        temp.unlink(missing_ok=True)
    return data


def _atomic_write_json(path, value):
    data = (json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")) + "\n").encode("utf-8")
    return _atomic_write_bytes(path, data)


def _read_bytes(path):
    if path.is_symlink():
        raise ValueError("Recusando ler link simbólico de estado: " + str(path))
    if not path.exists():
        return None
    return path.read_bytes()


def _read_json_file(path):
    raw = _read_bytes(path)
    if raw is None:
        return None
    try:
        return json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValueError("Arquivo de estado inválido: " + str(path)) from exc


def _load_state():
    path = _state_path()
    raw = _read_bytes(path)
    if raw is None:
        return _default_state(), b"", False
    try:
        state = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValueError("Estado do Shortcuts Studio inválido") from exc
    if not isinstance(state, dict):
        raise ValueError("Estado do Shortcuts Studio inválido")
    defaults = _default_state()
    for key, value in defaults.items():
        if key not in state:
            state[key] = copy.deepcopy(value)
    if not isinstance(state.get("profiles"), list) or not isinstance(state.get("history"), list):
        raise ValueError("Estado do Shortcuts Studio inválido")
    if not isinstance(state.get("active"), str) or not isinstance(state.get("name"), str):
        raise ValueError("Estado do Shortcuts Studio inválido")
    return state, raw, True


def _pending_or_none():
    try:
        value = _read_json_file(_pending_path())
    except ValueError:
        return None
    return value if isinstance(value, dict) and isinstance(value.get("token"), str) else None


def _pending_required():
    value = _pending_or_none()
    if not value:
        raise ValueError("Não há aplicação provisória pendente")
    return value


@contextmanager
def _locked():
    directory = _state_dir()
    _ensure_private_dir(directory)
    lock = _lock_path()
    if lock.is_symlink():
        raise ValueError("Lock do Shortcuts Studio não pode ser link simbólico")
    fd = os.open(str(lock), os.O_RDWR | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0), 0o600)
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise ValueError("Lock do Shortcuts Studio inválido (hardlink ou tipo recusado)")
        with os.fdopen(fd, "a+") as stream:
            fd = -1
            fcntl.flock(stream.fileno(), fcntl.LOCK_EX)
            try:
                yield
            finally:
                fcntl.flock(stream.fileno(), fcntl.LOCK_UN)
    finally:
        if fd >= 0:
            os.close(fd)


def _revision(state_raw, source_revision):
    digest = hashlib.sha256()
    digest.update(b"hydra-shortcut-studio-v1\0")
    digest.update(state_raw or b"")
    digest.update(b"\0")
    digest.update(str(source_revision).encode("utf-8"))
    return digest.hexdigest()


def _inventory():
    from umbriel_shortcut_import import inventory

    master = _master()
    data = inventory(master)
    if not isinstance(data, dict):
        raise ValueError("Inventário inválido")
    if not isinstance(data.get("original"), list):
        raise ValueError("Inventário sem atalhos originais")
    if not isinstance(data.get("revision"), str):
        raise ValueError("Inventário sem revisão")
    if not isinstance(data.get("sources"), dict):
        data["sources"] = {}
    if not isinstance(data.get("warnings"), list):
        data["warnings"] = []
    if data.get("mod") not in ("Super", "Alt"):
        data["mod"] = "Super"
    return data


def _normalize_row(row):
    if not isinstance(row, dict):
        raise ValueError("Linha de atalho inválida")
    row_id = row.get("id")
    if not isinstance(row_id, str) or not row_id.strip():
        raise ValueError("Linha de atalho sem id estável")
    raw_chord = row.get("chord", "")
    if not isinstance(raw_chord, str):
        raise ValueError("Atalho inválido para " + row_id)
    if raw_chord.strip():
        from umbriel_keybinds import chord as canonical_chord

        try:
            normalized_chord = canonical_chord(raw_chord.strip())
        except ValueError as exc:
            raise ValueError("Atalho inválido para " + row_id + ": " + str(exc)) from exc
    else:
        normalized_chord = ""
    enabled = bool(row.get("enabled", True))
    if enabled and not normalized_chord:
        raise ValueError("Atalho ativo sem tecla: " + row_id)
    kind = row.get("type", "command")
    if kind not in ROW_TYPES:
        raise ValueError("Tipo de atalho inválido para " + row_id)
    cooldown = row.get("cooldown_ms", 0)
    if isinstance(cooldown, bool) or not isinstance(cooldown, int) or cooldown < 0:
        raise ValueError("cooldown_ms inválido para " + row_id)
    result = {
        "id": row_id,
        "label": str(row.get("label", "") or ""),
        "category": str(row.get("category", "") or ""),
        "chord": normalized_chord,
        "type": kind,
        "action": str(row.get("action", "") or ""),
        "enabled": enabled,
        "source": str(row.get("source", "") or ""),
        "custom": bool(row.get("custom", False)),
        "favorite": bool(row.get("favorite", False)),
        "repeat": bool(row.get("repeat", False)),
        "release": str(row.get("release", "") or ""),
        "submap": str(row.get("submap", "") or ""),
        "allow_when_locked": bool(row.get("allow_when_locked", False)),
        "allow_when_inhibited": bool(row.get("allow_when_inhibited", False)),
        "cooldown_ms": cooldown,
        "compact": bool(row.get("compact", False)),
    }
    for optional in ("issue", "conversion"):
        if optional in row and row.get(optional) is not None:
            result[optional] = str(row.get(optional))
    if "review" in row:
        result["review"] = bool(row.get("review"))
    return result


def _normalize_rows(rows):
    if not isinstance(rows, list):
        raise ValueError("rows deve ser uma lista")
    result = []
    seen = set()
    for row in rows:
        normalized = _normalize_row(row)
        if normalized["id"] in seen:
            raise ValueError("Id de atalho duplicado: " + normalized["id"])
        seen.add(normalized["id"])
        result.append(normalized)
    return result


def _validate_rows(rows):
    from umbriel_shortcut_runtime import validate_rows

    validate_rows(rows)


def _has_hydra_default_scratchpad(inv):
    for text in (inv.get("sources") or {}).values():
        if not isinstance(text, str):
            continue
        try:
            data = tomllib.loads(text)
        except (tomllib.TOMLDecodeError, TypeError):
            continue
        scratchpads = data.get("scratchpad")
        if isinstance(scratchpads, dict):
            scratchpads = [scratchpads]
        if isinstance(scratchpads, list):
            for item in scratchpads:
                if isinstance(item, dict) and item.get("name") == "hydra-default":
                    return True
    return False


def _alt_chord(chord_value):
    parts = chord_value.split("+")
    key = parts[-1]
    mods = []
    for token in parts[:-1]:
        mapped = "Alt" if token == "Mod" else token
        if mapped not in mods:
            mods.append(mapped)
    ordered = [m for m in ("Mod", "Ctrl", "Alt", "Shift") if m in mods]
    return "+".join(ordered + [key])


def _add_issue(row, text):
    existing = str(row.get("issue", "") or "").strip()
    row["issue"] = (existing + "; " + text) if existing else text


def _catalog(inv=None):
    from umbriel_shortcut_import import catalog_rows

    rows = copy.deepcopy(catalog_rows())
    if not isinstance(rows, list):
        raise ValueError("Catálogo de atalhos inválido")
    if not isinstance(inv, dict):
        return rows
    has_scratchpad = _has_hydra_default_scratchpad(inv)
    mod_alt = inv.get("mod") == "Alt"
    for row in rows:
        action = str(row.get("action", "") or "")
        if not has_scratchpad and "scratchpad" in action and "hydra-default" in action:
            row["enabled"] = False
            _add_issue(row, "Depende do scratchpad hydra-default, ausente na configuração Umbriel.")
            continue
        if mod_alt and row.get("enabled", True):
            chord_value = str(row.get("chord", "") or "")
            if chord_value:
                parts = chord_value.split("+")
                if "Mod" in parts[:-1] and "Alt" in parts[:-1]:
                    row["enabled"] = False
                    _add_issue(row, "Mod+Alt é redundante quando Mod corresponde a Alt; recomendação desativada.")
    if mod_alt:
        groups = {}
        for row in rows:
            if not row.get("enabled", True):
                continue
            chord_value = str(row.get("chord", "") or "")
            if not chord_value:
                continue
            scope = (str(row.get("submap", "") or ""), _alt_chord(chord_value))
            groups.setdefault(scope, []).append(row)
        for (submap, effective), items in groups.items():
            if len(items) < 2:
                continue
            for row in items:
                others = [
                    "'" + str(other.get("label", "") or other.get("id", "")) + "' (" + str(other.get("chord", "")) + ")"
                    for other in items if other is not row
                ]
                scope_text = (" no submapa '" + submap + "'") if submap else ""
                row["enabled"] = False
                _add_issue(
                    row,
                    "Colisão efetiva em " + effective + scope_text + " com " + ", ".join(others)
                    + " quando Mod=Alt; recomendação desativada.",
                )
    return rows


def _ipc():
    from umbriel_keybinds import IPC

    return {str(key): list(value) for key, value in IPC.items()}


def _actions(warnings):
    try:
        from umbriel_actions import catalog as action_catalog

        result = subprocess.run(["umbriel", "msg", "--help"], capture_output=True, text=True, check=True)
        rows = action_catalog(result.stdout)
        return rows if isinstance(rows, list) else []
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        warnings.append("Não foi possível consultar as ações do Umbriel: " + str(exc))
        return []


def _live_result():
    try:
        from umbriel_shortcut_runtime import live_rows

        value = live_rows()
    except Exception:
        return None
    if isinstance(value, list):
        return value
    if not isinstance(value, dict):
        return None
    inner = value.get("keybinds", value) if "keybinds" in value else value
    if isinstance(inner, list):
        return inner
    if isinstance(inner, dict):
        if not inner:
            return []
        try:
            from umbriel_shortcut_import import _toml_keybinds

            converted = _toml_keybinds({"keybinds": inner}, "runtime", imported=False)
            if isinstance(converted, list):
                return converted
        except Exception:
            pass
    return _extract_live_rows(value)


def _extract_live_rows(value):
    if isinstance(value, list):
        return value
    if isinstance(value, dict):
        for key in ("rows", "keybinds", "shortcuts", "bindings", "binds", "result"):
            if key in value:
                extracted = _extract_live_rows(value[key])
                if extracted is not None:
                    return extracted
        values = list(value.values())
        if not values:
            return []
        if all(isinstance(item, dict) for item in values):
            return values
        nested = []
        nested_ok = True
        for item in values:
            if isinstance(item, list) and all(isinstance(entry, dict) for entry in item):
                nested.extend(item)
            elif isinstance(item, dict) and ("chord" in item or "action" in item):
                nested.append(item)
            else:
                nested_ok = False
                break
        if nested_ok and nested:
            return nested
    return None


def _projection(row, include_id):
    if not isinstance(row, dict):
        return None
    chord_value = str(row.get("chord", "") or "")
    if chord_value:
        try:
            from umbriel_keybinds import chord as canonical_chord

            chord_value = canonical_chord(chord_value)
        except Exception:
            pass
    try:
        cooldown = int(row.get("cooldown_ms", row.get("cooldown", 0)) or 0)
    except (TypeError, ValueError):
        cooldown = 0
    fields = [
        chord_value,
        str(row.get("type", "") or ""),
        str(row.get("action", "") or ""),
        bool(row.get("enabled", True)),
        bool(row.get("repeat", False)),
        str(row.get("release", "") or ""),
        str(row.get("submap", "") or ""),
        bool(row.get("allow_when_locked", row.get("locked", False))),
        bool(row.get("allow_when_inhibited", row.get("inhibited", False))),
        cooldown,
    ]
    if include_id:
        fields.insert(0, str(row.get("id", "") or ""))
    return tuple(fields)


def _project_rows(rows, include_id):
    projected = []
    for row in rows or []:
        value = _projection(row, include_id)
        if value is None:
            return None
        projected.append(value)
    return sorted(projected)


def _rows_match_live(rows, live):
    if live is None:
        return False
    if isinstance(live, bool):
        return live
    live_rows = _extract_live_rows(live)
    if live_rows is None or not isinstance(rows, list):
        return False
    enabled = [row for row in rows if isinstance(row, dict) and row.get("enabled", True)]
    live_enabled = [row for row in live_rows if isinstance(row, dict) and row.get("enabled", True)]
    for include_id in (True, False):
        left = _project_rows(enabled, include_id)
        right = _project_rows(live_enabled, include_id)
        if left is not None and right is not None and left == right:
            return True
    return False


def _find_profile(state, profile_id):
    for index, profile in enumerate(state.get("profiles", [])):
        if isinstance(profile, dict) and profile.get("id") == profile_id:
            return index, profile
    return None, None


def _active_rows(state, inv):
    profile_id = state.get("active", "")
    _, profile = _find_profile(state, profile_id)
    if profile is not None and isinstance(profile.get("rows"), list):
        return profile["rows"]
    return inv["original"]


def _active_name(state):
    _, profile = _find_profile(state, state.get("active", ""))
    if profile is not None:
        return str(profile.get("name", "") or "")
    return "Original"


def _secure_tree(root):
    root = Path(root)
    if not root.exists():
        return
    if root.is_dir():
        for dirpath, dirnames, filenames in os.walk(root):
            current = Path(dirpath)
            if not current.is_symlink():
                os.chmod(current, 0o700)
            for directory in dirnames:
                path = current / directory
                if not path.is_symlink():
                    os.chmod(path, 0o700)
            for filename in filenames:
                path = current / filename
                if not path.is_symlink():
                    os.chmod(path, 0o600)
    elif not root.is_symlink():
        os.chmod(root, 0o600)


def _build_candidate(inv, rows, label):
    from umbriel_shortcut_runtime import build

    live_dir = _live_dir()
    _ensure_private_dir(live_dir)
    token = secrets.token_hex(12)
    tree = live_dir / (label + "-" + token)
    if tree.resolve().parent != live_dir.resolve():
        raise ValueError("Destino privado inválido")
    if tree.exists():
        raise ValueError("Destino privado já existe")
    try:
        candidate = Path(build(_master(), dict(inv.get("sources") or {}), copy.deepcopy(rows), tree))
        if not candidate.is_absolute():
            candidate = candidate.resolve()
        if not candidate.exists():
            raise ValueError("Candidato não foi criado: " + str(candidate))
        _secure_tree(tree)
        return candidate, tree
    except Exception:
        _cleanup_tree(tree)
        raise


def _same_path(left, right):
    if not left or not right:
        return False
    try:
        return Path(str(left)).resolve() == Path(str(right)).resolve()
    except OSError:
        return str(left) == str(right)


def _path_within(path, root):
    if not path or not root:
        return False
    try:
        inner = Path(str(path)).resolve()
        outer = Path(str(root)).resolve()
    except OSError:
        return False
    return inner == outer or outer in inner.parents


def _usable_file(path):
    if not path:
        return False
    candidate = Path(str(path))
    try:
        return not candidate.is_symlink() and candidate.is_file()
    except OSError:
        return False


def _cleanup_tree(tree, keep=()):
    if not tree:
        return
    path = Path(tree)
    try:
        live = _live_dir().resolve()
    except OSError:
        return
    try:
        for item in keep or ():
            if item and _path_within(item, tree):
                return
        if path.is_symlink():
            if path.parent.resolve() != live:
                return
            path.unlink(missing_ok=True)
            return
        resolved = path.resolve()
    except OSError:
        return
    if resolved == live or resolved.parent != live:
        return
    try:
        if resolved.is_dir():
            shutil.rmtree(resolved, ignore_errors=True)
        elif resolved.exists():
            resolved.unlink(missing_ok=True)
    except OSError:
        pass


def _prepare_empty_base(inv, label):
    built, tree = _build_candidate(inv, [], label)
    return built, str(tree)


def _prepare_original_activation(inv):
    master = _master()
    if master.is_symlink():
        raise ValueError("Configuração original não pode ser link simbólico: " + str(master))
    if master.exists():
        if not master.is_file():
            raise ValueError("Configuração original inválida: " + str(master))
        return master.resolve(), ""
    return _prepare_empty_base(inv, "original")


def _prepare_fallback(inv, prev_state, prev_exists):
    if isinstance(prev_state, dict) and prev_state.get("active"):
        _, profile = _find_profile(prev_state, prev_state.get("active", ""))
        if profile is not None:
            candidate = str(prev_state.get("candidate", "") or "")
            if _usable_file(candidate):
                return candidate, ""
            try:
                rows = _normalize_rows(profile.get("rows", []))
                _validate_rows(rows)
                built, tree = _build_candidate(inv, rows, "fallback")
                return str(built), str(tree)
            except Exception:
                pass
    master = _master()
    if _usable_file(master):
        return str(master.resolve()), ""
    if master.is_symlink() or master.exists():
        return "", ""
    try:
        built, tree = _prepare_empty_base(inv, "fallback")
        return str(built), str(tree)
    except Exception:
        return "", ""


def _spawn_watchdog(token):
    script = str(Path(__file__).resolve())
    subprocess.Popen(
        [sys.executable, script, "__watchdog__", token],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        close_fds=True,
        start_new_session=True,
    )


def _make_response(inv, state, raw, exists, *, preview=None, message=None, warnings_extra=None):
    warnings = list(inv.get("warnings") or [])
    if warnings_extra:
        warnings.extend(str(item) for item in warnings_extra if item)
    pending = _pending_or_none()
    rows = _active_rows(state, inv)
    if pending:
        _, pending_profile = _find_profile(state, pending.get("profile_id", ""))
        if pending_profile is not None and isinstance(pending_profile.get("rows"), list):
            rows = pending_profile["rows"]
    profiles = []
    for profile in state.get("profiles", []):
        if isinstance(profile, dict) and isinstance(profile.get("id"), str):
            profiles.append({"id": profile["id"], "name": str(profile.get("name", "") or "")})
    history = []
    for item in state.get("history", []):
        if isinstance(item, dict) and isinstance(item.get("id"), str):
            history.append({"id": item["id"], "name": str(item.get("name", "") or "")})
    now = time.time()
    if pending:
        token = pending["token"]
        try:
            remaining = max(0, int(math.ceil(float(pending.get("expires", 0)) - now)))
        except (TypeError, ValueError):
            remaining = 0
    else:
        token = ""
        remaining = 0
    live = _rows_match_live(rows, _live_result())
    source_changed = bool(exists and state.get("source_revision")
                          and state.get("source_revision") != inv["revision"])
    response = {
        "rows": copy.deepcopy(rows),
        "original": copy.deepcopy(inv["original"]),
        "catalog": copy.deepcopy(_catalog(inv)),
        "ipc": _ipc(),
        "actions": _actions(warnings),
        "profiles": profiles,
        "active": state.get("active", "") if _find_profile(state, state.get("active", ""))[1] else "",
        "profileName": _active_name(state),
        "revision": _revision(raw, inv["revision"]),
        "sourceChanged": source_changed,
        "history": history,
        "pending": token,
        "remaining": remaining,
        "live": live,
        "mod": inv.get("mod", "Super"),
        "warnings": warnings,
    }
    if preview is not None:
        response["preview"] = copy.deepcopy(preview)
    if message is not None:
        response["message"] = message
    return response


def _check_revision(request, raw, inv):
    expected = request.get("revision")
    if not isinstance(expected, str) or not expected:
        raise ValueError("revision obrigatória")
    if expected != _revision(raw, inv["revision"]):
        raise ValueError("Configuração alterada desde a leitura; recarregue antes de continuar")


def _already_confirmed(state, journal):
    candidate = journal.get("candidate")
    return bool(
        journal.get("profile_id")
        and state.get("active") == journal.get("profile_id")
        and str(state.get("candidate", "")) == str(candidate or "")
    )


def _rollback_locked(inv, journal):
    prev_state = copy.deepcopy(journal.get("prev_state"))
    if not isinstance(prev_state, dict):
        prev_state = _default_state()
    for key, value in _default_state().items():
        prev_state.setdefault(key, copy.deepcopy(value))
    prev_exists = bool(journal.get("prev_state_exists", True))
    old_previous_tree = str(prev_state.get("tree", "") or "")
    new_tree = str(journal.get("tree", "") or "")
    fallback_path = str(journal.get("fallback", "") or "")
    fallback_tree = str(journal.get("fallback_tree", "") or "")
    warnings = []
    inventory_failed = inv is None
    source_changed = (not inventory_failed) and inv["revision"] != journal.get("source_revision")
    if inventory_failed:
        warnings.append("Fonte original inválida; tentativa de restauração com configuração anterior segura.")
    elif source_changed:
        warnings.append("Fonte original alterada durante a aplicação; restaurada configuração anterior.")
    active_id = prev_state.get("active", "")
    _, profile = _find_profile(prev_state, active_id) if active_id else (None, None)
    master = _master()
    target = ""
    if profile is not None:
        candidate = str(prev_state.get("candidate", "") or "")
        if _usable_file(candidate):
            target = candidate
        elif _usable_file(fallback_path):
            target = fallback_path
            if fallback_tree and _path_within(fallback_path, fallback_tree):
                prev_state["candidate"] = target
                prev_state["tree"] = fallback_tree
            elif _usable_file(master) and _same_path(fallback_path, master):
                prev_state["active"] = ""
                prev_state["name"] = "Original"
                prev_state["candidate"] = target
                prev_state["tree"] = ""
        elif not source_changed and not inventory_failed:
            try:
                rows = _normalize_rows(profile.get("rows", []))
                _validate_rows(rows)
                built, tree = _build_candidate(inv, rows, "rollback")
                target = str(built)
                prev_state["candidate"] = target
                prev_state["tree"] = str(tree)
                prev_state["source_revision"] = inv["revision"]
            except Exception:
                target = ""
        if not target:
            if _usable_file(master):
                target = str(master.resolve())
                prev_state["active"] = ""
                prev_state["name"] = "Original"
                prev_state["candidate"] = target
                prev_state["tree"] = ""
            elif _usable_file(fallback_path):
                target = fallback_path
                prev_state["active"] = ""
                prev_state["name"] = "Original"
                if fallback_tree and _path_within(fallback_path, fallback_tree):
                    prev_state["candidate"] = target
                    prev_state["tree"] = fallback_tree
                else:
                    prev_state["candidate"] = target
                    prev_state["tree"] = ""
    else:
        if _usable_file(master):
            target = str(master.resolve())
            prev_state["active"] = ""
            prev_state["name"] = "Original"
            prev_state["candidate"] = target
            prev_state["tree"] = ""
        elif _usable_file(fallback_path):
            target = fallback_path
            prev_state["active"] = ""
            prev_state["name"] = "Original"
            if fallback_tree and _path_within(fallback_path, fallback_tree):
                prev_state["candidate"] = target
                prev_state["tree"] = fallback_tree
        elif not inventory_failed:
            try:
                built, tree = _prepare_empty_base(inv, "rollback")
                target = str(built)
                prev_state["active"] = ""
                prev_state["name"] = "Original"
                prev_state["candidate"] = target
                prev_state["tree"] = str(tree)
            except Exception:
                target = ""
    if not target:
        raise ValueError("Não foi possível preparar configuração segura para reverter a aplicação")
    from umbriel_shortcut_runtime import activate

    activate(Path(target))
    if prev_exists:
        _atomic_write_json(_state_path(), prev_state)
    else:
        _unlink_file(_state_path())
    _unlink_file(_pending_path())
    _fsync_dir(_state_dir())
    keep = [prev_state.get("tree", ""), prev_state.get("candidate", ""), target]
    for tree in (new_tree, fallback_tree, old_previous_tree):
        if tree and not any(_same_path(tree, item) for item in keep if item):
            _cleanup_tree(tree, keep=keep)
    return {
        "state": prev_state,
        "activated": True,
        "sourceChanged": source_changed or inventory_failed,
        "warnings": warnings,
    }


def _unlink_file(path):
    if path.is_symlink():
        path.unlink(missing_ok=True)
    elif path.exists():
        path.unlink()


def _op_status(request):
    inv = _inventory()
    state, raw, exists = _load_state()
    return _make_response(inv, state, raw, exists)


def _op_apply(request):
    rows = _normalize_rows(request.get("rows"))
    _validate_rows(rows)
    name = request.get("name")
    if not isinstance(name, str) or not name.strip():
        raise ValueError("Nome do perfil obrigatório")
    name = name.strip()
    profile_id = request.get("id", "")
    if not isinstance(profile_id, str):
        raise ValueError("id de perfil inválido")
    profile_id = profile_id.strip()
    with _locked():
        inv = _inventory()
        state, raw, exists = _load_state()
        _check_revision(request, raw, inv)
        if _pending_or_none():
            raise ValueError("Há uma aplicação provisória pendente; confirme ou reverta antes")
        new_state = copy.deepcopy(state)
        index, existing = _find_profile(new_state, profile_id) if profile_id else (None, None)
        if not profile_id:
            profile_id = "profile-" + secrets.token_hex(6)
            while _find_profile(new_state, profile_id)[1] is not None:
                profile_id = "profile-" + secrets.token_hex(6)
            new_state["profiles"].append({"id": profile_id, "name": name, "rows": rows})
        else:
            if existing is None:
                raise ValueError("Perfil não encontrado: " + profile_id)
            if existing.get("name") != name or existing.get("rows") != rows:
                entry = {
                    "id": "history-" + secrets.token_hex(6),
                    "profile_id": profile_id,
                    "name": str(existing.get("name", "") or ""),
                    "rows": copy.deepcopy(existing.get("rows", [])),
                }
                new_state["history"] = [entry] + list(new_state.get("history", []))
                new_state["history"] = new_state["history"][:MAX_HISTORY]
            new_state["profiles"][index] = {"id": profile_id, "name": name, "rows": rows}
        new_state["source_revision"] = inv["revision"]
        token = secrets.token_hex(18)
        expires = time.time() + TTL_SECONDS
        candidate, tree = _build_candidate(inv, rows, "apply")
        fallback, fallback_tree = _prepare_fallback(inv, state, exists)
        try:
            fresh = _inventory()
            if fresh["revision"] != inv["revision"]:
                raise ValueError("Configuração alterada durante a preparação; recarregue antes de continuar")
        except Exception:
            _cleanup_tree(tree)
            _cleanup_tree(fallback_tree)
            raise
        journal = {
            "token": token,
            "expires": expires,
            "profile_id": profile_id,
            "candidate": str(candidate),
            "tree": str(tree),
            "fallback": fallback,
            "fallback_tree": fallback_tree,
            "source_revision": inv["revision"],
            "prev_state": state,
            "prev_state_exists": exists,
            "previous_tree": str(state.get("tree", "") or ""),
        }
        try:
            _atomic_write_json(_pending_path(), journal)
            raw_new = _atomic_write_json(_state_path(), new_state)
            _spawn_watchdog(token)
            from umbriel_shortcut_runtime import activate

            activate(candidate)
        except Exception:
            try:
                if exists:
                    _atomic_write_json(_state_path(), state)
                else:
                    _unlink_file(_state_path())
                _unlink_file(_pending_path())
                _fsync_dir(_state_dir())
            finally:
                _cleanup_tree(tree)
                _cleanup_tree(fallback_tree)
            raise
        return _make_response(inv, new_state, raw_new, True,
                              message="Aplicação provisória criada; confirme dentro de 20 segundos.")


def _op_confirm(request):
    token = request.get("token")
    if not isinstance(token, str) or not token:
        raise ValueError("token obrigatório")
    with _locked():
        journal = _pending_required()
        if journal.get("token") != token:
            raise ValueError("Token de aplicação inválido ou expirado")
        state, raw, exists = _load_state()
        inv = None
        inv_error = None
        try:
            inv = _inventory()
        except Exception as exc:
            inv_error = exc
        if _already_confirmed(state, journal):
            _unlink_file(_pending_path())
            _fsync_dir(_state_dir())
            keep = [state.get("tree", ""), state.get("candidate", "")]
            for tree in (str(journal.get("previous_tree", "") or ""),
                         str(journal.get("fallback_tree", "") or "")):
                if tree and not any(_same_path(tree, item) for item in keep if item):
                    _cleanup_tree(tree, keep=keep)
            if inv is None:
                raise ValueError("Fonte original inválida: " + str(inv_error))
            return _make_response(inv, state, raw, exists, message="Aplicação já confirmada.")
        try:
            expired = time.time() >= float(journal.get("expires", 0))
        except (TypeError, ValueError):
            expired = True
        if expired:
            _rollback_locked(inv, journal)
            raise ValueError("A aplicação provisória expirou e foi revertida")
        if inv_error is not None:
            _rollback_locked(None, journal)
            raise ValueError("Fonte original inválida; aplicação revertida: " + str(inv_error))
        if inv["revision"] != journal.get("source_revision"):
            _rollback_locked(inv, journal)
            raise ValueError("Fonte original alterada durante a aplicação; alterações revertidas")
        candidate = Path(str(journal.get("candidate", "")))
        if not _usable_file(candidate):
            _rollback_locked(inv, journal)
            raise ValueError("Candidato da aplicação ausente; alterações revertidas")
        profile_id = journal.get("profile_id", "")
        _, profile = _find_profile(state, profile_id)
        if profile is None:
            _rollback_locked(inv, journal)
            raise ValueError("Perfil da aplicação ausente; alterações revertidas")
        if not _rows_match_live(profile.get("rows", []), _live_result()):
            _rollback_locked(inv, journal)
            raise ValueError("Configuração ativa diferente da aplicada; alterações revertidas")
        new_state = copy.deepcopy(state)
        new_state["active"] = profile_id
        new_state["name"] = str(profile.get("name", "") or "")
        new_state["candidate"] = str(candidate)
        new_state["tree"] = str(journal.get("tree", "") or "")
        new_state["source_revision"] = str(journal.get("source_revision", inv["revision"]))
        raw_new = _atomic_write_json(_state_path(), new_state)
        _unlink_file(_pending_path())
        _fsync_dir(_state_dir())
        keep = [new_state.get("tree", ""), new_state.get("candidate", "")]
        for tree in (str(journal.get("previous_tree", "") or ""),
                     str(journal.get("fallback_tree", "") or "")):
            if tree and not any(_same_path(tree, item) for item in keep if item):
                _cleanup_tree(tree, keep=keep)
        return _make_response(inv, new_state, raw_new, True, message="Aplicação confirmada.")


def _op_rollback(request):
    token = request.get("token")
    if not isinstance(token, str) or not token:
        raise ValueError("token obrigatório")
    with _locked():
        inv = _inventory()
        journal = _pending_required()
        if journal.get("token") != token:
            raise ValueError("Token de aplicação inválido ou expirado")
        info = _rollback_locked(inv, journal)
        state, raw, exists = _load_state()
        return _make_response(
            inv, state, raw, exists,
            message="Aplicação provisória revertida.",
            warnings_extra=info.get("warnings"),
        )


def _op_original(request):
    with _locked():
        inv = _inventory()
        state, raw, exists = _load_state()
        _check_revision(request, raw, inv)
        if _pending_or_none():
            raise ValueError("Há uma aplicação provisória pendente; confirme ou reverta antes")
        candidate, tree = _prepare_original_activation(inv)
        try:
            fresh = _inventory()
            if fresh["revision"] != inv["revision"]:
                raise ValueError("Configuração alterada durante a operação; recarregue antes de continuar")
        except Exception:
            _cleanup_tree(tree)
            raise
        new_state = copy.deepcopy(state)
        old_tree = str(state.get("tree", "") or "")
        new_state["active"] = ""
        new_state["name"] = "Original"
        new_state["candidate"] = str(candidate)
        new_state["tree"] = str(tree)
        new_state["source_revision"] = inv["revision"]
        try:
            raw_new = _atomic_write_json(_state_path(), new_state)
            from umbriel_shortcut_runtime import activate

            activate(candidate)
        except Exception:
            try:
                if exists:
                    _atomic_write_json(_state_path(), state)
                else:
                    _unlink_file(_state_path())
            finally:
                _cleanup_tree(tree)
            raise
        if old_tree and not _same_path(old_tree, tree):
            _cleanup_tree(old_tree, keep=[str(candidate), str(tree)])
        return _make_response(inv, new_state, raw_new, True,
                              message="Configuração original restaurada.")


def _op_preview(request):
    profile_id = request.get("id")
    if not isinstance(profile_id, str) or not profile_id:
        raise ValueError("id obrigatório")
    inv = _inventory()
    state, raw, exists = _load_state()
    _, profile = _find_profile(state, profile_id)
    if profile is None:
        raise ValueError("Perfil não encontrado: " + profile_id)
    return _make_response(inv, state, raw, exists, preview=profile.get("rows", []))


def _op_history(request):
    history_id = request.get("id")
    if not isinstance(history_id, str) or not history_id:
        raise ValueError("id obrigatório")
    inv = _inventory()
    state, raw, exists = _load_state()
    entry = next((item for item in state.get("history", [])
                  if isinstance(item, dict) and item.get("id") == history_id), None)
    if entry is None:
        raise ValueError("Versão de histórico não encontrada: " + history_id)
    return _make_response(inv, state, raw, exists, preview=entry.get("rows", []))


def _op_import(request):
    path_value = request.get("path")
    if not isinstance(path_value, str) or not path_value:
        raise ValueError("path obrigatório")
    from umbriel_shortcut_import import import_file

    imported = import_file(Path(path_value))
    normalized = _normalize_rows(imported)
    inv = _inventory()
    state, raw, exists = _load_state()
    return _make_response(inv, state, raw, exists, preview=normalized)


def _exclusive_export(path_value, payload):
    path = Path(path_value)
    if not path.is_absolute():
        path = Path.cwd() / path
    if path.is_symlink() or path.exists():
        raise ValueError("Exportação não sobrescreve arquivo existente ou link simbólico: " + str(path))
    try:
        resolved = path.resolve(strict=False)
        if resolved == _master().resolve(strict=False):
            raise ValueError("Exportação não pode substituir a configuração original")
        if resolved == _state_dir().resolve(strict=False) or _state_dir().resolve(strict=False) in resolved.parents:
            raise ValueError("Exportação não pode escrever no diretório de estado do Shortcuts Studio")
    except OSError:
        pass
    if not path.parent.is_dir():
        raise ValueError("Diretório de destino não existe: " + str(path.parent))
    data = (json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode("utf-8")
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
    try:
        fd = os.open(str(path), flags, 0o600)
    except FileExistsError as exc:
        raise ValueError("Exportação não sobrescreve arquivo existente ou link simbólico: " + str(path)) from exc
    except OSError as exc:
        raise ValueError("Não foi possível criar exportação exclusiva: " + str(exc)) from exc
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        _fsync_dir(path.parent)
    except Exception:
        try:
            os.close(fd)
        except OSError:
            pass
        try:
            path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def _op_export(request):
    path_value = request.get("path")
    if not isinstance(path_value, str) or not path_value:
        raise ValueError("path obrigatório")
    name = request.get("name", "")
    if not isinstance(name, str):
        raise ValueError("name inválido")
    rows = _normalize_rows(request.get("rows"))
    _validate_rows(rows)
    inv = _inventory()
    state, raw, exists = _load_state()
    _exclusive_export(path_value, {"version": 1, "name": name, "rows": rows})
    return _make_response(inv, state, raw, exists, message="Perfil exportado.")


def _op_delete(request):
    profile_id = request.get("id")
    if not isinstance(profile_id, str) or not profile_id:
        raise ValueError("id obrigatório")
    with _locked():
        inv = _inventory()
        state, raw, exists = _load_state()
        _check_revision(request, raw, inv)
        if _pending_or_none():
            raise ValueError("Há uma aplicação provisória pendente; confirme ou reverta antes")
        index, profile = _find_profile(state, profile_id)
        if profile is None:
            raise ValueError("Perfil não encontrado: " + profile_id)
        if state.get("active") == profile_id:
            raise ValueError("Não é possível excluir o perfil ativo; restaure o original antes")
        new_state = copy.deepcopy(state)
        del new_state["profiles"][index]
        new_state["history"] = [item for item in new_state.get("history", [])
                                if not (isinstance(item, dict) and item.get("profile_id") == profile_id)]
        raw_new = _atomic_write_json(_state_path(), new_state)
        return _make_response(inv, new_state, raw_new, True, message="Perfil excluído.")


def _op_resume(request):
    with _locked():
        journal = _pending_or_none()
        try:
            inv = _inventory()
        except Exception as exc:
            if journal:
                state, raw, exists = _load_state()
                if _already_confirmed(state, journal):
                    _unlink_file(_pending_path())
                    _fsync_dir(_state_dir())
                else:
                    _rollback_locked(None, journal)
            raise ValueError("Fonte original inválida: " + str(exc))
        state, raw, exists = _load_state()
        warnings = []
        message = None
        rolled_back = False
        journal = _pending_or_none()
        if journal:
            if _already_confirmed(state, journal):
                _unlink_file(_pending_path())
                _fsync_dir(_state_dir())
                keep = [state.get("tree", ""), state.get("candidate", "")]
                for tree in (str(journal.get("previous_tree", "") or ""),
                             str(journal.get("fallback_tree", "") or "")):
                    if tree and not any(_same_path(tree, item) for item in keep if item):
                        _cleanup_tree(tree, keep=keep)
                journal = None
            else:
                try:
                    expired = time.time() >= float(journal.get("expires", 0))
                except (TypeError, ValueError):
                    expired = True
                if expired:
                    info = _rollback_locked(inv, journal)
                    warnings.extend(info.get("warnings") or [])
                    message = "Aplicação provisória expirada foi revertida."
                    journal = None
                    rolled_back = True
                elif inv["revision"] != journal.get("source_revision"):
                    info = _rollback_locked(inv, journal)
                    warnings.extend(info.get("warnings") or [])
                    warnings.append("Fonte original alterada; aplicação pendente revertida sem reativação.")
                    message = "Fonte original alterada; aplicação pendente revertida."
                    journal = None
                    rolled_back = True
                else:
                    profile_id = journal.get("profile_id", "")
                    _, profile = _find_profile(state, profile_id)
                    if profile is None:
                        info = _rollback_locked(inv, journal)
                        warnings.extend(info.get("warnings") or [])
                        journal = None
                        rolled_back = True
                    else:
                        candidate = str(journal.get("candidate", "") or "")
                        if not _usable_file(candidate):
                            normalized = _normalize_rows(profile.get("rows", []))
                            _validate_rows(normalized)
                            built, tree = _build_candidate(inv, normalized, "resume")
                            journal = copy.deepcopy(journal)
                            journal["candidate"] = str(built)
                            journal["tree"] = str(tree)
                            _atomic_write_json(_pending_path(), journal)
                            candidate = built
                        try:
                            from umbriel_shortcut_runtime import activate

                            activate(Path(candidate))
                            _spawn_watchdog(journal["token"])
                            return _make_response(
                                inv, state, raw, exists,
                                message="Aplicação provisória retomada.",
                                warnings_extra=warnings,
                            )
                        except Exception as exc:
                            try:
                                info = _rollback_locked(inv, journal)
                                warnings.extend(info.get("warnings") or [])
                                warnings.append("Falha ao retomar aplicação pendente: " + str(exc))
                                message = "Aplicação pendente revertida após falha na retomada."
                            except Exception as rollback_exc:
                                warnings.append("Falha ao reverter aplicação pendente: " + str(rollback_exc))
                            journal = None
                            rolled_back = True
                state, raw, exists = _load_state()
        if not journal and not rolled_back:
            active = state.get("active", "")
            _, profile = _find_profile(state, active) if active else (None, None)
            if active and profile is not None:
                if exists and state.get("source_revision") == inv["revision"]:
                    candidate = str(state.get("candidate", "") or "")
                    if not _usable_file(candidate):
                        normalized = _normalize_rows(profile.get("rows", []))
                        _validate_rows(normalized)
                        built, tree = _build_candidate(inv, normalized, "resume")
                        new_state = copy.deepcopy(state)
                        new_state["candidate"] = str(built)
                        new_state["tree"] = str(tree)
                        raw = _atomic_write_json(_state_path(), new_state)
                        state = new_state
                        candidate = str(built)
                    from umbriel_shortcut_runtime import activate

                    activate(Path(candidate))
                    message = "Perfil ativo restaurado."
                else:
                    warnings.append("Fonte original alterada desde o perfil ativo; perfil não foi reativado automaticamente.")
                    message = "Fonte original alterada; perfil mantido sem reativação."
            elif active:
                warnings.append("Perfil ativo não encontrado no estado; usando configuração original.")
        return _make_response(inv, state, raw, exists, message=message, warnings_extra=warnings)


def _watchdog_fire(token):
    with _locked():
        journal = _pending_or_none()
        if not journal or journal.get("token") != token:
            return False
        state, raw, exists = _load_state()
        if _already_confirmed(state, journal):
            _unlink_file(_pending_path())
            _fsync_dir(_state_dir())
            keep = [state.get("tree", ""), state.get("candidate", "")]
            for tree in (str(journal.get("previous_tree", "") or ""),
                         str(journal.get("fallback_tree", "") or "")):
                if tree and not any(_same_path(tree, item) for item in keep if item):
                    _cleanup_tree(tree, keep=keep)
            return True
        try:
            expired = time.time() >= float(journal.get("expires", 0))
        except (TypeError, ValueError):
            expired = True
        if not expired:
            return False
        try:
            inv = _inventory()
        except Exception:
            inv = None
        _rollback_locked(inv, journal)
        return True


def _watchdog_main(token):
    while True:
        journal = _pending_or_none()
        if not journal or journal.get("token") != token:
            return 0
        try:
            expires = float(journal.get("expires", 0))
        except (TypeError, ValueError):
            expires = 0
        remaining = expires - time.time()
        if remaining <= 0:
            try:
                _watchdog_fire(token)
            except Exception:
                return 1
            return 0
        time.sleep(min(0.5, remaining))


def run_request(request):
    if not isinstance(request, dict):
        raise ValueError("Requisição JSON deve ser um objeto")
    op = request.get("op")
    if not isinstance(op, str) or not op:
        raise ValueError("op obrigatório")
    handlers = {
        "status": _op_status,
        "resume": _op_resume,
        "apply": _op_apply,
        "confirm": _op_confirm,
        "rollback": _op_rollback,
        "original": _op_original,
        "preview": _op_preview,
        "history": _op_history,
        "import": _op_import,
        "export": _op_export,
        "delete": _op_delete,
    }
    handler = handlers.get(op)
    if handler is None:
        raise ValueError("Operação desconhecida: " + op)
    return handler(request)


def main():
    if len(sys.argv) >= 3 and sys.argv[1] == "__watchdog__":
        try:
            return _watchdog_main(sys.argv[2])
        except Exception:
            return 1
    try:
        raw = sys.stdin.read()
        if not raw.strip():
            raise ValueError("Requisição JSON vazia")
        request = json.loads(raw)
        response = run_request(request)
        sys.stdout.write(json.dumps(response, ensure_ascii=False) + "\n")
        return 0
    except Exception as exc:
        message = str(exc) or exc.__class__.__name__
        sys.stderr.write(message + "\n")
        return 1


if __name__ == "__main__":
    sys.exit(main())
