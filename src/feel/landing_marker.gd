## While the player is in the air: a ring on the first surface straight below
## the feet. On something safe it is a mint ring; on the road (anything on the
## deadly layer) it turns red with a cross; with nothing below (off the edge
## of the world) it hides and `surface` reads "nothing".
##
## The ray is cast each physics tick; the ring is drawn each frame from the
## hit body's interpolated transform, so it sits still on a moving roof.
class_name LandingMarker
extends Node3D

const RANGE := 80.0
const SAFE_COLOUR := Color(0.45, 1.0, 0.8)
const DEADLY_COLOUR := Color(1.0, 0.12, 0.08)

var active := false                   # airborne and something is below
var deadly := false                   # the surface below ends the attempt
var surface := ""                     # "vehicle", "safe", "road" or "nothing" ("" on the ground)
var hit_body: Object = null
var hit_point := Vector3.ZERO         # world, at the last physics tick
var _local_point := Vector3.ZERO      # in the hit body's frame
var _local_normal := Vector3.UP
var _ring: MeshInstance3D
var _cross: Node3D
var _safe_material: StandardMaterial3D
var _deadly_material: StandardMaterial3D
var _ray := PhysicsRayQueryParameters3D.new()

func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_safe_material = RoofEdges.material(SAFE_COLOUR)
	_safe_material.no_depth_test = false
	_deadly_material = RoofEdges.material(DEADLY_COLOUR)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.4
	torus.rings = 24
	torus.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.scale = Vector3(1.0, 0.15, 1.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_cross = Node3D.new()
	for a in [PI / 4.0, -PI / 4.0]:
		var bar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.7, 0.02, 0.09)
		bar.mesh = box
		bar.rotation.y = a
		bar.material_override = _deadly_material
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cross.add_child(bar)
	add_child(_cross)
	_ray.collision_mask = Layers.PLAYER_MASK
	visible = false

## Physics tick: find the surface under an airborne player.
func scan(player: Player) -> void:
	hit_body = null
	if player == null or not is_instance_valid(player) or not player.alive or player.on_ground:
		active = false
		deadly = false
		surface = ""
		return
	var feet := player.global_position
	_ray.from = feet + Vector3.UP * 0.1
	_ray.to = feet - Vector3.UP * RANGE
	_ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		active = false
		deadly = true
		surface = "nothing"
		return
	var body := hit.collider as CollisionObject3D
	active = true
	hit_body = body
	hit_point = hit.position
	deadly = (body.collision_layer & Layers.DEADLY) != 0
	surface = "road" if deadly else ("vehicle" if body is Vehicle else "safe")
	var inv := body.global_transform.affine_inverse()
	_local_point = inv * (hit.position as Vector3)
	_local_normal = (inv.basis * (hit.normal as Vector3)).normalized()

## Drawn frame: place the ring on the body below.
func place(height_above: float) -> void:
	if not active or hit_body == null or not is_instance_valid(hit_body):
		visible = false
		return
	var xf := (hit_body as Node3D).get_global_transform_interpolated()
	var n := (xf.basis * _local_normal).normalized()
	var at := xf * _local_point + n * 0.03
	var b := Basis(Quaternion(Vector3.UP, n))
	var grow := 1.0 + clampf(height_above, 0.0, 20.0) * 0.04
	global_transform = Transform3D(b * Basis.from_scale(Vector3(grow, 1.0, grow)), at)
	_ring.material_override = _deadly_material if deadly else _safe_material
	_cross.visible = deadly
	visible = true
