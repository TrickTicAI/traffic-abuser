#!/usr/bin/env python3
"""Write assets/audio/manifest.json: every event id of the sound bible (and the
few the game adds), with its bus, priority, space, gain, loop and variation
rules, and the files that play for it.

    tools/audio/build_manifest.py                      # rescan the files, keep the rows
    tools/audio/build_manifest.py --bible PATH.json    # take the rows from the lab's sound-bible.json

Files are found by name in assets/audio/sfx/, following the bible's naming:
`<id>.wav|ogg`, `<id>_NN` for variations, `<id>_start|_loop|_end[_NN]` for the
parts of a start/loop/end set. So a final file is a drop-in: copy it into the
folder under its id's name (removing the draft it replaces), run this script,
and the game plays it. The game itself never needs a code change for a file.

An id with no file is silent (the game logs it once). The review lists them.
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(os.path.dirname(HERE))
AUDIO = os.path.join(PROJECT, "assets", "audio")
SFX = os.path.join(AUDIO, "sfx")
MANIFEST = os.path.join(AUDIO, "manifest.json")

GROUP_BUS = {
    "Movement": "Player",
    "Wind and speed": "Player",
    "Vehicles": "Vehicles",
    "Crashes and debris": "World",
    "Hazards": "Hazards",
    "Abilities, tools and pickups": "Player",
    "Scoring, Flow and stars": "Interface",
    "Checkpoint, death, restart and finish": "Player",
    "Interface and broadcast": "Interface",
    "Ambience by world": "Ambience",
}
BUS_OVERRIDE = {
    "player_crush": "Player", "near_miss_whoosh": "Player", "laser_zap": "Player", "burn": "Player",
    "ability_ready": "Interface", "ability_denied": "Interface", "checkpoint": "Interface",
    "restart_whoosh": "Interface", "restart_level": "Interface", "finish_stinger": "Interface",
}
GROUP_BUDGET = {
    "Movement": "player", "Wind and speed": "player", "Vehicles": "vehicles", "Crashes and debris": "crashes",
    "Hazards": "hazards", "Abilities, tools and pickups": "player", "Scoring, Flow and stars": "interface",
    "Checkpoint, death, restart and finish": "interface", "Interface and broadcast": "interface", "Ambience by world": "ambience",
}
BUDGET_OVERRIDE = {"debris_settle": "debris", "crate_hit": "debris", "wreck_impact": "debris", "player_crush": "player",
                   "death": "player", "death_road": "player", "death_fall": "player", "finish_gate": "player"}
# Simultaneous sounds per budget (sound bible, "Priority and voice limits").
BUDGETS = {"player": 8, "hazards": 12, "crashes": 6, "debris": 10, "vehicles": 16, "interface": 4, "ambience": 4}

# Cues the game needs that the bible has no id for (the design notes,
# "What the player must always be able to read").
EXTENSIONS = [
    {"id": "roof_leave", "group": "Movement", "when": "the feet leave a vehicle's roof (airborne 0.04 s)", "length": "0.13 s",
     "character": "short falling sweep", "loop": "no", "variations": 1, "priority": 1, "space": "2D", "gain_db": -9},
    {"id": "roof_catch", "group": "Movement", "when": "landing on a vehicle other than the one left (a hop)", "length": "0.16 s",
     "character": "bright two-step rise", "loop": "no", "variations": 1, "priority": 1, "space": "2D", "gain_db": -7},
    {"id": "double_jump_ready", "group": "Movement", "when": "the double jump is available again after it was spent", "length": "0.12 s",
     "character": "small high double tick", "loop": "no", "variations": 1, "priority": 2, "space": "2D", "gain_db": -12},
]

for sid, event, sound, duration in [
    ("truck_grab", "hands catch the side or back of a truck", "paired glove slaps and a scrape", .31),
    ("barrel_roll", "drums roll free", "accelerating hollow rattle", .93),
    ("ram_push", "a ram shoves a queue", "hydraulics and scraping steel", .85),
    ("plough_hit", "a bulldozer blade strikes", "blade ring and steel drag", .72),
    ("boom_break", "a booth boom breaks", "short splintering crack", .46),
]:
    grab = sid == "truck_grab"
    EXTENSIONS.append({"id": sid, "group": "Movement" if grab else "Hazards", "when": event,
                       "length": f"{duration} s", "character": sound, "loop": "no", "variations": 3,
                       "priority": 1 if grab else 2, "space": "2D" if grab else "3D", "gain_db": -4})

LAB_SOURCE = "Synthesised in code by the audio lab (traffic-abuser-audio-lab, sfx-src/sounds.py:%s); no third-party audio"
EXTRA_SOURCE = "Synthesised in code by tools/audio/synth_extras.py; no third-party audio"
LAB_IDS = {"checkpoint", "coin", "crash_large", "crash_small", "death", "double_jump", "engine_heavy", "explosion", "finish_stinger",
           "hazard_warn", "jump", "land_hard", "land_soft", "restart_whoosh", "slide", "star_award", "step_metal", "wall_kick",
           "wind_fast", "wind_mid", "wind_slow"}
EXTRA_IDS = {"roof_leave", "roof_catch", "double_jump_ready", "death_road", "death_fall", "player_crush", "player_thrown",
             "ledge_assist", "horn", "brake_air", "tyre_squeal", "gantry_warn", "gantry_swing", "gantry_hit", "flow_up",
             "flow_down", "ui_pause_in", "ui_pause_out"}
PARTS = ("start", "loop", "end")


def loop_kind(text):
    t = str(text).strip()
    if t == "yes":
        return "loop"
    if t == "start/loop/end":
        return "set"
    return "no"


def event_from_row(row, group, extension=False):
    sid = row["id"]
    interface = GROUP_BUS.get(group) == "Interface" or BUS_OVERRIDE.get(sid) == "Interface"
    footstep = sid.startswith("step_")
    return {
        "group": group,
        "when": row["when"],
        "length": row["length"],
        "character": row["character"],
        "loop": loop_kind(row["loop"]),
        "variations": int(row["variations"]),
        "priority": int(row["priority"]),
        "space": row["space"],
        "gain_db": float(row["gain_db"]),
        "bus": BUS_OVERRIDE.get(sid, GROUP_BUS[group]),
        "budget": BUDGET_OVERRIDE.get(sid, GROUP_BUDGET[group]),
        "pitch_range": 0.0 if interface else (0.05 if footstep else 0.03),
        "gain_range": 0.0 if interface else 1.5,
        "extension": extension,
    }


def scan(ids):
    """file name -> (id, part, variation) by the naming convention; longest id wins."""
    found = {}
    by_len = sorted(ids, key=len, reverse=True)
    pattern = {}
    for sid in by_len:
        pattern[sid] = re.compile(r"^%s(?:_(start|loop|end))?(?:_(\d\d))?$" % re.escape(sid))
    for name in sorted(os.listdir(SFX)):
        stem, ext = os.path.splitext(name)
        if ext not in (".wav", ".ogg"):
            continue
        for sid in by_len:
            m = pattern[sid].match(stem)
            if m:
                found[name] = (sid, m.group(1) or "", int(m.group(2) or 0))
                break
        else:
            found[name] = None
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bible", help="the audio lab's sound-bible.json (else the rows already in the manifest)")
    args = ap.parse_args()
    old = json.load(open(MANIFEST)) if os.path.exists(MANIFEST) else {}
    events = {}
    bible_ids = []
    if args.bible:
        bible = json.load(open(args.bible))
        for g in bible["groups"]:
            for row in g["rows"]:
                events[row["id"]] = event_from_row(row, g["title"])
                bible_ids.append(row["id"])
        if len(bible_ids) != int(bible["ids"]):
            sys.exit("the bible lists %d ids but has %d rows" % (bible["ids"], len(bible_ids)))
    else:
        if not old:
            sys.exit("no manifest yet: give --bible")
        bible_ids = list(old["bible"]["ids"])
        for sid, e in old["events"].items():
            keep = {k: v for k, v in e.items() if k not in ("files", "parts", "stand_in")}
            events[sid] = keep
    for row in EXTENSIONS:
        events[row["id"]] = event_from_row(row, row["group"], True)
    files = scan(list(events))
    orphans = [n for n, v in files.items() if v is None]
    if orphans:
        sys.exit("files that match no event id (rename them to <id>[_part][_NN]): %s" % ", ".join(orphans))
    old_sources = old.get("sources", {})
    sources = {}
    for sid, e in events.items():
        mine = sorted((v[1], v[2], n) for n, v in files.items() if v[0] == sid)
        e["files"] = [n for part, _, n in mine if part == ""]
        parts = {p: [n for part, _, n in mine if part == p] for p in PARTS}
        if any(parts.values()):
            e["parts"] = parts
        for _, _, n in mine:
            if n in old_sources:
                sources[n] = old_sources[n]
            elif sid in {"amb_w2_canyon", "amb_w2_detail", "impact_rock", "steam_blast", "gust_warn", "gust_loop"}:
                sources[n] = "Original synthesis by tools/audio/dry_run.py, no external samples"
            elif sid in LAB_IDS:
                sources[n] = LAB_SOURCE % sid
            elif sid in EXTRA_IDS:
                sources[n] = EXTRA_SOURCE
            else:
                sources[n] = "unrecorded: write where this file came from and its licence here"
    manifest = {
        "about": "Event id -> files. Generated by tools/audio/build_manifest.py from the sound bible "
                 "(traffic-abuser-audio-lab/sound-bible.json) and the files in sfx/. Edit the script's tables or "
                 "drop files and rerun it; see the design notes, 'Sound and music'.",
        "bible": {"source": "traffic-abuser-audio-lab/sound-bible.json (bible-src/catalogue.py)", "ids": bible_ids},
        "budgets": BUDGETS,
        "events": events,
        "sources": dict(sorted(sources.items())),
    }
    with open(MANIFEST, "w") as f:
        json.dump(manifest, f, indent=1)
        f.write("\n")
    own = [s for s, e in events.items() if e["files"] or e.get("parts")]
    stand = [s for s, e in events.items() if "stand_in" in e]
    silent = [s for s in events if s not in own and s not in stand]
    print("%d ids (%d from the bible, %d added): %d with files, %d on a stand-in, %d silent" %
          (len(events), len(bible_ids), len(EXTENSIONS), len(own), len(stand), len(silent)))


if __name__ == "__main__":
    main()
