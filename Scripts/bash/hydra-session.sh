#!/usr/bin/env bash
# Hydra native session installer / doctor / rollback.
#
#   install   installs the TTY launcher (~/.local/bin/start-hydra), the
#             wayland-sessions entry, Umbriel autostart/binds, keyboard,
#             portal preferences/picker, polkit defaults, desktop variables,
#             terminal and recovery settings.
#   rollback  reverses only the pieces installed by this script.
#   doctor    verifies the installed session.
#
# All work happens as the current user; this script never calls sudo.
set -euo pipefail

SCRIPT_DIR="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(cd -P -- "$SCRIPT_DIR/../.." && pwd)"
PYTHON_HELPER="$SHELL_DIR/Scripts/python/hydra_session.py"

locale_raw="${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}"
case "$locale_raw" in
  pt*|*_BR*|*_PT*) UI_LANG=pt ;;
  *) UI_LANG=en ;;
esac
choose() { if [[ "$UI_LANG" == pt ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
die() { printf 'hydra-session: %s\n' "$(choose "$1" "$2")" >&2; exit 1; }

usage() {
  if [[ "$UI_LANG" == pt ]]; then
    cat <<'MSG'
Uso: bash Scripts/bash/hydra-session.sh <install|rollback|doctor> [opções]

  install   instala launcher TTY (~/.local/bin/start-hydra), entrada em
            wayland-sessions, autostart/atalhos Umbriel, teclado, portal,
            polkit, D-Bus, variáveis de desktop, terminal e recuperação
  rollback  reverte apenas o que este script instalou
  doctor    verifica a sessão instalada (--json para JSON)

Opções: --shell-dir DIR  --dry-run  --json  -h, --help
MSG
  else
    cat <<'MSG'
Usage: bash Scripts/bash/hydra-session.sh <install|rollback|doctor> [options]

  install   installs the TTY launcher (~/.local/bin/start-hydra), the
            wayland-sessions entry, Umbriel autostart/binds, keyboard, portal,
            polkit, D-Bus, desktop variables, terminal and recovery
  rollback  reverses only what this script installed
  doctor    verifies the installed session (--json for JSON)

Options: --shell-dir DIR  --dry-run  --json  -h, --help
MSG
  fi
}

if [[ $# -eq 0 ]]; then
  usage >&2
  exit 2
fi
case "$1" in
  -h|--help) usage; exit 0 ;;
  install|rollback|doctor|status) ;;
  *) die "Comando desconhecido: $1 (use --help)" "Unknown command: $1 (use --help)" ;;
esac

command -v python3 >/dev/null 2>&1 ||
  die "python3 é necessário para configurar a sessão." "python3 is required to configure the session."
[[ -f "$PYTHON_HELPER" ]] ||
  die "Provisionador de sessão ausente: $PYTHON_HELPER" "Session provisioner missing: $PYTHON_HELPER"

# Default to this checkout unless the caller passed --shell-dir explicitly.
has_shell_dir=false
for arg in "$@"; do
  case "$arg" in --shell-dir|--shell-dir=*) has_shell_dir=true ;; esac
done
if $has_shell_dir; then
  exec python3 "$PYTHON_HELPER" "$@"
else
  exec python3 "$PYTHON_HELPER" "$@" --shell-dir "$SHELL_DIR"
fi
