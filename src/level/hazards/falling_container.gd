## Falling container: fired by an event or on a cycle. For the `warn`
## seconds before each active time a red marker flashes on each of its lanes
## at `at`, a red beam stands over it and the container hangs above; it falls
## so that it lands exactly when the state turns active (on an empty lane).
## Whatever it meets on the way down stops it: a vehicle or wreck under it is
## wrecked and the container comes to rest on top; a runner it touches dies.
## Once down it is a rigid wreck on the wrecks layer, safe to stand on, and it
## stays until reset().
##
## The container is `length` metres long (the plan's reach along the road),
## 2.44 m wide and 2.6 m tall. While it hangs and falls it has no collision;
## the hazard tests what it meets every tick.
extends Hazard

const WIDTH := 2.44
const TALL := 2.6
const HANG := 14.0              # metres above its landing place while it hangs
const FALL_ACCEL := 30.0        # m/s²: from HANG to the road in 0.97 s
const MASS := 4000.0
const LAND_SPEED := 4.0         # m/s down it keeps when it comes to rest on something
const MAX_LANDED := 6           # landed containers kept per hazard; the oldest goes first
const HIT_MASK := Layers.VEHICLES | Layers.WRECKS | Layers.STATIC_SAFE

var length := 12.0
## One column per lane: {x, lane, marker, ring, beam, falling (the look while it hangs and falls),
## y (its bottom now), done (drop keys this column has landed)}.
var columns: Array = []
## Landed containers, oldest first.
var landed: Array[RigidBody3D] = []
## Drops (by window key) already down, or let go by reset() because they landed before it.
var _down := {}
var _reset_clock := 0.0
var _query := PhysicsShapeQueryParameters3D.new()

func _build() -> void:
	length = float(params.length)
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH, TALL, length)
	_query.shape = shape
	_query.collision_mask = HIT_MASK
	for l: Variant in data.lanes:
		var x := run.def.lane_offset(float(l))
		var col := {"x": x, "lane": int(l), "y": HANG, "done": {}}
		col.marker = box(self, Vector3(WIDTH + 0.6, 0.02, length + 0.6), Vector3(x, 0.015, 0.0), lamp_material(LAMP_RED, false))
		col.ring = _ring(Vector3(x, 0.02, 0.0))
		col.beam = box(self, Vector3(0.3, HANG, 0.3), Vector3(x, HANG * 0.5, 0.0), flat_material(Color(1.0, 0.2, 0.05, 0.45), 3.0))
		col.falling = _container_look(self)
		lamp(col.falling, Vector3(0.0, TALL + 0.45, length * 0.5 - 0.5), 0.8)
		lamp(col.falling, Vector3(0.0, TALL + 0.45, -length * 0.5 + 0.5), 0.8)
		columns.append(col)
	glow(self, Vector3(0.0, 4.0, 0.0), LAMP_RED, 20.0)
	_pose()

## The art container stretched to `length`, or a grey box; origin under its centre.
func _container_look(parent: Node3D) -> Node3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	var art := model("hz_container")
	if art != null:
		# The art is 6.1 m long along x: turn it along the road and stretch it.
		art.rotation.y = PI * 0.5
		art.scale = Vector3(length / 6.1, 1.0, 1.0)
		holder.add_child(art)
	else:
		grey_box(holder, Vector3(WIDTH, TALL, length), Vector3(0.0, TALL * 0.5, 0.0))
	return holder

