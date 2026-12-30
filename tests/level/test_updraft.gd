## Play Double Decker through the actual controller. After the launch, let
## go of every key on a retry from the checkpoint earned in the first run.
extends "res://tests/level/bot_check.gd"

const LEVEL := "res://levels/w1/04_double_decker.gd"

func _initialize() -> void:
	await process_frame
	var game := (load("res://main.tscn") as PackedScene).instantiate() as Game
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(LEVEL, "standard")
	var run := game.course as LevelRun
	_check_reach(run.plan.live_trace())
	var bot := LevelBotRun.make_bot(game, 1)
	bot.max_restarts = 0
	ok(run.updrafts.size() == 1, "Double Decker has one pressure vent")
	if not run.updrafts.is_empty():
		var vent := run.updrafts[0]
		var jet := vent.find_child("fx_jet", true, false) as MeshInstance3D
		ok(jet != null and jet.is_visible_in_tree() and jet.material_override is ShaderMaterial,
			"visible pressure column with flowing mist")
		await _fly(game, run, bot, vent, true)
		ok(run.restart_section == 1, "earned the sling yard checkpoint on the way in")
		bot.release_all()
		game.restart()
		await physics_frame
		ok(not vent.spent, "retry re-arms the vent")
		await _fly(game, run, bot, vent, false)
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	done()

func _check_reach(trace: LevelTrace) -> void:
	for frame: Dictionary in trace.frames:
		var from: Dictionary = frame.by_id.get("yard_ramp#0", {})
		var to: Dictionary = frame.by_id.get("return_tank#0", {})
		if not from.has("updraft") or to.is_empty():
			continue
		var w := LevelReach.transfer(from, to, LevelReach.run_speed(0), false, 0.9)
		if not w.ok:
			continue
		ok(w.needs == "vent", "the planner finds a vent launch with reach left over")
		var without := from.duplicate()
		without.erase("updraft")
		ok(not LevelReach.transfer(without, to, LevelReach.run_speed(4), true).ok,
			"even a Flow 4 double jump cannot make that transfer without lift")
		return
	ok(false, "no launch in the planner")

func _fly(game: Game, run: LevelRun, bot: LevelBot, vent: LevelUpdraft, steer: bool) -> void:
	var player := game.player
	var under := ""
	for tick in 120 * 30:
		if run.clock >= 29.0 or not player.alive or vent.spent or bot.stopped:
			break
		if player.on_ground and player.ground is Vehicle:
			under = player.ground.get_meta("plan_id", "")
		await physics_frame
	ok(vent.spent and under == "yard_ramp#0", "entered the column from the yard carrier (%s at %.2f s)" % [under, run.clock])
	if not vent.spent:
		return
	var start := player.global_position
	var heading := run.road.path.heading(run.player_s)
	var apex := start.y
	var speed := 0.0
	var right := false
	if not steer:
		bot.set_physics_process(false)
		bot.release_all()
	for tick in 120 * 4:
		if not player.alive:
			break
		await physics_frame
		apex = maxf(apex, player.global_position.y)
		speed = maxf(speed, player.linear_velocity.y)
		right = right or Input.is_action_pressed("move_right")
		if player.on_ground and apex > start.y + 1.0:
			break
	ok(speed > Player.JUMP_SPEED * 2 and apex - start.y > 11.5, "real rise %.2f m at %.2f m/s" % [apex - start.y, speed])
	if steer:
		var turn := rad_to_deg(heading - run.road.path.heading(run.player_s))
		var tanker := run.body_of("return_tank#0")
		ok(player.alive and player.on_ground and tanker != null and player.ground == tanker and tanker.linear_velocity.length() > 10.0,
			"landed on the moving tanker %.2f m higher at %.2f s" % [player.global_position.y - start.y, run.clock])
		ok(right and turn > 10.0 and player.global_position.y - start.y > 5.0, "steered onto the high span around a %.1f degree turn" % turn)
	else:
		ok(not right and not player.alive and game.outcome in ["road", "fell"], "hands off misses and dies (%s at %.2f s)" % [game.outcome, run.clock])
