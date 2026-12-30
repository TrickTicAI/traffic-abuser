## Pictures of the sweeping laser working in the real game, for looking at
## (not a test): the above-road fixture's "sweep" variant
## (fixtures/above_road.gd: a beam 4.0-4.4 m up sweeping from a post on the
## right across all three lanes; the start van and the cluster ahead drive
## through it) loaded in a Game on Standard, played by the level bot
## (LevelBot.FAST, input actions only), which jumps the beam on the start
## van's roof as it passes under the feet. Every frame is saved as a PNG into
## --out. tests/level/hazards3/film_above.sh runs it on a machine with no screen.
##
##   --view=chase   a camera behind and left of the start van, following it (default)
##   --view=eye     the game's own camera on the runner
##   --seconds=N    game seconds to film (default 13.5)
##   --look-plain   the plain grey world (no dressing); read by the Game itself
## Every frame carries an "AUTOMATED" mark, the plan clock and the laser's state.
## Stills: still-charge.png (the charge-up before the van's pass), still-hop.png
## (the bot presses jump), still-over.png (the beam under the feet).
extends SceneTree

const LEVEL := "res://tests/level/hazards3/fixtures/above_road.gd"
const FIXTURE := preload("res://tests/level/hazards3/fixtures/above_road.gd")
const START := "start.start#0"

var out := ""
var view := "chase"
var seconds := 13.5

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
	var h: Dictionary = run.plan.hazards[0]
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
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
	# The charge-up before the pass that meets the van, and the moment it is over the van.
	var w := LevelAbove.window(h, meet)
	var pass_start := float(w[0]) if not w.is_empty() else meet - 0.9
	var stills := {"charge": pass_start - float(h.warn) + 0.3, "over": meet + 0.25}
	var hop_seen := false
	var frames := int(seconds * 30.0)
	for i in frames:
		await process_frame
		var body := run.body_of(START)
		if cam != null and body != null:
			var f := run.road.frame(body.s, run.def.lane_offset(1.0))
			cam.look_at_from_position(f * Vector3(-6.0, 6.0, 13.0), body.global_position + Vector3.UP * 3.5 - f.basis.z * 6.0, Vector3.UP)
		for layer_node: Node in root.find_children("*", "CanvasLayer", true, false):
			if layer_node != layer:
				(layer_node as CanvasLayer).visible = false
		var st := run.sim.hazard_state(h, run.clock)
		var state := String({"off": "laser dark", "warn": "laser CHARGING", "active": "laser SWEEPING"}.get(st, st))
		if not hop_seen:
			for e: Dictionary in bot.log:
				if String(e.what) == "hop":
					hop_seen = true
					stills["hop"] = run.clock
		label.text = "AUTOMATED (level bot)  t %.1f s  %s  runner %s" % [run.clock, state, "alive" if game.player.alive else "dead"]
		if i % 15 == 0:
			print("FRAME %04d %s t %.2f s %s runner %s" % [i, view, run.clock, state, "alive" if game.player.alive else "dead"])
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png("%s/frame_%04d.png" % [out, i])
		for name: String in stills.keys():
			if run.clock >= float(stills[name]):
				image.save_png("%s/still-%s.png" % [out, name])
				stills.erase(name)
	print("FILM %s %d frames, bot hop %s, runner %s" % [view, frames, hop_seen, "alive" if game.player.alive else "dead: " + game.player.death_reason])
	quit(0)
