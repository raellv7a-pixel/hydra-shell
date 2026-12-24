#!/usr/bin/env bash
#
# hydra-shell installer — Arch Linux / CachyOS only.
#
# Personal bootstrap for a clean CachyOS/Arch session: installs the real
# runtime packages, positions the hydra-shell checkout (from a local snapshot,
# including uncommitted changes and checkouts without .git, or from the remote
# branch when piped through curl), calls the runtime/session/intelligence
# helpers, builds the native Qt/PipeWire modules and keeps a reversible backup
# of every replaced checkout.
#
# Usage:
#   bash Scripts/bash/install.sh [flags]
#   curl -fsSL https://raw.githubusercontent.com/raellv7a-pixel/hydra-shell/legacy-v4/Scripts/bash/install.sh | bash -s -- [flags]
#
# Flags:
#   -y, --yes           skip interactive confirmation
#   -n, --dry-run       print the plan/actions without changing anything
#       --skip-optional skip optional packages/features
#       --doctor        check the installed environment without changing it
#       --rollback      call session/intelligence rollback and restore the
#                       previous checkout backup (nothing is deleted)
#   -h, --help          show this help
#
# Idempotent and reversible: every existing install is backed up beside the
# checkout before replacement; rollback swaps the backup back and preserves the
# current tree as a new backup.
set -Eeuo pipefail
export PATH="$HOME/.local/bin:$PATH"
export HYDRA_LOGIN="${HYDRA_LOGIN:-sddm}"

# ── locale (pt-BR / English) ───────────────────────────────────────────────
locale_raw="${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}"
case "$locale_raw" in
  pt*|*_BR*|*_PT*) UI_LANG=pt ;;
  *) UI_LANG=en ;;
