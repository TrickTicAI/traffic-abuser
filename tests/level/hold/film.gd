## Pictures of the hold working in the real game, for looking at (not a
## test): the hold fixture (fixtures/hold_road.gd) loaded in a Game on
## Standard, the runner standing idle on the start van (the "idle" bot: no
## input), and every frame saved as a PNG into --out. The van carries the
## runner for the hold (4.5 s), signals for 1.5 s (horn, hazard lights, the
## lit strip) and swerves off the road to the right with the runner on it.
## tests/level/hold/film.sh runs it on a machine with no screen.
##
##   --view=eye     the game's own first-person camera on the runner
##   --view=chase   a camera behind and above the start van, following it
##   --seconds=N    game seconds to film (default 9)
##   --look-plain   the plain grey world (no dressing); read by the Game itself
##   --hud          keep the game's HUD (the hold's ring beside the speed block)
## Every frame carries an "AUTOMATED" mark and the plan clock in its corner.
## Stills: still-roof-1s.png (1 s of roof time), still-roof-late.png
## (HOLD_TIME - 1 s), still-signal.png (the signal starts), still-signal-half.png
## (0.5 s into it), still-signal-1s.png, still-leave.png (the move), still-leave-1s.png.
extends SceneTree

const LEVEL := "res://tests/level/hold/fixtures/hold_road.gd"
const START := "start.start#0"

var out := ""
var view := "eye"
var seconds := 9.0
var hud := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--view="):
			view = a.substr(7)
		elif a == "--hud":
			hud = true
		elif a.begins_with("--seconds="):
			seconds = float(a.substr(10))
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
	game.load_level(LEVEL, "standard")
	await physics_frame
	game.call("_begin")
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
	var cam: Camera3D = null
	if view == "chase":
		cam = Camera3D.new()
		cam.fov = 65.0
		root.add_child(cam)
		cam.current = true
	var stills := {}
	var timed := false
	var hold := LevelHold.hold_time(run.plan)
	var roof_stills := {"roof-1s": 1.0, "roof-late": hold - 1.0}
	var frames := int(seconds * 30.0)
	for i in frames:
		await process_frame
		var v := run.sim.find(START)
		var o: Dictionary = v.get(LevelHold.ORDER, {})
		if not o.is_empty() and not timed:
			timed = true
			stills = {"signal": float(o.warn_t), "signal-half": float(o.warn_t) + 0.5, "signal-1s": float(o.warn_t) + 1.0, "leave": float(o.t), "leave-1s": float(o.t) + 1.0}
		var body := run.body_of(START)
		if cam != null and body != null:
			var f := run.road.frame(body.s, run.def.lane_offset(2.0))
			cam.look_at_from_position(f * Vector3(-7.0, 4.5, 14.0), body.global_position + Vector3.UP * 1.5, Vector3.UP)
		for layer_node: Node in root.find_children("*", "CanvasLayer", true, false) if not hud else []:
			if layer_node != layer:
				(layer_node as CanvasLayer).visible = false
		var state := "riding, roof %.1f s" % float(v.get(LevelHold.ROOF, 0.0))
		if not o.is_empty():
			state = "SIGNAL (leaves at %.1f s)" % float(o.t) if run.clock < float(o.t) else "LEAVING: swerves off"
		elif v.is_empty():
			state = "the van is gone"
		label.text = "AUTOMATED  t %.1f s  %s" % [run.clock, state]
		if i % 15 == 0:
			print("FRAME %04d %s t %.2f s %s runner %s" % [i, view, run.clock, state, "alive" if game.player.alive else "dead"])
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png("%s/frame_%04d.png" % [out, i])
		for name: String in stills.keys():
			if run.clock >= float(stills[name]):
				image.save_png("%s/still-%s.png" % [out, name])
				stills.erase(name)
		for name: String in roof_stills.keys():
			if o.is_empty() and float(v.get(LevelHold.ROOF, 0.0)) >= float(roof_stills[name]) - 0.001:
				image.save_png("%s/still-%s.png" % [out, name])
				print("STILL %s roof %.2f s plan %.2f s" % [name, float(v.get(LevelHold.ROOF, 0.0)), run.sim.time])
				roof_stills.erase(name)
	print("FILM %s %d frames, runner %s" % [view, frames, "alive" if game.player.alive else "dead: " + game.player.death_reason])
	quit(0)
