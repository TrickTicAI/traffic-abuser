## The player's saved progress: results per level and difficulty, coins, owned
## items and the loadout, and the ghost of each best run.
##
## The rules are the design's (the design notes, "Scoring, stars
## and flow", "Difficulty", "Progression", "Reasons to play again"):
## - Best time and best score are kept separately, each with the loadout used.
## - The five best times are kept per level and difficulty (top_times,
##   fastest first); the best time is always the first of them.
## - Stars count once per level: the best over all difficulties. Easy gives at
##   most 2 (LevelCatalog.DIFFICULTY[..].star_cap).
## - Coins are banked only by record_run(): each coin id of a level pays 25
##   once ever (on any difficulty), and each star tier of a level pays 50, 100,
##   200 the first time it is earned. The third distinct Night Shift finish
##   pays a one-time 750. Replaying a checkpoint never earns.
## - Badges (coins, no_deaths, dare, and brutal for a Brutal finish) are kept
##   once earned, per level and difficulty.
## - World 1 is always open; another world opens when 6 of the previous world's
##   8 levels are finished on any difficulty.
##
## The save is one plain JSON file with a `format` number, written atomically
## (a temporary file, then a rename). A damaged file is kept beside it under
## another name and the game starts from an empty save. Keys this build does
## not know (from a newer build) are kept and written back. The file holds no
## personal data. Opening a record that has a best time but not in its five
## best (a save with the best time only) seeds the list with it
## (_seed_top_times); the format stays 1. Ghosts live in a folder beside it,
## one file per level and difficulty.
##
## Counting attempts: record_run() counts the attempt it finishes and adds the
## run's deaths. record_attempt() is for an attempt that ends without a finish
## (a death that ends it, a full restart, quitting to the menu); call it once
## per such attempt, never for an attempt that then finishes.
class_name Progress
extends RefCounted

## Emitted after anything in the progress changes (not on save()).
signal career_news(titles: Array)
signal changed

const FORMAT := 1
const DEFAULT_PATH := "user://progress.json"
const WORLDS := 5
const WORLD_OPENS_AT := 6
const COIN_VALUE := 25
## Coins for reaching 1, 2 and 3 stars on a level the first time.
const STAR_TIER_COINS := [50, 100, 200]
## Three one-star clears, even with no pickups, cover Spring Heels.
const NIGHT_SHIFT_BONUS := 750
const TOP_TIMES := 5
const GHOST_HZ := 10
const RANKS := ["", "C", "B", "A", "S"]
const BADGES := ["coins", "no_deaths", "dare", "brutal", "extreme"]
const START_ITEMS := ["air_dash", "slow_motion"]
const START_LOADOUT := {"ability": "air_dash", "tool": "slow_motion"}

## Where the save lives.
var path := DEFAULT_PATH
## The saved data, exactly as written (unknown keys included).
var data: Dictionary = {}
## Where the damaged file was moved to when open() found one, else "".
var damaged_copy := ""
## The level list next_star() reads star times from; made on first use.
var levels: LevelList

## Opens the save at `file`, or an empty save when there is none or it is
## damaged (the damaged file is renamed, see damaged_copy).
static func open(file := DEFAULT_PATH) -> Progress:
	var p := Progress.new()
	p.path = file
	p.data = {}
	if FileAccess.file_exists(file):
		var parsed: Variant = _parse(FileAccess.get_file_as_string(file))
		if typeof(parsed) == TYPE_DICTIONARY and _is_number((parsed as Dictionary).get("format")):
			p.data = parsed
		else:
			p.damaged_copy = _free_name(file.get_basename() + ".damaged", "." + file.get_extension())
			DirAccess.rename_absolute(file, p.damaged_copy)
	p._fill_defaults()
	p._seed_top_times()
	# Build 3 knew the best score, before Night Shift had rank thresholds.
	for id: String in p.data.levels:
		if not id.begins_with("w1-"):
			continue
		for difficulty: String in LevelCatalog.DIFFICULTIES:
			var r := p._record(id, difficulty, false)
			if not r.get("finished", false) or r.get("rank", "") != "":
				continue
			if p.levels == null:
				p.levels = LevelList.new()
			var entry := p.levels.find(id)
			if not entry.is_empty():
				r.rank = LevelScore.rank_at(entry.ranks, int(r.get("best_score", 0)))
	return p