esac
choose() { if [[ "$UI_LANG" == pt ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }

if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-}" != dumb ]]; then
  C_RESET=$'\033[0m'; C_CYAN=$'\033[1;36m'; C_YELLOW=$'\033[1;33m'; C_RED=$'\033[1;31m'
else
  C_RESET=""; C_CYAN=""; C_YELLOW=""; C_RED=""
fi

info()    { printf '\n%s==>%s %s\n' "$C_CYAN" "$C_RESET" "$*"; }
warn()    { printf '%s!!%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
die()     { printf '%sxx%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }
info_msg(){ info "$(choose "$1" "$2")"; }
warn_msg(){ warn "$(choose "$1" "$2")"; }
die_msg() { die "$(choose "$1" "$2")"; }

STEP=0
TOTAL_STEPS=0
step_msg() {
  STEP=$((STEP + 1))
  info "[$STEP/$TOTAL_STEPS] $(choose "$1" "$2")"
}

show_help() {
  if [[ "$UI_LANG" == pt ]]; then
    cat <<'EOF'
hydra-shell — instalador para Arch Linux / CachyOS (sessão Umbriel)

Uso:
  bash Scripts/bash/install.sh [opções]
  curl -fsSL https://raw.githubusercontent.com/raellv7a-pixel/hydra-shell/legacy-v4/Scripts/bash/install.sh | bash -s -- [opções]

Opções:
  -y, --yes            não pede confirmação
  -n, --dry-run        mostra o plano e o que seria feito, sem alterar nada
      --skip-optional  não instala pacotes/extras opcionais
      --tty            mantém login por console em vez de ativar SDDM
      --agent=codex    instala Codex ou use --agent=opencode (sem conectar)
      --doctor         diagnostica o ambiente sem alterar nada (sai != 0 se faltar algo obrigatório)
      --rollback       chama session/intelligence com "rollback" e restaura o checkout anterior
  -h, --help           mostra esta ajuda

O que o instalador faz:
  1. Audita os nomes dos pacotes oficiais com `pacman -Si`.
  2. Instala dependências reais do CachyOS/Arch (Umbriel, portal Umbriel,
     Quickshell, Kitty, Mesa, XWayland, fontes pt-BR, polkit, portais, PipeWire,
     ferramentas de captura/OCR/áudio/rede e toolchain dos módulos nativos).
  3. Instala Material 2025 com SHA-256 fixado, sem precisar de AUR.
  4. Posiciona o checkout em ~/.config/quickshell/hydra-shell:
     - invocação local instala um snapshot do checkout atual, inclusive
       alterações não commitadas e diretórios sem .git;
     - invocação por curl clona a branch configurada;
     - um checkout existente é movido para backup reversível antes da troca.
  5. Executa `hydra-runtime.sh install` e `hydra-runtime.sh check` dentro do
     checkout, antes de compilar os módulos nativos.
  6. Compila os módulos nativos e prepara os diretórios pessoais.
  7. Executa `hydra-session.sh install` e `hydra-intelligence.sh install` como
     usuário, dentro do checkout.

Backups e logs:
  Backups: <pasta do checkout>/.hydra-shell-backups/ (nunca apagados pelo script)
  Estado:  ${XDG_STATE_HOME:-~/.local/state}/hydra-shell/
  Logs:    ${XDG_STATE_HOME:-~/.local/state}/hydra-shell/logs/

Exemplos:
  bash Scripts/bash/install.sh --dry-run
  bash Scripts/bash/install.sh --yes --skip-optional
  bash Scripts/bash/install.sh --rollback
  bash Scripts/bash/install.sh --doctor
EOF
  else
    cat <<'EOF'
hydra-shell — installer for Arch Linux / CachyOS (Umbriel session)

Usage:
  bash Scripts/bash/install.sh [flags]
  curl -fsSL https://raw.githubusercontent.com/raellv7a-pixel/hydra-shell/legacy-v4/Scripts/bash/install.sh | bash -s -- [flags]

Flags:
  -y, --yes            do not ask for confirmation
  -n, --dry-run        print the plan/actions without changing anything
      --skip-optional  skip optional packages/features
      --tty            keep console login instead of enabling SDDM
      --agent=codex    install Codex or use --agent=opencode (no auto-wiring)
      --doctor         diagnose the environment without changing it (exits != 0 if required items are missing)
      --rollback       call session/intelligence with "rollback" and restore the previous checkout
  -h, --help           show this help

What the installer does:
  1. Audits official package names with `pacman -Si`.
  2. Installs real CachyOS/Arch dependencies (Umbriel, Umbriel portal,
     Quickshell, Kitty, Mesa, XWayland, pt-BR fonts, polkit, portals, PipeWire,
     capture/OCR/audio/network tools and the native module toolchain).
  3. Installs Material 2025 with a pinned SHA-256, without requiring AUR.
  4. Positions the checkout at ~/.config/quickshell/hydra-shell:
     - a local invocation installs a snapshot of the current checkout, including
       uncommitted changes and directories without .git;
     - a curl invocation clones the configured branch;
     - an existing checkout is moved to a reversible backup before the swap.
  5. Runs `hydra-runtime.sh install` and `hydra-runtime.sh check` inside the
     checkout, before building the native modules.
  6. Builds native modules and prepares user directories.
  7. Runs `hydra-session.sh install` and `hydra-intelligence.sh install` as the
     user, inside the checkout.

Backups and logs:
  Backups: <checkout parent>/.hydra-shell-backups/ (never deleted by the script)
  State:   ${XDG_STATE_HOME:-~/.local/state}/hydra-shell/
  Logs:    ${XDG_STATE_HOME:-~/.local/state}/hydra-shell/logs/

Examples:
  bash Scripts/bash/install.sh --dry-run
  bash Scripts/bash/install.sh --yes --skip-optional
  bash Scripts/bash/install.sh --rollback
  bash Scripts/bash/install.sh --doctor
EOF
  fi
}

# ── flags ──────────────────────────────────────────────────────────────────
YES=false
DRY_RUN=false
SKIP_OPTIONAL=false
DOCTOR=false
ROLLBACK=false
HELP=false
AGENT_PACKAGES=()

while (($#)); do
  case "$1" in
    -y|--yes) YES=true ;;
    -n|--dry-run) DRY_RUN=true ;;
    --skip-optional) SKIP_OPTIONAL=true ;;
    --tty) HYDRA_LOGIN=tty ;;
    --agent=codex) AGENT_PACKAGES+=(openai-codex) ;;
    --agent=opencode) AGENT_PACKAGES+=(opencode) ;;
    --doctor) DOCTOR=true ;;
    --rollback) ROLLBACK=true ;;
    -h|--help) HELP=true ;;
    --)
      shift
      if (($#)); then die_msg "Argumentos inesperados: $*" "Unexpected arguments: $*"; fi
      break
      ;;
    *) die_msg "Opção desconhecida: $1 (use --help)" "Unknown flag: $1 (use --help)" ;;
  esac
  shift
done

if $HELP; then show_help; exit 0; fi
if $DOCTOR && $ROLLBACK; then
  die_msg "--doctor e --rollback não podem ser usados juntos." "--doctor and --rollback cannot be used together."
fi

# ── paths and constants ────────────────────────────────────────────────────
REPO_URL="${HYDRA_REPO_URL:-https://github.com/raellv7a-pixel/hydra-shell.git}"
BRANCH="${HYDRA_BRANCH:-legacy-v4}"
CONFIG_ROOT="${XDG_CONFIG_HOME:-$HOME/.config}"
INSTALL_DIR="$CONFIG_ROOT/quickshell/hydra-shell"
BACKUP_ROOT="$(dirname -- "$INSTALL_DIR")/.hydra-shell-backups"
STATE_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/hydra-shell"
LOG_DIR="$STATE_ROOT/logs"
LAST_BACKUP_FILE="$STATE_ROOT/last-backup"
LOG_FILE=""

# A local invocation is recognised by repository contents, not by .git: a
# snapshot copied from a tarball/worktree without .git still installs in place
# (or snapshots from its real directory).
LOCAL_SOURCE=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  script_dir="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
  candidate="$(cd -P -- "$script_dir/../.." 2>/dev/null && pwd)" || candidate=""
  if [[ -n "$candidate" && -f "$candidate/shell.qml" && -f "$candidate/Scripts/bash/install.sh" ]]; then
    LOCAL_SOURCE="$candidate"
  fi
fi

# ── runtime dependency lists (audited with pacman -Si) ─────────────────────
RUNTIME_PACMAN=(
  # Session/compositor and custom portal (never install a Hyprland portal backend).
  umbriel xdg-desktop-portal-umbriel quickshell
  "${AGENT_PACKAGES[@]}"
  # Minimal clean desktop: terminal, graphics, XWayland, Portuguese fonts.
  kitty mesa xorg-xwayland noto-fonts noto-fonts-emoji ttf-dejavu
  # Stable Luciole includes FileManager1 and the FileChooser portal.
  luciole gvfs gvfs-smb gvfs-mtp gvfs-afc gvfs-dnssd glib-networking
  xdg-terminal-exec 7zip poppler bat ffmpegthumbnailer
  gnome-keyring xdg-user-dirs xdg-utils papirus-icon-theme breeze-cursors
  qt6-5compat qt6-imageformats qt6-multimedia-ffmpeg python-pillow python-pip python-setuptools python-wheel pybind11
  # Qt/QML runtime the shell itself needs.
  qt6-base qt6-declarative qt6-wayland qt6-shadertools qt6-multimedia qt6-svg qt6ct
  # Screenshot / clipboard / OCR / QR / Screen Toolkit.
  grim slurp hyprpicker wl-clipboard
  tesseract tesseract-data-eng tesseract-data-por
  imagemagick zbar curl ffmpeg jq gifski
  # Python for scripted tooling/EDS calendar and file pickers.
  python python-gobject
  # Generic portal support; screen sharing uses xdg-desktop-portal-umbriel.
  xdg-desktop-portal xdg-desktop-portal-gtk
  # Screen recording, OCR translation, GTK3 theming.
  wf-recorder translate-shell adw-gtk-theme
  # Hardware: brightness, night light, clipboard history, monitors, media keys.
  brightnessctl ddcutil wlsunset cliphist wlr-randr wget playerctl
  # Bluetooth / network (BluetoothService.qml, NetworkService.qml, VPNService.qml).
  bluez bluez-utils networkmanager
  # Audio stack (AudioService.qml's wpctl calls need this to exist).
  pipewire pipewire-pulse pipewire-alsa wireplumber rtkit
  # Polkit agent, power profiles, USB drives, git for About/clone.
  polkit power-profiles-daemon udisks2 git
  # CachyOS package manager backend used by ApplicationsProvider.qml.
  shelly shelly-flatpak-backend
)

OPTIONAL_PACMAN=(
  firefox
  fastfetch            # About tab system info
  evtest               # OSD "show pressed keys" (off by default)
  vulkan-tools         # WallpaperUpscaleService vulkaninfo capability check
  waifu2x-ncnn-vulkan  # AI wallpaper upscaler
  khal                 # CLI calendar backend
  xorg-xcursorgen librsvg # Xcursor fallback color model
)

NATIVE_BUILD_PACMAN=(
  cmake ninja pkgconf base-devel
  qt6-base qt6-declarative wayland wayland-protocols pipewire
)

OPTIONAL_TO_INSTALL=()

# ── helpers ────────────────────────────────────────────────────────────────
check_os() {
  if [[ ! -r /etc/os-release ]] || ! grep -qiE '^ID(_LIKE)?=.*(arch|cachyos)' /etc/os-release 2>/dev/null; then
    die_msg "Este instalador só suporta Arch Linux / CachyOS." "This installer only supports Arch Linux / CachyOS."
  fi
}

material_backend_ready() {
  command -v python3 >/dev/null 2>&1 || return 1
  python3 -c 'from importlib.metadata import version; from materialyoucolor.dynamiccolor.dynamic_scheme import DynamicScheme; from materialyoucolor.dynamiccolor.material_dynamic_colors import MaterialDynamicColors; v = tuple(map(int, version("materialyoucolor").split(".")[:3])); assert (3, 0, 2) <= v < (4, 0, 0)' 2>/dev/null
}

install_material() {
  material_backend_ready && return 0
  local site
  site=$(python3 -m site --user-site)
  if [[ -e "$site/materialyoucolor" ]]; then
    die_msg "Versão incompatível em $site/materialyoucolor; preserve-a antes de atualizar." \
      "Incompatible $site/materialyoucolor; back it up before updating."
  fi
  # Same pure Python build as nix/materialyoucolor.nix; pacman owns the build tools.
  MYCP_PURE_PYTHON=1 python3 -m pip install --disable-pip-version-check --no-build-isolation \
    --no-deps --no-index --target "$site" \
    'https://files.pythonhosted.org/packages/eb/23/2e63e7bdfcc1aa7ba955386ad09e3bd8a535a1092d7af501659b63cb6282/materialyoucolor-3.0.4.tar.gz#sha256=30b8dde034dce180845b0eaf52f72c5b22cd5b60bd7aff96804febae4e266276'
  material_backend_ready || die_msg "Falha na verificação do Material 2025." "Material 2025 verification failed."
}

confirm() {
  local pt="$1" en="$2"
  if $YES || $DRY_RUN; then return 0; fi
  local reply
  if ! read -r -p "$(choose "$pt [s/N]" "$en [y/N]") " reply </dev/tty; then
    die_msg "Entrada interativa indisponível; use --yes para confirmar." "No interactive input; use --yes to confirm."
  fi
  case "${reply,,}" in
    s|sim|y|yes) return 0 ;;
    *) return 1 ;;
  esac
}

