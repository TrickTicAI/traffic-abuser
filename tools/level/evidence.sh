#!/usr/bin/env bash
# Everything that shows what a level is and that it can be played, in one
# folder: the map, the validator's report, the bot's runs and a video of one
# of them. The bot's runs and the video are AUTOMATED and say so.
#
#   tools/level/evidence.sh <level.gd> [out-folder] [options]
#   tools/level/evidence.sh levels/w1/01_clock_in.gd
#
# Options:
#   --difficulty=standard    easy, standard, brutal or extreme (default standard)
#   --seeds=1,2,3            the bot's seeds; the first one is filmed
#   --bot=runner             runner (the fast profile) or runner-safe
#                            (the first seed, the filmed one, plays for coins)
#   --no-video               skip the video (it needs tools/capture/setup.sh once per machine)
#
# Writes into the folder (default .local/level-evidence/<level id>/ at the
# repository root, which git ignores):
#   <id>.map.png, <id>.map.svg            the level sheet
#   <id>.validation.txt, .json            the hard rules, per difficulty
#   <id>.bot.json                         one entry per seed: finished, time, deaths, the bot's own log summary
#   <id>.bot.mp4                          the first seed's run, 720p 30 fps, labelled automated
#   SUMMARY.txt                           one screen: what passed, what did not
# Exit code 0 when the validator passes and every seed finishes at or under
# the two-star time; 1 otherwise; 2 for bad arguments.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
repo="$here"
godot="${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}"

level=""
out=""
difficulty="standard"
seeds="1,2,3"
bot="runner"
video=1
for a in "$@"; do
  case "$a" in
    --difficulty=*) difficulty="${a#*=}" ;;
    --seeds=*) seeds="${a#*=}" ;;
    --bot=*) bot="${a#*=}" ;;
    --no-video) video=0 ;;
    --*) echo "evidence: unknown option $a" >&2; exit 2 ;;
    *) if [ -z "$level" ]; then level="$a"; elif [ -z "$out" ]; then out="$a"; else echo "evidence: too many arguments" >&2; exit 2; fi ;;
  esac
done
[ -n "$level" ] || { echo "usage: tools/level/evidence.sh <level.gd> [out-folder] [--difficulty=] [--seeds=1,2,3] [--bot=runner|runner-safe] [--no-video]" >&2; exit 2; }
case "$difficulty" in easy|standard|brutal|extreme) ;; *) echo "evidence: difficulty must be easy, standard, brutal or extreme" >&2; exit 2 ;; esac

