#!/usr/bin/env bash
# Build Hydra's native Qt/PipeWire modules and the palette quantizer library.
# Input and Spectrum emit qmldir descriptors with the real plugin directory
# because Quickshell's qs:@ URLs are not filesystem paths for dlopen.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SOURCE_DIR="$ROOT/Native"
BUILD_DIR="$SOURCE_DIR/build"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# Preserve the configured generator on incremental builds. Only refresh CMake
# metadata on relocation, never recursively remove a mounted build directory.
options=()
if [[ -f "$BUILD_DIR/CMakeCache.txt" ]]; then
  cached_source="$(sed -n 's/^CMAKE_HOME_DIRECTORY:INTERNAL=//p' "$BUILD_DIR/CMakeCache.txt")"
  if [[ -n "$cached_source" && "$cached_source" != "$SOURCE_DIR" ]]; then
    options+=(--fresh)
  fi
fi
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" "${options[@]}" -DCMAKE_BUILD_TYPE=Release
cmake --build "$BUILD_DIR" --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-2}"

# Verify each installed QML plugin descriptor resolves to a library produced
# in this checkout; a stale absolute path would only fail at shell startup.
for module in Input Spectrum; do
  module_dir="$SOURCE_DIR/$module"
  qmldir="$module_dir/qmldir"
  [[ -f "$qmldir" ]] || die "Missing generated $qmldir (native $module module was not built)."
  read -r plugin_key plugin_name plugin_dir < <(awk '$1 == "plugin" { print; exit }' "$qmldir") || true
  [[ "$plugin_key" == "plugin" && -n "$plugin_name" ]] ||
    die "$qmldir has no plugin descriptor for qs.Native.$module."
  [[ "$plugin_dir" == "$module_dir" ]] ||
    die "$qmldir points at $plugin_dir instead of $module_dir; rebuild this checkout."
  compgen -G "$plugin_dir/lib${plugin_name}*.so" >/dev/null ||
    die "$qmldir names plugin $plugin_name but no lib${plugin_name}*.so exists in $plugin_dir."
done

[[ -f "$BUILD_DIR/libhydrapalette.so" ]] ||
  die "Palette quantizer library was not built at $BUILD_DIR/libhydrapalette.so."
