#!/usr/bin/env bash
# Run check for the Windows download, under Wine on Linux: the file the maintainer
# gets is unpacked, started, its menus are used and the first level is played,
# all with real X keyboard input.
#
#   tools/export/check-windows-run.sh WINDOWS_ZIP [OUT_DIR]
#
# Needs tools/export/setup-wine.sh (Wine 11.0, xdotool; it also runs
# tools/capture/setup.sh for the private Xvfb and the lavapipe Vulkan driver).
#
# What it does:
#  1. unpacks the zip into C:\Games of a fresh Wine prefix in a new temporary
#     folder outside the repository; the prefix's Z: drive (the whole Linux
#     file system) is removed, so the game sees only its own folder and C:;
#  2. starts a private Xvfb (1280x720) and traffic-abuser.exe in it, with no
#     arguments, as a player starts it, on a fresh profile (HOME, prefix and
#     save are new). The only additions are TA_LOAD_TIMES=1 (the game prints
#     a line when the main menu and a level are drawn) and the Vulkan driver
#     (lavapipe, Mesa's CPU driver, unless TA_WINE_ICD names another
#     manifest): Wine's winevulkan passes the game's Vulkan calls to it;
#  3. waits for the main menu line and requires Forward+ on Vulkan (not a
#     fallback to Direct3D 12 or OpenGL);
#  4. with xdotool key presses: on the first-run screen Esc (focus CONTINUE)
#     and Enter; on the main menu Enter (CONTINUE: 1-1 Clock In on a new
#     save); on the run setup Enter (START); the level's opening broadcast
#     plays and the level loads (its TA_LOAD line);
#  5. plays: holds W and presses Space (jump) for TA_WINE_PLAY_SECONDS wall
#     seconds (default 8); the run's clock starts only on a movement key;
#  6. Esc (pause), Down until the focus stops on the last button (QUIT TO
#     MENU), Enter (back on the level list), Esc (main menu), Down to the last
#     button (QUIT), Enter: the game must exit with 0;
#  7. checks the save the game wrote (progress.json in the prefix's
#     AppData): 1-1 on Rush Hour has an attempt, which the game records only
#     for a run that a movement key started; checks that the view changed
#     while playing (SSIM of the level-ready picture and the playing ones,
#     under 0.9 and well under that of two level-ready pictures a second
#     apart, before any key);
#     a SCRIPT ERROR or an ERROR line other than the host's missing sound
#     card (WASAPI) fails the check.
#
# Each menu key waits until the picture changes and then settles (condition
# waits on screenshots, with generous limits), so a slow host only makes the
# run longer. A wrong step shows as no change, no level, no save or no exit.
# The mouse pointer is parked in a corner (a button under it takes the focus).
#
# Writes to OUT_DIR (default: a new folder under $TMPDIR, printed): numbered
# screenshots (NN-*.png), game.log (the game's and Wine's output),
# godot.log, progress.json and settings.cfg (from the prefix), wineboot.log,
# xvfb.log and RESULT.txt (the ok:/FAILED: lines). Prints ok: and FAILED:
# lines; exits non-zero when any check fails.
set -uo pipefail
usage="usage: check-windows-run.sh WINDOWS_ZIP [OUT_DIR]"
[ -n "${1:-}" ] || { echo "$usage" >&2; exit 2; }
zip="$(realpath "$1")"
[ -f "$zip" ] || { echo "no such zip: $1" >&2; exit 2; }
out="${2:-}"
if [ -z "$out" ]; then out="$(mktemp -d "${TMPDIR:-/tmp}/ta-windows-run.XXXXXX")"; fi
mkdir -p "$out"
out="$(realpath "$out")"
rm -f "$out"/*.png "$out/RESULT.txt"
repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null || true)"
play_seconds="${TA_WINE_PLAY_SECONDS:-8}"

# ---- tools ------------------------------------------------------------------------------
wine_home="${TA_WINE_HOME:-$HOME/.local/opt/ta-wine}"
capture_home="${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"
wine="" xdo="" xvfb="" icd=""
for f in "$wine_home"/wine-*/opt/wine-stable/bin/wine; do [ -x "$f" ] && wine="$f"; done
for f in "$wine_home"/xdotool-*/xdotool; do [ -x "$f" ] && xdo="$f"; done
xvfb="$(command -v Xvfb || true)"
for f in "$capture_home"/xvfb-*/usr/bin/Xvfb; do [ -x "$f" ] && xvfb="$f"; done
for f in "$capture_home"/lavapipe-*/lvp_icd.json; do [ -r "$f" ] && icd="$f"; done
icd="${TA_WINE_ICD:-$icd}"
for need in wine xdo xvfb icd; do
  [ -n "${!need}" ] || { echo "FAILED: $need not found: run tools/export/setup-wine.sh" | tee "$out/RESULT.txt"; exit 1; }