## Writes the save atomically. Returns OK or the file error.
func save() -> Error:
	return _write_atomic(path, JSON.stringify(data, "\t", true, true) + "\n")

# ---- results ------------------------------------------------------------------

## The result of one level on one difficulty. A level never played gives the
## same keys with zeros. best_time is 0 until the level is finished.
func level(level_id: String, difficulty: String) -> Dictionary:
	var r := _record(level_id, difficulty, false)
	var out := {
		"finished": bool(r.get("finished", false)),
		"attempts": int(r.get("attempts", 0)),
		"deaths": int(r.get("deaths", 0)),
		"best_time": float(r.get("best_time", 0.0)),
		"best_time_loadout": _dict(r.get("best_time_loadout")).duplicate(true),
		"stars": int(r.get("stars", 0)),
		"best_score": int(r.get("best_score", 0)),
		"best_score_loadout": _dict(r.get("best_score_loadout")).duplicate(true),
		"rank": String(r.get("rank", "")),
		"badges": {},
		"splits": [],
		"top_times": [],
	}
	var badges := _dict(r.get("badges"))
	for b: String in BADGES:
		out.badges[b] = bool(badges.get(b, false))
	for s: Variant in _list(r.get("splits")):
		if typeof(s) == TYPE_DICTIONARY:
			out.splits.append({"checkpoint": String(s.get("checkpoint", "")), "t": float(s.get("t", 0.0))})
	out.best_splits = best_splits(r)
	for t: Variant in _list(r.get("top_times")):
		out.top_times.append(float(t))
	return out

## Fastest arrival at each checkpoint, independent of the best finish.
## Include this attempt for live comparisons and seed from Build 3's splits.
static func best_splits(record: Dictionary, current: Array = []) -> Dictionary:
	var best := {}
	var stored := _dict(record.get("best_splits"))
	for key: String in stored:
		if _is_number(stored[key]) and float(stored[key]) > 0:
			best[key] = float(stored[key])
	for split: Variant in _list(record.get("splits")) + current:
		if not split is Dictionary:
			continue
		var id := String(split.get("checkpoint", ""))
		var t := float(split.get("t", 0.0))
		if id != "" and t > 0.0 and t < float(best.get(id, INF)):
			best[id] = t
	return best

## The level's stars: the best over all difficulties.
func stars(level_id: String) -> int:
	var best := 0
	for difficulty: String in LevelCatalog.DIFFICULTIES:
		best = maxi(best, int(_record(level_id, difficulty, false).get("stars", 0)))
	return best

## How far the best time on this difficulty is from the next star:
## {stars: the next star count, seconds: how much faster the run must be}.
## A level not finished yet gives {stars 1, seconds 0} (finishing is the next
## star). {} at 3 stars, at the difficulty's star cap, or when the level's star
## times are not known (not in `levels`).
func next_star(level_id: String, difficulty: String) -> Dictionary:
	var r := level(level_id, difficulty)
	var cap := int(LevelCatalog.DIFFICULTY.get(difficulty, {}).get("star_cap", 3))
	var have := int(r.stars)
	if have >= cap or have >= 3:
		return {}
	if not r.finished:
		return {"stars": 1, "seconds": 0.0}
	if levels == null:
		levels = LevelList.new()
	var entry := levels.find(level_id)
	if entry.is_empty():
		return {}
	var target := float(entry.stars.par) if have <= 1 else float(entry.stars.fast)
	if target <= 0.0:
		return {}
	return {"stars": maxi(have, 1) + 1, "seconds": maxf(0.0, float(r.best_time) - target)}

