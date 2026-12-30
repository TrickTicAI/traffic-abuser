#!/usr/bin/env bash
# Two sets of scripted hands captures (tools/capture/hands-motion.sh), side by
# side: for every scenario both folders have,
#   OUT-DIR/<scenario>.mp4   2560x720, the first set on the left ("BEFORE"),
#                            the second on the right ("AFTER"); the shorter
#                            one holds its last frame
#   OUT-DIR/<scenario>.jpg   every 2nd frame of that video as a sheet of pairs
#                            (before | after), for reading without a player
#
#   tools/capture/hands-side-by-side.sh BEFORE-DIR AFTER-DIR OUT-DIR [scenario ...]
#
# Environment: SHEET_EVERY (default 2), SHEET_COLUMNS (default 3), LEFT and
# RIGHT (the two titles).
set -euo pipefail
die() { echo "hands-side-by-side: ERROR: $*" >&2; exit 1; }
[ $# -ge 3 ] || die "usage: tools/capture/hands-side-by-side.sh BEFORE-DIR AFTER-DIR OUT-DIR [scenario ...]"
before="$(cd "$1" && pwd)"
after="$(cd "$2" && pwd)"
mkdir -p "$3"
out="$(cd "$3" && pwd)"
shift 3
every="${SHEET_EVERY:-2}"
cols="${SHEET_COLUMNS:-3}"
left="${LEFT:-BEFORE}"
right="${RIGHT:-AFTER}"
command -v ffmpeg >/dev/null && command -v ffprobe >/dev/null || die "ffmpeg and ffprobe are needed"
font=""
for f in /usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf /usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf; do
  [ -r "$f" ] && { font=":fontfile=$f"; break; }
done
names=("$@")
if [ ${#names[@]} -eq 0 ]; then
  for f in "$before"/*.mp4; do
    [ -e "$f" ] || continue
    n="$(basename "$f" .mp4)"
    [ -f "$after/$n.mp4" ] && names+=("$n")
  done
fi
[ ${#names[@]} -gt 0 ] || die "no scenario is in both $before and $after"
count() { ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 "$1"; }
title() { echo "drawtext=text='$1'${font}:x=(w-tw)/2:y=44:fontsize=34:fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=10"; }
for n in "${names[@]}"; do
  [ -f "$before/$n.mp4" ] && [ -f "$after/$n.mp4" ] || { echo "skipped $n: not in both sets" >&2; continue; }
  ffmpeg -nostdin -v error -y -i "$before/$n.mp4" -i "$after/$n.mp4" -filter_complex \
    "[0:v]scale=1280:720,$(title "$left")[a];[1:v]scale=1280:720,$(title "$right")[b];[a][b]hstack=inputs=2[v]" \
    -map "[v]" -an -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -movflags +faststart "$out/$n.mp4"
  frames="$(count "$out/$n.mp4")"
  tiles=$(( (frames + every - 1) / every ))
  rows=$(( (tiles + cols - 1) / cols ))
  ffmpeg -nostdin -v error -y -i "$out/$n.mp4" -vf \
    "drawtext=text='%{n}'${font}:x=16:y=h-th-16:fontsize=44:fontcolor=white:box=1:boxcolor=black@0.5,select='not(mod(n\,${every}))',scale=960:270,tile=${cols}x${rows}:padding=4:color=0x05060a" \
    -frames:v 1 -q:v 3 "$out/$n.jpg"
  echo "$n: $frames frames -> $out/$n.mp4, $out/$n.jpg"
done
