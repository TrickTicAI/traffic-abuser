## Real input through Clock In's first line, on each difficulty. With
## TA_CHECKPOINT_SHOTS set to a folder, capture these runs only (use a display).
## The separate formation sweep uses teleports; no credit for a level finish.
extends SceneTree

var check := Check.new("checkpoints")
var shots := OS.get_environment("TA_CHECKPOINT_SHOTS")

func _initialize() -> void:
	await process_frame
	Tuning.pin(Tuning.of("faster"))
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
		RenderingServer.render_loop_enabled = false
	for diff: String in ["standard", "easy", "brutal"]:
		if shots == "" or OS.get_environment("TA_SHOT_DIFFICULTY") in ["", diff]:
			await _drive(diff)
	if shots == "":
		check.fact("formation_shortcut", "teleport")
		await _all_lines()
	check.finish(self)

func _game(path: String, diff: String) -> Game:
	var g := Game.new()
	g.hosted = true
	g.automated = true
	root.add_child(g)
	g.load_level(path, diff)
	return g

func _drive(diff: String) -> void:
	var g := _game("res://levels/w1/01_clock_in.gd", diff)
	var run := g.course as LevelRun
	var bot := LevelBotRun.make_bot(g, 1)
	var line := float(run.plan.sections[1].at)
	var frames := [86, 53, 27, 12, -4, -22, -85]
	var initial := g.traffic
	var n := 0 if diff == "brutal" else 1
	check.prefix = diff + " / "
	check.ok("no checkpoint at the start", run.find_child("Checkpoint_dispatch_*", true, false) == null)
	for tick in 3000:
		await process_frame
		if bot.stopped or frames.is_empty():
			break
		if g.player_s >= line - frames.front():
			var at := int(frames.pop_front())
			if at == 53:
				check.ok("marker on approach only where playable", run.checkpoint_markers.is_empty() if n == 0 else run.checkpoint_markers[1].visible)
				check.ok("available count in the clock", "NO CHECKPOINTS" in g.hud.clock.progress if n == 0 else "0/1" in g.hud.clock.progress)
			if at == -4:
				check.ok("immediate saved banner and split only when banked", ("CHECKPOINT 1 SAVED" in g.hud.banner.main and g.hud.clock.split != "") if n > 0 else g.hud.banner.main == "" and g.hud.clock.split == "")
				if n > 0:
					check.ok("the checkpoint arpeggio played over ducked traffic", g.feel.audio.ducked("checkpoint") and g.feel.audio.calls.any(func(c: Dictionary) -> bool: return c.id == "checkpoint" and c.get("file") == "checkpoint.ogg"))
			_capture(g, "%s_%s" % [diff, at])
	check.ok("crossed in real play", g.player_s > line and g.traffic == initial, "s=%.1f line=%.1f" % [g.player_s, line])
	check.ok("one award per playable line", g.checkpoint == n and run.restart_section == n and run.score.splits.size() == n)
	check.ok("matching sound count", int(g.feel.audio.counts.get("checkpoint", 0)) == n)
	bot.set_physics_process(false)
	Bots.release_all()
	if n > 0:
		check.ok("progress outlasts the banner", g.hud.banner.main == "" and "1/1" in g.hud.clock.progress and "0 LEFT" in g.hud.clock.progress)
	# Use the real retry action after the automated approach, including Brutal.
	var before := g.run_time
	var retry := InputEventAction.new()
	retry.action = "restart"
	retry.pressed = true
	Input.parse_input_event(retry)
	await process_frame
	await process_frame
	check.ok("retry takes the correct formation", g.attempts == 2 and run.sim.formation_section == n and g.start_vehicle == run.body_of(LevelRoutes.start_vehicle(run.plan, n)))
	check.ok("the clock follows the retry destination", (g.state == Game.State.RUNNING and g.run_time >= before) if n > 0 else (g.state == Game.State.READY and g.run_time == 0.0))
	retry.pressed = false
	Input.parse_input_event(retry)
	g.queue_free()
	await process_frame

func _capture(g: Game, label: String) -> void:
	if shots == "" or (OS.get_environment("TA_SHOT_DIFFICULTY") != "" and not label.get_slice("_", 1) in ["86", "53", "27"]):
		return
	RenderingServer.force_draw(false, 1.0 / 120.0)
	var path := shots.path_join(label + ".png")
	check.ok("frame %s" % label, root.get_texture().get_image().save_png(path) == OK, "t=%.2f s=%.1f" % [g.run_time, g.player_s])

