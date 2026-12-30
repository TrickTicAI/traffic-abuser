## hazards from above over an upper road: the level bot plays
## the above-upper fixture's "ball" variant (fixtures/above_upper_ball.gd: a
## wrecking ball over the pier swings into the pier van the runner starts
## on; vans in L1 beside it are the way down) and its "laser" variant (a beam
## over the pier a hop clears from the pier van's roof) in the real game at
## the shipped movement preset. It reads the coming swing over the pier's lane
## from the plan (LevelAbove.bot_drops) and leaves the pier van in time; it
## hops the beam at the pier's height or leaves (LevelAbove.bot_beams). One automated
## run of main.tscn, the bot pressing only input actions, until it finishes,
## stops or LIMIT_SECONDS pass: it must finish, never die, never stall, and
## change vehicle. Counted in physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURES := {"upper ball": "res://tests/level/hazards3/fixtures/above_upper_ball.gd", "upper laser": "res://tests/level/hazards3/fixtures/above_upper_laser.gd"}
const LIMIT_SECONDS := 40.0

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	for v: String in FIXTURES:
		_judge(await play(v, 1), v)
	done()

func _judge(r: Dictionary, label: String) -> void:
	ok(bool(r.automated), "%s: the run is labelled automated" % label)
	ok(bool(r.finished), "%s: finished %s in %.2f s" % [label, r.finished, float(r.time)])
	ok(int(r.deaths) == 0, "%s: never dead (deaths %d; first: %s)" % [label, int(r.deaths), r.first_death])
	ok(not bool(r.stalled), "%s: the bot never stalls" % label)
	if label.contains("ball"):
		ok(int(r.moves) >= 1, "%s: it left the start van (%d vehicle changes)" % [label, int(r.moves)])
	else:
		ok(int(r.hops) >= 1 or int(r.moves) >= 1, "%s: it hopped the beam or left the pier van (%d hops, %d vehicle changes)" % [label, int(r.hops), int(r.moves)])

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
	var moves := 0
	for e: Dictionary in bot.log:
		moves += 1 if String(e.what) == "landed" and not String(e.get("on", "")).begins_with("start.") else 0
	r.moves = moves
	r.hops = bot.log.filter(func(e: Dictionary) -> bool: return String(e.what) == "hop").size()
	print("  run %s seed %d: finished %s in %.2f s, deaths %d, stalled %s, moves %d" % [variant, seed_value, r.finished, float(r.time), int(r.deaths), r.stalled, moves])
	for e: Dictionary in bot.log:
		if ["hop", "takeoff", "landed", "death", "stall", "missed", "duck"].has(String(e.what)):
			print("    %s" % JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	return r
