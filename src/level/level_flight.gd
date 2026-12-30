## Trucks in the air off a kicker, in the running game: how the physical
## vehicles fly and land so they do what the plan says (LevelSim's flight).
##
## Two things, both only on a kicker's flight stretch (from the lip to
## APRON metres past its gap) and only while a vehicle's wheels are off the
## ground:
##  - attitude: the body is turned toward the road's own pitch and roll (no
##    nose-dive off the lip, no tumble), so it comes down on four wheels;
##  - landing travel: within LANDING_TRAVEL metres above a road surface while
##    coming down, an upward push stops the fall over that travel, the way a
##    long-travel suspension would. The wheels then take over as on any road.
## Neither steers it along the road nor changes its speed along it: where a
## truck comes down is its own flight. Nothing here acts on a wreck or on a
## vehicle on the plan's rails.
class_name LevelFlight
extends Node

## Metres past a gap's far edge that still count as the landing.
const APRON := 40.0
## 1/s: how fast the attitude error closes.
const ATTITUDE_RATE := 5.0
## rad/s: the fastest a truck in the air turns level. A rider at its front end
## (3 m from the middle) then sinks away at under 0.6 m/s, so the rider stays
## standing on it (the player keeps a surface moving away at under 1 m/s).
const LEVEL_MOST := 0.2
## Metres of travel the landing has to stop the fall in.
const LANDING_TRAVEL := 1.2
## m/s: the speed the wheels meet the road at; the springs take the rest.
const TOUCHDOWN := 2.0
## m/s2: the most the landing push may take off (about 13 g).
const LANDING_MOST := 130.0
## Metres under the landing road at which a truck that fell short is taken away.
const SINK := 12.0

## A truck that falls short throws its dust once its roof is this far under
## the far rim (gone from a roof's view, its rear wheels too), and the cloud
## rises from this far under the rim.
const DUST_UNDER := 5.0
const DUST_RISE_FROM := 2.0
## Metres under the far rim a truck that fell short is taken away at (under
## the old viaduct's wash, out of sight).
const GONE_UNDER := 45.0

var run: Node3D            # the LevelRun
var _zones: Array = []     # [from, to, landing s] stretches of road where trucks fly

static func make(p_run: Node3D) -> LevelFlight:
	var f := LevelFlight.new()
	f.name = "Flight"
	f.run = p_run
	var def: LevelDef = p_run.get("def")
	for k: Dictionary in def.data.road.get("kickers", []):
		var to := float(k.at)
		for g: Dictionary in def.data.road.gaps:
			if absf(float(g.from) - float(k.at)) <= 2.5:
				to = float(g.to)
		f._zones.append([float(k.at) - 6.0, to + APRON, to])
	return f

func _physics_process(dt: float) -> void:
	var traffic: Traffic = run.get("traffic")
	if traffic == null or _zones.is_empty():
		return
	var sunk: Array[Vehicle] = []
	for v: Vehicle in traffic.vehicles:
		if not is_instance_valid(v):
			continue
		if not v.has_meta("dust_thrown"):
			_dust(v)
		elif v.global_position.y < float(v.get_meta("dust_thrown")) - GONE_UNDER:
			sunk.append(v)
			continue
		var z := zone(v.s)
		if not z.is_empty() and _sunk(v, z):
			sunk.append(v)
			continue
		if v.is_wreck or v.on_rails or v.wheels_down >= 4:
			continue
		if not z.is_empty():
			hold(v, dt, float(z[2]))
	for v: Vehicle in sunk:
		_lose(v)

## A truck that fell short is gone once it is SINK metres under the landing
## road, out of sight below the rim (before, wrecks piled up on the gorge's
## floor into a ramp up to the far side). Only in a played run, and not with
## the runner on it.
func _sunk(v: Vehicle, z: Array) -> bool:
	var p: Variant = run.get("_player")
	if p == null or not is_instance_valid(p):
		return false            # nobody playing (a lab test holds the trucks it watches fall)
	if v.s < float(z[0]) + 6.0 or v.s > float(z[2]) + 2.0:
		return false
	if v.global_position.y > v.road.path.point(float(z[2])).y - SINK:
		return false
	return not bool(run.call("_under_runner", v))

## A truck come down in a gap, under its far rim: a cloud of dust out of the
## gap, where a runner behind the lip can see it (LevelDust).
func _dust(v: Vehicle) -> void:
	var z := zone(v.s)
	if z.is_empty() or v.s >= float(z[2]) or v.s < float(z[0]) + 6.0:
		return
	var road: Road = v.road
	var rim := road.frame(float(z[2])).origin.y
	if v.global_position.y > rim - DUST_UNDER:
		return
	v.set_meta("dust_thrown", rim)
	_gone(v)
	LevelDust.puff(run, Vector3(v.global_position.x, rim - DUST_RISE_FROM, v.global_position.z), road.frame(v.s).basis)

