## The spillway leaf in the plan (hazard type `spillway_leaf`, level 2-8 Dam
## Run): one hinged span of road across its lanes, hinged at the hazard's
## `at`, `length` metres long (a size: it does not scale with the traffic).
## It runs on the hazards' clock with the hazard's own cycle fields:
##
##   u = (t - phase) mod period
##   0 .. rise           the free end rises to `angle` degrees at one steady rate
##   rise .. rise + up    held up
##   .. active           lowered again (active = rise + up + lower)
##   active .. period - warn    down: the stop line is green
##   the last `warn` s    bells and red lamps, the leaf still down
##
## so LevelPlan.cycle_state gives "active" while it moves and "warn" while the
## bells ring, and the difficulty variants change the hazard's own period,
## active, warn and phase as for any timed hazard.
##
## The stop line is a flow's `queue` behaviour whose signal is the leaf
## (b.flow(..).queue(at, leaf_id, {"accel": 4, ...})). LevelQueue hands such a
## queue to drive() here: a vehicle may pass the line only while the line is
## green AND, from where it is at the speed it can reach, its rear is past the
## leaf's far end LEAVE_MARGIN seconds before the next rise. So no vehicle is
## ever on the leaf while it moves, whatever the cycle and the vehicle (the
## game's drivers accelerate at most 4 m/s2: Vehicle.ACCEL). A queue setting
## `catch` (a distance past the leaf) makes the flow's empty flatbeds the
## catchers: one that has crossed stops with its front at that line, stands
## there through the next rise (its deck is where a launched runner comes
## down) and pulls away on the next green.
##
## The game's side is hazards/spillway_leaf.gd (the leaf body turned to
## angle() each tick, the pier, the lamps); LevelRun leaves a gap in the road
## under the leaf (road_gaps).
class_name LevelLeaf
extends RefCounted

const TYPE := "spillway_leaf"
## Seconds the rear of a vehicle let through is past the leaf before it rises.
const LEAVE_MARGIN := 0.5
## A vehicle whose front is this far past its line is through it.
const THROUGH := 0.5
## Slower than this a vehicle is standing.
const STANDING := 1.0
const GAIN := 3.0
## m/s2 a driver may brake with to stop at the line once it was let go.
const COMMIT_BRAKE := 3.5

static func is_leaf(h: Dictionary) -> bool:
	return not h.is_empty() and String(h.get("type", "")) == TYPE

static func param(h: Dictionary, name: String) -> Variant:
	return h.get("params", {}).get(name, LevelCatalog.HAZARDS[TYPE].params[name])

static func length(h: Dictionary) -> float:
	return float(param(h, "length"))

## Where the free end is when the leaf is down (distance along the road).
static func far_end(h: Dictionary) -> float:
	return float(h.at) + length(h)

static func rise_time(h: Dictionary) -> float:
	return minf(float(param(h, "rise")), float(h.active))

static func up_time(h: Dictionary) -> float:
	return clampf(float(param(h, "up")), 0.0, float(h.active) - rise_time(h))

static func lower_time(h: Dictionary) -> float:
	return maxf(float(h.active) - rise_time(h) - up_time(h), 0.001)

## Seconds into the cycle at hazards' clock time t (the rise starts at 0).
static func cycle_u(h: Dictionary, t: float) -> float:
	var period := maxf(float(h.period), 0.001)
	return fposmod(t - float(h.phase), period)

## The leaf's angle in degrees at hazards' clock time t (0: down, flat road).
static func angle(h: Dictionary, t: float) -> float:
	var u := cycle_u(h, t)
	var a := float(param(h, "angle"))
	var rise := rise_time(h)
	var up := up_time(h)
	if u < rise:
		return a * u / rise
	if u < rise + up:
		return a
	if u < float(h.active):
		return a * (1.0 - (u - rise - up) / lower_time(h))
	return 0.0

## How fast it turns at t, degrees per second (positive while rising).
static func rate(h: Dictionary, t: float) -> float:
	var u := cycle_u(h, t)
	var a := float(param(h, "angle"))
	var rise := rise_time(h)
	var up := up_time(h)
	if u < rise:
		return a / rise
	if u < rise + up:
		return 0.0
	if u < float(h.active):
		return -a / lower_time(h)
	return 0.0

## True while the leaf is anywhere but flat down.
static func moving(h: Dictionary, t: float) -> bool:
	return cycle_u(h, t) < float(h.active)

## "green" while the leaf is down and its bells are not ringing, else "red".
static func lamp(h: Dictionary, t: float) -> String:
	var u := cycle_u(h, t)
	return "green" if u >= float(h.active) and u < float(h.period) - float(h.warn) else "red"

## True while the bells ring (red lamps, the leaf still down: it rises next).
static func bells(h: Dictionary, t: float) -> bool:
	return cycle_u(h, t) >= float(h.period) - float(h.warn)

