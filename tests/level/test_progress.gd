## Saved progress and the level list: best time and best score kept apart,
## stars once per level, coins paid once, worlds opening, ghosts, the save
## file surviving damage, and the list of level scripts.
extends "res://tests/level/check.gd"

const FIXTURES := "res://tests/level/fixtures/level_list"

var save_path := "user://progress-test-%d.json" % OS.get_process_id()
var scratch := "user://level-list-test-%d" % OS.get_process_id()

func _init() -> void:
	_clean()
	never_played()
	results_and_coins()
	stars_on_easy()
	worlds()
	top_times_and_next_star()
	ghosts()
	save_file()
	damaged_file()
	best_time_only()
	unknown_keys()
	items_and_coins()
	level_list()
	_clean()
	done()

func run(level_id: String, difficulty: String, time: float, score: int, stars: int, more := {}) -> Dictionary:
	var r := {"level": level_id, "world": 1, "index": 1, "difficulty": difficulty,
		"loadout": {"ability": "air_dash", "tool": "slow_motion"}, "time": time, "score": score, "stars": stars,
		"rank": "B", "deaths": 0, "coins": [], "coins_in_level": 3, "badges": {"coins": false, "no_deaths": false, "dare": false},
		"splits": [], "ghost": {}, "seed": 7, "build": "test"}
	r.merge(more, true)
	return r

func never_played() -> void:
	var p := Progress.open(save_path)
	var l := p.level("w1-01", "standard")
	ok(l.keys().size() == 13 and l.best_splits.is_empty() and not l.finished and l.attempts == 0 and l.deaths == 0 and l.best_time == 0.0, "a never-played level has every key, all zero")
	ok(l.stars == 0 and l.best_score == 0 and l.rank == "" and l.splits.is_empty() and l.top_times.is_empty(), "no stars, score, rank, splits or times")
	ok(l.badges == {"coins": false, "no_deaths": false, "dare": false, "brutal": false, "extreme": false}, "no badges")
	ok(l.best_time_loadout == {} and l.best_score_loadout == {}, "no loadouts")
	ok(p.stars("w1-01") == 0 and p.coins() == 0 and p.coins_found("w1-01").is_empty(), "no stars or coins")
	ok(p.next_star("w1-01", "standard") == {"stars": 1, "seconds": 0.0}, "finishing is the next star of an unplayed level")
	ok(p.ghost("w1-01", "standard") == {}, "no ghost")
	ok(p.owned() == ["air_dash", "slow_motion"] and p.loadout() == {"ability": "air_dash", "tool": "slow_motion"}, "Air Dash and Slow Motion are owned and equipped from the start")
	ok(p.world_open(1) and not p.world_open(2) and not p.world_open(0) and not p.world_open(6), "only world 1 is open")
	ok(not FileAccess.file_exists(save_path), "opening does not write a file")

