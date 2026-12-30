## Barrier arm: a tower beside the road and an arm that swings across its
## lanes at roof height, on its cycle. Off: the arm is parked along the
## shoulder, pointing ahead (the way traffic drives), so the runner waiting
## before it is out of its reach. Warn: it flashes. Active: it swings back
## across the lanes toward the runner (a swinging arm throws), stays across
## with its underside at `clearance` (touching it then kills, like the
## gantry) and swings away again before the active time ends. The arm swings
## about the tower's upright axis, as the art model (hz_gantry_arm, part
## `arm`) is built to; with the tower on the right the art's parked angle
## (-90) is used as it is, with the tower on the left the arm parks at +90.
##
## The arm has no collision: vehicles are never touched by it.
extends Hazard

const DEPTH := 0.6              # the arm's height
const WIDTH := 0.6              # the arm's depth along the road
const SWEEP_MAX := 0.4          # seconds a swing takes, at most
const THROW_SIDE := 9.0         # m/s a swinging arm adds along its motion
const THROW_UP := 5.0
const THROW_BACK := 6.0         # m/s back along the road for a runner who walks into the arm lying across

var clearance := 4.2
var pivot: Node3D
var arm_length := 8.0
## +1: the tower is left of the lanes and the arm points right; -1 the other way.
var dir := 1.0
## The arm's angle about the upright axis now (0 = across the lanes).
var angle := 0.0
var parked := PI * 0.5
var swinging := false
var _swing_sign := 0.0
var _art_arm: Node3D = null      # the art model's `arm` part, when the model exists

func _build() -> void:
	clearance = float(params.clearance)
	var span := lane_span()
	dir = 1.0 if (span.x + span.y) * 0.5 <= 0.0 else -1.0
	# The tower stands outside everything vehicles drive on there, an exit lane or on-ramp too.
	var edge := run.side_edge(float(data.at), -dir) + 0.9
	var tower_x := -edge if dir > 0.0 else edge
	var far := span.y if dir > 0.0 else span.x
	arm_length = absf(far - tower_x) + 0.3
	parked = PI * 0.5 * dir
	var top := clearance + DEPTH + 0.9
	solid(self, Vector3(1.2, top, 1.2), Vector3(tower_x, top * 0.5, 0.0), SCENERY_SOLID, "Tower")
	lamp(self, Vector3(tower_x, top + 0.45, 0.0), 0.8)
	pivot = Node3D.new()
	pivot.name = "Arm"
	pivot.position = Vector3(tower_x, clearance + DEPTH * 0.5, 0.0)
	add_child(pivot)
	var look := grey_box(pivot, Vector3(arm_length, DEPTH, WIDTH), Vector3(dir * arm_length * 0.5, 0.0, 0.0))
	var n := maxi(2, roundi(arm_length / 2.0))
	for i in n:
		var x := dir * arm_length * (float(i) + 0.5) / float(n)
		lamp(pivot, Vector3(x, -DEPTH * 0.5 - 0.1, 0.0), 0.32)
		lamp(pivot, Vector3(x, 0.0, WIDTH * 0.5 + 0.1), 0.32)
	light_bar(pivot, Vector3(dir * arm_length * 0.5, -DEPTH * 0.5 + 0.1, WIDTH * 0.5 + 0.04), Vector3(arm_length, 0.16, 0.06))
	glow(pivot, Vector3(dir * arm_length * 0.5, -1.0, 1.0))
	var art := model("hz_gantry_arm")
	if art != null:
		# The art's arm is 8 m, pointing +x at rest, pivot 4.7 m up, underside 4.4 m.
		art.position = Vector3(tower_x, clearance - 4.4, 0.0)
		art.rotation.y = 0.0 if dir > 0.0 else PI
		add_child(art)
		_art_arm = art.find_child("arm", true, false) as Node3D
		if _art_arm != null:
			_art_arm.scale.x = arm_length / 8.0
			look.visible = false
	_pose()

func _pose() -> void:
	angle = parked
	swinging = false
	_swing_sign = 0.0
	if state == "active":
		var w := window_at(run.hazard_clock)
		if not w.is_empty():
			var length := float(w[1])
			var sweep := clampf(length * 0.25, 0.1, SWEEP_MAX)
			var u := run.hazard_clock - float(w[0])
			if u < sweep:
				angle = parked * (1.0 - u / sweep)
				swinging = true
				_swing_sign = -signf(parked)
			elif u < length - sweep:
				angle = 0.0
			else:
				angle = parked * clampf((u - (length - sweep)) / sweep, 0.0, 1.0)
				swinging = true
				_swing_sign = signf(parked)
	pivot.rotation.y = angle
	if _art_arm != null:
		_art_arm.rotation.y = angle

func volumes() -> Array:
	if state != "active":
		return []
	var box := AABB(Vector3(minf(0.0, dir * arm_length), -DEPTH * 0.5, -WIDTH * 0.5), Vector3(arm_length, DEPTH, WIDTH))
	if not swinging:
		# Lying across: a solid arm, which throws whoever runs into it back.
		# The arm has no collision of its own, so it throws again whoever is still in it half a second later.
		return [{"xform": pivot.global_transform, "box": box, "effect": "throw", "reason": "barrier arm",
			"again": 0.5, "bounce": THROW_BACK, "up": THROW_UP}]
	# Along the arm's motion: up-axis cross the arm's direction, the way it turns.
	var along := pivot.global_transform.basis.x * dir
	var motion := Vector3.UP.cross(along) * _swing_sign
	return [{"xform": pivot.global_transform, "box": box, "effect": "throw", "reason": "barrier arm",
		"throw": motion * THROW_SIDE + Vector3.UP * THROW_UP}]