## Records a finished run and banks its coins; saves the file. `run` is
##   {level, world, index, difficulty, loadout, time, score, stars, rank,
##    deaths, coins [ids collected in this run], coins_in_level,
##    badges {coins, no_deaths, dare}, splits [{checkpoint, t}],
##    ghost ({hz, samples} or a list of [x, y, z, yaw] at 10 Hz), seed, build}.
## stars and rank are the game's; stars are only clamped to the difficulty's cap.
## Returns {new_best_time, new_best_score, stars_gained, coins_gained,
## badges_gained [names], world_opened (0, or the world that just opened),
## top_times (the five best after this run, fastest first), top_index (this
## run's place in them, -1 when it is not one of the five)}.
func record_run(run: Dictionary) -> Dictionary:
	var result := {"new_best_time": false, "new_best_score": false, "stars_gained": 0, "coins_gained": 0,
		"badges_gained": [], "world_opened": 0}
	var level_id := String(run.get("level", ""))
	var difficulty := String(run.get("difficulty", ""))
	var time := float(run.get("time", 0.0))
	if level_id == "" or not LevelCatalog.DIFFICULTIES.has(difficulty) or not is_finite(time) or time <= 0.0:
		result.refused = "a run needs a level id, a difficulty (easy, standard, brutal or extreme) and a time above 0"
		return result
	if not run.get("challenge", {}).is_empty():
		Challenge.finish(self, run, result)
		_save_finish(run, result)
		return result
	var world := int(run.get("world", 0))
	var opened_before := levels_finished(world)
	var track_unlock := difficulty == "brutal" and not road_rage_clear(world)
	var stars_before := stars(level_id)

	var entry := _level_entry(level_id, true)
	if world > 0:
		entry.world = world
	if int(run.get("index", 0)) > 0:
		entry.index = int(run.index)
	var r := _record(level_id, difficulty, true)
	var first := not bool(r.get("finished", false))
	var loadout := _dict(run.get("loadout")).duplicate(true)
	r.best_splits = best_splits(r, _list(run.get("splits")))
	r.finished = true
	r.attempts = int(r.get("attempts", 0)) + 1
	r.deaths = int(r.get("deaths", 0)) + maxi(0, int(run.get("deaths", 0)))

	if first or time < float(r.get("best_time", 0.0)):
		result.new_best_time = true
		r.best_time = time
		r.best_time_loadout = loadout
		var splits: Array = []
		for s: Variant in _list(run.get("splits")):
			if typeof(s) == TYPE_DICTIONARY:
				splits.append({"checkpoint": String(s.get("checkpoint", "")), "t": float(s.get("t", 0.0))})
		r.splits = splits
		r.best_time_seed = run.get("seed", 0)
		r.best_time_build = String(run.get("build", ""))
		_store_ghost(level_id, difficulty, time, run.get("ghost"))
	var score := int(run.get("score", 0))
	if first or score > int(r.get("best_score", 0)):
		result.new_best_score = true
		r.best_score = score
		r.best_score_loadout = loadout.duplicate(true)
	var rank := String(run.get("rank", "")).to_upper()
	if RANKS.find(rank) > RANKS.find(String(r.get("rank", ""))):
		r.rank = rank

	var placed := place_time(_list(r.get("top_times")), time)
	r.top_times = placed.times
	result.top_times = (placed.times as Array).duplicate()
	result.top_index = placed.index

	var cap := int(LevelCatalog.DIFFICULTY[difficulty].star_cap)
	r.stars = maxi(int(r.get("stars", 0)), clampi(int(run.get("stars", 0)), 0, cap))

	var badges := _dict(r.get("badges"))
	r.badges = badges
	var earned := _dict(run.get("badges")).duplicate()
	earned.brutal = difficulty == "brutal"
	earned.extreme = difficulty == LevelCatalog.EXTREME
	for b: String in BADGES:
		if bool(earned.get(b, false)) and not bool(badges.get(b, false)):
			badges[b] = true
			result.badges_gained.append(b)

	# Coins: new coin ids, then star tiers reached for the first time on this level.
	var found := _list(_dict(data.coins_found).get(level_id))
	var gained := 0
	for c: Variant in _list(run.get("coins")):
		var coin_id := String(c)
		if coin_id != "" and not found.has(coin_id):
			found.append(coin_id)
			gained += COIN_VALUE
	data.coins_found[level_id] = found
	var stars_after := stars(level_id)
	for tier in range(stars_before, stars_after):
		gained += int(STAR_TIER_COINS[tier])
	if world == 1 and opened_before == 2 and levels_finished(1) == 3:
		gained += NIGHT_SHIFT_BONUS
		result.shift_bonus = NIGHT_SHIFT_BONUS
	data.coins = int(data.coins) + gained
	result.coins_gained = gained
	result.stars_gained = stars_after - stars_before

	if world > 0 and world < WORLDS and opened_before < WORLD_OPENS_AT and levels_finished(world) >= WORLD_OPENS_AT:
		result.world_opened = world + 1
	if track_unlock and road_rage_clear(world):
		result.after_hours = world
		result.extreme_opened = not _other_world_cleared(world)
	_save_finish(run, result)
	return result

