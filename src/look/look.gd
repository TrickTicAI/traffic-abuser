## The look of the world in play: sky, fog, glow and light, the road's
## surface, rain, the fleet's lights and the scenery beside the road.
##
## Game makes one (Look.install) in place of its old grey sky, and calls
## dress(course) whenever a course has been built. Everything here is looks,
## with one exception: scenery the runner can touch gets its collision (see
## DressingBuild), the same at every quality.
##
## Which look: the level's world (LevelBuilder.look), World 1's for a course
## that names none. `mode` "off" gives the plain grey look and no scenery.
## How much of it: the "Scenery and lights" setting (WorldLook.QUALITY).
class_name Look
extends Node3D

var game: Node
var mode := ""
var quality_name := "medium"
var quality := {}
var kit := ""
var world := {}
var weather := "clear"
var course: Node3D
var dressing: Dressing
var built: DressingBuild
var lights: LightPool
var fleet: FleetLights
var rain: Rain
var environment: Environment
var sky_light: DirectionalLight3D

var _initial_msaa: Viewport.MSAA
var _settings: Object
var _world_env: WorldEnvironment
var _made: Array[Node] = []            # what dress() added under the course
var _traffics: Array = []

static var _dressings := {}            # level + difficulty + density -> Dressing (the same level is dressed once)

## Give `game` its look. `p_mode`: "" or "off". `p_quality`: "" for the setting.
static func install(p_game: Node, p_mode := "", p_quality := "", automated := false) -> Look:
	var l := Look.new()
	l.name = "Look"
	l.game = p_game
	l.mode = p_mode
	# An automated run uses the defaults, so a player's own settings never change a test or a capture.
	l._settings = GameSettings.new() if (automated or DisplayServer.get_name() == "headless") else GameSettings.shared()
	l.quality_name = p_quality if WorldLook.QUALITY.has(p_quality) else String(l._settings.get("look_quality"))
	l.quality = WorldLook.quality(l.quality_name)
	p_game.add_child(l)
	l._world_env = WorldEnvironment.new()
	l.add_child(l._world_env)
	l.sky_light = DirectionalLight3D.new()
	l.sky_light.name = "SkyLight"
	l.add_child(l.sky_light)
	l.lights = LightPool.new()
	l.lights.name = "Lights"
	l.add_child(l.lights)
	l._initial_msaa = l.get_viewport().msaa_3d
	l._set_world(WorldLook.PLAIN if p_mode == "off" else WorldLook.DEFAULT, "")
	l.lights.govern(p_game)
	if l._settings.has_signal("changed"):
		l._settings.connect("changed", l._on_settings_changed)
	return l

func _exit_tree() -> void:
	get_viewport().msaa_3d = _initial_msaa

## The hard cap on real lights at this quality with this renderer.
func light_cap() -> int:
	# Low uses the painted pools, warning lenses and wet-road streaks.
	# Avoid compiling dynamic light variants as each vehicle passes.
	if OS.has_feature("web") and quality_name == "low":
		return 0
	var cap := int(quality.lights)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		cap = mini(cap, WorldLook.COMPATIBILITY_LIGHTS)
	return cap

## Change the quality now (the settings screen does, through the setting).
func set_quality(name: String) -> void:
	if not WorldLook.QUALITY.has(name) or name == quality_name:
		return
	quality_name = name
	quality = WorldLook.quality(name)
	if course != null and is_instance_valid(course):
		dress(course)
	else:
		_set_world(kit, "")

func _on_settings_changed() -> void:
	set_quality(String(_settings.get("look_quality")))

# ---- the world: sky, fog, glow, light -----------------------------------------------------------

