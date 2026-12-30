## Poses for the first-person rig, in the model's eye space. A move owns both
## arms through its accent, even if the runner double jumps or dashes under it.
## The underlying clips keep advancing and take over again on release.
extends RefCounted

const FPS := 30.0
const END := 22.0

# Frame, wrist (out, up, forward in cm), forearm (in, up in degrees),
# hand (in, up, roll in degrees), grip from spread to closed.
# Punch: elbows pump in succession. Keep the thumb locked over the fingers
# through the right cross and pronate the fist just before full extension.
const CROSS := [
	[3, Vector3(24, -5, 22), Vector2(34, 70), Vector3(28, 61, 67), 0.95],
	[6, Vector3(29, -15, 21), Vector2(49, 55), Vector3(15, 40, 65), 1.0],
	[9, Vector3(11, -18, 40), Vector2(33, 30), Vector3(32, 8, -19), 1.0],
	[12, Vector3(12, -18, 39), Vector2(33, 30), Vector3(31, 9, -13), 1.0],
	[16, Vector3(24, -6, 23), Vector2(39, 66), Vector3(25, 56, 55), 1.0],
	[20, Vector3(30, -21, 28), Vector2(35, 48), Vector3(31, 16, 28), 0.28],
]
const GUARD := [
	[3, Vector3(25, -11, 23), Vector2(50, 55), Vector3(35, 48, 74), 1.0],
	[6, Vector3(24, -5, 26), Vector2(41, 65), Vector3(30, 56, 55), 1.0],
	[10, Vector3(29, -21, 24), Vector2(41, 54), Vector3(28, 39, 59), 1.0],
	[15, Vector3(23, -14, 26), Vector2(44, 67), Vector3(23, 54, 45), 1.0],
	[20, Vector3(31, -22, 30), Vector2(38, 44), Vector3(30, 15, 21), 0.25],
]
# Snap into an X. The right sleeve crosses in front of the left one.
const FOLD := [
	[3, Vector3(35, -10, 29), Vector2(21, 62), Vector3(15, 45, 34), 0.1],
	[8, Vector3(-6, -16, 22), Vector2(76, 27), Vector3(79, 17, 20), 1.0],
	[13, Vector3(-7, -17, 22), Vector2(76, 29), Vector3(81, 15, 12), 1.0],
	[18, Vector3(32, -12, 32), Vector2(34, 58), Vector3(22, 41, 46), 0.0],
]
const WAVE := [
	[3, Vector3(28, -11, 27), Vector2(30, 61), Vector3(26, 63, 19), 0.45],
	[6, Vector3(29, -4, 29), Vector2(-10, 77), Vector3(-90, 69, 84), 0.0],
	[9, Vector3(23, -3, 24), Vector2(63, 71), Vector3(72, 60, -66), 0.0],
	[12, Vector3(29, -4, 29), Vector2(-10, 77), Vector3(-90, 69, 84), 0.0],
	[15, Vector3(23, -3, 24), Vector2(63, 71), Vector3(72, 60, -66), 0.0],
	[19, Vector3(32, -11, 29), Vector2(34, 56), Vector3(15, 44, 12), 0.0],
]

var _open: Array[Quaternion]
var _closed: Array[Quaternion]
var _hands: Array[int] = []
var _digits: Array[int] = []

func _init(rig: Skeleton3D, spread: Array[Quaternion], fists: Array[Quaternion]) -> void:
	_open = spread
	_closed = fists
	for suffix: String in ["_l", "_r"]:
		_hands.append(rig.find_bone("hand" + suffix))
		_close_thumb(rig, suffix)
		for digit: String in ["thumb", "index", "middle", "ring", "pinky"]:
			for joint in range(1, 4):
				_digits.append(rig.find_bone(digit + "_" + str(joint) + suffix))

# The dash grip is seen end-on in its clip. In profile, wrap the thumb
# around the curled index and lay the tip across the middle finger.
func _close_thumb(rig: Skeleton3D, suffix: String) -> void:
	var mirror := -1.0 if suffix == "_l" else 1.0
	var parent := Basis.IDENTITY
	var directions: Array[Vector3] = [Vector3(-21, 24, -18), Vector3(6, 22, -28), Vector3(25, 6, -4)]
	for i in 3:
		var joint := rig.find_bone("thumb_" + str(i + 1) + suffix)
		var bind := parent * rig.get_bone_rest(joint).basis
		var aim := (directions[i] * Vector3(mirror, 1, 1)).normalized()
		var bent := Basis(Quaternion(bind.y.normalized(), aim)) * bind
		_closed[joint] = (parent.inverse() * bent).get_rotation_quaternion()
		parent = bent