func _save_finish(run: Dictionary, result: Dictionary) -> void:
	result.titles = Career.finish(self, run)
	save()
	changed.emit()
	if not result.titles.is_empty():
		career_news.emit(result.titles)

## A time put in its place among the five best: {times (fastest first, at
## most TOP_TIMES), index (where `time` went, -1 when it is not among them)}.
## A time equal to one already there goes after it (the older run keeps its place).
static func place_time(top: Array, time: float) -> Dictionary:
	var times: Array = []
	for t: Variant in top:
		if _is_number(t) and float(t) > 0.0:
			times.append(float(t))
	times.sort()
	var at := times.bsearch(time, false)
	times.insert(at, time)
	return {"times": times.slice(0, TOP_TIMES), "index": at if at < TOP_TIMES else -1}

## Counts an attempt that ended without a finish (see the note at the top).
func record_attempt(level_id: String, difficulty: String, died: bool, splits: Array = []) -> void:
	if level_id == "" or not LevelCatalog.DIFFICULTIES.has(difficulty):
		return
	var r := _record(level_id, difficulty, true)
	r.attempts = int(r.get("attempts", 0)) + 1
	r.best_splits = best_splits(r, splits)
	if died:
		r.deaths = int(r.get("deaths", 0)) + 1
	changed.emit()

# ---- coins --------------------------------------------------------------------

func coins() -> int:
	return int(data.coins)

## The coin ids of a level that have been paid for (on any difficulty).
func coins_found(level_id: String) -> Array[String]:
	var out: Array[String] = []
	for c: Variant in _list(_dict(data.coins_found).get(level_id)):
		out.append(String(c))
	return out

## Takes coins for a purchase. Refuses (false) an amount below 0 or above the balance.
func spend(amount: int) -> bool:
	if amount < 0 or amount > coins():
		return false
	if amount > 0:
		data.coins = coins() - amount
		changed.emit()
	return true

# ---- worlds -------------------------------------------------------------------

func world_open(world: int) -> bool:
	if world == 1:
		return true
	if world < 1 or world > WORLDS:
		return false
	return levels_finished(world - 1) >= WORLD_OPENS_AT

## Derive unlocks from the eight actual campaign records, including old saves.
## No synthetic id, repeat clear, or bonus track substitutes for a missing level.
func road_rage_clear(world: int) -> bool:
	if world < 1 or world > WORLDS or data.levels.size() < LevelCatalog.AFTER_HOURS - 1:
		return false
	if levels == null:
		levels = LevelList.new()
	var cleared := {}
	for e in levels.all():
		if e.world == world and e.index < LevelCatalog.AFTER_HOURS:
			if not _record(e.id, "brutal", false).get("finished", false):
				return false
			cleared[e.index] = true
	return cleared.size() == LevelCatalog.AFTER_HOURS - 1

