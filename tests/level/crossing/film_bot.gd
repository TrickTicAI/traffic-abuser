## Pictures of the level bot on the crossing-and-bend fixture
## (fixtures/cross_and_bend.gd) in the real dressed game, for looking at (not
## a test). Every frame is saved as a PNG into --out; film.sh (with
## FILM_BOT=1) runs it on a machine with no screen and makes the film.
##
##   --view=bot     the level bot (fast profile, seed 1, Standard) plays the
##                  whole level from the start in one take, seen through the
##                  game's own first-person camera
##   --view=late    no bot: the runner is PUT (a teleport) on the first cross
##                  van's roof on its approach and stays there: the rider's
##                  countdown, then the death the game shows (its banner is
##                  let through once the runner is dead)
##   --view=behind  the bot plays from checkpoint cp2 (on the slider), seen
##                  from a camera at a roof's eye height in the slider's lane
##                  BEHIND_M metres behind it, keeping pace with it until it
##                  slides (a camera, not a runner), then going on in its lane
##                  at the speed the slider had, as the roof behind would
##
## The game's captions and HUD are hidden (the rider's countdown, drawn by
## LevelCrossRun, stays); each frame carries only a small "automated" mark in
## its corner. What the frame shows goes to the log (FRAME lines). Stills are
## copied beside the frames (still-<name>.png), at the moments listed in
## STILLS for each view.
extends SceneTree

const LEVEL := "res://tests/level/crossing/fixtures/cross_and_bend.gd"
const CROSS := "x1_l#"
const SLIDER := "outer#0"
const LEADER := "lead#0"
const BEND_STILL_S := 560.0      # metres along: the runner on the escape, well into the bend
const BEHIND_M := 18.0
const EYE := 4.3                  # a runner's eye on a flatbed's cab roof
const STILLS := {
	"bot": "signal-75m, signal-held, cross-landing, cross-standing, step-off, leader-warning, slider-warning-own-roof, escape-jump, leader-step-out, leader-over-edge, step-out, bend-lean",
	"late": "end-posts-close, countdown-<n>, dead",
	"behind": "slider-warning-behind, step-out-behind",
}

var out := ""
var view := "bot"
var game: Game
var run: LevelRun
var frame_no := 0
var layer: CanvasLayer
var shots := {}                 # still name -> frame number it was taken at

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--view="):
			view = a.substr(7)
	if out == "" or not STILLS.has(view):
		push_error("give --out=<folder> and --view=bot|late|behind")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	game = load("res://main.tscn").instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	if view == "late":
		game.set_bot("idle")
	game.load_level(LEVEL, "standard")
	await physics_frame
	run = game.course as LevelRun
	layer = CanvasLayer.new()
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
	match view:
		"bot":
			await _bot_view()
		"late":
			await _late_view()
		"behind":
			await _behind_view()
	print("FILM %s %d frames, stills %s" % [view, frame_no, shots])
	quit(0)

## One frame: hide the game's captions (the countdown stays; the HUD too
## when `hud` is true), log what it shows, save it and any still due now.
func _frame(what: String, still := "", hud := false) -> void:
	for node: Node in root.find_children("*", "CanvasLayer", true, false):
		if node != layer and String(node.name) != "CrossDeadline":
			(node as CanvasLayer).visible = hud and node == game.hud
	if frame_no % 15 == 0:
		print("FRAME %04d %s t %.2f s, %.0f m along: %s" % [frame_no, view, run.clock, run.player_s, what])
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png("%s/frame_%04d.png" % [out, frame_no])
	if still != "" and not shots.has(still):
		image.save_png("%s/still-%s.png" % [out, still])
		shots[still] = frame_no
		print("STILL %s at frame %d, t %.2f s, %.1f m along" % [still, frame_no, run.clock, run.player_s])
	frame_no += 1

