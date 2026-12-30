## Looking at a level without playing it (run flags, see docs/TESTING.md):
##
##   --look=fly      a camera flies along the road from the start to the gate
##                   while the level's traffic and hazards run; nobody plays.
##                   Record it with tools/record.sh.
##   --look=stills   with --bot=runner: saves a picture from the runner's eye
##                   the first time it stands on a roof past each of five
##                   places along the route (or --look-at=120,400,...), into
##                   --look-out=<folder>. Nothing is drawn between pictures.
##   --look=fly --look-pieces=name:ahead:right:up:turn,...
##                   no flight: each named model (assets/models) is stood on the
##                   road in turn at each --look-at place (right: metres right
##                   of the centre line; up: metres above the road; turn:
##                   degrees) and pictured from a trailer roof `ahead` metres
##                   before it, lifted as the look lifts a hazard, its lamps
##                   lit as a hazard lights them, with the traffic hidden;
##                   beside each picture a second one, the
##                   model's place enlarged three times. For checking that a
##                   hazard reads in a world's light. Into --look-out.
##
## All print a TA_LOOK line: what was drawn, and the software renderer's
## frame time and draw calls (a relative number, not a real card's).
class_name LookPreview
extends Node

const FLY_SPEED := 45.0
const FLY_HEIGHT := 6.8
const FLY_AHEAD := 80.0
const PLACES: Array[float] = [0.07, 0.29, 0.5, 0.71, 0.9]
const ROOF_EYE := 5.9               # a standing runner's eye on a trailer roof
const PIECE_FRAMES := 4
const ZOOM := 3
const ZOOM_SIZE := Vector2i(320, 180)

var game: Node
var mode := "fly"
var out := ""
var speed := FLY_SPEED
var places: Array[float] = []
var pieces: Array[PackedStringArray] = []
var s := 0.0
var end_s := 0.0
var camera: Camera3D

var quit_when_done := true          # a test flies a level and carries on
var done := false

var _next := 0
var _busy := false
var _saved: Array[String] = []
var _frames := 0
var _draws := 0.0
var _prims := 0.0
var _render_ms := 0.0

static func start(p_game: Node, args: Dictionary) -> LookPreview:
	var p := LookPreview.new()
	p.name = "LookPreview"
	p.game = p_game
	p.mode = String(args.look)
	p.out = String(args.get("look-out", "user://look"))
	p.speed = float(args.get("look-speed", str(FLY_SPEED)))
	for part in String(args.get("look-at", "")).split(",", false):
		p.places.append(float(part))
	for part in String(args.get("look-pieces", "")).split(",", false):
		p.pieces.append(part.split(":"))
	if not p.pieces.is_empty():
		p.mode = "pieces"
	p_game.add_child(p)
	return p

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var course: Node3D = game.get("course")
	var road: Road = game.get("road")
	var first := 0.0
	end_s = road.path.length
	var run := course as LevelRun
	if run != null:
		first = float(run.plan.sections[0].at) if not run.plan.sections.is_empty() else 0.0
		end_s = run.finish_s
	if places.is_empty():
		for f in PLACES:
			places.append(lerpf(first, end_s, f))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if mode != "fly":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	if mode == "stills":
		RenderingServer.render_loop_enabled = false
		return
	# Fly: nobody plays. The runner is put away and the level runs round the camera.
	s = first - 30.0
	end_s += 50.0
	camera = Camera3D.new()
	camera.fov = 78.0
	camera.far = 6000.0
	add_child(camera)
	camera.make_current()
	var player := game.get("player") as Node3D
	if player != null:
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
	(game.get("hud") as CanvasLayer).visible = false
	for n in course.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false          # the level's own score display: nobody is scoring
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = "Look preview: a camera flight, nobody is playing" if mode == "fly" else "Look preview: a model stood on the road, nobody is playing"
	label.add_theme_font_size_override("font_size", 16)
	label.modulate = Color(1, 1, 1, 0.7)
	label.position = Vector2(16, 12)
	layer.add_child(label)
	add_child(layer)
	PhysicsServer3D.set_active(true)
	_aim()

func _physics_process(dt: float) -> void:
	if done:
		return
	if mode == "stills":
		_stills()
		return
	var course: Node = game.get("course")
	if mode == "pieces":
		if course.has_method("watch"):
			course.call("watch", s, dt)
		_pieces()
		return
	s += speed * dt
	if course.has_method("watch"):
		course.call("watch", s, dt)
	if s >= end_s:
		_finish()

func _process(_dt: float) -> void:
	if mode == "fly" and camera != null:
		_aim()
		if not camera.current:
			camera.make_current()
	if RenderingServer.render_loop_enabled:
		var vp := get_viewport().get_viewport_rid()
		_frames += 1
		_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_render_ms += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.viewport_get_measured_render_time_gpu(vp)

