## A lift bridge: one hinged leaf of road that rises once an event raises it,
## the traffic that is driven onto it and parked there, and the finish gate a
## runner jumps through from the top of that traffic before the towers' lamps
## run out. This is the level's data made into numbers for one difficulty, the
## plan's side of it (LevelSim calls fire(), step() and drive()) and its reach
## (LevelRoutes calls pair() and leap()). The game's side is LiftBridge.
##
## Distances along the leaf are distances along the road's surface: a vehicle
## whose middle is at `pivot + u` stands u metres up the leaf, whatever the
## leaf's angle. where() gives the place in the world of a point on it.
##
## The level's data, under road.lift (LevelBuilder: b.road().lift(...)):
##   id, pivot, length          the leaf: hinged at `pivot`, `length` long, over the road gap there
##   rate, max, delay           degrees a second, up to `max` degrees, starting `delay` seconds after the event
##   deadline_angle, lamps      the attempt fails when the leaf reaches this angle; that many tower lamps count down to it
##   fail                       what the failure says
##   booms                      where the bridge's booms stand; lanes not rerouted stop there
##   lanes, from, to            the reroute: vehicles in these lanes with their front `from` to `to` metres ahead of the runner
##   reroute_delay, speed       they speed up to `speed` after `reroute_delay` seconds
##   water_from, water          from `water_from` on, the kill height is `water` metres below the road
##   variants                   {"easy": {...}, "brutal": {...}}: the settings a difficulty changes
##   last_truck                 the finale's last truck, or absent (RoadPart.last_truck; see below)
##   receivers                  far-bank receiver flows, or absent (RoadPart.receiver; see below)
##
## THE LAST TRUCK (b.road()...lift(...).last_truck(flow, at, settings)):
## the vehicle of flow `flow` (number `vehicle`, else its front one) that the
## lift parks in its lane is made the lead of that lane's row: the vehicles
## listed ahead of it leave over the leaf before it is up, and it parks at the
## crest, its front `crest` metres short of the tip (the rest of the row keeps
## its stations from TOP_MARGIN, so the foot of the row is unchanged). `at`
## seconds after the lift's event it leaves its station and falls off the
## leaf's side into the water: "out" (the default) the nearer side (the middle
## lane of an odd road: the right), or "left"/"right". (Not over the tip: with
## the leaf up the tip stands only a few metres short of the far road, so a
## truck driven over it would come down across the far road's edge, where the
## receiver drives, not into the water.) From `signal` seconds before (at least
## LevelCatalog.WARN_FORCED_MOVE) it warns: horn and hazard lights. The
## signal may start while it is still on its last approach to its station, as
## long as it stands there, stopped, at the release (the fall's start):
## last_findings checks it there then. Its roof
## is a place to stand until the fall and gone from then (LevelHold.ROOF_UNTIL
## = the fall's plan time): the route search loses a rider still on it then and
## refuses a landing at or after it, the bot reads it as doom (car.doom_in) and
## the map names it. Plan keys: LAST (the plan's fall order on the vehicle),
## FALLING (the fall has started). The fall is the lift's own release: allowed
## at the finish, which a slide or an off_map is not (its findings say so).
## With receivers the leaf may be empty at the end (the last truck was the only
## vehicle parked on it) when the finale is proven: empty_leaf.
## Data: {flow, vehicle (-1: the front one), at, signal, fall, crest, easy?, brutal?}
## (easy/brutal: {at, signal, ...} for that difficulty).
##
## RECEIVERS (.receiver(flow)): a vehicle of a receiver flow whose rear is past
## the leaf's tip when the lift starts (or that comes into the plan there) is
## the lift's to leave alone: no reroute, no park, no RUN_SPEED; it drives at
## its own flow's speed, so the author can time a moving receiver across the
## water. One still before the tip is ordinary traffic for the lift.
class_name LevelLift
extends RefCounted

const DEFAULTS := {"rate": 1.5, "max": 45.0, "delay": 1.0, "deadline_angle": 40.0, "lamps": 5, "fail": "Missed the last exit",
	"lanes": [], "from": 20.0, "to": 160.0, "reroute_delay": 0.5, "speed": 26.0, "water": 20.0}
## Settings that are distances along the road or speeds of traffic (a movement preset scales them).
const ALONG := ["pivot", "length", "booms", "from", "to", "speed", "water_from"]
## m/s2 a driver brakes at for a parking station. The game's driver brakes to a
## stop line at half its `brake`, so LiftBridge gives these drivers twice this.
const PARK_BRAKE := 7.0
const PARK_GAP := 2.0          # metres between parked vehicles
const TOP_MARGIN := 5.5        # the lead vehicle's front stops this far short of the leaf's tip
const FOOT_MARGIN := 0.5       # no vehicle parks with its rear nearer the hinge than this
const DECK_MARGIN := 3.0       # the first vehicle parked before the leaf has its front this far before the hinge
const BOOM_STOP := 2.0         # a vehicle held at a boom stops with its front this far before it
const RUN_SPEED := 30.0        # m/s: a driver who can no longer stop leaves over the leaf before it is up
const GATE_CLEAR := 0.1        # metres above the far road a jump must still be at the gate
const TIP_CLEAR := 0.5         # metres the last jump must pass over the rest of the leaf and its tip by
## The plan key of a vehicle given a parking station (the front it parks at).
## Under the hold rule (LevelHold, b.rules("build3")) such a vehicle is the
## lift's, not the hold's: it never takes a hold's leave, and its roof is not a
## place to stand from the moment the lamps run out (LevelHold.ROOF_UNTIL):
## the route search loses a rider still on it then, the bot reads it as doom.
const STATION := "station"
## The last truck's plan keys: its fall order {warn_t, t, fall} and that the fall has started.
const LAST := "lift_last"
const FALLING := "lift_falling"
const FALLS := ["out", "left", "right"]
const LAST_DEFAULTS := {"vehicle": -1, "signal": 1.5, "fall": "out", "crest": 1.0}
const SIDE_RATE := 5.0           # m/s sideways off the leaf's side
const FALL_CLEAR := 0.5          # metres past the leaf's edge (beyond half its width) where it is over the water
const MAX_FALL := 8.0            # seconds after the fall's start at the latest it is gone from the plan
const STATION_NEAR := 0.3        # metres: the last truck's front this near its station counts as there (last_findings)

var def: LevelDef
var id := ""
var pivot := 0.0
var length := 0.0
var rate := 0.0                # radians a second
var max_angle := 0.0           # radians
var delay := 0.0
var deadline_angle := 0.0      # radians
var deadline := 0.0            # seconds after the event
var lamps := 5
var fail := ""
var booms := 0.0
var lanes: Array = []
var ahead_from := 0.0
var ahead_to := 0.0
var reroute_delay := 0.0
var speed := 0.0
var water_from := 0.0
var water := 0.0
var gate := 0.0                # the finish plane
var trigger_at := INF          # where the runner is when the event that raises it fires
var event := ""
## The last truck on this difficulty ({} when none): {flow, vehicle, at, signal, fall, crest}.
var last := {}
## Far-bank receiver flows (ids).
var receivers: Array = []

# ---- the level's data -------------------------------------------------------------------

## What LevelBuilder stores for b.road().lift(id, pivot, length, settings).
static func data(p_id: String, p_pivot: float, p_length: float, settings: Dictionary) -> Dictionary:
	var d := {"id": p_id, "pivot": p_pivot, "length": p_length, "booms": p_pivot - 40.0, "water_from": p_pivot - 40.0, "variants": {}}
	for key: String in DEFAULTS:
		d[key] = DEFAULTS[key]
	for key: String in settings:
		if key == "easy" or key == "brutal":
			d.variants[key] = _scaled(settings[key])
		else:
			d[key] = settings[key]
	return _scaled(d)

## What RoadPart.last_truck(flow, at, settings) stores on the lift's data.
static func last_data(flow: String, at: float, settings: Dictionary) -> Dictionary:
	var d := {"flow": flow, "at": at}
	for key: String in LAST_DEFAULTS:
		d[key] = LAST_DEFAULTS[key]
	for key: String in settings:
		d[key] = settings[key]
	return d

