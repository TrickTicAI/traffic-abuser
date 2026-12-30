## the level bot plays the roof drum fixture
## (fixtures/roof_drum.gd) in the real game at the movement preset the game
## ships with. A drum rides strapped on the roof of the tanker in lane 2 just
## ahead of the runner's convoy; fired, it rocks lit for the warning, then
## rolls across the tanker's roof and falls off. The bot reads the plan: the
## tanker's roof ends at the roll (LevelHold.ROOF_UNTIL, the roof's doom) and
## is given back once the drum is off. Judged like the level bot tests: one
## automated run of main.tscn, the level loaded as a menu would, the bot
## pressing only input actions, until it finishes, stops or LIMIT_SECONDS
## pass. Each run must finish, never die, never stall, and never stand on the
## tanker while the drum rolls over it. Variant "ride" (roof_drum_ride.gd)
## starts the bot on the tanker with the drum fired at once: it must get off
## in the warning. Counted in physics ticks; nothing waits on a clock.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/hazards3/fixtures/roof_drum.gd"
const LIMIT_SECONDS := 45.0
const CARRIER := "c_1#0"

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_judge(await play("", "standard", 1), "standard seed 1")
	_judge(await play("", "brutal", 2), "brutal seed 2")
	var ride := await play("ride", "standard", 1)
	_judge(ride, "riding the tanker, standard seed 1")
	ok(bool(ride.started_on) and float(ride.left_at) < float(ride.t0), "riding the tanker: the bot starts on it and is off before the roll (left %.2f s, roll %.2f s)" % [float(ride.left_at), float(ride.t0)])
	done()

func _judge(r: Dictionary, label: String) -> void:
	var st: Dictionary = r.get("stall", {})
	ok(bool(r.automated), "%s: the run is labelled automated" % label)
	ok(bool(r.finished), "%s: finished %s in %.2f s" % [label, r.finished, float(r.time)])
	ok(int(r.deaths) == 0, "%s: never dead (deaths %d; first: %s)" % [label, int(r.deaths), r.first_death])
	ok(not bool(r.stalled), "%s: the bot never stalls%s" % [label, "" if st.is_empty() else ": it stood at %.0f m on %s" % [float(st.get("s", 0.0)), st.get("on", "?")]])
	ok(int(r.rolls) == 1, "%s: the drum rolled over the tanker while the bot ran (%d)" % [label, int(r.rolls)])
	ok(bool(r.doomed_seen), "%s: the bot's world read the tanker's roof as ending at the roll" % label)
	ok((r.aboard as Array).is_empty(), "%s: it never stood on the tanker while the drum rolled: %s" % [label, r.aboard])

## One automated run (as tests/level/bot_check.gd's play()).
func play(variant: String, difficulty: String, seed_value: int) -> Dictionary:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.look.mode = "off"
	game.load_level(FIXTURE if variant == "" else FIXTURE.replace(".gd", "_%s.gd" % variant), difficulty)
	var bot := LevelBotRun.make_bot(game, seed_value, LevelBot.FAST)
	bot.max_restarts = 0
	var limit := int(LIMIT_SECONDS * 120.0)
	var ticks := 0
	var aboard: Array = []
	var doomed_seen := false
	var started_on := false
	var left_at := INF
	var t0 := INF
	var run: LevelRun = game.course as LevelRun
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		if run == null or run.sim == null:
			run = game.course as LevelRun
			continue
		var win := LevelRoofDrum.window(run.sim, run.plan.hazards[0])
		if bot._w != null and not win.is_empty():
			var car: Dictionary = (bot._w.by_id as Dictionary).get(CARRIER, {})
			doomed_seen = doomed_seen or (not car.is_empty() and run.clock < float(win[0]) and absf(float(car.doom_in) - (float(win[0]) - run.clock)) < 0.1)
		var p := game.player
		var under := String((p.ground as Node).get_meta("plan_id", "")) if p != null and p.on_ground and p.ground is Vehicle else ""
		if under == CARRIER and not win.is_empty() and run.clock >= float(win[0]) and run.clock <= float(win[1]):
			aboard.append(snappedf(run.clock, 0.01))
		if not win.is_empty():
			t0 = float(win[0])
		if under == CARRIER and ticks < 30:
			started_on = true
		if started_on and under != CARRIER and is_inf(left_at) and p != null and not p.on_ground:
			left_at = run.clock
	var r := bot.result()
	var rolls := 0
	if run != null and run.sim != null:
		for e: Dictionary in run.sim.log:
			rolls += 1 if String(e.what) == "roof_drum" and not bool(e.get("none", false)) else 0
	r.rolls = rolls
	r.aboard = aboard
	r.doomed_seen = doomed_seen
	r.started_on = started_on
	r.left_at = left_at
	r.t0 = t0
	print("  run '%s' %s seed %d: finished %s in %.2f s, deaths %d, stalled %s, rolls %d, doom seen %s" % [variant, difficulty, seed_value,
		r.finished, float(r.time), int(r.deaths), r.stalled, rolls, doomed_seen])
	for e: Dictionary in bot.log:
		if ["takeoff", "landed", "death", "stall", "missed", "duck"].has(String(e.what)):
			print("    %s" % JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	return r
