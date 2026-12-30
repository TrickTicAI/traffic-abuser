## A vehicle: one rigid body (Jolt) whose collision hull and drawn model move
## together. It stands on four wheel rays (spring, damper, tyre grip) and a
## driver model pushes it along a lane of a Road: target speed, steering toward
## the lane line, distance keeping to the vehicle ahead. Nothing sets its
## transform after it is spawned.
##
## Far from the runner a vehicle may be put "on rails" (Traffic decides): the
## same driver, but the body is steered along its lane by its velocity instead
## of standing on wheel forces. That costs a fraction of the wheel physics. It
## is a full rigid body all the same, and it is back on its wheels well before
## the runner can reach it.
##
## A vehicle becomes a wreck when a level says so (wreck()), when one tick's
## impacts change its velocity by WRECK_DELTA_V or more, when it tilts past
## WRECK_TILT_DEG, or when it has spun WRECK_SPIN_DEG off its lane's direction.
## A wreck has no driver, its wheels are locked, it moves to the wrecks layer
## and it tumbles freely. Wrecks stay safe to stand on.
##
## Tight bends. Where the road from half of BEND_WINDOW behind
## the vehicle to past the driver's look-ahead has an arc sharper than BEND_K
## (a radius under 200 m), the driver gets help the tyres alone cannot give: a
## cornering force at the centre of mass that supplies the lane's centripetal
## acceleration (v² times the lane's curvature), steering fed forward from the
## curvature averaged over BEND_WINDOW metres (so the arc's start becomes a
## short transition curve) and a yaw torque that turns a long body into the
## arc on time. A vehicle holds its lane at its cruising speed round an arc
## down to 45 m. All of it is the vehicle's own forces, and none of it rolls the
## body: the collision hull stays as level across as the tyres leave it (under
## a degree), so its roofs are where the level plan and the runner's edge and
## jump logic expect them. On straights and on arcs of 200 m or wider none of
## this runs: the code path is the one from before, so every shipped level
## (main roads' arcs 400 m and wider, upper roads' swings 220 m) drives exactly
## as it did.
##
## The lean to the outside of a tight bend is drawn, not simulated (`lean`):
## the model and the strapped cargo's models roll about a line along the
## vehicle through the middle of its main top (Hull.tops, the largest), so the
## drawn roof stays over the hull's roof and the wheels swing toward the inside
## of the bend. The hull, the cargo's collision shapes, the wheel rays and the
## tops never roll. It is set once per physics tick (_physics_process), so
## physics interpolation draws it smoothly between ticks.
##
## slide_wide(): an authored loss of the bend. The driver stops steering, the
## tyres keep a fraction of their grip, the rear steps out (the nose turns
## SLIDE_YAW_DEG toward the inside of its travel): for SLIDE_STEP it still
## follows the arc and turns about its front end, nose on its lane line and
## the rear swinging out (the step-out, so the truck behind sees it coming),
## then the arc is let go and a push carries it outward over the paved edge
## and off the map. A slider stays on the
## vehicles layer (it is still a moving truck, not a safe wreck), leads nobody
## from the moment it starts (Traffic skips it as a leader), never goes on
## rails, is never judged a wreck by _check_wreck (so strapped cargo stays
## strapped) and gets no bend help. SLIDE_CLEAR_TIME and its kin say how long
## it sweeps the lanes outside it.
class_name Vehicle
extends RigidBody3D

signal wrecked(vehicle: Vehicle, reason: String)
signal warned(vehicle: Vehicle)                # it is about to crash: the signal the player gets first
signal slid(vehicle: Vehicle)                  # slide_wide() started: it is leaving the road

const RAY_TOP := 1.0              # a wheel ray starts this far above the road (vehicle frame)
const SUSPENSION_HZ := 3.0        # natural frequency of each corner
const SUSPENSION_DAMPING := 1.0   # damping ratio; 1 is critical, so roofs do not bob
const GRIP := 1.1                 # tyre friction coefficient
const ACCEL := 4.0                # m/s² the driver may ask for
const BRAKE := 9.0
const MAX_STEER := 0.5            # rad
const STEER_RATE := 1.6           # rad/s
const LANE_CHANGE_SPEED := 1.6    # m/s sideways during a lane change
const LINE_GAIN := 0.06           # rad of steering per metre off the lane line
const MIN_GAP := 4.0              # metres kept to the vehicle ahead...
const HEADWAY := 0.6              # ...plus this many seconds of travel
const WRECK_DELTA_V := 4.0        # m/s: how much one tick's impacts change the vehicle's velocity
const WRECK_TILT_DEG := 40.0
const WRECK_SPIN_DEG := 60.0
const RAIL_PULL := 5.0            # 1/s: how fast a vehicle on rails closes on its lane line and the road's height
const RAIL_TURN := 6.0            # 1/s: ...and on the road's direction

# Tight bends: see the header. Nothing here applies where no arc is sharper than BEND_K.
const BEND_K := 1.0 / 200.0       # 1/m: the bend model starts past this curvature (a radius under 200 m;
                                  # the upper roads' 220 m swings and every main road arc stay on the old path)...
