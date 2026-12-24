#!/usr/bin/env python3
"""Hydra native session provisioner (TTY launcher, graphical session, Umbriel preferences).

Commands:
  install   idempotently install the user session pieces
  rollback  reverse only the pieces installed by this script
  doctor    verify the installed session (exit != 0 when something required is missing)

The script is stdlib-only and never touches the system configuration; all paths
are derived from HOME/XDG_* variables so it can be exercised in an isolated HOME.
"""
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import tomllib


VERSION = 1
MANAGED_MARKER = "# hydra-session managed"
DESKTOP_MARKER = "# hydra-session managed"
SESSION_INCLUDE = "hydra/session.toml"
DESKTOP_FILE = "hydra.desktop"
LAUNCHER_NAME = "start-hydra"
KEYBINDS_INCLUDE = "hydra/keybinds.toml"


def _home():
    value = os.environ.get("HOME", "")
    return Path(value) if value else Path.home()


def _xdg(name, fallback):
    raw = os.environ.get(name, "")
    if raw:
        candidate = Path(raw)
        if candidate.is_absolute():
            return candidate
    return _home() / fallback


def paths():
    home = _home()
    config = _xdg("XDG_CONFIG_HOME", ".config")
    data = _xdg("XDG_DATA_HOME", ".local/share")
    state = _xdg("XDG_STATE_HOME", ".local/state")
    cache = _xdg("XDG_CACHE_HOME", ".cache")
    return {
        "home": home,
        "config": config,
        "data": data,
        "state": state,
        "cache": cache,
        "userBin": home / ".local/bin",
        "launcher": home / ".local/bin" / LAUNCHER_NAME,
        "waylandSessions": data / "wayland-sessions",
        "desktop": data / "wayland-sessions" / DESKTOP_FILE,
        "umbrielDir": config / "umbriel",
        "master": config / "umbriel" / "config.toml",
        "sessionToml": config / "umbriel" / "hydra" / "session.toml",
        "keybindsToml": config / "umbriel" / "hydra" / "keybinds.toml",
        "keybindsState": config / "umbriel" / "hydra" / "keybinds.json",
        "hydraConfig": config / "hydra",
        "securityJson": config / "hydra" / "security.json",
        "portalConfigDir": config / "xdg-desktop-portal",
        "portalPrefs": config / "xdg-desktop-portal" / "umbriel-portals.conf",
        "stateDir": state / "hydra",
        "manifest": state / "hydra" / "session.json",
        "log": state / "hydra" / "session.log",
    }


def _ui_lang():
    raw = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    return "pt" if raw.lower().startswith(("pt", "pt_br", "pt-br")) or "_BR" in raw or "_PT" in raw else "en"


def tr(pt, en):
    return pt if _ui_lang() == "pt" else en


def _say(message):
    print(message)


def _warn(message):
    print(message, file=sys.stderr)


class SessionError(RuntimeError):
    pass


