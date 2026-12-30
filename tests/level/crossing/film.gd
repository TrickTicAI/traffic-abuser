## Pictures of a crossing working in the real game, for looking at (not a
## test): the film fixture (fixtures/run_film.gd) loaded in a Game, the
## runner standing idle on the start van at traffic speed, and every frame
## saved as a PNG into --out. tests/level/crossing/film.sh runs it on a
## machine with no screen and makes the film.
##
##   --view=eye     the game's own first-person camera on the runner (on a roof, at its eye height)
##   --view=above   a fixed camera high over the junction, looking down the main road
##   --view=signal  a camera at a van roof's eye height in lane 2 that is `warn`
##                  seconds at 25 m/s before the junction when a side's lamps
##                  come on (two passes, one for each group), moving at 25 m/s
##                  up to 15 m before the junction: what a runner who would
##                  meet the group sees of the signal (a camera, not a runner)
##   --view=ride    the runner is PUT (a teleport) on the roof of the left
##                  group's van on its approach and rides it across: the lit
##                  roof edges, the rider's countdown, and the end at the line
##   --dry          World 2's look (fixtures/run_film_dry.gd: dry_run, canyon_floor)
##   --slide        the slide fixture (fixtures/slide_bend.gd, with --dry
##                  slide_bend_dry.gd) instead: the runner on lane 2's flatbed
##                  through the bend where lane 3's flatbed slides wide (eye and
##                  above views; the roof stills count to the slide's opening)
##   --seconds=N    game seconds to film (default 20; 22 for the eye view)
##   --look-plain   the plain grey world (no dressing); read by the Game itself
## The game's captions and HUD are hidden (the rider's countdown, drawn by
## LevelCrossRun, stays); each frame carries only a small "automated" mark in
## its corner. What the frame shows (time, lamps, distance) goes to the log. Stills are copied
## beside the frames: still-roof-<60|40|20>m.png (the eye view as the runner
## is that far before the junction's near edge) and still-lamps-<side>-on.png,
## -1s.png (the moment a side's lamps come on, and one second later).
extends SceneTree

const LEVEL := "res://tests/level/crossing/fixtures/run_film.gd"
const LEVEL_DRY := "res://tests/level/crossing/fixtures/run_film_dry.gd"
const EYE := 4.82                 # a runner's eye on a van roof (Dressing.EYES)
const SPEED := 25.0

