#!/usr/bin/env bash
# Hydra Quickshell runtime helper.
#
#   install  - use official Quickshell >= 0.3.2 when compatible; otherwise
#              rebuild it unmodified in a private XDG directory versioned by
#              Qt and install a managed ~/.local/bin/qs wrapper. Also fetches
#              the verified MIT prowl binary if prowl is absent.
#   check    - validate the selected runtime version and compatibility.
#   exec ... - validate, then exec Quickshell with the given args (IPC intact).
#   rollback - remove only wrappers owned by this script.
set -euo pipefail
umask 077

QS_VERSION=0.3.2
SOURCE_URL="https://git.outfoxxed.me/quickshell/quickshell/archive/v${QS_VERSION}.tar.gz"
# SHA-256 from the Arch Linux quickshell 0.3.2-1 PKGBUILD and
# ../scripts/rebuild-quickshell (verified in the LAB).
SOURCE_SHA256="f14115a73c9fff6aa6399f924b632e88c3ce2cead2657f814a7825341f35baad"

PROWL_URL="https://github.com/neur0map/prowl/releases/download/v0.17.3/prowl-linux-amd64"
PROWL_SHA256="fad56b4182889a55d072d00bad2ff238fbc4a23ff9c13546be43fe7d1198e6b8"

MANAGED_MARKER="# hydra-runtime managed wrapper"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
USER_BIN="$HOME/.local/bin"
WRAPPER="$USER_BIN/qs"
RUNTIME_ROOT="$DATA_HOME/hydra-runtime/quickshell"
SOURCE_CACHE="$DATA_HOME/hydra-runtime/sources"

BUILD_WORK=""
TEMP_PATH=""
PRIVATE_OUT=""
RUNTIME_KIND=""
RUNTIME_BIN=""
RUNTIME_OUT=""
RUNTIME_VERSION=""

log() { printf '==> %s\n' "$*"; }
warn() { printf 'aviso: %s\n' "$*" >&2; }
die() { printf 'erro: %s\n' "$*" >&2; exit 1; }

cleanup_all() {
  if [[ -n ${BUILD_WORK:-} && -e $BUILD_WORK ]]; then rm -rf -- "$BUILD_WORK"; fi
  if [[ -n ${TEMP_PATH:-} && ( -e $TEMP_PATH || -L $TEMP_PATH ) ]]; then rm -f -- "$TEMP_PATH"; fi
  BUILD_WORK=""
  TEMP_PATH=""
}
trap cleanup_all EXIT

usage() {
  cat <<EOF
Uso: bash Scripts/bash/hydra-runtime.sh <comando>
  install      valida o Quickshell oficial; se incompatível, recompila em XDG privado
  check        verifica Quickshell >= ${QS_VERSION} e --private-check-compat
  exec [args]  valida e executa o Quickshell com os argumentos (preserva IPC)
  rollback     remove apenas o wrapper ~/.local/bin/qs gerenciado por este script
EOF
}