done
if ! "$xdo" --version >/dev/null 2>&1; then
  echo "FAILED: xdotool does not start ($("$xdo" --version 2>&1 | head -1)): run tools/export/setup-wine.sh" | tee "$out/RESULT.txt"
  exit 1
fi
wineserver="$(dirname "$wine")/wineserver"
for tool in ffmpeg xauth unzip python3; do
  command -v "$tool" >/dev/null || { echo "FAILED: $tool is missing (tools/export/setup-wine.sh says what to install)" | tee "$out/RESULT.txt"; exit 1; }
done

# ---- state, results, cleanup --------------------------------------------------------------
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-windows-run.XXXXXX")"
case "$tmp/" in "$repo"/*) echo "temporary folder $tmp is inside the repository" >&2; exit 1 ;; esac
prefix="$tmp/prefix"
status=0
started=$(date +%s)
xvfb_pid="" game_pid=""
shots=0
log="$out/game.log"
ok() { echo "ok: $*" | tee -a "$out/RESULT.txt"; }
note() { echo "   $*" | tee -a "$out/RESULT.txt"; }
fail() { echo "FAILED: $*" | tee -a "$out/RESULT.txt"; status=1; }
elapsed() { echo "$(( $(date +%s) - started )) s"; }
wenv() { # the environment every Wine process gets
  env -i PATH=/usr/bin:/bin HOME="$tmp/home" USER="${USER:-player}" LANG=C.UTF-8 \
    DISPLAY="$DISPLAY" XAUTHORITY="$XAUTHORITY" WINEPREFIX="$prefix" WINEDEBUG=fixme-all \
    WINEDLLOVERRIDES="mscoree,mshtml=" VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" "$@"
}
cleanup() {
  [ -n "$game_pid" ] && kill "$game_pid" 2>/dev/null
  [ -n "${DISPLAY:-}" ] && wenv "$wineserver" -k >/dev/null 2>&1
  [ -n "$game_pid" ] && wait "$game_pid" 2>/dev/null
  [ -n "$xvfb_pid" ] && kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT
finish() {
  echo "   evidence: $out ($(elapsed) in all)" | tee -a "$out/RESULT.txt"
  if [ "$status" -eq 0 ]; then echo "windows run check passed: $zip" | tee -a "$out/RESULT.txt"
  else echo "windows run check FAILED: $zip" | tee -a "$out/RESULT.txt"; fi
  exit "$status"
}
fatal() { fail "$*"; [ -f "$log" ] && { echo "   last lines of game.log:"; grep -v ':fixme:' "$log" | tail -25 | sed 's/^/   | /'; }; finish; }

# ---- screen helpers -------------------------------------------------------------------------
# grab <file>: the screen now below its top 90 pixels (where the run's
# subtitles keep typing behind the pause menu), grey, averaged down to blocks of
# 8x8 pixels (raw bytes): thin moving things like rain average out, a button
# whose edge lights up does not.
grab() {
  ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -video_size 1280x720 -i "$DISPLAY" -frames:v 1 \
    -vf crop=1280:630:0:90,scale=160:79:flags=area,format=gray -f rawvideo "$1" 2>/dev/null
}
# moved <a> <b>: how much of the picture changed between two grabs, in blocks
# per thousand that differ by more than 20 grey levels (1000: no picture).
moved() {
  python3 -I -c '
import sys
a, b = (open(f, "rb").read() for f in sys.argv[1:3])
n = min(len(a), len(b))
print("%.2f" % (1000.0 * sum(1 for x, y in zip(a, b) if abs(x - y) > 20) / n if n else 1000.0))' "$1" "$2" 2>/dev/null || echo 1000
}
gt() { python3 -I -c 'import sys; sys.exit(0 if float(sys.argv[1]) > float(sys.argv[2]) else 1)' "$1" "$2"; }
# shot <name>: a numbered screenshot in OUT_DIR; its path is left in $SHOT.
SHOT=""
shot() {
  shots=$((shots + 1))
  SHOT="$out/$(printf '%02d' "$shots")-$1.png"
  ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -video_size 1280x720 -i "$DISPLAY" -frames:v 1 "$SHOT" 2>/dev/null
}
alive() { [ -n "$game_pid" ] && kill -0 "$game_pid" 2>/dev/null; }
# wait_log <pattern> <seconds>: until game.log has the pattern (while the game runs).
wait_log() {
  local until=$(( $(date +%s) + $2 ))
  while [ "$(date +%s)" -lt "$until" ]; do
    grep -qE "$1" "$log" 2>/dev/null && return 0
    alive || { grep -qE "$1" "$log" 2>/dev/null; return; }
    sleep 0.5
  done
  return 1
}
# A picture "changed" when more than CHANGED per thousand of its blocks did,
# and has "settled" when two grabs 0.3 s apart differ in under STILL. A focus
# moving from one button to the next changes about 50 per thousand.
CHANGED=10
STILL=3
LAST_MOVED="" LAST_STILL=""
# settle <seconds>: until the picture settles; 1 if it never does.
settle() {
  local until=$(( $(date +%s) + $1 ))
  grab "$tmp/s0.raw"
  while [ "$(date +%s)" -lt "$until" ]; do
    sleep 0.3
    grab "$tmp/s1.raw"
    LAST_STILL="$(moved "$tmp/s0.raw" "$tmp/s1.raw")"
    gt "$LAST_STILL" "$STILL" || return 0
    mv -f "$tmp/s1.raw" "$tmp/s0.raw"
  done
  return 1
}
# changed_within <seconds>: until the picture differs from $tmp/before.raw; 1 if it does not.
changed_within() {
  local until=$(( $(date +%s) + $1 ))
  while :; do
    grab "$tmp/after.raw"
    LAST_MOVED="$(moved "$tmp/before.raw" "$tmp/after.raw")"
    gt "$LAST_MOVED" "$CHANGED" && return 0
    alive || fatal "the game exited (exit $(game_exit))"
    [ "$(date +%s)" -lt "$until" ] || return 1
    sleep 0.2
  done
}
key() { "$xdo" key --clearmodifiers "$1" 2>/dev/null; }
# press <key> <what it should do> [nosettle]: one key press; then the picture
# must change (within 60 s) and settle (within 20 s; a screen that keeps moving
# is noted), unless nosettle (a screen that animates, like the broadcast).
press() {
  alive || fatal "the game is not running before '$2' (exit $(game_exit))"
  grab "$tmp/before.raw"
  key "$1"
  changed_within 60 || fatal "nothing on screen changed within 60 s of pressing $1 ($2)"
  [ "${3:-}" = nosettle ] || settle 20 || note "(the screen still moves after $1: $2; last change $LAST_STILL per thousand)"
}
# to_last <key> <what> <most>: press the key until the focus stops moving (the
# last button that way): a press after which the picture does not change
# within 15 s. Works from whichever button has the focus. Prints the count.
to_last() {
  local n=0
  settle 20 || note "(the screen still moves before $2; last change $LAST_STILL per thousand)"
  while [ "$n" -lt "$3" ]; do
    alive || fatal "the game is not running during '$2' (exit $(game_exit))"
    grab "$tmp/before.raw"
    key "$1"
    changed_within 15 || { note "$2: $n press(es) of $1, then the focus stopped moving (change after the last press $LAST_MOVED per thousand)"; return 0; }
    n=$((n + 1))
    settle 20 || true
  done
  note "$2: the picture still changed after $3 presses of $1 (last change $LAST_MOVED per thousand)"
}
game_exit() { [ -f "$tmp/game.exit" ] && cat "$tmp/game.exit" || echo "running"; }
# ssim <a.png> <b.png>: the structural similarity of two pictures (1: the same).
ssim() {
  ffmpeg -hide_banner -i "$1" -i "$2" -lavfi ssim -f null - 2>&1 | sed -n 's/.* All:\([0-9.]*\).*/\1/p' | tail -1
}

