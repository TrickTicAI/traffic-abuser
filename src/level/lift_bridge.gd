## The lift bridge of a level in the running game (the plan's side is
## LevelLift): the leaf, a body of road that turns about its hinge on the
## level's clock; the vehicles on and near it, which ride its rails (see
## Rails) so that a truck parked on the leaf is fixed to it and turns with
## it; the booms, the towers' lamps, the water under it, and the deadline.
##
## LevelRun builds one when the level has a lift, calls reset() when a section
## is placed and advance() every tick.
class_name LiftBridge
extends Node3D

## For the sound and the HUD: the lift has started (bells), a tower lamp went
## out (`lit` are left), a truck broke the boom of a lane (lanes from 1).
signal started
signal lamp_out(lit: int)
signal boom_broke(lane: int)

## Vehicles this far before the hinge and past the tip ride the bridge's rails.
const BEFORE := 60.0
const HOLD_SPEED := 0.6          # m/s a truck at its station may still drive at, toward it (see _hold)
const HOLD_BELOW := 1.0          # m/s: slower than this
const HOLD_WITHIN := 6.0         # and this near its station, a truck is brought to it at HOLD_SPEED
const ARRIVE_SHORT := 2.0        # metres short of its station a truck arriving at speed is told to stop
const AFTER := 40.0
const THICK := 0.9
const BOOM_TIME := 0.6
const TOWER := 40.0
## The road as the vehicles on the bridge follow it: the level's road, bent up
## at the hinge by the leaf's angle. A vehicle on these rails is drawn to its
## place on the leaf every tick by its own driver (Vehicle on_rails), so it is
## a real moving body with the leaf's motion under the runner's feet, and
## nothing rests, slips or rolls. Distances along it are along the surface.
class Rails extends Road:
	var bridge: LiftBridge
	var main: Road

	func track_s(world: Vector3, guess: float) -> float:
		var lift := bridge.lift
		# The level road's own ruler runs flat under the leaf.
		var flat := guess if guess <= lift.pivot or guess >= lift.tip() else lift.pivot + (guess - lift.pivot) * cos(bridge.theta)
		var s := main.track_s(world, flat)
		if s <= lift.pivot or s >= lift.tip() or bridge.theta <= 0.0:
			return s
		var up := world.y - path.point(lift.pivot).y
		return lift.pivot + minf((s - lift.pivot) * cos(bridge.theta) + up * sin(bridge.theta), lift.length)

	func side_at(world: Vector3, s: float) -> float:
		var lift := bridge.lift
		return main.side_at(world, lift.pivot + (s - lift.pivot) * cos(bridge.theta) if s > lift.pivot and s < lift.tip() else s)

	## A point on the bent road's surface.
	func point(s: float, side: float) -> Vector3:
		var lift := bridge.lift
		if s <= lift.pivot or s >= lift.tip() or bridge.theta <= 0.0:
			return path.frame(s, side).origin
		var base := path.frame(lift.pivot, side)
		var u := s - lift.pivot
		return base.origin - base.basis.z * (u * cos(bridge.theta)) + Vector3.UP * (u * sin(bridge.theta))

	## The frame a vehicle with its middle at `s` is drawn to: on the chord
	## between two points of the bent surface a little behind and ahead of it,
	## so it tips over the hinge instead of snapping; on the leaf, a little
	## ahead of the leaf's own motion, which is how far the driver's pull lags.
	func frame(s: float, side := 0.0) -> Transform3D:
		var lift := bridge.lift
		if bridge.theta <= 0.0 or s < lift.pivot - 3.0 or s > lift.tip() + 3.0:
			return path.frame(s, side)
		var rear := point(s - 2.5, side)
		var nose := point(s + 2.5, side)
		var fwd := (nose - rear).normalized()
		var right := path.right(lift.pivot)
		var up := right.cross(fwd).normalized()
		var at := (rear + nose) * 0.5
		if s > lift.pivot and s < lift.tip():
			at += up * (bridge.omega * (s - lift.pivot) / Vehicle.RAIL_PULL)
		return Transform3D(Basis(right, up, -fwd), at)

