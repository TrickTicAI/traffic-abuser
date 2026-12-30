#!/usr/bin/env bash
# Run from the project with a real Vulkan display, e.g. tools/look/profile.sh 01_clock_in
# With no level names it measures all eight in sequence. The temporary project
# alone has the profiling autoload. The normal export excludes tools/.
# TA_OFFSCREEN=1 renders without presenting (for Xvfb GPU measurements).
# --fixed-fps fixes mouse delivery at two physics ticks per frame. Report
# real elapsed microseconds, never the resulting synthetic engine FPS.
set -euo pipefail
cd "$(dirname "$0")/../.."
editor="${GODOT:-godot}"
release="${TA_LINUX_TEMPLATE:-$HOME/.local/share/godot/export_templates/4.7.2.stable/linux_release.x86_64}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/game"
cp -a project.godot export_presets.cfg main.tscn assets src levels "$work/game/"
cp tools/look/profile.gd "$work/game/gpu_profile.gd"
cp "$release" "$work/bench"
cd "$work/game"
printf '\n[autoload]\nPortProfile="*res://gpu_profile.gd"\n' >> project.godot
"$editor" --headless --import >"$work/import.log" 2>&1 || { tail -35 "$work/import.log"; exit 1; }
if grep -E "SCRIPT ERROR|Parse Error" "$work/import.log"; then exit 1; fi
"$editor" --headless --export-pack Linux "$work/bench.pck" >"$work/export.log" 2>&1 || { tail -35 "$work/export.log"; exit 1; }
if grep -E 'SCRIPT ERROR|Parse Error' "$work/export.log"; then exit 1; fi
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config"
levels=("$@")
if [ "$#" = 0 ]; then
	for path in levels/w1/*.gd; do levels+=("$(basename "$path" .gd)"); done
fi
for id in "${levels[@]}"; do
	run=(-- --level="res://levels/w1/$id.gd" --difficulty=standard --bot=runner --bot-coins --seed=1 --seconds=100 --quit-on-end --quality="${TA_QUALITY:-medium}")
	TA_PORT_PROFILE=record "$work/bench" --headless --fixed-fps 60 "${run[@]}" >"$work/tape.log" 2>&1
	grep -q '"state":"FINISHED"' "$work/tape.log" || { tail -20 "$work/tape.log"; exit 1; }
	TA_PORT_PROFILE=replay "$work/bench" --fixed-fps 60 --display-driver x11 --rendering-driver vulkan --rendering-method forward_plus \
		--resolution 1920x1080 --audio-driver Dummy --disable-vsync "${run[@]}" | tee "$work/run.log"
	grep -q '^TA_PROFILE .*"finish":true' "$work/run.log" || exit 1
	grep -q '"missing_models":{}' "$work/run.log" || exit 1
done
