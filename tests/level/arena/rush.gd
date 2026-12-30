## Rush adds a live route choice before the fork. Test the real player and
## rendered warnings, including a second trip through the start formation.
extends SceneTree

const LEVEL := "res://src/level/arena/flywheel_rush.gd"
var c := Check.new("rush")

func _initialize() -> void:
	Tuning.pin(Tuning.of(Tuning.DEFAULT))
	var def := LevelBuilder.from_script(LEVEL)
	var report := LevelValidator.validate(def)
	if not c.ok("both routes reachable on every fork", report.ok, LevelValidator.summary(report)):
		c.finish(self)
		return
	var a := LevelPlan.make(def).arena
	c.ok("two forks in each pack", a.forks.size() == 8)
	var f := ArenaFight.new(a, 1)
	f.advance(0.5, "pack1_first", 0)
	c.ok("restart warning leaves three seconds", f.due >= LevelValidator.RESTART_SAFE_TIME and f.attack == "press")
	c.ok("press blocks takeoff and one landing", f.marked.has("pack1_first") and f.marked.size() == 2)
	var safe := f.landing("pack1_first")
	c.ok("open lane on the other side", not f.marked.has(safe) and a.roofs[safe].side * a.roofs[f.marked[0]].side < 0)
	f.advance(3.3, "", 0)
	f.strike()
	f.advance(0.7, "pack1_first", 0)
	c.ok("waiting out a strike keeps both landings open", f.attack == "")
	f.advance(0.1, "pack1_return", 0)
	c.ok("guarded gold has an escape", f.marked.has("pack1_rim") and f.landing("pack1_return") == "pack1_escape")
	f.shield = false
	f.land(a.items[0])
	c.ok("single shot still hurts the boss", f.land(a.targets[0]) == 1 and not f.shield and f.hp == 4)
	for i in range(1, 4):
		f.land(a.items[i])
	c.ok("full volley restores the shield", f.land(a.targets[0]) == 3 and f.shield)
	f = ArenaFight.new(a, 2)
	var start := String(f.spec().start)
	var station := a.path.length - 2
	f.advance(3.5, start, station)
	c.ok("wait across the seam", f.wait_for_bar(station, start))
	f.advance(1.25, start, station + a.pace * 1.25)
	c.ok("jump before the bar reaches the landing", not f.wait_for_bar(station + a.pace * 1.25, start))
	var bad := LevelDef.from_json(def.to_json())
	bad.data.arena.recharge = 4.0
	c.ok("reject impossible recharge", not LevelValidator.validate(bad).ok)
	bad = LevelDef.from_json(def.to_json())
	bad.data.arena.stages[2].fork = true
	c.ok("reject a road-wide bar as a fork guard", not LevelValidator.validate(bad).ok)
	_play.call_deferred()

func _play() -> void:
	var game := Game.new()
	game.hosted = true
	root.add_child(game)
	game.load_level(LEVEL)
	var run := game.course as ArenaRun
	if not c.ok("Rush built", run != null and run.view != null):
		c.finish(self)
		return
	for seed_value in [1, 17, 81]:
		game.restart_level()
		game.set_bot("runner", seed_value)
		var dodge := {}
		var live := {}
		var waited := false
		var jumped := false
		for tick in 120*100:
			await physics_frame
			for threat in run.threats:
				if threat.active:
					live[run.fight.attack] = true
			if run.view.alert.title == "WAIT FOR THE BAR":
				waited = true
			if waited and run.view.alert.title == "JUMP NOW":
				jumped = true
			for side in ["LEFT", "RIGHT"]:
				if run.view.alert.title.begins_with("DODGE " + side):
					dodge[side] = true
			if game.state in [Game.State.FINISHED, Game.State.DEAD]:
				break
		var path := JSON.stringify(game.bot.result())
		c.ok("seed %d cleared all three stages" % seed_value, run.fight.won() and game.state == Game.State.FINISHED and game.checkpoint == 2, path + " " + game.outcome)
		c.ok("read both directions and all three attacks", dodge.size() == 2 and live.size() == 3, str([dodge, live]))
		c.ok("used the empty lane to dodge", path.contains("_bypass") and path.contains("_escape"))
		c.ok("bar gives a wait cue followed by a jump cue", jumped)
		c.ok("no shield needed", run.fight.absorbed == 0)
		game.set_bot("")
	await preload("stop.gd").drain(self, game)
	c.finish(self)