def _sha256_text(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _sha256_path(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _read_text(path):
    if path.is_symlink():
        raise SessionError(tr(f"Recusando link simbólico: {path}", f"Refusing symbolic link: {path}"))
    if not path.exists():
        return None
    return path.read_text(encoding="utf-8")


def _atomic_write(path, text, mode):
    if path.is_symlink():
        raise SessionError(tr(f"Recusando link simbólico: {path}", f"Refusing symbolic link: {path}"))
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=".hydra-session-", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as stream:
            stream.write(text)
            stream.flush()
            os.fsync(stream.fileno())
        os.chmod(tmp_name, mode)
        os.replace(tmp_name, path)
    finally:
        try:
            os.unlink(tmp_name)
        except FileNotFoundError:
            pass


def _ensure_dirs(directory, created):
    directory = Path(directory)
    missing = []
    current = directory
    while not current.exists():
        missing.append(current)
        if current.parent == current:
            break
        current = current.parent
    if current.exists() and current.is_symlink():
        raise SessionError(tr(f"Recusando diretório por link simbólico: {current}",
                              f"Refusing symlinked directory: {current}"))
    if current.exists() and not current.is_dir():
        raise SessionError(tr(f"Não é um diretório: {current}", f"Not a directory: {current}"))
    for entry in reversed(missing):
        entry.mkdir()
        created.append(str(entry))


def _load_manifest(path):
    if not path.exists():
        return {"version": VERSION, "files": {}, "snapshots": {}, "createdDirs": []}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise SessionError(tr(f"Manifesto de sessão inválido em {path}: {error}",
                              f"Invalid session manifest at {path}: {error}"))
    if not isinstance(data, dict):
        raise SessionError(tr("Manifesto de sessão inválido", "Invalid session manifest"))
    data.setdefault("version", VERSION)
    data.setdefault("files", {})
    data.setdefault("snapshots", {})
    data.setdefault("createdDirs", [])
    return data


def _save_manifest(path, manifest):
    manifest["version"] = VERSION
    text = json.dumps(manifest, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    current = None
    if path.exists():
        try:
            current = path.read_text(encoding="utf-8")
        except OSError:
            current = None
    if current != text:
        _atomic_write(path, text, 0o600)


def _is_managed(path, marker=MANAGED_MARKER):
    try:
        if not path.is_file() or path.is_symlink():
            return False
        return path.read_text(encoding="utf-8", errors="replace").startswith(marker)
    except OSError:
        return False


def _install_generated_file(path, content, mode, manifest, created_dirs, marker=MANAGED_MARKER):
    path = Path(path)
    if path.is_symlink():
        raise SessionError(tr(f"Recusando link simbólico: {path}", f"Refusing symbolic link: {path}"))
    _ensure_dirs(path.parent, created_dirs)
    exists = path.exists()
    current = path.read_text(encoding="utf-8") if exists else None
    if exists and current != content:
        if marker and marker not in current:
            raise SessionError(
                tr(f"Arquivo existente não pertence à Hydra; não sobrescrevo: {path}",
                   f"Existing file is not owned by Hydra; refusing to overwrite: {path}"))
        if not marker:
            raise SessionError(tr(f"Arquivo existente será preservado: {path}",
                                  f"Existing file is preserved: {path}"))
    key = str(path)
    previous = manifest["files"].get(key)
    if exists and previous is None and current != content:
        manifest["files"][key] = {
            "sha256": _sha256_text(content),
            "created": False,
            "mode": mode,
            "backup": current,
        }
    elif previous is None:
        manifest["files"][key] = {
            "sha256": _sha256_text(content),
            "created": not exists,
            "mode": mode,
        }
    else:
        previous["sha256"] = _sha256_text(content)
        previous["mode"] = mode
        if previous.get("created") is None:
            previous["created"] = not exists
    if current != content:
        _atomic_write(path, content, mode)
        return True
    try:
        if path.stat().st_mode & 0o777 != mode:
            os.chmod(path, mode)
            return True
    except OSError:
        pass
    return False


def _detect_terminal():
    for candidate in ("kitty", "alacritty", "foot", "wezterm", "xterm"):
        if shutil.which(candidate):
            return candidate
    return "kitty"


def _detect_keyboard_layout():
    env = os.environ.get("XKB_DEFAULT_LAYOUT", "").strip()
    if env:
        return env
    vconsole = Path("/etc/vconsole.conf")
    if vconsole.is_file():
        try:
            text = vconsole.read_text(encoding="utf-8", errors="replace")
        except OSError:
            text = ""
        match = re.search(r'(?m)^\s*KEYMAP\s*=\s*"?([A-Za-z0-9_.-]+)"?', text)
        if match:
            value = match.group(1)
            token = re.split(r"[-_]", value, maxsplit=1)[0]
            if re.fullmatch(r"[a-z]{2,3}", token):
                return token
    keyboard = Path("/etc/default/keyboard")
    if keyboard.is_file():
        try:
            text = keyboard.read_text(encoding="utf-8", errors="replace")
        except OSError:
            text = ""
        match = re.search(r'(?m)^\s*XKBLAYOUT\s*=\s*"?([A-Za-z0-9_,-]+)"?', text)
        if match:
            value = match.group(1).split(",")[0].split("-")[0]
            if re.fullmatch(r"[a-z]{2,3}", value):
                return value
    return "us"


def _shell_dir(override=None):
    if override:
        root = Path(override).expanduser()
    elif os.environ.get("HYDRA_SHELL_DIR"):
        root = Path(os.environ["HYDRA_SHELL_DIR"]).expanduser()
    else:
        root = Path(__file__).resolve().parents[2]
    try:
        root = root.resolve()
    except OSError:
        root = Path(os.path.abspath(str(root)))
    return root


def _launcher_script(shell_dir, paths_map, terminal, layout):
    runtime = Path(shell_dir) / "Scripts/bash/hydra-runtime.sh"
    install_target = paths_map["config"] / "quickshell/hydra-shell"
    if (install_target / "shell.qml").is_file() and (install_target / "Scripts/bash/hydra-runtime.sh").is_file():
        preferred = install_target
    else:
        preferred = Path(shell_dir)
    q = lambda value: shlex.quote(str(value))
    return f'''#!/usr/bin/env bash
{MANAGED_MARKER}
# Hydra native session launcher (TTY and graphical login).
set -uo pipefail

DEFAULT_SHELL_DIR={q(preferred)}
FALLBACK_SHELL_DIR={q(shell_dir)}
DEFAULT_TERMINAL={q(terminal)}
DEFAULT_LAYOUT={q(layout)}

locale_raw="${{LC_ALL:-${{LC_MESSAGES:-${{LANG:-}}}}}}"
case "$locale_raw" in
  pt*|*_BR*|*_PT*) UI_LANG=pt ;;
  *) UI_LANG=en ;;
esac
choose() {{ if [[ "$UI_LANG" == pt ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }}
say() {{ printf 'start-hydra: %s\\n' "$(choose "$1" "$2")" >&2; }}

usage() {{
  if [[ "$UI_LANG" == pt ]]; then
    cat <<'EOF'
Uso: start-hydra [--safe] [--help]

Inicia uma sessão nativa Hydra (Umbriel + Hydra Shell).
  --safe    ignora a configuração Umbriel inválida e usa uma configuração mínima
  --help    mostra esta ajuda
EOF
  else
    cat <<'EOF'
Usage: start-hydra [--safe] [--help]

Starts a native Hydra session (Umbriel + Hydra Shell).
  --safe    bypass an invalid Umbriel configuration and use a minimal one
  --help    show this help
EOF
  fi
}}

SAFE=false
EXTRA_ARGS=()
while (($#)); do
  arg="$1"
  shift
  case "$arg" in
    --safe) SAFE=true ;;
    -h|--help) usage; exit 0 ;;
    --version) echo "start-hydra 1"; exit 0 ;;
    --) EXTRA_ARGS+=("$@"); break ;;
    *) EXTRA_ARGS+=("$arg") ;;
  esac
done

if [[ -z "${{HOME:-}}" ]]; then
  HOME="$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f6 || true)"
  [[ -n "$HOME" ]] || {{ say "HOME não definido" "HOME is not set"; exit 1; }}
  export HOME
fi

case ":${{PATH:-}}:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:${{PATH:-/usr/local/bin:/usr/bin:/bin}}" ;;
esac
CONFIG_HOME="${{XDG_CONFIG_HOME:-$HOME/.config}}"
DATA_HOME="${{XDG_DATA_HOME:-$HOME/.local/share}}"
STATE_HOME="${{XDG_STATE_HOME:-$HOME/.local/state}}"
CACHE_HOME="${{XDG_CACHE_HOME:-$HOME/.cache}}"
export XDG_CONFIG_HOME="$CONFIG_HOME" XDG_DATA_HOME="$DATA_HOME" XDG_STATE_HOME="$STATE_HOME" XDG_CACHE_HOME="$CACHE_HOME"
STATE_DIR="$STATE_HOME/hydra"
mkdir -p "$STATE_DIR" && chmod 700 "$STATE_DIR" 2>/dev/null || true
LOG_FILE="$STATE_DIR/session.log"
touch "$LOG_FILE" && chmod 600 "$LOG_FILE" 2>/dev/null || true
log() {{ printf '%s %s\\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >> "$LOG_FILE" 2>/dev/null || true; }}

if [[ -z "${{XDG_RUNTIME_DIR:-}}" ]]; then
  if [[ -d "/run/user/$(id -u)" && -w "/run/user/$(id -u)" ]]; then
    XDG_RUNTIME_DIR="/run/user/$(id -u)"
  else
    XDG_RUNTIME_DIR="$STATE_DIR/run"
  fi
  export XDG_RUNTIME_DIR
fi
if [[ "$XDG_RUNTIME_DIR" != /* ]]; then
  XDG_RUNTIME_DIR="$STATE_DIR/run"
  export XDG_RUNTIME_DIR
fi
if [[ ! -d "$XDG_RUNTIME_DIR" ]]; then
  mkdir -p "$XDG_RUNTIME_DIR" 2>/dev/null || true
fi
if [[ ! -d "$XDG_RUNTIME_DIR" ]]; then
  if [[ -d "/run/user/$(id -u)" && -w "/run/user/$(id -u)" ]]; then
    XDG_RUNTIME_DIR="/run/user/$(id -u)"
    export XDG_RUNTIME_DIR
  else
    XDG_RUNTIME_DIR="$STATE_DIR/run"
    mkdir -p "$XDG_RUNTIME_DIR" 2>/dev/null || true
    export XDG_RUNTIME_DIR
  fi
fi
chmod 700 "$XDG_RUNTIME_DIR" 2>/dev/null || true

# A new session must not inherit a previous compositor's Wayland/display state.
unset WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY UMBRIEL_SOCKET
export XDG_CURRENT_DESKTOP=umbriel
export XDG_SESSION_DESKTOP=umbriel
export XDG_SESSION_TYPE=wayland
export QT_QPA_PLATFORM=wayland
export GDK_BACKEND=wayland,x11,*
export ELECTRON_OZONE_PLATFORM_HINT=auto
export MOZ_ENABLE_WAYLAND=1
export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
if [[ -z "${{QT_QPA_PLATFORMTHEME:-}}" ]] && command -v qt6ct >/dev/null 2>&1; then
  export QT_QPA_PLATFORMTHEME=qt6ct
fi

if [[ -z "${{TERMINAL:-}}" ]]; then
  for term in "$DEFAULT_TERMINAL" kitty alacritty foot wezterm xterm; do
    if command -v "$term" >/dev/null 2>&1; then TERMINAL="$term"; break; fi
  done
  export TERMINAL="${{TERMINAL:-kitty}}"
fi
export HYDRA_TERMINAL="$TERMINAL"

if [[ -z "${{XKB_DEFAULT_LAYOUT:-}}" ]]; then export XKB_DEFAULT_LAYOUT="$DEFAULT_LAYOUT"; fi

resolve_shell_dir() {{
  local candidate
  for candidate in "${{HYDRA_SHELL_DIR:-}}" "$CONFIG_HOME/quickshell/hydra-shell" "$DEFAULT_SHELL_DIR" "$FALLBACK_SHELL_DIR"; do
    [[ -n "$candidate" ]] || continue
    if [[ -f "$candidate/shell.qml" && -f "$candidate/Scripts/bash/hydra-runtime.sh" ]]; then
      printf '%s\\n' "$candidate"
      return 0
    fi
  done
  return 1
}}
if ! SHELL_DIR="$(resolve_shell_dir)"; then
  say "Checkout da Hydra não encontrado" "Hydra checkout not found"
  exit 1
fi
RUNTIME="$SHELL_DIR/Scripts/bash/hydra-runtime.sh"
[[ -f "$RUNTIME" ]] || {{ say "hydra-runtime.sh ausente em $SHELL_DIR" "hydra-runtime.sh missing at $SHELL_DIR"; exit 1; }}

# Start a private D-Bus session bus when the login did not provide one.
if [[ -z "${{DBUS_SESSION_BUS_ADDRESS:-}}" && -z "${{HYDRA_SESSION_BUS_WRAPPED:-}}" ]] && command -v dbus-run-session >/dev/null 2>&1; then
  export HYDRA_SESSION_BUS_WRAPPED=1
  REPLAY_ARGS=("$0")
  [[ "$SAFE" == true ]] && REPLAY_ARGS+=(--safe)
  exec dbus-run-session -- "${{REPLAY_ARGS[@]}}"
fi

if command -v dbus-update-activation-environment >/dev/null 2>&1; then
  dbus-update-activation-environment --systemd XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE XDG_RUNTIME_DIR XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME PATH QT_QPA_PLATFORM GDK_BACKEND ELECTRON_OZONE_PLATFORM_HINT MOZ_ENABLE_WAYLAND TERMINAL XKB_DEFAULT_LAYOUT 2>/dev/null || dbus-update-activation-environment XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE XDG_RUNTIME_DIR XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME PATH QT_QPA_PLATFORM GDK_BACKEND ELECTRON_OZONE_PLATFORM_HINT MOZ_ENABLE_WAYLAND TERMINAL XKB_DEFAULT_LAYOUT 2>/dev/null || true
fi
if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
  systemctl --user import-environment XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE XDG_RUNTIME_DIR XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME PATH QT_QPA_PLATFORM GDK_BACKEND ELECTRON_OZONE_PLATFORM_HINT MOZ_ENABLE_WAYLAND TERMINAL XKB_DEFAULT_LAYOUT 2>/dev/null || true
fi

CONFIG_FILE="$CONFIG_HOME/umbriel/config.toml"
SAFE_ARGS=()
generate_safe_config() {{
  local safe="$STATE_DIR/safe-config.toml"
  local command="bash $(printf '%q' "$RUNTIME") exec -p $(printf '%q' "$SHELL_DIR")"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import json,sys; p,c,l=sys.argv[1:4]; lines=["# Hydra minimal recovery configuration generated by start-hydra.","[general]","autostart = ["+json.dumps(c,ensure_ascii=False)+"]","","[input.keyboard]","numlock_toggle = true","layout = "+json.dumps(l,ensure_ascii=False),""]; open(p,"w",encoding="utf-8").write(chr(10).join(lines))' "$safe" "$command" "$DEFAULT_LAYOUT" 2>/dev/null || return 1
  else
    {{
      echo '# Hydra minimal recovery configuration generated by start-hydra.'
      echo '[general]'
      printf 'autostart = ["%s"]\\n' "$command"
      echo ''
      echo '[input.keyboard]'
      echo 'numlock_toggle = true'
      printf 'layout = "%s"\\n' "$DEFAULT_LAYOUT"
    }} > "$safe"
  fi
  chmod 600 "$safe" 2>/dev/null || true
  printf '%s\\n' "$safe"
}}

if [[ "$SAFE" == true ]]; then
  SAFE_CONFIG="$(generate_safe_config)"
  SAFE_ARGS=(-c "$SAFE_CONFIG")
  say "Modo seguro ativo: $SAFE_CONFIG" "Safe mode active: $SAFE_CONFIG"
  log "safe mode config=$SAFE_CONFIG"
elif [[ -f "$CONFIG_FILE" ]] && command -v umbriel >/dev/null 2>&1; then
  if ! umbriel config validate >/dev/null 2>&1; then
    SAFE_CONFIG="$(generate_safe_config)"
    SAFE_ARGS=(-c "$SAFE_CONFIG")
    say "Configuração Umbriel inválida; usando configuração segura: $SAFE_CONFIG" "Invalid Umbriel configuration; using safe configuration: $SAFE_CONFIG"
    log "invalid config; safe mode config=$SAFE_CONFIG"
  fi
fi

STARTER=""
if [[ -n "${{HYDRA_UMBRIEL_BIN:-}}" ]]; then
  STARTER="$HYDRA_UMBRIEL_BIN"
elif command -v start-umbriel >/dev/null 2>&1; then
  STARTER="start-umbriel"
elif command -v umbriel >/dev/null 2>&1; then
  STARTER="umbriel"
else
  say "Umbriel não encontrado no PATH" "Umbriel not found in PATH"
  exit 1
fi

say "Iniciando sessão Hydra em $SHELL_DIR" "Starting Hydra session at $SHELL_DIR"
log "start shell=$SHELL_DIR terminal=$TERMINAL layout=$XKB_DEFAULT_LAYOUT starter=$STARTER args=${{SAFE_ARGS[*]}}"
status=0
"$STARTER" "${{SAFE_ARGS[@]}}" "${{EXTRA_ARGS[@]}}" || status=$?
log "exit status=$status"
if (( status != 0 )); then
  say "A sessão encerrou com código $status. Veja $LOG_FILE; tente start-hydra --safe se a configuração estiver quebrada." \
      "Session exited with status $status. See $LOG_FILE; try start-hydra --safe if configuration is broken."
fi
exit "$status"
'''


def _desktop_entry(launcher):
    q = shlex.quote(str(launcher))
    return f'''{DESKTOP_MARKER}
[Desktop Entry]
Type=Application
Name=Hydra
Comment=Hydra Wayland session (Umbriel + Hydra Shell)
Exec={q}
TryExec={q}
DesktopNames=umbriel;Hydra
'''


def _iter_umbriel_sources(master_path, master_text, session_file):
    """Yield parsed TOML documents reachable from master except our session fragment."""
    seen = set()
    def visit(path):
        try:
            key = str(path.resolve())
        except OSError:
            key = str(path)
        if key in seen:
            return []
        seen.add(key)
        if session_file is not None:
            try:
                if path.resolve() == session_file.resolve():
                    return []
            except OSError:
                pass
        if path == master_path:
            text = master_text
        else:
            if not path.is_file() or path.is_symlink():
                return []
            try:
                text = path.read_text(encoding="utf-8")
            except OSError:
                return []
        try:
            data = tomllib.loads(text)
        except tomllib.TOMLDecodeError:
            return []
        result = [data]
        include = data.get("include") if isinstance(data, dict) else None
        if isinstance(include, dict):
            lists = []
            if isinstance(include.get("files"), list):
                lists.append(include["files"])
            optional = include.get("optional")
            if isinstance(optional, dict) and isinstance(optional.get("files"), list):
                lists.append(optional["files"])
            for entries in lists:
                for raw in entries:
                    if not isinstance(raw, str):
                        continue
                    target = Path(os.path.expandvars(os.path.expanduser(raw)))
                    if not target.is_absolute():
                        target = path.parent / target
                    result.extend(visit(target))
        return result
    return visit(master_path)


def _table_values(docs, *parts):
    result = {}
    for doc in docs:
        node = doc
        for part in parts:
            if not isinstance(node, dict):
                node = None
                break
            node = node.get(part)
        if isinstance(node, dict):
            for key, value in node.items():
                result[key] = value
    return result


def _toml_key(key):
    if re.fullmatch(r"[A-Za-z0-9_-]+", key):
        return key
    return json.dumps(key, ensure_ascii=False)


def _session_fragment(paths_map, master_text):
    docs = _iter_umbriel_sources(paths_map["master"], master_text or "", paths_map["sessionToml"])
    existing_env = _table_values(docs, "environment")
    existing_keyboard = _table_values(docs, "input", "keyboard")
    terminal = _detect_terminal()
    layout = _detect_keyboard_layout()
    # Umbriel reserves XDG_CURRENT_DESKTOP/XDG_SESSION_DESKTOP/XDG_SESSION_TYPE
    # and rejects them in [environment]; the launcher exports those itself.
    env_defaults = {
        "QT_QPA_PLATFORM": "wayland",
        "GDK_BACKEND": "wayland,x11,*",
        "ELECTRON_OZONE_PLATFORM_HINT": "auto",
        "MOZ_ENABLE_WAYLAND": "1",
        "QT_WAYLAND_DISABLE_WINDOWDECORATION": "1",
        "TERMINAL": terminal,
        "PATH": str(paths_map["home"] / ".local/bin") + ":/usr/local/bin:/usr/bin:/bin",
    }
    keyboard_defaults = {
        "numlock_toggle": True,
        "layout": layout,
    }
    variant = os.environ.get("XKB_DEFAULT_VARIANT", "").strip()
    options = os.environ.get("XKB_DEFAULT_OPTIONS", "").strip()
    if variant:
        keyboard_defaults["variant"] = variant
    if options:
        keyboard_defaults["options"] = options
    missing_env = {key: value for key, value in env_defaults.items() if key not in existing_env}
    missing_keyboard = {key: value for key, value in keyboard_defaults.items() if key not in existing_keyboard}
    lines = [MANAGED_MARKER,
             "# Hydra session defaults (managed by hydra-session.sh).",
             "# Values already defined by user config or includes are preserved."]
    # The compositor's first-login shortcut overlay hides the setup wizard.
    if "show_cheatsheet" not in _table_values(docs, "general"):
        lines.extend(["", "[general]", "show_cheatsheet = false"])
    if missing_env:
        lines.append("")
        lines.append("[environment]")
        for key in sorted(missing_env):
            lines.append(f'{_toml_key(key)} = {json.dumps(str(missing_env[key]), ensure_ascii=False)}')
    if missing_keyboard:
        lines.append("")
        lines.append("[input.keyboard]")
        for key in sorted(missing_keyboard):
            value = missing_keyboard[key]
            rendered = "true" if value is True else "false" if value is False else json.dumps(str(value), ensure_ascii=False)
            lines.append(f"{_toml_key(key)} = {rendered}")
    return "\n".join(lines) + "\n"


def _toml_header_path(statement):
    probe = tomllib.loads(statement + "\n__hydra_probe__ = 0\n")
    path = []
    node = probe
    while isinstance(node, dict) and "__hydra_probe__" not in node:
        key = next(iter(node))
        path.append(str(key))
        node = node[key]
    return tuple(path)


def _find_equals_char(statement):
    quote = None
    escaped = False
    for index, char in enumerate(statement):
        if quote:
            if escaped:
                escaped = False
            elif char == "\\" and quote == '"':
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in "\"'":
            quote = char
        elif char == "#":
            return -1
        elif char == "=":
            return index
    return -1


def _find_array_assignment(text, target_path):
    from umbriel_config import statements
    from umbriel_includes import _scan_array_end
    section = ()
    for start, end, statement in statements(text):
        stripped = statement.strip()
        if not stripped or stripped.startswith("#"):
            continue
        if stripped.startswith("["):
            try:
                section = _toml_header_path(statement)
            except tomllib.TOMLDecodeError:
                section = ("<invalid>",)
            continue
        equals = _find_equals_char(statement)
        if equals < 0:
            continue
        try:
            parsed = tomllib.loads(statement[:equals].strip() + " = 0")
        except tomllib.TOMLDecodeError:
            continue
        path = []
        node = parsed
        while isinstance(node, dict) and len(node) == 1:
            key = next(iter(node))
            path.append(str(key))
            node = node[key]
        if section + tuple(path) != tuple(target_path):
            continue
        index = equals + 1
        while index < len(statement) and statement[index] in " \t\r\n":
            index += 1
        if index >= len(statement) or statement[index] != "[":
            return None
        array_end = _scan_array_end(statement, index)
        if array_end is None:
            return None
        return {
            "value_start": start + index,
            "value_end": start + array_end,
            "raw": statement[index:array_end],
        }
    return None


def _find_section_header(text, target_path):
    from umbriel_config import statements
    for start, end, statement in statements(text):
        stripped = statement.strip()
        if not stripped.startswith("[") or stripped.startswith("[["):
            continue
        try:
            if _toml_header_path(statement) == tuple(target_path):
                return end
        except tomllib.TOMLDecodeError:
            continue
    return None


def _format_array_simple(values):
    return "[" + ", ".join(json.dumps(str(value), ensure_ascii=False) for value in values) + "]"


def _edit_include(text, entry, add=True):
    data = tomllib.loads(text) if text.strip() else {}
    expected = copy.deepcopy(data)
    include = expected.get("include", {})
    if not isinstance(include, dict):
        raise SessionError(tr("[include] Umbriel inválido", "Invalid Umbriel [include] table"))
    original_include = copy.deepcopy(include)
    required = include.get("files", [])
    optional_table = include.get("optional", {})
    if not isinstance(required, list) or any(not isinstance(item, str) for item in required):
        raise SessionError(tr("[include].files inválido", "Invalid [include].files"))
    if not isinstance(optional_table, dict):
        raise SessionError(tr("[include.optional] inválido", "Invalid [include.optional]"))
    optional = optional_table.get("files", [])
    if not isinstance(optional, list) or any(not isinstance(item, str) for item in optional):
        raise SessionError(tr("[include.optional].files inválido", "Invalid [include.optional].files"))
    new_required = list(required)
    new_optional = list(optional)
    from umbriel_includes import _format_array
    newline = "\r\n" if "\r\n" in text else "\n"
    if add:
        if entry in new_required:
            if new_required.count(entry) == 1:
                return text
            deduped = []
            for item in new_required:
                if item != entry or item not in deduped:
                    deduped.append(item)
            new_required = deduped
        elif entry in new_optional:
            if new_optional.count(entry) == 1:
                return text
            deduped = []
            for item in new_optional:
                if item != entry or item not in deduped:
                    deduped.append(item)
            new_optional = deduped
        else:
            new_optional.append(entry)
    else:
        new_required = [item for item in new_required if item != entry]
        new_optional = [item for item in new_optional if item != entry]
    if new_required == required and new_optional == optional:
        return text
    candidate = text
    if new_required != required:
        span = _find_array_assignment(candidate, ("include", "files"))
        if span is not None:
            replacement = _format_array(new_required, span["raw"], newline)
            candidate = candidate[:span["value_start"]] + replacement + candidate[span["value_end"]:]
        elif new_required:
            header_end = _find_section_header(candidate, ("include",))
            assignment = "files = " + _format_array_simple(new_required)
            if header_end is not None:
                prefix = "" if candidate[header_end - 1:header_end] in "\n\r" else newline
                candidate = candidate[:header_end] + prefix + assignment + newline + candidate[header_end:]
            else:
                prefix = "" if not candidate or candidate.endswith(("\n", "\r")) else newline
                if candidate and not candidate.endswith(("\n\n", "\r\n\r\n")):
                    prefix += newline
                candidate = candidate + prefix + "[include]" + newline + assignment + newline
    if new_optional != optional:
        span = _find_array_assignment(candidate, ("include", "optional", "files"))
        if span is not None:
            replacement = _format_array(new_optional, span["raw"], newline)
            candidate = candidate[:span["value_start"]] + replacement + candidate[span["value_end"]:]
        elif new_optional:
            header_end = _find_section_header(candidate, ("include", "optional"))
            assignment = "files = " + _format_array_simple(new_optional)
            if header_end is not None:
                prefix = "" if candidate[header_end - 1:header_end] in "\n\r" else newline
                candidate = candidate[:header_end] + prefix + assignment + newline + candidate[header_end:]
            else:
                prefix = "" if not candidate or candidate.endswith(("\n", "\r")) else newline
                if candidate and not candidate.endswith(("\n\n", "\r\n\r\n")):
                    prefix += newline
                candidate = candidate + prefix + "[include.optional]" + newline + assignment + newline
    if isinstance(original_include, dict) and original_include:
        new_include = copy.deepcopy(original_include)
        if "files" in original_include or new_required != required:
            new_include["files"] = new_required
        original_optional = original_include.get("optional")
        if isinstance(original_optional, dict):
            opt_copy = copy.deepcopy(original_optional)
            if "files" in original_optional or new_optional != optional:
                opt_copy["files"] = new_optional
            new_include["optional"] = opt_copy
        elif new_optional:
            new_include["optional"] = {"files": new_optional}
        expected["include"] = new_include
    elif new_required or new_optional:
        expected["include"] = {"files": new_required} if new_required else {}
        if new_optional:
            expected["include"]["optional"] = {"files": new_optional}
    else:
        expected.pop("include", None)
    try:
        parsed = tomllib.loads(candidate) if candidate.strip() else {}
    except tomllib.TOMLDecodeError as error:
        raise SessionError(tr(f"Configuração Umbriel inválida após editar includes: {error}",
                              f"Umbriel configuration invalid after include edit: {error}"))
    if parsed != expected:
        raise SessionError(tr("Não foi possível preservar a estrutura de includes do Umbriel",
                              "Could not preserve Umbriel include structure"))
    return candidate


def _validate_native(candidate, master):
    if not shutil.which("umbriel"):
        return
    stage = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", newline="", dir=str(master.parent),
                                         prefix=".hydra-session-check-", suffix=".toml", delete=False) as stream:
            stage = Path(stream.name)
            stream.write(candidate)
            stream.flush()
            os.fsync(stream.fileno())
        result = subprocess.run(["umbriel", "config", "validate", "-c", str(stage)],
                                capture_output=True, text=True, timeout=20)
        if result.returncode:
            message = (result.stderr or result.stdout).strip() or "umbriel config validate failed"
            raise SessionError(message.replace(str(stage), str(master)))
    finally:
        if stage is not None:
            try:
                stage.unlink()
            except FileNotFoundError:
                pass


def _run_keybinds_provision(shell_dir):
    script = Path(shell_dir) / "Scripts/python/umbriel_keybinds.py"
    if not script.is_file():
        raise SessionError(tr(f"Provisionador de atalhos ausente: {script}",
                              f"Keybind provisioner missing: {script}"))
    result = subprocess.run([sys.executable, str(script), "provision"],
                            cwd=str(shell_dir), capture_output=True, text=True,
                            env=os.environ.copy())
    if result.returncode:
        detail = (result.stderr or result.stdout).strip()
        raise SessionError(tr("Falha ao provisionar atalhos Umbriel: ", "Failed to provision Umbriel keybinds: ") + detail)


def _snapshot_before(manifest, key, path):
    if key in manifest["snapshots"]:
        return
    existed = path.exists()
    text = path.read_text(encoding="utf-8") if existed and not path.is_symlink() else None
    mode = None
    if existed and not path.is_symlink():
        try:
            mode = path.stat().st_mode & 0o777
        except OSError:
            mode = None
    manifest["snapshots"][key] = {"path": str(path), "existed": existed, "text": text, "mode": mode}


def _enable_portal_picker(manifest):
    try:
        import portal_picker_config as picker
    except Exception as error:
        return "unavailable: " + str(error)
    try:
        state, _, record = picker.snapshot()
    except Exception as error:
        return "unavailable: " + str(error)
    if state.get("externallyChanged"):
        return "externally-changed"
    if state.get("enabled"):
        if "portalPicker" not in manifest:
            manifest["portalPicker"] = {"enabledByUs": False, "wasEnabled": True}
        return "already-enabled"
    if state.get("chooser"):
        return "user-configured"
    try:
        picker.set_enabled(True, state["revision"])
    except Exception as error:
        return "skipped: " + str(error)
    manifest["portalPicker"] = {"enabledByUs": True, "wasEnabled": False}
    return "enabled"


def _create_security_default(paths_map, manifest, created_dirs):
    path = paths_map["securityJson"]
    if path.is_symlink():
        raise SessionError(tr(f"Recusando link simbólico: {path}", f"Refusing symbolic link: {path}"))
    if path.exists():
        return False
    _ensure_dirs(path.parent, created_dirs)
    content = json.dumps({
        "enabled": True,
        "position": "center",
        "errorShake": True,
        "autoFocus": True,
    }, ensure_ascii=False, indent=2) + "\n"
    _install_generated_file(path, content, 0o644, manifest, created_dirs, marker="")
    return True


def _portal_prefs_content():
    return f'''{MANAGED_MARKER}
# Portal backend preferences for the Hydra/Umbriel session.
[preferred]
default=umbriel;gtk
org.freedesktop.impl.portal.FileChooser=luciole;gtk
'''


def cmd_install(shell_dir_override=None, dry_run=False):
    shell_dir = _shell_dir(shell_dir_override)
    if not (shell_dir / "shell.qml").is_file():
        raise SessionError(tr(f"Checkout Hydra inválido (shell.qml ausente): {shell_dir}",
                              f"Invalid Hydra checkout (missing shell.qml): {shell_dir}"))
    if not (shell_dir / "Scripts/bash/hydra-runtime.sh").is_file():
        raise SessionError(tr(f"hydra-runtime.sh ausente no checkout: {shell_dir}",
                              f"hydra-runtime.sh missing from checkout: {shell_dir}"))
    paths_map = paths()
    if dry_run:
        _say(tr("Dry-run: instalação de sessão não altera arquivos.",
                "Dry-run: session installation changes no files."))
        for label, path in (("launcher", paths_map["launcher"]),
                            ("wayland-session", paths_map["desktop"]),
                            ("session-fragment", paths_map["sessionToml"]),
                            ("portal-prefs", paths_map["portalPrefs"])):
            _say(f"  {label}: {path}")
        return 0
    if shutil.which("umbriel") is None:
        raise SessionError(tr("Umbriel não encontrado no PATH; instale umbriel antes da sessão.",
                              "Umbriel not found in PATH; install umbriel before the session."))
    # Preflight before touching any user configuration or the portal picker.
    for path, marker in ((paths_map["launcher"], MANAGED_MARKER),
                         (paths_map["desktop"], DESKTOP_MARKER),
                         (paths_map["sessionToml"], MANAGED_MARKER)):
        if path.is_symlink():
            raise SessionError(tr(f"Recusando link simbólico: {path}", f"Refusing symbolic link: {path}"))
        if path.exists():
            try:
                text = path.read_text(encoding="utf-8")
            except OSError as error:
                raise SessionError(str(error))
            if marker not in text:
                raise SessionError(
                    tr(f"Arquivo existente não pertence à Hydra; não sobrescrevo: {path}",
                       f"Existing file is not owned by Hydra; refusing to overwrite: {path}"))
    for path in (paths_map["portalPrefs"], paths_map["securityJson"]):
        if path.is_symlink():
            raise SessionError(tr(f"Recusando link simbólico: {path}", f"Refusing symbolic link: {path}"))
    if paths_map["master"].is_symlink():
        raise SessionError(tr(f"Recusando link simbólico: {paths_map['master']}",
                              f"Refusing symbolic link: {paths_map['master']}"))

    manifest = _load_manifest(paths_map["manifest"])
    created_dirs = manifest.setdefault("createdDirs", [])
    watched_dirs = [
        paths_map["umbrielDir"], paths_map["umbrielDir"] / "hydra",
        paths_map["stateDir"], paths_map["hydraConfig"], paths_map["portalConfigDir"],
        paths_map["userBin"], paths_map["waylandSessions"],
        paths_map["config"], paths_map["data"], paths_map["state"],
        paths_map["home"] / ".local",
    ]
    if "dirsBefore" not in manifest:
        manifest["dirsBefore"] = {str(path): path.exists() for path in watched_dirs}
    if "locksBefore" not in manifest:
        manifest["locksBefore"] = {
            str(paths_map["umbrielDir"] / "hydra" / ".config.lock"):
                (paths_map["umbrielDir"] / "hydra" / ".config.lock").exists(),
            str(paths_map["stateDir"] / "portal-picker.lock"):
                (paths_map["stateDir"] / "portal-picker.lock").exists(),
        }

    # Snapshot original user configuration before any change for exact rollback.
    _snapshot_before(manifest, "master", paths_map["master"])
    _snapshot_before(manifest, "keybindsToml", paths_map["keybindsToml"])
    _snapshot_before(manifest, "keybindsState", paths_map["keybindsState"])
    _snapshot_before(manifest, "securityJson", paths_map["securityJson"])
    _snapshot_before(manifest, "portalPrefs", paths_map["portalPrefs"])

    # 1. Hydra keybinds + include + canonical autostart (existing Python provisioner).
    master_before_provision = paths_map["master"].read_text(encoding="utf-8") if paths_map["master"].exists() and not paths_map["master"].is_symlink() else ""
    _run_keybinds_provision(shell_dir)
    master_text = paths_map["master"].read_text(encoding="utf-8") if paths_map["master"].exists() else master_before_provision

    # 2. Hydra session defaults fragment (environment/desktop vars, keyboard, terminal).
    fragment = _session_fragment(paths_map, master_text)
    session_path = paths_map["sessionToml"]
    session_before = session_path.read_text(encoding="utf-8") if session_path.exists() and not session_path.is_symlink() else None
    _install_generated_file(session_path, fragment, 0o644, manifest, created_dirs)
    try:
        updated = _edit_include(master_text, SESSION_INCLUDE, add=True)
        if updated != master_text:
            _validate_native(updated, paths_map["master"])
            _ensure_dirs(paths_map["master"].parent, created_dirs)
            try:
                master_mode = paths_map["master"].stat().st_mode & 0o777 if paths_map["master"].exists() else 0o644
            except OSError:
                master_mode = 0o644
            _atomic_write(paths_map["master"], updated, master_mode)
            master_text = updated
    except Exception:
        if session_before is None:
            try:
                session_path.unlink(missing_ok=True)
            except OSError:
                pass
        else:
            try:
                _atomic_write(session_path, session_before, 0o644)
            except OSError:
                pass
        manifest.get("files", {}).pop(str(session_path), None)
        raise
    meta_had = manifest.get("masterAfter", {}).get("hadHydraAutostartBefore")
    if meta_had is None:
        try:
            before_data = tomllib.loads(master_before_provision) if master_before_provision.strip() else {}
        except tomllib.TOMLDecodeError:
            before_data = {}
        before_general = before_data.get("general", {}) if isinstance(before_data, dict) else {}
        before_autostart = before_general.get("autostart", []) if isinstance(before_general, dict) else []
        meta_had = any(
            isinstance(item, str) and ("hydra-shell" in item or "hydra-runtime.sh" in item)
            for item in before_autostart if isinstance(before_autostart, list)
        )
    manifest["masterAfter"] = {
        "existed": paths_map["master"].exists(),
        "text": master_text,
        "hadHydraAutostartBefore": meta_had,
    }
    for key, path in (("keybindsToml", paths_map["keybindsToml"]),
                      ("keybindsState", paths_map["keybindsState"])):
        if path.exists():
            manifest.setdefault("keybindsAfter", {})[key] = _sha256_path(path)
        else:
            manifest.setdefault("keybindsAfter", {}).pop(key, None)

    # 3. Polkit/security defaults, only when the user has no file yet.
    _create_security_default(paths_map, manifest, created_dirs)

    # Desktop-specific fallback below ~/.config/mimeapps.list. The user's
    # selections always win and survive reinstall and session rollback.
    defaults = paths_map["data"] / "applications/umbriel-mimeapps.list"
    if not defaults.exists() and not defaults.is_symlink():
        _install_generated_file(defaults, "[Default Applications]\ninode/directory=dev.noctalia.luciole.desktop;\n",
                                0o644, manifest, created_dirs, marker="")

    # Upgrade only our pristine GTK-only preference, never a custom portal file.
    prefs = paths_map["portalPrefs"]
    previous = manifest["files"].get(str(prefs))
    if not prefs.exists() or (previous and _is_managed(prefs)
                              and previous["sha256"] == _sha256_path(prefs)):
        _install_generated_file(prefs, _portal_prefs_content(), 0o644, manifest, created_dirs)

    # 5. Custom Hydra share picker through the portal's supported config key.
    picker_result = _enable_portal_picker(manifest)
    manifest["portalPickerResult"] = "enabled" if picker_result in ("enabled", "already-enabled") else picker_result

    # 6. Installed launcher and Wayland session entry.
    launcher = _launcher_script(shell_dir, paths_map, _detect_terminal(), _detect_keyboard_layout())
    _install_generated_file(paths_map["launcher"], launcher, 0o755, manifest, created_dirs)
    _install_generated_file(paths_map["desktop"], _desktop_entry(paths_map["launcher"]), 0o644, manifest, created_dirs)
    # Qt registers the shell's AppId with xdg-desktop-portal at startup.
    app = paths_map["data"] / "applications/org.hydra.Shell.desktop"
    entry = (f"{MANAGED_MARKER}\n[Desktop Entry]\nType=Application\nName=Hydra Shell\n"
             "NoDisplay=true\nIcon=hydra\nExec=qs -c hydra-shell ipc call settings open\n")
    _install_generated_file(app, entry, 0o644, manifest, created_dirs)

    manifest["shellDir"] = str(shell_dir)
    _save_manifest(paths_map["manifest"], manifest)

    _say(tr("Sessão Hydra instalada.", "Hydra session installed."))
    _say(f"  {tr('Lançador TTY', 'TTY launcher')}: {paths_map['launcher']}")
    _say(f"  {tr('Sessão gráfica', 'Graphical session')}: {paths_map['desktop']}")
    _say(f"  {tr('Preferências Umbriel', 'Umbriel preferences')}: {paths_map['sessionToml']}")
    if picker_result not in ("enabled", "already-enabled"):
        _warn(tr(f"  Seletor de tela Hydra não ativado ({picker_result}).",
                 f"  Hydra share picker not enabled ({picker_result})."))
    return 0


def _restore_generated_file(entry, path, dry_run=False):
    path = Path(path)
    if not path.exists() and not path.is_symlink():
        return "missing"
    if path.is_symlink():
        return "skipped-symlink"
    try:
        current_hash = _sha256_path(path)
    except OSError:
        return "unreadable"
    if current_hash != entry.get("sha256"):
        return "modified"
    if dry_run:
        return "would-restore" if not entry.get("created") else "would-remove"
    if entry.get("created") or entry.get("backup") is None:
        path.unlink()
    else:
        _atomic_write(path, entry["backup"], int(entry.get("mode", 0o644)))
    return "restored"


def _restore_snapshot(snapshot, path, dry_run=False):
    if snapshot is None:
        return "missing"
    path = Path(path)
    if dry_run:
        return "would-restore"
    if snapshot.get("existed"):
        text = snapshot.get("text") or ""
        path.parent.mkdir(parents=True, exist_ok=True)
        _atomic_write(path, text, int(snapshot.get("mode") or 0o644))
    else:
        if path.exists() and not path.is_symlink():
            path.unlink()
    return "restored"


def _surgical_remove(text, entry_include, remove_autostart=False, autostart_match=None):
    candidate = text
    try:
        candidate = _edit_include(candidate, entry_include, add=False)
    except Exception:
        pass
    if remove_autostart and autostart_match is not None:
        try:
            data = tomllib.loads(candidate) if candidate.strip() else {}
            autostart = data.get("general", {}).get("autostart", [])
            if isinstance(autostart, list):
                kept = [item for item in autostart if not (isinstance(item, str) and autostart_match(item))]
                if kept != autostart:
                    span = _find_array_assignment(candidate, ("general", "autostart"))
                    if span is not None:
                        from umbriel_includes import _format_array
                        newline = "\r\n" if "\r\n" in candidate else "\n"
                        candidate = candidate[:span["value_start"]] + _format_array(kept, span["raw"], newline) + candidate[span["value_end"]:]
        except Exception:
            pass
    return candidate


def cmd_rollback(shell_dir_override=None, dry_run=False):
    paths_map = paths()
    manifest_path = paths_map["manifest"]
    if not manifest_path.exists():
        _say(tr("Nada para reverter: sessão Hydra não instalada.",
                "Nothing to roll back: Hydra session is not installed."))
        return 0
    manifest = _load_manifest(manifest_path)
    problems = []

    # Portal picker first (uses its own record/revision semantics).
    portal_picker = manifest.get("portalPicker") or {}
    if portal_picker.get("enabledByUs") and not dry_run:
        try:
            import portal_picker_config as picker
            state, _, _ = picker.snapshot()
            if state.get("enabled") and not state.get("externallyChanged"):
                picker.set_enabled(False, state["revision"])
            elif state.get("enabled"):
                problems.append(tr("Seletor de portal alterado externamente; mantido.",
                                   "Portal picker changed externally; left untouched."))
        except Exception as error:
            problems.append(tr("Falha ao desativar seletor de portal: ", "Failed to disable portal picker: ") + str(error))

    # Restore or remove generated files.
    for key, entry in sorted((manifest.get("files") or {}).items()):
        status = _restore_generated_file(entry, Path(key), dry_run)
        if status in ("modified", "skipped-symlink", "unreadable"):
            problems.append(tr(f"Arquivo modificado preservado: {key}", f"Modified file preserved: {key}"))

    # Umbriel master/keybinds/state.
    master = paths_map["master"]
    master_after = manifest.get("masterAfter")
    keybinds_after = manifest.get("keybindsAfter") or {}
    current_keybinds = _sha256_path(paths_map["keybindsToml"]) if paths_map["keybindsToml"].exists() else None
    current_state = _sha256_path(paths_map["keybindsState"]) if paths_map["keybindsState"].exists() else None
    if master.exists() and not master.is_symlink():
        current_master = master.read_text(encoding="utf-8")
        if master_after and current_master == master_after.get("text"):
            if not dry_run:
                _restore_snapshot(manifest.get("snapshots", {}).get("master"), master)
        else:
            # User edited config after install: remove only our additions.
            canonical = None
            try:
                import umbriel_keybinds as binds
                canonical = binds.hydra_autostart_command()
            except Exception:
                canonical = None
            had_autostart_before = bool((master_after or {}).get("hadHydraAutostartBefore"))
            candidate = _surgical_remove(
                current_master,
                SESSION_INCLUDE,
                remove_autostart=not had_autostart_before,
                autostart_match=lambda item: (
                    ("hydra-runtime.sh" in item and "exec" in item)
                    or ("qs" in item and "hydra-shell" in item)
                    or (canonical is not None and item == canonical)
                ),
            )
            keybinds_removable = (
                not paths_map["keybindsToml"].exists()
                or keybinds_after.get("keybindsToml") == current_keybinds
            )
            if keybinds_removable and KEYBINDS_INCLUDE in candidate:
                try:
                    candidate = _edit_include(candidate, KEYBINDS_INCLUDE, add=False)
                except Exception as error:
                    problems.append(tr(f"Falha ao remover include de atalhos: {error}",
                                       f"Failed to remove keybind include: {error}"))
            if candidate != current_master and not dry_run:
                try:
                    _validate_native(candidate, master)
                    try:
                        master_mode = master.stat().st_mode & 0o777
                    except OSError:
                        master_mode = 0o644
                    _atomic_write(master, candidate, master_mode)
                except Exception as error:
                    problems.append(tr(f"Falha ao limpar config.toml; preservado: {error}",
                                       f"Failed to clean config.toml; preserved: {error}"))
    elif master.is_symlink():
        problems.append(tr("config.toml é link simbólico; preservado.", "config.toml is a symlink; preserved."))

    for key, path in (("keybindsToml", paths_map["keybindsToml"]),
                      ("keybindsState", paths_map["keybindsState"])):
        after_hash = keybinds_after.get(key)
        exists = path.exists()
        if after_hash is None:
            continue
        current = _sha256_path(path) if exists else None
        if current != after_hash:
            if exists:
                problems.append(tr(f"Arquivo de atalhos modificado preservado: {path}",
                                   f"Modified keybind file preserved: {path}"))
            continue
        snapshot = (manifest.get("snapshots") or {}).get(key)
        if not dry_run:
            _restore_snapshot(snapshot, path)
        if not exists and snapshot and snapshot.get("existed"):
            pass

    # Remove manifest, lock files and empty directories created by this install.
    if not dry_run:
        manifest_path.unlink(missing_ok=True)
        for lock_path, existed_before in (manifest.get("locksBefore") or {}).items():
            if not existed_before:
                try:
                    Path(lock_path).unlink(missing_ok=True)
                except OSError:
                    pass
        for directory in reversed(manifest.get("createdDirs") or []):
            try:
                Path(directory).rmdir()
            except OSError:
                pass
        dirs_before = manifest.get("dirsBefore") or {}
        for directory in sorted(dirs_before, key=lambda value: len(value), reverse=True):
            if not dirs_before[directory]:
                try:
                    Path(directory).rmdir()
                except OSError:
                    pass

    for problem in problems:
        _warn("  " + problem)
    if dry_run:
        _say(tr("Dry-run: rollback não alterou arquivos.", "Dry-run: rollback changed no files."))
    else:
        _say(tr("Sessão Hydra revertida.", "Hydra session rolled back."))
    return 0 if not problems else 1


def _check_umbriel_config(paths_map):
    issues = []
    master = paths_map["master"]
    if not master.is_file():
        return ["config.toml Ausente"]
    try:
        data = tomllib.loads(master.read_text(encoding="utf-8"))
    except (OSError, tomllib.TOMLDecodeError) as error:
        return [f"config.toml inválido: {error}"]
    include = data.get("include", {})
    required = include.get("files", []) if isinstance(include, dict) else []
    optional = include.get("optional", {}) if isinstance(include, dict) and isinstance(include.get("optional"), dict) else {}
    optional_files = optional.get("files", []) if isinstance(optional, dict) else []
    includes = list(required) + list(optional_files)
    if includes.count(KEYBINDS_INCLUDE) != 1:
        issues.append("include hydra/keybinds.toml ausente ou duplicado")
    if includes.count(SESSION_INCLUDE) != 1:
        issues.append("include hydra/session.toml ausente ou duplicado")
    general = data.get("general", {})
    autostart = general.get("autostart", []) if isinstance(general, dict) else []
    hydra_entries = []
    if isinstance(autostart, list):
        for item in autostart:
            if not isinstance(item, str):
                continue
            if ("hydra-runtime.sh" in item and "exec" in item) or ("qs" in item and "hydra-shell" in item):
                hydra_entries.append(item)
    if len(hydra_entries) != 1:
        issues.append("autostart Hydra ausente ou duplicado")
    else:
        try:
            import umbriel_keybinds as binds
            expected = binds.hydra_autostart_command()
            if hydra_entries[0] != expected:
                issues.append("autostart Hydra fora do comando canônico")
        except Exception:
            pass
    if shutil.which("umbriel"):
        result = subprocess.run(["umbriel", "config", "validate"], capture_output=True, text=True, timeout=20)
        if result.returncode:
            issues.append("umbriel config validate falhou")
    return issues


def _check_keyboard(paths_map):
    try:
        master_text = paths_map["master"].read_text(encoding="utf-8") if paths_map["master"].exists() else ""
        docs = _iter_umbriel_sources(paths_map["master"], master_text, None)
        keyboard = _table_values(docs, "input", "keyboard")
        if not keyboard:
            return False, "input.keyboard não configurado"
        if "numlock_toggle" not in keyboard:
            return False, "numlock_toggle ausente"
        if not keyboard.get("layout"):
            return False, "layout de teclado ausente"
        return True, f"layout={keyboard.get('layout')}"
    except Exception as error:
        return False, str(error)


def _check_launcher(paths_map):
    launcher = paths_map["launcher"]
    if not launcher.is_file():
        return False, "launcher ausente"
    if not os.access(launcher, os.X_OK):
        return False, "launcher sem permissão de execução"
    text = launcher.read_text(encoding="utf-8", errors="replace")
    if MANAGED_MARKER not in text:
        return False, "launcher não gerenciado pela Hydra"
    for token in ("XDG_CURRENT_DESKTOP=umbriel", "$HOME/.local/bin", "--safe", "session.log"):
        if token not in text:
            return False, f"launcher incompleto ({token})"
    return True, str(launcher)


def _check_desktop(paths_map):
    desktop = paths_map["desktop"]
    if not desktop.is_file():
        return False, "arquivo wayland-sessions ausente"
    text = desktop.read_text(encoding="utf-8", errors="replace")
    if "Type=Application" not in text or "Name=Hydra" not in text:
        return False, "entrada .desktop inválida"
    if str(paths_map["launcher"]) not in text.split("Exec=", 1)[-1].splitlines()[0]:
        return False, "Exec não aponta para start-hydra"
    return True, str(desktop)


def cmd_doctor(shell_dir_override=None, as_json=False):
    paths_map = paths()
    checks = []

    def add(name, ok, detail=""):
        checks.append({"name": name, "ok": bool(ok), "detail": detail})

    umbriel = shutil.which("umbriel")
    add("umbriel", bool(umbriel), umbriel or "umbriel não encontrado no PATH")

    runtime_script = paths_map["config"] / "quickshell/hydra-shell/Scripts/bash/hydra-runtime.sh"
    if not runtime_script.is_file():
        shell = _shell_dir(shell_dir_override)
        runtime_script = shell / "Scripts/bash/hydra-runtime.sh"
    runtime_ok = runtime_script.is_file()
    detail = str(runtime_script) if runtime_ok else "hydra-runtime.sh ausente"
    if runtime_ok:
        qs = shutil.which("qs") or shutil.which("quickshell")
        if not qs:
            wrapper = paths_map["home"] / ".local/bin/qs"
            if wrapper.is_file() and os.access(wrapper, os.X_OK):
                qs = str(wrapper)
        if not qs:
            runtime_ok = False
            detail = "Quickshell (qs) ausente"
        else:
            detail = f"{runtime_script} ({qs})"
            try:
                version_out = subprocess.run([qs, "--version"], capture_output=True, text=True, timeout=10)
                first_line = (version_out.stdout or version_out.stderr or "").strip().splitlines()
                line = first_line[0] if first_line else ""
                if "noctalia" in line.lower():
                    runtime_ok = False
                    detail = "Quickshell não oficial (noctalia)"
                else:
                    match = re.search(r"Quickshell\s+(\d+)\.(\d+)\.(\d+)", line, re.IGNORECASE)
                    if match:
                        version = tuple(int(part) for part in match.groups())
                        if version < (0, 3, 2):
                            runtime_ok = False
                            detail = f"Quickshell < 0.3.2 ({line})"
                        else:
                            detail = f"{runtime_script} ({qs} {'.'.join(map(str, version))})"
            except (OSError, subprocess.SubprocessError):
                pass
    add("runtime", runtime_ok, detail)

    ok, detail = _check_launcher(paths_map)
    add("launcher", ok, detail)
    ok, detail = _check_desktop(paths_map)
    add("wayland-session", ok, detail)

    issues = _check_umbriel_config(paths_map)
    add("umbriel-config", not issues, "; ".join(issues) if issues else "config.toml válido")
    add("binds", paths_map["keybindsToml"].is_file(), str(paths_map["keybindsToml"]) if paths_map["keybindsToml"].is_file() else "hydra/keybinds.toml ausente")
    add("session-fragment", paths_map["sessionToml"].is_file(), str(paths_map["sessionToml"]) if paths_map["sessionToml"].is_file() else "hydra/session.toml ausente")

    ok, detail = _check_keyboard(paths_map)
    add("keyboard", ok, detail)

    portal_ok = paths_map["portalPrefs"].is_file()
    portal_detail = str(paths_map["portalPrefs"]) if portal_ok else "umbriel-portals.conf ausente"
    if portal_ok:
        try:
            if "umbriel" not in paths_map["portalPrefs"].read_text(encoding="utf-8"):
                portal_ok = False
                portal_detail = "preferência sem backend umbriel"
        except OSError as error:
            portal_ok = False
            portal_detail = str(error)
    add("portal-preferences", portal_ok, portal_detail)

    picker_ok = False
    picker_detail = ""
    try:
        import portal_picker_config as picker
        state, _, _ = picker.snapshot()
        if state.get("enabled"):
            picker_ok = True
            picker_detail = "seletor Hydra ativo"
        else:
            official = False
            try:
                import hydra_share_picker as bridge
                bridge.official_picker()
                official = True
            except Exception:
                official = False
            if official:
                picker_detail = "seletor oficial sem personalização Hydra"
            else:
                picker_detail = "picker oficial ausente"
    except Exception as error:
        picker_detail = str(error)
    add("portal-picker", picker_ok, picker_detail)

    polkit_pkexec = shutil.which("pkexec")
    security_ok = True
    security_detail = "padrão habilitado"
    if paths_map["securityJson"].is_file():
        try:
            data = json.loads(paths_map["securityJson"].read_text(encoding="utf-8"))
            if isinstance(data, dict) and data.get("enabled") is False:
                security_ok = False
                security_detail = "agente polkit desativado em security.json"
            else:
                security_detail = "security.json habilitado"
        except (OSError, json.JSONDecodeError) as error:
            security_ok = False
            security_detail = f"security.json inválido: {error}"
    add("polkit", bool(polkit_pkexec) and security_ok,
        (str(polkit_pkexec) if polkit_pkexec else "pkexec ausente") + "; " + security_detail)

    dbus_tool = shutil.which("dbus-run-session") or shutil.which("dbus-daemon")
    add("dbus", bool(dbus_tool), dbus_tool or "dbus-run-session/dbus-daemon ausente")

    terminal = None
    for candidate in ("kitty", "alacritty", "foot", "wezterm", "xterm"):
        if shutil.which(candidate):
            terminal = candidate
            break
    add("terminal", bool(terminal), terminal or "nenhum terminal suportado no PATH")

    output_ok = paths_map["stateDir"].is_dir() and os.access(paths_map["stateDir"], os.W_OK | os.X_OK)
    output_detail = str(paths_map["stateDir"]) if output_ok else "diretório de estado da sessão ausente ou sem escrita"
    recovery_ok = output_ok and paths_map["launcher"].is_file() and "--safe" in paths_map["launcher"].read_text(encoding="utf-8", errors="replace")
    add("output-recovery", recovery_ok, output_detail)

    ready = all(item["ok"] for item in checks)
    if as_json:
        print(json.dumps({"ready": ready, "checks": checks}, ensure_ascii=False))
    else:
        _say(tr("Doctor da sessão Hydra:", "Hydra session doctor:"))
        for item in checks:
            tag = "[ok]" if item["ok"] else "[missing]"
            _say(f"  {tag:9s} {item['name']}: {item['detail']}")
        _say(tr("Sessão pronta.", "Session ready.") if ready else
             tr("Sessão incompleta; corrija os itens acima ou execute install novamente.",
                "Session incomplete; fix the items above or run install again."))
    return 0 if ready else 1


def usage():
    if _ui_lang() == "pt":
        print(
            "Uso: bash Scripts/bash/hydra-session.sh <install|rollback|doctor> [opções]\n\n"
            "  install   instala launcher TTY, entrada wayland-sessions, autostart/atalhos,\n"
            "            teclado, portal, polkit, variáveis de desktop e recuperação\n"
            "  rollback  reverte apenas o que foi instalado por este script\n"
            "  doctor    verifica a sessão (--json para saída JSON)\n\n"
            "Opções: --shell-dir DIR  --dry-run  --json  -h, --help"
        )
    else:
        print(
            "Usage: bash Scripts/bash/hydra-session.sh <install|rollback|doctor> [options]\n\n"
            "  install   installs the TTY launcher, wayland-sessions entry, autostart/binds,\n"
            "            keyboard, portal, polkit, desktop variables and recovery\n"
            "  rollback  reverses only what this script installed\n"
            "  doctor    verifies the session (--json for JSON output)\n\n"
            "Options: --shell-dir DIR  --dry-run  --json  -h, --help"
        )


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    if not args or args[0] in ("-h", "--help"):
        usage()
        return 0 if args and args[0] in ("-h", "--help") else 2
    command = args[0]
    rest = args[1:]
    dry_run = False
    as_json = False
    shell_dir = None
    index = 0
    while index < len(rest):
        arg = rest[index]
        if arg == "--dry-run":
            dry_run = True
        elif arg == "--json":
            as_json = True
        elif arg == "--shell-dir":
            index += 1
            if index >= len(rest):
                raise SessionError("--shell-dir requer um caminho")
            shell_dir = rest[index]
        elif arg.startswith("--shell-dir="):
            shell_dir = arg.split("=", 1)[1]
        elif arg in ("-h", "--help"):
            usage()
            return 0
        else:
            raise SessionError(tr(f"Opção desconhecida: {arg}", f"Unknown option: {arg}"))
        index += 1
    if command == "install":
        return cmd_install(shell_dir, dry_run)
    if command == "rollback":
        return cmd_rollback(shell_dir, dry_run)
    if command in ("doctor", "status"):
        return cmd_doctor(shell_dir, as_json)
    raise SessionError(tr(f"Comando desconhecido: {command}", f"Unknown command: {command}"))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SessionError as error:
        print("hydra-session: " + str(error), file=sys.stderr)
        sys.exit(1)
    except (OSError, subprocess.SubprocessError, tomllib.TOMLDecodeError, json.JSONDecodeError) as error:
        print("hydra-session: " + str(error), file=sys.stderr)
        sys.exit(1)