## The last truck's settings on one difficulty ({} when the lift has none).
static func last_on(d: Dictionary, difficulty: String) -> Dictionary:
	var l: Dictionary = d.get("last_truck", {})
	if l.is_empty():
		return {}
	var out := l.duplicate(true)
	out.erase("easy")
	out.erase("brutal")
	for key: String in (l.get(difficulty, {}) as Dictionary):
		out[key] = l[difficulty][key]
	return out

static func _scaled(d: Dictionary) -> Dictionary:
	var out := d.duplicate(true)
	for key: String in ALONG:
		if out.has(key):
			out[key] = LevelTuning.along(float(out[key]))
	return out

## Problems in a level's lift data, for LevelDef.check().
static func problems(level: LevelDef) -> Array[String]:
	var out: Array[String] = []
	var d: Dictionary = level.data.road.get("lift", {})
	if d.is_empty():
		return out
	var what := "lift '%s'" % d.get("id", "")
	var covered := false
	for g: Dictionary in level.data.road.gaps:
		covered = covered or (absf(float(g.from) - float(d.pivot)) < 0.01 and absf(float(g.to) - float(d.pivot) - float(d.length)) < 0.01)
	if not covered:
		out.append("%s: the road needs a gap from %s to %s m for the leaf: .gap(id, %s, %s)" % [what, d.pivot, float(d.pivot) + float(d.length), d.pivot, float(d.pivot) + float(d.length)])
	if float(d.rate) <= 0.0 or float(d.deadline_angle) <= 0.0 or float(d.deadline_angle) > float(d.max) or float(d.max) > 45.0:
		out.append("%s: rate must be above 0 and deadline_angle between 0 and max, max at most 45 degrees (the steepest roof a runner can stand on)" % what)
	if level.finish_at() < float(d.pivot) + float(d.length) - 0.01:
		out.append("%s: the finish must be at the leaf's tip (%s m) or past it: it is the gate the runner jumps through" % [what, float(d.pivot) + float(d.length)])
	for l: Variant in d.lanes:
		if int(l) < 1 or int(l) > level.lanes():
			out.append("%s: lane %s is not a lane of the road" % [what, l])
	var raised := 0
	for e: Dictionary in level.data.events:
		for a: Dictionary in e.actions:
			if String(a.type) == "lift":
				raised += 1
				if String(a.target) != String(d.id):
					out.append("event '%s' raises lift '%s', which does not exist" % [e.id, a.target])
				if String(e.trigger.get("type", "")) != "player_passes" or float(e.trigger.get("at", INF)) >= float(d.booms):
					out.append("event '%s' raises the lift: it must fire when the runner passes a place before the booms" % e.id)
	if raised != 1:
		out.append("%s: exactly one event must raise it (.raise('%s')); %d do" % [what, d.id, raised])
	_last_problems(level, d, what, out)
	return out

## The last truck's and the receivers' data problems.
static func _last_problems(level: LevelDef, d: Dictionary, what: String, out: Array[String]) -> void:
	for r: Variant in d.get("receivers", []):
		if level.find("flows", String(r)).is_empty():
			out.append("%s: receiver flow '%s' does not exist" % [what, r])
	if (d.get("last_truck", {}) as Dictionary).is_empty():
		return
	for diff: String in ["easy", "standard", "brutal"]:
		var l := last_on(d, diff)
		var f := level.find("flows", String(l.flow))
		var on := "" if diff == "standard" else " (%s)" % diff
		if f.is_empty():
			out.append("%s: last truck flow '%s' does not exist" % [what, l.flow])
			return
		if not (d.lanes as Array).any(func(x: Variant) -> bool: return int(x) == int(f.lane)):
			out.append("%s: last truck flow '%s' drives in lane %s, which the lift does not reroute (lanes %s): only a rerouted lane parks a row up the leaf" % [what, l.flow, f.lane, d.lanes])
		if not FALLS.has(String(l.fall)):
			out.append("%s: last truck fall '%s' is one of %s" % [what, l.fall, ", ".join(FALLS)])
		var dv: Dictionary = d.duplicate()
		for key: String in (d.variants as Dictionary).get(diff, {}):
			dv[key] = d.variants[diff][key]
		var deadline := float(dv.delay) + float(dv.deadline_angle) / maxf(float(dv.rate), 0.001)
		if float(l.signal) + 0.001 < LevelCatalog.WARN_FORCED_MOVE:
			out.append("%s: the last truck's signal is %s s%s; it must be %s s or more" % [what, l.signal, on, LevelCatalog.WARN_FORCED_MOVE])
		if float(l.at) - float(l.signal) < float(dv.delay) or float(l.at) > deadline:
			out.append("%s: the last truck falls %s s after the event%s: its signal must start once the leaf moves (%s s) and it must fall before the lamps run out (%s s)" % [
				what, l.at, on, dv.delay, snappedf(deadline, 0.01)])
		if float(l.crest) < 0.0 or float(l.crest) > float(d.length) * 0.5:
			out.append("%s: the last truck's crest margin %s m is 0 or more and under half the leaf" % [what, l.crest])

## The lift of a level on one difficulty, or null when it has none.
static func make(level: LevelDef, difficulty: String) -> LevelLift:
	var d: Dictionary = level.data.road.get("lift", {})
	if d.is_empty():
		return null
	d = d.duplicate(true)
	for key: String in (d.variants as Dictionary).get(difficulty, {}):
		d[key] = d.variants[difficulty][key]
	var l := LevelLift.new()
	l.def = level
	l.id = String(d.id)
	l.pivot = float(d.pivot)
	l.length = float(d.length)
	l.rate = deg_to_rad(float(d.rate))
	l.max_angle = deg_to_rad(float(d.max))
	l.delay = float(d.delay)
	l.deadline_angle = deg_to_rad(float(d.deadline_angle))
	l.deadline = l.delay + l.deadline_angle / l.rate
	l.lamps = int(d.lamps)
	l.fail = String(d.fail)
	l.booms = float(d.booms)
	l.lanes = (d.lanes as Array).map(func(x: Variant) -> int: return int(x))
	l.ahead_from = float(d.from)
	l.ahead_to = float(d.to)
	l.reroute_delay = float(d.reroute_delay)
	l.speed = float(d.speed)
	l.water_from = float(d.water_from)
	l.water = float(d.water)
	l.gate = level.finish_at()
	l.last = last_on(d, difficulty)
	if String(l.last.get("fall", "")) == "out":
		var lf := level.find("flows", String(l.last.flow))
		var lane := int(lf.get("lane", 1))
		l.last.fall = "left" if lane - 1 < level.lanes() - lane else "right"       # the nearer edge (LevelHold.side_dir)
	l.receivers = (d.get("receivers", []) as Array).map(func(x: Variant) -> String: return String(x))
	for e: Dictionary in level.data.events:
		for a: Dictionary in e.actions:
			if String(a.type) == "lift":
				l.event = String(e.id)
				l.trigger_at = float(e.trigger.get("at", INF))
	return l

func tip() -> float:
	return pivot + length

## The leaf's angle (radians) `u` seconds after the event; 0 before it.
func angle(u: float) -> float:
	return clampf((u - delay) * rate, 0.0, max_angle)

## How fast the angle grows then (radians a second).
func turning(u: float) -> float:
	return rate if u > delay and (u - delay) * rate < max_angle else 0.0

## Lamps still lit `u` seconds after the event: one goes out every deadline / lamps seconds.
func lamps_lit(u: float) -> int:
	return lamps if u < 0.0 else clampi(lamps - floori(u / (deadline / float(lamps)) + 0.0001), 0, lamps)

## How far below the road the kill height is at distance s (`base` before the water).
func kill_depth(s: float, base: float) -> float:
	return water if s >= water_from else base

## Whether a road gap is the one the leaf covers.
func covers(g: Dictionary) -> bool:
	return float(g.from) >= pivot - 0.01 and float(g.to) <= tip() + 0.01

