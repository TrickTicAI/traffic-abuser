#!/usr/bin/env bash
# Export, load the Build 3 bot save, finish another level, buy, then verify
# the same records after a restart. Only this temporary profile is touched.
set -euo pipefail
cd "$(dirname "$0")/../.."
project="$PWD"
mkdir -p build
touch build/.gdignore
out=$(mktemp -d "$PWD/build/records.XXXXXXXX")
echo "Evidence in $out"
godot --headless --import >"$out/import.log" 2>&1 || { tail -40 "$out/import.log"; exit 1; }
godot --headless --export-release Linux "$out/runner.x86_64" >"$out/export.log" 2>&1 || { tail -40 "$out/export.log"; exit 1; }
cd "$out"
export HOME="$out/profile" XDG_DATA_HOME="$out/profile/data" XDG_CONFIG_HOME="$out/profile/config" XDG_CACHE_HOME="$out/profile/cache"
save="$XDG_DATA_HOME/godot/app_userdata/Traffic Abuser"
mkdir -p "$save"
cp "$project/tests/level/fixtures/build3-progress.json" "$save/progress.json"
timeout 600 ./runner.x86_64 --headless --fixed-fps 120 -- --bot=runner --bot-save --seed=1 --level=res://levels/w1/02_fast_lane.gd --quit-on-end --seconds=100 >run.log 2>&1 || { tail -20 run.log; exit 1; }
# A test-only observer runs alongside the normal boot scene in this scratch export.
printf '[autoload]\nRecordObserver="*%s/tests/level/export_records.gd"\n' "$project" >override.cfg
for phase in buy read; do
  TA_RECORDS_PHASE=$phase timeout 90 ./runner.x86_64 --headless --quit-after 2000 >"$phase.log" 2>&1 || { tail -30 "$phase.log"; exit 1; }
  grep '^TA_RECORDS ' "$phase.log" >"$phase.txt" || { tail -30 "$phase.log"; exit 1; }
done
mv override.cfg observer.cfg
cmp buy.txt read.txt
cat read.txt
TA_LOAD_TIMES=quit timeout 90 ./runner.x86_64 --headless -- --menus >menus.log 2>&1
grep '^TA_LOAD .*main_menu' menus.log
if grep -E 'SCRIPT ERROR|Parse Error' ./*.log; then exit 1; fi