const BEND_FULL_K := 1.0 / 160.0  # ...and has its full weight from this one
const BEND_WINDOW := 14.0         # m: curvature is averaged over this much road centred on the vehicle,
                                  # so the help and the lean ramp in like a transition curve
const BEND_LINE_HZ := 0.6         # how fast the bend steering closes on the lane line
# The drawn lean (see the header): the model only, never the hull.
const LEAN_MAX_DEG := 10.0        # lean = LEAN_MAX (1 - e^(-a/LEAN_A0)) times the bend's weight,
const LEAN_A0 := 9.5              # m/s²: a = v² k of the lane: 3° at 150 m and 22.5 m/s, 7 to 8.3° at 45 m
                                  # and 22.5 to 27.5 m/s (the middle lane)...
const LEAN_CAP_DEG := 8.5         # ...and never past this, so a 2.6 m wide drawn roof stays within 0.2 m
                                  # of the hull's at its edges
const LEAN_RATE_DEG := 20.0       # °/s at most, so it eases in and out over about half a second
const CARGO_EASE := 0.15          # s a spilled crate's model takes to come level with its body

# slide_wide(): the timings a level plan may rely on, measured by tests/vehicle/test_slide.gd for a
# van, a flatbed and a tanker at 22.5 and 27.5 m/s, called 15 m into a 45, 60 or 90 m arc of a
# three-lane road (from the outer lane 1.24 to 1.62 s, the median 1.40 s, and at most 38.5 m;
# from the middle lane 1.56 to 2.04 s and at most 48.0 m). From the call until the whole hull is
# outside the paved edge the vehicle sweeps its own lane and every lane outside it; it never
# enters the lane inside its own. The first SLIDE_STEP of it is the step-out: the nose stays on
# its lane line and the rear swings out (1.5 m for a van, 2.2 to 3.3 m for a flatbed or tanker),
# so the truck behind sees it coming. On a straight (no arc to throw it out) it is slower:
# 2.1 s and 56 m from the outer lane.
const SLIDE_GRIP := 0.3           # share of the tyres' grip left while sliding
const SLIDE_PUSH := 5.0           # m/s² outward across the road while any wheel is on it
const SLIDE_STEP := 0.35          # s of the step-out: the body turns about its front end, nose on its lane
const SLIDE_STEP_YAW_DEG := 12.0  # line, to this far toward the inside, and the rear swings out; then...
const SLIDE_STEP_PULL := 10.0     # 1/s (how firmly the step-out keeps to that)
const SLIDE_STEP_OVER := 0.3      # m the rear's corner may swing past the paved edge in the step-out
const SLIDE_LET_GO := 1.0         # s: ...the push, and the arc it was held on let go over this long
const SLIDE_YAW_DEG := 25.0       # the nose turns this far toward the inside of its travel
const SLIDE_YAW_K := 50.0         # 1/s²: how hard the yaw is held there...
const SLIDE_YAW_D := 12.0         # 1/s: ...and damped against the turn of the travel
const SLIDE_CLEAR_TIME := 1.8     # s from the call until the whole hull is outside the paved edge, from the outer lane
const SLIDE_TRAVEL := 43.0        # m along the road it goes in that time, from the outer lane
const SLIDE_CLEAR_TIME_MIDDLE := 2.3   # s, the same from the middle lane of three
const SLIDE_TRAVEL_MIDDLE := 53.0      # m, the same from the middle lane of three

var kind := ""
var hull: Hull
var road: Road
var lane := 0
var lane_offset := 0.0            # metres right of the centre line the driver steers to
var lane_target := 0.0            # where a lane change is heading
var lane_rate := LANE_CHANGE_SPEED   # m/s sideways toward lane_target
var cruise_speed := 20.0          # the speed the plan asks for (m/s, world)
var s := 0.0                      # distance along the road, tracked every tick
var side := 0.0                   # metres right of the centre line
var speed := 0.0                  # along the vehicle's own forward axis
var leader: Vehicle = null        # set by Traffic
var stop_at := NAN                # brake to a halt with the front at this distance along the road
var min_gap := MIN_GAP
var brake := BRAKE                # m/s² this driver brakes with at most
var headway := HEADWAY
var is_wreck := false
var hazard := false               # warned: in trouble, about to crash
var on_rails := false:            # far from the runner: follows its lane without wheel physics (set by Traffic)
	set(on):
		if on != on_rails and not is_wreck and not (on and sliding):
			on_rails = on
			# Guided along the road, its hull has no business with the road surface.
			collision_mask = (Layers.VEHICLE_MASK & ~Layers.DEADLY) if on else Layers.VEHICLE_MASK
var blind := false                # the driver does not see the vehicle ahead (a staged rear-end crash)
var wreck_reason := ""
var half_length := 3.5
var wheels_down := 0              # wheel rays touching ground this tick
var visual: Node3D
var sliding := false              # slide_wide() was called: it is leaving the road and does not come back
var lean := 0.0                   # rad: the drawn lean (the model's roll on the hull), positive to the right (read only)
var cargo_shapes: Array[CollisionShape3D] = []
var cargo_visuals: Array[Node3D] = []