## The place of a point `s` along the road's surface and `h` above it, with the
## leaf at `theta`: Vector2(distance along the level road, height above it).
func where(s: float, h: float, theta: float) -> Vector2:
	if s <= pivot or s > tip() + 0.01 or theta <= 0.0:
		return Vector2(s, h)
	var u := s - pivot
	return Vector2(pivot + u * cos(theta) - h * sin(theta), u * sin(theta) + h * cos(theta))

## How that point moves: Vector2(along the road, up), for a point that is
## itself moving at `along` m/s up the leaf.
func velocity(s: float, h: float, theta: float, omega: float, along := 0.0) -> Vector2:
	if s <= pivot or s > tip() + 0.01 or theta <= 0.0:
		return Vector2(along, 0.0)
	var at := where(s, h, theta)
	return Vector2(-omega * at.y + along * cos(theta), omega * (at.x - pivot) + along * sin(theta))

# ---- the plan ------------------------------------------------------------------------------

## The event's action: the lift starts now. A simulation recorded for the
## route search (lift_live off) only notes the moment; see LevelTrace.
func fire(sim: LevelSim) -> void:
	if not sim.lift.is_empty():
		return
	if not sim.lift_live:
		sim.lift = {"asked": sim.time}
		return
	sim.lift = {"t0": sim.time, "tail": {}}
	sim.log.append({"t": sim.time, "what": "lift", "id": id, "why": "raised by its event"})
	_latch(sim)

## Seconds since the lift started in a simulation (-1 when it has not).
func since(sim: LevelSim, at := NAN) -> float:
	if not sim.lift.has("t0"):
		return -1.0
	return (sim.time if is_nan(at) else at) - float(sim.lift.t0)

## The parking stations of one lane, handed out front to back.
class Row extends RefCounted:
	var lift: LevelLift
	var next := 0.0            # the front of the next station
	var tail := NAN            # the rear of the last vehicle given one
	func _init(p_lift: LevelLift) -> void:
		lift = p_lift
		next = lift.tip() - TOP_MARGIN
	## Where a vehicle `long` metres long would park now (its front).
	func front(long: float) -> float:
		if next > lift.pivot - DECK_MARGIN and next - long < lift.pivot + FOOT_MARGIN:
			return lift.pivot - DECK_MARGIN
		return next
	func take(long: float) -> float:
		var f := front(long)
		next = f - long - PARK_GAP
		tail = f - long
		return f

## Who does what, decided once as the lift starts. In the rerouted lanes, the
## vehicles with their front `from` to `to` metres ahead of the runner are the
## list: front to back, each takes the next parking station it can still stop
## at. In the other lanes the vehicles that can still stop at their boom do,
## and the ones already too close park like the list. A driver with no station
## left to stop at leaves over the leaf before it is up. Everyone behind stops
## behind the last parked vehicle of their lane.
func _latch(sim: LevelSim) -> void:
	var by_lane := {}
	for v: Dictionary in sim.vehicles:
		if bool(v.wreck) or bool(v.off) or v.has("up"):
			continue
		if _free(v):
			v.lift = "free"           # a far-bank receiver: left alone (see the header)
			continue
		var lane := def.lane_at(float(v.side))
		if not by_lane.has(lane):
			by_lane[lane] = []
		(by_lane[lane] as Array).append(v)
	for lane: int in by_lane:
		var list: Array = by_lane[lane]
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) > float(b.s))
		var rerouted := lanes.has(lane)
		var listed: Array = []
		for v: Dictionary in list:
			var front := float(v.s) + float(v.half)
			var is_listed: bool
			if rerouted:
				is_listed = front - sim.player_s >= ahead_from
			else:
				is_listed = front + _stop(v) > booms - BOOM_STOP
			if is_listed:
				listed.append(v)
			else:
				v.lift = "queue" if rerouted else "boom"
		# The first of them that can lead the row: with it at the top station, it and
		# everyone behind it can still stop at theirs. The ones ahead of it leave.
		var lead := listed.size()
		for k in listed.size():
			if _row_fits(sim, listed, k):
				lead = k
				break
		# The last truck (see the header) leads its lane's row when it and those behind it can
		# stop at their stations; it parks further up, at the crest, and the row keeps its places.
		var crest := _last_index(listed) if rerouted else -1
		if crest >= 0 and _row_fits(sim, listed, crest, true):
			lead = crest
		var row := Row.new(self)
		for k in listed.size():
			var v: Dictionary = listed[k]
			if k < lead:
				v.lift = "run"
			else:
				v.lift = "park"
				v[STATION] = row.take(float(v.half) * 2.0)
				if k == crest and k == lead:
					v[STATION] = maxf(float(v[STATION]), tip() - float(last.crest))
				v[LevelHold.ROOF_UNTIL] = minf(float(v.get(LevelHold.ROOF_UNTIL, INF)), float(sim.lift.t0) + deadline)
				if k == crest and k == lead:
					var t := float(sim.lift.t0) + float(last.at)
					v[LAST] = {"warn_t": t - float(last.signal), "t": t, "fall": String(last.fall)}
					v[LevelHold.ROOF_UNTIL] = minf(float(v[LevelHold.ROOF_UNTIL]), t)
					sim.lift.last = String(v.id)
					sim.log.append({"t": sim.time, "what": "lift_last", "id": v.id, "station": v[STATION], "half": v.half,
						"why": "the last truck: parks at the crest, signals at %.1f s, falls (%s) at %.1f s" % [t - float(last.signal), last.fall, t]})
		if not is_nan(row.tail):
			sim.lift.tail[lane] = row.tail

## Whether `listed[k]` can lead its lane's row: within `to` of the runner, and
## it and everyone behind it can still stop at their stations (`crest`: it
## parks at the last truck's crest station).
func _row_fits(sim: LevelSim, listed: Array, k: int, crest := false) -> bool:
	if float(listed[k].s) + float(listed[k].half) - sim.player_s > ahead_to:
		return false
	var row := Row.new(self)
	for m in range(k, listed.size()):
		var v: Dictionary = listed[m]
		var station := row.take(float(v.half) * 2.0)
		if m == k and crest:
			station = maxf(station, tip() - float(last.crest))
		if float(v.s) + float(v.half) + _stop(v) > station:
			return false
	return true

## The index in a lane's listed vehicles (front to back) of the last truck: the
## named vehicle of its flow, else the front one of the flow. -1 when none.
func _last_index(listed: Array) -> int:
	if last.is_empty():
		return -1
	for k in listed.size():
		var v: Dictionary = listed[k]
		if String(v.flow) == String(last.flow) and (int(last.vehicle) < 0 or int(v.k) == int(last.vehicle)):
			return k
	return -1

## Whether a plan vehicle is a far-bank receiver the lift leaves alone: of a
## receiver flow, its rear past the leaf's tip.
func _free(v: Dictionary) -> bool:
	return receivers.has(String(v.flow)) and float(v.s) - float(v.half) > tip()

## How far a vehicle goes on before it can stand still, braking for a station.
static func _stop(v: Dictionary) -> float:
	return float(v.v) * float(v.v) / (2.0 * PARK_BRAKE) + 1.0

## Once a step, after the events.
func step(_sim: LevelSim) -> void:
	pass

