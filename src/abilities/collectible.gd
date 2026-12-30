## One pickup in the world (a level's coins are LevelCoins): the model from assets/models and its
## `pickup` volume from the model's hull file (the box named "pickup" under
## "volumes"), as an Area3D on the pickups layer. It is taken when the
## runner's capsule reaches into that box; Collectibles asks every tick.
class_name Collectible
extends Area3D

const SPIN := 2.4                  # rad/s the model turns, for the eye only

var id := ""
var kind := ""                     # a pickup kind (AbilityData.PICKUPS)
var anchor := Callable()           # -> Vector3: where it belongs now (Vector3.INF: nowhere, out of the world)
var home := Vector3.ZERO           # ...when it has no anchor
var present := true                # in the world and not taken
var drawn := false                 # pulled off its place (nothing does this to a pickup today)
var centre := Vector3.ZERO         # the pickup volume, in this node's frame
var half := Vector3.ONE * 0.35
var model: Node3D

static var _volumes := {}          # model name -> {centre, half}
static var _scenes := {}

static func create(p_id: String, p_kind: String) -> Collectible:
	var c := Collectible.new()
	c.id = p_id
	c.kind = p_kind
	c.name = p_id.replace(".", "_").replace("/", "_")
	var model_name := String(AbilityData.PICKUPS[p_kind].model)
	var volume := volume_of(model_name)
	c.centre = volume.centre
	c.half = volume.half
	c.collision_layer = Layers.PICKUPS
	c.collision_mask = 0
	c.monitoring = false
	var shape := BoxShape3D.new()
	shape.size = c.half * 2.0
	var cs := CollisionShape3D.new()
	cs.name = "Pickup"
	cs.shape = shape
	cs.position = c.centre
	c.add_child(cs)
	if not _scenes.has(model_name):
		_scenes[model_name] = load("res://assets/models/%s.glb" % model_name)
	if _scenes[model_name] is PackedScene:
		c.model = make_visual(_scenes[model_name])
		c.model.name = "Model"
		c.add_child(c.model)
	return c

## Coin and pickup models include a flat projection under the item. Its
## fixed offset leaves a floating ring in jumps, gaps and magnet flights.
## Keep the actual token, including its own emissive and animated parts.
static func make_visual(scene: PackedScene) -> Node3D:
	var token := scene.instantiate() as Node3D
	var projection := token.find_child("fx_ring", true, false) as Node3D
	if projection != null:
		projection.hide()
	return token

## The box named "pickup" in a model's hull file: {centre, half}.
static func volume_of(model_name: String) -> Dictionary:
	if not _volumes.has(model_name):
		var out := {"centre": Vector3.ZERO, "half": Vector3.ONE * 0.35}
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/%s.hull.json" % model_name))
		if data is Dictionary:
			for v: Dictionary in (data as Dictionary).get("volumes", []):
				if String(v.get("name", "")) == "pickup":
					out.centre = Vector3(float(v.center[0]), float(v.center[1]), float(v.center[2]))
					out.half = Vector3(float(v.size[0]), float(v.size[1]), float(v.size[2])) * 0.5
		_volumes[model_name] = out
	return _volumes[model_name]

## Where it belongs right now (its anchor's place, or home).
func place() -> Vector3:
	return anchor.call() if anchor.is_valid() else home

## Show or hide it; hidden it cannot be taken.
func set_present(on: bool) -> void:
	present = on
	visible = on

## True when a capsule standing at `feet`, `height` tall, reaches into the volume.
func touches(feet: Vector3, height: float) -> bool:
	var inverse := global_transform.affine_inverse()
	var r := Player.RADIUS
	for i in 9:
		var q := inverse * (feet + Vector3.UP * lerpf(r, height - r, float(i) / 8.0)) - centre
		var d := q.abs() - half
		if Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length() <= r:
			return true
	return false

func _process(dt: float) -> void:
	if model != null and visible:
		model.rotate_y(SPIN * dt)
