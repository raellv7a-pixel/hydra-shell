#!/usr/bin/env bash
# Hydra graphical login helper — SDDM + sessão Wayland Hydra no próximo boot.
#
#   install  - instala sddm/xorg-server via sudo pacman, garante a entrada de
#              sessão segura do usuário e ativa o SDDM sem iniciar nada.
#   doctor   - verifica pacotes, sessão, entrada segura, DM e default.target.
#   rollback - remove apenas arquivos gerenciados e restaura DM/default.target
#              originais registrados na instalação.
#
# HYDRA_LOGIN=tty dispensa o display manager (não instala/ativa SDDM e reverte
# alterações de DM feitas por este helper).
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hydra-login"
STATE_FILE="$STATE_DIR/state"

WRAPPER="/usr/local/libexec/hydra-login-session"
DESKTOP="/usr/share/wayland-sessions/hydra-login.desktop"
DM_LINK="/etc/systemd/system/display-manager.service"
PACKAGES=(sddm xorg-server)
MARKER="# hydra-login managed"

ST_MODE=""
ST_ORIG_DM_EXISTED=""
ST_ORIG_DM_TARGET=""
ST_ORIG_SDDM_ENABLED=""
ST_ORIG_DEFAULT_TARGET=""
ST_DM_CONFIGURED=0

log()  { printf '==> %s\n' "$*"; }
warn() { printf 'aviso: %s\n' "$*" >&2; }
die()  { printf 'erro: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Uso: bash Scripts/bash/hydra-login.sh <comando>
  install      instala SDDM mínimo e entrada de sessão Hydra; não inicia/reloga
  doctor       valida a instalação sem alterar nada
  rollback     remove arquivos gerenciados e restaura DM/default.target originais

Variáveis:
  HYDRA_LOGIN=tty   dispensa o display manager (não instala/ativa SDDM)
EOF
}

need_sudo() {
  command -v sudo >/dev/null 2>&1 || die "sudo é necessário para configurar o sistema."
}

require_non_root() {
  if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    die "Não execute como root — o helper usa sudo apenas nas operações de sistema."
  fi
}

dm_target() {
  if [[ -L $DM_LINK ]]; then
    readlink -f -- "$DM_LINK" 2>/dev/null || true
  elif [[ -e $DM_LINK ]]; then
    printf '%s\n' "$DM_LINK"
  fi
}

is_sddm_target() {
  [[ -n ${1:-} && "$(basename -- "$1")" == "sddm.service" ]]
}

sddm_currently_enabled() {
  local out
  out="$(systemctl is-enabled sddm.service 2>/dev/null || true)"
  [[ "$out" == enabled* ]]
}

state_get() {
  [[ -f $STATE_FILE ]] || return 0
  sed -n "s/^$1=//p" "$STATE_FILE" | head -n 1
}

capture_system_originals() {
  local cur
  cur="$(dm_target)"
  ST_ORIG_DM_EXISTED=0
  ST_ORIG_DM_TARGET=""
  if [[ -n $cur ]]; then
    ST_ORIG_DM_EXISTED=1
    ST_ORIG_DM_TARGET=$cur
  fi
  ST_ORIG_SDDM_ENABLED=0
  if sddm_currently_enabled; then ST_ORIG_SDDM_ENABLED=1; fi
  ST_ORIG_DEFAULT_TARGET="$(systemctl get-default 2>/dev/null || true)"
}

load_state() {
  if [[ -f $STATE_FILE ]]; then
    ST_MODE="$(state_get mode)"
    ST_ORIG_DM_EXISTED="$(state_get original_dm_existed)"
    ST_ORIG_DM_TARGET="$(state_get original_dm_target)"
    ST_ORIG_SDDM_ENABLED="$(state_get original_sddm_enabled)"
    ST_ORIG_DEFAULT_TARGET="$(state_get original_default_target)"
    ST_DM_CONFIGURED="$(state_get dm_configured)"
    ST_DM_CONFIGURED="${ST_DM_CONFIGURED:-0}"
  else
    ST_MODE=""
    ST_DM_CONFIGURED=0
    capture_system_originals
  fi
}

save_state() {
  local tmp
  mkdir -p -- "$STATE_DIR"
  tmp="$STATE_DIR/.state.$$"
  {
    printf '# hydra-login state\n'
    printf 'mode=%s\n' "${ST_MODE:-}"
    printf 'original_dm_existed=%s\n' "${ST_ORIG_DM_EXISTED:-0}"
    printf 'original_dm_target=%s\n' "${ST_ORIG_DM_TARGET:-}"
    printf 'original_sddm_enabled=%s\n' "${ST_ORIG_SDDM_ENABLED:-0}"
    printf 'original_default_target=%s\n' "${ST_ORIG_DEFAULT_TARGET:-}"
    printf 'dm_configured=%s\n' "${ST_DM_CONFIGURED:-0}"
  } > "$tmp"
  chmod 600 -- "$tmp"
  mv -f -- "$tmp" "$STATE_FILE"
}