## A vehicle's driver while the lift runs: sets the speed it wants. Returns
## true when the vehicle is parked (it does not move again; on the leaf it
## turns with the leaf).
func drive(sim: LevelSim, v: Dictionary, index := -1) -> bool:
	if not sim.lift.has("t0") or v.has("up"):
		return false
	if v.has(LAST) and _last_step(sim, v):
		return true
	if v.has("stationed"):
		v.v = 0.0
		v.cruise = 0.0
		return true
	var front := float(v.s) + float(v.half)
	if not v.has("lift"):
		# Came into the plan after the lift started.
		v.lift = "free" if _free(v) else ("run" if front > tip() else ("queue" if lanes.has(def.lane_at(float(v.side))) else "boom"))
	match String(v.lift):
		"free":
			return false            # a far-bank receiver: its own flow's driver
		"park":
			var room := float(v.station) - front
			var want := speed if since(sim) >= reroute_delay else float(v.cruise)
			v.cruise = minf(want, sqrt(2.0 * PARK_BRAKE * maxf(room, 0.0)))
			if room <= 0.2 and float(v.v) < 0.4:
				v.stationed = true
				v.v = 0.0
				v.cruise = 0.0
				if not v.has("held"):
					v.s = float(v.station) - float(v.half)
				sim.log.append({"t": sim.time, "what": "parked", "id": v.id, "why": "station at %.1f m" % float(v.station)})
				return true
		"run":
			v.cruise = maxf(float(v.cruise), LevelTuning.along(RUN_SPEED))
		"queue", "boom":
			var line := booms - BOOM_STOP
			if String(v.lift) == "queue":
				line = float((sim.lift.tail as Dictionary).get(def.lane_at(float(v.side)), pivot - DECK_MARGIN + LevelSim.CAUTION_STOP)) - LevelSim.CAUTION_STOP
			# Behind another vehicle that is stopping or stopped for the bridge: short of it, as a queue forms.
			for j in range(index - 1, -1, -1):
				var o: Dictionary = sim.vehicles[j]
				if float(o.s) - float(v.s) > 80.0:
					break
				if String(o.get("lift", "run")) != "run" and not o.has("up") and absf(float(o.side) - float(v.side)) < LevelSim.LANE_TOLERANCE:
					line = minf(line, float(o.s) - float(o.half) - LevelSim.CAUTION_STOP)
					break
			v.cruise = minf(float(v.cruise), sqrt(2.0 * LevelSim.CAUTION_BRAKE * maxf(line - front, 0.0)))
	return false

## The last truck in the plan: its signal is logged at warn_t; from its fall
## time it is not a place to stand (`off`: it leads nobody and finishes
## nothing) and it goes off the leaf's side. With a body in the game
## (`held`) the body does the fall (LiftBridge) and the plan reads it back; it
## is gone when the body is (Traffic frees it far below), or MAX_FALL after.
## True when the fall has it.
func _last_step(sim: LevelSim, v: Dictionary) -> bool:
	var o: Dictionary = v[LAST]
	if not o.has("warned") and sim.time + LevelPlan.DT * 0.5 >= float(o.warn_t):
		o.warned = true
		sim.log.append({"t": sim.time, "what": "lift_signal", "id": v.id, "why": "the last truck signals: it falls (%s) at %.1f s" % [o.fall, float(o.t)], "until": o.t})
	if sim.time + LevelPlan.DT * 0.5 < float(o.t):
		return false
	if not v.has(FALLING):
		v[FALLING] = true
		v.off = true
		v.erase("stationed")
		v.cruise = 0.0
		sim.log.append({"t": sim.time, "what": "lift_fall", "id": v.id, "why": "the last truck falls off the %s side" % o.fall})
	if sim.time >= float(o.t) + MAX_FALL:
		v.gone = "fell from lift %s" % id
		return true
	if v.has("held"):
		return true                 # its body falls; the plan reads it back
	var dir := 1.0 if String(o.fall) == "right" else -1.0
	v.side = float(v.side) + dir * SIDE_RATE * LevelPlan.DT
	if float(v.side) * dir > fall_edge(String(v.kind)):
		v.gone = "fell off the %s side of lift %s" % [o.fall, id]
	return true

## Metres from the driving line (outward) where a vehicle of `kind` is off the leaf's side.
func fall_edge(kind: String) -> float:
	return float(def.lanes()) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER + float(LevelCatalog.VEHICLES[kind].width) * 0.5 + FALL_CLEAR

# ---- reach ----------------------------------------------------------------------------------

## The two vehicles of a hop as LevelReach.transfer reads them, with the leaf
## at `theta` turning at `omega`: a vehicle on the leaf is given the place,
## height and motion of the roof edge the hop uses (the front edge of the one
## left, the rear edge of the one landed on), and the runner's climb up a
## tilted roof is theirs to keep at the take-off.
func pair(a: Dictionary, b: Dictionary, theta: float, omega: float, run: float) -> Array:
	if theta <= 0.0:
		return [a, b]
	var forward := float(b.s) > float(a.s) + 1.0
	var a2 := _posed(a, theta, omega, true if forward else false, not forward)
	var b2 := _posed(b, theta, omega, false, not forward)
	if forward and float(a.s) > pivot:
		a2.vy = float(a2.get("vy", 0.0)) + run * sin(theta)
	return [a2, b2]

func _posed(v: Dictionary, theta: float, omega: float, front: bool, middle: bool) -> Dictionary:
	var top: Array = LevelCatalog.VEHICLES[String(v.kind)].tops[0]
	var z := 0.0 if middle else float(top[1] if front else top[0])
	var s := float(v.s) + z
	if s <= pivot or s > tip() + 0.01:
		return v
	var at := where(s, float(top[2]), theta)
	var vel := velocity(s, float(top[2]), theta, omega, float(v.v))
	var out := v.duplicate()
	out.s = at.x - z
	out.y = at.y - float(top[2])
	out.v = vel.x
	out.vy = vel.y
	return out

## The last jump: from the front edge of top `top_index` of vehicle `v`, with
## the leaf at `theta` turning at `omega`, does a run and a jump cross the gate
## plane still above the far road? {ok, air (seconds to the plane), needs,
## height (above the far road at the plane), from (where the jump starts)}.
func leap(v: Dictionary, top_index: int, theta: float, omega: float, run: float, allow_double: bool, margin := 1.0, edge := 0.3) -> Dictionary:
	var tops: Array = LevelCatalog.VEHICLES[String(v.kind)].tops
	var top: Array = tops[clampi(top_index, 0, tops.size() - 1)]
	var s := float(v.s) + float(top[1]) - edge
	var on_leaf := s > pivot and s <= tip() + 0.01 and theta > 0.0
	var at := where(s, float(top[2]), theta)
	var vel := velocity(s, float(top[2]), theta, omega, float(v.v))
	var out := {"ok": false, "air": 0.0, "needs": "", "height": -INF, "from": at.x}
	var far := gate - at.x
	if far <= 0.0 or far > 36.0:
		return out           # further than any jump carries
	var vh := vel.x + run * margin
	if vh <= 0.5:
		return out
	var t_gate := far / vh
	var up := LevelTuning.value("jump") + vel.y + (run * margin * sin(theta) if on_leaf else 0.0)
	# The rest of the leaf, up to its tip, stands in the flight's way and is still rising.
	var t_tip := (pivot + length * cos(theta) - at.x) / vh if on_leaf else -1.0
	var best := -INF
	var needs := "jump"
	if _over_leaf(at, up, vh, theta, omega, t_tip, -1.0):
		best = height_at(at.y, up, t_gate, -1.0)
	if best < GATE_CLEAR and allow_double:
		var td := 0.1
		while td < t_gate:
			var h := height_at(at.y, up, t_gate, td)
			if h > best and _over_leaf(at, up, vh, theta, omega, t_tip, td):
				best = h
				needs = "double jump"
			td += 0.05
	out.height = best
	out.air = t_gate
	out.needs = needs
	out.ok = best >= GATE_CLEAR
	return out

## Whether a jump from `at` (place, height above the hinge) passes over the
## leaf ahead of it. Each arc of a jump bends down and the leaf is straight, so
## it is enough to look where the flight passes the tip and where the double
## jump is pressed.
func _over_leaf(at: Vector2, up: float, vh: float, theta: float, omega: float, t_tip: float, td: float) -> bool:
	if t_tip <= 0.0:
		return true
	var times := [t_tip]
	if td > 0.0 and td < t_tip:
		times.append(td)
	for t: float in times:
		var th := minf(theta + omega * t, max_angle)
		var along := minf(at.x + vh * t - pivot, length * cos(th))
		if height_at(at.y, up, t, td) < along * tan(th) + TIP_CLEAR:
			return false
	return true