func results_and_coins() -> void:
	var p := Progress.open(save_path)
	var signals := [0]
	p.changed.connect(func() -> void: signals[0] += 1)

	p.record_attempt("w1-01", "standard", true)
	p.record_attempt("w1-01", "standard", false)
	ok(p.level("w1-01", "standard").attempts == 2 and p.level("w1-01", "standard").deaths == 1, "attempts and deaths without a finish are counted")

	var first := p.record_run(run("w1-01", "standard", 50.0, 3000, 1, {"coins": ["c1"], "deaths": 2,
		"badges": {"coins": false, "no_deaths": true, "dare": false},
		"splits": [{"checkpoint": "mid", "t": 22.5}]}))
	ok(first.new_best_time and first.new_best_score, "a first finish is a best time and a best score")
	ok(first.stars_gained == 1 and first.coins_gained == 25 + 50, "a first finish: one star, one coin (25) and the first star tier (50)")
	ok(first.badges_gained == ["no_deaths"] and first.world_opened == 0, "a badge is gained; no world opens")
	var l := p.level("w1-01", "standard")
	ok(l.finished and l.attempts == 3 and l.deaths == 3 and l.best_time == 50.0 and l.best_score == 3000, "the finish is counted with its deaths")
	ok(l.splits == [{"checkpoint": "mid", "t": 22.5}] and l.rank == "B", "splits and rank are kept")

	var slower := p.record_run(run("w1-01", "standard", 55.0, 4000, 1, {"loadout": {"ability": "air_dash", "tool": "stomp"}, "rank": "C"}))
	ok(not slower.new_best_time and slower.new_best_score, "a slower run with more points is a best score only")
	l = p.level("w1-01", "standard")
	ok(l.best_time == 50.0 and l.best_score == 4000 and l.rank == "B", "best time stays; best score moves; the better rank stays")
	ok(l.best_time_loadout.tool == "slow_motion" and l.best_score_loadout.tool == "stomp", "each best keeps the loadout it was set with")
	ok(l.splits == [{"checkpoint": "mid", "t": 22.5}], "splits stay with the best time")
	ok(slower.coins_gained == 0 and slower.stars_gained == 0 and slower.badges_gained.is_empty(), "the same result again pays nothing")

	var faster := p.record_run(run("w1-01", "standard", 42.0, 1000, 2, {"rank": "S", "coins": ["c1", "c2", "c2"],
		"splits": [{"checkpoint": "mid", "t": 19.0}]}))
	ok(faster.new_best_time and not faster.new_best_score, "a faster run with fewer points is a best time only")
	l = p.level("w1-01", "standard")
	ok(l.best_time == 42.0 and l.best_score == 4000 and l.rank == "S" and l.splits[0].t == 19.0, "time, splits and rank move; score stays")
	ok(faster.stars_gained == 1 and faster.coins_gained == 25 + 100, "the second star pays 100 and the new coin c2 pays 25 once, c1 nothing")
	ok(p.coins_found("w1-01") == ["c1", "c2"], "found coins are remembered")

	var other := p.record_run(run("w1-01", "brutal", 60.0, 500, 2, {"coins": ["c1", "c2", "c3"]}))
	ok(other.coins_gained == 25 and other.stars_gained == 0, "on another difficulty only the new coin pays; two stars were already paid")
	ok(other.badges_gained == ["brutal"] and p.level("w1-01", "brutal").badges.brutal, "a Brutal finish sets the brutal badge")
	ok(not p.level("w1-01", "standard").badges.brutal, "the brutal badge is only on Brutal")
	var again := p.record_run(run("w1-01", "brutal", 61.0, 500, 2, {"coins": ["c1", "c2", "c3"]}))
	ok(again.coins_gained == 0, "replaying the same coins and stars pays nothing")
	ok(p.coins() == 75 + 125 + 25 and p.stars("w1-01") == 2, "balance is the sum of what was paid; stars are the best over difficulties")
	ok(signals[0] == 7, "changed is emitted for each attempt and run (%d)" % signals[0])

	var refused := p.record_run({"level": "w1-01", "difficulty": "hard", "time": 10.0})
	ok(refused.has("refused") and p.coins() == 225, "a run with an unknown difficulty is refused")

func stars_on_easy() -> void:
	var p := Progress.open(save_path)
	var before := p.coins()
	var easy := p.record_run(run("w1-02", "easy", 30.0, 100, 3))
	ok(p.level("w1-02", "easy").stars == 2 and easy.stars_gained == 2, "Easy gives at most two stars")
	ok(easy.coins_gained == 50 + 100, "two star tiers pay 50 and 100")
	ok(p.next_star("w1-02", "easy") == {}, "no next star at Easy's cap")
	var standard := p.record_run(run("w1-02", "standard", 31.0, 100, 3))
	ok(standard.stars_gained == 1 and standard.coins_gained == 200 and p.stars("w1-02") == 3, "the third star on Standard pays 200")
	ok(p.next_star("w1-02", "standard") == {}, "no next star at three stars")
	var stars_only := p.record_run(run("w1-02", "brutal", 29.0, 100, 7))
	ok(stars_only.coins_gained == 0 and p.level("w1-02", "brutal").stars == 3, "star tiers pay once over all difficulties; stars clamp to 3")
	ok(p.coins() == before + 350, "the three tiers paid 350 in all")

func worlds() -> void:
	var p := Progress.open(save_path)
	# w1-01 and w1-02 are finished already.
	for i in range(3, 6):
		ok(p.record_run(run("w1-%02d" % i, "easy" if i % 2 == 1 else "standard", 70.0, 0, 1)).world_opened == 0, "level %d of world 1 opens nothing" % i)
	ok(p.record_run(run("w1-05", "brutal", 70.0, 0, 1)).world_opened == 0, "a level finished again does not count twice")
	ok(p.levels_finished(1) == 5 and not p.world_open(2), "5 of 8 finished: world 2 stays shut")
	var sixth := p.record_run(run("w1-06", "easy", 70.0, 0, 1))
	ok(sixth.world_opened == 2 and p.world_open(2) and not p.world_open(3), "the sixth level opens world 2 (finished on Easy)")
	ok(p.record_run(run("w1-07", "standard", 70.0, 0, 1)).world_opened == 0, "the seventh opens nothing new")
	p.record_run(run("w2-01", "standard", 70.0, 0, 1, {"world": 2}))
	ok(p.levels_finished(2) == 1 and p.levels_finished(1) == 7, "levels are counted per world")