ensure_session() {
  if [[ -x "$HOME/.local/bin/start-hydra" ]]; then
    log "Sessão do usuário já presente: $HOME/.local/bin/start-hydra"
    return 0
  fi
  local helper="$SCRIPT_DIR/hydra-session.sh"
  if [[ -f $helper ]]; then
    log "Chamando hydra-session.sh install para criar a sessão Wayland Hydra..."
    bash "$helper" install
  else
    warn "hydra-session.sh não encontrado no checkout; a sessão Hydra depende dele."
  fi
  if [[ ! -x "$HOME/.local/bin/start-hydra" ]]; then
    warn "~/.local/bin/start-hydra ainda ausente ou não executável."
  fi
}

find_helper_session() {
  local dir f
  # SDDM enumerates system sessions before the user's home is available.
  for dir in /usr/share/wayland-sessions; do
    [[ -d $dir ]] || continue
    shopt -s nullglob
    for f in "$dir"/*.desktop; do
      [[ "$f" == "$DESKTOP" ]] && continue
      [[ -f $f ]] || continue
      grep -Fq "$MARKER" "$f" 2>/dev/null && continue
      if grep -Eqi '(^Name=.*hydra|start-hydra)' "$f" 2>/dev/null; then
        shopt -u nullglob
        printf '%s\n' "$f"
        return 0
      fi
    done
    shopt -u nullglob
  done
  return 1
}

owned_file() {
  local f=$1
  [[ -f $f && ! -L $f ]] && sudo grep -Fq "$MARKER" "$f" >/dev/null 2>&1
}

write_wrapper() {
  if [[ -e $WRAPPER || -L $WRAPPER ]]; then
    if [[ -L $WRAPPER || ! -f $WRAPPER ]] || ! sudo grep -Fq "$MARKER" "$WRAPPER" >/dev/null 2>&1; then
      die "$WRAPPER já existe e não pertence ao hydra-login; não sobrescrevo."
    fi
  fi
  sudo install -d -m 0755 -- "$(dirname -- "$WRAPPER")"
  sudo tee "$WRAPPER" >/dev/null <<'EOF'
#!/bin/sh
# hydra-login managed wrapper — inicia a sessão Hydra do usuário logado.
set -eu
if [ "$(id -u)" -eq 0 ]; then
    printf '%s\n' 'hydra-login: não iniciar sessão gráfica como root' >&2
    exit 1
fi
if [ -z "${HOME:-}" ] || [ ! -d "$HOME" ]; then
    printf '%s\n' 'hydra-login: HOME ausente para o usuário da sessão' >&2
    exit 1
fi
start="$HOME/.local/bin/start-hydra"
if [ ! -x "$start" ]; then
    printf 'hydra-login: %s não encontrado ou não executável\n' "$start" >&2
    exit 1
fi
exec /bin/bash -l -c 'exec "$HOME/.local/bin/start-hydra"'
EOF
  sudo chown root:root "$WRAPPER"
  sudo chmod 0755 "$WRAPPER"
}

write_desktop() {
  if [[ -e $DESKTOP || -L $DESKTOP ]]; then
    if [[ -L $DESKTOP || ! -f $DESKTOP ]] || ! sudo grep -Fq "$MARKER" "$DESKTOP" >/dev/null 2>&1; then
      die "$DESKTOP já existe e não pertence ao hydra-login; não sobrescrevo."
    fi
  fi
  sudo install -d -m 0755 -- "$(dirname -- "$DESKTOP")"
  sudo tee "$DESKTOP" >/dev/null <<EOF
[Desktop Entry]
$MARKER
Name=Hydra
Comment=Sessão Wayland nativa do Hydra
Exec=$WRAPPER
TryExec=$WRAPPER
Type=Application
DesktopNames=Hydra
EOF
  sudo chown root:root "$DESKTOP"
  sudo chmod 0644 "$DESKTOP"
}

remove_owned_file() {
  local f=$1
  if [[ ! -e $f && ! -L $f ]]; then
    return 0
  fi
  if owned_file "$f"; then
    sudo rm -f -- "$f"
    log "Removido arquivo gerenciado: $f"
  else
    warn "$f não pertence ao hydra-login; preservado."
  fi
}

setup_session_entry() {
  local helper_entry
  if helper_entry="$(find_helper_session)"; then
    log "Entrada de sessão Hydra já fornecida por $helper_entry; não gero fallback."
    if [[ -e $DESKTOP || -L $DESKTOP ]]; then remove_owned_file "$DESKTOP"; fi
    if [[ -e $WRAPPER || -L $WRAPPER ]]; then remove_owned_file "$WRAPPER"; fi
    return 0
  fi
  write_wrapper
  write_desktop
  log "Entrada de sessão segura instalada: $DESKTOP -> $WRAPPER"
}

restore_dm_from_state() {
  [[ "${ST_DM_CONFIGURED:-0}" == 1 ]] || return 0

  if [[ "${ST_ORIG_SDDM_ENABLED:-0}" != 1 ]]; then
    sudo systemctl disable --no-reload sddm.service >/dev/null 2>&1 || true
  fi

  if [[ "${ST_ORIG_DM_EXISTED:-0}" == 1 && -n "${ST_ORIG_DM_TARGET:-}" ]]; then
    sudo ln -sfn -- "$ST_ORIG_DM_TARGET" "$DM_LINK"
  else
    local cur
    cur="$(dm_target)"
    if is_sddm_target "$cur"; then
      sudo rm -f -- "$DM_LINK"
    fi
  fi

  if [[ "${ST_ORIG_SDDM_ENABLED:-0}" == 1 ]]; then
    sudo systemctl enable --no-reload sddm.service >/dev/null 2>&1 || true
  fi

  if [[ -n "${ST_ORIG_DEFAULT_TARGET:-}" ]]; then
    local curdef
    curdef="$(systemctl get-default 2>/dev/null || true)"
    if [[ "$curdef" != "$ST_ORIG_DEFAULT_TARGET" ]]; then
      sudo systemctl set-default "$ST_ORIG_DEFAULT_TARGET" >/dev/null
    fi
  fi
  log "Display manager e default.target originais restaurados."
}

configure_sddm_dm() {
  local cur
  cur="$(dm_target)"
  if [[ -n $cur ]] && ! is_sddm_target "$cur"; then
    warn "Outro display manager já configurado ($cur); não sobrescrevo."
    if [[ "${ST_DM_CONFIGURED:-0}" == 1 ]]; then
      ST_DM_CONFIGURED=0
    fi
    ST_MODE=sddm
    save_state
    return 0
  fi

  if [[ "${ST_DM_CONFIGURED:-0}" != 1 ]]; then
    capture_system_originals
  fi
  ST_MODE=sddm
  ST_DM_CONFIGURED=1
  save_state

  sudo systemctl enable --no-reload sddm.service >/dev/null
  if [[ "$(systemctl get-default 2>/dev/null || true)" != "graphical.target" ]]; then
    sudo systemctl set-default graphical.target >/dev/null
  fi
  log "SDDM ativado para o próximo boot (sem iniciar/relogar) e default.target=graphical.target."
}

cmd_install() {
  (($# == 0)) || die "install não aceita argumentos."
  local mode="${HYDRA_LOGIN:-sddm}"
  case "$mode" in
    sddm|tty) ;;
    *) die "HYDRA_LOGIN inválido: $mode (use sddm ou tty)." ;;
  esac

  need_sudo
  load_state
  ensure_session
  setup_session_entry

  if [[ $mode == tty ]]; then
    log "HYDRA_LOGIN=tty: dispensando o display manager."
    if [[ "${ST_DM_CONFIGURED:-0}" == 1 ]]; then
      restore_dm_from_state
    fi
    ST_MODE=tty
    ST_DM_CONFIGURED=0
    save_state
    log "Modo tty aplicado: nenhum display manager foi ativado por este helper."
    return 0
  fi

  command -v pacman >/dev/null 2>&1 || die "pacman é necessário para instalar SDDM."
  log "Instalando pacotes necessários: ${PACKAGES[*]}"
  sudo pacman -S --needed --noconfirm "${PACKAGES[@]}"
  configure_sddm_dm
  log "Login gráfico configurado. Nada foi iniciado ou reiniciado; vale no próximo boot."
}

file_owned_root() {
  local f=$1 owner
  [[ -f $f && ! -L $f ]] || return 1
  owner="$(stat -c '%u:%g' -- "$f" 2>/dev/null || true)"
  [[ "$owner" == "0:0" ]]
}

file_not_group_world_writable() {
  local f=$1 bits
  bits="$(stat -c '%a' -- "$f" 2>/dev/null || true)"
  [[ -n $bits ]] || return 1
  if (( (8#$bits & 8#022) != 0 )); then return 1; fi
  return 0
}

cmd_doctor() {
  local failed=0 mode state_mode helper_entry target def
  state_mode="$(state_get mode)"
  mode="${state_mode:-${HYDRA_LOGIN:-sddm}}"

  ok()  { printf '  ok: %s\n' "$*"; }
  bad() { printf '  falha: %s\n' "$*"; failed=$((failed + 1)); }
  note(){ printf '  aviso: %s\n' "$*"; }

  log "Doctor hydra-login (modo: $mode)"

  if [[ -x "$HOME/.local/bin/start-hydra" ]]; then
    ok "~/.local/bin/start-hydra executável"
  else
    bad "~/.local/bin/start-hydra ausente ou não executável"
  fi

  if [[ -f "$SCRIPT_DIR/hydra-session.sh" ]]; then
    ok "hydra-session.sh presente no checkout"
  else
    note "hydra-session.sh ainda não está disponível no checkout"
  fi

  helper_entry="$(find_helper_session || true)"
  if [[ -n $helper_entry ]]; then
    ok "entrada de sessão Hydra fornecida pelo helper: $helper_entry"
  elif [[ -f $DESKTOP && ! -L $DESKTOP ]]; then
    if file_owned_root "$DESKTOP" && file_not_group_world_writable "$DESKTOP" &&
       grep -Fq "$MARKER" "$DESKTOP" 2>/dev/null &&
       grep -Fq "Exec=$WRAPPER" "$DESKTOP" 2>/dev/null; then
      ok "entrada de sessão gerenciada: $DESKTOP"
    else
      bad "entrada de sessão em $DESKTOP insegura ou inválida"
    fi
  else
    bad "nenhuma entrada de sessão Wayland Hydra encontrada"
  fi

  if [[ -f $WRAPPER && ! -L $WRAPPER ]]; then
    if file_owned_root "$WRAPPER" && file_not_group_world_writable "$WRAPPER" &&
       grep -Fq "$MARKER" "$WRAPPER" 2>/dev/null &&
       grep -Fq 'start-hydra' "$WRAPPER" 2>/dev/null &&
       ! grep -Fq '/home/' "$WRAPPER" 2>/dev/null; then
      ok "wrapper seguro: $WRAPPER"
    else
      bad "wrapper em $WRAPPER insegura ou inválido"
    fi
  elif [[ -z $helper_entry ]]; then
    bad "wrapper ausente: $WRAPPER"
  fi

  if [[ $mode == tty ]]; then
    if [[ "${state_mode:-}" == tty && "$(state_get dm_configured)" == 0 ]]; then
      ok "modo tty aplicado: display manager dispensado"
    else
      bad "modo tty ainda não aplicado (ou DM ainda gerenciado)"
    fi
  elif [[ $mode == sddm ]]; then
    local pkg
    for pkg in "${PACKAGES[@]}"; do
      if pacman -Q "$pkg" >/dev/null 2>&1; then
        ok "pacote instalado: $pkg"
      else
        bad "pacote ausente: $pkg"
      fi
    done

    target="$(dm_target)"
    if is_sddm_target "$target"; then
      ok "display-manager.service aponta para sddm"
    elif [[ -n $target ]]; then
      bad "outro display manager ativo ($target); não sobrescrito"
    else
      bad "display-manager.service ausente; SDDM não ativado"
    fi

    def="$(systemctl get-default 2>/dev/null || true)"
    if [[ "$def" == "graphical.target" ]]; then
      ok "default.target=graphical.target"
    else
      bad "default.target=${def:-desconhecido} (esperado graphical.target)"
    fi

    if grep -Rsq '^\[Autologin\]' /etc/sddm.conf /etc/sddm.conf.d 2>/dev/null; then
      note "configuração SDDM existente contém seção [Autologin]; o hydra-login não a alterou"
    fi
  else
    bad "valor inválido de HYDRA_LOGIN: $mode"
  fi

  if (( failed == 0 )); then
    log "Doctor: OK"
    return 0
  fi
  warn "Doctor: $failed problema(s) encontrado(s)."
  return 1
}

cmd_rollback() {
  (($# == 0)) || die "rollback não aceita argumentos."
  need_sudo
  local had_state=0
  if [[ -f $STATE_FILE ]]; then
    had_state=1
    load_state
    if [[ "${ST_DM_CONFIGURED:-0}" == 1 ]]; then
      restore_dm_from_state
    fi
  fi

  remove_owned_file "$WRAPPER"
  remove_owned_file "$DESKTOP"

  if (( had_state == 1 )); then
    rm -f -- "$STATE_FILE"
    rmdir -- "$STATE_DIR" 2>/dev/null || true
  fi
  log "Rollback concluído; pacotes do sistema e a sessão do usuário foram preservados."
}

cmd="${1:-help}"
if (($#)); then shift; fi
case "$cmd" in
  install)  cmd_install "$@" ;;
  doctor)   if cmd_doctor "$@"; then exit 0; else exit 1; fi ;;
  rollback) cmd_rollback "$@" ;;
  help|-h|--help) usage ;;
  *) usage >&2; exit 2 ;;
esac
