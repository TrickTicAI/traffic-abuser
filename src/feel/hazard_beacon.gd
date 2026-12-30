## The signal of a vehicle in trouble: an amber bar above it that blinks, and a
## beep from where it is, from the moment it warns until a few seconds after
## it has crashed. A broken-down vehicle keeps blinking, without the beep.
## With Reduce flashing the bar stays lit and swells gently instead
## (SignalPalette.pulse); its colour follows the colour-blind setting.
class_name HazardBeacon
extends Node3D

const BLINK_HZ := 3.0
const BEEP_EVERY := 0.36          # seconds
const AFTER_CRASH := 4.0          # seconds the beep goes on after the crash

var vehicle: Vehicle
var audio: Audio
var beeps := 0                    # read by tests
var lit := false
var _time := 0.0
var _next_beep := 0.0
var _crashed_for := 0.0
var _silent := false
var _bar: MeshInstance3D
var _light: OmniLight3D
var _mat: StandardMaterial3D

static func attach(v: Vehicle, p_audio: Audio) -> HazardBeacon:
	var b := HazardBeacon.new()
	b.name = "HazardBeacon"
	b.vehicle = v
	b.audio = p_audio
	b._silent = v.is_wreck             # already broken down when the attempt starts
	v.add_child(b)
	return b

func _ready() -> void:
	var top := vehicle.hull.aabb.end.y
	position = Vector3(0.0, top + 0.9, 0.0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.2, 0.5, 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.6, 0.05)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.55, 0.05)
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	SignalPalette.tint(mat)
	_mat = mat
	_bar = MeshInstance3D.new()
	_bar.mesh = mesh
	_bar.material_override = mat
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bar)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.1)
	_light.light_energy = 3.0
	_light.omni_range = 14.0
	add_child(_light)

func _physics_process(dt: float) -> void:
	_time += dt
	var level := SignalPalette.pulse(_time, BLINK_HZ)
	lit = level > 0.0
	_bar.visible = lit
	_light.visible = lit
	_mat.emission_energy_multiplier = 3.0 * level
	_light.light_energy = 3.0 * level
	_light.light_color = SignalPalette.swap(Color(1.0, 0.6, 0.1))
	# Keep the bar level and above the vehicle, whatever the wreck does.
	global_transform = Transform3D(Basis(), vehicle.global_position + Vector3.UP * (vehicle.hull.aabb.end.y + 0.9))
	if _silent:
		return
	if vehicle.is_wreck:
		_crashed_for += dt
		if _crashed_for > AFTER_CRASH:
			_silent = true
			return
	if _time >= _next_beep:
		_next_beep = _time + BEEP_EVERY
		beeps += 1
		if audio != null:
			audio.play("hazard_warn", {"at": global_position, "volume_db": 4.0, "owner": vehicle})