parse_qs_version() {
  local line=${1%%$'\n'*}
  if [[ "$line" =~ ^[Qq]uickshell[[:space:]]+([0-9]+(\.[0-9]+)+)([[:space:]]|\(|$) ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  fi
}

version_at_least() {
  local have=${1:-} want=${2:-}
  [[ -n $have ]] || return 1
  [[ "$(printf '%s\n%s\n' "$want" "$have" | sort -V | head -n 1)" == "$want" ]]
}

version_from_bin() {
  local bin=$1 output
  output="$("$bin" --version 2>/dev/null || true)"
  parse_qs_version "${output%%$'\n'*}"
}

official_qs() {
  local real
  if [[ -x /usr/bin/qs && -e /usr/bin/quickshell ]]; then
    real="$(readlink -f -- /usr/bin/qs 2>/dev/null || true)"
    if [[ "$real" == "/usr/bin/quickshell" ]]; then
      printf '%s\n' /usr/bin/qs
      return 0
    fi
  fi
  if [[ -x /usr/bin/quickshell ]]; then
    printf '%s\n' /usr/bin/quickshell
    return 0
  fi
  if [[ -x /usr/bin/qs ]]; then
    printf '%s\n' /usr/bin/qs
    return 0
  fi
  return 1
}

official_compatible() {
  local bin=$1 ver
  [[ -n $bin && -x $bin ]] || return 1
  ver="$(version_from_bin "$bin")"
  version_at_least "$ver" "$QS_VERSION" || return 1
  "$bin" --private-check-compat >/dev/null 2>&1
}

qt_version() {
  local v=""
  if command -v qtpaths6 >/dev/null 2>&1; then
    v="$(qtpaths6 --qt-version 2>/dev/null || true)"
  fi
  if [[ -z $v ]] && command -v qmake6 >/dev/null 2>&1; then
    v="$(qmake6 -query QT_VERSION 2>/dev/null || true)"
  fi
  if [[ -z $v ]] && command -v pkg-config >/dev/null 2>&1; then
    v="$(pkg-config --modversion Qt6Core 2>/dev/null || true)"
  fi
  if [[ -z $v ]] && command -v pkgconf >/dev/null 2>&1; then
    v="$(pkgconf --modversion Qt6Core 2>/dev/null || true)"
  fi
  if [[ -z $v ]] && command -v pacman >/dev/null 2>&1; then
    v="$(pacman -Q qt6-base 2>/dev/null | awk '{print $2}' | sed 's/-[^-]*$//' || true)"
  fi
  if [[ "$v" =~ ^[0-9]+(\.[0-9]+)+ ]]; then
    printf '%s\n' "${BASH_REMATCH[0]}"
    return 0
  fi
  return 1
}

private_run() {
  local out=$1
  shift
  local qml="$out/usr/lib/qt6/qml"
  local bin="$out/usr/bin/quickshell"
  [[ -x $bin && -d $qml/Quickshell ]] || return 1
  QML_IMPORT_PATH="$qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" \
  PATH="$out/usr/bin${PATH:+:$PATH}" \
    "$bin" "$@"
}

private_version() {
  local out=$1 qml output
  qml="$out/usr/lib/qt6/qml"
  [[ -x $out/usr/bin/quickshell && -d $qml/Quickshell ]] || return 1
  output="$(
    QML_IMPORT_PATH="$qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" \
    PATH="$out/usr/bin${PATH:+:$PATH}" \
      "$out/usr/bin/quickshell" --version 2>/dev/null || true
  )"
  parse_qs_version "${output%%$'\n'*}"
}

private_compatible() {
  local out=$1 ver
  [[ -x $out/usr/bin/quickshell && -d $out/usr/lib/qt6/qml/Quickshell ]] || return 1
  ver="$(private_version "$out")"
  version_at_least "$ver" "$QS_VERSION" || return 1
  private_run "$out" --private-check-compat >/dev/null 2>&1
}

private_candidate() {
  local qt out d
  qt="$(qt_version || true)"
  if [[ -n $qt ]]; then
    out="$RUNTIME_ROOT/qt-$qt/quickshell-$QS_VERSION"
    if private_compatible "$out"; then
      printf '%s\n' "$out"
      return 0
    fi
  fi
  shopt -s nullglob
  for d in "$RUNTIME_ROOT"/qt-*/quickshell-"$QS_VERSION"; do
    if [[ -n $qt && "$d" == "$RUNTIME_ROOT/qt-$qt/quickshell-$QS_VERSION" ]]; then
      continue
    fi
    if private_compatible "$d"; then
      shopt -u nullglob
      printf '%s\n' "$d"
      return 0
    fi
  done
  shopt -u nullglob
  return 1
}

resolve_runtime() {
  local oqs ver out
  oqs="$(official_qs || true)"
  if [[ -n $oqs ]] && official_compatible "$oqs"; then
    ver="$(version_from_bin "$oqs")"
    RUNTIME_KIND=official
    RUNTIME_BIN="$oqs"
    RUNTIME_OUT=""
    RUNTIME_VERSION="$ver"
    return 0
  fi
  out="$(private_candidate || true)"
  if [[ -n $out ]]; then
    ver="$(private_version "$out")"
    RUNTIME_KIND=private
    RUNTIME_BIN="$out/usr/bin/quickshell"
    RUNTIME_OUT="$out"
    RUNTIME_VERSION="$ver"
    return 0
  fi
  return 1
}

wrapper_is_managed() {
  local file=$1
  [[ -f $file && ! -L $file ]] && grep -qxF "$MANAGED_MARKER" "$file" 2>/dev/null
}

check_wrapper_slot() {
  if [[ -e $WRAPPER || -L $WRAPPER ]]; then
    wrapper_is_managed "$WRAPPER" ||
      die "já existe $WRAPPER e ele não pertence ao hydra-runtime; não vou sobrescrever."
  fi
}

warn_if_user_bin_missing() {
  case ":$PATH:" in
    *":$USER_BIN:"*) ;;
    *) warn "$USER_BIN não está no PATH desta sessão; adicione-o para usar qs/prowl." ;;
  esac
}