## Seconds until the line is green (0 while it is).
static func to_green(h: Dictionary, t: float) -> float:
	var u := cycle_u(h, t)
	if lamp(h, t) == "green":
		return 0.0
	return float(h.active) - u if u < float(h.active) else float(h.period) - u + float(h.active)

## Seconds of green left (0 when red).
static func green_left(h: Dictionary, t: float) -> float:
	return float(h.period) - float(h.warn) - cycle_u(h, t) if lamp(h, t) == "green" else 0.0

## Seconds until the leaf next starts to rise (0 while it is moving).
static func to_rise(h: Dictionary, t: float) -> float:
	var u := cycle_u(h, t)
	return 0.0 if u < float(h.active) else float(h.period) - u

## Seconds a vehicle at `speed` needs to cover `dist` metres accelerating at
## `accel` up to `top`.
static func time_to_cover(dist: float, speed: float, accel: float, top: float) -> float:
	if dist <= 0.0:
		return 0.0
	speed = maxf(speed, 0.0)
	top = maxf(top, speed)
	if accel <= 0.001 or speed >= top - 0.001:
		return dist / maxf(speed, 0.001)
	var t_top := (top - speed) / accel
	var d_top := speed * t_top + 0.5 * accel * t_top * t_top
	if dist <= d_top:
		return (-speed + sqrt(speed * speed + 2.0 * accel * dist)) / accel
	return t_top + (dist - d_top) / top

## Seconds until a vehicle that drives `dist` metres from `speed` to a stand
## (accelerating at `accel` up to `top`, then braking at `brake`) has covered
## the first `x` of them.
static func time_to_reach(x: float, dist: float, speed: float, accel: float, brake: float, top: float) -> float:
	if x <= 0.0:
		return 0.0
	speed = maxf(speed, 0.0)
	x = minf(x, dist)
	var peak := sqrt(maxf((dist + speed * speed / (2.0 * accel)) / (1.0 / (2.0 * accel) + 1.0 / (2.0 * brake)), 0.0))
	peak = clampf(peak, speed, maxf(top, speed))
	var d_up := (peak * peak - speed * speed) / (2.0 * accel)
	var d_down := peak * peak / (2.0 * brake)
	var d_cruise := maxf(dist - d_up - d_down, 0.0)
	if x <= d_up:
		return (-speed + sqrt(speed * speed + 2.0 * accel * x)) / accel
	var t := (peak - speed) / accel
	if x <= d_up + d_cruise:
		return t + (x - d_up) / maxf(peak, 0.001)
	t += d_cruise / maxf(peak, 0.001)
	var into := x - d_up - d_cruise
	# Braking from `peak`: into = peak u - brake u^2 / 2.
	return t + (peak - sqrt(maxf(peak * peak - 2.0 * brake * into, 0.0))) / brake

## Where a catcher's front stops: `catch` metres past the leaf's free end (a
## size, like the leaf: it does not scale with the traffic), never so close
## that its rear is still on the leaf.
static func catch_line(b: Dictionary, h: Dictionary, half: float) -> float:
	return far_end(h) + maxf(float(b.get("catch", 0.0)), 2.0 * half + 0.5)

# ---- the drivers (LevelQueue hands a queue whose signal is a leaf here) -------------------