## The bot's whole run, first person.
func _bot_view() -> void:
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	bot.max_restarts = 0
	var c: Dictionary = LevelCrossing.list(run.def)[0]
	var near_edge := float(c.at) - LevelCrossing.cross_half(c)
	var seen := 0
	var due := {}                 # still name -> clock at which to take it
	var hooked: Vehicle = null
	var lead_hooked: Vehicle = null
	var lead := {"slid_frame": -1}  # set by the slide's handler (a lambda captures locals by value)
	var guard := 0
	while game.state != Game.State.FINISHED and not bot.stopped and guard < 30 * 75:
		guard += 1
		await process_frame
		for i in range(seen, bot.log.size()):
			var e: Dictionary = bot.log[i]
			if String(e.what) == "landed" and String(e.get("on", "")).begins_with(CROSS):
				due["cross-landing"] = run.clock
				due["cross-standing"] = run.clock + 0.8
			elif String(e.what) == "takeoff" and String(e.get("from", "")).begins_with(CROSS):
				due["step-off"] = run.clock + 0.15
			elif String(e.what) == "takeoff" and String(e.get("from", "")).begins_with(SLIDER) \
					and not String(e.get("to", "")).begins_with(SLIDER):
				due["escape-jump"] = run.clock + 0.3
		seen = bot.log.size()
		var b := run.body_of(SLIDER)
		if b != null and b != hooked:
			hooked = b
			hooked.warned.connect(func(_v: Vehicle) -> void: due["slider-warning-own-roof"] = run.clock)
			hooked.slid.connect(func(_v: Vehicle) -> void: due["step-out"] = run.clock + 0.6)
		if run.player_s >= near_edge - 75.0 and not shots.has("signal-75m"):
			due["signal-75m"] = run.clock
		# Held at the junction's near edge as a group arrives: the main board in the picture?
		var lit: bool = run.cross.lamp_lit("x1", "left")
		if lit and not shots.has("cross-landing") and run.player_s >= near_edge - 25.0:
			if not shots.has("signal-held"):
				due["signal-held"] = run.clock + 0.5
			var bar := run.cross.find_child("SignalBar", true, false) as Node3D
			var dg := bar.find_child("Diagram", true, false) as Node3D if bar != null else null
			if dg != null and frame_no % 3 == 0:
				print("BOARD frame %04d t %.2f s, %.1f m along, lamps lit: board middle %s" % [frame_no, run.clock, run.player_s,
					"in the picture" if _in_picture(dg.global_position) else "OUT of the picture"])
		# The van ahead in the outer lane: its warning, its step-out and its going
		# over the edge, and whether its body is inside the picture meanwhile.
		var lb := run.body_of(LEADER)
		if lb != null and lb != lead_hooked:
			lead_hooked = lb
			lead_hooked.warned.connect(func(_v: Vehicle) -> void: due["leader-warning"] = run.clock + 0.3)
			lead_hooked.slid.connect(func(_v: Vehicle) -> void:
				lead.slid_frame = frame_no
				due["leader-step-out"] = run.clock + 0.4
				due["leader-over-edge"] = run.clock + 1.1)
		if int(lead.slid_frame) >= 0 and frame_no <= int(lead.slid_frame) + 90:
			var inside := lead_hooked != null and is_instance_valid(lead_hooked) and _in_picture(lead_hooked.global_position)
			print("LEAD frame %04d t %.2f s %s, %.1f s after its slide" % [frame_no, run.clock, "in the picture" if inside else "out of the picture",
				float(frame_no - int(lead.slid_frame)) / 30.0])
		# Through the bend on the escape: the lane 1 traffic ahead.
		if run.player_s >= BEND_STILL_S and not shots.has("bend-lean"):
			due["bend-lean"] = run.clock
		var still := ""
		for name: String in due.keys():
			if run.clock >= float(due[name]) and not shots.has(name):
				still = name
				due.erase(name)
				break
		await _frame("on %s" % bot._ground_key(), still)
	for i in 45:
		await process_frame
		await _frame("finished %s" % (game.state == Game.State.FINISHED))