func _other_world_cleared(except_world: int) -> bool:
	for world in range(1, WORLDS + 1):
		if world != except_world and road_rage_clear(world):
			return true
	return false

func extreme_open() -> bool:
	return _other_world_cleared(0)

## Only the campaign counts towards unlocking the next world.
func levels_finished(world: int) -> int:
	var n := 0
	for level_id: String in _dict(data.levels):
		var entry := _dict(data.levels[level_id])
		if int(entry.get("world", 0)) != world or int(entry.get("index", 0)) == LevelCatalog.AFTER_HOURS:
			continue
		for difficulty: String in LevelCatalog.DIFFICULTIES:
			if bool(_record(level_id, difficulty, false).get("finished", false)):
				n += 1
				break
	return n

# ---- items and loadout --------------------------------------------------------

## Item ids owned, in the order they were got.
func owned() -> Array[String]:
	var out: Array[String] = []
	for item: Variant in _list(data.owned):
		out.append(String(item))
	return out

## {ability, tool}: the equipped movement ability and tool.
func loadout() -> Dictionary:
	var l := _dict(data.loadout)
	return {"ability": String(l.get("ability", "")), "tool": String(l.get("tool", ""))}

## Equips an ability and a tool. Refuses (false) an item that is not owned.
func set_loadout(ability: String, tool: String) -> bool:
	var have := owned()
	if not have.has(ability) or not have.has(tool):
		return false
	data.loadout = {"ability": ability, "tool": tool}
	changed.emit()
	return true

## Adds an item to the owned ones. False when it was already owned.
func grant(item_id: String) -> bool:
	if item_id == "" or owned().has(item_id):
		return false
	(data.owned as Array).append(item_id)
	changed.emit()
	return true

# ---- ghosts -------------------------------------------------------------------

## The best-time run of a level on a difficulty, as {time, hz, samples
## [[x, y, z, yaw]]}, or {} when there is none.
func ghost(level_id: String, difficulty: String) -> Dictionary:
	var file := ghost_path(level_id, difficulty)
	if not FileAccess.file_exists(file):
		return {}
	var parsed: Variant = _parse(FileAccess.get_file_as_string(file))
	if typeof(parsed) != TYPE_DICTIONARY or typeof((parsed as Dictionary).get("samples")) != TYPE_ARRAY:
		return {}
	return {"time": float(parsed.get("time", 0.0)), "hz": int(parsed.get("hz", GHOST_HZ)), "samples": parsed.samples}

## The folder beside the save file that holds the ghosts.
func ghost_folder() -> String:
	return path.get_basename() + "_ghosts"

func ghost_path(level_id: String, difficulty: String) -> String:
	return "%s/%s.%s.json" % [ghost_folder(), _safe_name(level_id), _safe_name(difficulty)]

# ---- internals ----------------------------------------------------------------

## Puts every known key in place with its default; keeps the rest as it is.
func _fill_defaults() -> void:
	if not _is_number(data.get("format")) or float(data.format) < FORMAT:
		data.format = FORMAT
	if not _is_number(data.get("coins")) or float(data.coins) < 0.0:
		data.coins = 0
	for key: String in ["levels", "coins_found", "secrets", "challenge_records", "career", "titles"]:
		if typeof(data.get(key)) != TYPE_DICTIONARY:
			data[key] = {}
	if typeof(data.get("owned")) != TYPE_ARRAY:
		data.owned = []
	for item: String in START_ITEMS:
		if not (data.owned as Array).has(item):
			(data.owned as Array).append(item)
	if typeof(data.get("loadout")) != TYPE_DICTIONARY:
		data.loadout = START_LOADOUT.duplicate()