var run: LevelRun
var lift: LevelLift
var theta := 0.0               # the leaf's angle now, radians
var omega := 0.0               # and how fast it grows
var since := -1.0              # seconds since the lift started (-1: not yet)
var leaf: AnimatableBody3D
var rails: Rails
## Vehicles riding the rails: instance id -> Vehicle.
var held := {}
## The ones of them at their stations, or creeping the last of the way to them: instance id -> true.
var _hold := {}
var lamps_lit := 0
var missed := false
var _hinge: Transform3D
var _width := 0.0
var _lamp_nodes: Array = []     # [MeshInstance3D], bottom to top, both towers
var _booms := {}                # lane -> {"arm": Node3D, "broken": bool, "down": 0 to 1, "wait": a truck that cannot stop is still coming}
var _lamps_shown := -1
var _debris: Array[Node] = []
var _base_depth := 4.0
var _index := {}                # plan id -> plan vehicle, near the bridge
var _index_time := -1.0

static func create(p_run: LevelRun) -> LiftBridge:
	var b := LiftBridge.new()
	b.name = "LiftBridge"
	b.run = p_run
	b.lift = p_run.plan.lift
	# After the traffic's own tick: it takes a vehicle near the runner off its rails.
	b.process_physics_priority = 100
	return b

func _ready() -> void:
	_base_depth = run.kill_depth
	var road := run.road
	_hinge = road.frame(lift.pivot)
	_width = road.right_edge() - road.left_edge()
	rails = Rails.new()
	rails.name = "Rails"
	rails.bridge = self
	rails.main = road
	rails.path = road.path
	rails.lanes = road.lanes
	rails.from_s = road.from_s
	rails.to_s = road.to_s
	rails.median = road.median
	add_child(rails)
	_build_leaf()
	_build_towers()
	_build_booms()
	_build_water()
	reset()

# ---- building ------------------------------------------------------------------------------

func _build_leaf() -> void:
	leaf = AnimatableBody3D.new()
	leaf.name = "Leaf"
	leaf.sync_to_physics = false
	leaf.collision_layer = Layers.DEADLY
	leaf.collision_mask = 0
	# In its place before it joins the world: a moving body that is given a new place is
	# driven there through everything between (see _put_leaf).
	leaf.transform = _hinge
	add_child(leaf)
	var mid := (run.road.left_edge() + run.road.right_edge()) * 0.5
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(_width, THICK, lift.length)
	cs.shape = shape
	cs.position = Vector3(mid, -THICK * 0.5, -lift.length * 0.5)
	leaf.add_child(cs)
	# The painted deck, hinge line and trusses travel together. Bearings stay fixed.
	var deck := Hazard.model("w1_lift_leaf")
	deck.position.x = mid
	deck.scale = Vector3(_width / 13.2, 1.0, lift.length / 40.0)
	leaf.add_child(deck)
	for side: float in [-1.0, 1.0]:
		var hinge := Hazard.model("w1_lift_hinge")
		hinge.transform = _hinge * Transform3D(Basis(Vector3.UP, PI if side < 0 else 0.0), Vector3(mid + side * _width * 0.5, 0.0, 0.0))
		add_child(hinge)

## The lift towers either side of the far road with the finish gate between
## them: the gate is the whole opening, from the water to the towers' tops.
func _build_towers() -> void:
	var gate := run.road.frame(lift.gate)
	var holder := Node3D.new()
	holder.name = "Towers"
	holder.transform = gate
	add_child(holder)
	var mid := (run.road.left_edge() + run.road.right_edge()) * 0.5
	# Keep the finish line open. The towers alone carry the countdown.
	var banner := TOWER - 2.5
	for side: float in [-1.0, 1.0]:
		var tower := Hazard.model("w1_lift_tower")
		tower.position.x = mid + side * _width * 0.5
		tower.rotation.y = PI if side < 0.0 else 0.0
		holder.add_child(tower)
		for i in 5:
			for prefix: String in ["light_count_", "fx_count_"]:
				var lens := tower.find_child(prefix + str(i), true, false) as MeshInstance3D
				lens.set_meta("lamp", 4 - i)
				_lamp_nodes.append(lens)
	var text := Label3D.new()
	text.name = "LastExit"
	text.text = "LAST EXIT"
	text.font_size = 256
	# Narrower than the opening between the towers and in front of the gate's own header, so no letter is hidden.
	text.pixel_size = 0.016
	text.outline_size = 24
	text.modulate = Color(0.75, 1.0, 0.8)
	text.position = Vector3(mid, banner, 1.25)
	holder.add_child(text)
	# The level's plain finish frame stands in the same place: the towers are the gate here.
	var plain := run.find_child("FinishGate", true, false) as Node3D
	if plain != null:
		plain.visible = false