## Whether `v` is the front vehicle of its lane before the leaf's tip in a
## trace frame: the last jump is made from that one (from any other, the
## vehicles ahead of it stand in the way).
func leads(frame: Dictionary, v: Dictionary) -> bool:
	if not frame.has("lift_leads"):
		var fronts := {}
		for o: Dictionary in frame.vehicles:
			if bool(o.wreck) or bool(o.off) or o.has("up") or float(o.s) > tip():
				continue
			var key := roundi(float(o.side) * 2.0)
			fronts[key] = maxf(float(fronts.get(key, -INF)), float(o.s))
		frame.lift_leads = fronts
	return float(v.s) >= float((frame.lift_leads as Dictionary).get(roundi(float(v.side) * 2.0), -INF)) - 0.01

## A route search's pair of vehicles for LevelReach.transfer in a frame: as
## they are, or with the leaf up, posed where the hop meets them (pair()).
## `lift` may be null (no lift on the level).
static func posed(lift: LevelLift, frame: Dictionary, v: Dictionary, b: Dictionary, runner: Dictionary) -> Array:
	if lift == null or float(frame.get("lift", 0.0)) <= 0.0:
		return [v, b]
	return lift.pair(v, b, float(frame.lift), float(frame.lift_w), float(runner.speed) * float(runner.margin))

## Whether an ordinary transfer's flight in an endgame recording (the bridge
## raised) runs into the rising leaf: `w` is LevelReach.transfer's way from
## `v` to `b` in `frame`, worked out on the posed pair (posed()). The flight
## goes straight along the road from its take-off to its landing, and up as
## the jump (with the take-off roof's climb; the double jump at the top of the
## first, as the reach model presses it). At each moment the leaf stands at
## its angle then, and the feet must pass TIP_CLEAR over it (a runner's
## radius ahead of them). The gate leap checks its own flight (leap()).
## LevelRoutes.search calls this for every transfer.
static func flight_hit(trace: LevelTrace, frame: Dictionary, v: Dictionary, b: Dictionary, w: Dictionary, runner: Dictionary) -> bool:
	var lift := trace.plan.lift
	if lift == null or trace.lift_t0 < 0.0 or not w.has("from_top") or not w.has("to_top"):
		return false
	var air := float(w.air)
	if air <= 0.0 or lift.angle(float(frame.t) + air - trace.lift_t0) <= 0.0:
		return false
	var pair := posed(lift, frame, v, b, runner)
	var a: Dictionary = pair[0]
	var c: Dictionary = pair[1]
	var ta: Array = w.from_top
	var tb: Array = w.to_top
	# Where the feet leave and come down, along the level road (in a's frame the
	# flight runs from pa to pb while a moves on).
	var x0 := float(a.s) + float(w.get("pa", float(ta[1])))
	var x1 := float(a.s) + float(a.v) * air + float(w.pb) if w.has("pb") else float(c.s) + float(c.v) * air + float(tb[0])
	if maxf(x0, x1) + Player.RADIUS <= lift.pivot or minf(x0, x1) - Player.RADIUS > lift.tip():
		return false
	var y0 := float(a.get("y", 0.0)) + float(ta[2])
	var up := LevelTuning.value("jump") + float(a.get("vy", 0.0))
	var td := up / LevelTuning.value("g_up") if String(w.needs) == "double jump" else -1.0
	var n := clampi(ceili(air / 0.04), 4, 80)
	for k in range(1, n):
		var t := air * float(k) / float(n)
		var th := lift.angle(float(frame.t) + t - trace.lift_t0)
		if th <= 0.0:
			continue
		var x := lerpf(x0, x1, float(k) / float(n))
		var reach_x := lift.length * cos(th)
		var along := minf(x + Player.RADIUS - lift.pivot, reach_x)
		if along <= 0.0 or x - Player.RADIUS > lift.pivot + reach_x:
			continue
		if height_at(y0, up, t, td) < along * tan(th) + TIP_CLEAR:
			return true
	return false

## The bot's side of flight_hit: whether a flight (BotWorld.flight_blocked's:
## feet at `p` (along, across) and world height `y`, going up at `vy` and
## along at `vel`, for `t` seconds from `delay` seconds from now) runs into the
## rising leaf, at its angle at each moment, with BOT_OVER to spare.
static func bot_leaf_hit(w: BotWorld, p: Vector2, y: float, vy: float, vel: Vector2, t: float, delay: float) -> bool:
	var bridge := w.run.lift_bridge if w.run != null and w.run.plan.lift != null else null
	if bridge == null or bridge.since < 0.0 or t <= 0.0:
		return false
	var lift := w.run.plan.lift
	var x_end := p.x + vel.x * t
	if maxf(p.x, x_end) + Player.RADIUS <= lift.pivot or minf(p.x, x_end) - Player.RADIUS > lift.tip():
		return false
	var hinge_y := w.run.road.path.point(lift.pivot).y
	var n := clampi(ceili(t / 0.04), 4, 80)
	for k in range(1, n + 1):
		var tk := t * float(k) / float(n)
		var th := minf(bridge.theta + bridge.omega * (delay + tk), lift.max_angle)
		if th <= 0.0:
			continue
		var x := p.x + vel.x * tk
		var reach_x := lift.length * cos(th)
		var along := minf(x + Player.RADIUS - lift.pivot, reach_x)
		if along <= 0.0 or x - Player.RADIUS > lift.pivot + reach_x:
			continue
		if BotJump.height_at(y, vy, tk) < hinge_y + along * tan(th) + BOT_OVER:
			return true
	return false

## The route search's jump through the gate in an endgame recording (the
## bridge raised): from the front vehicle of its lane before the leaf's tip,
## crossing the gate plane above the far road before the lamps run out.
## {air, needs, slack} or {} (LevelRoutes.search calls this).
static func gate_leap(trace: LevelTrace, frame: Dictionary, v: Dictionary, st: Dictionary, runner: Dictionary) -> Dictionary:
	var lift := trace.plan.lift
	if bool(v.off) or v.has("up") or not lift.leads(frame, v):
		return {}
	var jump := lift.leap(v, int(st.get("top", 0)), float(frame.get("lift", 0.0)), float(frame.get("lift_w", 0.0)),
		float(runner.speed), bool(runner.double), float(runner.margin), float(runner.edge))
	if not bool(jump.ok) or float(frame.t) + float(jump.air) > trace.lift_t0 + lift.deadline:
		return {}
	return {"air": jump.air, "needs": jump.needs, "slack": jump.height}