func _set_world(p_kit: String, named_weather: String) -> void:
	kit = p_kit
	if is_inside_tree():
		# Low keeps a native viewport. Avoid the multisample resolve on the
		# rain, glow and wet asphalt passes on older cards.
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if quality_name == "low" and kit == "night_port" else _initial_msaa
	world = WorldLook.of(kit)
	weather = WorldLook.weather(world, named_weather)
	# Keep the road, water and distant landmarks in view on every preset.
	# Smaller scenery has its own ranges, independent of the camera.
	var web_low := OS.has_feature("web") and quality_name == "low"
	if OS.has_feature("web"):
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			camera.far = 2000.0
	var env := Environment.new()
	var sky: Dictionary = world.get("sky", {})
	if sky.has("shader"):
		var m := ShaderMaterial.new()
		m.shader = load(String(sky.shader))
		if sky.has("picture"):
			m.set_shader_parameter("picture", load(String(sky.picture)))
			if web_low and kit == "night_port":
				var skyline := DressKit.piece("skyline")
				# Keep the skyline continuous behind the distant scenery.
				if not skyline.parts.is_empty():
					var card := (skyline.parts[0].mesh as Mesh).surface_get_material(0) as BaseMaterial3D
					if card != null and card.albedo_texture != null:
						m.set_shader_parameter("skyline", card.albedo_texture)
						m.set_shader_parameter("harbour", true)
		m.set_shader_parameter("energy", float(sky.get("energy", 1.0)))
		var sky_params: Dictionary = sky.get("params", {})
		for key: String in sky_params:
			m.set_shader_parameter(key, sky_params[key])
		var s := Sky.new()
		s.sky_material = m
		s.radiance_size = Sky.RADIANCE_SIZE_64
		s.process_mode = Sky.PROCESS_MODE_QUALITY
		env.background_mode = Environment.BG_SKY
		env.sky = s
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if bool(quality.sky_mirror) else Environment.REFLECTION_SOURCE_DISABLED
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = sky.get("colour", Color(0.42, 0.5, 0.6))
	var ambient: Dictionary = world.get("ambient", {})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient.get("colour", Color.WHITE)
	env.ambient_light_energy = float(ambient.get("energy", 0.5))
	var fog: Dictionary = world.get("fog", {})
	env.fog_enabled = not fog.is_empty()
	if env.fog_enabled:
		env.fog_light_color = fog.colour
		env.fog_density = float(fog.density)
		env.fog_sky_affect = float(fog.get("sky", 1.0))
	var glow: Dictionary = world.get("glow", {})
	env.glow_enabled = not web_low and not glow.is_empty()
	if env.glow_enabled:
		env.glow_intensity = float(glow.intensity) * float(quality.glow)
		env.glow_bloom = float(glow.bloom)
		env.glow_hdr_threshold = float(glow.threshold)
		env.glow_strength = float(glow.strength)
		# A world may weigh the glow's blur levels itself (tight ones give a small lamp a halo by day).
		var levels: Array = glow.get("levels", [])
		for i in levels.size():
			env.set_glow_level(i + 1, float(levels[i]))
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_white = 5.0
	env.tonemap_exposure = float(world.get("exposure", 1.0))
	# A world's colour grade, where the renderer tone-maps as Forward+ does (Compatibility's picture is
	# already the stronger one).
	var grade: Dictionary = world.get("grade", {})
	if not grade.is_empty() and RenderingServer.get_current_rendering_method() != "gl_compatibility":
		env.adjustment_enabled = true
		env.adjustment_saturation = float(grade.get("saturation", 1.0))
		env.adjustment_contrast = float(grade.get("contrast", 1.0))
	environment = env
	_world_env.environment = env
	var light: Dictionary = world.get("sky_light", {})
	sky_light.visible = not light.is_empty()
	if sky_light.visible:
		sky_light.rotation_degrees = light.turn
		sky_light.light_color = light.colour
		sky_light.light_energy = float(light.energy)
		sky_light.shadow_enabled = bool(quality.shadows) or kit == WorldLook.PLAIN
		sky_light.directional_shadow_max_distance = float(light.get("far", 110.0))
	lights.setup(light_cap() if world.has("lamp") else WorldLook.PLAIN_LIGHTS, int(quality.headlights), world)

