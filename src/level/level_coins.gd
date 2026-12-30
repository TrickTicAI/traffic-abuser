## The level's coins in the world: fixed ones stand where the level put them,
## riding ones travel with their vehicle while it is physical and driving.
## The runner takes a coin by coming within reach of it.
class_name LevelCoins
extends Node3D

const REACH := 0.75               # metres from the runner's body
const MODEL := "res://assets/models/coin.glb"

var run: LevelRun
var _batch: MultiMesh
var _fixed := {}                  # fixed coin positions on the browser build
var nodes := {}                   # coin id -> Node3D
var places := {}                  # coin id -> Vector3 now (not present: out of the world)

static var _mesh: Mesh
static var _material: StandardMaterial3D

func _init(p_run: LevelRun) -> void:
	run = p_run
	name = "Coins"
	if OS.has_feature("web") and not run.def.data.coins.is_empty() and ResourceLoader.exists(MODEL):
		_batch = _coin_batch(run.def.data.coins.size())
	for c: Dictionary in run.def.data.coins:
		# Keep a transform for the magnet and each moving pickup. In the
		# browser the model itself is shared across all visible coins.
		var n := Node3D.new() if _batch != null else _make()
		n.name = String(c.id).replace(".", "_")
		n.visible = false
		if _batch != null and not c.has("flow"):
			_fixed[String(c.id)] = _place(c)
		add_child(n)
		nodes[String(c.id)] = n

## Show the coins that are not held, where they are now.
func reset(held: Array) -> void:
	update(null, held)

## Move riding coins, hide what is gone, and give `player` what they touch.
## Returns the ids taken this tick.
func update(player: Player, held: Array) -> Array[String]:
	var taken: Array[String] = []
	places.clear()
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	if player != null:
		var tall := Player.SLIDE_HEIGHT if player.sliding or player.crouched else Player.HEIGHT
		a = player.global_position + Vector3.UP * Player.RADIUS
		b = player.global_position + Vector3.UP * (tall - Player.RADIUS)
	for c: Dictionary in run.def.data.coins:
		var id := String(c.id)
		var n := nodes[id] as Node3D
		if held.has(id):
			n.visible = false
			continue
		var at: Vector3 = _fixed[id] if _fixed.has(id) else _place(c)
		n.visible = at.is_finite()
		if not n.visible:
			continue
		if _batch == null or n.global_position != at:
			n.global_position = at
		places[id] = at
		if player != null and player.alive and Geometry3D.get_closest_point_to_segment(at, a, b).distance_to(at) <= Player.RADIUS + REACH:
			taken.append(id)
			n.visible = false
	return taken

func _process(dt: float) -> void:
	var eye := Vector3.ZERO
	if _batch != null:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			eye = to_local(camera.global_position)
	var count := 0
	for id: String in nodes:
		var n: Node3D = nodes[id]
		n.rotate_y(dt * 3.0)
		if _batch != null and n.visible and eye.distance_squared_to(n.position) < 160.0 * 160.0:
			_batch.set_instance_transform(count, n.transform)
			count += 1
	if _batch != null:
		_batch.visible_instance_count = count

func _coin_batch(count: int) -> MultiMesh:
	var model := _make()
	var parts: Array = []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible:
			continue
		var xf := mi.transform
		var parent := mi.get_parent()
		while parent != model:
			xf = (parent as Node3D).transform * xf
			parent = parent.get_parent()
		parts.append({"mesh": mi.mesh, "xform": xf})
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = DressKit.merged({"model": "coin", "parts": parts})
	batch.instance_count = count
	batch.visible_instance_count = 0
	model.free()
	var display := MultiMeshInstance3D.new()
	display.multimesh = batch
	# Visible slots can reorder after a pickup. Each transform already
	# includes the spin for this frame, so never interpolate between slots.
	display.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(display)
	return batch

func _place(c: Dictionary) -> Vector3:
	if not c.has("flow"):
		var f := run.road.frame(float(c.at), float(c.side))
		return f.origin + f.basis.y * float(c.height)
	var body := run.body_of("%s#%d" % [c.flow, int(c.index)])
	if body == null or not is_instance_valid(body) or body.is_wreck:
		return Vector3.INF
	return body.global_transform * Vector3(float(c.side), float(c.height), -(body.half_length + float(c.ahead)))

func _make() -> Node3D:
	if ResourceLoader.exists(MODEL):
		return Collectible.make_visual(load(MODEL))
	if _mesh == null:
		var m := CylinderMesh.new()
		m.top_radius = 0.35
		m.bottom_radius = 0.35
		m.height = 0.08
		_mesh = m
		_material = StandardMaterial3D.new()
		_material.albedo_color = Color(1.0, 0.8, 0.15)
		_material.emission_enabled = true
		_material.emission = Color(1.0, 0.7, 0.1)
		_material.emission_energy_multiplier = 1.2
	var holder := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _material
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)      # the disc faces along the road
	holder.add_child(mi)
	return holder
