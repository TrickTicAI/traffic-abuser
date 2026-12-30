## the level bot plays the sideways fixture
## (fixtures/sideways_road.gd: a cluster in which a van cuts in ahead of the
## runner's flatbed and a flatbed goes off the map), in the real game at the
## movement preset the game ships with, in the plain look. AUTOMATED runs:
## main.tscn, the level loaded as a menu would, the bot pressing only input
## actions, until it finishes, stops or LIMIT_SECONDS pass. Each must finish,
## never die and never stall; no landing may be on a roof while the plan has
## it moving sideways, and none on the off_map flatbed at or after it leaves.
## Standard on two seeds and Brutal on one. Also LevelSideways.bot_unsafe on
## its own. Counted in physics ticks; nothing waits on a clock.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/sideways/fixtures/sideways_road.gd"
const LIMIT_SECONDS := 70.0
const OFF_ONE := "c1_3#0"

func _initialize() -> void:
	await process_frame
	var c := {"moves": [[1.0, 2.0]]}
	ok(LevelSideways.bot_unsafe(c, 1.5) != "" and LevelSideways.bot_unsafe(c, 0.6) != "" and LevelSideways.bot_unsafe(c, 0.2) == ""
		and LevelSideways.bot_unsafe(c, 2.5) == "" and LevelSideways.bot_unsafe({}, 1.0) == "",
		"bot_unsafe: a landing while (or just before) the roof moves sideways is refused; one well before or after it is not")
	var def := LevelBuilder.from_script(FIXTURE)
	var windows := _plan_windows(LevelPlan.make(def))
	_judge(await play("standard", 1), "standard seed 1", windows)
	_judge(await play("standard", 2), "standard seed 2", windows)
	_judge(await play("brutal", 1), "brutal seed 1", _plan_windows(LevelPlan.make(def, "brutal")))
	done()

## Each vehicle's sideways windows in the live plan, and the off_map's leave: {id: [[t0, t1]...], "off": t}.
func _plan_windows(plan: LevelPlan) -> Dictionary:
	var out := {}
	for e: Dictionary in plan.live_trace().log:
		if String(e.what) == "move":
			if not out.has(e.id):
				out[e.id] = []
			(out[e.id] as Array).append([float(e.t) - LevelPlan.DT, float(e.until)])
		if String(e.what) == "off_map" and String(e.id) == OFF_ONE:
			out.off = float(e.t)
	return out

func _judge(r: Dictionary, label: String, windows: Dictionary) -> void:
	var bad: Array = []
	for e: Dictionary in r.log:
		if String(e.what) != "landed":
			continue
		var on := String(e.get("on", ""))
		var t := float(e.t)
		for w: Array in windows.get(on, []):
			if t > float(w[0]) + 0.05 and t < float(w[1]) - 0.05:
				bad.append("%s at %.1f s (moving %.1f to %.1f s)" % [on, t, float(w[0]), float(w[1])])
		if on == OFF_ONE and t >= float(windows.get("off", INF)):
			bad.append("%s at %.1f s, after it left at %.1f s" % [on, t, float(windows.off)])
	var st: Dictionary = r.get("stall", {})
	ok(bool(r.automated), "%s: the run is labelled automated" % label)
	ok(not bool(r.stalled), "%s: the bot never stalls%s" % [label, "" if st.is_empty() else ": it stood at %.0f m on %s" % [float(st.get("s", 0.0)), st.get("on", "?")]])
	ok(bool(r.finished), "%s: finished in %.2f s" % [label, float(r.time)])
	ok(int(r.deaths) == 0, "%s: never dead (deaths %d; first: %s)" % [label, int(r.deaths), r.first_death])
	ok(bad.is_empty(), "%s: no landing on a roof moving sideways, none on the off_map flatbed after it left: %s" % [label, bad])

func play(difficulty: String, seed_value: int) -> Dictionary:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.look.mode = "off"
	game.load_level(FIXTURE, difficulty)
	var bot := LevelBotRun.make_bot(game, seed_value, LevelBot.FAST)
	bot.max_restarts = 3
	var limit := int(LIMIT_SECONDS * 120.0)
	var ticks := 0
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
	var r := bot.result()
	r.log = bot.log
	print("  AUTOMATED run %s seed %d: finished %s in %.2f s, deaths %d, stalled %s, transfers %d" % [difficulty, seed_value,
		r.finished, float(r.time), int(r.deaths), r.stalled, int(r.transfers)])
	for e: Dictionary in bot.log:
		if ["takeoff", "landed", "death", "stall", "missed"].has(String(e.what)):
			print("    %s" % JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	return r