run_pacman() {
  if $DRY_RUN; then
    info_msg "Dry-run: sudo pacman -S --needed --noconfirm $*" "Dry-run: sudo pacman -S --needed --noconfirm $*"
  else
    sudo pacman -S --needed --noconfirm "$@"
  fi
}

audit_pacman_packages() {
  local -a required=("${RUNTIME_PACMAN[@]}" "${NATIVE_BUILD_PACMAN[@]}")
  local -a optional=()
  local -a missing_required=() missing_optional=()
  local pkg

  if ! command -v pacman >/dev/null 2>&1; then
    die_msg "pacman não encontrado; este instalador exige Arch/CachyOS." "pacman not found; this installer requires Arch/CachyOS."
  fi
  if ! $SKIP_OPTIONAL; then
    optional=("${OPTIONAL_PACMAN[@]}")
  fi

  # Batch first (fast path); identify missing names only on failure.
  if ! pacman -Si "${required[@]}" >/dev/null 2>&1; then
    for pkg in "${required[@]}"; do
      pacman -Si "$pkg" >/dev/null 2>&1 || missing_required+=("$pkg")
    done
  fi
  if ((${#missing_required[@]})); then
    die_msg "Pacotes oficiais não encontrados pelo pacman -Si: ${missing_required[*]}. Atualize a base de pacotes com 'sudo pacman -Syu' e tente novamente." \
      "Official packages not found by pacman -Si: ${missing_required[*]}. Refresh the package database with 'sudo pacman -Syu' and retry."
  fi

  OPTIONAL_TO_INSTALL=()
  if ((${#optional[@]})); then
    if pacman -Si "${optional[@]}" >/dev/null 2>&1; then
      OPTIONAL_TO_INSTALL=("${optional[@]}")
    else
      for pkg in "${optional[@]}"; do
        if pacman -Si "$pkg" >/dev/null 2>&1; then
          OPTIONAL_TO_INSTALL+=("$pkg")
        else
          missing_optional+=("$pkg")
        fi
      done
    fi
  fi
  if ((${#missing_optional[@]})); then
    warn_msg "Pacotes opcionais ausentes nos repositórios oficiais; serão ignorados: ${missing_optional[*]}" \
      "Optional packages missing from official repositories; skipping: ${missing_optional[*]}"
  fi
}

# ── cleanup / rollback safety ──────────────────────────────────────────────
STAGING_DIR=""
PENDING_RESTORE=false
PENDING_BACKUP=""

cleanup() {
  local rc=$?
  trap - EXIT INT TERM
  if $PENDING_RESTORE && [[ -n "$PENDING_BACKUP" && -e "$PENDING_BACKUP" && ! -e "$INSTALL_DIR" ]]; then
    mv -- "$PENDING_BACKUP" "$INSTALL_DIR" 2>/dev/null || true
  fi
  if [[ -n "$STAGING_DIR" && -d "$STAGING_DIR" ]]; then rm -rf -- "$STAGING_DIR"; fi
  if ((rc != 0)) && [[ -n "$LOG_FILE" ]]; then
    warn_msg "Falha na etapa $STEP. Log: $LOG_FILE. Corrija a causa e execute novamente." \
      "Step $STEP failed. Log: $LOG_FILE. Fix the cause and run again."
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

setup_log() {
  local kind="install"; $ROLLBACK && kind="rollback"
  if ! mkdir -p -- "$LOG_DIR" 2>/dev/null; then
    die_msg "Não foi possível criar o diretório de logs: $LOG_DIR" "Could not create log directory: $LOG_DIR"
  fi
  LOG_FILE="$LOG_DIR/$kind-$(date +%Y%m%d-%H%M%S)-$$.log"
  touch "$LOG_FILE"
  chmod 600 "$LOG_FILE"
  # Keep verbose package/compiler output in the log; display milestones on the TTY.
  exec > >(tee -a -- "$LOG_FILE" | awk '
    /==>|^  (Origem|Source|Destino|Destination|Pacotes|Runtime|Opcionais|Optional|Toolchain|Native|Login|Backup|Modo|Mode|Checkout|Log|bash )/ { print; fflush(); next }
    /^\[[0-9]+\/[0-9]+\]/ { split($1, a, /[\[\]\/]/); if (a[2] % 50 == 0) {print $1; fflush()} }
    /^\([0-9]+\/[0-9]+\)|^:: (Obtendo|Sincronizando|Processando|Retrieving|Synchronizing|Processing)|^-- (Configuring|Generating) done/ { print; fflush() }
  ') 2> >(tee -a -- "$LOG_FILE" >&2)
  info_msg "Log: $LOG_FILE" "Log: $LOG_FILE"
}

unique_backup_path() {
  local base="$1" candidate="$1" n=1
  while [[ -e "$candidate" || -L "$candidate" ]]; do
    candidate="$base-$n"
    n=$((n + 1))
  done
  printf '%s\n' "$candidate"
}

call_required_helper() {
  local script="$1" action="$2"
  local rel="Scripts/bash/$script"
  if $DRY_RUN; then
    info_msg "Dry-run: (cd $INSTALL_DIR && bash $rel $action)" "Dry-run: (cd $INSTALL_DIR && bash $rel $action)"
    return 0
  fi
  if [[ ! -f "$INSTALL_DIR/$rel" ]]; then
    die_msg "Helper obrigatório ausente no checkout: $rel" "Required helper missing from checkout: $rel"
  fi
  (cd "$INSTALL_DIR" && bash "$rel" "$action")
}

run_build_native() {
  local rel="Scripts/dev/build-native.sh"
  if $DRY_RUN; then
    info_msg "Dry-run: (cd $INSTALL_DIR && bash $rel)" "Dry-run: (cd $INSTALL_DIR && bash $rel)"
    return 0
  fi
  if [[ ! -f "$INSTALL_DIR/$rel" ]]; then
    die_msg "Script de build nativo ausente: $rel" "Native build script missing: $rel"
  fi
  (cd "$INSTALL_DIR" && bash "$rel")
}

# ── checkout positioning (snapshot/local or clone/remote, reversible) ──────
position_checkout() {
  local in_place=false
  if [[ -n "$LOCAL_SOURCE" && -e "$INSTALL_DIR" ]]; then
    local a b
    a="$(cd -P -- "$LOCAL_SOURCE" && pwd)"
    b="$(cd -P -- "$INSTALL_DIR" && pwd)"
    if [[ "$a" == "$b" ]]; then in_place=true; fi
  fi

  if $in_place; then
    info_msg "Usando o checkout atual em $INSTALL_DIR (sem cópia)." \
      "Using the current checkout at $INSTALL_DIR (in place, no copy)."
    return 0
  fi

  if $DRY_RUN; then
    if [[ -n "$LOCAL_SOURCE" ]]; then
      info_msg "Dry-run: criaria snapshot local de $LOCAL_SOURCE (inclui alterações não commitadas; funciona sem .git) em $INSTALL_DIR" \
        "Dry-run: would snapshot local checkout $LOCAL_SOURCE (includes uncommitted changes; works without .git) to $INSTALL_DIR"
    else
      info_msg "Dry-run: clonaria $REPO_URL (branch $BRANCH) em $INSTALL_DIR" \
        "Dry-run: would clone $REPO_URL (branch $BRANCH) to $INSTALL_DIR"
    fi
    info_msg "Dry-run: se $INSTALL_DIR existir, ele seria movido para $BACKUP_ROOT/install-<data> antes da troca (sem apagar dados)" \
      "Dry-run: if $INSTALL_DIR exists it would be moved to $BACKUP_ROOT/install-<timestamp> before the swap (no data deleted)"
    return 0
  fi

  mkdir -p -- "$(dirname -- "$INSTALL_DIR")" "$BACKUP_ROOT" "$STATE_ROOT"
  STAGING_DIR="$(mktemp -d -- "$(dirname -- "$INSTALL_DIR")/.hydra-shell.staging.XXXXXX")"

  if [[ -n "$LOCAL_SOURCE" ]]; then
    info_msg "Criando snapshot local de $LOCAL_SOURCE (inclui alterações não commitadas; sem depender de remote local)..." \
      "Snapshotting local checkout $LOCAL_SOURCE (includes uncommitted changes; no local git remote dependency)..."
    tar -C "$LOCAL_SOURCE" --exclude=./.git --exclude=./.prowl --exclude=./Native/build \
      --exclude=__pycache__ --exclude=./.venv -cf - . | tar -C "$STAGING_DIR" -xf -
  else
    if ! command -v git >/dev/null 2>&1; then
      die_msg "git é necessário para o bootstrap remoto." "git is required for remote bootstrap."
    fi
    info_msg "Clonando $REPO_URL (branch $BRANCH)..." "Cloning $REPO_URL (branch $BRANCH)..."
    git clone --depth 1 --branch "$BRANCH" "$REPO_URL" "$STAGING_DIR"
  fi

  if [[ ! -f "$STAGING_DIR/shell.qml" || ! -d "$STAGING_DIR/Scripts/bash" ]]; then
    die_msg "O snapshot/clone não contém um checkout válido da Hydra (shell.qml ausente)." \
      "The snapshot/clone is not a valid Hydra checkout (shell.qml missing)."
  fi

  local backup_path="" prev_backup="" mode="local"
  [[ -n "$LOCAL_SOURCE" ]] || mode="remote"
  if [[ -f "$LAST_BACKUP_FILE" ]]; then
    IFS= read -r prev_backup < "$LAST_BACKUP_FILE" || true
  fi

  if [[ -e "$INSTALL_DIR" || -L "$INSTALL_DIR" ]]; then
    backup_path="$(unique_backup_path "$BACKUP_ROOT/install-$(date +%Y%m%d-%H%M%S)-$$")"
    info_msg "Preservando instalação existente em backup: $backup_path" \
      "Preserving existing installation in backup: $backup_path"
    mv -- "$INSTALL_DIR" "$backup_path"
    PENDING_RESTORE=true
    PENDING_BACKUP="$backup_path"
  fi

  if ! mv -- "$STAGING_DIR" "$INSTALL_DIR"; then
    if [[ -n "$backup_path" && -e "$backup_path" && ! -e "$INSTALL_DIR" ]]; then
      mv -- "$backup_path" "$INSTALL_DIR" || true
    fi
    die_msg "Falha ao posicionar o checkout em $INSTALL_DIR." "Failed to position checkout at $INSTALL_DIR."
  fi
  STAGING_DIR=""
  PENDING_RESTORE=false

  if [[ -n "$backup_path" ]]; then
    {
      printf 'CREATED=%s\n' "$(date -Iseconds)"
      printf 'ORIGINAL_INSTALL_DIR=%s\n' "$INSTALL_DIR"
      printf 'SOURCE_MODE=%s\n' "$mode"
      printf 'PREV_BACKUP=%s\n' "$prev_backup"
    } > "$backup_path.meta"
  fi
  printf '%s\n' "$backup_path" > "$LAST_BACKUP_FILE"
  PENDING_BACKUP=""
  info_msg "Checkout posicionado em $INSTALL_DIR." "Checkout positioned at $INSTALL_DIR."
}

# ── doctor ─────────────────────────────────────────────────────────────────
run_doctor() {
  local failures=0 checked=0
  doct_check_cmd() {
    local bin="$1" required="$2"
    checked=$((checked + 1))
    if command -v "$bin" >/dev/null 2>&1; then
      printf '  [ok]      %s (%s)\n' "$bin" "$(command -v "$bin")"
    else
      if [[ "$required" == required ]]; then failures=$((failures + 1)); printf '  [missing] %s\n' "$bin"; else printf '  [opt]     %s ausente/absent\n' "$bin"; fi
    fi
  }
  doct_check_pkg() {
    local pkg="$1"
    if ! command -v pacman >/dev/null 2>&1; then return 0; fi
    if pacman -Qq "$pkg" >/dev/null 2>&1; then
      printf '  [ok]      pacote/package %s\n' "$pkg"
    else
      failures=$((failures + 1)); printf '  [missing] pacote/package %s\n' "$pkg"
    fi
  }

  info_msg "Diagnóstico da Hydra (somente leitura)" "Hydra doctor (read-only)"
  echo "  $(choose "Sistema" "OS"): $(grep -E '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '\"' || true)"
  echo "  $(choose "Usuário" "User"): $(id -un 2>/dev/null || echo unknown) (uid=$(id -u 2>/dev/null || echo '?'))"
  echo "  $(choose "Checkout" "Checkout"): $INSTALL_DIR ($( [[ -d "$INSTALL_DIR" ]] && echo exists || echo missing ))"

  echo
  echo "$(choose "Pacotes obrigatórios" "Required packages"):"
  doct_check_pkg umbriel
  doct_check_pkg xdg-desktop-portal-umbriel
  doct_check_pkg xdg-desktop-portal
  doct_check_pkg xdg-desktop-portal-gtk
  doct_check_pkg quickshell
  doct_check_pkg luciole
  local resource
  for resource in applications/dev.noctalia.luciole.desktop \
                  xdg-desktop-portal/portals/luciole.portal \
                  dbus-1/services/org.freedesktop.impl.portal.desktop.luciole.service \
                  dbus-1/services/dev.noctalia.luciole.FileManager1.service; do
    if [[ ! -r "/usr/share/$resource" ]]; then
      failures=$((failures + 1))
      echo "  [missing] /usr/share/$resource"
    fi
  done

  echo
  echo "$(choose "Comandos obrigatórios" "Required commands"):"
  for bin in qs umbriel luciole xdg-open xdg-mime kitty grim slurp hyprpicker wl-copy tesseract magick zbarimg curl ffmpeg jq \
             brightnessctl ddcutil wlsunset cliphist wlr-randr playerctl bluetoothctl nmcli \
             wpctl pkexec powerprofilesctl udisksctl git shelly wf-recorder trans; do
    doct_check_cmd "$bin" required
  done

  if ! $SKIP_OPTIONAL; then
    echo
    echo "$(choose "Comandos opcionais" "Optional commands"):"
    for bin in fastfetch evtest vulkaninfo waifu2x-ncnn-vulkan khal wl-screenrec papirus-folders nvibrant; do
      doct_check_cmd "$bin" optional
    done
  fi

  echo
  echo "$(choose "Quickshell e backend Material" "Quickshell and Material backend"):"
  if material_backend_ready; then
    echo "  [ok]      materialyoucolor >= 3.0.2,<4"
  else
    failures=$((failures + 1)); echo "  [missing] materialyoucolor >= 3.0.2,<4"
  fi

  echo
  echo "$(choose "Checkout e helpers" "Checkout and helpers"):"
  if [[ -d "$INSTALL_DIR" ]]; then
    if [[ -f "$INSTALL_DIR/shell.qml" ]]; then echo "  [ok]      $INSTALL_DIR/shell.qml"; else failures=$((failures + 1)); echo "  [missing] $INSTALL_DIR/shell.qml"; fi
    if [[ -f "$INSTALL_DIR/Scripts/bash/hydra-runtime.sh" ]]; then
      local out
      if out="$( (cd "$INSTALL_DIR" && bash Scripts/bash/hydra-runtime.sh check) 2>&1 )"; then
        echo "  [ok]      hydra-runtime.sh check"
      else
        failures=$((failures + 1)); echo "  [missing] hydra-runtime.sh check"
      fi
      if [[ -n "${out:-}" ]]; then printf '%s\n' "$out" | sed 's/^/            /'; fi
    else
      failures=$((failures + 1)); echo "  [missing] Scripts/bash/hydra-runtime.sh"
    fi
    for script in hydra-session.sh hydra-intelligence.sh; do
      if [[ -f "$INSTALL_DIR/Scripts/bash/$script" ]]; then echo "  [ok]      Scripts/bash/$script"; else failures=$((failures + 1)); echo "  [missing] Scripts/bash/$script"; fi
    done
  else
    failures=$((failures + 1)); echo "  [missing] $INSTALL_DIR $(choose "(não instalado)" "(not installed)")"
  fi
  if command -v hydra-intelligence >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/hydra-intelligence" ]]; then
    echo "  [ok]      hydra-intelligence CLI"
  else
    failures=$((failures + 1)); echo "  [missing] hydra-intelligence CLI (~/.local/bin/hydra-intelligence)"
  fi

  if command -v umbriel >/dev/null 2>&1; then
    echo
    if umbriel config validate >/dev/null 2>&1; then echo "  [ok]      umbriel config validate"; else failures=$((failures + 1)); echo "  [missing] umbriel config validate"; fi
  fi

  echo
  for helper in hydra-session.sh hydra-login.sh; do
    if ! (cd "$INSTALL_DIR" && bash "Scripts/bash/$helper" doctor); then
      failures=$((failures + 1))
    fi
  done
  if ! "$HOME/.local/bin/hydra-intelligence" doctor --json |
      jq -r '.checks[] | "  [\(if .ok then "ok" else "!" end)] \(.name): \(.detail)"'; then
    failures=$((failures + 1))
  fi
  if ((failures == 0)); then
    info_msg "Doctor: ambiente pronto (${checked} comandos verificados)." "Doctor: environment ready (${checked} commands checked)."
    return 0
  fi
  warn_msg "Doctor: $failures verificação(ões) falharam." "Doctor: $failures check(s) failed."
  return 1
}

# ── rollback ───────────────────────────────────────────────────────────────
run_rollback() {
  TOTAL_STEPS=2
  STEP=0

  if [[ ! -f "$LAST_BACKUP_FILE" && ! -e "$INSTALL_DIR" && ! -L "$INSTALL_DIR" ]]; then
    die_msg "Nenhuma instalação da Hydra encontrada para rollback." "No Hydra installation found to roll back."
  fi

  local backup="" helper_root="$INSTALL_DIR"
  if [[ -f "$LAST_BACKUP_FILE" ]]; then
    IFS= read -r backup < "$LAST_BACKUP_FILE" || true
  fi
  if [[ ! -d "$helper_root/Scripts/bash" && -n "$backup" && -d "$backup/Scripts/bash" ]]; then
    helper_root="$backup"
  fi

  if ! $DRY_RUN; then
    if [[ -n "$backup" && -e "$backup" ]]; then
      info_msg "Rollback restaurará o checkout anterior de: $backup" "Rollback will restore the previous checkout from: $backup"
    else
      info_msg "Não há checkout anterior registrado; o checkout atual será preservado em backup." \
        "No previous checkout is recorded; the current checkout will be preserved in a backup."
    fi
    if ! confirm "Continuar com o rollback?" "Proceed with rollback?"; then
      info_msg "Rollback cancelado." "Rollback cancelled."
      exit 0
    fi
  fi

  step_msg "Executando rollback de sessão e inteligência (como usuário)" \
    "Running session and intelligence rollback helpers (as user)"
  for script in hydra-login.sh hydra-session.sh hydra-intelligence.sh hydra-runtime.sh; do
    local rel="Scripts/bash/$script"
    if $DRY_RUN; then
      info_msg "Dry-run: (cd $helper_root && bash $rel rollback)" "Dry-run: (cd $helper_root && bash $rel rollback)"
    elif [[ -f "$helper_root/$rel" ]]; then
      if ! (cd "$helper_root" && bash "$rel" rollback); then
        warn_msg "Helper $rel rollback retornou erro; continuando a restauração do checkout." \
          "Helper $rel rollback returned an error; continuing checkout restore."
      fi
    else
      warn_msg "Helper $rel ausente em $helper_root; rollback desse helper ignorado." \
        "Helper $rel missing from $helper_root; skipping that helper rollback."
    fi
  done

  step_msg "Restaurando checkout anterior com backup reversível" \
    "Restoring previous checkout with reversible backup"

  local current_backup=""
  if $DRY_RUN; then
    if [[ -e "$INSTALL_DIR" || -L "$INSTALL_DIR" ]]; then
      info_msg "Dry-run: moveria $INSTALL_DIR atual para $BACKUP_ROOT/pre-rollback-<data> (preservado)" \
        "Dry-run: would move current $INSTALL_DIR to $BACKUP_ROOT/pre-rollback-<timestamp> (preserved)"
    fi
    if [[ -n "$backup" && -e "$backup" ]]; then
      local prev=""
      if [[ -f "$backup.meta" ]]; then prev="$(sed -n 's/^PREV_BACKUP=//p' "$backup.meta" | head -n 1)"; fi
      info_msg "Dry-run: moveria $backup de volta para $INSTALL_DIR e atualizaria last-backup para '${prev:-<vazio>}'" \
        "Dry-run: would move $backup back to $INSTALL_DIR and update last-backup to '${prev:-<empty>}'"
    else
      info_msg "Dry-run: nenhum checkout anterior para restaurar; o atual seria mantido apenas em backup." \
        "Dry-run: no previous checkout to restore; current would be kept in backup only."
    fi
    return 0
  fi

  mkdir -p -- "$BACKUP_ROOT" "$STATE_ROOT"
  if [[ -e "$INSTALL_DIR" || -L "$INSTALL_DIR" ]]; then
    current_backup="$(unique_backup_path "$BACKUP_ROOT/pre-rollback-$(date +%Y%m%d-%H%M%S)-$$")"
    mv -- "$INSTALL_DIR" "$current_backup"
    info_msg "Checkout atual preservado em: $current_backup" "Current checkout preserved at: $current_backup"
  fi

  if [[ -n "$backup" && -e "$backup" ]]; then
    if ! mv -- "$backup" "$INSTALL_DIR"; then
      if [[ -n "$current_backup" && -e "$current_backup" && ! -e "$INSTALL_DIR" ]]; then
        mv -- "$current_backup" "$INSTALL_DIR" || true
      fi
      die_msg "Falha ao restaurar $backup em $INSTALL_DIR." "Failed to restore $backup to $INSTALL_DIR."
    fi
    local prev=""
    if [[ -f "$backup.meta" ]]; then
      prev="$(sed -n 's/^PREV_BACKUP=//p' "$backup.meta" | head -n 1)"
    fi
    printf '%s\n' "$prev" > "$LAST_BACKUP_FILE"
    info_msg "Checkout anterior restaurado em $INSTALL_DIR." "Previous checkout restored at $INSTALL_DIR."
    for script in hydra-runtime.sh hydra-session.sh hydra-intelligence.sh hydra-login.sh; do
      if [[ -f "$INSTALL_DIR/Scripts/bash/$script" ]]; then call_required_helper "$script" install; fi
    done
  else
    printf '\n' > "$LAST_BACKUP_FILE"
    info_msg "Nenhum checkout anterior para restaurar; o atual ficou preservado em backup." \
      "No previous checkout to restore; the current one was preserved in backup."
  fi

  info_msg "Rollback concluído. Pacotes do sistema não foram removidos; dados atuais preservados em backup." \
    "Rollback complete. System packages were not removed; current data is preserved in backup."
}

# ── install ────────────────────────────────────────────────────────────────
run_install() {
  TOTAL_STEPS=13
  STEP=0

  step_msg "Auditando nomes de pacotes oficiais com pacman -Si" \
    "Auditing official package names with pacman -Si"
  audit_pacman_packages

  info_msg "Plano de instalação" "Install plan"
  if [[ -n "$LOCAL_SOURCE" ]]; then
    echo "  $(choose "Origem (snapshot local)" "Source (local snapshot)"): $LOCAL_SOURCE"
  else
    echo "  $(choose "Origem (clone remoto)" "Source (remote clone)"): $REPO_URL ($BRANCH)"
  fi
  echo "  $(choose "Destino" "Destination"): $INSTALL_DIR"
  echo "  $(choose "Pacotes de runtime" "Runtime packages"): ${#RUNTIME_PACMAN[@]}"
  if $SKIP_OPTIONAL; then echo "  $(choose "Opcionais" "Optional"): $(choose "ignorados (--skip-optional)" "skipped (--skip-optional)")"; else echo "  $(choose "Opcionais" "Optional"): ${#OPTIONAL_TO_INSTALL[@]}"; fi
  echo "  $(choose "Toolchain nativa" "Native toolchain"): ${#NATIVE_BUILD_PACMAN[@]}"
  echo "  Login: $HYDRA_LOGIN  |  Material 2025: PyPI (SHA-256)  |  Prowl: GitHub (SHA-256)"
  if ((${#AGENT_PACKAGES[@]})); then
    info_msg "Agentes opcionais (sem conexão automática): ${AGENT_PACKAGES[*]}" \
      "Optional agents (not automatically connected): ${AGENT_PACKAGES[*]}"
  fi
  info_msg "Atualiza o sistema completo (pacman -Syu). O Quickshell será recompilado se o Qt exigir." \
    "Full system upgrade (pacman -Syu). Quickshell will be rebuilt if required by Qt."
  echo "  $(choose "Backup reversível" "Reversible backup"): $BACKUP_ROOT"
  if $DRY_RUN; then echo "  $(choose "Modo" "Mode"): DRY-RUN $(choose "(nenhuma alteração será feita)" "(nothing will be changed)")"; fi

  if [[ -n $LOCAL_SOURCE ]]; then
    for helper in hydra-runtime hydra-session hydra-intelligence hydra-login; do
      [[ -f "$LOCAL_SOURCE/Scripts/bash/$helper.sh" ]] || die_msg "Checkout incompleto: $helper.sh ausente" "Incomplete checkout: missing $helper.sh"
    done
  fi
  if ! $DRY_RUN; then
    if ! confirm "Executar a instalação com este plano?" "Proceed with installation using this plan?"; then
      info_msg "Instalação cancelada." "Installation cancelled."
      exit 0
    fi
  fi

  step_msg "Instalando dependências de runtime (pacman oficial)" \
    "Installing runtime dependencies (official pacman)"
  if $DRY_RUN; then
    info "Dry-run: sudo pacman -Syu --needed --noconfirm ${RUNTIME_PACMAN[*]}"
  else
    sudo pacman -Syu --needed --noconfirm "${RUNTIME_PACMAN[@]}"
  fi

  step_msg "Instalando extras opcionais (pacman oficial)" \
    "Installing optional extras (official pacman)"
  if $SKIP_OPTIONAL; then
    info_msg "--skip-optional: extras opcionais ignorados." "--skip-optional: optional extras skipped."
  elif ((${#OPTIONAL_TO_INSTALL[@]})); then
    run_pacman "${OPTIONAL_TO_INSTALL[@]}"
  else
    warn_msg "Nenhum pacote opcional disponível; seguindo sem extras." "No optional packages available; continuing without extras."
  fi

  step_msg "Instalando toolchain dos módulos nativos (pacman oficial)" \
    "Installing native module toolchain (official pacman)"
  run_pacman "${NATIVE_BUILD_PACMAN[@]}"

  step_msg "Backend Material 2025 verificado" "Verified Material 2025 backend"
  if ! $DRY_RUN; then install_material; fi

  step_msg "Habilitando serviços do sistema" "Enabling system services"
  if $DRY_RUN; then
    info "Dry-run: systemctl enable NetworkManager bluetooth power-profiles-daemon"
  else
    sudo systemctl enable bluetooth.service power-profiles-daemon.service
    # Keep networkd's existing connections online; NM owns new interfaces.
    if systemctl is-active --quiet systemd-networkd && ! systemctl is-enabled --quiet NetworkManager; then
      local unmanaged nm_config=/etc/NetworkManager/conf.d/80-hydra-networkd.conf
      unmanaged=$(networkctl --json=short | jq -r '[.Interfaces[] | select(.NetworkFile and .Name != "lo") | .Name | select(test("^[a-zA-Z0-9_.-]+$")) | "interface-name:" + .] | join(";")')
      if [[ -n $unmanaged && ! -e $nm_config ]]; then
        printf '[keyfile]\nunmanaged-devices=%s\n' "$unmanaged" | sudo install -Dm644 /dev/stdin "$nm_config"
        info_msg "Conexões existentes preservadas no networkd: $unmanaged" "Existing networkd connections preserved: $unmanaged"
      fi
    fi
    sudo systemctl enable NetworkManager.service
  fi

  step_msg "Posicionando checkout em $INSTALL_DIR (com backup reversível)" \
    "Positioning checkout at $INSTALL_DIR (with reversible backup)"
  position_checkout

  step_msg "Verificando Quickshell compatível pelo hydra-runtime.sh (dentro do checkout)" \
    "Verifying compatible Quickshell via hydra-runtime.sh (inside checkout)"
  call_required_helper hydra-runtime.sh install
  call_required_helper hydra-runtime.sh check

  step_msg "Compilando módulos nativos (Input, Palette, Spectrum)" \
    "Building native modules (Input, Palette, Spectrum)"
  run_build_native

  step_msg "Preparando diretórios pessoais" "Preparing user directories"
  if ! $DRY_RUN; then
    xdg-user-dirs-update
    mkdir -p "$HOME/Pictures/Wallpapers"
    if [[ ! -e "$HOME/Pictures/Wallpapers/Hydra.png" && ! -L "$HOME/Pictures/Wallpapers/Hydra.png" ]]; then
      cp -n "$INSTALL_DIR/Assets/Wallpaper/hydra.png" "$HOME/Pictures/Wallpapers/Hydra.png"
    fi
  fi

  step_msg "Instalando sessão (hydra-session.sh install, dentro do checkout)" \
    "Installing session (hydra-session.sh install, inside checkout)"
  call_required_helper hydra-session.sh install

  step_msg "Instalando inteligência (hydra-intelligence.sh install, dentro do checkout)" \
    "Installing intelligence (hydra-intelligence.sh install, inside checkout)"
  call_required_helper hydra-intelligence.sh install
  if ! $DRY_RUN; then
    if [[ ! -f "$INSTALL_DIR/Scripts/python/hydra_intelligence.py" ]]; then
      die_msg "Contrato da CLI quebrado: Scripts/python/hydra_intelligence.py não existe no checkout." \
        "CLI contract broken: Scripts/python/hydra_intelligence.py is missing from the checkout."
    fi
    if [[ ! -x "$HOME/.local/bin/hydra-intelligence" ]]; then
      die_msg "Contrato da CLI quebrado: ~/.local/bin/hydra-intelligence não foi instalado como executável." \
        "CLI contract broken: ~/.local/bin/hydra-intelligence was not installed as an executable."
    fi
  fi

  step_msg "Configurando login para o próximo boot" "Configuring login for next boot"
  call_required_helper hydra-login.sh install

  if $DRY_RUN; then
    info_msg "Dry-run concluído: nada foi alterado." "Dry-run complete: nothing was changed."
    return 0
  fi

  info_msg "Instalação concluída." "Installation complete."
  echo "  $(choose "Checkout" "Checkout"): $INSTALL_DIR"
  if [[ -f "$LAST_BACKUP_FILE" ]]; then
    local last_b=""
    IFS= read -r last_b < "$LAST_BACKUP_FILE" || true
    if [[ -n "$last_b" ]]; then echo "  $(choose "Backup anterior" "Previous backup"): $last_b"; fi
  fi
  echo "  $(choose "Log" "Log"): ${LOG_FILE:-$(choose "(dry-run)" "(dry-run)")}"
  if [[ $HYDRA_LOGIN == tty ]]; then
    info_msg "Entre pelo console e execute ~/.local/bin/start-hydra" "Log in on a TTY and run ~/.local/bin/start-hydra"
  else
    info_msg "Reinicie e escolha Hydra na tela de login." "Reboot and choose Hydra at login."
  fi
  echo "  bash \"$INSTALL_DIR/Scripts/bash/install.sh\" --doctor  |  --rollback"
}

# ── main ───────────────────────────────────────────────────────────────────
if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
  die_msg "Não execute como root — o instalador chama sudo apenas onde necessário." \
    "Do not run as root — the installer calls sudo only where needed."
fi
check_os

if $DOCTOR; then
  run_doctor
  exit $?
fi

if ! $DRY_RUN; then
  setup_log
fi

if $ROLLBACK; then
  run_rollback
else
  if ! $DRY_RUN && ! command -v sudo >/dev/null 2>&1; then
    die_msg "sudo é necessário para instalar pacotes e habilitar serviços." \
      "sudo is required to install packages and enable services."
  fi
  run_install
fi
