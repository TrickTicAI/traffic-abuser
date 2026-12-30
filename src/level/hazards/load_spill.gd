## Load spill: a loaded flatbed sheds its crates (LevelIncidents picks the
## truck when an event fires this hazard and says when its load goes).
##
## Through the warning the truck flashes its hazard lights. Then its strapped
## crates come loose and slide off the back onto the road, where they lie in
## the lane: loose rigid bodies on the wrecks layer, safe to stand on, light
## enough that a van that meets one is not wrecked. The drivers behind go
## round or stop short (the plan's orders).
##
## A spill the runner was not near for (a truck far ahead, a restart after
## the load went) is laid on the road where the plan says it lies, from the
## level's seed, so it is the same every time.
extends Hazard

const CRATE_SIZE := 1.3
const CRATE_MASS := 60.0
## The crates leave the deck backward at about this speed against the truck:
## the truck drives out from under its load.
const SLIDE := 12.0
## A shed crate slides freely until it is off the truck's back (at most this
## many seconds); then it grips the road and is slowed to rest (`DRAG`, 1/s).
const SLIDE_TIME := 2.0
const DRAG := 1.2
## Crates of a spill laid without its truck, and the metres of lane they cover.
const LAID := 12
const LAID_OVER := 20.0
const FLYING := 4.0             # m/s: a crate this fast is a danger to the runner

var crates: Array[RigidBody3D] = []
var _sliding: Array = []        # [crate, clock time it grips at the latest, its truck]
var _zones_done := 0
var _watched: Player = null

func _reset() -> void:
	for c in crates:
		if is_instance_valid(c):
			c.get_parent().remove_child(c)
			c.free()
	crates.clear()
	_sliding.clear()
	_zones_done = 0

func advance(player: Player, dt: float) -> void:
	if player != _watched and player != null and is_instance_valid(player):
		_watched = player
		player.thrown.connect(_on_thrown)
	super(player, dt)
	if run.sim == null:
		return
	var st: Dictionary = run.sim.hazard_switch(id)
	# The truck about to shed: hazard lights until its load goes.
	var truck_id := String(st.get("truck", ""))
	var zones: Array = st.get("zones", [])
	if truck_id != "" and _zones_done >= zones.size():
		var body := run.body_of(truck_id)
		if body != null and not body.has_meta("shedding"):
			var pv := run.sim.find(truck_id)
			if pv.has("shed_t"):
				body.set_meta("shedding", id)
				run._hazard_lights(body, float(pv.shed_t))
				var index := _loose_corner(body)
				if index >= 0:
					var size := (body.cargo_shapes[index].shape as BoxShape3D).size
					box(body.cargo_visuals[index], Vector3(size.x + 0.03, 0.22, size.z + 0.03),
						Vector3.ZERO, flat_material(Color("#ff9a37"), 0.7))
	while _zones_done < zones.size():
		_spill(zones[_zones_done])
		_zones_done += 1
	for i in range(_sliding.size() - 1, -1, -1):
		var c: RigidBody3D = _sliding[i][0]
		if not is_instance_valid(c):
			_sliding.remove_at(i)
		elif run.clock >= float(_sliding[i][1]) or _off(c, _sliding[i][2]):
			(c.physics_material_override as PhysicsMaterial).friction = 0.8
			c.linear_damp = DRAG
			c.angular_damp = DRAG
			_sliding.remove_at(i)

## Whether a crate is behind its truck's back end (or the truck is gone).
func _off(c: RigidBody3D, truck: Variant) -> bool:
	if not is_instance_valid(truck):
		return true
	var body := truck as Vehicle
	return (c.global_position - body.global_position).dot(body.global_transform.basis.z) > body.hull.aabb.end.z + CRATE_SIZE * 0.5

## The marked rear crate where the binding fails. Its signed side kick gives
## it a different path from the rest of the load as the truck pulls out.
func _loose_corner(body: Vehicle) -> int:
	var kick := float(params.get("side_kick", 0.0))
	var best := -INF
	var index := -1
	if is_zero_approx(kick):
		return index
	for i in body.cargo_shapes.size():
		var pos := body.cargo_shapes[i].position
		var score := pos.z + 0.01 * signf(kick) * pos.x
		if score > best:
			best = score
			index = i
	return index

