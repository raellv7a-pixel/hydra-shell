#!/usr/bin/env bash
# Validate a local wallpaper candidate before Hydra changes its desired state
# or hands the path to a renderer. Arguments are passed directly to every
# command: no shell interpolation and no temporary files.
set -u

src="${1:-}"

if [[ -z "$src" ]]; then
  printf 'Wallpaper path is empty.\n' >&2
  exit 2
fi

if [[ "$src" == file://* ]]; then
  src="${src#file://}"
  src="${src#localhost}"
fi

if [[ ! -e "$src" && ! -L "$src" ]]; then
  printf 'Wallpaper file does not exist.\n' >&2
  exit 2
fi
if [[ ! -f "$src" ]]; then
  printf 'Wallpaper path is not a regular file.\n' >&2
  exit 3
fi
if [[ ! -r "$src" ]]; then
  printf 'Wallpaper file is not readable.\n' >&2
  exit 4
fi
if [[ ! -s "$src" ]]; then
  printf 'Wallpaper file is empty.\n' >&2
  exit 5
fi
if ! command -v ffmpeg >/dev/null 2>&1; then
  printf 'ffmpeg is unavailable for wallpaper validation.\n' >&2
  exit 6
fi

runner=()
if command -v timeout >/dev/null 2>&1; then
  runner=(timeout --kill-after=2 15)
fi

# Decode one bounding frame to the null muxer. -abort_on empty_output makes
# ffmpeg fail when the input opens but yields no frame (for example an
# audio-only file or a truncated stream).
"${runner[@]}" ffmpeg -nostdin -hide_banner -loglevel error -abort_on empty_output \
  -i "$src" -map 0:v:0 -frames:v 1 -an -sn -dn -f null - >/dev/null 2>&1
status=$?
if (( status != 0 )); then
  if (( status == 124 || status == 137 )); then
    printf 'Wallpaper validation timed out.\n' >&2
  else
    printf 'Wallpaper file could not be decoded.\n' >&2
  fi
  exit 7
fi

exit 0