rollback_wrapper() {
  if [[ -e $WRAPPER || -L $WRAPPER ]]; then
    if wrapper_is_managed "$WRAPPER"; then
      rm -f -- "$WRAPPER"
      return 0
    fi
    return 1
  fi
  return 0
}

ensure_prowl() {
  local target="$USER_BIN/prowl"
  if command -v prowl >/dev/null 2>&1; then
    log "prowl já disponível: $(command -v prowl)"
    return 0
  fi
  mkdir -p "$USER_BIN"
  if [[ -e $target || -L $target ]]; then
    if [[ -f $target && ! -L $target ]] &&
       printf '%s  %s\n' "$PROWL_SHA256" "$target" | sha256sum -c - >/dev/null 2>&1; then
      chmod 755 -- "$target"
      log "prowl verificado já presente em $target"
      warn_if_user_bin_missing
      return 0
    fi
    warn "$target não corresponde ao binário prowl verificado; não sobrescrevo."
    return 0
  fi
  TEMP_PATH="$(mktemp "$USER_BIN/.prowl.XXXXXX")"
  if ! curl --fail --location --proto '=https' --proto-redir '=https' \
    --silent --show-error --connect-timeout 10 --max-time 180 \
    --output "$TEMP_PATH" "$PROWL_URL"; then
    rm -f -- "$TEMP_PATH"
    TEMP_PATH=""
    warn "prowl não instalado (offline/falha de rede); tente novamente quando houver rede."
    return 0
  fi
  if ! printf '%s  %s\n' "$PROWL_SHA256" "$TEMP_PATH" | sha256sum -c - >/dev/null 2>&1; then
    rm -f -- "$TEMP_PATH"
    TEMP_PATH=""
    die "SHA-256 inválido para prowl; download descartado."
  fi
  chmod 755 -- "$TEMP_PATH"
  if [[ -e $target || -L $target ]]; then
    rm -f -- "$TEMP_PATH"
    TEMP_PATH=""
    warn "$target surgiu durante o download; não sobrescrevo."
    return 0
  fi
  mv -f -- "$TEMP_PATH" "$target"
  TEMP_PATH=""
  log "prowl instalado em $target (MIT, SHA-256 verificado; gateway não configurado)"
  warn_if_user_bin_missing
}