# ---- a course -----------------------------------------------------------------------------------

## Dress a course that has just been built (again after a change of quality).
func dress(p_course: Node3D) -> void:
	Steps.run_all(dress_steps(p_course))

## dress() in steps (see Steps), for a caller that spreads it over frames (the
## menus' loading screen): the same work in the same order.
func dress_steps(p_course: Node3D) -> Array:
	return [_dress_world.bind(p_course)]

func _dress_world(p_course: Node3D) -> Array:
	for n in _made:
		if is_instance_valid(n):
			n.free()
	_made.clear()
	if rain != null and is_instance_valid(rain):
		rain.free()
	rain = null
	if fleet != null and is_instance_valid(fleet):
		fleet.free()
	fleet = null
	course = p_course
	dressing = null
	built = null
	var run := course as LevelRun
	var named: Dictionary = run.def.data.look if run != null else {}
	if course is InfiniteRun:
		named = {"kit": (course as InfiniteRun).sky}
	var want := WorldLook.PLAIN if mode == "off" else String(named.get("kit", ""))
	_set_world(want if want != "" else WorldLook.DEFAULT, String(named.get("weather", "")))
	lights.lamps.clear()
	if kit == WorldLook.PLAIN:
		return []
	var wet := weather == "rain" or weather == "wet"
	_surface(wet)
	if wet:
		rain = Rain.make(int(quality.rain), world.get("rain", {}))
		add_child(rain)
	fleet = FleetLights.new()
	fleet.name = "FleetLights"
	fleet.wet = wet
	fleet.streak_strength = float((world.get("lamp", {}) as Dictionary).get("streak", 0.5))
	add_child(fleet)
	if run != null and bool(world.get("dressing", false)):
		return _dress_level(run, wet)
	return []

## A streaming course can add pavement after the initial dress pass.
func apply_road_surface() -> void:
	_surface(weather in ["rain", "wet"])

