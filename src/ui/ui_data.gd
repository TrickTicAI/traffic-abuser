## What the menus read about levels and saved progress, in one place: the
## level system's LevelList (every level script in res://levels) and the
## player's Progress (user://progress.json), the same save a run and the shop
## write to.
class_name UiData
extends RefCounted

const DIFFICULTY_IDS := LevelCatalog.DIFFICULTIES
const EXTREME_LOCK := "Finish all eight levels in one world on Road Rage"
## What each difficulty changes, in plain words (design: Difficulty).
const DIFFICULTY_WORDS := {
	"extreme": ["One life", "Faster traffic and runner", "Shorter holds", "Extra lasers", "Extreme badge"],
	"easy": ["Every checkpoint, plus extra ones", "Hazards give you longer windows",
		"Your first road touch per section bounces you back up", "A little more time to jump off an edge",
		"Two stars at most"],
	"standard": ["Checkpoints as designed", "Hazard timing as designed", "Three stars"],
	"brutal": ["No checkpoints", "Hazards give you shorter windows", "Some gaps are wider",
		"Three stars and a Road Rage badge"],
}
## One short line per difficulty, for the difficulty choice.
const DIFFICULTY_LINES := {
	"extreme": "One life, faster traffic, extra lasers",
	"easy": "Extra checkpoints, a free save, two stars at most",
	"standard": "The level as designed, three stars",
	"brutal": "No checkpoints, tighter hazards, a Road Rage badge",
}

## The build list: the levels a build lets the menus start, one level id per
## line ("#" begins a comment, blank lines are skipped). A level not on it is
## locked in the menus exactly as a level held back from the build
## (LevelBuilder.hold_back) is: it gets `held_back` and the "Not in this
## build yet" problem, so the level select, Continue and Next treat it alike.
## An absent or empty list puts every level in the build.
## Only an exported game reads it (the export ships it: export_presets.cfg's
## include filter). Run from the project (the editor, the tests, the bot
## suites, the tools) the menus have no build list; a --level start, the bot,
## the level guards and LevelList never read it in any build.
const BUILD_LIST := "res://levels/build_levels.txt"
## Why a level off the build list is locked (after LevelList.HELD_BACK).
const NOT_ON_BUILD_LIST := "not on this build's level list"

## The build list the menus read; "" reads none. Tests point it at a scratch file.
static var build_list := BUILD_LIST if OS.has_feature("template") else ""

var progress: Progress
var levels: Array = []               # LevelList.all() entries
## The ids on the build list read when opening ([]: every level is in the build).
var build_ids: PackedStringArray = []

## Open the saved progress. `progress_path` "" is the player's save.
static func open(progress_path := "") -> UiData:
	var d := UiData.new()
	d.levels = LevelList.new().all()
	d.build_ids = read_build_list(build_list)
	lock_off_list(d.levels, d.build_ids)
	d.progress = Progress.open(progress_path) if progress_path != "" else Progress.open()
	return d

func world_levels(world: int) -> Array:
	return levels.filter(func(e: Dictionary) -> bool: return int(e.world) == world)

func find(id: String) -> Dictionary:
	for e: Dictionary in levels:
		if e.id == id:
			return e
	return {}

## The ids on a build list file, in its order; [] when the file is absent or
## lists none (or `path` is "").
static func read_build_list(path: String) -> PackedStringArray:
	var ids: PackedStringArray = []
	if path == "" or not FileAccess.file_exists(path):
		return ids
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		var id := line.get_slice("#", 0).strip_edges()
		if id != "" and not ids.has(id):
			ids.append(id)
	return ids

## Lock every level not on the build list as a held-back level is locked.
## Nothing changes when the list is empty.
static func lock_off_list(entries: Array, ids: PackedStringArray) -> void:
	if ids.is_empty():
		return
	for e: Dictionary in entries:
		if ids.has(String(e.id)) or e.has("held_back"):
			continue
		e.held_back = NOT_ON_BUILD_LIST
		var problems: Array = e.get("problems", [])
		problems.append(LevelList.HELD_BACK + NOT_ON_BUILD_LIST)
		e.problems = problems