: >"$out/RESULT.txt"
echo "Windows run check (Wine) of $zip" | tee -a "$out/RESULT.txt"
note "zip sha256 $(sha256sum "$zip" | cut -d' ' -f1)"

# ---- 1. the private screen ------------------------------------------------------------------
export XAUTHORITY="$tmp/xauth"
: >"$XAUTHORITY"
mkfifo "$tmp/displayfd"
"$xvfb" -displayfd 3 -nolisten tcp -auth "$XAUTHORITY" -noreset -screen 0 1280x720x24 3>"$tmp/displayfd" >"$out/xvfb.log" 2>&1 &
xvfb_pid=$!
display=""
read -r -t 30 display <"$tmp/displayfd" || true
[[ "$display" =~ ^[0-9]+$ ]] || fatal "Xvfb did not start (xvfb.log)"
xauth -q -f "$XAUTHORITY" add ":$display" . "$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
export DISPLAY=":$display"
note "Wine $("$wine" --version 2>/dev/null), private screen $DISPLAY, Vulkan driver $icd"

# ---- 2. a fresh prefix with the game in C:\Games ------------------------------------------
mkdir -p "$tmp/home"
t0=$(date +%s)
if ! wenv timeout -k 10 600 "$wine" wineboot -i >"$out/wineboot.log" 2>&1; then
  fatal "wineboot could not make a prefix (wineboot.log)"