## The road's surface: every road mesh of the course gets the world's road material.
func _surface(wet: bool) -> void:
	var spec: Dictionary = world.get("road", {})
	if spec.is_empty():
		return
	var m := ShaderMaterial.new()
	m.shader = load(String(spec.shader))
	m.set_shader_parameter("asphalt", load(String(spec.asphalt)))
	m.set_shader_parameter("wet", float(spec.get("wet", 1.0)) if wet else 0.0)
	for key: String in ["tint", "paint_glow"]:
		if spec.has(key):
			m.set_shader_parameter(key, spec[key])
	for n in course.find_children("RoadMesh", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = m

func _dress_level(run: LevelRun, wet: bool) -> Array:
	var density := float(quality.density)
	var key := "%s|%s|%d|%d|%.2f" % [run.def.data.id, run.difficulty, (run.def.data as Dictionary).hash(), (run.plan.hazards as Array).hash(), density]
	var steps: Array = []
	if not _dressings.has(key):
		var d := Dressing.begin(run, density)
		if run.web_scenery.has(quality_name):
			steps.append(WebLevel.apply_scenery.bind(d, run.web_scenery[quality_name]))
		else:
			steps = d.steps()
		steps.append(_keep_dressing.bind(key, d))
		if OS.has_feature("web"):
			steps.append(_prepare_models.bind(d))
	steps.append(_dress_place.bind(run, wet, key))
	return steps

## Mesh merging is the expensive part of the first placement. Cache one
## model per step so the loader can yield between different models.
static func _prepare_models(d: Dressing) -> Array:
	var steps: Array = []
	var seen := {}
	for p: Dictionary in d.placements:
		var key := [p.piece, p.lanes]
		if not seen.has(key):
			seen[key] = true
			steps.append(_merge_model.bind(String(p.piece), int(p.lanes)))
	return steps

static func _merge_model(piece: String, lanes: int) -> void:
	DressKit.merged(DressKit.piece(piece, lanes))

static func _keep_dressing(key: String, d: Dressing) -> void:
	_dressings[key] = d

func _dress_place(run: LevelRun, wet: bool, key: String) -> void:
	dressing = _dressings[key]
	dressing.run = run
	built = DressingBuild.make(dressing, float(quality.far))
	if OS.has_feature("web") and quality_name == "low" and kit == "night_port":
		var sky := environment.sky.sky_material as ShaderMaterial
		if sky.get_shader_parameter("harbour"):
			var water := ShaderMaterial.new()
			water.shader = preload("res://src/look/web_harbour.gdshader")
			water.set_shader_parameter("skyline", sky.get_shader_parameter("skyline"))
			water.set_shader_parameter("grain", load(String(world.road.asphalt)))
			(built.get_node("FarGround") as MeshInstance3D).material_override = water
	run.add_child(built)
	_made.append(built)
	# The level's own stand-ins give way: the marker posts, the grey deck under an
	# upper road, the grey block of a board that now hangs on a gantry, and the feel
	# layer's plain roadside posts where a course has them (scenery replaces them outright).
	var plain_roadside := run.find_child("Roadside", true, false)
	if plain_roadside != null and plain_roadside != built:
		plain_roadside.name = "RoadsideReplaced"
		plain_roadside.queue_free()
	var statics := run.get_node_or_null("Statics")
	if statics != null:
		for n in statics.get_children():
			var nm := String(n.name)
			if nm == "Posts" or nm.begins_with("Deck_"):
				(n as Node3D).visible = false
		for p: Dictionary in run.def.data.props:
			if String(p.type) != "sign":
				continue
			var id := String(p.id)
			var block := statics.get_node_or_null("Block_%d" % roundi(float(p.at))) as StaticBody3D
			var label := run.boards.get(id) as Label3D
			var on_gantry := dressing.boards.has(id)
			if block != null:
				# The gantry brings its own collision at the actual panel.
				# Never leave the plain beam across empty space below it.
				block.visible = not on_gantry
				block.collision_layer = 0 if on_gantry else Layers.STATIC_SAFE
			if on_gantry:
				var where: Dictionary = dressing.boards[id]
				if label != null:
					label.global_transform = where.xform
					label.pixel_size = minf(0.0058, float(where.width) * 0.92 / (maxf(float(label.text.length()), 1.0) * 55.0))
			elif block != null:
				# No gantry fits here: the board stays, as a dark beam with its lit text.
				for c in block.get_children():
					if c is MeshInstance3D:
						(c as MeshInstance3D).material_override = DressKit.plain(Color(0.05, 0.055, 0.065), 0.0)
	var lamps: Array[Dictionary] = []
	for l: Dictionary in dressing.lamps:
		lamps.append(l)
	lights.lamps = lamps
	if kit == "night_port":
		_port_signs(run)
	_road_glow(run, wet)
	_light_hazards()

## The port kit leaves two guide panels and a dot matrix blank. Fit type
## to the imported faces so the signs work on both widths of highway.
func _port_signs(run: LevelRun) -> void:
	for p: Dictionary in dressing.placements:
		if p.piece not in ["gantry", "gantry_cantilever"]:
			continue
		var info := DressKit.piece(p.piece, p.lanes)
		var remaining := run.finish_s - float(p.s)
		for part: Dictionary in info.parts:
			var message: String
			var ink := Color.WHITE
			match part.name:
				"body_reflective_green":
					message = run.title.to_upper()
				"body_reflective_blue":
					message = "%d-%d" % [run.def.data.world, run.def.data.index]
				"light_board":
					# Event-driven instructions always own their display.
					var reserved := false
					for prop: Dictionary in run.def.data.props:
						if dressing.boards.has(prop.id) and is_equal_approx(float(prop.at), float(p.s)):
							reserved = true
					if reserved or remaining <= 0.0:
						continue
					message = "FINISH  %d m" % roundi(remaining)
					ink = Color(1.0, 0.72, 0.16)
				_:
					continue
			var face: AABB = (part.xform as Transform3D) * (part.mesh as Mesh).get_aabb()
			var label := Label3D.new()
			label.name = "Guide_" + str(part.name)
			label.font = HudLayout.bold()
			label.font_size = 96
			label.text = message
			label.modulate = ink
			label.outline_size = 3
			var size := label.font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size)
			label.pixel_size = minf(face.size.x * 0.87 / maxf(1.0, size.x), face.size.y * 0.72 / maxf(1.0, size.y))
			var centre := face.get_center()
			centre.z = face.end.z + 0.025
			label.transform = p.xform * Transform3D(Basis(), centre)
			label.visibility_range_end = 170.0
			built.add_child(label)