# The level as a res:// path, whatever way it was written.
case "$level" in
  res://*) res="$level" ;;
  /*) res="res://${level#"$here"/}" ;;
  *) if [ -f "$here/$level" ]; then res="res://$level"; else res="res://$(realpath --relative-to="$here" "$level")"; fi ;;
esac
[ -f "$here/${res#res://}" ] || { echo "evidence: no level file at $here/${res#res://}" >&2; exit 2; }

"$godot" --headless --path "$here" --import >/dev/null 2>&1 || true
facts="$("$godot" --headless --path "$here" --script res://tools/level/facts.gd -- "$res" 2>/dev/null | grep '^LEVEL_FACTS ' | tail -1 || true)"
[ -n "$facts" ] || { echo "evidence: the level does not load; its problems:" >&2; "$godot" --headless --path "$here" --script res://tools/level/facts.gd -- "$res" 2>&1 | grep -E '^PROBLEM ' >&2 || true; exit 1; }
fact() { echo "${facts#LEVEL_FACTS }" | python3 -c "import json,sys; print(json.load(sys.stdin)['$1'])"; }
id="$(fact id)"
name="$(fact name)"
par="$(fact par)"
one_star="$(fact one_star)"
[ -n "$out" ] || out="$repo/.local/level-evidence/$id"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
status=0
say() { echo "evidence: $*" >&2; }

say "map"
"$godot" --headless --path "$here" --script res://tools/level/map.gd -- --level="$res" --out="$out" --difficulty="$difficulty" >"$out/map.log" 2>&1 \
  && map_line="map: $id.map.png" || { map_line="map: FAILED (see map.log)"; status=1; }

say "validator"
if "$godot" --headless --path "$here" --script res://tools/level/validate.gd -- --level="$res" --out="$out" >"$out/validate.log" 2>&1; then
  validator_line="validator: every hard rule passes on all four difficulties ($id.validation.txt)"
else
  validator_line="validator: A HARD RULE FAILS ($id.validation.txt)"; status=1
fi

# The bot plays through the real game. A run may take up to twice the one-star time.
limit="$(python3 -c "print(int(float('$one_star') * 2 + 20))")"
say "bot runs, seeds $seeds (automated)"
: >"$out/bot.lines"
IFS=',' read -r -a seed_list <<<"$seeds"
# The first seed is the filmed one and plays for coins (--bot-coins: a roof
# that brings coins is worth more to the bot), so the video shows coins being
# taken; the other seeds play for the time alone.
coin_flag="--bot-coins"
for seed in "${seed_list[@]}"; do
  line="$("$godot" --headless --fixed-fps 120 --path "$here" -- --level="$res" --difficulty="$difficulty" --bot="$bot" --seed="$seed" $coin_flag --quit-on-end --seconds="$limit" 2>/dev/null | grep '^TA_RESULT ' | tail -1 || true)"
  echo "$seed ${line#TA_RESULT }" >>"$out/bot.lines"
  coin_flag=""
done
bot_line="$(python3 - "$out/bot.lines" "$out/$id.bot.json" "$par" "$difficulty" "$bot" <<'PY'
import json, sys
lines, dest, par, difficulty, bot = sys.argv[1], sys.argv[2], float(sys.argv[3]), sys.argv[4], sys.argv[5]
runs, ok = [], True
for row in open(lines):
    seed, _, text = row.strip().partition(" ")
    try:
        r = json.loads(text)
    except ValueError:
        r = {"state": "NO RESULT"}
    finished = r.get("state") == "FINISHED"
    under = finished and float(r.get("seconds", 1e9)) <= par
    ok = ok and under
    runs.append({"seed": int(seed), "automated": True, "bot": bot, "difficulty": difficulty, "finished": finished,
                 "seconds": r.get("seconds"), "under_two_star_time": under, "two_star_time": par, "deaths": r.get("deaths"),
                 "attempts": r.get("attempts"), "outcome": r.get("outcome"), "reached_m": r.get("s"),
                 "plays_for_coins": bool((r.get("bot") or {}).get("plays_for_coins")), "coins": (r.get("bot") or {}).get("coins"),
                 "coins_in_level": (r.get("bot") or {}).get("coins_in_level"), "game": r})
json.dump({"automated": True, "note": "Played by a bot that reads the game state and presses the real controls. A bot finish proves the level can be finished, not that it is fun.", "runs": runs}, open(dest, "w"), indent=1)
def coins(r):
    return " playing for coins, %s of %s taken" % (r["coins"], r["coins_in_level"]) if r["plays_for_coins"] else ""
parts = ["seed %d: %s" % (r["seed"], ("%.2f s" % r["seconds"] + coins(r) + ("" if r["under_two_star_time"] else " (over the two-star time)")) if r["finished"] else "DID NOT FINISH (%s at %s m)" % (r["outcome"] or r["game"].get("state"), r["reached_m"])) for r in runs]
print(("OK " if ok else "FAIL ") + "bot (AUTOMATED, %s, %s): %s; two-star time %.1f s" % (bot, difficulty, "; ".join(parts), par))
PY
)"
case "$bot_line" in OK\ *) ;; *) status=1 ;; esac
bot_line="${bot_line#OK }"; bot_line="${bot_line#FAIL }"
rm -f "$out/bot.lines"

video_line="video: skipped (--no-video)"
if [ "$video" = 1 ]; then
  say "video of seed ${seed_list[0]} (automated)"
  # The video is a run of its own on the first seed, to the finish: the
  # recorder steps the game at the film's frame rate, so it is not tick for
  # tick the headless run above, and its own time and coins are reported
  # beside it (and kept in the bot's json as "filmed"). The recorder checks a
  # video of a fixed --seconds frame for frame, and a level takes a few
  # frames to build before its clock starts, so the run is recorded to its
  # end instead. When the headless run did not finish there is no video.
  film="$(python3 - "$out/$id.bot.json" <<'PY'
import json, math, sys
run = json.load(open(sys.argv[1]))["runs"][0]
print(int(math.ceil(float(run["seconds"]) + 30.0)) if run["finished"] else 0)
PY
)"
  if [ "$film" = 0 ]; then
    echo "no video: the bot did not finish on seed ${seed_list[0]}" >"$out/video.log"
    video_line="video: none (the bot did not finish on seed ${seed_list[0]})"; status=1
  elif TA_RECORD_TIMEOUT="$((180 + 40 * film))" "$here/tools/record.sh" "$out/$id.bot.mp4" --level="$res" --difficulty="$difficulty" --bot="$bot" --seed="${seed_list[0]}" --bot-coins --quit-on-end >"$out/video.log" 2>&1; then
    filmed="$(python3 - "$out/video.log" "$out/$id.bot.json" <<'PY'
import json, sys
log, dest = sys.argv[1], sys.argv[2]
r = {}
for row in open(log, errors="replace"):
    if row.startswith("TA_RESULT "):
        try:
            r = json.loads(row[10:])
        except ValueError:
            pass
bot = r.get("bot") or {}
data = json.load(open(dest))
data["filmed"] = {"automated": True, "seed": data["runs"][0]["seed"], "finished": r.get("state") == "FINISHED", "seconds": r.get("seconds"),
                  "deaths": r.get("deaths"), "plays_for_coins": bool(bot.get("plays_for_coins")), "coins": bot.get("coins"),
                  "coins_in_level": bot.get("coins_in_level"),
                  "note": "The filmed run is its own run of this seed; it is not tick for tick the headless run of the same seed."}
json.dump(data, open(dest, "w"), indent=1)
f = data["filmed"]
if not r:
    print("its result was not read")
elif f["finished"]:
    print("finished in %.2f s, %s death(s)%s" % (f["seconds"], f["deaths"], ", %s of %s coins taken" % (f["coins"], f["coins_in_level"]) if f["coins"] is not None else ""))
else:
    print("DID NOT FINISH")
PY
)"
    video_line="video: $id.bot.mp4 (AUTOMATED run of its own on seed ${seed_list[0]}, the picture says so: $filmed)"
    case "$filmed" in finished*) ;; *) status=1 ;; esac
  else
    video_line="video: FAILED (see video.log)"; status=1
  fi
fi

{
  echo "$name ($id), $difficulty"
  echo "$map_line"
  echo "$validator_line"
  echo "$bot_line"
  echo "$video_line"
  echo "folder: $out"
} | tee "$out/SUMMARY.txt"
exit $status