fi
wenv timeout -k 10 120 "$wineserver" -w >/dev/null 2>&1
[ -d "$prefix/drive_c/windows" ] || fatal "wineboot made no prefix (wineboot.log)"
rm -f "$prefix/dosdevices/z:"
mkdir -p "$prefix/drive_c/Games"
unzip -q "$zip" -d "$prefix/drive_c/Games" || fatal "cannot unpack $zip"
game="$prefix/drive_c/Games/traffic-abuser"
[ -s "$game/traffic-abuser.exe" ] && [ -s "$game/traffic-abuser.pck" ] || fatal "the zip has no traffic-abuser/traffic-abuser.exe and .pck"
ok "fresh Wine prefix in $(( $(date +%s) - t0 )) s; the zip unpacked to C:\\Games\\traffic-abuser (no Z: drive)"
note "exe sha256 $(sha256sum "$game/traffic-abuser.exe" | cut -d' ' -f1)"

# ---- 3. start it like a player: no arguments ----------------------------------------------
t0=$(date +%s)
( cd "$game" && wenv TA_LOAD_TIMES=1 "$wine" traffic-abuser.exe >"$log" 2>&1; echo "$?" >"$tmp/game.exit" ) &
game_pid=$!
wait_log '"what":"main_menu"' 600 || fatal "no main menu within 600 s (exit $(game_exit))"
ok "the game started and drew its first screen in $(( $(date +%s) - t0 )) s"
renderer="$(grep -m1 -E '^(Vulkan|D3D12|OpenGL) .* - Using Device' "$log" || true)"
note "${renderer:-no renderer line}"
if grep -qE '^Vulkan .* - Forward\+ - Using Device' <<<"$renderer"; then ok "renderer: Forward+ on Vulkan"
else fail "the renderer is not Forward+ on Vulkan (a fallback): ${renderer:-none}"; fi

