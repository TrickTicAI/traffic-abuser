## the level bot plays the barrels fixture
## (fixtures/barrels_road.gd) in the real game at the movement preset the
## game ships with. Barrels roll head-on down the lane beside the runner's
## convoy into a cluster (oil drums and a crate, variant ""; one explosive
## drum, variant "boom", file barrels_road_boom.gd). The bot reads them from
## the plan: each barrel an obstacle it flies round and never lands on
## (LevelRoadHazards.bot_cars), a roof a barrel will meet has its roof_until.
## Judged like the level bot tests: one automated run of main.tscn, the level
## loaded as a menu would, the bot pressing only input actions, until it
## finishes, stops or LIMIT_SECONDS pass. Each run must finish, never die,
## never stall, and never stand on a roof when a barrel meets it. Counted in
## physics ticks; nothing waits on a clock.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/hazards3/fixtures/barrels_road.gd"
const LIMIT_SECONDS := 45.0

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_judge(await play("", "standard", 1), "standard seed 1")
	_judge(await play("", "brutal", 2), "brutal seed 2")
	_judge(await play("boom", "standard", 1), "an explosive drum, standard seed 1")
	done()

func _judge(r: Dictionary, label: String) -> void:
	var st: Dictionary = r.get("stall", {})
	ok(bool(r.automated), "%s: the run is labelled automated" % label)
	ok(bool(r.finished), "%s: finished %s in %.2f s" % [label, r.finished, float(r.time)])
	ok(int(r.deaths) == 0, "%s: never dead (deaths %d; first: %s)" % [label, int(r.deaths), r.first_death])
	ok(not bool(r.stalled), "%s: the bot never stalls%s" % [label, "" if st.is_empty() else ": it stood at %.0f m on %s" % [float(st.get("s", 0.0)), st.get("on", "?")]])
	ok(int(r.shoves) >= 1, "%s: the barrels met the cluster while the bot ran (%d hits)" % [label, int(r.shoves)])
	ok(int(r.seen) > 0, "%s: the bot's world held the barrels as obstacles (%d ticks)" % [label, int(r.seen)])
	ok((r.shoved_off_aboard as Array).is_empty(), "%s: it never stood on a roof when a barrel met it: %s" % [label, r.shoved_off_aboard])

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
	var seen := 0
	var aboard: Array = []
	var seen_log := 0
	var run: LevelRun = game.course as LevelRun
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		if run == null or run.sim == null:
			run = game.course as LevelRun
			continue
		if bot._w != null and (bot._w.cars as Array).any(func(c: Dictionary) -> bool: return String(c.get("kind", "")) == "barrel"):
			seen += 1
		var p := game.player
		var under := String((p.ground as Node).get_meta("plan_id", "")) if p != null and p.on_ground and p.ground is Vehicle else ""
		for i in range(seen_log, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			if String(e.what) == "barrel" and String(e.id) == under and not aboard.has(under):
				aboard.append(under)
		seen_log = run.sim.log.size()
	var r := bot.result()
	var shoves := 0
	if run != null and run.sim != null:
		for e: Dictionary in run.sim.log:
			shoves += 1 if String(e.what) == "barrel" else 0
	r.shoves = shoves
	r.seen = seen
	r.shoved_off_aboard = aboard
	print("  run '%s' %s seed %d: finished %s in %.2f s, deaths %d, stalled %s, hits %d, barrels seen %d ticks" % [variant, difficulty, seed_value,
		r.finished, float(r.time), int(r.deaths), r.stalled, shoves, seen])
	for e: Dictionary in bot.log:
		if ["takeoff", "landed", "death", "stall", "missed", "duck"].has(String(e.what)):
			print("    %s" % JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	return r
