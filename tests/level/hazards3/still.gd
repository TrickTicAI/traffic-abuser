## Stills for looking at (not a test), the level bot plays a
## fixture on Standard in the real game while a camera of this script's
## frames the shot. tests/level/hazards3/still.sh runs it on a machine with
## no screen. Every frame carries an "AUTOMATED" mark and the plan clock.
##
##   --shot=roofdrum  fixtures/roof_drum.gd: the eye of a runner on the roof of
##                    the van behind c's tanker (one roof behind it), looking
##                    at the tanker while its drum rocks lit and then rolls
##                    across its roof and falls off. Stills: still-rock.png,
##                    still-roll.png (mid roof), still-off.png (falling off).
##   --shot=trench    fixtures/trench_edge.gd: a camera at a runner's eye on a
##                    roof in lane 2 coming up to the road end at 18 m/s (the
##                    bent rail ends, the lit cut walls, the far bank). Stills:
##                    still-lip-far.png (60 m out), still-lip.png (27 m),
##                    still-lip-close.png (12 m).
extends SceneTree

const LEVELS := {"roofdrum": "res://tests/level/hazards3/fixtures/roof_drum.gd", "trench": "res://tests/level/hazards3/fixtures/trench_edge.gd"}

var out := ""
var shot := "roofdrum"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--shot="):
			shot = a.substr(7)
	if out == "" or not LEVELS.has(shot):
		push_error("give --out=<folder> and --shot=roofdrum|trench")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	var game: Game = load("res://main.tscn").instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(LEVELS[shot], "standard")
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	bot.max_restarts = 0
	await physics_frame
	var run := game.course as LevelRun
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	label.position = Vector2(12, 686)
	layer.add_child(label)
	var cam := Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	cam.current = true
	var due := {}
	var frames := 30 * 14
	for i in frames:
		await process_frame
		if run == null or run.sim == null:
			run = game.course as LevelRun
			continue
		cam.current = true
		var what := ""
		if shot == "roofdrum":
			what = _roofdrum(run, cam, due)
		else:
			what = _trench(run, cam, i, due)
		for layer_node: Node in root.find_children("*", "CanvasLayer", true, false):
			if layer_node != layer:
				(layer_node as CanvasLayer).visible = false
		label.text = "AUTOMATED (level bot, seed 1; camera of the still script)  t %.2f s  %s" % [run.clock, what]
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if i % 6 == 0:
			image.save_png("%s/frame_%04d.png" % [out, i])
		for name: String in due.keys():
			if run.clock >= float(due[name]):
				image.save_png("%s/still-%s.png" % [out, name])
				print("STILL %s t %.2f s %s" % [name, run.clock, what])
				due[name] = INF
		if not due.is_empty() and due.values().all(func(t: float) -> bool: return is_inf(t)) and due.size() >= 3:
			break
	print("SHOT %s done" % shot)
	quit(0)

func _roofdrum(run: LevelRun, cam: Camera3D, due: Dictionary) -> String:
	var h: Dictionary = run.plan.hazards[0]
	var tanker := run.body_of("c_1#0")
	var van := run.body_of("c_2#0")
	if van != null and tanker != null:
		# The eye of a runner standing on the van's roof, looking at the tanker's roof ahead.
		var eye := van.global_transform * Vector3(0.4, 3.2 + 1.6, -1.0)
		var at := tanker.global_transform * Vector3(0.0, 3.4, 1.3)
		cam.look_at_from_position(eye, at, Vector3.UP)
	var win := LevelRoofDrum.window(run.sim, h)
	if win.is_empty():
		return "the drum rides strapped on the tanker"
	if due.is_empty():
		due["rock"] = float(win[0]) - 0.6
		due["roll"] = (float(win[0]) + float(win[1])) * 0.5
		due["off"] = float(win[1]) + 0.25
	if run.clock < float(win[0]):
		return "DRUM: strap snapped, rocking lit, rolls in %.1f s" % (float(win[0]) - run.clock)
	if run.clock < float(win[1]):
		return "DRUM rolls across the tanker's roof (roof swept)"
	return "DRUM off the roof"

func _trench(run: LevelRun, cam: Camera3D, frame: int, due: Dictionary) -> String:
	var gaps: Array = run.def.data.road.gaps
	if gaps.is_empty():
		return ""
	var from := float(gaps[0].from)
	# A runner's eye on a roof in lane 2 coming up to the road end at 18 m/s.
	var s := from - 95.0 + 18.0 * float(frame) / 30.0
	var x := run.def.lane_offset(2.0)
	var eye := run.road.frame(s, x).origin + Vector3.UP * 4.8
	var at := run.road.frame(s + 40.0, x).origin + Vector3.UP * 1.0
	cam.look_at_from_position(eye, at, Vector3.UP)
	if due.is_empty():
		due["lip-far"] = run.clock + 1.9
		due["lip"] = run.clock + 3.8
		due["lip-close"] = run.clock + 4.6
	return "MOVING CAMERA at 18 m/s, %.0f m to the road end" % (from - s)
