#!/usr/bin/env bash
# Extract a representative still frame for a video wallpaper so shell theme
# generation can analyze a valid image while WallpaperService keeps the
# original wallpaper path for favorites, previews and IPC.
set -euo pipefail

src="${1:-}"
cache_dir="${2:-}"

# Normalize file:// URLs before any filesystem test or ffmpeg call.
if [[ "$src" == file://* ]]; then
  src="${src#file://}"
  src="${src#localhost}"
fi

if [[ -z "$src" || ! -f "$src" || -z "$cache_dir" ]]; then
  exit 1
fi

mkdir -p -- "$cache_dir"
identity="$(readlink -f -- "$src" 2>/dev/null || printf '%s' "$src")"
stamp="$(stat -c '%Y:%s' -- "$src" 2>/dev/null || printf '0:0')"
key="$(printf '%s\0%s\0v2' "$identity" "$stamp" | md5sum | awk '{print $1}')"
out="$cache_dir/$key.png"
if [[ -s "$out" ]]; then
  printf '%s\n' "$out"
  exit 0
fi

work="$cache_dir/.poster.$$"
mkdir -p -- "$work"
cleanup() { rm -rf -- "$work" 2>/dev/null || true; }
trap cleanup EXIT

if command -v timeout >/dev/null 2>&1; then
  runner=(timeout 20)
else
  runner=()
fi

# 0..255 average grey value of a decoded image; 0 if unreadable.
frame_luma() {
  local image="$1" value
  value="$("${runner[@]}" ffmpeg -v error -i "$image" -vf "scale=1:1" -frames:v 1 -f rawvideo -pix_fmt gray - 2>/dev/null | od -An -tu1 -N1 2>/dev/null | tr -d '[:space:]' || true)"
  if [[ "$value" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$value"
  else
    printf '0\n'
  fi
}

# Representative frame from the opening batch (avoids a transient black frame).
extract_thumbnail() {
  local dest="$1"
  "${runner[@]}" ffmpeg -v error -y -i "$src" -vf "thumbnail=60,scale='min(1280,iw)':-2" -frames:v 1 "$dest" >/dev/null 2>&1
}

# Frame at an explicit offset for dark openings or very short clips.
extract_at() {
  local offset="$1" dest="$2"
  "${runner[@]}" ffmpeg -v error -y -ss "$offset" -i "$src" -vf "thumbnail=30,scale='min(1280,iw)':-2" -frames:v 1 "$dest" >/dev/null 2>&1
}

# First decodable frame, used only when representative extraction fails.
extract_first() {
  local dest="$1"
  "${runner[@]}" ffmpeg -v error -y -i "$src" -vf "scale='min(1280,iw)':-2" -frames:v 1 "$dest" >/dev/null 2>&1
}

best="$work/best.png"
candidate="$work/candidate.png"

if ! extract_thumbnail "$candidate" || [[ ! -s "$candidate" ]]; then
  rm -f -- "$candidate"
  if ! extract_first "$candidate" || [[ ! -s "$candidate" ]]; then
    exit 1
  fi
fi
cp -f -- "$candidate" "$best"
best_luma="$(frame_luma "$best")"

# Dark opening: sample later points of the clip and keep the brightest
# representative frame rather than shipping an almost-black poster.
if (( best_luma < 40 )); then
  duration=""
  if command -v ffprobe >/dev/null 2>&1; then
    duration="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$src" 2>/dev/null || true)"
  fi
  offsets=()
  if [[ "$duration" =~ ^[0-9]+([.][0-9]+)?$ ]] && awk -v d="$duration" 'BEGIN { exit !(d > 0) }'; then
    for fraction in 0.25 0.5 0.75; do
      offset="$(awk -v d="$duration" -v f="$fraction" 'BEGIN { printf "%.2f", d * f }')"
      offsets+=("$offset")
    done
  else
    offsets=(2 5 10)
  fi
  for offset in "${offsets[@]}"; do
    rm -f -- "$candidate"
    if extract_at "$offset" "$candidate" && [[ -s "$candidate" ]]; then
      luma="$(frame_luma "$candidate")"
      if (( luma > best_luma )); then
        best_luma="$luma"
        cp -f -- "$candidate" "$best"
      fi
      if (( best_luma >= 55 )); then
        break
      fi
    fi
  done
fi

tmp="$out.tmp.$$.png"
cp -f -- "$best" "$tmp"
mv -f -- "$tmp" "$out"
trap - EXIT
rm -rf -- "$work" 2>/dev/null || true
printf '%s\n' "$out"
