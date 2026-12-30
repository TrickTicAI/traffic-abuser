## The pickups of Worlds 1 and 2 against the placing rule
## (the design notes, "Pickups in a level"), at the movement
## preset the game ships with:
##   - 1-1 has none; every other level of World 1 and every level of World 2
##     has some, each kind is placed several times, and each b.pickup line in
##     a level file has a comment above it saying which line it opens;
##   - every pickup is in reach of a runner on the plan on Easy, Standard and
##     Brutal: a roof carries a runner under it within reach, at a time a
##     runner between the three-star and the one-star pace is there
##     (LevelPickups, which the validator's rule 2 uses);
##   - none is needed: the route search finds the same safe line and the same
##     Flow 4 time with the level's pickups and without them.
## The bot taking and using one of each kind is tests/level/test_bot_pickups.gd;
## the bot's finishes on the level lines take none (it presses the pickup key
## only when told to play for pickups).
extends "res://tests/level/check.gd"

const WORLDS := ["res://levels/w1", "res://levels/w2"]
## Each kind at least this many times over the two worlds.
const EACH_KIND := 4
## The level the route search is compared on, with and without its pickups.
const NO_NEED_LEVEL := "res://levels/w1/05_toll.gd"

var shipped := _pin_shipped()

static func _pin_shipped() -> Tuning:
	OS.set_environment("TA_PRESET", Tuning.DEFAULT)
	return Tuning.pin(Tuning.of(Tuning.DEFAULT))

func _initialize() -> void:
	var paths: Array[String] = []
	for folder: String in WORLDS:
		for f in DirAccess.get_files_at(folder):
			if f.get_extension() == "gd":
				paths.append(folder.path_join(f))
	paths.sort()
	ok(paths.size() >= 16, "Worlds 1 and 2 have their 16 level scripts (%d)" % paths.size())
	var kinds := {}
	for path in paths:
		var def := LevelBuilder.from_script(path)
		var problems := LevelBuilder.problems(def)
		ok(problems.is_empty(), "%s loads: %s" % [path.get_file(), problems])
		if not problems.is_empty():
			continue
		var list: Array = def.data.pickups
		var first := int(def.data.index) == 1 and int(def.data.world) == 1
		if first:
			ok(list.is_empty(), "%s (the first level) has no pickup: it teaches the run" % def.id())
			continue
		ok(list.size() >= 2, "%s has pickups: %s" % [def.id(), list.map(func(p: Dictionary) -> String: return "%s %s" % [p.id, p.kind])])
		for p: Dictionary in list:
			kinds[String(p.kind)] = int(kinds.get(String(p.kind), 0)) + 1
		_comments(path)
		for diff: String in LevelValidator.DIFFICULTIES:
			var plan := LevelPlan.make(def, diff)
			var live := plan.live_trace()
			for p: Dictionary in list:
				var w := LevelPickups.window(plan, float(p.at))
				var c := LevelPickups.carrier(plan, live, p, w.x, w.y)
				ok(bool(c.ok), "%s %s: pickup %s (%s) is in reach%s" % [def.id(), diff, p.id, p.kind,
					" from %s at %.1f s, %.2f m above its top" % [c.id, float(c.t), float(c.rise)] if bool(c.ok) else ": %s" % [c]])
	for kind: String in LevelCatalog.PICKUPS:
		ok(int(kinds.get(kind, 0)) >= EACH_KIND, "%s is placed %d times in Worlds 1 and 2 (at least %d)" % [kind, int(kinds.get(kind, 0)), EACH_KIND])
	_never_needed()
	done()

## Each b.pickup line has a comment line right above it (the line it opens).
func _comments(path: String) -> void:
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for i in lines.size():
		if lines[i].strip_edges().begins_with("b.pickup("):
			ok(i > 0 and lines[i - 1].strip_edges().begins_with("#"), "%s line %d: the pickup says which line it opens" % [path.get_file(), i + 1])

## The route search is the same with the level's pickups and without them: the
## safe line and the three-star time never rest on one.
func _never_needed() -> void:
	var def := LevelBuilder.from_script(NO_NEED_LEVEL)
	var bare := LevelDef.from_json(def.to_json())
	bare.data.pickups = []
	ok(not (def.data.pickups as Array).is_empty() and (bare.data.pickups as Array).is_empty(), "%s with and without its pickups" % def.id())
	var with := LevelPlan.make(def, "standard")
	var without := LevelPlan.make(bare, "standard")
	var start := LevelRoutes.start_vehicle(with, 0)
	var a := LevelRoutes.search(with.live_trace(), start, 0.0, LevelRoutes.safe())
	var b := LevelRoutes.search(without.live_trace(), start, 0.0, LevelRoutes.safe())
	ok(bool(a.finished) and bool(b.finished) and is_equal_approx(float(a.finish_t), float(b.finish_t)) and a.transfers.size() == b.transfers.size(),
		"the safe line finishes the same without the pickups: %s s with them, %s s without" % [a.get("finish_t"), b.get("finish_t")])
	var fa := LevelRoutes.search(with.live_trace(), start, 0.0, LevelRoutes.fast(4))
	var fb := LevelRoutes.search(without.live_trace(), start, 0.0, LevelRoutes.fast(4))
	ok(bool(fa.finished) == bool(fb.finished) and is_equal_approx(float(fa.get("finish_t", -1.0)), float(fb.get("finish_t", -1.0))),
		"and so does the Flow 4 line: %s s with them, %s s without" % [fa.get("finish_t"), fb.get("finish_t")])