## Is world point `p` (a vehicle's middle) inside the current camera's picture?
func _in_picture(p: Vector3) -> bool:
	var cam := root.get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(p):
		return false
	var q := cam.unproject_position(p)
	return q.x >= 0.0 and q.y >= 0.0 and q.x <= 1280.0 and q.y <= 720.0

## A rider who stays on the cross van.
func _late_view() -> void:
	game.call("_begin")
	var placed := false
	var dead_frames := 0
	var guard := 0
	while guard < 30 * 60 and dead_frames < 75:
		guard += 1
		await process_frame
		if not placed:
			var van: Variant = run.cross.bodies().get(CROSS + "0", null) if run.cross != null else null
			if van != null and is_instance_valid(van) and float(run.cross.plan_front(CROSS + "0")) > -40.0:
				var v := van as Vehicle
				var stand := v.stand_point()
				game.player.global_position = v.global_transform * (stand + Vector3.UP * 0.05)
				game.player.linear_velocity = v.velocity_at(v.global_transform * stand)
				placed = true
				print("FILM late: the runner put on %s0's roof at t %.2f s (a teleport)" % [CROSS, run.clock])
			continue
		var still := ""
		# The tall red posts at the end of the stub, close: a second after the countdown's second segment goes.
		var xc: Dictionary = LevelCrossing.list(run.def)[0]
		var left := (LevelCrossing.exit_u(run.def, xc) - float(run.cross.plan_front(CROSS + "0"))) / float(LevelCrossing.streams(xc, run.difficulty)[0].speed)
		if left <= 1.0 and not shots.has("end-posts-close"):
			still = "end-posts-close"
		var shown: int = run.cross.deadline_shown
		if still == "" and shown > 0 and not shots.has("countdown-%d" % shown):
			still = "countdown-%d" % shown
		var dead := not game.player.alive
		if dead:
			dead_frames += 1
			if dead_frames == 20:
				still = "dead"
		await _frame("alive" if not dead else "dead: " + game.player.death_reason, still, dead)

## The slide seen from behind, from checkpoint cp2.
func _behind_view() -> void:
	await LevelBotRun.place_at(self, game, LevelBotRun.section_index(game, "cp2"))
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	bot.max_restarts = 0
	var cam := Camera3D.new()
	cam.fov = 75.0
	root.add_child(cam)
	cam.current = true
	var lane := run.def.lane_offset(3.0)
	var due := {}
	var hooked: Vehicle = null
	var cam_s := 0.0
	var pace := 0.0                 # m/s along the road, the slider's until it slides
	var st := {"slid": false}       # set by the slide's handler (a lambda captures locals by value)
	var after := 0
	var guard := 0
	while guard < 30 * 30 and after < 30 * 5:
		guard += 1
		await process_frame
		var b := run.body_of(SLIDER)
		if b != null and b != hooked:
			hooked = b
			hooked.warned.connect(func(_v: Vehicle) -> void: due["slider-warning-behind"] = run.clock + 0.5)
			hooked.slid.connect(func(_v: Vehicle) -> void:
				st.slid = true
				due["step-out-behind"] = run.clock + 0.7)
		if b != null and is_instance_valid(b) and not bool(st.slid):
			pace = lerpf(pace, (b.s - BEHIND_M - cam_s) * 30.0, 0.2) if cam_s > 0.0 else 0.0
			cam_s = b.s - BEHIND_M
		elif bool(st.slid):
			cam_s += pace / 30.0
			after += 1
		var f := run.road.frame(cam_s, lane)
		cam.global_transform = Transform3D(f.basis, f.origin + f.basis.y * EYE)
		cam.current = true
		var still := ""
		for name: String in due.keys():
			if run.clock >= float(due[name]) and not shots.has(name):
				still = name
				due.erase(name)
				break
		await _frame("camera %.1f m along in lane 3; slider %s" % [cam_s, "sliding" if bool(st.slid) else "in lane"], still)
