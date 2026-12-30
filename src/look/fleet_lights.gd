## The fleet's lights at night. The vehicle models carry named light parts;
## this makes them behave and read:
##  - head and tail lights and the sensor glow stronger than the model file says;
##  - brake lights show only while a vehicle slows or stands;
##  - indicators blink only on the side a vehicle is moving to, and on both
##    sides of one that is in trouble;
##  - each tail light gets its streak on the wet road.
## It reads the vehicles and never changes how they drive.
class_name FleetLights
extends Node

const BOOST := {"light_head": 2.2, "light_tail": 3.0, "light_brake": 1.5, "light_sensor": 1.4, "light_blink": 1.6, "body_marker": 2.0}
const BLINK_HZ := 1.5
const BRAKING := -1.2               # m/s²: slowing harder than this shows the brake lights
const SCAN_EVERY := 12              # frames between looks for new vehicles

var wet := true
var streak_strength := 0.5

var _known := {}                    # vehicle instance id -> {v, brake: [], blink_l: [], blink_r: [], speed, shown}
var _time := 0.0
var _frame := 0

static var _boosted := {}           # source material -> the stronger copy
static var _body_meshes := {}        # vehicle kind -> static paint batch
static var _streaks := {}           # vehicle kind -> the streak mesh of its lights
static var _streak_material: ShaderMaterial

## The fleet's bevelled lens, also used for roof and warning lights.
## Keep one copy of the mesh. Each signal controls its own material.
static var _lens: Mesh

