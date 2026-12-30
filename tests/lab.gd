## Test fixtures: a small world built in code (floors, walls, moving sleds), a
## player with its camera, and helpers that press the real input actions and
## step the physics. Tests read the game state; nothing here waits on a clock.
class_name Lab
extends Node3D

const TICK := 1.0 / 120.0

## A rigid box held at a constant velocity: a stand-in for a moving roof or a
## moving wall where a test needs an exact speed.
class Sled extends RigidBody3D:
	var held := Vector3.ZERO
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		state.linear_velocity = held
		state.angular_velocity = Vector3.ZERO

var tree: SceneTree
var player: Player
var camera: PlayerCamera

static func make(p_tree: SceneTree) -> Lab:
	Controls.install()
	var lab := Lab.new()
	lab.tree = p_tree
	lab.name = "Lab"
	p_tree.root.add_child(lab)
	return lab

## A static box. `top` is the centre of its top face.
func floor_box(top: Vector3, size: Vector3, layer := Layers.STATIC_SAFE) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	add_child(b)
	b.global_position = top - Vector3(0.0, size.y * 0.5, 0.0)
	return b

## A driven box moving at `velocity`. `top` is the centre of its top face.
func sled(top: Vector3, size: Vector3, velocity: Vector3, p_mass := 6000.0, layer := Layers.VEHICLES) -> Sled:
	var s := Sled.new()
	s.mass = p_mass
	s.gravity_scale = 0.0
	s.held = velocity
	s.linear_velocity = velocity
	s.can_sleep = false
	s.collision_layer = layer
	s.collision_mask = Layers.VEHICLE_MASK
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	s.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	s.add_child(cs)
	add_child(s)
	s.global_position = top - Vector3(0.0, size.y * 0.5, 0.0)
	return s

func spawn_player(feet: Vector3, yaw := 0.0, velocity := Vector3.ZERO) -> Player:
	if player != null:
		player.free()
	player = Player.new()
	add_child(player)
	player.global_position = feet
	player.linear_velocity = velocity
	if camera == null:
		camera = PlayerCamera.new()
		add_child(camera)
	camera.attach(player, yaw)
	return player

func ticks(n: int) -> void:
	for i in n:
		await tree.physics_frame

func hold(action: String) -> void:
	Input.action_press(action)

func release(action: String) -> void:
	Input.action_release(action)

func release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "slide"]:
		Input.action_release(a)

## Press and release an action through the event path, held for `held_ticks`.
func tap(action: String, held_ticks := 1) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await ticks(held_ticks)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)

func look(yaw: float) -> void:
	camera.yaw = yaw
	player.yaw = yaw

## Remove everything and let go of every key.
func clear() -> void:
	release_all()
	player = null
	camera = null
	for c in get_children():
		c.free()
	await ticks(2)

## Signed distance from a point (in the body's frame) to a fixture body: a
## Vehicle's hull, or the box of a sled or floor.
static func body_sdf(body: Node3D, local: Vector3) -> float:
	if body is Vehicle:
		return (body as Vehicle).sdf(local)
	var best := INF
	for c in body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var q: Vector3 = (c as CollisionShape3D).transform.affine_inverse() * local
			var d: Vector3 = q.abs() - ((c as CollisionShape3D).shape as BoxShape3D).size * 0.5
			best = minf(best, Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0.0))
	return best

## How deep the player's capsule is inside a body right now (metres; 0 when
## it only touches). RADIUS or more means the capsule's axis is inside.
static func depth_inside(p: Player, body: Node3D) -> float:
	var inverse := body.global_transform.affine_inverse()
	var r := Player.RADIUS
	var h := p.capsule_height()
	var nearest := INF
	for i in 9:
		var y := lerpf(r, h - r, float(i) / 8.0)
		nearest = minf(nearest, body_sdf(body, inverse * (p.global_position + Vector3.UP * y)))
	return maxf(r - nearest, 0.0)

## Horizontal speed of the player relative to a velocity.
func hspeed(relative_to := Vector3.ZERO) -> float:
	var v := player.linear_velocity - relative_to
	return Vector2(v.x, v.z).length()
