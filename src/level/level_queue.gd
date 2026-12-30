## Queues and the signals that let them go: traffic that stops.
##
## A flow with the `queue` behaviour drives up to a stop line and stands: its
## front vehicle with its bumper on the line, each next one `gap` metres behind
## the one ahead, all of them braking gently (`brake` m/s2) from far enough
## back. Without a signal the queue never moves again (a closed booth). With
## one (a `booth_lamps` hazard) it goes on that signal's green for its lane:
## the front vehicle accelerates at `accel` m/s2 toward `to_speed` and each
## next one starts `stagger` seconds after the one ahead of it; on amber a
## vehicle more than `commit` metres short of the line stops at it, and on red
## everything before the line stops.
##
## A queue that is already standing when the level starts is a flow written
## with speed 0 and the queue's gap. A flow may be both: written moving, with
## the behaviour, it arrives and joins.
##
## Everything here is a function of the plan clock and of where the vehicles
## are, so the plan (LevelSim) and the game (LevelRun, which reads `cruise`,
## `keep` and `stop_at` off the plan's vehicle for the physical one) agree.
class_name LevelQueue
extends RefCounted

## A vehicle whose front is this far past its stop line has left the queue.
const THROUGH := 0.5
## A vehicle slower than this is standing: it starts on its turn, not at once.
const STANDING := 1.0
## The driver model closes on its wanted speed at 3 per second (LevelSim.step,
## Vehicle._integrate_forces), so asking for `v + a / 3` gives an acceleration of a.
const GAIN := 3.0
## Every driver's own gap keeping asks for the leader's speed plus this much per metre of room.
const GAP_GAIN := 0.8

# ---- signals ---------------------------------------------------------------------

## "green", "amber" or "red" for one lane of a booth_lamps hazard at plan time t.
## A lane the signal does not cover is "red".
static func lamp(h: Dictionary, lane: int, t: float) -> String:
	if LevelLeaf.is_leaf(h):
		return LevelLeaf.lamp(h, t)          # a spillway leaf's stop line (level_leaf.gd)
	var u := _turn(h, lane, t)
	if u < 0.0:
		return "red"
	if u < float(h.active):
		return "green"
	return "amber" if u < float(h.active) + amber(h) else "red"

## Seconds until a lane's lamp turns green (0 while it is green; INF for a lane it does not cover).
static func to_green(h: Dictionary, lane: int, t: float) -> float:
	if LevelLeaf.is_leaf(h):
		return LevelLeaf.to_green(h, t)
	var u := _turn(h, lane, t)
	if u < 0.0:
		return INF
	return 0.0 if u < float(h.active) else float(h.period) - u

## Seconds of green left for a lane (0 when it is not green).
static func green_left(h: Dictionary, lane: int, t: float) -> float:
	if LevelLeaf.is_leaf(h):
		return LevelLeaf.green_left(h, t)
	var u := _turn(h, lane, t)
	return float(h.active) - u if u >= 0.0 and u < float(h.active) else 0.0

static func amber(h: Dictionary) -> float:
	return float(h.params.get("amber", LevelCatalog.HAZARDS[String(h.type)].params.get("amber", 1.0)))

## Seconds into this lane's own turn of the cycle (its green starts at 0), or -1 for a lane not covered.
static func _turn(h: Dictionary, lane: int, t: float) -> float:
	var lanes: Array = h.lanes
	for i in lanes.size():
		if int(lanes[i]) == lane:
			var period := float(h.period)
			if period <= 0.0:
				return -1.0
			return fposmod(t - float(h.phase) - float(i) * period / float(lanes.size()), period)
	return -1.0

## The signal hazard a queue behaviour names ({} when it names none or it is not in the plan).
static func signal_of(plan: LevelPlan, b: Dictionary) -> Dictionary:
	var id := String(b.get("signal", ""))
	if id == "":
		return {}
	for h: Dictionary in plan.hazards:
		if String(h.id) == id:
			return h
	return {}

# ---- the drivers -----------------------------------------------------------------