static func _sample(track: Array, frame: float) -> Array:
	var a: Array = track[0]
	for i in range(1, track.size()):
		var b: Array = track[i]
		if frame <= b[0]:
			var t := smoothstep(a[0], b[0], frame)
			return [frame, a[1].lerp(b[1], t), a[2].lerp(b[2], t), a[3].lerp(b[3], t), lerpf(a[4], b[4], t)]
		a = b
	return a.duplicate()

static func _mark(move: String, frame: float, side: int) -> Array:
	match move:
		"punch":
			return _sample(CROSS if side else GUARD, frame)
		"spin":
			# Two open palms orbit in counterpoint. The wrist turns with the
			# arc, leading on the upswing and trailing the dive.
			var angle := TAU * clampf((frame - 2.0) / 16.0, 0.0, 1.0)
			var out := -cos(angle)
			var up := sin(angle) * (-1.0 if side else 1.0)
			var wrist := Vector3(28 + 12 * out, -12 + 13 * up, 29 + 4 * out)
			return [frame, wrist, Vector2(38 - 24 * out, 52 + 17 * up), Vector3(35 - 39 * out, 23 + 29 * up, 6 + 30 * out), 0.06]
		"tuck":
			var mark := _sample(FOLD, frame - (1.0 if side else 0.0))
			if not side:
				mark[1] += Vector3(0, -4, 10)
			return mark
		"wave":
			return _sample(WAVE if not side else GUARD, frame)
	return []

# Y points along the bone, Z out through the back of the glove.
static func _aim(side: float, angles: Vector3) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(angles.x * side)) * Basis(Vector3.RIGHT, deg_to_rad(angles.y - 90)) * Basis(Vector3.UP, deg_to_rad(angles.z * side))

func pose(rig: Skeleton3D, move: String, seconds: float, fade: float, lens: float, pos: PackedVector3Array, rot: Array[Quaternion]) -> void:
	var frame := seconds * FPS
	var weight := smoothstep(0, 3, frame) * (1.0 - smoothstep(17, END, frame)) * fade
	if weight <= 0.0:
		return
	for side in 2:
		var key := _mark(move, frame, side)
		if key.is_empty():
			return
		var hand := _hands[side]
		var arm := rig.get_bone_parent(hand)
		var root := rig.get_bone_parent(arm)
		var sign_x := 1.0 if side else -1.0
		var target: Vector3 = key[1] * Vector3(sign_x, 1, -1) * 0.01
		# Keep the outer arcs in the frame at the narrowest camera setting.
		var narrow := 1.0 - smoothstep(0.7, 1.0, lens)
		target.x *= 1.0 - 0.2 * narrow
		if move == "tuck":
			# Counter half the upward mount shift when the forearms cross.
			target.y -= 0.03 * narrow
		var along := _aim(sign_x, Vector3(key[2].x, key[2].y, 0)).y
		var palm := _aim(sign_x, key[3])
		# Roll the cuff with the glove. Swing the sleeve back onto the
		# elbow line, bending the wrist without stretching either bone.
		var sleeve := palm * rig.get_bone_rest(hand).basis.inverse()
		sleeve = Basis(Quaternion(sleeve.y.normalized(), along)) * sleeve
		var wrist := pos[arm] + rot[arm] * pos[hand]
		var local := Basis(rot[root]).inverse()
		rot[arm] = rot[arm].slerp((local * sleeve).get_rotation_quaternion(), weight)
		rot[hand] = rot[hand].slerp((sleeve.inverse() * palm).get_rotation_quaternion(), weight)
		pos[arm] = wrist.lerp(local * (target - pos[root]), weight) - rot[arm] * pos[hand]
		for i in range(side * 15, side * 15 + 15):
			var joint := _digits[i]
			rot[joint] = rot[joint].slerp(_open[joint].slerp(_closed[joint], key[4]), weight)