## Every finished record lists its best time among its five best times. A
## record kept only the best time (a save written by hand or by a tool, or
## one whose list was lost) gets its list seeded with that time, so the
## level select and the results show it; a list that misses the best time
## (cut, or edited) gets it put in its place. Nothing else changes.
func _seed_top_times() -> void:
	for level_id: String in data.levels:
		var entry := _dict(data.levels[level_id])
		var diffs := _dict(entry.get("difficulties"))
		for difficulty: String in diffs:
			var r := _dict(diffs[difficulty])
			var best: Variant = r.get("best_time")
			if not bool(r.get("finished", false)) or not _is_number(best) or float(best) <= 0.0:
				continue
			var times: Array = []
			for t: Variant in _list(r.get("top_times")):
				if _is_number(t) and float(t) > 0.0:
					times.append(float(t))
			if times.has(float(best)):
				continue
			# The best time is the fastest: anything listed faster than it cannot be right.
			r.top_times = place_time(times.filter(func(t: float) -> bool: return t > float(best)), float(best)).times

## The saved entry of a level: {world, index, difficulties {name: record}}.
func _level_entry(level_id: String, create: bool) -> Dictionary:
	var entry: Variant = data.levels.get(level_id)
	if typeof(entry) != TYPE_DICTIONARY:
		if not create:
			return {}
		entry = {"world": 0, "index": 0, "difficulties": {}}
		data.levels[level_id] = entry
	if typeof(entry.get("difficulties")) != TYPE_DICTIONARY:
		if not create:
			return {}
		entry.difficulties = {}
	return entry

## The saved record of a level on a difficulty; {} (not stored) unless `create`.
func _record(level_id: String, difficulty: String, create: bool) -> Dictionary:
	var entry := _level_entry(level_id, create)
	if entry.is_empty():
		return {}
	var r: Variant = entry.difficulties.get(difficulty)
	if typeof(r) != TYPE_DICTIONARY:
		if not create:
			return {}
		r = {}
		entry.difficulties[difficulty] = r
	return r

## Writes the best run's ghost, or removes the old one when the new best run
## brought none (a ghost always shows the best time).
func _store_ghost(level_id: String, difficulty: String, time: float, ghost_data: Variant) -> void:
	var file := ghost_path(level_id, difficulty)
	var samples: Variant = null
	var hz := GHOST_HZ
	if typeof(ghost_data) == TYPE_DICTIONARY:
		samples = (ghost_data as Dictionary).get("samples")
		hz = int((ghost_data as Dictionary).get("hz", GHOST_HZ))
	elif typeof(ghost_data) == TYPE_ARRAY:
		samples = ghost_data
	if typeof(samples) != TYPE_ARRAY or (samples as Array).is_empty():
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
		return
	DirAccess.make_dir_recursive_absolute(ghost_folder())
	_write_atomic(file, JSON.stringify({"time": time, "hz": hz, "samples": samples}, "", true, true))

static func _write_atomic(file: String, text: String) -> Error:
	var temporary := file + ".tmp"
	var f := FileAccess.open(temporary, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.close()
	return DirAccess.rename_absolute(temporary, file)

## "<base>.damaged.json", or "<base>.damaged-2.json" and up when that is taken.
static func _free_name(base: String, extension: String) -> String:
	var name := base + extension
	var n := 2
	while FileAccess.file_exists(name):
		name = "%s-%d%s" % [base, n, extension]
		n += 1
	return name

static func _safe_name(text: String) -> String:
	var out := ""
	for c in text.to_lower():
		var fine := (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "-" or c == "_"
		out += c if fine else "_"
	return out

## The JSON value of a text, or null when it is not JSON (without printing an error).
static func _parse(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null

static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT

static func _dict(value: Variant) -> Dictionary:
	return value if typeof(value) == TYPE_DICTIONARY else {}

static func _list(value: Variant) -> Array:
	return value if typeof(value) == TYPE_ARRAY else []