var _wheel_local: Array[Vector3] = []
var _wheel_load: Array[float] = []      # static load per wheel (N)
var _wheel_mass: Array[float] = []
var _sag := 0.05
var _steer := 0.0
var _predicted := Vector3.INF          # the velocity our own forces alone give us by the next tick
var _ray := PhysicsRayQueryParameters3D.new()
var _gravity := 20.0
var _lean_target := 0.0                # rad: the drawn lean the bend asks for now (0 off tight bends)
var _lean_drawn := 0.0                 # rad: the lean the models were last set to
var _lean_pivot := Vector3.ZERO        # the line the models roll about: the middle of the main top, along z
var _bent := false                     # the bend model had the wheels (or the rails) this tick
var _slide_dir := 0.0                  # +1 sliding to the right, -1 to the left
var _slide_inner := 0.0                # the inner line of the lane it slid from, metres outward (times _slide_dir)
var _slide_travel := NAN               # heading of the travel last tick (rad), for the slide's yaw damping
var _slide_time := 0.0                 # s since slide_wide()

static var _scenes := {}

## Build a vehicle of `kind`. Add it to the tree, then call place().
static func create(p_kind: String) -> Vehicle:
	var v := Vehicle.new()
	v.build(p_kind)
	return v

## Give this body the hull, model, cargo and wheels of `p_kind` (create() does
## this; test fixtures that subclass Vehicle call it themselves).
func build(p_kind: String) -> void:
	kind = p_kind
	hull = Hull.of(p_kind)
	mass = hull.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = hull.center_of_mass
	collision_layer = Layers.VEHICLES
	collision_mask = Layers.VEHICLE_MASK
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.05
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.0
	physics_material_override = pm
	hull.attach(self)
	half_length = maxf(-hull.aabb.position.z, hull.aabb.end.z)
	visual = _model(p_kind)
	visual.name = "Model"
	add_child(visual)
	for c in hull.cargo:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = c.size
		cs.shape = box
		cs.position = c.center
		add_child(cs)
		cargo_shapes.append(cs)
		var m := _model(c.model)
		m.position = c.center
		add_child(m)
		cargo_visuals.append(m)
	add_to_group("vehicles")
	_setup_wheels()
	_lean_pivot = main_top_centre()
	visual.set_meta("lean_rest", visual.transform)
	for m in cargo_visuals:
		m.set_meta("lean_rest", m.transform)

## The middle of the main walkable top (the largest of hull.tops that is not
## strapped cargo), in the vehicle's frame: the drawn lean rolls about a line
## along the vehicle through it. The road under the middle when there is none.
func main_top_centre() -> Vector3:
	var best := {}
	var area := -1.0
	for t: Dictionary in hull.tops:
		var a := (float(t.x1) - float(t.x0)) * (float(t.z1) - float(t.z0))
		if not bool(t.get("cargo", false)) and a > area:
			area = a
			best = t
	if best.is_empty():
		return Vector3.ZERO
	return Vector3((float(best.x0) + float(best.x1)) * 0.5, (float(best.y0) + float(best.y1)) * 0.5, 0.0)

## Signed distance from a point in this vehicle's frame to its solid volume:
## the hull and any cargo still strapped on. Negative inside.
func sdf(local: Vector3) -> float:
	var best := hull.sdf(local)
	for cs in cargo_shapes:
		var d: Vector3 = (local - cs.position).abs() - (cs.shape as BoxShape3D).size * 0.5
		best = minf(best, Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0.0))
	return best

static func _model(p_name: String) -> Node3D:
	if not _scenes.has(p_name):
		_scenes[p_name] = load("res://assets/models/%s.glb" % p_name)
	return (_scenes[p_name] as PackedScene).instantiate()

func _setup_wheels() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	_sag = _gravity / pow(TAU * SUSPENSION_HZ, 2.0)
	var front_share := clampf((hull.rear_z - hull.center_of_mass.z) / (hull.rear_z - hull.front_z), 0.2, 0.8)
	for z in [hull.front_z, hull.rear_z]:
		for x in [-hull.half_track, hull.half_track]:
			_wheel_local.append(Vector3(x, RAY_TOP, z))
			var share := (front_share if z == hull.front_z else 1.0 - front_share) * 0.5
			_wheel_load.append(mass * _gravity * share)
			_wheel_mass.append(mass * share)
	_ray.collision_mask = Layers.WHEEL_MASK

## Spawn placement (the only time a transform is set): on `p_road`, in `p_lane`,
## `p_s` metres along it, already moving at `p_speed`.
func place(p_road: Road, p_lane: int, p_s: float, p_speed: float) -> void:
	road = p_road
	lane = p_lane
	lane_offset = road.lane_offset(p_lane)
	lane_target = lane_offset
	cruise_speed = p_speed
	s = p_s
	side = lane_offset
	speed = p_speed
	global_transform = road.frame(p_s, lane_offset)
	linear_velocity = -global_transform.basis.z * p_speed
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()