func _build_booms() -> void:
	var at := run.road.frame(lift.booms)
	for lane in range(1, run.road.lanes + 1):
		var post := Hazard.model("w1_lift_boom")
		post.name = "Boom%d" % lane
		post.transform = at * Transform3D(Basis(), Vector3(run.road.lane_offset(lane - 1), 0.0, 0.0))
		add_child(post)
		var arm := post.find_child("boom", true, false) as Node3D
		_booms[lane] = {"arm": arm, "broken": false, "down": 0.0, "wait": false}

func _build_water() -> void:
	var water := MeshInstance3D.new()
	water.name = "Water"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(900.0, 700.0)
	water.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.02, 0.06, 0.1)
	mat.metallic = 0.6
	mat.roughness = 0.25
	water.material_override = mat
	var at := run.road.frame(lift.pivot + 80.0)
	water.position = at.origin + Vector3.DOWN * lift.water
	add_child(water)

# ---- running -------------------------------------------------------------------------------

## A section has been placed: the leaf is down, the lamps lit, the booms up,
## and no vehicle is on the rails yet.
func reset() -> void:
	held.clear()
	_hold.clear()
	_index.clear()
	_index_time = -1.0
	missed = false
	for d in _debris:
		if is_instance_valid(d):
			d.queue_free()
	_debris.clear()
	for lane: int in _booms:
		_booms[lane].broken = false
		_booms[lane].down = 0.0
		_booms[lane].wait = false
		(_booms[lane].arm as Node3D).visible = true
	_lamps_shown = -1
	_read_clock()
	_put_leaf()
	_pose()
	_adopt()

func _read_clock() -> void:
	since = lift.since(run.sim, run.clock) if run.sim != null else -1.0
	theta = lift.angle(since) if since >= 0.0 else 0.0
	omega = lift.turning(since) if since >= 0.0 else 0.0

## Every tick, after the plan's step.
func advance(player: Player, dt: float) -> void:
	var before := since
	_read_clock()
	if before < 0.0 and since >= 0.0:
		started.emit()
	for lane: int in _booms:
		# A boom comes down once the lift runs; in a lane that is not rerouted it
		# waits for the trucks already too close to stop.
		var boom: Dictionary = _booms[lane]
		if since >= 0.0 and not bool(boom.wait):
			boom.down = minf(float(boom.down) + dt / BOOM_TIME, 1.0)
	_pose()
	run.kill_depth = lift.kill_depth(run.player_s, _base_depth)
	_adopt()
	if since >= lift.deadline and not missed and player != null and player.alive and run.player_s < run.finish_s:
		missed = true
		run.fail(lift.fail)

## The leaf set down at its angle at once (a restart). Given a new transform
## while it is in the world, the physics would sweep it there in one tick, at
## that speed, through every truck between; out of the world it is just put.
func _put_leaf() -> void:
	if leaf.get_parent() == self:
		remove_child(leaf)
	leaf.transform = _hinge * Transform3D(Basis(Vector3.RIGHT, theta), Vector3.ZERO)
	add_child(leaf)