## The load of a zone goes: off the truck when the truck is here with its
## crates on, else laid on the road where the plan has it.
func _spill(zone: Dictionary) -> void:
	var body := run.body_of(String(zone.truck))
	if body == null or body.cargo_shapes.is_empty() or absf(run.clock - float(zone.t)) > 0.5:
		_lay(zone)
		return
	if body.has_meta("shedding"):
		# Its warning is over: the lights go out.
		body.remove_meta("shedding")
		if body.has_meta("doomed"):
			body.remove_meta("doomed")
		var lights := body.get_node_or_null("HazardLights")
		if lights != null:
			lights.queue_free()
	var parent := body.get_parent()
	var before := parent.get_child_count()
	var corner := _loose_corner(body)
	body.spill_cargo()
	body.set_meta("plan_kind", String(LevelCatalog.VEHICLES[String(body.get_meta("plan_kind", "flatbed_crates"))].get("empty", "flatbed")))
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d|%s|%s" % [int(run.def.data.seed), id, zone.truck]).hash()
	var back := body.global_transform.basis.z
	var right := body.global_transform.basis.x
	for i in range(before, parent.get_child_count()):
		var c := parent.get_child(i) as RigidBody3D
		if c == null or not c.is_in_group("cargo"):
			continue
		c.mass = CRATE_MASS
		c.add_to_group("hazard_loose")
		c.set_meta("spill", id)
		var pm := PhysicsMaterial.new()
		pm.friction = 0.03
		c.physics_material_override = pm
		c.linear_velocity += back * SLIDE * rng.randf_range(0.85, 1.15) + right * rng.randf_range(-0.4, 0.4) + Vector3.UP * rng.randf_range(0.3, 1.0)
		c.angular_velocity += Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		if i - before == corner:
			var kick := float(params.side_kick)
			c.linear_velocity += right * kick + Vector3.UP * 5.0
			c.angular_velocity += back * signf(kick) * 3.0
		crates.append(c)
		_sliding.append([c, run.clock + SLIDE_TIME, body])

## The crates of a zone as they came to rest, without the truck.
func _lay(zone: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d|%s|%s|laid" % [int(run.def.data.seed), id, zone.truck]).hash()
	var side0 := run.def.lane_offset(float(zone.lane))
	var from := float(zone.from) + 4.0
	for i in LAID:
		var s := from + LAID_OVER * (float(i) + rng.randf_range(0.1, 0.9)) / float(LAID)
		var xf := run.road.frame(s, side0 + rng.randf_range(-0.9, 0.9))
		var c := RigidBody3D.new()
		c.name = "Spilled_%s_%d" % [id, i]
		c.mass = CRATE_MASS
		c.collision_layer = Layers.WRECKS
		c.collision_mask = Layers.VEHICLE_MASK
		c.add_to_group("cargo")
		c.add_to_group("hazard_loose")
		c.set_meta("spill", id)
		var pm := PhysicsMaterial.new()
		pm.friction = 0.6
		c.physics_material_override = pm
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3.ONE * CRATE_SIZE
		cs.shape = shape
		c.add_child(cs)
		var look := model("crate")
		if look != null:
			c.add_child(look)
		else:
			grey_box(c, Vector3.ONE * CRATE_SIZE, Vector3.ZERO)
		add_child(c)
		# On an upper road's lane the load lies on that road's deck.
		var deck := run.def.lane_height(int(zone.lane), s)
		c.global_transform = Transform3D(xf.basis * Basis(Vector3.UP, rng.randf_range(-0.7, 0.7)), xf.origin + xf.basis.y * (deck + CRATE_SIZE * 0.5 + 0.001))
		c.sleeping = true
		c.reset_physics_interpolation()
		crates.append(c)

func _warning(_player: Player) -> bool:
	return state == "warn"

## The player says something threw it: one of this spill's crates is a strike.
func _on_thrown(by: Object, _speed: float) -> void:
	if not by is RigidBody3D:
		return
	var i := crates.find(by as RigidBody3D)
	if i < 0 or _struck.has("crate%d" % i):
		return
	var key := "crate%d" % i
	_struck[key] = true
	_paid[key] = true
	if _near_key == key:
		_near_key = ""
	owner_hazards.struck.emit(id, "throw")

## Crates flying fast enough to push the runner hard: a close pass is a near miss.
func volumes() -> Array:
	var out: Array = []
	for i in crates.size():
		var c := crates[i]
		if not is_instance_valid(c) or c.linear_velocity.length() < FLYING or (c.linear_velocity - _frame_velocity()).length() < FLYING:
			continue
		var half := Vector3.ONE * CRATE_SIZE * 0.5
		out.append({"xform": c.global_transform, "box": AABB(-half, half * 2.0), "effect": "near", "key": "crate%d" % i})
	return out

## The velocity of what the runner stands on (a crate riding along with the traffic is no danger).
func _frame_velocity() -> Vector3:
	if _watched != null and is_instance_valid(_watched) and _watched.on_ground:
		return _watched.ground_velocity
	return Vector3.ZERO