## Velocity of the point of this body at `world` (the body's own motion there).
func velocity_at(world: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(world - global_transform * center_of_mass)

## Move to another lane over a few seconds.
func change_lane(p_lane: int) -> void:
	lane = clampi(p_lane, 0, road.lanes - 1)
	lane_target = road.lane_offset(lane)
	lane_rate = LANE_CHANGE_SPEED

## Steer to a line `p_side` metres right of the centre line that need not be
## a lane (a shoulder, a median), moving sideways at `rate` m/s.
func pull_over(p_side: float, rate := LANE_CHANGE_SPEED) -> void:
	lane_target = p_side
	lane_rate = rate

## Signal trouble ahead of a crash (hazard lights, a warning sound): the
## vehicle still drives.
func warn() -> void:
	if hazard:
		return
	hazard = true
	warned.emit(self)

## The driver loses the bend: from this tick the vehicle slides wide and off
## the road (see the header). `dir` +1 is to the vehicle's right, -1 to its
## left, 0 to the outside of the arc it is on (on a straight, to the right).
## Call warn() at least a second before.
func slide_wide(dir := 0.0) -> void:
	if sliding or is_wreck:
		return
	if dir == 0.0:
		var k := _bend_k() if road != null else 0.0
		dir = -1.0 if k < 0.0 else 1.0      # a left bend (k > 0) has its outside on the right
	on_rails = false
	sliding = true
	_slide_dir = signf(dir)
	_slide_inner = lane_offset * _slide_dir - Road.LANE_WIDTH * 0.5
	stop_at = NAN
	leader = null
	if is_inside_tree():
		for other in get_tree().get_nodes_in_group("vehicles"):
			if other is Vehicle and (other as Vehicle).leader == self:
				(other as Vehicle).leader = null
	slid.emit(self)

## A staged crash: the vehicle loses its back end (`spin` rad/s of yaw, the
## sign picks the side) and is a wreck from this tick.
func crash(spin := 0.5) -> void:
	if is_wreck:
		return
	angular_velocity += global_transform.basis.y * spin
	wreck("crash")

## End the driver: the vehicle is a wreck from now on.
func wreck(reason := "event") -> void:
	if is_wreck:
		return
	on_rails = false
	is_wreck = true
	wreck_reason = reason
	_lean_target = 0.0                # the drawn lean eases out (_physics_process)
	collision_layer = Layers.WRECKS
	can_sleep = true
	leader = null
	spill_cargo()
	wrecked.emit(self, reason)

## The walkable tops right now, in the vehicle's frame (see Hull.tops). The
## tops of strapped cargo go away when it is spilled.
func tops() -> Array[Dictionary]:
	if not cargo_shapes.is_empty():
		return hull.tops
	return hull.tops.filter(func(t: Dictionary) -> bool: return not bool(t.get("cargo", false)))

## The crane's first top is the sliver of cab beside its boom. Start on
## the walkway above it. Other vehicles start on their first top.
func riding_top() -> Dictionary:
	return hull.tops[1] if kind == "crane_truck" else hull.tops[0]

## A place to stand in the vehicle's frame: the free spot
## nearest its middle, clear of strapped cargo.
func stand_point() -> Vector3:
	var top := riding_top()
	var mid := Vector3((float(top.x0) + float(top.x1)) * 0.5, 0.0, (float(top.z0) + float(top.z1)) * 0.5)
	var best := mid
	var best_d := INF
	var margin := Player.RADIUS + 0.15
	var z := float(top.z0) + 0.5
	while z <= float(top.z1) - 0.5:
		var x := float(top.x0) + 0.5
		while x <= float(top.x1) - 0.5:
			var y := hull.top_height(x, z, false)
			var free := true
			for c: Dictionary in hull.cargo if not cargo_shapes.is_empty() else []:
				var centre: Vector3 = c.center
				var half: Vector3 = (c.size as Vector3) * 0.5
				if absf(x - centre.x) < half.x + margin and absf(z - centre.z) < half.z + margin and centre.y + half.y > y + 0.05 and centre.y - half.y < y + Player.HEIGHT:
					free = false
					break
			var d := Vector2(x - mid.x, z - mid.z).length()
			if free and d < best_d:
				best_d = d
				best = Vector3(x, y, z)
			x += 0.2
		z += 0.25
	if best_d == INF:
		best.y = hull.top_height(mid.x, mid.z, false)
	return best

## Take the strapped cargo off (an empty flatbed). For spawning: nothing is
## left behind.
func clear_cargo() -> void:
	for cs in cargo_shapes:
		cs.free()
	for m in cargo_visuals:
		m.free()
	cargo_shapes.clear()
	cargo_visuals.clear()

## Cut the cargo loose: each strapped box becomes a rigid body where it is,
## moving as the vehicle moves there.
func spill_cargo() -> void:
	if cargo_shapes.is_empty():
		return
	for i in cargo_shapes.size():
		var cs := cargo_shapes[i]
		var crate := RigidBody3D.new()
		crate.name = "Cargo"
		crate.mass = 150.0
		crate.collision_layer = Layers.WRECKS
		crate.collision_mask = Layers.VEHICLE_MASK
		crate.add_to_group("cargo")
		var pm := PhysicsMaterial.new()
		pm.friction = 0.6
		crate.physics_material_override = pm
		var shape := CollisionShape3D.new()
		shape.shape = cs.shape
		crate.add_child(shape)
		var model := cargo_visuals[i]
		var at := cs.global_transform
		# The crate's body starts where its collision box was; its model starts
		# where it was drawn (leaned with the vehicle) and comes level with the
		# body over CARGO_EASE, so nothing snaps.
		var drawn := at.affine_inverse() * model.global_transform
		remove_child(model)
		model.remove_meta("lean_rest")
		model.transform = drawn
		crate.add_child(model)
		get_parent().add_child(crate)
		crate.global_transform = at
		crate.linear_velocity = velocity_at(at.origin)
		crate.angular_velocity = angular_velocity
		crate.reset_physics_interpolation()
		if not drawn.is_equal_approx(Transform3D.IDENTITY):
			var level_out := crate.create_tween()
			level_out.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			level_out.tween_property(model, "transform", Transform3D.IDENTITY, CARGO_EASE)
		cs.queue_free()
	cargo_shapes.clear()
	cargo_visuals.clear()

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	var xf := state.transform
	var up := xf.basis.y
	var fwd := -xf.basis.z
	var v := state.linear_velocity
	var w := state.angular_velocity
	var com := xf * center_of_mass
	speed = v.dot(fwd)
	if road != null:
		s = road.track_s(xf.origin, s)
		side = road.side_at(xf.origin, s)

	# How much the last step's contacts changed our velocity: what we have now
	# against what our own forces alone would have given.
	var jolt := (v - _predicted).length() if _predicted.is_finite() else 0.0
	if not is_wreck and not sliding:
		_check_wreck(up, fwd, jolt)

	# The bend model: its weight this tick (0 on straights and wide arcs, where
	# everything below runs exactly as before) and the curvature of our lane.
	# The lean it asks for is only drawn (_physics_process).
	var bend := 0.0
	var k_lane := 0.0
	if road != null and not is_wreck and not sliding:
		bend = clampf((_bend_reach() - BEND_K) / (BEND_FULL_K - BEND_K), 0.0, 1.0)
		if bend > 0.0:
			var k := _bend_k()
			k_lane = k / (1.0 + k * lane_offset)
	var a := speed * speed * absf(k_lane)
	_lean_target = signf(k_lane) * minf(deg_to_rad(LEAN_MAX_DEG) * (1.0 - exp(-a / LEAN_A0)) * bend, deg_to_rad(LEAN_CAP_DEG))
	var bent := bend > 0.0
	_bent = bent

	if on_rails and not is_wreck and road != null:
		if bent:
			_ride_rails_bent(state, dt, k_lane * bend)
		else:
			_ride_rails(state, dt)
		return

	# Driver: the acceleration it wants and the steering angle.
	var accel_cmd := 0.0
	var steer_target := 0.0
	if sliding:
		pass                          # nobody steers: the slide below has the vehicle
	elif not is_wreck and road != null:
		lane_offset = move_toward(lane_offset, lane_target, lane_rate * dt)
		accel_cmd = clampf((_desired_speed() - speed) * 3.0, -brake, ACCEL) + _gravity * fwd.y
		# Pure pursuit toward a point on the lane line ahead.
		var look := clampf(speed * 0.7, 6.0, 25.0)
		var target := road.path.point(s + look) + road.path.right(s + look) * lane_offset
		var to := xf.affine_inverse() * target
		var alpha := atan2(to.x, -to.z)
		# ...plus a little against the distance from the line itself, or a long
		# vehicle rides the inside of every curve.
		steer_target = clampf(atan2(2.0 * (hull.rear_z - hull.front_z) * sin(alpha), look) - (side - lane_offset) * LINE_GAIN, -MAX_STEER, MAX_STEER)
		if bend > 0.0:
			steer_target = lerpf(steer_target, _bend_steer(fwd, k_lane), bend)
	_steer = move_toward(_steer, steer_target, STEER_RATE * dt)
	if bent or sliding:
		_wheels_bent(state, dt, accel_cmd, k_lane * bend)
		return

	# Wheels: spring and damper along the ground normal, tyre grip in its plane.
	var space := state.get_space_state()
	var pushed := Vector3.ZERO
	var k_damp := 2.0 * SUSPENSION_DAMPING * TAU * SUSPENSION_HZ
	wheels_down = 0
	for i in 4:
		var top: Vector3 = xf * _wheel_local[i]
		_ray.from = top
		_ray.to = top - up * (RAY_TOP + _sag)
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			continue
		wheels_down += 1
		var p: Vector3 = hit.position
		var n: Vector3 = hit.normal
		var d := top.distance_to(p)
		var vp := v + w.cross(p - com)
		var load := _wheel_load[i] * (1.0 + (RAY_TOP - d) / _sag) - k_damp * _wheel_mass[i] * vp.dot(n)
		load = clampf(load, 0.0, _wheel_load[i] * 6.0)
		var f_dir := fwd
		if i < 2 and _steer != 0.0:
			f_dir = fwd.rotated(up, -_steer)
		f_dir = (f_dir - n * f_dir.dot(n)).normalized()
		var s_dir := f_dir.cross(n)
		var f_long: float
		if is_wreck:
			f_long = -vp.dot(f_dir) * _wheel_mass[i] / dt * 0.5      # locked wheels
		else:
			f_long = accel_cmd * _wheel_mass[i]
		var f_lat := -vp.dot(s_dir) * _wheel_mass[i] / dt * 0.5
		var limit := GRIP * load
		var mag := sqrt(f_long * f_long + f_lat * f_lat)
		if mag > limit and mag > 0.0:
			f_long *= limit / mag
			f_lat *= limit / mag
		# Grip acts half way up to the centre of mass, which keeps cornering roll small.
		var at := p + up * (center_of_mass.y * 0.5) - xf.origin
		state.apply_force(n * load, p - xf.origin)
		state.apply_force(f_dir * f_long + s_dir * f_lat, at)
		pushed += n * load + f_dir * f_long + s_dir * f_lat
	_predicted = v + (pushed / mass + Vector3.DOWN * _gravity * gravity_scale) * dt

## The road's curvature (1/m, + turns left) averaged over BEND_WINDOW metres
## centred on the vehicle: exactly the turn of the road across the window
## divided by its length, so a sharp arc's start becomes a ramp.
func _bend_k(at := NAN) -> float:
	var mid := s if is_nan(at) else at
	var half := BEND_WINDOW * 0.5
	return angle_difference(road.path.heading(mid - half), road.path.heading(mid + half)) / BEND_WINDOW

## The sharpest |curvature| of the road from half a window behind the vehicle
## to as far ahead as the driver looks (and half a window more): the bend model
## takes over the driver before its look-ahead reaches a tight arc.
func _bend_reach() -> float:
	var from := s - BEND_WINDOW * 0.5
	var to := s + BEND_WINDOW * 0.5 + 25.0
	return road.path.max_curve(from, to)

## The steering on a tight bend (positive is to the right): the angle the
## lane's curvature asks of the wheelbase, plus feedback on the distance from
## the lane line and on the heading against the one a vehicle of this
## wheelbase has on that curve, tuned for the speed so the correction is
## critically damped at BEND_LINE_HZ.
func _bend_steer(fwd: Vector3, k: float) -> float:
	var base := hull.rear_z - hull.front_z
	var v := maxf(speed, 5.0)
	var omega := TAU * BEND_LINE_HZ
	var heading := atan2(-fwd.x, -fwd.z)
	var want := road.path.heading(s) - atan(hull.rear_z * k)
	var left := atan(base * k) + (side - lane_offset) * omega * omega * base / (v * v) - angle_difference(want, heading) * 2.0 * omega * base / v
	return clampf(-left, -MAX_STEER, MAX_STEER)

## The wheels on a tight bend or in a slide: the same springs, dampers and
## tyres, with the body's roll rate left out of the tyres' slip, plus the
## cornering force at the centre of mass. In a slide: a fraction of the grip,
## no drive, the nose held toward the inside of the travel and a push outward
## while a wheel is on the road.
func _wheels_bent(state: PhysicsDirectBodyState3D, dt: float, accel_cmd: float, k_assist: float) -> void:
	var xf := state.transform
	var up := xf.basis.y
	var fwd := -xf.basis.z
	var v := state.linear_velocity
	var w := state.angular_velocity
	var w_tyre := w - fwd * w.dot(fwd)
	var com := xf * center_of_mass
	var grip := GRIP * (SLIDE_GRIP if sliding else 1.0)
	var space := state.get_space_state()
	var pushed := Vector3.ZERO
	var k_damp := 2.0 * SUSPENSION_DAMPING * TAU * SUSPENSION_HZ
	wheels_down = 0
	for i in 4:
		var top: Vector3 = xf * _wheel_local[i]
		_ray.from = top
		_ray.to = top - up * (RAY_TOP + _sag)
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			# A ray straight down a seam of the road's mesh can slip through it: look
			# again a centimetre further on before calling the wheel off the road.
			_ray.from = top + fwd * 0.01
			_ray.to = _ray.from - up * (RAY_TOP + _sag)
			hit = space.intersect_ray(_ray)
			if hit.is_empty():
				continue
		wheels_down += 1
		var p: Vector3 = hit.position
		var n: Vector3 = hit.normal
		var d := top.distance_to(p)
		var vp := v + w.cross(p - com)
		var load := _wheel_load[i] * (1.0 + (RAY_TOP - d) / _sag) - k_damp * _wheel_mass[i] * vp.dot(n)
		load = clampf(load, 0.0, _wheel_load[i] * 6.0)
		var f_dir := fwd
		if i < 2 and _steer != 0.0:
			f_dir = fwd.rotated(up, -_steer)
		f_dir = (f_dir - n * f_dir.dot(n)).normalized()
		var s_dir := f_dir.cross(n)
		var vt := v + w_tyre.cross(p - com)
		var f_long := 0.0 if sliding else accel_cmd * _wheel_mass[i]
		var f_lat := -vt.dot(s_dir) * _wheel_mass[i] / dt * 0.5
		var limit := grip * load
		var mag := sqrt(f_long * f_long + f_lat * f_lat)
		if mag > limit and mag > 0.0:
			f_long *= limit / mag
			f_lat *= limit / mag
		var at := p + up * (center_of_mass.y * 0.5) - xf.origin
		state.apply_force(n * load, p - xf.origin)
		state.apply_force(f_dir * f_long + s_dir * f_lat, at)
		pushed += n * load + f_dir * f_long + s_dir * f_lat
	if k_assist != 0.0:
		# The centripetal force of the lane at the speed we go along it...
		var along := v.dot(road.path.forward(s))
		var assist := -road.path.right(s) * (mass * along * along * k_assist)
		state.apply_central_force(assist)
		pushed += assist
		# ...and the turn of the body into and out of the arc (yaw rate v k changing
		# as the averaged curvature ramps), which a long body's tyres are slow to give.
		var k_mid := _bend_k()
		var dk := (_bend_k(s + 0.5) - _bend_k(s - 0.5)) * k_assist / k_mid if k_mid != 0.0 else 0.0
		state.apply_torque(up * (along * along * dk / state.inverse_inertia.y))
	if sliding:
		_slide_time += dt
		if _slide_time <= SLIDE_STEP:
			_step_out(state)
			_predicted = Vector3.INF
			return
		if wheels_down > 0:
			# The push outward, and the arc it was held on (the centripetal force of
			# the line it is on now) let go over SLIDE_LET_GO, so it runs wide.
			var right := road.path.right(s)
			var out := right * (_slide_dir * mass * SLIDE_PUSH)
			var hold := clampf(1.0 - (_slide_time - SLIDE_STEP) / SLIDE_LET_GO, 0.0, 1.0)
			if hold > 0.0:
				var k := _bend_k()
				var along := v.dot(road.path.forward(s))
				out -= right * (mass * along * along * k / (1.0 + k * side) * hold)
			state.apply_central_force(out)
			pushed += out
		# Hold the nose SLIDE_YAW_DEG toward the inside of the travel...
		var flat_v := Vector2(v.x, v.z)
		if flat_v.length() > 1.0:
			var travel := atan2(-v.x, -v.z)
			var heading := atan2(-fwd.x, -fwd.z)
			var beta := angle_difference(travel, heading)
			# ...but no further than keeps its inner front corner out of the lane
			# inside the one it slid from: the nose turns in as the body moves out.
			var room := side * _slide_dir - _slide_inner - hull.aabb.size.x * 0.5 - 0.05
			var want := _slide_dir * minf(deg_to_rad(SLIDE_YAW_DEG), asin(clampf(room / half_length, 0.0, 1.0)))
			var turn := 0.0 if is_nan(_slide_travel) else angle_difference(_slide_travel, travel) / dt
			_slide_travel = travel
			state.apply_torque(Vector3.UP * (((want - beta) * SLIDE_YAW_K - (w.y - turn) * SLIDE_YAW_D) / state.inverse_inertia.y))
	_predicted = v + (pushed / mass + Vector3.DOWN * _gravity * gravity_scale) * dt

## The step-out, the first SLIDE_STEP of a slide: the body turns about the
## middle of its front end, which stays on its lane line, to SLIDE_STEP_YAW_DEG
## toward the inside (eased in and out), while it goes on round the arc at its
## speed; the rear swings out. Set as the body's yaw rate and its velocity
## across the road (an authored move, as on rails); along the road and up
## and down it is left to the wheels.
func _step_out(state: PhysicsDirectBodyState3D) -> void:
	var u := clampf(_slide_time / SLIDE_STEP, 0.0, 1.0)
	# No further than keeps the rear's outer corner within SLIDE_STEP_OVER of the
	# paved edge (a long truck from the outer lane), or its rear wheels drop.
	var edge := road.right_edge() if _slide_dir > 0.0 else -road.left_edge()
	var room := edge + SLIDE_STEP_OVER - lane_offset * _slide_dir - hull.aabb.size.x * 0.5
	var most := minf(deg_to_rad(SLIDE_STEP_YAW_DEG), asin(clampf(room / hull.aabb.size.z, 0.0, 1.0)))
	var aim := most * u * u * (3.0 - 2.0 * u)
	var aim_rate := most * 6.0 * u * (1.0 - u) / SLIDE_STEP
	var fwd := -state.transform.basis.z
	var turned := angle_difference(road.path.heading(s), atan2(-fwd.x, -fwd.z)) * _slide_dir
	var nose := -hull.aabb.position.z
	var right := road.path.right(s)
	var v := state.linear_velocity
	var k := _bend_k()
	var across := _slide_dir * nose * cos(turned) * aim_rate + (lane_offset + _slide_dir * nose * sin(turned) - side) * SLIDE_STEP_PULL
	state.linear_velocity = v + right * (across - v.dot(right))
	var yaw_rate := v.dot(road.path.forward(s)) * k / (1.0 + k * side) + _slide_dir * (aim_rate + (aim - turned) * SLIDE_STEP_PULL)
	state.angular_velocity = state.angular_velocity + Vector3.UP * (yaw_rate - state.angular_velocity.y)

## One tick on rails on a tight bend: as _ride_rails, and the body also turns
## with the lane (the yaw rate of its curvature).
func _ride_rails_bent(state: PhysicsDirectBodyState3D, dt: float, k_lane: float) -> void:
	lane_offset = move_toward(lane_offset, lane_target, lane_rate * dt)
	var along := speed + clampf((_desired_speed() - speed) * 3.0, -brake, ACCEL) * dt
	var xf := state.transform
	var f := road.frame(s, lane_offset)
	state.linear_velocity = -f.basis.z * along + (f.origin - xf.origin) * RAIL_PULL + Vector3.UP * (_gravity * gravity_scale * dt)
	var q := (f.basis * xf.basis.inverse()).get_rotation_quaternion()
	var angle := q.get_angle()
	if angle > PI:
		angle -= TAU
	var turn := q.get_axis() * (angle * RAIL_TURN) if absf(angle) > 0.0001 else Vector3.ZERO
	state.angular_velocity = turn + Vector3.UP * (along * k_lane)
	wheels_down = 4
	_steer = 0.0
	_predicted = Vector3.INF

## The drawn lean, eased toward what the bend asks for (none for a wreck) and
## set on the models once a tick: a roll about the line along the vehicle
## through the middle of its main top. Runs every physics tick even when the
## body sleeps, so a wreck's lean always eases out.
func _physics_process(dt: float) -> void:
	var want := 0.0 if is_wreck else _lean_target
	lean = move_toward(lean, want, deg_to_rad(LEAN_RATE_DEG) * dt)
	if lean == _lean_drawn:
		return
	_lean_drawn = lean
	var rot := Basis(Vector3.FORWARD, lean)
	var roll := Transform3D(rot, _lean_pivot - rot * _lean_pivot)
	if is_instance_valid(visual):
		visual.transform = roll * (visual.get_meta("lean_rest", Transform3D.IDENTITY) as Transform3D)
	for m in cargo_visuals:
		if is_instance_valid(m) and m.has_meta("lean_rest"):
			m.transform = roll * (m.get_meta("lean_rest") as Transform3D)

## The speed the driver wants now: the plan's, less for the vehicle ahead and
## for a place to stop at.
func _desired_speed() -> float:
	var desired := cruise_speed
	if leader != null and is_instance_valid(leader) and not blind:
		var gap := leader.s - s - half_length - leader.half_length
		var safe := min_gap + maxf(speed, 0.0) * headway
		desired = minf(desired, maxf(leader.speed, 0.0) + (gap - safe) * 0.8)
	if not is_nan(stop_at):
		var room := stop_at - (s + half_length)
		desired = minf(desired, sqrt(2.0 * brake * 0.5 * maxf(room, 0.0)) if room > 0.05 else 0.0)
	return maxf(desired, 0.0)

## One tick on rails: the driver's speed along the lane, and the body drawn to
## the lane line, the road's height and its direction. Gravity is cancelled
## (the wheels would carry it).
func _ride_rails(state: PhysicsDirectBodyState3D, dt: float) -> void:
	lane_offset = move_toward(lane_offset, lane_target, lane_rate * dt)
	var along := speed + clampf((_desired_speed() - speed) * 3.0, -brake, ACCEL) * dt
	var xf := state.transform
	var f := road.frame(s, lane_offset)
	state.linear_velocity = -f.basis.z * along + (f.origin - xf.origin) * RAIL_PULL + Vector3.UP * (_gravity * gravity_scale * dt)
	var q := (f.basis * xf.basis.inverse()).get_rotation_quaternion()
	var angle := q.get_angle()
	if angle > PI:
		angle -= TAU
	state.angular_velocity = q.get_axis() * (angle * RAIL_TURN) if absf(angle) > 0.0001 else Vector3.ZERO
	wheels_down = 4
	_steer = 0.0
	_predicted = Vector3.INF          # back on its wheels, the first tick has nothing to compare with

func _check_wreck(up: Vector3, fwd: Vector3, jolt: float) -> void:
	if up.y < cos(deg_to_rad(WRECK_TILT_DEG)):
		wreck("tilt")
		return
	if road != null:
		var along := road.path.forward(s)
		if fwd.x * along.x + fwd.z * along.z < cos(deg_to_rad(WRECK_SPIN_DEG)):
			wreck("spin")
			return
	if jolt >= WRECK_DELTA_V:
		wreck("impact")