## What the lamps do to the road without a light: a pool under each, and on a wet road its streak.
func _road_glow(run: LevelRun, wet: bool) -> void:
	var spec: Dictionary = world.get("lamp", {})
	var roads := {"main": run.road}
	for uid: String in run.uppers:
		roads[uid] = run.uppers[uid].road
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var streaks: Array = []
	var radius := 13.0
	for l: Dictionary in dressing.lamps:
		var road: Road = roads.get(String(l.road), run.road)
		var at: Vector3 = l.at
		var guess := float(l.s)
		if String(l.road) != "main":
			guess = (run.uppers[String(l.road)].geo as LevelUpper).upper_s(guess)
		var s := road.track_s(at, guess)
		var side := road.side_at(at, s)
		# The world's lamp colour (sodium orange in World 1), whatever the lens of the model.
		var colour: Color = spec.get("colour", l.get("colour", Color.WHITE))
		var height := at.y - road.path.point(s).y
		if height < 2.0 or absf(side) > road.half_width() + 6.0:
			continue
		streaks.append({"foot": road.frame(s, side).origin, "up": road.frame(s).basis.y, "height": height, "colour": colour, "strength": 1.0})
		# The pool: the road's own surface from edge to edge, six steps either way.
		var x0 := road.left_edge()
		var x1 := road.right_edge()
		var step := radius / 3.0
		for i in range(-3, 3):
			var a := s + float(i) * step
			var b := a + step
			if not road.has_surface(a) or not road.has_surface(b):
				continue
			var fa := road.frame(a)
			var fb := road.frame(b)
			var quad := [[fa, x0, a], [fb, x0, b], [fb, x1, b], [fa, x1, a]]
			for q: int in [0, 1, 2, 0, 2, 3]:
				var f: Transform3D = quad[q][0]
				st.set_color(colour)
				st.set_uv(Vector2(float(quad[q][1]) - side, float(quad[q][2]) - s))
				st.add_vertex(f * Vector3(float(quad[q][1]), 0.03, 0.0))
	var pools := MeshInstance3D.new()
	pools.name = "LampPools"
	pools.mesh = st.commit()
	var pm := ShaderMaterial.new()
	pm.shader = load("res://src/look/pool.gdshader")
	pm.set_shader_parameter("radius", radius)
	pm.set_shader_parameter("strength", float(spec.get("pool", 0.2)))
	pools.material_override = pm
	pools.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	built.add_child(pools)
	if wet and not streaks.is_empty():
		var sm := MeshInstance3D.new()
		sm.name = "LampStreaks"
		sm.mesh = FleetLights.streak_mesh(streaks)
		var m := ShaderMaterial.new()
		m.shader = load("res://src/look/streak.gdshader")
		m.set_shader_parameter("width", 0.9)
		# Distant lamps on successive spans used to add up to a single sheet of light.
		m.set_shader_parameter("far", 135.0)
		m.set_shader_parameter("strength", float(spec.get("streak", 0.5)) * 0.48)
		sm.material_override = m
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.extra_cull_margin = 60.0
		built.add_child(sm)