window=""
until=$(( $(date +%s) + 60 ))
while [ -z "$window" ] && [ "$(date +%s)" -lt "$until" ]; do
  window="$("$xdo" search --onlyvisible --name '^Traffic Abuser$' 2>/dev/null | head -1)"
  [ -n "$window" ] || sleep 0.5
done
[ -n "$window" ] || fatal "no window named 'Traffic Abuser' on $DISPLAY"
"$xdo" windowfocus --sync "$window" >/dev/null 2>&1
"$xdo" mousemove 1279 719 2>/dev/null         # the pointer in a corner, off every button
settle 30 || note "(the first screen still moves)"

# ---- 4. menus, by keyboard ------------------------------------------------------------------
shot first-run
press Escape "first-run screen: focus CONTINUE"
shot first-run-continue
press Return "first-run screen: CONTINUE"
shot main-menu
press Return "main menu: CONTINUE (1-1 on a new save)"
shot run-setup
t0=$(date +%s)
press Return "run setup: START" nosettle
shot starting
wait_log '"what":"level"' 900 || fatal "level 1-1 did not load within 900 s of START (exit $(game_exit))"
level="$(grep -m1 '"what":"level"' "$log" | python3 -I -c 'import json,sys; print(json.loads(sys.stdin.read()[len("TA_LOAD "):]).get("level",""))' 2>/dev/null)"
if [ "$level" = "1-1 Clock In" ]; then ok "menus: first-run screen, main menu CONTINUE, run setup START; level '$level' loaded $(( $(date +%s) - t0 )) s after START (opening broadcast included)"
else fail "menus: the level that loaded is '$level', not 1-1 Clock In"; fi

