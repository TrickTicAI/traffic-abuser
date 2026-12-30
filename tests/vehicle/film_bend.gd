## A short film of the tight-bend physics, for a person to
## judge: a tanker, a van and an empty flatbed abreast at 27.5 m/s take two
## 45 m left-hand bends; a runner (the real Player, no input) stands on the
## van's roof; on the second bend the flatbed in the outer lane is warned
## (warn()) and 1.5 s later told to slide_wide(). Seen from a chase camera
## behind and above. The lean is drawn: the models roll, the hulls do not.
##
## With `-- --pov`: the runner's own eyes instead (the game's PlayerCamera),
## standing on the van through the first bend and the straight after it with
## a tanker leaning ahead in the same lane, an empty flatbed to the left and a
## van to the right; the view is turned with the van as a person would with
## the mouse (automated aim). 13 s, no slide.
##
## Not a test and not in the suite: run it under a display with Movie Maker,
## for example
##
##   godot --path . --resolution 1280x720 --fixed-fps 30 \
##       --write-movie /tmp/bend.avi --script res://tests/vehicle/film_bend.gd [-- --pov]
##
## (on a machine with no screen, under Xvfb with the lavapipe driver, as
## tools/record.sh does). Everything is automated; the picture says so.
extends SceneTree

const SPEED := 27.5
const SECONDS := 24.0
const ARC1 := 90.0                # where the bends start along the road
const ARC2 := 90.0 + 70.69 + 150.0
const SLIDE_AT := ARC2 + 15.0     # the flatbed's middle reaches this: slide_wide()
const WARN_AHEAD := 1.5           # seconds of warning before it

var road: Road
var traffic: Traffic
var tanker: Vehicle
var van: Vehicle
var flatbed: Vehicle
var player: Player
var camera: Camera3D
var caption: Label
var frame := 0
var cam_pos := Vector3.INF
var cam_look := Vector3.INF
var note := ""
var note_until := 0
var pov := false
var ahead: Vehicle
var eye: PlayerCamera

func _initialize() -> void:
	await process_frame
	pov = "--pov" in OS.get_cmdline_user_args()
	Tuning.pin(Tuning.default_preset())
	Controls.install()
	var world := Node3D.new()
	world.name = "Film"
	root.add_child(world)
	_scene(world)
	var path := RoadPath.new(Vector3.ZERO, 0.0, [{"straight": ARC1}, {"arc": 90.0, "radius": 45.0}, {"straight": 150.0},
		{"arc": 90.0, "radius": 45.0}, {"straight": 400.0}], "film")
	road = Road.new()
	world.add_child(road)
	road.setup(path, 3)
	traffic = Traffic.new()
	world.add_child(traffic)
	traffic.setup(road)
	if pov:
		van = traffic.spawn("van", 1, 0.0, SPEED)
		ahead = traffic.spawn("tanker", 1, 19.0, SPEED)
		flatbed = traffic.spawn("flatbed", 0, 9.0, SPEED)
		flatbed.clear_cargo()
		tanker = traffic.spawn("van", 2, 7.0, SPEED)
	else:
		tanker = traffic.spawn("tanker", 0, 0.0, SPEED)
		van = traffic.spawn("van", 1, 0.0, SPEED)
		flatbed = traffic.spawn("flatbed", 2, 0.0, SPEED)
		flatbed.clear_cargo()
	for i in 6:
		await physics_frame
	var spot := van.stand_point()
	player = Player.new()
	world.add_child(player)
	player.global_position = van.global_transform * (spot + Vector3.UP * 0.05)
	player.linear_velocity = van.velocity_at(van.global_transform * spot)
	player.kill_height = -1000.0
	if pov:
		eye = PlayerCamera.new()
		world.add_child(eye)
		eye.attach(player, _heading(van))
		eye.current = true
		_overlay()
		return
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = Player.RADIUS
	capsule.height = Player.HEIGHT
	body.mesh = capsule
	body.position = Vector3.UP * Player.HEIGHT * 0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.45, 0.1)
	m.emission_enabled = true
	m.emission = Color(0.6, 0.2, 0.0)
	body.material_override = m
	player.add_child(body)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.far = 3000.0
	world.add_child(camera)
	camera.current = true
	_overlay()

