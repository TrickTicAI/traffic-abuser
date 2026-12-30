## Still pictures of a level looking BACK down the road from ahead of the
## runner, while the level bot plays it: what is behind the runner (a fire
## front, a chain of blasts) that the game's own camera never shows.
##   godot --fixed-fps 120 --path . --script res://tools/level/look_back.gd -- \
##       res://levels/w1/07_tanker_run.gd --out=<folder> [--at=12,16,20] [--seed=1] [--profile=safe] [--ahead=16] [--up=9]
## Writes <folder>/back_<seconds>.png for each run time in --at. Needs a
## display (tools/capture/setup.sh; run it under xvfb-run). Automated, and the
## pictures are not what a player sees: they are evidence of what is there.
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
	var out := String(args.get("out", "."))
	DirAccess.make_dir_recursive_absolute(out)
	var times: Array = []
	for t: String in String(args.get("at", "12,16,20,24,28")).split(","):
		times.append(float(t))
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(path, String(args.get("difficulty", "standard")))
	var bot := LevelBotRun.make_bot(game, int(args.get("seed", "1")), String(args.get("profile", LevelBot.SAFE)))
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 900.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF       # it jumps from picture to picture
	root.add_child(cam)
	var ahead := float(args.get("ahead", "16"))
	var up := float(args.get("up", "9"))
	root.disable_3d = true                      # nothing is drawn between the pictures
	var next := 0
	var ticks := 0
	while next < times.size() and ticks < 120 * 200 and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		if game.run_time + 0.05 < float(times[next]):
			continue
		root.disable_3d = false
		var s := game.player_s
		var at := game.road.frame(s + ahead).origin + Vector3.UP * up
		cam.global_position = at
		cam.look_at(game.road.frame(s - 40.0).origin + Vector3.UP * 2.0)
		cam.make_current()
		await process_frame
		await process_frame
		var file := "%s/back_%05.1f.png" % [out, float(times[next])]
		root.get_texture().get_image().save_png(file)
		var run := game.course as LevelRun
		var line := NAN
		for h: Dictionary in run.plan.hazards:
			if LevelCatalog.HAZARDS[String(h.type)].effect == "front":
				line = LevelFire.front_at(run.sim, String(h.id), run.clock)
		print("LOOK_BACK %s  run time %.2f s, level clock %.2f s, runner at %.0f m, fire front %s (AUTOMATED run, camera looking back)" % [
			file, game.run_time, run.clock, s, "none" if is_nan(line) else "at %.0f m, %.0f m behind the runner" % [line, s - line]])
		root.disable_3d = true
		next += 1
	quit(0)
