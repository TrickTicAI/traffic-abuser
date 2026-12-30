## the level bot plays the hold fixture (fixtures/hold_road.gd)
## in the real game at the movement preset the game ships with: it knows the
## roof underfoot's hold (BotWorld reads LevelHold's hold_left and the
## signalled roof's roof_until) and hops on before the roof leaves. Judged
## like the level bot tests: one automated run of main.tscn, the level loaded
## as a menu would, the bot pressing only input actions, until it finishes,
## stops or LIMIT_SECONDS pass. Each run must finish, never die, never stall,
## and never stand on one roof past its hold: no roof it stood on signalled
## or left with it aboard. Standard on two seeds, Brutal (the shortest hold)
## on one. Counted in physics ticks; nothing waits on a clock.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/hold/fixtures/hold_road.gd"
const LIMIT_SECONDS := 50.0

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	for s: int in [1, 2]:
		_judge(await play("standard", s), "standard seed %d" % s)
	_judge(await play("brutal", 1), "brutal seed 1")
	done()

func _judge(r: Dictionary, label: String) -> void:
	var st: Dictionary = r.get("stall", {})
	ok(bool(r.automated), "%s: the run is labelled automated" % label)
	ok(bool(r.finished), "%s: finished %s in %.2f s" % [label, r.finished, float(r.time)])
	ok(int(r.deaths) == 0, "%s: never dead (deaths %d; first: %s)" % [label, int(r.deaths), r.first_death])
	ok(not bool(r.stalled), "%s: the bot never stalls%s" % [label, "" if st.is_empty() else ": it stood at %.0f m on %s" % [float(st.get("s", 0.0)), st.get("on", "?")]])
	ok(float(r.longest) < float(r.hold) and (r.aboard as Array).is_empty(),
		"%s: it left every roof before its hold ran out (longest %.2f s of %.2f s; roofs that signalled with it aboard: %s)" % [label, float(r.longest), float(r.hold), r.aboard])
	ok(int(r.hops) >= 3, "%s: it hopped from roof to roof (%d landings)" % [label, int(r.hops)])

## One automated run (as tests/level/bot_check.gd's play()). Watches the
## live plan for roof time and signals while the bot is on the roof.
func play(difficulty: String, seed_value: int) -> Dictionary:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.look.mode = "off"
	game.load_level(FIXTURE, difficulty)
	var bot := LevelBotRun.make_bot(game, seed_value, LevelBot.FAST)
	bot.max_restarts = 0
	var limit := int(LIMIT_SECONDS * 120.0)
	var ticks := 0
	var longest := 0.0
	var aboard: Array = []
	var run: LevelRun = game.course as LevelRun
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		if run == null or run.sim == null:
			run = game.course as LevelRun
			continue
		var p := game.player
		if p == null or not p.on_ground or not (p.ground is Vehicle):
			continue
		var v := run.sim.find(String((p.ground as Node).get_meta("plan_id", "")))
		if v.is_empty():
			continue
		longest = maxf(longest, float(v.get(LevelHold.ROOF, 0.0)))
		if v.has(LevelHold.ORDER) and not aboard.has(String(v.id)):
			aboard.append(String(v.id))
	var r := bot.result()
	var hops := 0
	for e: Dictionary in bot.log:
		hops += 1 if String(e.what) == "landed" else 0
	r.longest = longest
	r.aboard = aboard
	r.hops = hops
	r.hold = float(LevelCatalog.HOLD_TIME[difficulty])
	print("  run %s seed %d: finished %s in %.2f s, deaths %d, stalled %s, landings %d, longest roof %.2f s, signalled aboard %s" % [difficulty, seed_value,
		r.finished, float(r.time), int(r.deaths), r.stalled, hops, longest, aboard])
	for e: Dictionary in bot.log:
		if ["takeoff", "landed", "death", "stall", "missed", "duck"].has(String(e.what)):
			print("    %s" % JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	return r