ensure_build_deps() {
  command -v pacman >/dev/null 2>&1 || die "pacman é necessário para instalar dependências de compilação."
  command -v sudo >/dev/null 2>&1 || die "sudo é necessário para instalar dependências de compilação."
  local pkgs=(
    base-devel cmake ninja pkgconf cli11 vulkan-headers
    qt6-base qt6-declarative qt6-shadertools qt6-wayland qt6-svg
    wayland wayland-protocols pipewire libpulse polkit
  )
  local missing=() p
  for p in "${pkgs[@]}"; do
    if [[ $p == base-devel ]]; then
      if ! command -v gcc >/dev/null 2>&1 ||
         ! command -v g++ >/dev/null 2>&1 ||
         ! command -v make >/dev/null 2>&1; then
        missing+=("$p")
      fi
    elif ! pacman -Qq "$p" >/dev/null 2>&1; then
      missing+=("$p")
    fi
  done
  if ((${#missing[@]})); then
    log "Instalando dependências extras de compilação: ${missing[*]}"
    sudo pacman -S --needed --noconfirm "${missing[@]}"
  fi
  command -v cmake >/dev/null 2>&1 || die "cmake não encontrado após instalar dependências."
  command -v ninja >/dev/null 2>&1 || die "ninja não encontrado após instalar dependências."
  if ! command -v pkg-config >/dev/null 2>&1 && ! command -v pkgconf >/dev/null 2>&1; then
    die "pkgconf/pkg-config não encontrado após instalar dependências."
  fi
}

fetch_verified() {
  local url=$1 hash=$2 dest=$3 dir
  dir="$(dirname "$dest")"
  if [[ -f $dest ]]; then
    if printf '%s  %s\n' "$hash" "$dest" | sha256sum -c - >/dev/null 2>&1; then
      return 0
    fi
    warn "cache verificado falhou; baixando novamente: $dest"
    rm -f -- "$dest"
  fi
  mkdir -p "$dir"
  TEMP_PATH="$(mktemp "$dir/.download.XXXXXX")"
  if ! curl --fail --location --proto '=https' --proto-redir '=https' \
    --silent --show-error --connect-timeout 15 --max-time 600 \
    --output "$TEMP_PATH" "$url"; then
    rm -f -- "$TEMP_PATH"
    TEMP_PATH=""
    die "falha ao baixar $url"
  fi
  if ! printf '%s  %s\n' "$hash" "$TEMP_PATH" | sha256sum -c - >/dev/null 2>&1; then
    rm -f -- "$TEMP_PATH"
    TEMP_PATH=""
    die "SHA-256 inválido para $url; download descartado."
  fi
  mv -f -- "$TEMP_PATH" "$dest"
  TEMP_PATH=""
}

sanitize_tree_links() {
  local root=$1 link target rel relpath
  while IFS= read -r -d '' link; do
    target="$(readlink -- "$link" 2>/dev/null || true)"
    if [[ $target == /usr || $target == /usr/* ]]; then
      rel="${target#/}"
      if [[ -e "$root/$rel" || -L "$root/$rel" ]]; then
        relpath="$(realpath --relative-to="$(dirname "$link")" "$root/$rel")"
        ln -sfn -- "$relpath" "$link"
      else
        rm -f -- "$link"
      fi
    fi
  done < <(find "$root" -type l -print0)
}

install_private_build() {
  local existing qt out work src tarball jobs staged_ver
  existing="$(private_candidate || true)"
  if [[ -n $existing ]]; then
    PRIVATE_OUT="$existing"
    log "Reutilizando build privado compatível: $existing"
    return 0
  fi

  qt="$(qt_version || true)"
  [[ -n $qt ]] || die "não foi possível determinar a versão do Qt 6 (qtpaths6/qmake6/pkg-config/qt6-base)."
  out="$RUNTIME_ROOT/qt-$qt/quickshell-$QS_VERSION"
  PRIVATE_OUT="$out"

  ensure_build_deps
  mkdir -p "$RUNTIME_ROOT" "$SOURCE_CACHE"
  work="$(mktemp -d "$RUNTIME_ROOT/.build.XXXXXX")"
  BUILD_WORK="$work"

  tarball="$SOURCE_CACHE/quickshell-$QS_VERSION.tar.gz"
  fetch_verified "$SOURCE_URL" "$SOURCE_SHA256" "$tarball"
  tar -xf "$tarball" -C "$work"

  if [[ -f "$work/quickshell/CMakeLists.txt" ]]; then
    src="$work/quickshell"
  else
    src="$(find "$work" -mindepth 1 -maxdepth 2 -type f -name CMakeLists.txt -printf '%h\n' | head -n 1 || true)"
  fi
  [[ -n $src && -f "$src/CMakeLists.txt" ]] ||
    die "código-fonte do Quickshell não encontrado após extrair o tarball."

  jobs=$(nproc)
  local memory_jobs
  memory_jobs=$(awk '/^MemAvailable:/ {print int($2/1400000)}' /proc/meminfo)
  if (( jobs > memory_jobs )); then jobs=$memory_jobs; fi
  if (( jobs < 1 )); then jobs=1; fi
  jobs="${HYDRA_BUILD_JOBS:-$jobs}"
  log "Compilando Quickshell $QS_VERSION oficial no XDG privado (Qt $qt): $out"
  # Same upstream recipe/flags as ../scripts/rebuild-quickshell; VM build has no bwrap.
  cmake -S "$src" -B "$work/build" -G Ninja \
    -DCMAKE_PREFIX_PATH=/usr -DCMAKE_BUILD_TYPE=Release \
    -DDISTRIBUTOR="Hydra" -DCRASH_REPORTER=OFF -DCMAKE_INSTALL_PREFIX=/usr \
    -DINSTALL_QML_PREFIX=lib/qt6/qml \
    -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG"
  cmake --build "$work/build" --parallel "$jobs"
  DESTDIR="$work/output" cmake --install "$work/build"
  install -Dm644 "$src/LICENSE" "$work/output/usr/share/licenses/quickshell/LICENSE"

  test -d "$work/output/usr/lib/qt6/qml/Quickshell" ||
    die "módulos QML do Quickshell ausentes no build."
  sanitize_tree_links "$work/output"
  [[ -x "$work/output/usr/bin/quickshell" ]] ||
    die "binário privado quickshell ausente ou não executável."

  private_run "$work/output" --private-check-compat ||
    die "build privado falhou em --private-check-compat."
  staged_ver="$(private_version "$work/output")"
  version_at_least "$staged_ver" "$QS_VERSION" ||
    die "versão inesperada no build privado: ${staged_ver:-desconhecida}"

  mkdir -p "$(dirname "$out")"
  if [[ -e $out || -L $out ]]; then
    mv -- "$out" "$work/previous"
  fi
  if ! mv -- "$work/output" "$out"; then
    if [[ -e "$work/previous" || -L "$work/previous" ]]; then
      mv -- "$work/previous" "$out"
    fi
    die "falha ao publicar o build privado em $out."
  fi
  rm -rf -- "$work"
  BUILD_WORK=""
  log "Build privado publicado: $out"
}

write_wrapper() {
  local out=$1 bin_q dir_q qml_q
  check_wrapper_slot
  mkdir -p "$USER_BIN"
  bin_q="$(printf '%q' "$out/usr/bin/quickshell")"
  dir_q="$(printf '%q' "$out/usr/bin")"
  qml_q="$(printf '%q' "$out/usr/lib/qt6/qml")"
  TEMP_PATH="$(mktemp "$USER_BIN/.qs.hydra-runtime.XXXXXX")"
  {
    printf '#!/usr/bin/env bash\n'
    printf '%s\n' "$MANAGED_MARKER"
    printf 'set -euo pipefail\n'
    printf 'runtime_qml=%s\n' "$qml_q"
    printf 'runtime_bin_dir=%s\n' "$dir_q"
    printf 'runtime_bin=%s\n' "$bin_q"
    printf 'export QML_IMPORT_PATH="$runtime_qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"\n'
    printf 'export PATH="$runtime_bin_dir${PATH:+:$PATH}"\n'
    printf 'exec "$runtime_bin" "$@"\n'
  } >"$TEMP_PATH"
  chmod 700 -- "$TEMP_PATH"
  mv -f -- "$TEMP_PATH" "$WRAPPER"
  TEMP_PATH=""
  if ! "$WRAPPER" --private-check-compat >/dev/null 2>&1; then
    rollback_wrapper || true
    die "wrapper falhou em --private-check-compat; removido com segurança."
  fi
  log "Wrapper instalado: $WRAPPER -> $out/usr/bin/quickshell"
}

cmd_install() {
  local oqs ver out
  oqs="$(official_qs || true)"
  if [[ -n $oqs ]] && official_compatible "$oqs"; then
    ver="$(version_from_bin "$oqs")"
    log "Quickshell oficial $ver compatível em $oqs"
    if wrapper_is_managed "$WRAPPER"; then
      rm -f -- "$WRAPPER"
      log "Wrapper privado antigo removido; o Quickshell oficial volta a valer: $WRAPPER"
    fi
    ensure_prowl
    return 0
  fi

  log "Quickshell oficial ausente ou incompatível; preparando build privado."
  check_wrapper_slot
  install_private_build
  out="$PRIVATE_OUT"
  [[ -n $out ]] || die "build privado não informou seu diretório."
  private_compatible "$out" ||
    die "runtime privado em $out não passou na validação de compatibilidade."
  ensure_prowl
  write_wrapper "$out"
  warn_if_user_bin_missing
}

cmd_check() {
  if ! resolve_runtime; then
    die "nenhum Quickshell >= $QS_VERSION compatível encontrado; rode '$0 install'."
  fi
  if [[ $RUNTIME_KIND == official ]]; then
    log "OK Quickshell $RUNTIME_VERSION oficial compatível: $RUNTIME_BIN (--private-check-compat ok)"
  else
    log "OK Quickshell $RUNTIME_VERSION privado compatível: $RUNTIME_BIN (--private-check-compat ok)"
    if [[ -e $WRAPPER || -L $WRAPPER ]]; then
      if wrapper_is_managed "$WRAPPER"; then
        if ! "$WRAPPER" --private-check-compat >/dev/null 2>&1; then
          die "wrapper $WRAPPER falhou em --private-check-compat."
        fi
        log "Wrapper gerenciado válido: $WRAPPER"
      else
        warn "$WRAPPER existe mas não pertence ao hydra-runtime; não será alterado."
      fi
    else
      warn "$WRAPPER ausente; rode '$0 install' para criar o wrapper."
    fi
  fi
}

cmd_exec() {
  if ! resolve_runtime; then
    die "nenhum Quickshell >= $QS_VERSION compatível encontrado; rode '$0 install'."
  fi
  if [[ $RUNTIME_KIND == private ]]; then
    local qml="$RUNTIME_OUT/usr/lib/qt6/qml"
    export QML_IMPORT_PATH="$qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
    export PATH="$RUNTIME_OUT/usr/bin${PATH:+:$PATH}"
  fi
  exec "$RUNTIME_BIN" "$@"
}

cmd_rollback() {
  if [[ ! -e $WRAPPER && ! -L $WRAPPER ]]; then
    log "Nenhum wrapper gerenciado encontrado em $WRAPPER."
    return 0
  fi
  if wrapper_is_managed "$WRAPPER"; then
    rm -f -- "$WRAPPER"
    log "Wrapper gerenciado removido com segurança: $WRAPPER"
  else
    warn "$WRAPPER não pertence ao hydra-runtime; nada foi alterado."
  fi
}

cmd="${1:-help}"
if (($#)); then shift; fi
case "$cmd" in
  install)
    (($# == 0)) || die "install não aceita argumentos."
    cmd_install
    ;;
  check)
    (($# == 0)) || die "check não aceita argumentos."
    cmd_check
    ;;
  exec)
    cmd_exec "$@"
    ;;
  rollback)
    (($# == 0)) || die "rollback não aceita argumentos."
    cmd_rollback
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
