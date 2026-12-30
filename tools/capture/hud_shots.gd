## Screenshots of the HUD with every element on screen at once (the worst
## case of tests/hud_layout.gd: a two-line subtitle, three call-outs, the death
## banner with the retry strip, or the finish with the result line, the hint,
## all three ability tiles cooling), over a real level played by the runner bot
## (automated), at the window's size. Run it under a display (tools/capture/hud-shots.sh
## does, under Xvfb, at every resolution):
##
##   godot --path . --resolution 1920x1080 --script res://tools/capture/hud_shots.gd -- \
##       --out=/tmp/shots --level=res://levels/w1/01_clock_in.gd --scale=0.8,1.0,1.3 --seconds=9 [--case=plain,death,finish,ready]
##
## Writes <out>/hud_<window W>x<H>_<scale>_<case>.png (the HUD's canvas is the
## project's 1280x720 base stretched with aspect expand). "plain" adds nothing: the HUD as
## the bot's run has it at that moment.
extends SceneTree

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var out := String(args.get("out", "/tmp/hud-shots"))
	DirAccess.make_dir_recursive_absolute(out)
	var cases := String(args.get("case", "plain,death,finish,ready")).split(",")
	var scales := String(args.get("scale", "1.0")).split(",")
	await process_frame
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(String(args.get("level", "res://levels/w1/01_clock_in.gd")), "standard")
	game.automated = true
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	# Game time, not frames: a large window renders slowly on a CPU driver.
	var seconds := float(args.get("seconds", "9"))
	while game.run_time < seconds and not bot.stopped and game.state != Game.State.FINISHED:
		await process_frame
	var size := root.get_visible_rect().size
	game.set_paused(true)
	for sc: String in scales:
		var s := float(sc)
		HudLayout.scale_override = s
		for c: String in cases:
			if c != "plain":
				_worst(game, c)
			for i in 3:
				await process_frame
			var img := root.get_texture().get_image()
			var win := DisplayServer.window_get_size()
			var file := "%s/hud_%dx%d_%.1f_%s.png" % [out, win.x, win.y, s, c]
			img.save_png(file)
			print("HUD_SHOT ", file)
	quit()

func _worst(game: Game, scenario: String) -> void:
	var hud := game.hud
	var level: LevelHud = game.course.get("hud") if game.course != null and "hud" in game.course else null
	var narrator: Narrator = game.feel.audio.narrator if game.feel != null and game.feel.get("audio") != null else null
	var strip := root.get_node_or_null("ShotStrip/DeathStrip") as DeathStrip
	if strip == null:
		var layer := CanvasLayer.new()
		layer.name = "ShotStrip"
		layer.layer = 15
		root.add_child(layer)
		strip = DeathStrip.new()
		layer.add_child(strip)
	hud.clear_attempt()
	strip.visible = false
	hud.show_run(83.45, 14.2, 39.5, 4, "Double Decker", true, "Custom")
	hud.set_double_jump(false, true)
	hud.show_split(2, 61.87, 0.44)
	hud.show_state("", "Move to start.   WASD run   Space jump (again in the air: double jump; at a truck's side: wall kick)   Ctrl or C slide   R retry   Backspace restart the run   Esc settings" if scenario == "ready" else "R retry   Backspace restart the run   Esc settings")
	if level != null:
		level.clear()
		level.show_score(148705, 4, 17, 20, {"stars": 3, "seconds_left": 12.4})
		level.show_trick("wreck_surf", 1000, 5)
		level.show_trick("slide_jump", 250, 5)
		level.show_trick("long_jump", 850, 5)
	hud.set_score_flow(4, 5)
	if narrator != null:
		narrator._show_subtitle("dispatch" if scenario == "finish" else "spectator",
			"Everything's falling and nothing has stopped. Run on what's left. The refinery's coming apart. It's still sending trucks through.", narrator.time + 30.0)
	game.ability_hud.abilities = null
	game.ability_hud.tiles = {
		"ability": {"id": "spring_heels", "title": "Spring Heels", "state": "cooling", "left": 3.8, "total": 6.0, "charges": 0, "max_charges": 0},
		"tool": {"id": "pulse_launcher", "title": "Pulse Launcher", "state": "spent", "left": 2.4, "total": 4.0, "charges": 0, "max_charges": 3},
		"pickup": {"id": "coin_magnet", "title": "Coin Magnet", "state": "cooling", "left": 9.8, "total": 10.0, "charges": 0, "max_charges": 0},
	}
	game.ability_hud.effects_text = "SLOW MOTION 2.3   COIN MAGNET 9.8   SHIELD 5.1"
	match scenario:
		"death":
			hud.show_death("CRUSHED", "thrown by a wrecked tanker")
			strip.show_failure(0.62, {"stars": 3, "seconds": 12.42}, true, "R", "Backspace")
		"finish":
			hud.show_finish(83.45, 84.12, "Custom")
			if level != null:
				level.show_result({"stars": 3, "score": 148705, "rank": "S", "coins": range(17), "coins_in_level": 20, "automated": true}, {"new_best_time": true})