func top_times_and_next_star() -> void:
	var p := Progress.open(save_path)
	p.levels = LevelList.new(FIXTURES)
	for t: float in [60.0, 58.0, 61.0, 57.0, 59.0, 57.0, 62.0]:
		p.record_run(run("w1-top", "standard", t, 0, 1))
	ok(p.level("w1-top", "standard").top_times == [57.0, 57.0, 58.0, 59.0, 60.0], "the five best times, fastest first")
	ok(p.level("w1-top", "standard").attempts == 7, "each finish is an attempt")
	var placed := p.record_run(run("w1-top", "standard", 57.0, 0, 1))
	ok(placed.top_times == [57.0, 57.0, 57.0, 58.0, 59.0] and placed.top_index == 2, "a run among the five says where it went (after equal older times): %s at %d" % [placed.top_times, placed.top_index])
	var slow := p.record_run(run("w1-top", "standard", 70.0, 0, 1))
	ok(slow.top_index == -1 and slow.top_times == [57.0, 57.0, 57.0, 58.0, 59.0], "a run slower than all five is not among them (-1)")
	ok(p.record_run(run("w1-top", "easy", 80.0, 0, 1)).top_index == 0, "times are per difficulty: a first finish is first")
	ok(Progress.place_time([], 50.0) == {"times": [50.0], "index": 0} and Progress.place_time([40.0, 41.0, 42.0, 43.0, 44.0], 39.0).times == [39.0, 40.0, 41.0, 42.0, 43.0], "place_time on an empty list and in front of a full one")

	# fx-w1-first: three stars at 30 s, two at 45 s.
	p.record_run(run("fx-w1-first", "standard", 50.0, 0, 1))
	ok(p.next_star("fx-w1-first", "standard") == {"stars": 2, "seconds": 5.0}, "one star: 5 s from par")
	p.record_run(run("fx-w1-first", "standard", 44.5, 0, 2))
	ok(p.next_star("fx-w1-first", "standard") == {"stars": 3, "seconds": 14.5}, "two stars: 14.5 s from three")
	p.record_run(run("fx-w1-first", "easy", 44.0, 0, 2))
	ok(p.next_star("fx-w1-first", "easy") == {}, "Easy at two stars has no next star")
	ok(p.next_star("w1-top", "standard") == {}, "a level the list does not know has no next star")

func ghosts() -> void:
	var p := Progress.open(save_path)
	var g1 := {"hz": 10, "samples": [[0.0, 1.0, 2.0, 0.5], [0.1, 1.0, 3.0, 0.5]]}
	p.record_run(run("w1-ghost", "standard", 40.0, 0, 1, {"ghost": g1}))
	var g := p.ghost("w1-ghost", "standard")
	ok(g.time == 40.0 and g.hz == 10 and g.samples == g1.samples, "the best run's ghost is stored")
	ok(FileAccess.file_exists(p.ghost_path("w1-ghost", "standard")) and p.ghost_path("w1-ghost", "standard").begins_with(p.ghost_folder() + "/"), "one file per level and difficulty in the ghost folder")
	p.record_run(run("w1-ghost", "standard", 41.0, 0, 1, {"ghost": {"hz": 10, "samples": [[9.0, 9.0, 9.0, 9.0]]}}))
	ok(p.ghost("w1-ghost", "standard").time == 40.0, "a slower run does not replace the ghost")
	p.record_run(run("w1-ghost", "standard", 39.0, 0, 1, {"ghost": [[5.0, 5.0, 5.0, 5.0]]}))
	g = p.ghost("w1-ghost", "standard")
	ok(g.time == 39.0 and g.hz == 10 and g.samples == [[5.0, 5.0, 5.0, 5.0]], "a faster run replaces it (a bare list of samples is 10 Hz)")
	ok(p.ghost("w1-ghost", "easy") == {}, "ghosts are per difficulty")
	p.record_run(run("w1-ghost", "standard", 38.0, 0, 1))
	ok(p.ghost("w1-ghost", "standard") == {}, "a new best without a ghost removes the old one: a ghost is always the best run")