func _ring(at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 3.7
	torus.outer_radius = 4.0
	mi.mesh = torus
	mi.scale = Vector3(1.0, 0.05, 1.0)
	mi.position = at
	mi.set_meta("color", LAMP_RED)
	mi.material_override = lamp_material(LAMP_RED, false)
	add_child(mi)
	_lamps.append(mi)
	return mi

func _reset() -> void:
	for c in landed:
		if is_instance_valid(c):
			remove_child(c)
			c.free()
	landed.clear()
	_down.clear()
	for col: Dictionary in columns:
		(col.done as Dictionary).clear()
	_reset_clock = run.hazard_clock
	# A container that landed before the restart's moment lies where the plan has it
	# (LevelSim keeps it as a stopped wreck in its lane).
	for w: Array in windows(run.hazard_clock):
		if float(w[0]) <= run.hazard_clock:
			_down[String(w[2])] = true
			if String(w[2]).begins_with("f"):
				for col: Dictionary in columns:
					col.done[String(w[2])] = true
					_land(col, 0.0)

## The drop hanging or falling now: [landing time, key], or empty.
func _current_drop() -> Array:
	var warn := float(data.warn)
	var best: Array = []
	for w: Array in windows(run.hazard_clock):
		var land := float(w[0])
		if _down.has(String(w[2])):
			continue
		if run.hazard_clock >= land - warn and (best.is_empty() or land < float(best[0])):
			best = [land, String(w[2])]
	return best

func _pose() -> void:
	var drop := _current_drop() if run.sim != null else []
	for col: Dictionary in columns:
		var hanging := not drop.is_empty()
		(col.falling as Node3D).visible = hanging
		(col.beam as Node3D).visible = hanging
		(col.marker as Node3D).visible = hanging
		(col.ring as Node3D).visible = hanging
		if not hanging:
			col.y = HANG
			(col.falling as Node3D).position = Vector3(float(col.x), HANG, 0.0)
			(col.beam as Node3D).scale = Vector3.ONE
			(col.beam as Node3D).position = Vector3(float(col.x), HANG * 0.5, 0.0)
			continue
		var u := maxf(float(drop[0]) - run.hazard_clock, 0.0)
		col.y = minf(HANG, 0.5 * FALL_ACCEL * u * u)
		(col.falling as Node3D).position = Vector3(float(col.x), float(col.y), 0.0)
		var beam := col.beam as Node3D
		beam.scale = Vector3(1.0, maxf(float(col.y), 0.01) / HANG, 1.0)
		beam.position = Vector3(float(col.x), float(col.y) * 0.5, 0.0)

func _warning(_player: Player) -> bool:
	return not _current_drop().is_empty()

func _show_lamps(on: bool) -> void:
	super(on)
	for col: Dictionary in columns:
		(col.marker as MeshInstance3D).material_override = lamp_material(LAMP_RED, on and flash_on())

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	var drop := _current_drop()
	if drop.is_empty():
		return
	var all_down := true
	for col: Dictionary in columns:
		if not (col.done as Dictionary).has(drop[1]):
			if not _meet(col, String(drop[1]), run.hazard_clock >= float(drop[0])):
				all_down = false
	if all_down:
		_down[String(drop[1])] = true
		_pose()

## What the container of one column meets this tick. Lands on anything under
## it, or on the road at the landing time. Returns true once it is down.
func _meet(col: Dictionary, key: String, at_time: bool) -> bool:
	var y := 0.0 if at_time else float(col.y)
	_query.transform = global_transform * Transform3D(Basis(), Vector3(float(col.x), y + TALL * 0.5, 0.0))
	var hits := get_world_3d().direct_space_state.intersect_shape(_query, 16)
	var top := -INF
	for h: Dictionary in hits:
		var body := h.collider as CollisionObject3D
		if body is Vehicle:
			(body as Vehicle).wreck("falling container")
		top = maxf(top, _top_of(body, float(col.x)))
	if top == -INF and not at_time:
		return false
	col.done[key] = true
	_land(col, maxf(top, 0.0) if top != -INF else 0.0)
	return true

## Height above the road of the top of what it hit, under the column.
func _top_of(body: CollisionObject3D, x: float) -> float:
	var space := get_world_3d().direct_space_state
	var best := 0.0
	for dz in [-length * 0.4, 0.0, length * 0.4]:
		var from := global_transform * Vector3(x, HANG + TALL, dz)
		var to := global_transform * Vector3(x, -0.5, dz)
		var q := PhysicsRayQueryParameters3D.create(from, to, body.collision_layer)
		var exclude: Array[RID] = []
		for c in landed:
			if is_instance_valid(c) and c != body:
				exclude.append(c.get_rid())
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.collider == body:
			best = maxf(best, road_point(hit.position).y)
	return best

func _land(col: Dictionary, base: float) -> void:
	var c := RigidBody3D.new()
	c.name = "Container%d" % landed.size()
	c.mass = MASS
	c.collision_layer = Layers.WRECKS
	c.collision_mask = Layers.VEHICLE_MASK
	c.add_to_group("hazard_loose")
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	c.physics_material_override = pm
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH, TALL, length)
	cs.shape = shape
	cs.position = Vector3(0.0, TALL * 0.5, 0.0)
	c.add_child(cs)
	_container_look(c)
	c.transform = Transform3D(Basis(), Vector3(float(col.x), base + 0.01, 0.0))
	add_child(c)
	c.linear_velocity = -global_transform.basis.y * (LAND_SPEED if base > 0.05 else 0.0)
	c.reset_physics_interpolation()
	landed.append(c)
	while landed.size() > MAX_LANDED:
		var old: RigidBody3D = landed.pop_front()
		if is_instance_valid(old):
			old.queue_free()

## The falling container kills what it touches; for the bot, the column it
## will fall through.
func volumes() -> Array:
	var out: Array = []
	var drop := _current_drop()
	if drop.is_empty():
		return out
	for col: Dictionary in columns:
		if (col.done as Dictionary).has(drop[1]):
			continue
		out.append({"xform": global_transform, "effect": "kill", "reason": "falling container", "key": String(drop[1]),
			"box": AABB(Vector3(float(col.x) - WIDTH * 0.5, float(col.y), -length * 0.5), Vector3(WIDTH, TALL, length))})
	return out

func kill_boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	var drop := _current_drop()
	if drop.is_empty():
		return out
	for col: Dictionary in columns:
		if (col.done as Dictionary).has(drop[1]):
			continue
		var x := float(col.x)
		out.append(AABB(Vector3(x - WIDTH * 0.5, 0.0, float(data.at) - length * 0.5), Vector3(WIDTH, float(col.y) + TALL, length)))
	return out
