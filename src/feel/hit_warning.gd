## Warns of a vehicle, wreck, cargo box or hazard about to hit the player
## from outside the view.
##
## The rule: every few ticks, for each such body within SCAN_RADIUS (not the
## one the player stands on), take the player's capsule centre and velocity in
## the body's own frame and follow that straight line for HORIZON seconds. It
## is a threat when the line enters the body's box (its collision shapes'
## bounds) grown by the capsule's radius plus MARGIN sideways and its half
## height plus MARGIN up and down, entering through a side, front, back or
## underside (never the top: that is a landing), closing at MIN_CLOSING m/s or
## more, and the player is not already touching the box. A vehicle that only
## passes in the next lane never enters the grown box, so it stays quiet. A
## threat whose nearest point is inside the camera's view gets no marker or
## sound: the player can see it.
class_name HitWarning
extends RefCounted

const SCAN_RADIUS := 45.0
const HORIZON := 1.0                  # seconds ahead
const MARGIN := 0.15                  # metres added round the capsule
const MIN_CLOSING := 2.0              # m/s
const MASK := Layers.VEHICLES | Layers.WRECKS | Layers.HAZARDS

## One threat: {body, time, bearing (rad, 0 ahead, + right, PI behind), in_view, point}
var threats: Array[Dictionary] = []
var _query := PhysicsShapeQueryParameters3D.new()
var _bounds := {}                     # body instance id -> [shape count, AABB]

func _init() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = SCAN_RADIUS
	_query.shape = sphere
	_query.collision_mask = MASK

func scan(player: Player, camera: Camera3D) -> Array[Dictionary]:
	threats.clear()
	if player == null or not is_instance_valid(player) or not player.alive:
		return threats
	var centre := player.capsule_centre()
	_query.transform = Transform3D(Basis(), centre)
	_query.exclude = [player.get_rid()]
	var found := player.get_world_3d().direct_space_state.intersect_shape(_query, 48)
	var seen := {}
	var half_h := player.capsule_height() * 0.5
	for hit in found:
		var body := hit.collider as CollisionObject3D
		if body == null or seen.has(body) or body == player.ground:
			continue
		seen[body] = true
		var box := bounds(body)
		if box.size == Vector3.ZERO:
			continue
		var grown := box.grow(0.0)
		grown.position -= Vector3(Player.RADIUS + MARGIN, half_h + MARGIN, Player.RADIUS + MARGIN)
		grown.size += Vector3(Player.RADIUS + MARGIN, half_h + MARGIN, Player.RADIUS + MARGIN) * 2.0
		var xf := body.global_transform
		var inv := xf.affine_inverse()
		var p := inv * centre
		if grown.has_point(p):
			continue
		var w := inv.basis * (player.linear_velocity - Player.velocity_of(body, centre))
		var entry := _entry(p, w, grown)
		if entry.is_empty() or float(entry.time) > HORIZON:
			continue
		if int(entry.axis) == 1 and p.y > grown.end.y:
			continue                  # coming down onto it: a landing, not a hit
		var n: Vector3 = entry.normal
		if -w.dot(n) < MIN_CLOSING:
			continue
		var nearest := xf * Vector3(clampf(p.x, box.position.x, box.end.x), clampf(p.y, box.position.y, box.end.y), clampf(p.z, box.position.z, box.end.z))
		threats.append({
			"body": body, "time": float(entry.time), "point": nearest,
			"in_view": in_view(camera, nearest), "bearing": bearing(camera, nearest),
		})
	return threats

## The threats the player cannot see.
func unseen() -> Array[Dictionary]:
	return threats.filter(func(t: Dictionary) -> bool: return not t.in_view)

## Bounds of a body's collision shapes in its own frame (cached until its
## shapes change, as when a flatbed spills its cargo).
func bounds(body: CollisionObject3D) -> AABB:
	var shapes: Array[CollisionShape3D] = []
	for c in body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape != null and not c.is_queued_for_deletion():
			shapes.append(c)
	var key := body.get_instance_id()
	var cached: Array = _bounds.get(key, [])
	if not cached.is_empty() and int(cached[0]) == shapes.size():
		return cached[1]
	var out := AABB()
	var first := true
	for cs in shapes:
		var b := _shape_bounds(cs.shape)
		b = cs.transform * b
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	_bounds[key] = [shapes.size(), out]
	return out

static func _shape_bounds(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var s := (shape as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if shape is ConvexPolygonShape3D:
		var pts := (shape as ConvexPolygonShape3D).points
		var b := AABB(pts[0], Vector3.ZERO)
		for p in pts:
			b = b.expand(p)
		return b
	if shape is SphereShape3D:
		var r := (shape as SphereShape3D).radius
		return AABB(-Vector3.ONE * r, Vector3.ONE * r * 2.0)
	if shape is CapsuleShape3D:
		var c := shape as CapsuleShape3D
		return AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	if shape is CylinderShape3D:
		var y := shape as CylinderShape3D
		return AABB(Vector3(-y.radius, -y.height * 0.5, -y.radius), Vector3(y.radius * 2.0, y.height, y.radius * 2.0))
	return AABB()

## When a point moving at `w` from `p` enters `box`: {time, axis, normal} or {}.
static func _entry(p: Vector3, w: Vector3, box: AABB) -> Dictionary:
	var t_in := -INF
	var t_out := INF
	var axis := -1
	var normal := Vector3.ZERO
	for i in 3:
		var lo := box.position[i]
		var hi := box.end[i]
		if absf(w[i]) < 0.0001:
			if p[i] < lo or p[i] > hi:
				return {}
			continue
		var a := (lo - p[i]) / w[i]
		var b := (hi - p[i]) / w[i]
		var near_face := -1.0 if w[i] > 0.0 else 1.0     # entering through the low face when moving +
		if a > b:
			var tmp := a
			a = b
			b = tmp
		if a > t_in:
			t_in = a
			axis = i
			normal = Vector3.ZERO
			normal[i] = near_face
		t_out = minf(t_out, b)
	if axis < 0 or t_in > t_out or t_in < 0.0:
		return {}
	return {"time": t_in, "axis": axis, "normal": normal}

## Whether a world point is inside the camera's view.
static func in_view(camera: Camera3D, at: Vector3) -> bool:
	if camera == null:
		return false
	var local := camera.global_transform.affine_inverse() * at
	if local.z > -0.05:
		return false
	var size := camera.get_viewport().get_visible_rect().size if camera.is_inside_tree() else Vector2(16, 9)
	var aspect := size.x / maxf(size.y, 1.0)
	var half_v := deg_to_rad(camera.fov) * 0.5
	var half_h := atan(tan(half_v) * aspect)
	return absf(atan2(local.x, -local.z)) < half_h and absf(atan2(local.y, -local.z)) < half_v

## Horizontal bearing of a world point from the camera: 0 ahead, + to the
## right, PI behind.
static func bearing(camera: Camera3D, at: Vector3) -> float:
	if camera == null:
		return 0.0
	var local := camera.global_transform.affine_inverse() * at
	return atan2(local.x, -local.z)