static func lens(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	if _lens == null:
		var van := (load("res://assets/models/van.glb") as PackedScene).instantiate()
		_lens = (van.find_child("light_head_l", true, false) as MeshInstance3D).mesh
		van.free()
	var lamp := MeshInstance3D.new()
	lamp.mesh = _lens
	lamp.material_override = material
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.position = at
	if size.z > size.x:
		lamp.rotation.y = PI * 0.5
		size = Vector3(size.z, size.y, size.x)
	lamp.scale = size / _lens.get_aabb().size
	return lamp

## Look for vehicles not seen before and update the lights of the known ones.
func update(traffics: Array, dt: float) -> void:
	_time += dt
	# On WebGL, batch the first convoy before the loading screen draws
	# it. Otherwise it compiles a second set of shaders during play.
	if _frame % SCAN_EVERY == 0 or (OS.has_feature("web") and _known.is_empty()):
		for t: Variant in traffics:
			if not is_instance_valid(t):
				continue
			for v: Variant in (t as Node).get("vehicles"):
				if is_instance_valid(v) and not _known.has((v as Object).get_instance_id()):
					_adopt(v as Node3D)
	_frame += 1
	var blink := SignalPalette.blink(_time, BLINK_HZ)
	for id: int in _known.keys():
		var e: Dictionary = _known[id]
		if not is_instance_valid(e.v):
			_known.erase(id)
			continue
		var v: Node3D = e.v
		if bool(v.get("is_wreck")) and not e.has("smoking") and v is Vehicle:
			e.smoking = true
			var bounds := (v as Vehicle).hull.aabb
			var hood := Vector3(0.0, bounds.end.y * 0.65, bounds.position.z + 1.0)
			PortImpact.burst(v, v.global_transform * hood, PortImpact.Kind.WRECK)
		var speed := float(v.get("speed"))
		var accel := (speed - float(e.speed)) / maxf(dt, 0.0001)
		e.speed = speed
		e.slow = lerpf(float(e.slow), accel, clampf(dt * 6.0, 0.0, 1.0))
		var trouble := bool(v.get("hazard")) or bool(v.get("is_wreck"))
		# A distant stop line is an order, not a brake application. Let
		# the lights travel back through the queue as each driver slows.
		var braking := float(e.slow) < BRAKING or speed < 0.5
		var move := float(v.get("lane_target")) - float(v.get("lane_offset"))
		# The two-beat leave warning is distinct from an ordinary indicator.
		# The roof already carries the directional chase for a rider looking down.
		var flash := blink
		if v.has_meta("hold_warned"):
			var beat := fmod(_time, 0.60)
			flash = beat < 0.13 or (beat >= 0.20 and beat < 0.33)
		var state := (1 if braking else 0) | (2 if flash and (trouble or move < -0.05) else 0) | (4 if flash and (trouble or move > 0.05) else 0)
		if state == int(e.shown):
			continue
		e.shown = state
		for m: Node3D in e.brake:
			m.visible = state & 1 != 0
		for m: Node3D in e.blink_l:
			m.visible = state & 2 != 0
		for m: Node3D in e.blink_r:
			m.visible = state & 4 != 0

func _adopt(v: Node3D) -> void:
	var e := {"v": v, "brake": [], "blink_l": [], "blink_r": [], "speed": float(v.get("speed")), "slow": 0.0, "shown": -1}
	var visual := v.get("visual") as Node3D
	if visual != null:
		for n in visual.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var part := String(mi.name)
			# Leave the silhouette and signals, cull tiny rigid details.
			if OS.has_feature("web") and (part.begins_with("gear_") or part.begins_with("looks_")):
				mi.visibility_range_end = 100.0
			for prefix: String in BOOST:
				if part.begins_with(prefix):
					_boost(mi, float(BOOST[prefix]))
			if part.begins_with("light_brake"):
				(e.brake as Array).append(mi)
			elif part.begins_with("light_blink_l"):
				(e.blink_l as Array).append(mi)
			elif part.begins_with("light_blink_r"):
				(e.blink_r as Array).append(mi)
		if wet and v is Vehicle:
			_batch_body(visual, (v as Vehicle).kind)
			for item: Node3D in (v as Vehicle).cargo_visuals:
				_batch_body(item, item.scene_file_path)
		if wet:
			var mesh := _streak_mesh(String(v.get("kind")), v, visual)
			if mesh != null:
				var s := MeshInstance3D.new()
				s.name = "LightStreaks"
				s.mesh = mesh
				s.material_override = _material()
				s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				s.extra_cull_margin = 50.0
				v.add_child(s)
	_known[v.get_instance_id()] = e

## Only rigid parts directly under the model. Moving assemblies, lamps,
## textured surfaces and cargo keep their own transforms and materials.
static func _batch_body(visual: Node3D, kind: String) -> void:
	# Godot can wrap the Blender root in an extra scene node.
	if visual.get_child_count() == 1 and visual.get_child(0) is Node3D and not visual.get_child(0) is MeshInstance3D:
		visual = visual.get_child(0) as Node3D
	if visual.has_node("BodyPaint"):
		return
	var pieces: Array = []
	for child in visual.get_children():
		var mi := child as MeshInstance3D
		if mi == null or not mi.visible or mi.get_child_count() != 0:
			continue
		if not (mi.name.begins_with("body_") or mi.name.begins_with("gear_")):
			continue
		if mi.mesh.get_surface_count() != 1 or not DressKit.can_batch_paint(mi.get_active_material(0) as BaseMaterial3D):
			continue
		pieces.append({"mesh": mi.mesh, "xform": mi.transform})
		# The batch owns this rigid leaf's geometry now. Even hidden nodes
		# would inherit the vehicle's interpolated transform each tick.
		mi.free()
	if pieces.is_empty():
		return
	if not _body_meshes.has(kind):
		_body_meshes[kind] = DressKit.merged({"model": kind, "parts": pieces, "batch_paint": true})
	var body := MeshInstance3D.new()
	body.name = "BodyPaint"
	body.mesh = _body_meshes[kind]
	visual.add_child(body)

static func _boost(mi: MeshInstance3D, by: float) -> void:
	for i in mi.mesh.get_surface_count():
		var source := mi.get_active_material(i) as BaseMaterial3D
		if source == null or not source.emission_enabled:
			continue
		if not _boosted.has(source):
			var m := source.duplicate() as BaseMaterial3D
			m.emission_energy_multiplier = source.emission_energy_multiplier * by
			_boosted[source] = m
		mi.set_surface_override_material(i, _boosted[source])

func _material() -> ShaderMaterial:
	if _streak_material == null:
		_streak_material = ShaderMaterial.new()
		_streak_material.shader = load("res://src/look/streak.gdshader")
		_streak_material.set_shader_parameter("width", 0.45)
		_streak_material.set_shader_parameter("far", 150.0)
	_streak_material.set_shader_parameter("strength", streak_strength)
	return _streak_material

## One streak per tail light of a vehicle kind, in the vehicle's frame.
static func _streak_mesh(kind: String, v: Node3D, visual: Node3D) -> Mesh:
	if _streaks.has(kind):
		return _streaks[kind]
	var lights: Array = []
	var inv := v.global_transform.affine_inverse() if v.is_inside_tree() else Transform3D()
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var part := String(mi.name)
		# Tail lights only: a runner sees the fleet from behind, and a head light's white streak would wash the road out.
		if not part.begins_with("light_tail"):
			continue
		var colour := Color(1.0, 0.1, 0.06)
		var xf := (inv * mi.global_transform) if mi.is_inside_tree() else mi.transform
		var at := xf * mi.mesh.get_aabb().get_center()
		lights.append({"foot": Vector3(at.x, 0.0, at.z), "height": maxf(at.y, 0.3), "colour": colour, "strength": 1.0})
	_streaks[kind] = streak_mesh(lights)
	return _streaks[kind]

## The mesh streak.gdshader draws: [{foot, height, colour, strength, up (optional)}].
static func streak_mesh(lights: Array) -> Mesh:
	if lights.is_empty():
		return null
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var colours := PackedColorArray()
	var index := PackedInt32Array()
	for l: Dictionary in lights:
		var base := verts.size()
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			verts.append(l.foot)
			normals.append(l.get("up", Vector3.UP))
			uvs.append(c)
			uv2.append(Vector2(float(l.height), float(l.strength)))
			colours.append(l.colour)
		index.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
