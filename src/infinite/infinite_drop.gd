## A drop follows a marked point on a roof or on the open road. The
## outside edge of the painted circle is the horizontal damage limit.
class_name InfiniteDrop
extends Node3D

const RADIUS := 1.5
const HEIGHT := 13.0
const LANES := ["LEFT", "CENTRE", "RIGHT"]

var elapsed := 0.0
var duration: float
var rock: bool
var object: Node3D
var half_height: float
var marker := Node3D.new()
var countdown: MeshInstance3D
var beam: MeshInstance3D

func _init(model: String, seconds: float) -> void:
	duration = seconds
	rock = model == "w2_boulder"
	half_height = RADIUS if rock else 0.77
	object = (load("res://assets/models/%s.glb" % model) as PackedScene).instantiate()
	add_child(object)
	object.position.y = HEIGHT + half_height
	add_child(marker)
	marker.position.y = 0.08
	var red := Color(1.0, 0.04, 0.015)
	var lit := Color(1.0, 0.81, 0.38)
	# The outer ring never changes size. The thin inside ring counts down.
	_ring(RADIUS, 0.18, red)
	countdown = _ring(RADIUS - 0.22, 0.08, lit)
	countdown.position.y = 0.03
	beam = _disc(0.045, red)
	beam.scale.y = HEIGHT
	beam.position.y = HEIGHT * 0.5
	var flash := _disc(RADIUS, Color(1.0, 0.025, 0.01, 0.30))
	flash.scale.y = 0.04

func _ring(radius: float, width: float, colour: Color) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = radius - width
	shape.outer_radius = radius
	shape.rings = 32
	shape.ring_segments = 8
	return _mesh(shape, colour)

func _disc(radius: float, colour: Color) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = 1.0
	shape.radial_segments = 32
	return _mesh(shape, colour)

func _mesh(shape: Mesh, colour: Color) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = shape
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visual.material_override = material
	marker.add_child(visual)
	return visual

## The runner's centre line must be inside the circle and the falling
## load must overlap the runner's height. No splash or truck-wide kill.
static func touches(feet: Vector3, height: float, bottom: float, size_y: float) -> bool:
	return Vector2(feet.x, feet.z).length_squared() <= RADIUS * RADIUS \
		and feet.y + height >= bottom and feet.y <= bottom + size_y

## Called once per physics tick through the impact, inclusive.
func advance(dt: float, feet: Vector3, height: float) -> bool:
	elapsed = minf(duration, elapsed + dt)
	var t := elapsed / duration
	var bottom := HEIGHT * (1.0 - t * t)
	object.position.y = bottom + half_height
	countdown.scale = Vector3.ONE * maxf(0.01, 1.0 - t)
	beam.scale.y = maxf(0.01, bottom)
	beam.position.y = bottom * 0.5
	return touches(feet, height, bottom, half_height * 2.0)

func impact() -> void:
	# Leave a short amber spark at the impact point. The object and
	# red warning disappear together the instant damage stops.
	object.hide()
	beam.hide()
	countdown.hide()
	for visual: MeshInstance3D in marker.get_children():
		(visual.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.62, 0.12, 0.6)
	var fade := create_tween()
	fade.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	fade.tween_property(marker, "scale", Vector3.ONE * 0.01, 0.20)
	fade.tween_callback(queue_free)