func _aim() -> void:
	var road: Road = game.get("road")
	# A slow drift across the lanes, so the flight shows both sides.
	var side := sin(s * 0.006) * road.half_width() * 0.45
	var at := road.frame(clampf(s, road.from_s + 1.0, road.to_s - 1.0), side).origin + Vector3.UP * FLY_HEIGHT
	var to := road.frame(clampf(s + FLY_AHEAD, road.from_s + 1.0, road.to_s - 1.0), side * 0.4).origin + Vector3.UP * 3.0
	camera.global_transform = Transform3D(Basis(), at).looking_at(to, Vector3.UP)

## The next model at the next place: stood on the road, pictured from a roof, taken away.
func _pieces() -> void:
	if _busy:
		return
	if _next >= pieces.size() * places.size():
		_finish()
		return
	_busy = true
	var spec := pieces[_next % pieces.size()]
	var at_s := places[_next / pieces.size()]
	var road: Road = game.get("road")
	var ahead := float(spec[1]) if spec.size() > 1 else 150.0
	var right := float(spec[2]) if spec.size() > 2 else 0.0
	var up := float(spec[3]) if spec.size() > 3 else 0.0
	var turn := float(spec[4]) if spec.size() > 4 else 0.0
	var model := Hazard.model(spec[0])
	if model != null:
		(game.get("course") as Node3D).add_child(model)
		model.global_transform = road.frame(at_s, right) * Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), Vector3(0.0, up, 0.0))
		var look: Look = game.get("look")
		var lift: Dictionary = look.world.get("hazard_glow", {})
		for n in model.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var part := String(mi.name)
			if mi.mesh == null or part.begins_with("beam_") or part.begins_with("fx_"):
				continue
			if part.begins_with("light_"):
				# A warning lamp as the hazard code lights it (Hazard.lamp_material), not as the model rests.
				var rest := mi.get_active_material(0) as BaseMaterial3D
				if rest != null and rest.emission_enabled:
					mi.material_override = Hazard.lamp_material(rest.emission, true)
				continue
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, Look._glowing(mi.get_active_material(i), float(lift.get("plain", Look.HAZARD_GLOW)),
					float(lift.get("stripes", Look.STRIPE_GLOW))))
	# Where the model is on the screen: the middle of what it draws.
	var middle := road.frame(at_s, right).origin + Vector3.UP * (up + 2.0)
	if model != null:
		var box := AABB()
		var first := true
		for n in model.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var b := mi.global_transform * mi.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
		if not first:
			middle = box.get_center()
	for n in (game.get("course") as Node).find_children("*", "Vehicle", true, false):
		(n as Node3D).visible = false
	s = at_s - ahead
	var eye := road.frame(s, road.lane_offset(int(road.lanes * 0.5))).origin + Vector3.UP * ROOF_EYE
	camera.global_transform = Transform3D(Basis(), eye).looking_at(road.frame(at_s, 0.0).origin + Vector3.UP * 3.0, Vector3.UP)
	camera.make_current()
	for i in PIECE_FRAMES:
		await RenderingServer.frame_post_draw
	var stem := "%s/%s_%dm_at_%d" % [out, spec[0], roundi(ahead), roundi(at_s)]
	var path := stem + ".png"
	var image := get_viewport().get_texture().get_image()
	image.save_png(path)
	var on_screen := Vector2i(camera.unproject_position(middle))
	var size := image.get_size()
	var corner := (on_screen - ZOOM_SIZE / 2).clamp(Vector2i.ZERO, size - ZOOM_SIZE)
	var close := image.get_region(Rect2i(corner, ZOOM_SIZE))
	close.resize(ZOOM_SIZE.x * ZOOM, ZOOM_SIZE.y * ZOOM, Image.INTERPOLATE_NEAREST)
	close.save_png(stem + "_zoom.png")
	_saved.append("%s (%d m ahead%s)" % [path, roundi(ahead), "" if model != null else ", NO MODEL"])
	if model != null:
		model.queue_free()
	_next += 1
	_busy = false

func _stills() -> void:
	if _busy or _next >= places.size():
		return
	var player := game.get("player") as Node3D
	if player == null or int(game.get("state")) != 1:          # Game.State.RUNNING
		return
	if float(game.get("player_s")) < places[_next] or not bool(player.get("on_ground")):
		return
	_busy = true
	_shoot()

func _shoot() -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/still_%d.png" % [out, _next + 1]
	image.save_png(path)
	_saved.append("%s (at %d m)" % [path, roundi(float(game.get("player_s")))])
	RenderingServer.render_loop_enabled = false
	_next += 1
	_busy = false
	if _next >= places.size():
		_finish()

func _finish() -> void:
	if done:
		return
	done = true
	RenderingServer.render_loop_enabled = true
	var look: Look = game.get("look")
	var n := maxf(float(_frames), 1.0)
	print("TA_LOOK " + JSON.stringify({"mode": mode, "renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "frames": _frames, "draw_calls": snappedf(_draws / n, 0.1),
		"primitives": roundi(_prims / n), "render_ms": snappedf(_render_ms / n, 0.01), "stills": _saved,
		"look": look.report() if look != null else {}}))
	if quit_when_done:
		game.call("_quit")
