## Shared by the World 2 level tests: one suite line per level
## (tests/level/w2/test_<nn>_<name>.gd) proves that level alone, so no line
## grows with the number of levels. `prove(path, crossing)` checks what the card asks of
## every level: it loads, it passes every hard rule on all four difficulties, and the bot finishes it in the real game (main.tscn, scenery on,
## input actions only) on Standard under the two-star time. Checkpoints named
## in `easy_checkpoints` are restarted from on Easy and must be finished too.
##
## A World 2 level is proven on the movement preset the game runs with
## (Tuning.DEFAULT), the one a person plays, not on the "first" preset the
## other level tests are pinned to: prove() pins it, also for the tools a
## test starts as commands (TA_PRESET). A focused mechanic test that does not
## call prove() keeps check.gd's "first" numbers.
##
## A run also reports its longest RIDE: the longest stretch the runner stood
## still on one roof (on the ground, under RIDE_SPEED relative to it) outside
## a marked wait zone, and where it began. A level whose fast line reaches the
## front of the traffic shows up here as a long ride on an empty road: two
## World 2 levels were sent back for exactly that. prove() prints it for
## every run and fails a Standard run that rides longer than `max_ride`
## seconds (MAX_RIDE unless the level's test passes its own; a level with a
## long ride that is its idea marks it with b.wait_zone or passes a larger
## number and says why; 0 = report only). The opening levels also cap
## total stationary time, since many short waits can spoil a whole route.
##
## Every bot run here is AUTOMATED and is judged on finishing, its time
## against the two-star time and its restarts, never on exact ticks or on a
## wall clock. TA_BOT_SEEDS=1,2,3 plays more seeds; TA_BOT_LOGS=<folder>
## writes each run's log there.
##
##   extends "res://tests/level/w2/level_proof.gd"
##   func _initialize() -> void:
##       await process_frame
##       await prove("res://levels/w2/01_dust_off.gd", "pilot")
##       done()
extends "res://tests/level/check.gd"

## The most checkpoint restarts a Standard run may use and still count.
const MAX_RESTARTS := 1
## Safety net per run in game seconds, counted in physics ticks.
const LIMIT_SECONDS := 150.0
## Standing "still" on a roof: slower than this relative to it, in m/s.
const RIDE_SPEED := 1.0
## On Standard a roof signals its departure after 4.5 seconds.
const MAX_RIDE := 4.5

func prove(path: String, crossing: String, easy_checkpoints: Array = [], max_ride := MAX_RIDE, max_total := 0.0) -> void:
	OS.set_environment("TA_PRESET", Tuning.DEFAULT)
	pinned_preset = Tuning.pin(Tuning.of(Tuning.DEFAULT))
	print("preset: %s" % pinned_preset.line())
	var def := LevelBuilder.from_script(path)
	var problems: Array = ["no level at %s" % path] if def == null else Array(LevelBuilder.problems(def))
	ok(problems.is_empty(), "%s loads: %s" % [path.get_file(), problems])
	if not problems.is_empty():
		return
	ok(LevelRules.hard(def), "Owner rules are enforced for the crossing on " + crossing)
	var report := LevelValidator.validate(def)
	if not bool(report.ok):
		print(LevelValidator.summary(report))
	ok(bool(report.ok), "%s (%s) passes every hard rule on all four difficulties" % [report.level, path.trim_prefix("res://")])
	var seeds: Array = [1]
	if OS.get_environment("TA_BOT_SEEDS") != "":
		seeds = Array(OS.get_environment("TA_BOT_SEEDS").split(",")).map(func(x: String) -> int: return int(x))
	for s: int in seeds:
		var r := await play(path, "standard", s)
		var par := float(r.get("par", 0.0))
		ok(bool(r.finished) and float(r.time) < par and int(r.restarts) <= MAX_RESTARTS and bool(r.get("automated", false)),
			"%s standard seed %d (AUTOMATED): finished %s in %.2f s (two-star time %.1f), deaths %d, restarts %d" \
			% [r.level, s, r.finished, float(r.time), par, int(r.deaths), int(r.restarts)])
		ok((r.pickups_used as Array).is_empty(), "%s standard seed %d: a finish without a pickup (%d stars; the bot uses none unless told to)" % [r.level, s, int(r.stars)])
		check_actions(r.log)
		var crossed := (r.log as Array).any(func(e: Dictionary) -> bool:
			return e.get("what") == "landed" and String(e.get("on", "")).begins_with(crossing + "#0/"))
		ok(crossed and int(r.transfers) >= 10, "Uses " + crossing + " and changes roofs at least ten times")
		if max_total > 0.0:
			ok(float(r.total_ride) <= max_total, "%s seed %d spends %.2f s stationary in total (limit %.1f s)" % [
					r.level, s, r.total_ride, max_total])
		if max_ride > 0.0:
			ok(float(r.ride) <= max_ride, "%s standard seed %d never rides one roof for more than %.1f s: longest %.1f s from %.0f m (at %.1f s)" \
				% [r.level, s, max_ride, float(r.ride), float(r.ride_from), float(r.ride_at)])
	for cp: String in easy_checkpoints:
		var r := await play(path, "easy", 1, cp)
		ok(bool(r.finished), "%s easy from %s (AUTOMATED): finished %s in %.2f s, deaths %d" % [r.level, cp, r.finished, float(r.time), int(r.deaths)])