func _pose() -> void:
	leaf.transform = _hinge * Transform3D(Basis(Vector3.RIGHT, theta), Vector3.ZERO)
	lamps_lit = lift.lamps_lit(since)
	if lamps_lit != _lamps_shown:
		if _lamps_shown >= 0 and lamps_lit < _lamps_shown:
			lamp_out.emit(lamps_lit)
		_lamps_shown = lamps_lit
		for lamp: MeshInstance3D in _lamp_nodes:
			# They go out from the top down.
			lamp.visible = int(lamp.get_meta("lamp")) < lamps_lit
	for lane: int in _booms:
		(_booms[lane].arm as Node3D).rotation.z = deg_to_rad(80.0) * (1.0 - float(_booms[lane].down))

## The plan's vehicles near the bridge, by id (rebuilt when the plan has stepped).
func _plan_vehicle(id: String) -> Dictionary:
	if run.sim.time != _index_time:
		_index_time = run.sim.time
		_index.clear()
		for v: Dictionary in run.sim.vehicles:
			if float(v.s) > lift.pivot - BEFORE - 40.0:
				_index[String(v.id)] = v
	return _index.get(id, {})

## Which bodies ride the rails, and what their drivers are told.
func _adopt() -> void:
	if run.sim == null:
		return
	for iid: int in held.keys():
		if not is_instance_valid(held[iid]):
			held.erase(iid)
			_hold.erase(iid)
	for lane: int in _booms:
		_booms[lane].wait = false
	for id: String in run.bodies:
		var body := run.body_of(id)
		if body == null or not is_instance_valid(body) or body.is_wreck or body.has_meta("upper") or body.has_meta("lift_dropped"):
			continue
		var iid := body.get_instance_id()
		var on := body.s > lift.pivot - BEFORE and body.s < lift.tip() + AFTER
		var pv := _plan_vehicle(id)
		if on and not held.has(iid):
			held[iid] = body
			body.road = rails
			if not pv.is_empty() and float(pv.s) > lift.pivot - 3.0 and float(pv.s) < lift.tip():
				# It got its body where the plan has it, up the leaf: put it on the leaf at once.
				body.s = float(pv.s)
				body.global_transform = rails.frame(body.s, body.lane_offset)
				body.linear_velocity = -body.global_transform.basis.z * float(pv.v)
				body.angular_velocity = Vector3.ZERO
				body.reset_physics_interpolation()
		elif not on and held.has(iid):
			held.erase(iid)
			_hold.erase(iid)
			body.road = run.road
			body.stop_at = NAN
			continue
		if not on:
			continue
		body.on_rails = true
		if pv.has(LevelLift.FALLING):
			_fall(iid, body, pv)
			continue
		match String(pv.get("lift", "")):
			"park":
				# Its front as the plan measures it (a carrier's reaches past its body's own).
				var want := float(pv.station) - float(pv.half) + body.half_length
				var room := want - (body.s + body.half_length)
				if pv.has("stationed") or (absf(body.speed) < HOLD_BELOW and room < HOLD_WITHIN):
					_hold[iid] = true
				# A truck braking from speed runs on past the place it is told to
				# stop at (its driver follows the braking curve a third of a second
				# late): it is told a place short of its station, and creeps the
				# rest (see _physics_process).
				body.stop_at = want if _hold.has(iid) else want - ARRIVE_SHORT
				body.brake = 2.0 * LevelLift.PARK_BRAKE
			"boom":
				body.stop_at = lift.booms - LevelLift.BOOM_STOP
			"queue":
				var tail: Dictionary = run.sim.lift.get("tail", {})
				body.stop_at = float(tail.get(run.def.lane_at(body.side), lift.pivot - LevelLift.DECK_MARGIN + LevelSim.CAUTION_STOP)) - LevelSim.CAUTION_STOP
		# The booms are down: the first truck through one breaks it.
		if since >= 0.0:
			var lane := run.def.lane_at(body.side)
			var boom: Dictionary = _booms.get(lane, {})
			var going := ["park", "run"].has(String(pv.get("lift", ""))) and body.s - body.half_length < lift.booms
			if not boom.is_empty() and going and not lift.lanes.has(lane):
				boom.wait = true
			elif not boom.is_empty() and not bool(boom.broken) and float(boom.down) > 0.5 and body.s + body.half_length >= lift.booms \
					and body.s - body.half_length < lift.booms and body.speed > 2.0:
				_break_boom(lane, body)

