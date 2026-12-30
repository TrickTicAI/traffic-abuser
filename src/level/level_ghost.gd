## A visual-only replay. No physics body, input, triggers, shadows or score.
## Build 3 sampled after each tenth of a second (no sample at t=0).
class_name LevelGhost
extends Node3D

const RUNNER := "res://assets/ghost/ghost_runner.glb"
const INK := preload("res://assets/ghost/runner.gdshader")
const STRIDES_PER_SECOND := 1.9
const CUT_SPEED := 100.0
# Hip, knee and ankle pitches in radians. Contact, compression, toe-off,
# flight, then heel recovery and knee drive as the other foot lands.
const STRIDE := [
	Vector3(0.54, -0.55, 0.10), Vector3(0.28, -0.84, 0.56),
	Vector3(-0.37, -0.28, 0.12), Vector3(-0.60, -0.65, 0.52),
	Vector3(-0.32, -1.40, 0.68), Vector3(0.25, -2.18, 0.75),
	Vector3(1.03, -2.05, 0.67), Vector3(1.10, -1.20, 0.24),
]

var _points := PackedVector3Array()
var _yaw := PackedFloat32Array()
var _hz := 0
var _end := 0.0
var _hips: Node3D
var _jacket: Node3D
var _hood: Node3D
var _elbows: Array[Node3D] = []
var _shoes: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _ink := ShaderMaterial.new()

func _init() -> void:
	name = "BestRun"
	visible = false

func rewind(save: Progress, level: String, difficulty: String) -> void:
	visible = false
	_end = 0.0
	_points.clear()
	_yaw.clear()
	if save == null:
		return
	var recording := save.ghost(level, difficulty)
	if recording.is_empty():
		return
	_hz = recording.hz
	if _hz <= 0 or recording.time <= 0 or not is_equal_approx(recording.time, save.level(level, difficulty).best_time):
		return
	for sample: Variant in recording.samples:
		if not sample is Array or sample.size() < 4:
			return
		for i in 4:
			if not (sample[i] is float or sample[i] is int) or not is_finite(sample[i]):
				return
		_points.append(Vector3(sample[0], sample[1], sample[2]))
		_yaw.append(sample[3])
	_end = recording.time
	if _hips == null and not _points.is_empty():
		_build_runner()

## Drive this with the attempt clock. It stops in pause, runs at game speed
## during slow motion and continues across a checkpoint retry.
func seek(seconds: float, runner: Vector3, enabled: bool) -> void:
	if not enabled or _points.is_empty() or seconds >= _end or seconds * _hz < 1.0:
		visible = false
		return
	var frame := clampf(seconds * _hz - 1.0, 0.0, _points.size() - 1.0)
	var i := floori(frame)
	var j := mini(i + 1, _points.size() - 1)
	var t := frame - i
	var step := _points[j] - _points[i]
	# A checkpoint respawn is a cut, never a flight backwards through the level.
	if step.length() * _hz > CUT_SPEED:
		visible = false
		return
	global_position = _points[i].lerp(_points[j], t)
	rotation.y = lerp_angle(_yaw[i], _yaw[j], t)
	var opacity := smoothstep(0.85, 2.6, runner.distance_to(global_position))
	if opacity <= 0.0:
		visible = false
		return
	_ink.set_shader_parameter("fade", opacity)
	_pose(seconds, lerpf(_air_at(i), _air_at(j), t))
	if not visible:
		visible = true
		reset_physics_interpolation()

# The recording has no contact flags. Blend into a tucked leap where
# adjacent samples change height, ignoring checkpoint cuts. Sample both
# sides so passing through the apex does not snap back to a sprint.
func _air_at(i: int) -> float:
	var speed := 0.0
	for k in range(maxi(i - 1, 0), mini(i + 1, _points.size() - 1)):
		var delta := (_points[k + 1] - _points[k]) * _hz
		if delta.length() <= CUT_SPEED:
			speed = maxf(speed, absf(delta.y))
	return smoothstep(0.6, 4.0, speed)

# Everything is a function of attempt time, even when seeking backwards.
func _pose(seconds: float, air: float) -> void:
	var phase := fposmod(seconds * STRIDES_PER_SECOND, 1.0)
	var swing := cos(TAU * (phase + 0.11))
	var bounce := sin(2.0 * TAU * phase)
	_hips.position.y = lerpf(0.90 - 0.048 * bounce, 0.95, air)
	_hips.rotation.z = 0.075 * swing
	_jacket.rotation = Vector3(-0.24 - air * 0.10, 0.19 * swing, -0.14 * swing)
	_hood.rotation = Vector3(0.16 + bounce * 0.05, -0.16 * swing, 0.08 * swing)
	var count := STRIDE.size()
	var frame := phase * count
	for side in 2:
		var sign_x := -1.0 if side == 0 else 1.0
		var i := (floori(frame) + side * (count >> 1)) % count
		var leg: Vector3 = STRIDE[i].cubic_interpolate(
			STRIDE[(i + 1) % count], STRIDE[i - 1], STRIDE[(i + 2) % count], frame - floorf(frame))
		var tuck := Vector3(1.32, -1.49, 0.05) if side == 0 else Vector3(-0.25, -1.41, 0.76)
		leg = leg.lerp(tuck, air)
		_legs[side].rotation.x = leg.x
		_knees[side].rotation.x = leg.y
		_shoes[side].rotation.x = leg.z
		var drive := sign_x * lerpf(swing, 1.0, air)
		_arms[side].rotation = Vector3(0.91 * drive - 0.26, 0.0, 0.14 * sign_x)
		_elbows[side].rotation.x = 1.49 + drive * 0.24

func _build_runner() -> void:
	var model := (load(RUNNER) as PackedScene).instantiate()
	add_child(model)
	_ink.shader = INK
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _ink
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_hips = model.get_node("Hips")
	_jacket = _hips.get_node("Jacket")
	_hood = _jacket.get_node("Hood")
	for side in ["L", "R"]:
		var arm := _jacket.get_node("Shoulder" + side) as Node3D
		var leg := _hips.get_node("Thigh" + side) as Node3D
		var knee := leg.get_node("Knee" + side) as Node3D
		_arms.append(arm)
		_elbows.append(arm.get_node("Elbow" + side))
		_legs.append(leg)
		_knees.append(knee)
		_shoes.append(knee.get_node("Shoe" + side))