## A runner on vehicle `v` is past a lift bridge's trigger: the rest of their
## run is played in the endgame recording (the lift raised as the reference
## runner reaches the trigger), counted from the moment they passed the
## trigger themselves (riding `v` over it, or in the air on the way to it), and
## from the vehicle that stands where theirs does then, in their lane. The
## recording keeps one search per such vehicle, moment, top, transfers left and runner.
## LevelRoutes.search calls this.
static func hand_over(trace: LevelTrace, frame: Dictionary, index: int, v: Dictionary, st: Dictionary, used: int, runner: Dictionary) -> Dictionary:
	var plan := trace.plan
	var lift := plan.lift
	var eg := trace.endgame
	var out := {"finished": false, "finish_t": -1.0, "transfers": [], "needs_double": false, "reached_s": float(v.s), "end": "", "runner": runner.name}
	if eg == null:
		out.end = "on %s at %.1f s: the bridge is never raised on the plan" % [v.id, frame.t]
		return out
	var passed := float(frame.t) - (float(v.s) - lift.trigger_at) / maxf(float(v.v), 1.0)
	var before: Array = st.path
	if index == int(st.since):
		passed = float(frame.t)
		if not before.is_empty():
			var last: Dictionary = before[-1]
			if float(last.s) < lift.trigger_at and float(v.s) > float(last.s):
				passed = float(last.t) + (float(frame.t) - float(last.t)) * (lift.trigger_at - float(last.s)) / (float(v.s) - float(last.s))
	var j := clampi(roundi((float(frame.t) - passed) / trace.dt), 0, eg.frames.size() - 1)
	var lane := plan.def.lane_at(float(v.side))
	var left := -1 if int(runner.max_transfers) < 0 else int(runner.max_transfers) - used
	var pick := ""
	var near := 26.0
	for o: Dictionary in eg.frames[j].vehicles:
		if bool(o.wreck) or bool(o.off) or String(o.kind) != String(v.kind) or plan.def.lane_at(float(o.side)) != lane:
			continue
		var d := absf(float(o.s) - float(v.s))
		if d < near:
			near = d
			pick = String(o.id)
	if pick == "":
		out.end = "on %s at %.1f s: no %s stands near the bridge's trigger in lane %d on the plan" % [v.id, frame.t, v.kind, lane]
		return out
	# Kept on the bridge's recording, so every search of this runner from this plan shares it.
	var memo := eg.handed
	var key := "%s|%d|%d|%d|%d|%d" % [pick, j, left, int(st.get("top", 0)), runner.hash(), LevelTuning.now().hash()]
	if not memo.has(key):
		var r2 := runner.duplicate()
		r2.max_transfers = left
		r2.start_top = int(st.get("top", 0))
		memo[key] = LevelRoutes.search(eg, pick, float(eg.frames[j].t), r2)
	var d: Dictionary = memo[key]
	var shift := float(frame.t) - float(eg.frames[j].t)
	out.finished = bool(d.finished)
	out.reached_s = maxf(float(v.s), float(d.reached_s))
	out.end = String(d.end)
	if bool(d.finished):
		out.finish_t = float(d.finish_t) + shift
		var path: Array = (st.path as Array).duplicate()
		for tr: Dictionary in d.transfers:
			var moved := tr.duplicate()
			moved.t = float(tr.t) + shift
			path.append(moved)
		out.transfers = path
		for tr: Dictionary in path:
			out.needs_double = bool(out.needs_double) or tr.needs == "double jump"
	return out


## Height after `t` seconds of a jump that starts at height y going up at
## `up`, with the double jump pressed at `td` (never, when below 0). The fall
## speed's cap is left out (a long fall comes down a little sooner here).
static func height_at(y: float, up: float, t: float, td: float) -> float:
	if td < 0.0 or td >= t:
		return arc(y, up, t)
	return arc(arc(y, up, td), LevelTuning.value("double"), t - td)

static func arc(y: float, up: float, t: float) -> float:
	var g_up := LevelTuning.value("g_up")
	var g_down := LevelTuning.value("g_down")
	if up <= 0.0:
		return y + up * t - 0.5 * g_down * t * t
	var t_up := up / g_up
	if t <= t_up:
		return y + up * t - 0.5 * g_up * t * t
	return y + up * up / (2.0 * g_up) - 0.5 * g_down * (t - t_up) * (t - t_up)

# ---- the game: the last truck ---------------------------------------------------------------

## LevelRun._sync_bodies, for every plan vehicle: the last truck's signal on
## its body from warn_t (the horn through Vehicle.warn, the level's hazard
## lights whose "doomed" mark holds the fall's time), and from its fall true:
## LiftBridge slides its body off the leaf's side and lets it fall; the
## level run gives it no other order and never makes a body for it.
static func run_fall(run: LevelRun, v: Dictionary, body: Vehicle) -> bool:
	if not v.has(LAST):
		return false
	var o: Dictionary = v[LAST]
	if body != null and o.has("warned") and not body.has_meta("lift_warned"):
		body.set_meta("lift_warned", true)
		body.hazard = false
		body.warn()
		if not body.has_meta("doomed"):
			run._hazard_lights(body, float(o.t))
	if not v.has(FALLING):
		return false
	if body != null:
		body.set_meta("lift_fall", String(o.fall))
		body.hazard = true          # Traffic keeps it off rails
	return true

## LevelRun._sync_bodies, for a body whose plan vehicle is gone: the last truck goes on falling.
static func run_keeps_falling(body: Vehicle) -> bool:
	return body.has_meta("lift_fall")

## BotWorld._add_car: the last truck's roof is gone at its fall (LevelHold.bot_read
## reads ROOF_UNTIL as doom_in); once it falls it is leaving and stops nowhere.
static func bot_read(car: Dictionary, pv: Dictionary) -> void:
	if pv.has(FALLING):
		car.leaving = true
		car.stops_at = INF

## The flow's words on the map (LevelMap._flow_words): "" when the flow is neither.
static func flow_words(def: LevelDef, f: Dictionary) -> String:
	var d: Dictionary = def.data.road.get("lift", {})
	if d.is_empty():
		return ""
	var l := last_on(d, "standard")
	if not l.is_empty() and String(l.flow) == String(f.id):
		return "lift '%s' last truck%s: parks at the crest, signals %s s, falls %s %s s after the lift's event" % [
			d.id, "" if int(l.vehicle) < 0 else " #%d" % int(l.vehicle), MapStyle.trim(float(l.signal)),
			"off the nearer side" if String(l.fall) == "out" else "off the %s side" % l.fall, MapStyle.trim(float(l.at))]
	if (d.get("receivers", []) as Array).has(String(f.id)):
		return "lift '%s' far-bank receiver: past the tip, kept at its own speed" % d.id
	return ""

# ---- the bot --------------------------------------------------------------------------------

## Metres a bot's gate jump passes over what stands in its way by.
const BOT_OVER := 0.6

## Whether the bot's world has a lift bridge that is up (its gate is a plane
## in the air above the gap, LevelBot._gate_jump asks bot_gate()).
static func bot_raised(w: BotWorld) -> bool:
	return w.run != null and w.run.plan.lift != null and w.run.lift_bridge != null and w.run.lift_bridge.since >= 0.0

## The bot's leap through a raised gate (LevelBot._gate_jump): whether a run
## off the front edge of a top walkable from here (`reach` of `car`) and a
## jump cross the gate plane above the far road, with the profile's
## `gate_spare` to spare, over everything that stands in between (the rest of
## the rising leaf, the vehicles parked ahead). {} when not; else {spot, edge,
## go (the speed the feet need at the edge), needs, td (seconds into the
## flight to press the double jump; -1: none), window}.
static func bot_gate(w: BotWorld, car: Dictionary, reach: Array, profile: Dictionary, edge_in: float) -> Dictionary:
	var lift := w.run.plan.lift
	var me := w.me
	var top := float(me.top)
	var spare := float(profile.get("gate_spare", 0.8))
	var gate_y := w.run.road.path.point(lift.gate).y
	var best := {}
	for k: int in reach:
		var sp: Dictionary = car.spots[k]
		var edge := float(sp.a1) - edge_in
		if edge < (me.p as Vector2).x - 1.5 or lift.gate - edge > 36.0 or lift.gate - edge <= 0.0:
			continue
		var slope := float(sp.slope)
		var cosine := 1.0 / sqrt(1.0 + slope * slope)
		var vel: Vector2 = sp.vel
		var run_t := maxf(edge - (me.p as Vector2).x, 0.0) / maxf(top * cosine, 1.0)
		var x0 := edge + vel.x * run_t
		var y0 := BotJump.spot_height(sp, edge) + float(sp.vy) * run_t
		var vh := maxf(vel.x + top * 0.97, 1.0)
		var t_gate := (lift.gate - x0) / vh
		var up := Player.JUMP_SPEED + float(sp.vy) + maxf(top * 0.95 * slope * cosine, 0.0)
		var tries: Array = [-1.0]
		if bool(profile.double):
			var t := 0.15
			while t < t_gate:
				tries.append(t)
				t += 0.05
		for td: float in tries:
			var height := height_at(y0, up, t_gate, td) - gate_y
			if height < spare or (not best.is_empty() and (td >= 0.0 or height <= float(best.height))):
				continue
			if not _bot_way_clear(w, car, reach, x0, y0, up, vh, td, run_t, edge_in):
				continue
			best = {"spot": sp, "edge": edge, "go": top * cosine * 0.8, "needs": "jump" if td < 0.0 else "double jump", "td": td, "height": height,
				"window": {"height": snappedf(height, 0.01), "far": snappedf(lift.gate - x0, 0.01)}}
			if td < 0.0:
				break
	return best

