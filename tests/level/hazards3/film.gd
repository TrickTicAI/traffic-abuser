## Pictures of the bulldozer working in the real game, for looking at (not a
## test): the dozer fixture (fixtures/dozer_road.gd) loaded in a Game on
## Standard, the level bot playing (it leaps from van to van along the convoy
## in lane 3), while the bulldozer comes head-on down lane 2, stands lit for
## its warning and shoves the cluster aside into lane 1, one vehicle after
## another. Every frame is saved as a PNG into --out.
## tests/level/hazards3/film.sh runs it on a machine with no screen.
##
##   --view=eye     the game's own first-person camera on the runner
##   --view=chase   a camera behind, left of and above the runner; once the
##                  bulldozer is out, beside it down the road from its blade,
##                  looking at it, the cluster it shoves and the convoy going by
##   --seconds=N    game seconds to film (default 17)
##   --look-plain   the plain grey world (no dressing); read by the Game itself
## Every frame carries an "AUTOMATED" mark, the plan clock and what the
## bulldozer is doing. Stills: still-warn.png (it appears), still-shove-1.png
## (the first shove), still-shove-2.png, still-shove-3.png.
extends SceneTree

const LEVEL := "res://tests/level/hazards3/fixtures/dozer_road.gd"

var out := ""
var view := "chase"
var seconds := 17.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--view="):
			view = a.substr(7)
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
	game.load_level(LEVEL, "standard")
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
	var cam: Camera3D = null
	if view == "chase":
		cam = Camera3D.new()
		cam.fov = 62.0
		root.add_child(cam)
		cam.current = true
	var shoves := 0
	var seen := 0
	var warned := false
	var frames := int(seconds * 30.0)
	for i in frames:
		await process_frame
		if run == null or run.sim == null:
			run = game.course as LevelRun
			continue
		var what := "the bulldozer is not out yet"
		var h: Dictionary = run.plan.hazards[0]
		var tf := LevelBulldozer.fired_at(run.sim, h)
		if not is_nan(tf):
			var u := run.hazard_clock - tf
			what = "BULLDOZER: lit, horn, %.1f s to go" % (float(h.warn) - u) if u < float(h.warn) else "BULLDOZER drives head-on"
			if not warned:
				warned = true
				_still(root, out, "warn")
		while seen < run.sim.log.size():
			var e: Dictionary = run.sim.log[seen]
			seen += 1
			if String(e.what) == "shove":
				shoves += 1
				_still(root, out, "shove-%d" % shoves, 0.4)
		if shoves > 0:
			what += ", %d shoved aside" % shoves
		var p := game.player
		var blade := LevelBulldozer.blade_at(h, tf, run.hazard_clock)
		if cam != null and not is_nan(blade):
			# Beside the bulldozer, down the road from its blade: the cluster it
			# meets, the shoves into lane 1, the convoy and the runner going by in lane 3.
			var f := run.road.frame(blade - 34.0, run.def.lane_offset(1.0) - 6.0)
			var at := run.road.frame(blade - 4.0, run.def.lane_offset(2.0)).origin
			cam.look_at_from_position(f.origin + Vector3.UP * 11.0, at + Vector3.UP * 1.0, Vector3.UP)
		elif cam != null and p != null:
			var s := run.road.track_s(p.global_position, run.player_s)
			var f := run.road.frame(s - 16.0, run.def.lane_offset(1.0) - 3.0)
			var at := run.road.frame(s + 22.0, run.def.lane_offset(2.0)).origin
			cam.look_at_from_position(f.origin + Vector3.UP * 9.0, at + Vector3.UP * 1.0, Vector3.UP)
		for layer_node: Node in root.find_children("*", "CanvasLayer", true, false):
			if layer_node != layer:
				(layer_node as CanvasLayer).visible = false
		label.text = "AUTOMATED (level bot, seed 1)  t %.1f s  %s" % [run.clock, what]
		if i % 15 == 0:
			print("FRAME %04d %s t %.2f s %s runner %s" % [i, view, run.clock, what, "alive" if p != null and p.alive else "dead"])
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png("%s/frame_%04d.png" % [out, i])
		for name: String in _due.keys():
			if run.clock >= float(_due[name]):
				image.save_png("%s/still-%s.png" % [out, name])
				_due.erase(name)
		if _now_due != "":
			_due[_now_due] = run.clock + _now_delay
			_now_due = ""
	var r := bot.result()
	print("FILM %s %d frames, %d shoves, bot finished %s deaths %d" % [view, frames, shoves, r.finished, int(r.deaths)])
	quit(0)

var _due := {}
var _now_due := ""
var _now_delay := 0.0

func _still(_root: Node, _out: String, name: String, delay := 0.0) -> void:
	_now_due = name
	_now_delay = delay