## The next level that can be played after this one, skipping levels locked
## for any reason (a script with problems, a level held back from this build).
## When a closed world comes first, its first level that is in the build
## (locked: the results show which world opens next), as at a world's end; {}
## when nothing is left.
func next_of(id: String) -> Dictionary:
	var at := -1
	for i in levels.size():
		if levels[i].id == id:
			at = i
			break
	if at < 0:
		return {}
	for j in range(at + 1, levels.size()):
		var e: Dictionary = levels[j]
		if level_open(e) or (not world_open(int(e.world)) and not e.has("problems")):
			return e
	return {}

func world_open(world: int) -> bool:
	return progress.world_open(world)

func difficulty_open(id: String) -> bool:
	return id in DIFFICULTY_IDS and (id != LevelCatalog.EXTREME or progress.extreme_open())

func next_difficulty(current: String) -> String:
	var next: String = DIFFICULTY_IDS[(DIFFICULTY_IDS.find(current) + 1) % DIFFICULTY_IDS.size()]
	return next if difficulty_open(next) else DIFFICULTY_IDS[0]

## A world opens as a whole. Its After Hours track is an earned bonus.
func level_open(e: Dictionary) -> bool:
	return not e.is_empty() and not e.has("problems") and world_open(int(e.world)) \
		and (int(e.index) != LevelCatalog.AFTER_HOURS or progress.road_rage_clear(e.world))

func levels_finished(world: int) -> int:
	return progress.levels_finished(world)

func record(id: String, difficulty: String) -> Dictionary:
	return progress.level(id, difficulty)

func stars(id: String) -> int:
	return progress.stars(id)

func next_star(id: String, difficulty: String) -> Dictionary:
	return progress.next_star(id, difficulty)

func coins() -> int:
	return progress.coins()

## How many of a level's coins have been paid for (on any difficulty).
func coins_found(id: String) -> int:
	return progress.coins_found(id).size()

func world_stars(world: int) -> int:
	var n := 0
	for e: Dictionary in world_levels(world):
		n += stars(e.id)
	return n

func total_stars() -> int:
	var n := 0
	for e: Dictionary in levels:
		n += stars(e.id)
	return n

## A level's dare as text ("" when it has none).
static func dare_text(e: Dictionary) -> String:
	var d: Variant = e.get("dare", {})
	if d is Dictionary:
		return String((d as Dictionary).get("text", ""))
	return ""

## Badges earned on any difficulty: {coins, no_deaths, dare, extreme}.
func badges(id: String) -> Dictionary:
	var out := {"coins": false, "no_deaths": false, "dare": false, "extreme": false}
	for d in DIFFICULTY_IDS:
		var b: Dictionary = record(id, d).get("badges", {})
		for k: String in out:
			out[k] = out[k] or bool(b.get(k, false))
	return out

## The level Continue plays: the first open level not finished on any
## difficulty; when every open level is finished, the first open one below
## three stars; else the last open level.
func suggested() -> Dictionary:
	var open := levels.filter(level_open)
	for e: Dictionary in open:
		if not _finished_any(String(e.id)):
			return e
	for e: Dictionary in open:
		if stars(e.id) < 3:
			return e
	return open[-1] if open.size() else {}

func _finished_any(id: String) -> bool:
	for d in DIFFICULTY_IDS:
		if bool(record(id, d).get("finished", false)):
			return true
	return false

static func difficulty_title(id: String) -> String:
	return String(LevelCatalog.DIFFICULTY.get(id, {}).get("title", id))

## The most stars a difficulty gives (Easy: 2).
static func star_cap(id: String) -> int:
	return int(LevelCatalog.DIFFICULTY.get(id, {}).get("star_cap", 3))

## The time a star needs (1: none, 2: par, 3: fast).
static func star_time(e: Dictionary, n: int) -> float:
	var st: Dictionary = e.get("stars", {})
	match n:
		2:
			return float(st.get("par", INF))
		3:
			return float(st.get("fast", INF))
	return INF