func save_file() -> void:
	var p := Progress.open(save_path)
	var coins := p.coins()
	var level := p.level("w1-01", "standard")
	ok(coins > 0 and level.finished, "record_run saved: a fresh open sees the results")
	ok(not FileAccess.file_exists(save_path + ".tmp"), "no temporary file is left after a save")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	ok(typeof(parsed) == TYPE_DICTIONARY and int(parsed.format) == Progress.FORMAT, "the file is plain JSON with a format number")
	p.record_attempt("w1-01", "standard", true)
	ok(Progress.open(save_path).level("w1-01", "standard").attempts == level.attempts, "an attempt alone is not written until save()")
	ok(p.save() == OK and Progress.open(save_path).level("w1-01", "standard").attempts == level.attempts + 1, "save() writes it")
	var reopened := Progress.open(save_path)
	ok(reopened.level("w1-01", "standard").best_time_loadout == level.best_time_loadout and reopened.level("w1-02", "easy").stars == 2, "loadouts and stars read back")

func damaged_file() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	f.store_string("{\"format\": 1, \"coins\": 12")
	f.close()
	var p := Progress.open(save_path)
	ok(p.coins() == 0 and not p.level("w1-01", "standard").finished, "a damaged file opens as an empty save")
	ok(p.damaged_copy != "" and FileAccess.get_file_as_string(p.damaged_copy) == "{\"format\": 1, \"coins\": 12", "the damaged file is kept under another name: %s" % p.damaged_copy)
	ok(not FileAccess.file_exists(save_path), "the damaged file is moved out of the way")
	f = FileAccess.open(save_path, FileAccess.WRITE)
	f.store_string("[1, 2, 3]")
	f.close()
	var second := Progress.open(save_path)
	ok(second.damaged_copy != p.damaged_copy and FileAccess.file_exists(p.damaged_copy) and FileAccess.file_exists(second.damaged_copy), "a second damaged file does not overwrite the first copy")
	f = FileAccess.open(save_path, FileAccess.WRITE)
	f.store_string("{\"coins\": 5}")
	f.close()
	ok(Progress.open(save_path).damaged_copy != "", "a file without a format number counts as damaged")

## A save whose records have the best time and not the five best (written
## before the list, by hand or by a tool) opens with the list seeded; a list
## that misses the best time gets it in its place; a record not finished
## gets none; the format number stays.
func best_time_only() -> void:
	var old := {"format": 1, "coins": 75, "levels": {
		"w1-01": {"world": 1, "index": 1, "difficulties": {
			"standard": {"finished": true, "attempts": 4, "best_time": 61.5, "best_score": 2000, "stars": 1},
			"easy": {"finished": true, "best_time": 48.25, "top_times": [49.0, 50.5]},
			"brutal": {"finished": false, "attempts": 2}}},
		"w1-02": {"world": 1, "index": 2, "difficulties": {
			"standard": {"finished": true, "best_time": 70.0, "top_times": [70.0, 71.0]}}}}}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	var p := Progress.open(save_path)
	ok(p.damaged_copy == "" and p.coins() == 75 and p.level("w1-01", "standard").best_time == 61.5, "a save with best times only opens")
	ok(p.level("w1-01", "standard").top_times == [61.5], "its best time seeds the five best: %s" % [p.level("w1-01", "standard").top_times])
	ok(p.level("w1-01", "easy").top_times == [48.25, 49.0, 50.5], "a list without the best time gets it in its place: %s" % [p.level("w1-01", "easy").top_times])
	ok(p.level("w1-01", "brutal").top_times.is_empty() and p.level("w1-02", "standard").top_times == [70.0, 71.0], "an unfinished record gets none; a list that has it is left alone")
	var r := p.record_run(run("w1-01", "standard", 60.0, 0, 1))
	ok(r.top_times == [60.0, 61.5] and r.top_index == 0 and r.new_best_time, "the next finish goes on from the seeded list")
	var back: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	ok(int(back.format) == Progress.FORMAT and back.levels["w1-01"].difficulties.standard.top_times == [60.0, 61.5], "written back with the list, the same format")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

func unknown_keys() -> void:
	var newer := {"format": 2, "coins": 40, "streak": {"days": 3}, "levels": {"w1-01": {"world": 1, "index": 1,
		"difficulties": {"standard": {"finished": true, "best_time": 33.0, "stars": 2, "medal": "gold"}}}}}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(newer))
	f.close()
	var p := Progress.open(save_path)
	ok(p.damaged_copy == "" and p.coins() == 40 and p.level("w1-01", "standard").best_time == 33.0, "a newer file is read")
	ok(p.spend(10) and p.save() == OK, "spend and save")
	var back: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	ok(back.streak == {"days": 3.0} and back.levels["w1-01"].difficulties.standard.medal == "gold", "unknown keys are written back")
	ok(int(back.format) == 2 and int(back.coins) == 30, "the newer format number is kept")