## Exercise all the authored formations independently of the bot's route.
## Lift the runner over each line on the real road, including bends, to
## isolate the crossing and retry from intervening hazards and traffic.
func _all_lines() -> void:
	var g := Game.new()
	g.hosted = true
	g.automated = true
	root.add_child(g)
	g.look.mode = "off"
	var levels := 0
	var saves := 0
	for entry: Dictionary in LevelList.new().all():
		for diff: String in ["standard", "easy", "brutal"]:
			check.prefix = "%s / %s / " % [entry.id, diff]
			g.load_level(entry.path, diff)
			var run := g.course as LevelRun
			if not check.ok("authored course loaded", run.id == entry.id):
				continue
			levels += 1
			var total := run.plan.checkpoints.size() - 1
			check.ok("markers for playable lines only", run.checkpoint_markers.size() == total and not run.checkpoint_markers.has(0))
			Input.action_press("move_forward")
			await physics_frame
			await physics_frame
			Input.action_release("move_forward")
			var count := 0
			for i in range(1, run.plan.sections.size()):
				var section: Dictionary = run.plan.sections[i]
				var at := float(section.at)
				var enabled := diff != "brutal" and (diff == "easy" or not bool(section.easy_only))
				var traffic := g.traffic
				var before := int(g.feel.audio.counts.get("checkpoint", 0))
				await _over(g, run, at - 3.0)
				check.ok("no early save at %s" % section.id, run.score.splits.size() == count)
				if enabled:
					var marker: Node3D = run.checkpoint_markers[i]
					check.ok("only the upcoming numbered marker", marker.visible and marker.get_node("Title").text == "CHECKPOINT %d" % (count + 1)
						and run.checkpoint_markers.values().filter(func(m: Node3D) -> bool: return m.visible).size() == 1)
				await _over(g, run, at + 1.0)
				if not enabled:
					check.ok("disabled line is silent", run.score.splits.size() == count and int(g.feel.audio.counts.get("checkpoint", 0)) == before)
					continue
				count += 1
				saves += 1
				check.ok("live crossing banks once without rebuilding", g.traffic == traffic and g.checkpoint == i and run.restart_section == i
					and g.hud.clock.saved == count and run.score.splits.size() == count and not run.checkpoint_markers[i].visible)
				var time := g.run_time
				var score := run.score.score
				var coins := run.score.coins.duplicate()
				run.score.coin("after-line")
				g.player.die("fell", true)
				g.restart()
				check.ok("retry is immediate on the authored vehicle", g.state == Game.State.RUNNING and g.restart_ticks == 0
					and g.traffic != traffic and g.start_vehicle == run.body_of(LevelRoutes.start_vehicle(run.plan, i)))
				check.ok("traffic rewinds, runner clock and bank persist", absf(run.clock - float(section.time)) <= LevelPlan.DT and g.run_time == time
					and is_equal_approx(run.score.time, time) and run.score.score == score and run.score.coins == coins and run.score.flow == 0)
				check.ok("saved progress survives, difficulty applied before the first tick", g.hud.clock.saved == count
					and g.hud.banner.main == "" and g.player.free_saves == (1 if diff == "easy" else 0))
				await _over(g, run, at + 2.0)
				check.ok("crossing again cannot pay or chime twice", run.score.splits.size() == count and int(g.feel.audio.counts.get("checkpoint", 0)) == before + 1)
			g.restart_level()
			check.ok("full restart clears all progress", count == total and g.checkpoint == 0 and run.restart_section == 0 and run.score.splits.is_empty()
				and g.hud.clock.saved == 0 and g.run_time == 0.0 and g.hud.clock.split == "")
			await process_frame
	check.fact("courses_by_difficulty", levels)
	check.fact("lines_retried", saves)
	g.queue_free()
	await process_frame

func _over(g: Game, run: LevelRun, at: float) -> void:
	g.player.global_position = g.road.frame(at).origin + Vector3.UP * 22.0
	g.player.linear_velocity = Vector3.ZERO
	run.player_s = at
	g.player_s = at
	await physics_frame
	await physics_frame