## The traffic's own tick may have taken a vehicle near the runner off its
## rails; on the bridge they stay on them.
func _physics_process(_dt: float) -> void:
	for iid: int in held:
		var body: Vehicle = held[iid]
		if is_instance_valid(body) and not body.is_wreck:
			body.on_rails = true
			if _hold.has(iid):
				# At its station on a road that turns under it. A vehicle reads its speed
				# along its own nose, the leaf's turning shows up in that as a
				# little speed backwards, and a driver told to stand still would
				# let it creep down the leaf (4 m in one lift). So it is still
				# driving, gently, at its station: it looks at that and not at
				# the truck parked 2 m ahead of it.
				body.cruise_speed = HOLD_SPEED
				body.blind = true

## The last truck's fall (LevelLift's header): on the rails it slides
## sideways (LevelLift.SIDE_RATE) off the leaf's edge and is let go once its
## whole body is past the edge, rolling toward the water, so it falls clear.
## (Let go on the tilted leaf, its tyres would let it slide down the leaf into
## the truck behind.) Traffic frees it far below.
func _fall(iid: int, body: Vehicle, pv: Dictionary) -> void:
	_hold.erase(iid)
	body.blind = true
	body.stop_at = NAN
	var dir := 1.0 if String((pv[LevelLift.LAST] as Dictionary).fall) == "right" else -1.0
	body.cruise_speed = 0.0
	body.pull_over(dir * (lift.fall_edge(body.kind) + 2.0), LevelLift.SIDE_RATE)
	if body.lane_offset * dir >= lift.fall_edge(body.kind):
		_drop(iid, body)
		body.angular_velocity += -body.global_transform.basis.z * (dir * 1.5)       # rolls over toward the water

## Let the last truck go: off the rails and the bridge's driving, on the level
## road's ruler, falling with the motion it has.
func _drop(iid: int, body: Vehicle) -> void:
	held.erase(iid)
	_hold.erase(iid)
	body.set_meta("lift_dropped", true)
	body.hazard = true
	body.road = run.road
	body.on_rails = false
	body.stop_at = NAN

func _break_boom(lane: int, by: Vehicle) -> void:
	var boom: Dictionary = _booms[lane]
	boom.broken = true
	boom_broke.emit(lane)
	var arm := boom.arm as Node3D
	arm.visible = false
	# Two halves thrown ahead and out to the shoulders. They touch nothing but the road.
	for k in 2:
		var piece := RigidBody3D.new()
		piece.name = "BoomPiece"
		piece.mass = 30.0
		piece.collision_layer = 0
		piece.collision_mask = Layers.DEADLY | Layers.STATIC_SAFE
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(Road.LANE_WIDTH * 0.5 - 0.2, 0.16, 0.16)
		cs.shape = shape
		piece.add_child(cs)
		Hazard.box(piece, shape.size, Vector3.ZERO, Hazard.stripe_material())
		add_child(piece)
		piece.global_transform = arm.global_transform * Transform3D(Basis(), Vector3(Road.LANE_WIDTH * (0.25 + 0.5 * float(k)), 0.0, 0.0))
		var fwd := -by.global_transform.basis.z
		var out := by.global_transform.basis.x * (1.0 if k == 1 else -1.0)
		piece.linear_velocity = fwd * (by.speed * 0.8) + out * 5.0 + Vector3.UP * 5.0
		piece.angular_velocity = Vector3(3.0, 7.0 * (1.0 if k == 1 else -1.0), 2.0)
		_debris.append(piece)

## Where a body on the bridge is on the level's own ruler: metres along the
## level road (not along the leaf) and right of its driving line.
func place_of(body: Vehicle) -> Vector2:
	var s := run.road.track_s(body.global_position, lift.pivot + (body.s - lift.pivot) * cos(theta) if body.s > lift.pivot and body.s < lift.tip() else body.s)
	return Vector2(s, run.road.side_at(body.global_position, s))

## Whether a boom is broken (lanes from 1).
func boom_broken(lane: int) -> bool:
	return bool((_booms.get(lane, {}) as Dictionary).get("broken", false))