## As LevelQueue.drive: the speed vehicle `i` of the simulation's list holds
## this step, given its flow's queue behaviour `b` whose signal is leaf `h`.
## Leaves on the vehicle `keep`, `q_line`, `stop_at` (while it must stop) and
## for a catcher `c_line` / `c_held` / `c_out`.
static func drive(sim: LevelSim, i: int, b: Dictionary, cruise: float, h: Dictionary) -> float:
	var v: Dictionary = sim.vehicles[i]
	var at := float(b.at)
	var brake := float(b.get("brake", 4.0))
	var accel := minf(float(b.get("accel", 4.0)), LevelSim.ACCEL)
	var to_speed := float(b.get("to_speed", cruise))
	var half := float(v.half)
	var front := float(v.s) + half
	var rear := float(v.s) - half
	var speed := maxf(float(v.v), 0.0)
	var t := sim.hazard_time()
	var far := far_end(h)
	v.keep = float(b.get("gap", 2.0))
	v.q_line = at
	if _catcher(b, v):
		v.catcher = catch_line(b, h, half)       # its own catch line, read by the vehicles that queue behind it
	var roll := cruise if cruise > 0.01 else to_speed
	var lead := LevelQueue._leader(sim, i)
	var limit := INF
	if not lead.is_empty() and float(lead.v) < maxf(roll, to_speed) - 1.0:
		limit = LevelQueue._behind(float(lead.s) - float(lead.half) - float(v.keep) - front, lead, speed, brake)
	var go := minf(minf(maxf(roll, to_speed) if v.has("q_in") else roll, limit), maxf(speed + accel / GAIN, minf(roll, speed + 1.0)))
	_watch(sim, v, h, t, front, rear)
	if front >= at + THROUGH:
		v.erase("stop_at")
		v.q_out = true
		if _catcher(b, v) and not v.has("c_out"):
			return _catch(sim, v, b, h, t, front, speed, limit, accel, to_speed)
		return minf(minf(to_speed, limit), speed + accel / GAIN)
	if speed < roll - 2.0:
		v.q_in = true
	# The line: open while green and the vehicle can be off the leaf before it rises.
	var open := lamp(h, t) == "green"
	if open:
		var top := maxf(to_speed, speed)
		var need := time_to_cover(far - rear, speed, accel, top)
		if _catcher(b, v):
			# A catcher stops on its catch line past the leaf: until it stands there.
			need = time_to_reach(far + 2.0 * half - front, catch_line(b, h, half) - front, speed, accel, float(b.get("catch_brake", 6.0)), top)
		open = need <= to_rise(h, t) - LEAVE_MARGIN
		# Behind a catcher that will stop just past the leaf there is no room to clear it.
		# (A catcher ahead counts from the moment it is one, not only once it is past the leaf;
		# it is known by its own flow's queue, which the follower's need not share.)
		if open and not lead.is_empty() and lead.has("catcher") and not lead.has("c_out") \
				and float(lead.catcher) - float(lead.half) * 2.0 - float(v.keep) < far + half * 2.0:
			open = false
	# Let go, it is worked out again every step while it can still stop short
	# of the line (a slow leader may hold it up); past that it is committed.
	var can_stop := speed * speed / (2.0 * COMMIT_BRAKE) < at - front - 0.5
	if open or (v.has("l_go") and not can_stop):
		v.l_go = true
		v.erase("stop_at")
		return go
	v.erase("l_go")
	v.stop_at = at
	return minf(minf(roll, limit), minf(LevelQueue._track(sqrt(2.0 * brake * maxf(at - front, 0.0)), speed, brake), speed + accel / GAIN))

static func _catcher(b: Dictionary, v: Dictionary) -> bool:
	return float(b.get("catch", 0.0)) > 0.0 and String(v.kind) == String(b.get("catch_kind", "flatbed"))

## A catcher past the leaf: stop with the front on the catch line, stand
## through a rise, go on the next green.
static func _catch(sim: LevelSim, v: Dictionary, b: Dictionary, h: Dictionary, t: float, front: float, speed: float, limit: float, accel: float, to_speed: float) -> float:
	var line := catch_line(b, h, float(v.half))
	var brake := float(b.get("catch_brake", 6.0))
	v.c_line = line
	if not v.has("c_held") and moving(h, t) and speed < STANDING:
		v.c_held = true          # it has stood through the leaf's rise
	if v.has("c_held") and lamp(h, t) == "green":
		v.c_out = true
		v.erase("stop_at")
		sim.log.append({"t": sim.time, "what": "catcher", "id": v.id, "why": "pulls away from the catch line at %.0f m" % line})
		return minf(minf(to_speed, limit), speed + accel / GAIN)
	v.stop_at = line
	return minf(limit, minf(LevelQueue._track(sqrt(2.0 * brake * maxf(line - front, 0.0)), speed, brake), speed + accel / GAIN))

## A vehicle with an axle on the leaf while it moves is a broken promise of
## the level (the validator reads the log: "leaf").
static func _watch(sim: LevelSim, v: Dictionary, h: Dictionary, t: float, front: float, rear: float) -> void:
	if v.has("leaf_hit") or not moving(h, t):
		return
	if front > float(h.at) + 0.3 and rear < far_end(h) - 0.3:
		v.leaf_hit = true
		sim.log.append({"t": sim.time, "what": "leaf", "id": v.id, "why": "on the leaf %s while it moves (%.1f deg)" % [h.id, angle(h, t)]})

# ---- the game and the tools -----------------------------------------------------------

## The stretches of road the game leaves open under each leaf: [[from, to], ...].
static func road_gaps(plan: LevelPlan) -> Array:
	var out: Array = []
	for h: Dictionary in plan.hazards:
		if is_leaf(h):
			out.append([float(h.at), far_end(h)])
	return out

## Every leaf hazard of a plan.
static func leaves(plan: LevelPlan) -> Array:
	return plan.hazards.filter(func(h: Dictionary) -> bool: return is_leaf(h))

## A point of the leaf's deck `r` metres from the hinge at angle `deg`, in the
## hinge's frame along the road: (along, up).
static func deck_point(r: float, deg: float) -> Vector2:
	var a := deg_to_rad(deg)
	return Vector2(r * cos(a), r * sin(a))

## The deck's velocity at `r` metres from the hinge while it turns at `deg_s`
## degrees per second at angle `deg`: (along, up), m/s.
static func deck_velocity(r: float, deg: float, deg_s: float) -> Vector2:
	var a := deg_to_rad(deg)
	var w := deg_to_rad(deg_s)
	return Vector2(-r * w * sin(a), r * w * cos(a))