## Extra decisions a level needs the runner to demonstrate on the same run.
func check_actions(_events: Array) -> void:
	pass

## A passive ride on the first van must hit the beam the runner jumps over.
func check_scanner(plan: LevelPlan, van: String, scanner: String) -> void:
	var ride := LevelRoutes.search(plan.live_trace(), van + "#0", 2.0, LevelRoutes.idle(0))
	ok(String(ride.end).contains("hit by laser " + scanner), "Stay on %s without jumping: %s" % [van, ride.end])

## Measure the first three gaps when a Flow 0 runner gets onto the
## departing vehicle. Measuring at take-off hides the wait to get there.
func check_opening(plan: LevelPlan, start: String, gates: Dictionary) -> void:
	var trace := plan.live_trace()
	var route := LevelRoutes.search(trace, start + "#0", 0.0, LevelRoutes.safe())
	ok(route.finished and route.transfers.size() >= 3, "The opening has a safe line")
	var arrival := 0.0
	for hop: Dictionary in route.transfers.slice(0, 3):
		var frame := trace.frame_at(arrival)
		var a: Dictionary = frame.by_id[hop.from]
		var b: Dictionary = frame.by_id[hop.to]
		var gap := float(b.s) - float(a.s) - 0.5 * (float(LevelCatalog.vehicle(a.kind).length) + float(LevelCatalog.vehicle(b.kind).length))
		ok(gap <= 26.0, "%s to %s starts within 26 m bumper to bumper (%.1f m)" % [a.flow, b.flow, gap])
		arrival = hop.t + hop.air
	var checked := 0
	for h: Dictionary in plan.hazards:
		if not gates.has(h.id):
			continue
		checked += 1
		var warning := -1.0
		var active := -1.0
		var crossed := false
		for frame: Dictionary in trace.frames:
			var state: String = frame.hazards[h.id]
			if state == "warn" and warning < 0.0:
				warning = frame.t
			if state == "active" and active < 0.0:
				active = frame.t
			var truck: Dictionary = frame.by_id.get(gates[h.id] + "#0", {})
			if not truck.is_empty() and truck.s >= h.at:
				crossed = state == "active" and warning >= 0 and active - warning >= 2.0 - LevelPlan.DT
				break
		ok(crossed, "%s warns for two seconds and is live when %s passes" % [h.id, gates[h.id]])
	ok(checked == gates.size(), "All expected gates are present")

## One automated run of the real game: `path` loaded as a menu would, with its
## scenery, optionally restarted at `checkpoint`, played by a LevelBot until
## it finishes, stops or LIMIT_SECONDS of game time pass. Returns the bot's
## result() plus "log" and "stopped".
func play(path: String, difficulty: String, seed_value: int, checkpoint := "", profile := LevelBot.FAST) -> Dictionary:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(path, difficulty)
	if game.look == null or game.look.built == null:
		ok(false, "%s is played without its scenery" % path.get_file())
	if checkpoint != "":
		var section := LevelBotRun.section_index(game, checkpoint)
		ok(section > 0, "%s has the checkpoint %s on %s" % [path.get_file(), checkpoint, difficulty])
		await LevelBotRun.place_at(self, game, section)
	var bot := LevelBotRun.make_bot(game, seed_value, profile)
	var limit := int(LIMIT_SECONDS * 120.0)
	var ticks := 0
	var ride := 0  # ticks of the stretch being ridden now, and the longest with where and when it began
	var ride_start := Vector2.ZERO
	var total := 0
	var longest := 0
	var longest_start := Vector2.ZERO
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		var p := game.player
		var waiting: bool = game.course != null and game.course.has_method("_in_wait_zone") and bool(game.course.call("_in_wait_zone"))
		if game.state == Game.State.RUNNING and p != null and p.on_ground and p.surface_speed < RIDE_SPEED and not waiting:
			if ride == 0:
				ride_start = Vector2(game.player_s, float(ticks) / 120.0)
			ride += 1
			total += 1
			if ride > longest:
				longest = ride
				longest_start = ride_start
		else:
			ride = 0
	var r := bot.result()
	r.log = bot.log
	r.stopped = bot.stopped
	r.total_ride = float(total) / 120.0
	r.ride = float(longest) / 120.0
	r.ride_from = longest_start.x
	r.ride_at = longest_start.y
	var brief := {}
	for k: String in ["finished", "time", "par", "deaths", "restarts", "transfers", "stopped", "total_ride", "ride", "ride_from", "ride_at"]:
		brief[k] = r.get(k)
	if not (r.get("first_death", {}) as Dictionary).is_empty():
		brief.first_death = r.first_death
	print("  run %s %s seed %d %s%s: %s" % [path.get_file(), difficulty, seed_value, profile,
		" from " + checkpoint if checkpoint != "" else "", JSON.stringify(brief)])
	var dir := OS.get_environment("TA_BOT_LOGS")
	if dir != "":
		var f := FileAccess.open("%s/%s-%s-%d-%s%s.jsonl" % [dir, path.get_file().get_basename(), difficulty, seed_value, profile,
			"-" + checkpoint if checkpoint != "" else ""], FileAccess.WRITE)
		if f != null:
			for e: Dictionary in bot.log:
				f.store_line(JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	return r
