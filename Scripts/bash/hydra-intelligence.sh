#!/usr/bin/env bash
# Install or roll back the per-user Hydra Intelligence CLI and timer.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CHECKOUT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
PYTHON_SCRIPT="$CHECKOUT/Scripts/python/hydra_intelligence.py"
HOME_DIR="${HOME:?HOME is required}"
LOCAL_BIN="$HOME_DIR/.local/bin"
CLI_PATH="$LOCAL_BIN/hydra-intelligence"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME_DIR/.config}"
UNITS_DIR="$CONFIG_HOME/systemd/user"
SERVICE_NAME="hydra-intelligence.service"
TIMER_NAME="hydra-intelligence.timer"
PYTHON_BIN="${PYTHON:-$(command -v python3 || true)}"
ROLLBACK_DIR=""

if [[ "${HYDRA_LANG:-${LC_ALL:-${LANG:-}}}" == pt* ]]; then
  PT=true
else
  PT=false
fi
say() {
  if $PT; then printf '\033[1;36m==>\033[0m %s\n' "$1"; else printf '\033[1;36m==>\033[0m %s\n' "$2"; fi
}
warn() {
  if $PT; then printf '\033[1;33m!!\033[0m %s\n' "$1" >&2; else printf '\033[1;33m!!\033[0m %s\n' "$2" >&2; fi
}
die() {
  if $PT; then printf '\033[1;31mxx\033[0m %s\n' "$1" >&2; else printf '\033[1;31mxx\033[0m %s\n' "$2" >&2; fi
  exit 1
}

usage() {
  cat <<'EOF'
Usage: hydra-intelligence.sh <install|rollback>

  install   Initialize the private vault, install ~/.local/bin/hydra-intelligence
            and the per-user systemd service/timer. Idempotent, no sudo.
  rollback  Disable the timer and remove the CLI and unit files.
            The vault and all memory are preserved.

  install   Inicializa o cofre privado, instala ~/.local/bin/hydra-intelligence
            e o serviço/timer systemd de usuário. Idempotente, sem sudo.
  rollback  Desliga o timer e remove CLI e unidades. Preserva o cofre e a memória.
EOF
}

systemd_available() {
  [[ "${HYDRA_INTELLIGENCE_NO_SYSTEMD:-0}" != "1" ]] &&
    command -v systemctl >/dev/null 2>&1 &&
    systemctl --user show-environment >/dev/null 2>&1
}

quote_systemd() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  value="${value//%/%%}"
  printf '"%s"' "$value"
}

write_atomic() {
  local destination="$1" mode="$2" content="$3"
  local temporary
  temporary="$(mktemp "${destination}.tmp.XXXXXX")"
  chmod "$mode" "$temporary"
  printf '%s' "$content" > "$temporary"
  mv -f "$temporary" "$destination"
}

render_service() {
  local python_arg checkout_arg documentation
  python_arg="$(quote_systemd "$PYTHON_BIN")"
  checkout_arg="$(quote_systemd "$PYTHON_SCRIPT")"
  documentation="file://$CHECKOUT/.agents/skills/hydra-intelligence/SKILL.md"
  cat <<EOF
[Unit]
Description=Hydra Intelligence vault inventory regeneration
Documentation=$documentation
After=graphical-session.target

[Service]
Type=oneshot
ExecStart=$python_arg $checkout_arg index --quiet
WorkingDirectory=%h
Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin
Environment=PYTHONUNBUFFERED=1
Nice=10
EOF
}

render_timer() {
  local documentation
  documentation="file://$CHECKOUT/.agents/skills/hydra-intelligence/SKILL.md"
  cat <<EOF
[Unit]
Description=Regenerate Hydra Intelligence inventory
Documentation=$documentation

[Timer]
OnBootSec=2min
OnUnitActiveSec=1h
Persistent=true
Unit=$SERVICE_NAME

[Install]
WantedBy=timers.target
EOF
}

restore_install_changes() {
  local name path
  if [[ -n "$ROLLBACK_DIR" && -d "$ROLLBACK_DIR" ]]; then
    if [[ -f "$ROLLBACK_DIR/cli" ]]; then
      cp -a "$ROLLBACK_DIR/cli" "$CLI_PATH"
    elif [[ -f "$ROLLBACK_DIR/cli-created" ]]; then
      rm -f "$CLI_PATH"
    fi
    for name in "$SERVICE_NAME" "$TIMER_NAME"; do
      path="$UNITS_DIR/$name"
      if [[ -f "$ROLLBACK_DIR/$name" ]]; then
        cp -a "$ROLLBACK_DIR/$name" "$path"
      else
        rm -f "$path"
      fi
    done
  fi
}

cleanup() {
  restore_install_changes || true
  if [[ -n "$ROLLBACK_DIR" ]]; then rm -rf "$ROLLBACK_DIR"; fi
}

