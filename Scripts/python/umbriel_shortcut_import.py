#!/usr/bin/env python3
"""Read Umbriel keybind sources and import shortcuts from external formats.

Read-only, stdlib only, bounded regular files. Never executes anything.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import stat
import tomllib

import umbriel_keybinds as binds
from umbriel_actions import ACTION_RE

MAX_BYTES = 1024 * 1024
MAX_FILES = 256
MAX_DEPTH = 24

LAUNCHER_SHELLS = {
    "rofi", "wofi", "fuzzel", "dmenu", "bemenu", "tofi", "walker", "anyrun",
    "lemonade", "wofi-emoji", "anyrun-wayland",
}

CAPTURE_COMMANDS = {
    "grim", "slurp", "flameshot", "spectacle", "scrot", "maim", "wf-recorder",
    "wl-screenrec", "wayshot", "hyprshot", "swappy", "satty", "wl-copy",
}
MEDIA_COMMANDS = {
    "playerctl", "mpv", "vlc", "pactl", "pamixer", "wpctl", "amixer",
    "alsamixer", "pavucontrol", "spotify", "rhythmbox", "cmus", "ncmpcpp", "mpc",
}
APP_COMMANDS = {
    "kitty", "alacritty", "foot", "wezterm", "konsole", "gnome-terminal",
    "xfce4-terminal", "xterm", "xdg-open", "luciole", "thunar", "nautilus", "dolphin",
    "nemo", "pcmanfm", "firefox", "chromium", "google-chrome", "code", "codium",
    "vivaldi", "brave", "librewolf", "obsidian", "emacs", "neovim", "nvim", "vim",
}
SHELL_WRAPPERS = {"sh", "bash", "zsh", "fish", "dash", "env", "setsid", "nohup"}


def _stable_id(prefix, *parts):
    digest = hashlib.sha256("\0".join(parts).encode("utf-8")).hexdigest()[:12]
    return prefix + "." + digest


def _make_row(**fields):
    row = {
        "id": fields["id"],
        "label": fields["label"],
        "category": fields["category"],
        "chord": fields["chord"],
        "type": fields["type"],
        "action": fields["action"],
        "enabled": bool(fields.get("enabled", True)),
        "source": fields["source"],
        "custom": bool(fields.get("custom", False)),
        "favorite": bool(fields.get("favorite", False)),
        "repeat": bool(fields.get("repeat", False)),
        "release": fields.get("release", "") or "",
        "submap": fields.get("submap", "") or "",
        "allow_when_locked": bool(fields.get("allow_when_locked", False)),
        "allow_when_inhibited": bool(fields.get("allow_when_inhibited", False)),
        "cooldown_ms": int(fields.get("cooldown_ms", 0) or 0),
        "compact": bool(fields.get("compact", False)),
    }
    if fields.get("issue"):
        row["issue"] = str(fields["issue"])
    if fields.get("conversion"):
        row["conversion"] = str(fields["conversion"])
    if fields.get("review"):
        row["review"] = True
    return row


def _catalog_row(entry):
    return _make_row(
        id=entry["id"], label=entry["label"], category=entry["category"],
        chord=entry["chord"], type=entry["type"], action=entry["action"],
        source="catalog", custom=False, favorite=False,
        repeat=entry.get("repeat", False), release=entry.get("release", ""),
        submap=entry.get("submap", ""),
        allow_when_locked=entry.get("allow_when_locked", False),
        allow_when_inhibited=entry.get("allow_when_inhibited", False),
        cooldown_ms=entry.get("cooldown_ms", 0), compact=False,
    )


def catalog_rows():
    """Return the canonical catalogue as full contract Row dicts."""
    return [_catalog_row(entry) for entry in binds.CATALOG]


_CATALOG_IDS = {entry["id"] for entry in binds.CATALOG}
_CATALOG_BY_BIND = {
    (entry.get("submap", ""), entry["chord"], entry["type"], entry["action"]):
        entry["id"]
    for entry in binds.CATALOG
}
_CATALOG_BY_ID = {entry["id"]: entry for entry in binds.CATALOG}
_CATEGORY_BY_ACTION = {}
for _entry in binds.CATALOG:
    _action = _entry["action"]
    _token = _action.split(" ", 1)[0]
    _CATEGORY_BY_ACTION.setdefault((_entry["type"], _action), _entry["category"])
    _CATEGORY_BY_ACTION.setdefault((_entry["type"], _token), _entry["category"])


def _catalog_match(submap, chord, kind, action):
    return _CATALOG_BY_BIND.get((submap, chord, kind, action))


def _read_regular(path, *, required=True):
    try:
        info = path.lstat()
    except FileNotFoundError:
        if required:
            raise ValueError("Arquivo obrigatório ausente: " + str(path))
        return None
    if stat.S_ISLNK(info.st_mode) or not stat.S_ISREG(info.st_mode):
        raise ValueError("Arquivo não regular recusado: " + str(path))
    if info.st_size > MAX_BYTES:
        raise ValueError("Arquivo grande demais: " + str(path))
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as error:
        raise ValueError("Não foi possível ler " + str(path) + ": " + str(error))


def _absolute(path):
    return Path(os.path.normpath(os.path.abspath(str(path))))


def _hydra_ipc(command):
    try:
        tokens = shlex.split(command)
    except ValueError:
        return ""
    if (len(tokens) == 7 and tokens[0] == "qs" and tokens[1] == "-c"
            and tokens[2] == "hydra-shell" and tokens[3] == "ipc"
            and tokens[4] == "call"):
        target, method = tokens[5], tokens[6]
        if target in binds.IPC and method in binds.IPC[target]:
            return target + " " + method
    return ""


def _conversion(command):
    try:
        tokens = shlex.split(command)
    except ValueError:
        return ""
    if not tokens:
        return ""
    argv0 = Path(tokens[0]).name
    lowered = [token.lower() for token in tokens]
    if argv0 == "qs" or "noctalia" in argv0.lower() or any("noctalia" in t for t in lowered):
        for index in range(len(tokens) - 3):
            if tokens[index] == "ipc" and tokens[index + 1] == "call":
                target, method = tokens[index + 2], tokens[index + 3]
                if target in binds.IPC and method in binds.IPC[target]:
                    return target + " " + method
    if argv0 in LAUNCHER_SHELLS:
        if any("clipboard" in token or token == "cliphist" for token in lowered):
            return "launcher clipboard"
        return "launcher toggle"
    if argv0 in ("swaylock", "hyprlock", "gtklock", "waylock"):
        return "lockScreen lock"
    if argv0 in ("wlogout", "nwgbar"):
        return "sessionMenu toggle"
    return ""


def _classify_command(command):
    ipc = _hydra_ipc(command)
    if ipc:
        return "hydra", ipc, "", False, ""
    return "command", command, _conversion(command), True, ""


def _classify_umbriel_action(action):
    if not isinstance(action, str) or not action.strip():
        raise ValueError("Ação de atalho vazia ou inválida")
    if action.startswith("spawn "):
        command = action[len("spawn "):]
        if not command.strip():
            raise ValueError("Comando de atalho vazio")
        return _classify_command(command)
    if ACTION_RE.fullmatch(action):
        return "umbriel", action, "", False, ""
    return "command", action, "", True, "Ação Umbriel inválida: " + action


def _needs_review(kind, action, release):
    if kind == "command":
        return True
    if isinstance(release, str) and release.strip():
        return True
    if isinstance(action, str):
        stripped = action.lstrip()
        if stripped == "spawn" or stripped.startswith("spawn "):
            return True
    return False


def _command_tokens(action):
    try:
        tokens = shlex.split(action)
    except ValueError:
        tokens = action.split()
    return tokens if tokens else []


def _action_category(kind, action, conversion=""):
    action = action if isinstance(action, str) else ""
    if kind == "hydra":
        token = action.split(" ", 1)[0]
        return (_CATEGORY_BY_ACTION.get(("hydra", action))
                or _CATEGORY_BY_ACTION.get(("hydra", token))
                or "Hydra")
    if kind == "umbriel":
        token = action.split(" ", 1)[0]
        category = (_CATEGORY_BY_ACTION.get(("umbriel", action))
                    or _CATEGORY_BY_ACTION.get(("umbriel", token)))
        if category:
            return category
        if token.startswith("workspace-") or token.startswith("window-move-to-workspace"):
            return "Workspaces"
        if token.startswith("window-focus-") or token.startswith("focus-"):
            return "Foco"
        if token.startswith(("window-", "column-move-")):
            return "Janelas"
        return "Umbriel"
    if conversion:
        if conversion.startswith("launcher"):
            return "Aplicativos"
        if conversion.startswith(("lockScreen", "sessionMenu")):
            return "Hydra"
        if conversion.startswith("screenToolkit"):
            return "Captura"
        if conversion.startswith(("volume", "brightness", "media")):
            return "Mídia"
        if conversion.startswith("workspace-") or conversion.startswith("scratchpad-"):
            return "Umbriel"
        if conversion.startswith("window-"):
            return "Janelas"
    tokens = _command_tokens(action)
    if not tokens:
        return "Personalizados"
    argv0 = Path(tokens[0]).name.lower()
    if argv0 in CAPTURE_COMMANDS or "screenshot" in argv0 or argv0.startswith("grim"):
        return "Captura"
    if argv0 in MEDIA_COMMANDS:
        return "Mídia"
    if argv0 in LAUNCHER_SHELLS or argv0 in APP_COMMANDS:
        return "Aplicativos"
    if argv0 in SHELL_WRAPPERS:
        return "Personalizados"
    return "Aplicativos"


def _default_label(action):
    text = action.strip() or "Atalho importado"
    return text if len(text) <= 60 else text[:57] + "..."


def _row_from_source(*, source, submap, chord, kind, action, label="", category="",
                     conversion="", review=False, issue="", enabled=True,
                     custom=None, favorite=False, repeat=False, release="",
                     allow_when_locked=False, allow_when_inhibited=False,
                     cooldown_ms=0, compact=False, explicit_id="", prefix="import"):
    if explicit_id:
        row_id = explicit_id
    else:
        matched = _catalog_match(submap, chord, kind, action) if enabled and chord else None
        if matched:
            row_id = matched
        else:
            row_id = _stable_id(prefix, submap, chord, kind, action)
    catalog_entry = _CATALOG_BY_ID.get(row_id)
    if catalog_entry:
        label = label or catalog_entry["label"]
        category = category or catalog_entry["category"]
    label = label or _default_label(action)
    category = category or _action_category(kind, action, conversion)
    if custom is None:
        custom = row_id not in _CATALOG_IDS
    return _make_row(
        id=row_id, label=label, category=category, chord=chord, type=kind,
        action=action, enabled=enabled, source=source, custom=custom,
        favorite=favorite, repeat=repeat, release=release, submap=submap,
        allow_when_locked=allow_when_locked,
        allow_when_inhibited=allow_when_inhibited,
        cooldown_ms=cooldown_ms, compact=compact, issue=issue,
        conversion=conversion, review=review,
    )


def _split_submap_key(raw):
    value = raw.strip()
    if value.startswith("submap["):
        end = value.find("],")
        if end != -1:
            return value[7:end], value[end + 2:].strip()
    return "", value


def _toml_keybind_options(value, key_scope, source, raw_key):
    if isinstance(value, str):
        return value, {"compact": True, "repeat": True, "release": "",
                       "submap": key_scope, "locked": False, "inhibited": False,
                       "cooldown": 0}
    if isinstance(value, dict):
        action = value.get("action")
        if not isinstance(action, str):
            raise ValueError("Ação ausente em " + source + " para " + raw_key)
        repeat = value.get("repeat", False)
        if type(repeat) is not bool:
            raise ValueError("repeat inválido em " + source)
        release = value.get("release", "")
        if not isinstance(release, str):
            raise ValueError("release inválido em " + source)
        submap = value.get("submap", key_scope)
        if not isinstance(submap, str):
            raise ValueError("submap inválido em " + source)
        cooldown = value.get("cooldown_ms", 0)
        if type(cooldown) is not int or not 0 <= cooldown <= 3600000:
            raise ValueError("cooldown_ms inválido em " + source)
        return action, {
            "compact": bool(value.get("compact", False)), "repeat": repeat,
            "release": release, "submap": submap,
            "locked": bool(value.get("allow_when_locked", False)),
            "inhibited": bool(value.get("allow_when_inhibited", False)),
            "cooldown": cooldown,
        }
    raise ValueError("Valor de atalho inválido em " + source + " para " + raw_key)


def _toml_keybinds(data, source, imported=True):
    table = data.get("keybinds", {})
    if not isinstance(table, dict):
        raise ValueError("[keybinds] inválido em " + source)
    rows = []
    for raw_key, value in table.items():
        if not isinstance(raw_key, str):
            raise ValueError("Tecla inválida em " + source)
        key_scope, raw_chord = _split_submap_key(raw_key)
        raw_action = value if isinstance(value, str) else (
            value.get("action") if isinstance(value, dict) else None)
        raw_action = raw_action if isinstance(raw_action, str) else ""
        try:
            action, opts = _toml_keybind_options(value, key_scope, source, raw_key)
            submap = binds.validate_submap(opts["submap"])
            canonical = binds.chord(raw_chord)
            binds.validate_release(opts["release"], canonical)
            kind, normalized_action, conversion, review, issue = _classify_umbriel_action(action)
        except ValueError as error:
            rows.append(_row_from_source(
                source=source, submap=key_scope, chord="",
                kind="command" if imported else "umbriel",
                action=raw_action or raw_key, enabled=False, issue=str(error),
                review=imported and _needs_review("command", raw_action, ""),
                prefix="bind"))
            continue
        if imported:
            review = review or _needs_review(kind, normalized_action, opts["release"])
        else:
            review = False
        rows.append(_row_from_source(
            source=source, submap=submap, chord=canonical, kind=kind,
            action=normalized_action, conversion=conversion, review=review,
            issue=issue, repeat=opts["repeat"], release=opts["release"],
            compact=opts["compact"], allow_when_locked=opts["locked"],
            allow_when_inhibited=opts["inhibited"],
            cooldown_ms=opts["cooldown"], prefix="bind"))
    return rows


def _normalize_mod(value):
    if isinstance(value, str) and value.strip().lower() == "alt":
        return "Alt"
    return "Super"


def _mod_from_toml(data):
    for section, names in (("input", ("mod", "mod_key", "mod-key")),
                           ("general", ("mod", "mod_key"))):
        table = data.get(section)
        if isinstance(table, dict):
            for name in names:
                if name in table:
                    return _normalize_mod(table[name])
    return None


def _inventory_scan(path, required, stack, visited, state, warnings):
    absolute = _absolute(path)
    if absolute in stack:
        raise ValueError("Ciclo de includes detectado: " + str(absolute))
    if absolute in visited:
        return
    if len(visited) >= MAX_FILES:
        raise ValueError("Limite de arquivos include excedido")
    text = _read_regular(absolute, required=required)
    if text is None:
        warnings.append("Arquivo ausente: " + str(absolute))
        return
    try:
        data = tomllib.loads(text)
    except tomllib.TOMLDecodeError as error:
        raise ValueError("TOML inválido em " + str(absolute) + ": " + str(error))
    visited.add(absolute)
    state["sources"][absolute] = text
    mod = _mod_from_toml(data)
    if mod and state["mod"] is None:
        state["mod"] = mod
    state["original"].extend(_toml_keybinds(data, str(absolute), imported=False))
    includes = data.get("include", {})
    if not isinstance(includes, dict):
        raise ValueError("Tabela [include] inválida em " + str(absolute))
    required_files = includes.get("files", [])
    optional = includes.get("optional", {})
    if not isinstance(required_files, list) or not isinstance(optional, dict):
        raise ValueError("Declaração [include] inválida em " + str(absolute))
    optional_files = optional.get("files", [])
    if not isinstance(optional_files, list):
        raise ValueError("Include opcional inválido em " + str(absolute))
    entries = []
    for entry, needed in [(item, True) for item in required_files] + \
                         [(item, False) for item in optional_files]:
        if not isinstance(entry, str) or not entry.strip():
            raise ValueError("Caminho de include inválido em " + str(absolute))
        expanded = os.path.expandvars(os.path.expanduser(entry))
        target = Path(expanded)
        if not target.is_absolute():
            target = absolute.parent / target
        entries.append((_absolute(target), needed))
    if len(stack) >= MAX_DEPTH:
        raise ValueError("Profundidade de includes excedida em " + str(absolute))
    stack.add(absolute)
    try:
        for target, needed in entries:
            _inventory_scan(target, needed, stack, visited, state, warnings)
    finally:
        stack.remove(absolute)


def inventory(master: Path) -> dict:
    """Snapshot the active Umbriel keybind sources without mutating anything."""
    master = _absolute(Path(master))
    state = {"sources": {}, "original": [], "mod": None, "warnings": []}
    _inventory_scan(master, False, set(), set(), state, state["warnings"])
    digest = hashlib.sha256()
    for path in sorted(state["sources"], key=str):
        digest.update(str(path).encode("utf-8"))
        digest.update(b"\0")
        digest.update(state["sources"][path].encode("utf-8"))
        digest.update(b"\0")
    return {
        "original": state["original"],
        "revision": digest.hexdigest(),
        "mod": state["mod"] or "Super",
        "warnings": state["warnings"],
        "sources": state["sources"],
    }


def _import_toml(text, path):
    try:
        data = tomllib.loads(text)
    except tomllib.TOMLDecodeError as error:
        raise ValueError("TOML inválido em " + str(path) + ": " + str(error))
    return _toml_keybinds(data, str(_absolute(path)))


def _portable_row(item, path, source):
    if not isinstance(item, dict):
        raise ValueError("Linha inválida em " + source)
    explicit_id = item.get("id")
    if not isinstance(explicit_id, str) or not explicit_id.strip():
        explicit_id = ""
    enabled = item.get("enabled", True)
    if type(enabled) is not bool:
        raise ValueError("enabled inválido em " + source)
    raw_chord = item.get("chord", "")
    if raw_chord is None:
        raw_chord = ""
    if not isinstance(raw_chord, str):
        raise ValueError("chord inválido em " + source)
    if raw_chord.strip():
        canonical = binds.chord(raw_chord)
    else:
        canonical = ""
    if not canonical and enabled:
        raise ValueError("Atalho sem chord deve estar desativado em " + source)
    kind = item.get("type")
    action = item.get("action")
    if not isinstance(action, str) or not action.strip():
        raise ValueError("Ação inválida em " + source)
    if "\n" in action or "\r" in action:
        raise ValueError("Ação com quebra de linha em " + source)
    kind_issue = ""
    if kind == "hydra":
        parts = action.split(" ")
        if len(parts) != 2 or parts[0] not in binds.IPC or parts[1] not in binds.IPC[parts[0]]:
            raise ValueError("IPC Hydra desconhecido em " + source + ": " + action)
    elif kind == "umbriel":
        if not ACTION_RE.fullmatch(action):
            raise ValueError("Ação Umbriel inválida em " + source + ": " + action)
    elif kind == "command":
        if not action.strip():
            raise ValueError("Comando vazio em " + source)
    else:
        kind_issue = "Tipo inválido em " + source + ": " + str(kind)
    submap = item.get("submap", "")
    if not isinstance(submap, str):
        raise ValueError("submap inválido em " + source)
    submap = binds.validate_submap(submap)
    release = item.get("release", "")
    if not isinstance(release, str):
        raise ValueError("release inválido em " + source)
    binds.validate_release(release, canonical)
    cooldown = item.get("cooldown_ms", 0)
    if type(cooldown) is not int or not 0 <= cooldown <= 3600000:
        raise ValueError("cooldown_ms inválido em " + source)
    location = str(_absolute(path))
    if not explicit_id:
        explicit_id = _stable_id("import", submap, canonical, kind, action)
    label = item.get("label") if isinstance(item.get("label"), str) else ""
    category = item.get("category") if isinstance(item.get("category"), str) else ""
    conversion = item.get("conversion") if isinstance(item.get("conversion"), str) else ""
    issue = item.get("issue") if isinstance(item.get("issue"), str) else ""
    if kind_issue:
        return _row_from_source(
            source=location, submap=submap, chord=canonical, kind="command",
            action=action, label=label, category=category, conversion=conversion,
            enabled=False, issue=kind_issue, review=True, custom=True,
            favorite=bool(item.get("favorite", False)),
            repeat=bool(item.get("repeat", False)), release=release,
            allow_when_locked=bool(item.get("allow_when_locked", False)),
            allow_when_inhibited=bool(item.get("allow_when_inhibited", False)),
            cooldown_ms=cooldown, compact=bool(item.get("compact", False)),
            explicit_id=explicit_id,
        )
    review = item.get("review") is True or _needs_review(kind, action, release)
    custom = item.get("custom") if type(item.get("custom")) is bool else None
    return _row_from_source(
        source=location, submap=submap, chord=canonical, kind=kind, action=action,
        label=label, category=category, conversion=conversion, review=review,
        issue=issue, enabled=enabled,
        custom=custom if custom is not None else (explicit_id not in _CATALOG_IDS),
        favorite=bool(item.get("favorite", False)),
        repeat=bool(item.get("repeat", False)), release=release,
        allow_when_locked=bool(item.get("allow_when_locked", False)),
        allow_when_inhibited=bool(item.get("allow_when_inhibited", False)),
        cooldown_ms=cooldown, compact=bool(item.get("compact", False)),
        explicit_id=explicit_id,
    )


def _legacy_rows(data, path):
    try:
        state = binds.migrate_state(data)
        validated = binds.validate_state(state)
    except ValueError as error:
        raise ValueError("Estado legado inválido em " + str(path) + ": " + str(error))
    source = str(_absolute(path))
    rows = []
    for item in validated:
        kind = item.get("type")
        action = item.get("action", "")
        chord = binds.chord(item.get("chord", ""))
        row_id = item.get("id", "")
        release = item.get("release", "")
        review = _needs_review(kind, action, release)
        rows.append(_row_from_source(
            source=source, submap=item.get("submap", ""), chord=chord,
            kind=kind, action=action,
            label=item.get("label", ""), category=item.get("category", ""),
            review=review, repeat=bool(item.get("repeat", False)),
            release=release,
            allow_when_locked=bool(item.get("allow_when_locked", False)),
            allow_when_inhibited=bool(item.get("allow_when_inhibited", False)),
            cooldown_ms=item.get("cooldown_ms", 0),
            compact=bool(item.get("compact", False)),
            custom=row_id not in _CATALOG_IDS, explicit_id=row_id,
        ))
    return rows


def _import_json(text, path):
    try:
        data = json.loads(text)
    except json.JSONDecodeError as error:
        raise ValueError("JSON inválido em " + str(path) + ": " + str(error))
    source = str(_absolute(path))
    if not isinstance(data, dict):
        raise ValueError("Formato JSON de atalhos inválido em " + str(path))
    if data.get("version") == 1 and isinstance(data.get("rows"), list):
        rows = []
        for item in data["rows"]:
            rows.append(_portable_row(item, path, source))
        return rows
    if isinstance(data.get("overrides"), dict) and isinstance(data.get("custom"), list):
        return _legacy_rows(data, path)
    raise ValueError("Formato JSON de atalhos não reconhecido em " + str(path))


def _kdl_tokens(text):
    tokens = []
    i = 0
    n = len(text)
    while i < n:
        char = text[i]
        if char in " \t\r":
            i += 1
            continue
        if char == "\n":
            tokens.append("\n")
            i += 1
            continue
        if char == "/" and i + 1 < n and text[i + 1] == "/":
            end = text.find("\n", i)
            i = n if end < 0 else end
            continue
        if char == "/" and i + 1 < n and text[i + 1] == "*":
            end = text.find("*/", i + 2)
            if end < 0:
                raise ValueError("Comentário KDL não fechado")
            i = end + 2
            continue
        if char in "{};=":
            tokens.append(char)
            i += 1
            continue
        if char == '"':
            i += 1
            buf = []
            closed = False
            while i < n:
                ch = text[i]
                if ch == '"':
                    i += 1
                    closed = True
                    break
                if ch == "\\":
                    i += 1
                    if i >= n:
                        raise ValueError("String KDL inválida")
                    esc = text[i]
                    mapping = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\", "/": "/"}
                    if esc in mapping:
                        buf.append(mapping[esc])
                        i += 1
                    elif esc == "u" and i + 1 < n and text[i + 1] == "{":
                        end = text.find("}", i + 2)
                        if end < 0:
                            raise ValueError("Escape KDL inválido")
                        try:
                            buf.append(chr(int(text[i + 2:end], 16)))
                        except ValueError:
                            raise ValueError("Escape KDL inválido")
                        i = end + 1
                    else:
                        buf.append(esc)
                        i += 1
                else:
                    buf.append(ch)
                    i += 1
            if not closed:
                raise ValueError("String KDL não fechada")
            tokens.append(("str", "".join(buf)))
            continue
        end = i
        while end < n and text[end] not in " \t\r\n{};=":
            if text[end] == "/" and end + 1 < n and text[end + 1] in "/*":
                break
            end += 1
        if end == i:
            raise ValueError("Token KDL inválido")
        tokens.append(("bare", text[i:end]))
        i = end
    return tokens


def _kdl_value(token):
    if isinstance(token, tuple):
        value = token[1]
        if token[0] == "bare":
            if value == "true":
                return True
            if value == "false":
                return False
            if re.fullmatch(r"-?\d+", value):
                return int(value)
        return value
    raise ValueError("Valor KDL inválido")


class _KdlParser:
    def __init__(self, tokens):
        self.tokens = tokens
        self.index = 0

    def at_end(self):
        return self.index >= len(self.tokens)

    def peek(self):
        return self.tokens[self.index] if self.index < len(self.tokens) else None

    def parse_nodes(self, until_brace=False):
        nodes = []
        while self.index < len(self.tokens):
            token = self.peek()
            if token in ("\n", ";"):
                self.index += 1
                continue
            if token == "}":
                if not until_brace:
                    raise ValueError("Bloco KDL inesperado")
                self.index += 1
                return nodes
            nodes.append(self.parse_node())
        if until_brace:
            raise ValueError("Bloco KDL não fechado")
        return nodes

    def parse_node(self):
        token = self.peek()
        if not isinstance(token, tuple) or token[0] != "bare":
            raise ValueError("Nó KDL inválido")
        node = {"name": token[1], "args": [], "props": {}, "children": []}
        self.index += 1
        while self.index < len(self.tokens):
            token = self.peek()
            if token in ("\n", ";"):
                self.index += 1
                break
            if token == "}":
                break
            if token == "{":
                self.index += 1
                node["children"] = self.parse_nodes(True)
                continue
            if isinstance(token, tuple):
                if self.index + 1 < len(self.tokens) and self.tokens[self.index + 1] == "=":
                    if token[0] != "bare":
                        raise ValueError("Propriedade KDL inválida")
                    self.index += 2
                    if self.at_end():
                        raise ValueError("Propriedade KDL sem valor")
                    node["props"][token[1]] = _kdl_value(self.peek())
                    self.index += 1
                    continue
                node["args"].append(_kdl_value(token))
                self.index += 1
                continue
            raise ValueError("Sintaxe KDL inválida")
        return node


def _niri_chord(raw):
    value = raw.strip()
    replacements = {
        "WheelScrollDown": "WheelDown", "WheelScrollUp": "WheelUp",
        "WheelScrollLeft": "WheelLeft", "WheelScrollRight": "WheelRight",
        "Page_Up": "Prior", "Page_Down": "Next",
    }
    for old, new in replacements.items():
        value = value.replace(old, new)
    return binds.chord(value)


def _niri_action(node):
    name = node["name"]
    args = [str(arg) for arg in node["args"]]
    if name in ("spawn", "spawn-sh"):
        if name == "spawn":
            if not args:
                return "command", "", "", True, "spawn sem comando"
            command = shlex.join(args)
        else:
            if not args or not args[0].strip():
                return "command", "", "", True, "spawn-sh sem comando"
            command = args[0]
        return _classify_command(command)
    simple = {
        "close-window": "window-close",
        "focus-column-left": "window-focus-left",
        "focus-column-right": "window-focus-right",
        "focus-window-up": "window-focus-up",
        "focus-window-down": "window-focus-down",
        "focus-column-or-monitor-left": "window-focus-left",
        "focus-column-or-monitor-right": "window-focus-right",
        "move-column-left": "column-move-left",
        "move-column-right": "column-move-right",
        "move-window-up": "window-move-up",
        "move-window-down": "window-move-down",
        "toggle-window-floating": "window-toggle-floating",
        "toggle-column-maximized": "window-toggle-maximize",
        "maximize-column": "window-toggle-maximize",
        "fullscreen-window": "window-toggle-fullscreen",
        "toggle-overview": "overview-toggle",
        "focus-workspace-up": "workspace-previous",
        "focus-workspace-down": "workspace-next",
        "focus-workspace-previous": "workspace-previous",
        "focus-workspace-next": "workspace-next",
    }
    if name in simple and not args:
        return "umbriel", simple[name], "", False, ""
    if name == "focus-workspace" and len(args) == 1:
        return "umbriel", "workspace-switch " + args[0], "", False, ""
    if name in ("move-column-to-workspace", "move-window-to-workspace") and len(args) == 1:
        return "umbriel", "window-move-to-workspace " + args[0], "", False, ""
    raw = " ".join([name] + args).strip()
    issue = "Ação Niri não reconhecida: " + name
    kind = "umbriel" if ACTION_RE.fullmatch(raw) else "command"
    return kind, raw, "", True, issue


def _import_niri(text, path):
    parser = _KdlParser(_kdl_tokens(text))
    nodes = parser.parse_nodes()
    binds_nodes = [node for node in nodes if node["name"] == "binds"]
    source = str(_absolute(path))
    rows = []
    for block in binds_nodes:
        for bind_node in block["children"]:
            raw_chord = bind_node["name"]
            props = bind_node["props"]
            repeat = props.get("repeat", True)
            if type(repeat) is not bool:
                repeat = True
            locked = props.get("allow-when-locked", False) is True
            inhibited = props.get("allow-when-inhibited", False) is True
            cooldown = props.get("cooldown-ms", 0)
            if type(cooldown) is not int or not 0 <= cooldown <= 3600000:
                cooldown = 0
            children = [child for child in bind_node["children"]]
            issue = ""
            if not children:
                rows.append(_row_from_source(
                    source=source, submap="", chord="", kind="umbriel",
                    action="", enabled=False, issue="Atalho Niri sem ação",
                    prefix="niri"))
                continue
            action_node = children[0]
            kind, action, conversion, review, action_issue = _niri_action(action_node)
            review = review or _needs_review(kind, action, "")
            if action_issue:
                issue = action_issue
            if len(children) > 1:
                extra = "Ações Niri adicionais ignoradas: " + str(len(children) - 1)
                issue = "; ".join(([issue] if issue else []) + [extra])
                review = True
            try:
                canonical = _niri_chord(raw_chord)
            except ValueError as error:
                rows.append(_row_from_source(
                    source=source, submap="", chord="", kind=kind, action=action,
                    enabled=False, issue=str(error), review=review,
                    conversion=conversion, repeat=repeat,
                    allow_when_locked=locked, allow_when_inhibited=inhibited,
                    cooldown_ms=cooldown, prefix="niri"))
                continue
            rows.append(_row_from_source(
                source=source, submap="", chord=canonical, kind=kind,
                action=action, conversion=conversion, review=review, issue=issue,
                repeat=repeat, allow_when_locked=locked,
                allow_when_inhibited=inhibited, cooldown_ms=cooldown,
                prefix="niri"))
    return rows


def _strip_hypr_comment(line):
    quote = None
    escaped = False
    for index, char in enumerate(line):
        if quote:
            if escaped:
                escaped = False
            elif char == "\\" and quote == '"':
                escaped = True
            elif char == quote:
                quote = None
        elif char in "\"'":
            quote = char
        elif char == "#":
            return line[:index]
    return line


def _expand_hypr_vars(text, variables):
    for _ in range(12):
        changed = False

        def replace(match):
            nonlocal changed
            name = match.group(1)
            if name in variables:
                changed = True
                return variables[name]
            return match.group(0)
        text = re.sub(r"\$([A-Za-z_][A-Za-z0-9_]*)", replace, text)
        if not changed:
            break
    return text


def _hypr_chord(mods_raw, key_raw):
    raw_key = key_raw.strip()
    low = raw_key.lower()
    mouse = {
        "272": "MouseLeft", "273": "MouseRight", "274": "MouseMiddle",
        "275": "MouseBack", "276": "MouseForward",
    }
    if low.startswith("mouse:"):
        key = mouse.get(low.split(":", 1)[1])
        if not key:
            raise ValueError("Botão de mouse Hyprland não suportado: " + raw_key)
    elif low in binds.KEYS:
        key = binds.KEYS[low]
    elif len(raw_key) == 1 and raw_key.isascii() and raw_key.isalnum():
        key = raw_key.upper()
    elif re.fullmatch(r"f(?:[1-9]|1[0-9]|2[0-4])", low):
        key = low.upper()
    elif re.fullmatch(r"xf86[a-z0-9]+", low):
        key = raw_key
    else:
        raise ValueError("Tecla Hyprland não suportada: " + raw_key)
    mods = []
    for part in re.split(r"[\s+_]+", mods_raw.strip()):
        if not part:
            continue
        mapped = binds.MODS.get(part.lower())
        if not mapped:
            raise ValueError("Modificador Hyprland desconhecido: " + part)
        if mapped not in mods:
            mods.append(mapped)
    return binds.chord("+".join(mods + [key]))


def _hypr_action(dispatcher, params):
    disp = dispatcher.strip()
    params = params.strip()
    if disp in ("exec", "execr"):
        if not params:
            return "command", "", "", True, "exec sem comando"
        return _classify_command(params)
    simple = {
        "killactive": "window-close",
        "togglefloating": "window-toggle-floating",
        "togglefullscreen": "window-toggle-fullscreen",
        "pin": "window-toggle-pinned",
        "togglespecialworkspace": "scratchpad-toggle hydra-default",
    }
    if disp in simple:
        issue = "Parâmetro Hyprland ignorado: " + params if params else ""
        return "umbriel", simple[disp], "", bool(params), issue
    if disp == "fullscreen":
        if params in ("", "0", "1"):
            issue = "Fullscreen com estado explícito exige confirmação" if params else ""
            return "umbriel", "window-toggle-fullscreen", "", bool(params), issue
    if disp in ("movefocus", "movewindow"):
        table = {
            "l": "column-move-left", "r": "column-move-right",
            "u": "window-move-up", "d": "window-move-down",
        } if disp == "movewindow" else {
            "l": "window-focus-left", "r": "window-focus-right",
            "u": "window-focus-up", "d": "window-focus-down",
        }
        if params in table:
            return "umbriel", table[params], "", False, ""
    if disp == "workspace" and re.fullmatch(r"\d+", params):
        return "umbriel", "workspace-switch " + params, "", False, ""
    if disp in ("movetoworkspace", "movetoworkspacesilent") and re.fullmatch(r"\d+", params):
        issue = "movetoworkspacesilent convertido exige confirmação" if disp.endswith("silent") else ""
        return "umbriel", "window-move-to-workspace " + params, "", bool(issue), issue
    raw = (disp + (" " + params if params else "")).strip()
    kind = "umbriel" if ACTION_RE.fullmatch(raw) else "command"
    return kind, raw, "", True, "Descritor Hyprland não reconhecido: " + disp


def _import_hyprland(text, path):
    source = str(_absolute(path))
    variables = {}
    rows = []
    for raw_line in text.splitlines():
        line = _strip_hypr_comment(raw_line).strip()
        if not line:
            continue
        match = re.match(r"^\$([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$", line)
        if match:
            name, value = match.groups()
            variables[name] = _expand_hypr_vars(value.strip(), variables).strip().strip('"')
            continue
        expanded = _expand_hypr_vars(line, variables)
        bind_match = re.match(r"^bind([A-Za-z]*)\s*=\s*(.*)$", expanded)
        if not bind_match:
            continue
        flags, rest = bind_match.groups()
        parts = rest.split(",", 3)
        if len(parts) < 3:
            rows.append(_row_from_source(
                source=source, submap="", chord="", kind="command",
                action=rest.strip(), enabled=False, review=True,
                issue="Linha bind Hyprland inválida: " + raw_line.strip(),
                prefix="hypr"))
            continue
        mods_raw, key_raw, dispatcher = parts[0], parts[1], parts[2]
        params = parts[3] if len(parts) > 3 else ""
        if "$" in mods_raw or "$" in key_raw or "$" in dispatcher:
            rows.append(_row_from_source(
                source=source, submap="", chord="", kind="command",
                action=(dispatcher + " " + params).strip(), enabled=False,
                review=True, issue="Variável Hyprland não resolvida: " + raw_line.strip(),
                prefix="hypr"))
            continue
        kind, action, conversion, review, issue = _hypr_action(dispatcher, params)
        review = review or _needs_review(kind, action, "")
        repeat = "e" in flags
        locked = "l" in flags
        flag_issues = []
        if "r" in flags:
            review = True
            flag_issues.append("flag r (release) não equivale a release action")
        if "n" in flags:
            review = True
            flag_issues.append("flag n exige confirmação")
        unknown_flags = [flag for flag in flags if flag not in "elmrn"]
        if unknown_flags:
            review = True
            flag_issues.append("flags Hyprland não reconhecidas: " + "".join(unknown_flags))
        if flag_issues:
            issue = "; ".join(([issue] if issue else []) + flag_issues)
        try:
            canonical = _hypr_chord(mods_raw, key_raw)
        except ValueError as error:
            rows.append(_row_from_source(
                source=source, submap="", chord="", kind=kind, action=action,
                enabled=False, issue=str(error), review=review,
                conversion=conversion, repeat=repeat, allow_when_locked=locked,
                prefix="hypr"))
            continue
        rows.append(_row_from_source(
            source=source, submap="", chord=canonical, kind=kind, action=action,
            conversion=conversion, review=review, issue=issue, repeat=repeat,
            allow_when_locked=locked, prefix="hypr"))
    return rows


def import_file(path: Path) -> list:
    """Import shortcuts from Umbriel TOML, Hydra JSON, Hyprland or Niri."""
    path = _absolute(Path(path))
    text = _read_regular(path, required=True)
    suffix = path.suffix.lower()
    stripped = text.lstrip()
    if suffix == ".json" or stripped.startswith("{"):
        return _import_json(text, path)
    if suffix == ".kdl":
        return _import_niri(text, path)
    if suffix == ".toml":
        return _import_toml(text, path)
    if re.search(r"(?m)^\s*binds\s*\{", text):
        return _import_niri(text, path)
    if re.search(r"(?m)^\s*bind[A-Za-z]*\s*=", text) or suffix in (".conf", ".hypr", ".hyprland"):
        return _import_hyprland(text, path)
    if stripped.startswith("["):
        return _import_toml(text, path)
    raise ValueError("Formato de arquivo de atalhos não reconhecido: " + str(path))
