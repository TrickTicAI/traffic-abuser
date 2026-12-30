## A cloud of dust thrown up out of a road gap where a truck came down short
## of the far side (LevelFlight): the fall happens below the lip, out of sight
## of a runner behind it, so the cloud is what the runner sees. It rises well
## over the lip and fades. Looks only, stepped on physics ticks.
class_name LevelDust
extends Node3D

## Seconds a cloud lasts.
const LIFE := 4.0
## Metres the cloud's puffs grow to: across the road (it stays about its own
## lane, so it never swallows a runner flying over the next one) and up and
## along it; and how high the cloud rises.
const ACROSS := 9.0
const SIZE := 13.0
const RISE := 18.0
## Metres from the camera inside which the cloud is see-through.
const CLEAR_NEAR := 10.0
const COLOR := Color(0.62, 0.44, 0.3)      # darker than the dawn sky, lit at night by its own glow

var _t := 0.0
var _puffs: Array[MeshInstance3D] = []
var _mat: StandardMaterial3D

## A cloud at `at` (world), under `parent`, lined up with the road's frame `road`.
static func puff(parent: Node, at: Vector3, road: Basis) -> LevelDust:
	var d := LevelDust.new()
	d.name = "Dust"
	parent.add_child(d)
	d.global_transform = Transform3D(road.orthonormalized(), at)
	d._mat = StandardMaterial3D.new()
	d._mat.albedo_color = COLOR
	d._mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d._mat.emission_enabled = true          # dust in the trucks' lights: it shows at night too
	d._mat.emission = COLOR
	d._mat.emission_energy_multiplier = 0.8
	d._mat.roughness = 1.0
	# Thin near the camera: a runner flying past the cloud still sees the landing.
	d._mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	d._mat.distance_fade_min_distance = CLEAR_NEAR
	d._mat.distance_fade_max_distance = CLEAR_NEAR * 3.0
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	for i in 7:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = d._mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# A column of puffs, a little offset in turn: fixed, so every cloud is alike.
		var a := float(i) * 2.4
		mi.set_meta("spread", Vector3(cos(a) * 0.5, float(i) / 6.0, sin(a) * 0.8))
		d.add_child(mi)
		d._puffs.append(mi)
	return d

func _physics_process(dt: float) -> void:
	_t += dt
	var k := clampf(_t / LIFE, 0.0, 1.0)
	var grow := 1.0 - pow(1.0 - k, 3.0)      # fast out, then slow
	for i in _puffs.size():
		var mi := _puffs[i]
		var spread: Vector3 = mi.get_meta("spread")
		mi.position = Vector3(spread.x, (0.5 + 0.5 * spread.y) * RISE * grow, spread.z)      # the whole cloud rises out of the gap
		var size := (1.5 + (SIZE - 1.5) * grow) * (1.0 - 0.07 * float(i))
		mi.scale = Vector3(minf(size, ACROSS), size, size)
	_mat.albedo_color.a = 0.95 * (1.0 - pow(k, 4.0))      # thick until near the end
	if _t >= LIFE:
		queue_free()