install_cli() {
  mkdir -p "$LOCAL_BIN"
  if [[ -e "$CLI_PATH" || -L "$CLI_PATH" ]]; then
    cp -a "$CLI_PATH" "$ROLLBACK_DIR/cli"
  else
    printf '1' > "$ROLLBACK_DIR/cli-created"
  fi
  local wrapper temporary
  wrapper="#!/usr/bin/env bash
# hydra-intelligence-cli: managed by Scripts/bash/hydra-intelligence.sh
exec $(printf '%q' "$PYTHON_BIN") $(printf '%q' "$PYTHON_SCRIPT") \"\$@\"
"
  temporary="$(mktemp "${CLI_PATH}.tmp.XXXXXX")"
  chmod 755 "$temporary"
  printf '%s' "$wrapper" > "$temporary"
  mv -f "$temporary" "$CLI_PATH"
}

install_units() {
  local name path
  mkdir -p "$UNITS_DIR"
  for name in "$SERVICE_NAME" "$TIMER_NAME"; do
    path="$UNITS_DIR/$name"
    if [[ -e "$path" || -L "$path" ]]; then
      cp -a "$path" "$ROLLBACK_DIR/$name"
    fi
    if [[ "$name" == "$SERVICE_NAME" ]]; then
      write_atomic "$path" 0644 "$(render_service)
"
    else
      write_atomic "$path" 0644 "$(render_timer)
"
    fi
  done
}

managed() {
  [[ -f $1 && ! -L $1 ]] && grep -Eq '^(# hydra-intelligence-cli: managed|Documentation=file://.*/\.agents/skills/hydra-intelligence/SKILL.md$)' "$1"
}

do_install() {
  [[ "${EUID:-$(id -u)}" -ne 0 ]] || die \
    "Não execute como root; a instalação é do usuário." \
    "Do not run as root; installation is per-user."
  [[ -n "$PYTHON_BIN" && -x "$PYTHON_BIN" ]] || die \
    "python3 não encontrado." "python3 was not found."
  [[ -f "$PYTHON_SCRIPT" ]] || die \
    "Script Python ausente em $PYTHON_SCRIPT" \
    "Python implementation missing at $PYTHON_SCRIPT"

  local existing
  for existing in "$CLI_PATH" "$UNITS_DIR/$SERVICE_NAME" "$UNITS_DIR/$TIMER_NAME"; do
    if [[ -L $existing || -e $existing ]] && ! managed "$existing"; then
      die "Arquivo não gerenciado: $existing" "Unmanaged file: $existing"
    fi
  done
  say "Inicializando o cofre privado" "Initializing the private vault"
  if ! "$PYTHON_BIN" "$PYTHON_SCRIPT" index --quiet; then
    die "Falha ao inicializar o cofre." "Failed to initialize the vault."
  fi

  ROLLBACK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hydra-intelligence-install.XXXXXX")"
  trap 'cleanup' ERR

  say "Instalando CLI em $CLI_PATH" "Installing CLI at $CLI_PATH"
  install_cli

  say "Instalando unidades systemd de usuário" "Installing per-user systemd units"
  install_units

  if systemd_available; then
    systemctl --user daemon-reload >/dev/null 2>&1 || warn \
      "Falha ao recarregar o systemd de usuário." "Failed to reload user systemd."
    systemctl --user enable --now "$TIMER_NAME" >/dev/null 2>&1 || warn \
      "Não foi possível ativar $TIMER_NAME." "Could not enable $TIMER_NAME."
  else
    warn "systemd de usuário indisponível; unidades gravadas sem ativação." \
      "User systemd unavailable; unit files written but not enabled."
  fi

  trap - ERR
  rm -rf "$ROLLBACK_DIR"
  ROLLBACK_DIR=""
  say "Hydra Intelligence instalado (cofre preservado)." \
    "Hydra Intelligence installed (vault preserved)."
}

do_rollback() {
  [[ "${EUID:-$(id -u)}" -ne 0 ]] || die \
    "Não execute como root; o rollback é do usuário." \
    "Do not run as root; rollback is per-user."

  if systemd_available; then
    systemctl --user disable --now "$TIMER_NAME" >/dev/null 2>&1 || true
  fi

  if [[ -f "$CLI_PATH" ]] && grep -q 'hydra-intelligence-cli: managed' "$CLI_PATH" 2>/dev/null; then
    rm -f "$CLI_PATH"
  fi
  local unit
  for unit in "$UNITS_DIR/$SERVICE_NAME" "$UNITS_DIR/$TIMER_NAME"; do
    if managed "$unit"; then rm -f "$unit"; fi
  done
  if systemd_available; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
  fi
  say "CLI e unidades removidos; cofre e memória preservados." \
    "CLI and units removed; vault and memory preserved."
}

case "${1:-}" in
  install) do_install ;;
  rollback|--rollback) do_rollback ;;
  -h|--help|help) usage ;;
  "") usage >&2; exit 2 ;;
  *) printf 'Unknown command: %s\n' "$1" >&2; usage >&2; exit 2 ;;
esac