## What the driver of vehicle number `i` of the simulation's list (sorted front
## to back) wants this step, given its flow's queue behaviour `b` and the
## cruise speed it would otherwise hold. Returns the speed to hold, and leaves
## on the vehicle: `keep` (the gap it keeps), `stop_at` (the line, while it
## must stop there), `q_line` (its stop line), `q_in` (it has been held up),
## `q_go` (the plan time it was let go on this green) and `q_out` (true once
## it is through).
static func drive(sim: LevelSim, i: int, b: Dictionary, cruise: float) -> float:
	if LevelLeaf.is_leaf(signal_of(sim.plan, b)):
		return LevelLeaf.drive(sim, i, b, cruise, signal_of(sim.plan, b))     # a spillway leaf's stop line (level_leaf.gd)
	var v: Dictionary = sim.vehicles[i]
	var at := float(b.at)
	var brake := float(b.get("brake", 4.0))
	var accel := float(b.get("accel", 3.0))
	var to_speed := float(b.get("to_speed", cruise))
	var front := float(v.s) + float(v.half)
	var speed := maxf(float(v.v), 0.0)
	v.keep = float(b.get("gap", 2.0))
	v.q_line = at
	# A queue written standing (speed 0) moves up at the release's pace when there is room.
	var roll := cruise if cruise > 0.01 else to_speed
	# The vehicle ahead in this lane, once it is slower than this one would
	# drive: brake gently toward the place `gap` behind where it will be (it
	# may be standing, or crawling away). Traffic at its own speed is left to
	# the ordinary gap keeping.
	var lead := _leader(sim, i)
	var limit := INF
	if not lead.is_empty() and float(lead.v) < maxf(roll, to_speed) - 1.0:
		limit = _behind(float(lead.s) - float(lead.half) - float(v.keep) - front, lead, speed, brake)
	if front >= at + THROUGH:
		# Through the booth: away at the release's own pace.
		v.erase("stop_at")
		v.q_out = true
		return minf(minf(to_speed, limit), speed + accel / GAIN)
	# Held up once (by the line or by the queue), it is part of the queue: when
	# it is let go it pulls away at the release's pace. Traffic that reaches a
	# green line without having been held up keeps its own speed through it.
	if speed < roll - 2.0:
		v.q_in = true
	var h := signal_of(sim.plan, b)
	var lane := sim.plan.def.lane_at(float(v.side))
	var light := "red" if h.is_empty() else lamp(h, lane, sim.time)
	# On amber a vehicle that was going and is within `commit` of the line carries on, and stays committed.
	if light == "amber" and v.has("q_go") and at - front <= float(b.get("commit", 8.0)):
		v.q_commit = true
	var open := light == "green" or v.has("q_commit")
	if not open:
		v.erase("q_go")
		v.stop_at = at
		return minf(minf(roll, limit), minf(_track(sqrt(2.0 * brake * maxf(at - front, 0.0)), speed, brake), speed + accel / GAIN))
	v.erase("stop_at")
	if not v.has("q_go"):
		# Its turn: at once when it is rolling or nothing queues ahead of it, else `stagger` after the one ahead.
		var queued: bool = not lead.is_empty() and float(lead.s) + float(lead.half) < at + THROUGH
		if speed > STANDING or not queued or (lead.has("q_go") and sim.time - float(lead.q_go) >= float(b.get("stagger", 0.2)) - 0.001):
			v.q_go = sim.time
		else:
			return 0.0
	return minf(minf(maxf(roll, to_speed) if v.has("q_in") else roll, limit), maxf(speed + accel / GAIN, minf(roll, speed + 1.0)))

## The nearest vehicle ahead of number `i` (of the list sorted front to back) in its lane.
static func _leader(sim: LevelSim, i: int) -> Dictionary:
	var v: Dictionary = sim.vehicles[i]
	for j in range(i - 1, -1, -1):
		var o: Dictionary = sim.vehicles[j]
		if float(o.s) - float(v.s) > 150.0:
			break
		if o.has("fixture") or o.has(LevelCrossing.KEY) or bool(o.off) or absf(float(o.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE:
			continue
		return o
	return {}

## The speed to ask for `room` metres short of the place `gap` behind the
## vehicle ahead. The limit is the speed from which braking at `brake` still
## stops behind it wherever it stops; over the last metres it is no faster
## than every driver's own gap keeping lets it close (LevelSim.step and
## Vehicle: 0.8 m/s per metre of room), so the two never fight and the stop
## is gentle to its end.
static func _behind(room: float, lead: Dictionary, speed: float, brake: float) -> float:
	var lead_speed := maxf(float(lead.v), 0.0)
	if room <= 0.0:
		return _track(lead_speed + GAP_GAIN * room, speed, brake)
	var near := brake / (GAP_GAIN * GAP_GAIN)         # inside this the gap keeping's own closing is gentler than `brake`
	var closing := GAP_GAIN * room
	# How hard the curve brakes here: `brake` far out or behind a vehicle that is
	# itself slowing down, the gap keeping's own gentler rate close behind one that is not.
	var rate := brake
	if room > near:
		closing = sqrt(2.0 * brake * (room - near) + pow(GAP_GAIN * near, 2.0))
	elif float(lead.get("cruise", lead_speed)) >= lead_speed - 0.3:
		rate = minf(brake, GAP_GAIN * maxf(speed - lead_speed, 0.0))
	return _track(sqrt(lead_speed * lead_speed + closing * closing), speed, rate)

## The speed to ask for so that the driver's own speed follows a braking
## curve whose value is `target` now. The driver closes on the speed asked for
## at GAIN per second, so while it brakes at `brake` it runs brake / GAIN above
## what it was asked: on the curve, ask for that much less.
static func _track(target: float, speed: float, brake: float) -> float:
	return maxf(target - brake / GAIN * clampf((speed - target) / 0.5 + 1.0, 0.0, 1.0), 0.0)
