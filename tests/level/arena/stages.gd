extends SceneTree

const LEVEL := "res://src/level/arena/flywheel.gd"
var c := Check.new("stages")

func _initialize() -> void:
	Tuning.pin(Tuning.of(Tuning.DEFAULT))
	_play.call_deferred()

func _play() -> void:
	var game := Game.new()
	game.hosted = true
	root.add_child(game)
	game.load_level(LEVEL)
	var run := game.course as ArenaRun
	if not c.ok("arena built", run != null and run.view != null):
		c.finish(self)
		return
	_rules(run)
	for seed_value in [1, 17, 81]:
		game.restart_level()
		game.set_bot("runner", seed_value)
		var drawn := {}
		var matched := true
		for tick in 120*70:
			await physics_frame
			for i in run.threats.size():
				var part := run.threats[i]
				var mesh := run.view.warning.get_child(i) as MeshInstance3D
				matched = matched and mesh.visible and mesh.global_transform.is_equal_approx(part.frame.scaled_local(part.size))
				if part.active:
					drawn[run.fight.attack] = true
			if game.state in [Game.State.FINISHED, Game.State.DEAD]:
				break
		c.ok("all three live hazards use the visible box", matched and drawn.size() == 3, str(drawn))
		var evidence := JSON.stringify(game.bot.result())
		c.ok("automated seed %d" % seed_value, game.state == Game.State.FINISHED and run.fight.won() and game.checkpoint == 2, evidence + " " + game.outcome)
		c.ok("all damage earned by input", run.fight.shots == 12 and run.fight.deliveries == 5 and run.fight.attacks >= 3)
		game.set_bot("")
	# Stop on first reaching the press. No admin progress or teleport.
	game.restart_level()
	game.set_bot("runner", 1)
	for tick in 120*16:
		await physics_frame
		if game.checkpoint == 1:
			break
	game.set_bot("")
	for tick in 120*5:
		await physics_frame
		if run.fight.absorbed > 0:
			break
	c.ok("first press costs shield, not life", game.state == Game.State.RUNNING and run.fight.absorbed == 1 and not run.fight.shield)
	Input.action_press("move_right")
	for tick in 120*3:
		await physics_frame
		if game.state == Game.State.DEAD:
			break
	Input.action_release("move_right")
	c.ok("walking off the roof still kills", game.state == Game.State.DEAD and game.outcome in ["road", "fell"], game.outcome)
	Bots.press("restart")
	await physics_frame
	Bots.release("restart")
	await physics_frame
	c.ok("retry restores the stage in the same tick", game.restart_ticks == 0 and game.state == Game.State.RUNNING and game.checkpoint == 1)
	c.ok("fresh health, cargo, clock and trucks", run.fight.shield and run.fight.hp == 3 and run.fight.cargo == 0 and run.fight.time < 0.1 and run.bodies.size() == run.plan.arena.roofs.size())
	game.restart_level()
	c.ok("whole restart clears checkpoint", game.checkpoint == 0 and run.fight.stage == 0 and game.state == Game.State.READY)
	await preload("stop.gd").drain(self, game)
	c.finish(self)

func _rules(run: ArenaRun) -> void:
	var a := run.plan.arena
	var actions := []
	for i in a.stages.size():
		var f := ArenaFight.new(a, i)
		var roof := String(f.spec().start)
		f.advance(1, "", 0)
		c.ok("no attack lock in flight", f.due == INF)
		if i == 0:
			f.advance(0.1, roof, 0)
			c.ok("first pickup and volley are taught safely", f.due == INF)
			f.land(a.items[0])
			f.land(roof)
		f.advance(0.01, roof, 0)
		actions.append(f.attack)
		c.at_least("shared minimum warning", f.due - f.time, LevelCatalog.WARN_FORCED_MOVE)
		c.ok("marked roof count", f.marked.size() == [1, 2, 0][i])
	c.ok("three distinct stages", actions == ["laser", "press", "pulse"])
	var broken := LevelDef.from_json(run.def.to_json())
	broken.data.arena.stages[2].warn = LevelCatalog.WARN_FORCED_MOVE - 0.01
	c.ok("validator rejects late warning", not LevelValidator.validate(broken).ok)
