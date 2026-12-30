## hazards from above: the level bot plays the laser fixture
## (fixtures/above_road.gd, "sweep" and "pulse": a beam 4.0-4.4 m across all
## lanes that the start van drives through while it is on) in the real game at
## the shipped movement preset. It reads the beam from the plan (BotWorld's
## beams, LevelAbove.bot_hop) and jumps straight up so it passes under the
## feet. One automated run of main.tscn each, the bot pressing only input
## actions, until it finishes, stops or LIMIT_SECONDS pass: it must finish,
## never die, never stall, and log a hop. Counted in physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURES := {"sweep": "res://tests/level/hazards3/fixtures/above_road.gd", "pulse": "res://tests/level/hazards3/fixtures/above_road_pulse.gd"}
const LIMIT_SECONDS := 40.0

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	for v: String in ["sweep", "pulse"]:
		_judge(await play(v, 1), v)
	done()

func _judge(r: Dictionary, label: String) -> void:
	ok(bool(r.automated), "%s: the run is labelled automated" % label)
	ok(bool(r.finished), "%s: finished %s in %.2f s" % [label, r.finished, float(r.time)])
	ok(int(r.deaths) == 0, "%s: never dead (deaths %d; first: %s)" % [label, int(r.deaths), r.first_death])
	ok(not bool(r.stalled), "%s: the bot never stalls" % label)
	ok(int(r.hops) >= 1, "%s: it hopped the beam (%d hops)" % [label, int(r.hops)])

## One automated run (as tests/level/bot_check.gd's play()) of a fixture variant.
func play(variant: String, seed_value: int) -> Dictionary:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.look.mode = "off"
	game.load_level(String(FIXTURES[variant]), "standard")
	var bot := LevelBotRun.make_bot(game, seed_value, LevelBot.FAST)
	bot.max_restarts = 0
	var limit := int(LIMIT_SECONDS * 120.0)
	var ticks := 0
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
	var r := bot.result()
	var hops := 0
	for e: Dictionary in bot.log:
		hops += 1 if String(e.what) == "hop" else 0
	r.hops = hops
	print("  run %s seed %d: finished %s in %.2f s, deaths %d, stalled %s, hops %d" % [variant, seed_value, r.finished, float(r.time), int(r.deaths), r.stalled, hops])
	for e: Dictionary in bot.log:
		if ["hop", "takeoff", "landed", "death", "stall", "missed", "duck"].has(String(e.what)):
			print("    %s" % JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	return r
