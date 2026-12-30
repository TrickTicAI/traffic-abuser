## A box that splits open, empty (hazard type `split_shell`): look only. One
## plan vehicle (vehicle `index` of `flow`, a van) carries the shell `model`
## (assets/models/w2_shell_van.glb; a flatbed's container on 2-8,
## w2_shell_container) in place of its cargo box. When it is in the air at
## the top of its flight (`when` "apex"; or a distance along the road: when
## its middle passes it) the two halves `half_l` and `half_r` turn outward
## about their lower outer edges, 0 to `angle` degrees over `open` seconds:
## the box was empty.
##
## While closed the van is the van: its own hull (the cargo box's collision
## shape, Hull_cargo) carries a rider on its roof. When it opens that shape
## goes and a floor at 1.12 m takes its place, so the inside is walkable.
## Nothing in the plan changes: no route, rule or bot depends on it.
##
## The mount: the shell's origin sits on the van at (0, 1.00, 0.965) (the
## middle of the cargo box along the van, 1.00 m up), halves pivoting at
## x -1.25 (half_l, about +z) and +1.25 (half_r, about -z). Without the model
## file a grey stand-in of the same footprint is drawn, and the van's own box
## is hidden while the shell is on it.
extends Hazard

const MOUNT := Vector3(0.0, 1.0, 0.965)
const FLOOR_Y := 1.12
const BOX := Vector3(2.5, 2.2, 5.13)          # the stand-in's halves together: 1.00 to 3.20 m up
const PAINT := Color(0.83, 0.82, 0.78)

var body: Vehicle = null
var shell: Node3D = null
var half_l: Node3D = null
var half_r: Node3D = null
var opened_at := NAN            # the hazards' clock when it began to open
var angle_now := 0.0            # degrees each half has turned
var _rising := false
var _hidden: Array[Node3D] = []
var _floor: CollisionShape3D = null

func _vid() -> String:
	return "%s#%d" % [String(params.flow), int(params.index)]

func _reset() -> void:
	_unmount()
	opened_at = NAN
	angle_now = 0.0
	_rising = false

func _unmount() -> void:
	if is_instance_valid(shell):
		shell.queue_free()
	for n: Node3D in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	if is_instance_valid(body):
		var cargo := body.get_node_or_null("Hull_cargo") as CollisionShape3D
		if cargo != null:
			cargo.disabled = false
	if is_instance_valid(_floor):
		_floor.queue_free()
	shell = null
	half_l = null
	half_r = null
	_floor = null
	body = null

func _mount(b: Vehicle) -> void:
	body = b
	shell = Node3D.new()
	shell.name = "SplitShell"
	shell.position = MOUNT
	var art := Hazard.model(String(params.model))
	if art != null:
		shell.add_child(art)
		half_l = art.find_child("half_l", true, false) as Node3D
		half_r = art.find_child("half_r", true, false) as Node3D
	if half_l == null or half_r == null:
		if art != null:
			art.queue_free()
		half_l = _stand_in_half(-1.0)
		half_r = _stand_in_half(1.0)
	b.add_child(shell)
	# The van's own box goes: every part of its look that lies inside the cargo box.
	if b.visual != null:
		var inv := b.global_transform.affine_inverse()
		for mi: Node in b.visual.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var box := inv * m.global_transform * m.get_aabb()
			if box.position.z > -1.7 and box.position.y > 0.9 and m.visible:
				m.visible = false
				_hidden.append(m)

## One half of the stand-in: a pivot at the lower outer edge, the panel inside it.
func _stand_in_half(sgn: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "half_l" if sgn < 0.0 else "half_r"
	pivot.position = Vector3(sgn * BOX.x * 0.5, 0.0, 0.0)
	shell.add_child(pivot)
	var w := BOX.x * 0.5
	var mat := flat_material(PAINT)
	# Side wall, roof half, end halves: open toward the middle.
	box(pivot, Vector3(0.08, BOX.y, BOX.z), Vector3(-sgn * 0.04, BOX.y * 0.5, 0.0), mat)
	box(pivot, Vector3(w, 0.08, BOX.z), Vector3(-sgn * w * 0.5, BOX.y - 0.04, 0.0), mat)
	for z: float in [-BOX.z * 0.5 + 0.04, BOX.z * 0.5 - 0.04]:
		box(pivot, Vector3(w, BOX.y, 0.08), Vector3(-sgn * w * 0.5, BOX.y * 0.5, z), mat)
	box(pivot, Vector3(0.1, 0.18, BOX.z), Vector3(-sgn * 0.05, 0.3, 0.0), stripe_material())
	return pivot

func _pose() -> void:
	if run.sim == null:
		return
	var b := run.body_of(_vid())
	if b != body:
		_unmount()
		if b != null:
			_mount(b)
	if body == null:
		return
	var now := run.hazard_clock
	if is_nan(opened_at):
		var when: Variant = params.get("when", "apex")
		var flying := body.wheels_down == 0
		var vy := body.linear_velocity.y
		if when is String and when == "apex":
			if flying and vy > 0.5:
				_rising = true
			if flying and _rising and vy <= 0.0:
				_open(now)
		elif body.s >= float(when):
			_open(now)
	var k := 0.0
	if not is_nan(opened_at):
		k = clampf((now - opened_at) / maxf(float(params.open), 0.01), 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
	angle_now = float(params.angle) * k
	half_l.rotation = Vector3(0.0, 0.0, deg_to_rad(angle_now))
	half_r.rotation = Vector3(0.0, 0.0, -deg_to_rad(angle_now))

## It splits: the box's collision goes, the floor comes.
func _open(now: float) -> void:
	opened_at = now
	var cargo := body.get_node_or_null("Hull_cargo") as CollisionShape3D
	if cargo != null:
		cargo.set_deferred("disabled", true)
	_floor = CollisionShape3D.new()
	_floor.name = "ShellFloor"
	var shape := BoxShape3D.new()
	shape.size = Vector3(BOX.x - 0.1, 0.12, BOX.z)
	_floor.shape = shape
	_floor.position = Vector3(MOUNT.x, FLOOR_Y - 0.06, MOUNT.z)
	body.call_deferred("add_child", _floor)
	var a := Audio.shared()
	if a != null:
		a.play("debris", {"at": body.global_position})

func _warning(_player: Player) -> bool:
	return false

## Is it open (or opening)?
func is_open() -> bool:
	return not is_nan(opened_at)