func items_and_coins() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	var p := Progress.open(save_path)
	ok(not p.set_loadout("jet_burst", "slow_motion"), "an item not owned cannot be equipped")
	ok(p.grant("jet_burst") and not p.grant("jet_burst"), "grant adds an item once")
	ok(p.set_loadout("jet_burst", "slow_motion") and p.loadout() == {"ability": "jet_burst", "tool": "slow_motion"}, "an owned item is equipped")
	p.record_run(run("w1-01", "standard", 50.0, 0, 1))
	ok(p.coins() == 50, "one star tier paid")
	ok(not p.spend(51) and p.coins() == 50, "spend refuses an overdraft")
	ok(not p.spend(-5) and p.coins() == 50, "spend refuses a negative amount")
	ok(p.spend(50) and p.coins() == 0, "spend takes the whole balance")
	p.save()
	var back := Progress.open(save_path)
	ok(back.owned() == ["air_dash", "slow_motion", "jet_burst"] and back.loadout().ability == "jet_burst" and back.coins() == 0, "items, loadout and balance read back")

func level_list() -> void:
	var list := LevelList.new(FIXTURES)
	var all := list.all()
	var ids: Array = all.map(func(e: Dictionary) -> String: return e.id)
	ok(ids == ["fx-w1-first", "fx-w1-second", "fx-w2-first", "02_broken"], "sorted by world then index, not by file name: %s" % [ids])
	var first := list.find("fx-w1-first")
	ok(first.name == "First" and first.world == 1 and first.index == 1 and first.idea == "The first one", "name, world, index and idea")
	ok(first.path == FIXTURES + "/w1/b_first.gd" and first.stars == {"fast": 30.0, "par": 45.0, "one_star": 70.0}, "path and star times")
	ok(first.coins == 1 and list.find("fx-w1-second").coins == 3, "coin counts")
	ok(first.dare == {"id": "no-double-jump", "text": "Finish without a double jump"} and list.find("fx-w1-second").dare == {}, "the dare, or {} for none")
	ok(first.ranks == {"c": 1000.0, "b": 2000.0, "a": 3000.0, "s": 4000.0} and list.find("fx-w1-second").ranks == {"c": 0.0, "b": 0.0, "a": 0.0, "s": 0.0}, "score rank thresholds, all 0 until set")
	ok(not first.has("problems") and not list.find("fx-w2-first").has("problems"), "sound levels carry no problems")
	var broken := list.find("02_broken")
	ok(broken.world == 2 and broken.index == 2 and broken.has("problems"), "a broken script is listed under its folder's world")
	has_text(broken.get("problems", []), "needs func define", "and says what is wrong")
	ok(list.find("fx-ignored").is_empty() and list.find("nothing").is_empty(), "scripts outside w<n> folders and unknown ids are not found")
	var def := list.load("fx-w1-second")
	ok(def != null and def.id() == "fx-w1-second" and def.data.world == 1.0, "load() builds the LevelDef")
	ok(list.load("02_broken") == null and list.load("nothing") == null, "load() gives null for a broken or unknown level")

	# The list is kept per folder until refresh().
	DirAccess.make_dir_recursive_absolute(scratch + "/w3")
	_write_level(scratch + "/w3/01_one.gd", "fx-w3-one", 1)
	var cached := LevelList.new(scratch)
	ok(cached.all().size() == 1, "a new folder is read")
	_write_level(scratch + "/w3/02_two.gd", "fx-w3-two", 2)
	ok(LevelList.new(scratch).all().size() == 1, "another LevelList on the same folder shares the kept list")
	cached.refresh()
	ok(LevelList.new(scratch).all().size() == 2 and cached.find("fx-w3-two").index == 2, "refresh() reads the folder again")
	var copy := cached.all()
	copy[0].name = "changed"
	ok(cached.all()[0].name == "One", "callers get a copy of the list")

func _write_level(file: String, id: String, index: int) -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string("""extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("%s", "%s").world(3, %d)
	b.road().straight(1000)
	b.stars(40.0, 50.0, 80.0).finish(900)
	b.section("a").at(100)
	b.start_vehicle("van", 1, 20.0)
""" % [id, "One" if index == 1 else "Two", index])
	f.close()

## Removes everything this test wrote under user://.
func _clean() -> void:
	var p := Progress.new()
	p.path = save_path
	for dir: String in [p.ghost_folder(), scratch + "/w3", scratch]:
		var abs_dir := ProjectSettings.globalize_path(dir)
		if not DirAccess.dir_exists_absolute(abs_dir):
			continue
		for file: String in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir + "/" + file)
		DirAccess.remove_absolute(abs_dir)
	var base := save_path.get_basename()
	for file: String in DirAccess.get_files_at(ProjectSettings.globalize_path("user://")):
		var full := "user://" + file
		if full == save_path or full.begins_with(base + "."):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(full))