var out := ""
var view := "eye"
var seconds := 0.0
var dry := false
var slide := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--view="):
			view = a.substr(7)
		elif a.begins_with("--seconds="):
			seconds = float(a.substr(10))
		elif a == "--dry":
			dry = true
		elif a == "--slide":
			slide = true
	if out == "":
		push_error("give --out=<folder>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	var game: Game = load("res://main.tscn").instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.set_bot("idle")
	var level := LEVEL_DRY if dry else LEVEL
	if slide:
		level = "res://tests/level/crossing/fixtures/slide_bend%s.gd" % ("_dry" if dry else "")
	game.load_level(level, "standard")
	await physics_frame
	game.call("_begin")
	var run := game.course as LevelRun
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	label.position = Vector2(12, 694)
	label.text = "automated"
	layer.add_child(label)
	var c: Dictionary = {"id": "x1", "at": 0.0, "lanes": 2, "flows": []}
	if not LevelCrossing.list(run.def).is_empty():
		c = LevelCrossing.list(run.def)[0]
	var near_edge := float(c.at) - LevelCrossing.cross_half(c)
	if slide:
		var o: Dictionary = LevelCrossRun.slide_openings(run)[0]
		near_edge = float(o.s0)
		c = {"id": "x1", "at": (float(o.s0) + float(o.s1)) * 0.5, "lanes": 2, "flows": []}
	var warn := float(c.get("warn", LevelCrossing.DEFAULT_WARN))
	# The moments each side's lamps come on, from the plan.
	var on_at: Array = []
	for st: Dictionary in LevelCrossing.streams(c, run.difficulty):
		on_at.append([LevelCrossing.arrival(st, 0, 0) - warn, "left" if LevelCrossing.dir_of(st) > 0.0 else "right"])
	on_at.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var sig_cam: Camera3D = null
	if seconds <= 0.0:
		seconds = 22.0 if view == "eye" else (14.0 if view == "ride" else 20.0)
	if view == "signal":
		sig_cam = Camera3D.new()
		sig_cam.fov = 75.0
		root.add_child(sig_cam)
		sig_cam.current = true
	if view == "above":
		var f := run.road.frame(float(c.at))
		var cam := Camera3D.new()
		cam.fov = 60.0
		root.add_child(cam)
		# Behind and high over the main road before the crossing, looking at the junction.
		var eye := f * Vector3(-12.0, 48.0, 70.0)
		cam.look_at_from_position(eye, f * Vector3(0.0, 0.0, -10.0), Vector3.UP)
		cam.current = true
	var frames := int(seconds * 30.0)
	var roof_left: Array = [60.0, 40.0, 20.0] if view == "eye" else []
	var placed := false
	var counted := {}
	var stills := {}                # still name -> clock at which to take it
	for o: Array in on_at:
		stills["lamps-%s-on" % o[1]] = float(o[0])
		stills["lamps-%s-1s" % o[1]] = float(o[0]) + 1.0
	for i in frames:
		await process_frame
		var lit := []
		if run.cross != null and not slide:
			for side: String in ["left", "right"]:
				if run.cross.lamp_lit("x1", side):
					lit.append(side)
		if view == "ride" and not placed and run.cross != null:
			var van: Variant = run.cross.bodies().get("xa#1", null)
			if van != null and is_instance_valid(van) and float(run.cross.plan_front("xa#1")) > -70.0:
				var v := van as Vehicle
				var stand := v.stand_point()
				game.player.global_position = v.global_transform * (stand + Vector3.UP * 0.05)
				game.player.linear_velocity = v.velocity_at(v.global_transform * stand)
				placed = true
				print("FILM ride: the runner put on xa#1's roof at t %.2f s (a teleport)" % run.clock)
		if sig_cam != null:
			# The pass of the next lamp-on moment (or the one under way): warn x 25 m before the near edge then.
			var t_on := float(on_at[-1][0])
			for o: Array in on_at:
				if run.clock < float(o[0]) + 2.5:
					t_on = float(o[0])
					break
			var s := minf(near_edge - SPEED * warn - SPEED * (t_on - run.clock), near_edge - 15.0)
			var f := run.road.frame(s, run.def.lane_offset(2.0))
			sig_cam.global_transform = Transform3D(f.basis, f.origin + f.basis.y * EYE)
		var cam_s := run.player_s
		var where := ""
		if sig_cam != null:
			cam_s = run.road.track_s(sig_cam.global_position, run.player_s)
		var before := near_edge - cam_s
		if view != "above":
			where = "  %.0f m before the junction" % before if before > 0.0 else "  past the junction"
		for layer_node: Node in root.find_children("*", "CanvasLayer", true, false):
			if layer_node != layer and String(layer_node.name) != "CrossDeadline":
				(layer_node as CanvasLayer).visible = false
		if i % 15 == 0:
			print("FRAME %04d %s view%s %s t %.2f s lamps: %s" % [i, view, where, "dry_run" if dry else "night_port", run.clock, ", ".join(lit) if not lit.is_empty() else "off"])
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png("%s/frame_%04d.png" % [out, i])
		if view == "eye" and not roof_left.is_empty() and before <= float(roof_left[0]):
			image.save_png("%s/still-roof-%dm.png" % [out, int(roof_left[0])])
			roof_left.pop_front()
		if view == "ride" and run.cross != null and run.cross.deadline_shown > 0 and not counted.has(run.cross.deadline_shown):
			counted[run.cross.deadline_shown] = true
			image.save_png("%s/still-countdown-%d.png" % [out, run.cross.deadline_shown])
		for name: String in stills.keys():
			if run.clock >= float(stills[name]):
				image.save_png("%s/still-%s.png" % [out, name])
				stills.erase(name)
	print("FILM %s %d frames, runner %s, %.0f m along" % [view, frames, "alive" if game.player.alive else "dead: " + game.player.death_reason, run.player_s])
	quit(0)
