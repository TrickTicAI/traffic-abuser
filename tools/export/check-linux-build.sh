#!/usr/bin/env bash
# Launch check for the Linux download: proves the zip runs on its own.
#
#   tools/export/check-linux-build.sh build/traffic-abuser-linux-x86_64.zip
#
# Unpacks the zip into a fresh temporary folder outside the repository and, for
# tracks a, b and c, runs from there
#   ./traffic-abuser.x86_64 --headless -- --track=<t> --bot=idle --seconds=5
# with HOME pointed at an empty folder and, where the kernel allows a user
# namespace, the whole repository hidden behind an empty mount, so the game can
# only use what is in its pack. A track passes when the game exits 0, prints a
# TA_RESULT line with "state":"RUNNING" for that track, and prints no ERROR or
# SCRIPT ERROR line. Exits non-zero if any track fails.
#
# Headless means no renderer runs: this proves the pack is complete (scripts,
# scenes, models, hull JSON) and the game loop runs, not that it draws. When
# DISPLAY is set it also starts track a in a window and requires the Forward+
# (Vulkan) renderer to come up; that is a start, not a look at the picture.
set -euo pipefail
zip="$(realpath "${1:?usage: check-linux-build.sh ZIP}")"
repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null || true)"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-launch-check.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
case "$tmp/" in "$repo"/*) echo "temporary folder $tmp is inside the repository" >&2; exit 1 ;; esac
unzip -q "$zip" -d "$tmp"
game="$tmp/traffic-abuser"
exe="$game/traffic-abuser.x86_64"
[ -x "$exe" ] || { echo "no executable traffic-abuser/traffic-abuser.x86_64 in $zip" >&2; exit 1; }
[ -s "$game/traffic-abuser.pck" ] || { echo "no traffic-abuser/traffic-abuser.pck in $zip" >&2; exit 1; }
mkdir -p "$tmp/home"

# Hide the repository if we can (unprivileged user + mount namespace).
hide=()
if [ -n "$repo" ] && unshare -r -m true 2>/dev/null; then
  hide=(unshare -r -m sh -c 'mount -t tmpfs -o size=1m,mode=0555 none "$1" && shift && exec "$@"' sh "$repo")
  echo "unpacked to $game; repository $repo hidden from the game"
else
  echo "unpacked to $game; WARNING: could not hide the repository (no user namespaces)"
fi

status=0
# run_one <label> <track> <need> <env assignments...> -- <game args...>
# <need> is a pattern the log must contain (empty: none).
run_one() {
  local label="$1" track="$2" need="$3"
  shift 3
  local envs=()
  while [ "$1" != -- ]; do envs+=("$1"); shift; done
  shift
  local log="$tmp/$label.log" code line errors
  set +e
  (cd "$game" && env -i PATH=/usr/bin:/bin HOME="$tmp/home" LANG=C.UTF-8 "${envs[@]}" \
    "${hide[@]}" timeout 300 ./traffic-abuser.x86_64 "$@" -- --track="$track" --bot=idle --seconds=5) >"$log" 2>&1
  code=$?
  set -e
  line="$(grep '^TA_RESULT ' "$log" | tail -1 || true)"
  errors="$(grep -E 'ERROR' "$log" || true)"
  echo "== $label: exit $code"
  if [ -n "$need" ]; then grep -E "$need" "$log" || true; fi
  echo "${line:-no TA_RESULT line}"
  if [ "$code" -ne 0 ] || [ -n "$errors" ] || ! grep -q '"state":"RUNNING"' <<<"$line" \
    || ! grep -q "\"track\":\"$track\"" <<<"$line" || { [ -n "$need" ] && ! grep -qE "$need" "$log"; }; then
    [ -n "$errors" ] && head -20 <<<"$errors"
    echo "FAILED: $label"
    tail -25 "$log"
    status=1
  else
    echo "ok: $label"
  fi
}

for track in a b c; do
  run_one "track $track" "$track" "" -- --headless
done

# With a display (DISPLAY set, e.g. an Xvfb), also start track a in a window on
# the real renderer: Forward+ on Vulkan. Audio uses the dummy driver so a host
# without a sound card prints no ALSA error.
if [ -n "${DISPLAY:-}" ]; then
  xenv=(DISPLAY="$DISPLAY")
  [ -n "${XAUTHORITY:-}" ] && xenv+=(XAUTHORITY="$XAUTHORITY")
  # A software Vulkan driver chosen by the caller (a host with no graphics card).
  [ -n "${VK_DRIVER_FILES:-}" ] && xenv+=(VK_DRIVER_FILES="$VK_DRIVER_FILES" VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-$VK_DRIVER_FILES}")
  run_one "windowed track a on $DISPLAY" a '^Vulkan .* - Forward\+ - Using Device' "${xenv[@]}" -- --audio-driver Dummy
else
  echo "== windowed start: not checked (no DISPLAY)"
fi
if [ "$status" -eq 0 ]; then echo "launch check passed: $zip"; else echo "launch check FAILED: $zip"; fi
exit $status