## Whether the flight of a bot's gate jump (from place x0 along the road at
## world height y0, going up at `up` and along at `vh`, the double jump at
## `td`) passes over the leaf ahead of it and over every top in its lane.
static func _bot_way_clear(w: BotWorld, car: Dictionary, reach: Array, x0: float, y0: float, up: float, vh: float, td: float, run_t: float, edge_in: float) -> bool:
	var lift := w.run.plan.lift
	var bridge := w.run.lift_bridge
	var hinge_y := w.run.road.path.point(lift.pivot).y
	var checks: Array = []          # [place along the road, world height to pass over]
	if x0 > lift.pivot and bridge.theta > 0.0:
		var t_tip := (lift.pivot + lift.length * cos(bridge.theta) - x0) / vh
		for t: float in [t_tip, td]:
			if t <= 0.0 or t > t_tip:
				continue
			var th := minf(bridge.theta + bridge.omega * (run_t + t), lift.max_angle)
			var along := minf(x0 + vh * t - lift.pivot, lift.length * cos(th))
			checks.append([lift.pivot + along, hinge_y + along * tan(th) + BOT_OVER])
	var side := (w.me.p as Vector2).y
	for c: Dictionary in w.cars:
		for sp: Dictionary in c.spots:
			if String(c.id) == String(car.id) and reach.has(int(sp.i)) and float(sp.a1) <= x0 + edge_in + 0.05:
				continue
			if side < float(sp.b0) - 0.5 or side > float(sp.b1) + 0.5 or float(sp.a1) < x0 + 0.3 or float(sp.a0) > lift.gate:
				continue
			for place: float in [maxf(float(sp.a0), x0), minf(float(sp.a1), lift.gate)]:
				checks.append([place, BotJump.spot_height(sp, place) + BOT_OVER])
			if td > 0.0 and x0 + vh * td > float(sp.a0) and x0 + vh * td < float(sp.a1):
				checks.append([x0 + vh * td, BotJump.spot_height(sp, x0 + vh * td) + BOT_OVER])
	for check: Array in checks:
		if height_at(y0, up, (float(check[0]) - x0) / vh, td) < float(check[1]):
			return false
	return true

## The leaf angles (degrees) between which the last jump from a `kind` parked
## at the top station crosses the gate: [first, last], or [] when it never does.
func leap_window(kind: String, run: float, allow_double: bool, margin := 1.0, edge := 0.3) -> Array:
	var half := float(LevelCatalog.VEHICLES[kind].length) * 0.5
	var v := {"kind": kind, "s": tip() - TOP_MARGIN - half, "v": 0.0}
	var first := -1.0
	var last := -1.0
	var deg := 0.0
	while deg <= rad_to_deg(max_angle) + 0.001:
		if bool(leap(v, 0, deg_to_rad(deg), rate if deg > 0.0 else 0.0, run, allow_double, margin, edge).ok):
			if first < 0.0:
				first = deg
			last = deg
		elif first >= 0.0:
			break
		deg += 0.5
	return [first, last] if first >= 0.0 else []

## What the validator says about the lift under "Reachable": the window of
## the last jump against the deadline. [{ok, text}].
func findings(lead_kind: String) -> Array:
	var out: Array = []
	var d_deg := rad_to_deg(deadline_angle)
	var single := leap_window(lead_kind, LevelReach.run_speed(0), false, 0.9)
	var double := leap_window(lead_kind, LevelReach.run_speed(0), true, 0.9)
	var fast := leap_window(lead_kind, LevelReach.run_speed(4), true)
	var say := func(w: Array) -> String:
		return "never" if w.is_empty() else "from %.1f to %.1f degrees (%.1f to %.1f s after the bridge's trigger)" % [w[0], w[1], delay + deg_to_rad(float(w[0])) / rate, delay + deg_to_rad(float(w[1])) / rate]
	var text := "Lift '%s': the leaf rises %.1f degrees a second from %.1f s after its trigger; the lamps run out at %.0f degrees, %.1f s after it (\"%s\"). The last jump from a %s parked at the top of the leaf crosses the gate at %.0f m: Flow 0 with a single jump %s; with the double jump %s; Flow 4 %s." % [
		id, rad_to_deg(rate), delay, d_deg, deadline, fail, lead_kind, gate, say.call(single), say.call(double), say.call(fast)]
	var open_to_deadline := not double.is_empty() and float(double[1]) >= d_deg - 0.5
	if not last.is_empty() and not receivers.is_empty():
		# The finale is the last truck and the receiver (last_findings): the gate leap is one more way, not the one.
		out.append({"ok": true, "text": text + " This lift ends on its last truck and the far-bank receiver, so the gate leap is not required."})
		return out
	out.append({"ok": open_to_deadline, "text": text if open_to_deadline else text + " The lamps promise more time than a Flow 0 runner with the double jump has: lower deadline_angle, or bring the gate nearer."})
	if single.is_empty():
		out.append({"ok": false, "text": "Lift '%s': a single jump never crosses the gate from the top of the leaf." % id})
	return out