## A truck that fell short is gone from the plan from the moment its dust
## shows: else a plan that drives on would bring it back on the far road once
## its body falls out of the world. Its body falls on until SINK in play, GONE_UNDER in a lab.
func _gone(v: Vehicle) -> void:
	var bodies: Dictionary = run.get("bodies")
	var sim: LevelSim = run.get("sim")
	if sim == null:
		return
	for vid: String in bodies.keys():
		if bodies[vid] == v:
			var pv := sim.find(vid)
			if not pv.is_empty():
				pv.gone = "fell into a kicker's gap"

func _lose(v: Vehicle) -> void:
	var bodies: Dictionary = run.get("bodies")
	for vid: String in bodies.keys():
		if bodies[vid] == v:
			bodies.erase(vid)
	(run.get("traffic") as Traffic).remove(v)

## The flight stretch at s ([] when there is none).
func zone(s: float) -> Array:
	for z: Array in _zones:
		if s >= float(z[0]) and s <= float(z[1]):
			return z
	return []

## One tick of flight handling for a vehicle whose wheels are not all down;
## `land` is where the landing road starts (the gap's far edge).
func hold(v: Vehicle, dt: float, land: float) -> void:
	var road: Road = v.road
	var xf := v.global_transform
	var lip := _lip_under(v)
	var taking_off := not lip.is_empty()
	# The road's own frame where the flight starts or ends: under the gap the
	# path may fall away to a lower landing, and nothing rides that slope.
	var target := road.frame(float(lip.at) - 0.05 if taking_off else maxf(v.s, land), v.side).basis
	var fwd := -xf.basis.z
	var up := target.y
	var flat := (fwd - up * fwd.dot(up)).normalized()
	# Keep the heading the vehicle has; level it to the road's pitch and roll.
	var want := Basis(flat.cross(up).normalized(), up, -flat)
	if taking_off:
		# Leaving the lip, front wheels over the gap and rear wheels still on
		# the kicker: held at the lip's angle, climbing at the lip's slope, until
		# the rear axle is over the edge (the plan's take-off), so it does not
		# tip over the edge nose first.
		want = want.rotated(want.x, atan(LevelKickers.lip_slope(lip)))
	var q := (want * xf.basis.inverse()).get_rotation_quaternion()
	var angle := q.get_angle()
	if angle > PI:
		angle -= TAU
	if v.wheels_down == 0 or taking_off:
		var rate := ATTITUDE_RATE * (4.0 if taking_off else 1.0)
		var turn := angle * rate if taking_off else signf(angle) * minf(absf(angle) * rate, LEVEL_MOST)
		v.angular_velocity = q.get_axis() * turn if absf(angle) > 0.0001 else Vector3.ZERO
	if taking_off:
		var along := v.linear_velocity.dot(-target.z)
		v.linear_velocity += up * (along * LevelKickers.lip_slope(lip) - v.linear_velocity.dot(up))
		return
	# The landing: the road surface under the vehicle, if there is one here.
	if not road.has_surface(v.s + v.half_length * 0.6) or not road.has_surface(v.s - v.half_length * 0.6):
		return
	var ground := road.frame(v.s, v.side).origin
	var above := (xf.origin - ground).dot(up)
	var down := -v.linear_velocity.dot(up)
	if down <= TOUCHDOWN or above > travel(down) or above < -0.5:
		return
	var need := (down * down - TOUCHDOWN * TOUCHDOWN) / (2.0 * maxf(above, 0.05))
	var push := minf(need + LevelSim.VEHICLE_GRAVITY, LANDING_MOST)
	v.linear_velocity += up * push * dt

## Metres of travel a landing coming down at `down` m/s starts in: LANDING_TRAVEL,
## or more for a fall the push cannot stop in that (a landing far below the
## lip, as 2-5's 20 m drop), so the wheels still meet the road at TOUCHDOWN.
static func travel(down: float) -> float:
	return maxf(LANDING_TRAVEL, (down * down - TOUCHDOWN * TOUCHDOWN) / (2.0 * (LANDING_MOST - LevelSim.VEHICLE_GRAVITY)) + 0.1)

## The kicker a vehicle is going over the lip of: its front axle past the lip
## and its rear axle not yet ({} when none).
func _lip_under(v: Vehicle) -> Dictionary:
	var def: LevelDef = run.get("def")
	var lane := def.lane_at(v.side)
	for k: Dictionary in def.data.road.get("kickers", []):
		if not LevelKickers.covers(k, lane):
			continue
		var at := float(k.at)
		if v.s - v.hull.front_z > at and v.s - v.hull.rear_z <= at:
			return k
	return {}
