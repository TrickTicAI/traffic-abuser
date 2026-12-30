## Pictures of sideways moves in the real game, for looking at (not a test):
## the sideways fixture (fixtures/sideways_road.gd) loaded in a Game, the
## runner standing idle on the cluster's flatbed in lane 2, every frame saved
## as a PNG into --out. tests/level/sideways/film.sh runs it on a machine with
## no screen and makes the film. AUTOMATED: an idle bot, no player input.
##
##   --view=eye     the game's own first-person camera on the runner (on the flatbed's deck)
##   --view=chase   a camera behind and above the runner's flatbed, following it
##   --seconds=N    game seconds to film (default 22: past the off_map's fall)
## The game's captions and HUD are hidden; each frame carries an "AUTOMATED"
## mark and the plan's sideways events as they happen. The log has a FRAME
## line every half second and an EVENT line for each signal, move and off_map.
extends SceneTree

const LEVEL := "res://tests/level/sideways/fixtures/sideways_road.gd"

var out := ""
var view := "eye"
var seconds := 22.0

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
	label.position = Vector2(12, 640)
	layer.add_child(label)
	var cam: Camera3D = null
	if view == "chase":
		cam = Camera3D.new()
		cam.fov = 70.0
		root.add_child(cam)
		cam.current = true
	var said := "AUTOMATED (idle bot)"
	var seen := 0
	var frames := int(seconds * 30.0)
	for i in frames:
		await process_frame
		while seen < run.sim.log.size():
			var e: Dictionary = run.sim.log[seen]
			seen += 1
			if ["signal", "move", "off_map"].has(String(e.what)) and String(e.id).begins_with("c1_"):
				said = "AUTOMATED (idle bot)   %.1f s  %s %s: %s" % [float(e.t), e.what, e.id, e.why]
				print("EVENT %.2f s %s %s %s" % [float(e.t), e.what, e.id, e.why])
		label.text = said
		if cam != null:
			var f := run.road.frame(run.player_s - 62.0, run.def.lane_offset(2.0))
			cam.global_transform = Transform3D(f.basis, f.origin + f.basis.y * 22.0)
			cam.look_at(run.road.frame(run.player_s + 5.0, run.def.lane_offset(2.0)).origin, Vector3.UP)
		for layer_node: Node in root.find_children("*", "CanvasLayer", true, false):
			if layer_node != layer:
				(layer_node as CanvasLayer).visible = false
		if i % 15 == 0:
			print("FRAME %04d %s t %.2f s, runner %.0f m" % [i, view, run.clock, run.player_s])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/frame_%04d.png" % [out, i])
	print("FILM %s %d frames, runner %s, %.0f m along" % [view, frames, "alive" if game.player.alive else "dead: " + game.player.death_reason, run.player_s])
	quit(0)
