## the level bot plays the ram fixture (fixtures/ram_road.gd)
## in the real game at the movement preset the game ships with. A ram comes up
## beside a cluster in lane 2 and pushes it into lane 1 (variant ""), or the
## cluster in lane 1 off the left edge (variant "off", file ram_road_off.gd),
## while the runner's convoy drives in lane 4. The bot reads it from the plan:
## the ram an obstacle it flies round and never lands on
## (LevelRoadHazards.bot_cars), a roof being pushed aside has its window
## (car.moves), a roof pushed off the road its roof_until. Judged like the
## level bot tests: one automated run of main.tscn, the level loaded as a menu
## would, the bot pressing only input actions, until it finishes, stops or
## LIMIT_SECONDS pass. Each run must finish, never die and never stall, and
## never stand on a roof the ram pushes off the road past its roof's end.
## Counted in physics ticks; nothing waits on a clock.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/hazards3/fixtures/ram_road.gd"
const LIMIT_SECONDS := 45.0

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_judge(await play("", "standard", 1), "standard seed 1")
	_judge(await play("", "brutal", 2), "brutal seed 2")
	_judge(await play("off", "standard", 1), "pushed off, standard seed 1")
	done()

func _judge(r: Dictionary, label: String) -> void:
	var st: Dictionary = r.get("stall", {})
	ok(bool(r.automated), "%s: the run is labelled automated" % label)
	ok(bool(r.finished), "%s: finished %s in %.2f s" % [label, r.finished, float(r.time)])
	ok(int(r.deaths) == 0, "%s: never dead (deaths %d; first: %s)" % [label, int(r.deaths), r.first_death])
	ok(not bool(r.stalled), "%s: the bot never stalls%s" % [label, "" if st.is_empty() else ": it stood at %.0f m on %s" % [float(st.get("s", 0.0)), st.get("on", "?")]])
	ok(int(r.shoves) == 1, "%s: the ram pushed the cluster while the bot ran (%d pushes)" % [label, int(r.shoves)])
	ok(int(r.seen) > 0, "%s: the bot's world held the ram as an obstacle (%d ticks)" % [label, int(r.seen)])
	ok((r.shoved_off_aboard as Array).is_empty(), "%s: it never stood on a roof pushed off the road past its end: %s" % [label, r.shoved_off_aboard])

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
	var run: LevelRun = game.course as LevelRun
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		if run == null or run.sim == null:
			run = game.course as LevelRun
			continue
		if bot._w != null and (bot._w.cars as Array).any(func(c: Dictionary) -> bool: return String(c.get("kind", "")) == "ram"):
			seen += 1
		var p := game.player
		if p == null or not p.on_ground or not (p.ground is Vehicle):
			continue
		var v := run.sim.find(String((p.ground as Node).get_meta("plan_id", "")))
		if v.has(LevelRam.KEY) and String(v[LevelRam.KEY].mode) == "off" and run.sim.time >= float(v.get(LevelHold.ROOF_UNTIL, INF)) and not aboard.has(String(v.id)):
			aboard.append(String(v.id))
	var r := bot.result()
	var shoves := 0
	if run != null and run.sim != null:
		for e: Dictionary in run.sim.log:
			shoves += 1 if String(e.what) == "ram" else 0
	r.shoves = shoves
	r.seen = seen
	r.shoved_off_aboard = aboard
	print("  run '%s' %s seed %d: finished %s in %.2f s, deaths %d, stalled %s, pushes %d, ram seen %d ticks" % [variant, difficulty, seed_value,
		r.finished, float(r.time), int(r.deaths), r.stalled, shoves, seen])
	for e: Dictionary in bot.log:
		if ["takeoff", "landed", "death", "stall", "missed", "duck"].has(String(e.what)):
			print("    %s" % JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	return r