## The validator's findings on the last truck and the receivers, from the
## endgame recording (`eg`, the lift raised as the reference runner reaches
## its trigger): [{ok, text, at, t}]. None when the lift has neither.
func last_findings(eg: LevelTrace) -> Array:
	var out: Array = []
	if last.is_empty() and receivers.is_empty():
		return out
	if eg == null or eg.frames.is_empty():
		out.append({"ok": false, "text": "Lift '%s': the plan never raises it, so its last truck and receivers are never seen." % id, "at": pivot, "t": null})
		return out
	var t0 := eg.lift_t0
	if not receivers.is_empty():
		var free: Array = []
		for v: Dictionary in eg.frames[0].vehicles:
			if receivers.has(String(v.flow)) and float(v.s) - float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5 > tip():
				free.append("%s at %s m, %s m/s" % [v.id, snappedf(float(v.s), 0.1), snappedf(float(v.v), 0.1)])
		if free.is_empty():
			out.append({"ok": false, "text": "Lift '%s': no vehicle of the receiver flow%s %s is past the leaf's tip (%s m) when the lift starts, so none is left alone to catch the runner. Fix: place the receiver on the far bank by then." % [
				id, "" if receivers.size() == 1 else "s", ", ".join(receivers), snappedf(tip(), 0.1)], "at": tip(), "t": t0})
		else:
			out.append({"ok": true, "text": "Lift '%s': far-bank receiver%s at the lift's start, left alone by the reroute and its speed: %s." % [id, "" if free.size() == 1 else "s", "; ".join(free)], "at": tip(), "t": t0})
	if last.is_empty():
		return out
	var t := t0 + float(last.at)
	var warn_t := t - float(last.signal)
	var who := {}
	var at_warn := {}
	var fell := false
	var last_id := ""
	var station := NAN          # where its front parks (the plan's station, logged with "lift_last")
	var plan_half := 0.0
	var parked_t := INF
	for e: Dictionary in eg.log:
		if String(e.what) == "lift_last":
			last_id = String(e.id)
			station = float(e.get("station", NAN))
			plan_half = float(e.get("half", 0.0))
	for e: Dictionary in eg.log:
		if String(e.what) == "parked" and String(e.id) == last_id:
			parked_t = minf(parked_t, float(e.t))
	var at_release := {}        # the last frame before its fall: where it stands at the release
	for frame: Dictionary in eg.frames:
		if who.is_empty():
			who = (frame.by_id as Dictionary).get(last_id, {})
		if who.is_empty():
			continue
		var me: Dictionary = (frame.by_id as Dictionary).get(String(who.id), {})
		if at_warn.is_empty() and float(frame.t) + 0.001 >= warn_t and not me.is_empty():
			at_warn = me
		if not at_warn.is_empty() and not me.is_empty() and not bool(me.off) and float(frame.t) + 0.001 < t:
			at_release = me
		if me.is_empty() and float(frame.t) >= t:
			fell = true
			break
	if who.is_empty():
		out.append({"ok": false, "text": "Lift '%s': the last truck of flow '%s'%s is never parked at the crest: when the lift starts it is not in a rerouted lane %s to %s m ahead of the runner, or it cannot stop at the crest from its speed. Fix: move the flow, or name another vehicle." % [
			id, last.flow, "" if int(last.vehicle) < 0 else " (#%d)" % int(last.vehicle), snappedf(ahead_from, 1.0), snappedf(ahead_to, 1.0)], "at": pivot, "t": t0})
		return out
	var ok := true
	var text := "Lift '%s': the last truck %s parks at the crest (its front %s m short of the tip), signals %s s (horn, hazard lights) from %s s and falls %s at %s s, %s s after the trigger" % [
		id, who.id, last.crest, last.signal, snappedf(warn_t - t0, 0.01), "off the %s side" % last.fall, snappedf(t - t0, 0.01), snappedf(float(last.at), 0.01)]
	# Its signal may start while it is still on its last approach to its station
	# (the fall comes earlier, in view); it must then stand at
	# that station, stopped, at the release.
	var stood := not at_warn.is_empty() and float(at_warn.v) <= 0.05 and float(at_warn.s) >= pivot
	var approach := not stood and _on_approach(at_warn, station, plan_half)
	var stand := at_warn if stood else at_release
	if not stood and not approach:
		ok = false
		text += "; but it is not standing on the leaf when its signal starts, nor on its way up to its station (%s). Fix: a later `at`, or the flow nearer the trigger." % _where_text(at_warn, station, plan_half)
	elif approach and not _at_station(at_release, station, plan_half):
		ok = false
		text += "; its signal starts on its approach (%s), but it is not stopped at its station at the release, %s s (%s). Fix: a later `at`, or the flow nearer the trigger, so that it stands at its station when it falls." % [
			_where_text(at_warn, station, plan_half), snappedf(t - t0, 0.01), _where_text(at_release, station, plan_half)]
	elif not fell:
		ok = false
		text += "; but the plan still has it %s s after its fall." % MAX_FALL
	else:
		if approach:
			text += ". Its signal starts on its last approach to its station (%s); it stands there from %s s and at the release" % [
				_where_text(at_warn, station, plan_half), "?" if parked_t == INF else str(snappedf(parked_t - t0, 0.01))]
		text += ". Its roof is a take-off until then and gone from then. The release is at the finish: allowed for the lift's planned last-truck fall (a slide or an off_map must start %s m before it)." % snappedf(LevelSlide.FINISH_ROOM, 1.0)
	if ok:
		var dir := 1.0 if String(last.fall) == "right" else -1.0
		var me_side := float(stand.get("side", 0.0))
		var me_s := float(stand.get("s", 0.0))
		var half := float(LevelCatalog.VEHICLES[String(who.kind)].length) * 0.5
		for frame: Dictionary in eg.frames:
			if float(frame.t) < t or float(frame.t) > t + 3.0:
				continue
			for o: Dictionary in frame.vehicles:
				if String(o.id) != String(who.id) and (float(o.side) - me_side) * dir > 1.0 and absf(float(o.s) - me_s) < half + float(LevelCatalog.VEHICLES[String(o.kind)].length) * 0.5 + 1.0:
					ok = false
					text += " %s stands beside it on its %s side at %s s: its way off the leaf is not clear. Fix: fall to the other side, or keep that lane clear there." % [o.id, last.fall, snappedf(float(frame.t), 0.1)]
					break
			if not ok:
				break
	out.append({"ok": ok, "text": text, "at": tip(), "t": t})
	return out

## The validator's word on a leaf that the plan's endgame (`eg`) leaves empty
## at its end: the last truck has fallen and nothing else stands parked on it
## (Last Exit). Allowed only for a lift with a last truck and
## receivers whose finale is proven: one of the routes found (`routes`,
## LevelRoutes.search results) goes from the last truck onto a receiver's
## vehicle, and from there receivers carry the runner over the finish line
## (or to a leap through the gate off a receiver).
## {ok, text}; {} when the lift has no last truck or no receiver (the old
## rule stands: a leaf with nothing parked on it fails).
func empty_leaf(eg: LevelTrace, routes: Array) -> Dictionary:
	if last.is_empty() or receivers.is_empty() or eg == null:
		return {}
	var last_id := ""
	for e: Dictionary in eg.log:
		if String(e.what) == "lift_last":
			last_id = String(e.id)
	var head := "Lift '%s': the leaf is empty at the end of the plan (its last truck%s has fallen and nothing else is parked on it)" % [id, "" if last_id == "" else " " + last_id]
	for r: Dictionary in routes:
		if not bool(r.get("finished", false)):
			continue
		var tr: Array = r.transfers
		var k := -1
		for j in tr.size():
			if String(tr[j].from) == last_id and _is_receiver(eg, String(tr[j].to)):
				k = j
		if last_id == "" or k < 0:
			continue
		# From there on receivers carry the runner: over the line, or to a leap through the gate off one.
		var carried := true
		var leap := false
		for j in range(k + 1, tr.size()):
			leap = String(tr[j].to) == LevelRoutes.GATE and _is_receiver(eg, String(tr[j].from))
			carried = carried and (_is_receiver(eg, String(tr[j].to)) or leap)
		if carried:
			return {"ok": true, "text": "%s: allowed, the finale is proven. The %s route leaves %s for the receiver %s at %s s, which carries the runner %s, finishing at %s s." % [
				head, r.get("runner", "?"), last_id, tr[k].to, snappedf(float(tr[k].t), 0.01),
				"to a leap through the gate" if leap else "over the finish line", snappedf(float(r.finish_t), 0.01)]}
	var seen: Array = []
	for r: Dictionary in routes:
		var hops: Array = (r.get("transfers", []) as Array).map(func(x: Dictionary) -> String: return "%s → %s" % [x.from, x.to])
		seen.append("%s: %s" % [r.get("runner", "?"), ("finishes at %s s via %s" % [snappedf(float(r.finish_t), 0.01), ", ".join(hops) if not hops.is_empty() else "no transfer"]) if bool(r.get("finished", false)) else "no finish (%s)" % r.get("end", "")])
	return {"ok": false, "text": "%s, and no route found goes from the last truck onto a receiver (%s) that carries the runner to the finish line, so there is nothing to finish from (%s). Fix: time the receiver to be in reach of the last truck before its fall and to cross the finish line, or keep a vehicle parked on the leaf." % [
		head, ", ".join(receivers), "none searched" if seen.is_empty() else "; ".join(seen)]}

## Whether a vehicle id is of a receiver flow (by the endgame recording, else by its id: "flow#k").
func _is_receiver(eg: LevelTrace, vid: String) -> bool:
	for frame: Dictionary in eg.frames:
		var v: Dictionary = (frame.by_id as Dictionary).get(vid, {})
		if not v.is_empty():
			return receivers.has(String(v.flow))
	return receivers.has(vid.get_slice("#", 0))

## Whether the last truck, at its signal (`me`, a frame's snapshot), is on its
## way up to its station: in the plan, not falling, short of the station.
static func _on_approach(me: Dictionary, station: float, half: float) -> bool:
	return not me.is_empty() and not bool(me.off) and not bool(me.wreck) and not is_nan(station) \
		and float(me.s) + half <= station + STATION_NEAR

## Whether the last truck stands still at its station (its front within STATION_NEAR of it).
static func _at_station(me: Dictionary, station: float, half: float) -> bool:
	return not me.is_empty() and not is_nan(station) and float(me.v) <= 0.05 and absf(float(me.s) + half - station) <= STATION_NEAR

static func _where_text(me: Dictionary, station: float, half: float) -> String:
	if me.is_empty():
		return "gone"
	var text := "%s m, %s m/s" % [snappedf(float(me.s), 0.1), snappedf(float(me.v), 0.1)]
	if not is_nan(station):
		text += ", its front %s m short of its station" % snappedf(station - float(me.s) - half, 0.1)
	return text