func _scene(world: Node3D) -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.35, 0.55, 0.85)
	mat.sky_horizon_color = Color(0.8, 0.82, 0.85)
	mat.ground_bottom_color = Color(0.25, 0.22, 0.2)
	mat.ground_horizon_color = Color(0.7, 0.68, 0.64)
	sky.sky_material = mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 250.0
	world.add_child(sun)
	# Far below the road (under the depth where Traffic removes a fallen
	# vehicle): a plain so the drop reads; it has no collision.
	var plain := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000.0, 4000.0)
	plain.mesh = pm
	plain.position = Vector3(0.0, -80.0, 0.0)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.38, 0.32)
	plain.material_override = gm
	world.add_child(plain)

func _overlay() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var tag := Label.new()
	tag.text = ("automated  |  the runner's eyes on a van, 45 m bend at 27.5 m/s; view turned with the van (automated aim)" if pov
		else "automated  |  vehicle physics: 45 m bends at 27.5 m/s, runner standing still on the van")
	tag.position = Vector2(14.0, 10.0)
	tag.add_theme_font_size_override("font_size", 18)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_outline_color", Color.BLACK)
	tag.add_theme_constant_override("outline_size", 6)
	layer.add_child(tag)
	caption = Label.new()
	caption.position = Vector2(14.0, 660.0)
	caption.add_theme_font_size_override("font_size", 22)
	caption.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	caption.add_theme_color_override("font_outline_color", Color.BLACK)
	caption.add_theme_constant_override("outline_size", 6)
	layer.add_child(caption)

func _physics_process(_dt: float) -> bool:
	if flatbed == null or pov:
		return false
	if is_instance_valid(flatbed) and not flatbed.sliding:
		if not flatbed.hazard and flatbed.s >= SLIDE_AT - SPEED * WARN_AHEAD:
			flatbed.warn()
			_say("flatbed: warn() (hazard on; the lamps are another card's)", 150)
		if flatbed.s >= SLIDE_AT:
			flatbed.slide_wide()
			_say("flatbed: slide_wide()", 210)
	return false

func _say(text: String, frames: int) -> void:
	note = text
	note_until = frame + frames

## A vehicle's heading as a camera yaw.
static func _heading(v: Vehicle) -> float:
	var f := -v.global_transform.basis.z
	return atan2(-f.x, -f.z)

func _process(_dt: float) -> bool:
	if pov:
		return _process_pov()
	if camera == null:
		return false
	frame += 1
	# The chase camera rides behind and above the van's place on the road.
	var s := van.s
	var behind := road.frame(s - 22.0, 1.5)
	var ahead := road.frame(s + 14.0, 1.5)
	var want_pos := behind.origin + Vector3.UP * 11.0
	var want_look := ahead.origin + Vector3.UP * 1.0
	if not cam_pos.is_finite():
		cam_pos = want_pos
		cam_look = want_look
	cam_pos = cam_pos.lerp(want_pos, 0.15)
	cam_look = cam_look.lerp(want_look, 0.2)
	camera.global_position = cam_pos
	camera.look_at(cam_look, Vector3.UP)
	var lean := "lean: tanker %+.1f°  van %+.1f°  flatbed %s" % [rad_to_deg(tanker.lean), rad_to_deg(van.lean),
		("%+.1f°" % rad_to_deg(flatbed.lean)) if is_instance_valid(flatbed) and not flatbed.sliding else ("sliding" if is_instance_valid(flatbed) else "gone (fell off the map)")]
	var rider := "runner on the van: %s" % ("standing" if player.on_ground and player.ground == van else ("on something else" if player.on_ground else "in the air"))
	caption.text = "%s   |   %s%s" % [lean, rider, ("\n" + note) if frame < note_until else ""]
	caption.position.y = 630.0 if frame < note_until else 660.0
	if frame >= int(SECONDS * 30.0):
		print("TA_RESULT {\"film\": \"bend\", \"frames\": %d}" % frame)
		quit()
	return false

func _process_pov() -> bool:
	if eye == null:
		return false
	frame += 1
	# A person keeps looking down the road: the view turns with the van, a
	# little down so the tanker's body and the road both show.
	eye.yaw = _heading(van)
	eye.pitch = deg_to_rad(-6.0)
	player.yaw = eye.yaw
	caption.text = "drawn lean: tanker ahead %+.1f°  van under you %+.1f°  |  runner: %s" % [rad_to_deg(ahead.lean), rad_to_deg(van.lean),
		"standing on the van" if player.on_ground and player.ground == van else ("on something else" if player.on_ground else "in the air")]
	if frame >= 13 * 30:
		print("TA_RESULT {\"film\": \"bend_pov\", \"frames\": %d}" % frame)
		quit()
	return false