# ---- every frame --------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if course == null or not is_instance_valid(course):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	if rain != null:
		rain.follow(eye, dt)
	# A restart gives the course new traffic: ask it every frame.
	_traffics.clear()
	if course.get("traffic") != null:
		_traffics.append(course.get("traffic"))
	var run := course as LevelRun
	if run != null:
		for uid: String in run.uppers:
			_traffics.append(run.uppers[uid].traffic)
	var vehicles: Array = []
	for t: Variant in _traffics:
		if is_instance_valid(t):
			vehicles.append_array((t as Node).get("vehicles"))
	lights.update(eye, -cam.global_transform.basis.z, vehicles, dt)
	if fleet != null:
		fleet.update(_traffics, dt)
	if Engine.get_process_frames() % HAZARD_SCAN == 0:
		_light_hazards()

## At night a hazard must read without a lamp on it: its beams, arms and stripes glow a
## little, as reflective paint does (a copy of each of its materials; its warning lamps and
## whatever it changes itself are left alone). The same for a fixed structure the runner
## crosses on. Done again for whatever a restart rebuilt.
func _light_hazards() -> void:
	var run := course as LevelRun
	if run == null or kit == WorldLook.PLAIN:
		return
	var things: Array = []
	if run.hazards != null:
		things.append_array(run.hazards.list)
	things.append_array(run.fixtures.values())
	for thing: Variant in things:
		var node := thing as Node3D
		if node == null or not is_instance_valid(node) or node.has_meta("look_lit"):
			continue
		node.set_meta("look_lit", true)
		var lamps: Array = node.get("_lamps") if node.get("_lamps") != null else []
		var lift: Dictionary = world.get("hazard_glow", {})
		var plain := float(lift.get("plain", HAZARD_GLOW))
		var stripes := float(lift.get("stripes", STRIPE_GLOW))
		for n in node.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if lamps.has(mi) or mi.mesh == null:
				continue
			if mi.material_override != null:
				mi.material_override = _glowing(mi.material_override, plain, stripes)
			else:
				for i in mi.mesh.get_surface_count():
					mi.set_surface_override_material(i, _glowing(mi.get_active_material(i), plain, stripes))

static var _glow_copies := {}

## A copy of a plain material that also gives off its own colour, faintly (stripes more).
## How much is the world's ("hazard_glow"): World 1's night by default.
static func _glowing(source: Material, plain := HAZARD_GLOW, stripes := STRIPE_GLOW) -> Material:
	var base := source as BaseMaterial3D
	if base == null or base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return source
	if base.emission_enabled and base.emission_energy_multiplier >= plain:
		return source
	var key: Variant = source if plain == HAZARD_GLOW and stripes == STRIPE_GLOW else [source, plain, stripes]
	if not _glow_copies.has(key):
		var m := base.duplicate() as BaseMaterial3D
		m.emission_enabled = true
		if base.albedo_texture != null:
			m.emission = Color.BLACK
			m.emission_texture = base.albedo_texture
			m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
			m.emission_energy_multiplier = stripes
		else:
			m.emission = base.albedo_color
			m.emission_energy_multiplier = plain
		_glow_copies[key] = m
	return _glow_copies[key]

const HAZARD_GLOW := 0.45
const STRIPE_GLOW := 1.1
const HAZARD_SCAN := 30             # frames between looks for hazards a restart rebuilt

## What the look costs and holds, for reports and tests.
func report() -> Dictionary:
	return {"kit": kit, "world": int(world.get("world", 0)), "quality": quality_name, "weather": weather,
		"light_cap": light_cap(), "lights_on": lights.on(), "level_lights": lights.others, "lights_peak": lights.peak,
		"lamps": lights.lamps.size(), "dressing": built.stats if built != null else {},
		"missing_models": DressKit.missing_models()}
