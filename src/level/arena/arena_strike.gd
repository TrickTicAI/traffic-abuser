## One physical shape per threat. The renderer draws these same boxes. A
## warning stripe, the machine and the gap between them never deal damage.
class_name ArenaStrike
extends RefCounted

const SWEEP_SPEED := 12.0
const SWEEP_LEAD := 24.0
const PRESS_DROP := 0.32
const LIFE := {"laser": 0.50, "press": 0.65, "pulse": 1.45}

var frame: Transform3D
var size: Vector3
var active: bool

func _init(p_frame: Transform3D, p_size: Vector3, p_active: bool) -> void:
	frame = p_frame
	size = p_size
	active = p_active

## Inscribed samples of the upright player capsule. A glancing miss is
## safe. Test the real crouch height and all three axes in the box frame.
func touches(feet: Vector3, height: float) -> bool:
	if not active:
		return false
	var local := frame.affine_inverse()
	var half := size * 0.5
	var radius := Player.RADIUS * 0.85
	for i in 5:
		var y := lerpf(Player.RADIUS, height - Player.RADIUS, i * 0.25)
		var centre := local * (feet + Vector3.UP * y)
		if centre.distance_squared_to(centre.clamp(-half, half)) < radius * radius:
			return true
	return false

## The beam comes up through one roof. The press has to descend into
## the runner. Both stay attached to the actual moving roof, even in a turn.
static func on_roof(attack: String, roof: Transform3D, age: float) -> ArenaStrike:
	var live := age >= 0.0 and age <= float(LIFE[attack])
	if attack == "laser":
		var h := 0.08 + clampf(age / 0.16, 0, 1) * 0.95
		return ArenaStrike.new(roof.translated_local(Vector3.UP * (0.05 + h*0.5)), Vector3(2.48, h, 5.15), live)
	var down := clampf(age / PRESS_DROP, 0, 1)
	var clearance := lerpf(6.0, 0.0, down * down)
	return ArenaStrike.new(roof.translated_local(Vector3.UP * (clearance + 1.25)), Vector3(2.65, 2.5, 5.35), live)

## The low bar comes towards the traffic along the road. Its track is
## fixed at lock-on. It never follows a player who has passed it.
static func wave(path: RoadPath, station: float, width: float, age: float) -> ArenaStrike:
	var xf := path.frame(station)
	xf.origin.y += 3.65
	return ArenaStrike.new(xf, Vector3(width, 0.55, 0.85), age >= 0 and age <= float(LIFE.pulse))