# ---- 5. play: hold W, jump --------------------------------------------------------------------
# The level line comes as the loading screen starts to go: wait for the level's
# view to replace it. Before a movement key the run waits (its world is still),
# so two pictures a second apart show how much the screen moves at rest.
grab "$tmp/before.raw"
changed_within 30 || note "(no change after the level line: the loading screen had already gone)"
settle 5 || true
shot level-ready
rest="$SHOT"
sleep 1
shot level-ready
ready="$SHOT"
"$xdo" keydown w 2>/dev/null
t0=$(date +%s)
playing=()
jumps=0
while [ $(( $(date +%s) - t0 )) -lt "$play_seconds" ]; do
  sleep 1.5
  "$xdo" key space 2>/dev/null
  jumps=$((jumps + 1))
  if [ ${#playing[@]} -lt 3 ]; then shot playing; playing+=("$SHOT"); fi
  alive || break
done
"$xdo" keyup w 2>/dev/null
alive || fatal "the game exited while playing (exit $(game_exit))"
note "played: W held for $(( $(date +%s) - t0 )) s with $jumps Space presses (wall time; the game's clock runs slower on a CPU renderer)"
at_rest="$(ssim "$rest" "$ready")"
note "view at rest: SSIM $(basename "$rest") -> $(basename "$ready") = ${at_rest:-?} (one second, no key held)"
sims=()
for p in "${playing[@]}"; do
  s="$(ssim "$ready" "$p")"
  note "view change: SSIM $(basename "$ready") -> $(basename "$p") = ${s:-?}"
  [ -n "$s" ] && sims+=("$s")
done
min="$(printf '%s\n' "${sims[@]}" | sort -g | head -1)"
if [ -n "$min" ] && [ -n "$at_rest" ] && python3 -I -c "import sys; m, r = map(float, sys.argv[1:3]); sys.exit(0 if m < 0.9 and m < r - 0.05 else 1)" "$min" "$at_rest"; then
  ok "the view changed while playing (lowest SSIM to the level-ready picture $min, under 0.9 and well under $at_rest at rest)"
else
  fail "the view hardly changed while W was held (lowest SSIM ${min:-none}, at rest ${at_rest:-none}): the input may not have reached the game"
fi

# ---- 6. pause, quit to the level list, quit the game ------------------------------------------
press Escape "pause menu"
shot pause
"$xdo" mousemove 1279 719 2>/dev/null       # the pointer out of the menu: a button under it takes the focus
to_last Down "pause menu: down to QUIT TO MENU (the last button)" 20
shot pause-quit-to-menu
press Return "pause menu: QUIT TO MENU"
shot level-list

# The save: the attempt is written when the run is left.
userdir=""
until=$(( $(date +%s) + 60 ))
while [ "$(date +%s)" -lt "$until" ]; do
  userdir="$(find "$prefix/drive_c/users" -type d -path '*/AppData/Roaming/Godot/app_userdata/Traffic Abuser' 2>/dev/null | head -1)"
  [ -n "$userdir" ] && grep -qs '"attempts"' "$userdir/progress.json" && break
  sleep 0.5
done
[ -n "$userdir" ] && cp "$userdir/progress.json" "$userdir/settings.cfg" "$out/" 2>/dev/null
savecheck="$(python3 -I - "$out/progress.json" 2>&1 <<'EOF'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception as e:
    print(f"   save: none ({e})"); sys.exit(1)
r = (((d.get("levels") or {}).get("w1-01-clock-in") or {}).get("difficulties") or {}).get("standard") or {}
print("   save: 1-1 Clock In on Rush Hour: %d attempt(s), %d death(s), best splits %s"
      % (int(r.get("attempts", 0)), int(r.get("deaths", 0)), json.dumps(r.get("best_splits", {}))))
sys.exit(0 if int(r.get("attempts", 0)) >= 1 else 1)
EOF
)"
rc=$?
echo "$savecheck" | tee -a "$out/RESULT.txt"
if [ $rc -eq 0 ]; then ok "the save records the played attempt of 1-1 (the game opens an attempt only on a movement key)"
else fail "no attempt of 1-1 in the save (progress.json): the run did not start or was not saved"; fi

press Escape "level list: back to the main menu"
shot main-menu-again
to_last Down "main menu: down to QUIT (the last button)" 20
shot main-menu-quit
"$xdo" key --clearmodifiers Return 2>/dev/null
until=$(( $(date +%s) + 120 ))
while alive && [ "$(date +%s)" -lt "$until" ]; do sleep 0.5; done
if alive; then fail "the game did not exit within 120 s of QUIT"; else
  code="$(game_exit)"
  if [ "$code" = 0 ]; then ok "QUIT on the main menu closed the game (exit 0)"; else fail "the game exited with $code after QUIT"; fi
fi
game_pid=""
[ -n "$userdir" ] && cp "$userdir/logs/godot.log" "$out/godot.log" 2>/dev/null

# ---- 7. the log --------------------------------------------------------------------------------
logcheck="$(python3 -I - "$log" <<'EOF'
import re, sys
lines = open(sys.argv[1], errors="replace").read().splitlines()
bad, host, notes = [], [], []
for i, l in enumerate(lines):
    at = lines[i + 1].strip() if i + 1 < len(lines) else ""
    if l.startswith("SCRIPT ERROR"):
        bad.append(l + "  " + at)
    elif l.startswith("ERROR:"):
        if "drivers/wasapi" in at or "WASAPI" in l:
            host.append(l)          # no sound card on this host: Godot falls back to no sound
        elif "resources still in use at exit" in l:
            notes.append(l)
        else:
            bad.append(l + "  " + at)
wine_err = sum(1 for l in lines if re.match(r"^[0-9a-f]{4}:err:", l))
print(f"   log: {len(bad)} error(s); {len(host)} ERROR line(s) from the host's missing sound card (WASAPI; the game goes on without sound); {wine_err} Wine err: line(s)")
for l in notes:
    print("   note, at exit: " + l)
for l in bad[:20]:
    print("   error: " + l)
sys.exit(1 if bad else 0)
EOF
)"
rc=$?
echo "$logcheck" | tee -a "$out/RESULT.txt"
if [ $rc -eq 0 ]; then ok "no SCRIPT ERROR and no unexpected ERROR in game.log"; else fail "errors in game.log (listed above)"; fi
finish
