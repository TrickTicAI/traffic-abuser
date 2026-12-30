## Runs the level bot on one level in the real game and prints what it did.
##   godot --headless --fixed-fps 120 --path . --script res://tools/level/bot_run.gd -- \
##       res://levels/w1/01_clock_in.gd [--difficulty=standard] [--seed=1] [--profile=fast|safe] \
##       [--section=N | --checkpoint=ID] [--seconds=60] [--log] [--no-duck] [--coins] [--pickups] [--restarts=N] [--debug] [--dump=TICK] \
##       [--preset=first|faster|fastest|loose]
## The run is on the game's default movement preset unless --preset names another; never on a
## tuning saved on this machine (the preset is pinned before the game is made).
## --section=N (or --checkpoint=ID) starts the run at checkpoint section N (the run is begun, then
## restarted there, as a player who reached it would be). Prints the log with
## --log and always ends with `TA_BOT {json}` (the bot's result). Automated.
extends SceneTree

func _initialize() -> void:
	await process_frame
	var args := {}
	var path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else ""
		else:
			path = a
	var preset := String(args.get("preset", Tuning.DEFAULT))
	if not Tuning.PRESETS.has(preset):
		push_error("no preset %s (one of %s)" % [preset, ", ".join(PackedStringArray(Tuning.PRESETS.keys()))])
		quit(2)
		return
	Tuning.pin(Tuning.of(preset))
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(path, String(args.get("difficulty", "standard")))
	var section := int(args.get("section", "0"))
	if args.has("checkpoint"):
		section = LevelBotRun.section_index(game, String(args.checkpoint))
		if section < 0:
			push_error("no checkpoint %s in this level at this difficulty" % args.checkpoint)
			quit(2)
			return
	if section > 0:
		await LevelBotRun.place_at(self, game, section)
	var bot := LevelBotRun.make_bot(game, int(args.get("seed", "1")), String(args.get("profile", LevelBot.FAST)))
	bot.ducks = not args.has("no-duck")
	bot.coins = args.has("coins")
	bot.pickups = args.has("pickups")
	bot.debug = args.has("debug")
	bot.dump_tick = int(args.get("dump", "0"))
	bot.max_restarts = int(args.get("restarts", "5"))
	var limit := int(float(args.get("seconds", "70")) * 120.0)
	var ticks := 0
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
	for i in 3:
		await physics_frame
	if args.has("log"):
		for e: Dictionary in bot.log:
			print(JSON.stringify(e))
	print("TA_BOT " + JSON.stringify(bot.result()))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	quit(0)
