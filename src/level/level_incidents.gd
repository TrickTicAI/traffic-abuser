## Incidents in the traffic plan: what stops, sheds and rams. LevelSim calls
## in here once per vehicle and step, so the map, the validator, the bot and
## the running game all read the same incident from the plan's vehicles.
##
## - A **parked** flow (`.parked()`) stands where it is described until an
##   event releases it. The drivers behind a parked vehicle stop behind it.
## - A **traffic_stop** hazard is a place the traffic in its lanes stops at:
##   each driver brakes at the hazard's `brake` to stand `gap` metres short of
##   it, and the one behind stops behind where the one ahead will stand. That
##   is the brake wave: it rolls back down the lane by itself, and nobody runs
##   into anybody. A stopping vehicle carries `queued` (the hazard's id).
## - A **load_spill** hazard, fired by an event, picks the nearest loaded
##   flatbed in its lanes ahead of the runner. The truck carries `shed_t` (the
##   plan time its load goes) through the warning; then its kind becomes the
##   empty one and the stretch its load slides over is a spill zone in that
##   lane. The drivers behind move to the hazard's `swerve_to` lane when that
##   lane has room (`swerved`), pass the load and come back (`back`); with no
##   lane to go to, or no room in it, they stop short of the load and stay
##   there (`queued`, and `stuck` once they stand).
## - A **runaway** hazard names a flow whose front vehicle does not brake. It
##   keeps far enough behind the vehicle ahead to give its whole warning; when
##   that vehicle stops in a queue, it sounds its horn for the warning time
##   (`blind`) and rams it: the last `reach` queued vehicles and the runaway
##   are wrecks (`doom_t` on each through the warning, so the game shows which
##   roofs are about to be hit).
##
## What the plan logs: `queue` (the first vehicle to stop for a hazard),
## `warn` and `spill` (a load), `no_spill` (a load_spill found no truck),
## `swerve` and `back`, `horn` and `shunt` (a runaway), `release` (a parked flow).
class_name LevelIncidents
extends RefCounted

## What a driver brakes at for a queue with no traffic_stop of its own (a parked vehicle, a spilled load).
const QUEUE_BRAKE := 7.0
## A stop line is not looked for further off than this.
const STOP_RANGE := 220.0
## A vehicle that has passed a stop line by this much is beyond it.
const STOP_PASSED := 4.0
## How far ahead a driver looks for the vehicle in its lane.
const AHEAD_RANGE := 220.0
## Sideways speed of a swerve around a spilled load.
const SWERVE_RATE := 2.4
## Seconds before a spilled load a driver starts looking for room in the other lane,
## and the least it needs to get out of its lane.
const SWERVE_LOOK := 4.0
const SWERVE_LEAST := 1.2
## Metres a swerving vehicle keeps to its new neighbours beyond their keeping distance.
const ROOM_MARGIN := 1.5
## A vehicle that swerved is back in its lane once its rear is this far past the load.
const BACK_AFTER := 6.0
## ... or after this many seconds, when the truck it swerved for never shed its load.
const BACK_LATEST := 14.0

## A driver with no way round stops this far short of a spilled load.
const STOP_SHORT := 3.0
## A shed load's stretch of lane begins this far behind where the truck's rear was.
const ZONE_BEFORE := 2.0
## The runaway keeps this many seconds more than its warning behind the vehicle ahead.
const HORN_LEAD := 1.0
## The plan wrecks a runaway and what it hits this long after the impact it
## worked out, if no impact has happened (in the game the bodies decide).
const RAM_GRACE := 0.4
## The hazard lights of the vehicles about to be hit run this much past that, so the impact is what wrecks them.
const DOOM_AFTER := 0.25
## A driver's speed follows what it wants with this lag (LevelSim and Vehicle: three times the difference a second).
const DRIVER_GAIN := 3.0
## Touching: the runaway's front is this close to the queue's last vehicle.
const CONTACT := 0.6

## The hazards of a plan that this file acts on, sorted once per simulation,
## and what it works out once per step (the trucks about to shed).
static func kit(sim: LevelSim) -> Dictionary:
	if not sim.incidents.is_empty():
		return sim.incidents
	var k := {"stops": [], "spills": [], "runaways": [], "runaway_of": {}, "step_t": -INF, "shedders": []}
	for h: Dictionary in sim.plan.hazards:
		match String(h.type):
			"traffic_stop":
				k.stops.append(h)
			"load_spill":
				k.spills.append(h)
			"runaway":
				k.runaways.append(h)
				k.runaway_of["%s#0" % String(setting(h, "flow"))] = h
	sim.incidents = k
	return k

## A hazard's setting: the level's value, else the catalog's default.
static func setting(h: Dictionary, name: String) -> Variant:
	var params: Dictionary = h.get("params", {})
	if params.has(name):
		return params[name]
	return (LevelCatalog.HAZARDS[String(h.type)].params as Dictionary).get(name, 0.0)

## Once per step, before the first vehicle is driven.
static func _begin_step(sim: LevelSim, k: Dictionary) -> void:
	k.step_t = sim.time
	var shedders: Array = []
	if not (k.spills as Array).is_empty():
		for v: Dictionary in sim.vehicles:
			if v.has("shed_t"):
				shedders.append(v)
	k.shedders = shedders
	# A runaway the game's physics wrecked before the plan's own impact: that was the impact.
	for h: Dictionary in k.runaways:
		var st: Dictionary = sim._hazard[String(h.id)]
		if st.has("impact_t") and not st.has("hit_t"):
			var v := sim.find(String(st.vehicle))
			if not v.is_empty() and bool(v.wreck):
				_impact(sim, h, st, v, {})

## One vehicle, one step: called after its flow has said what it wants
## (cruise, lane), before the vehicle ahead sets its pace.
static func drive(sim: LevelSim, i: int) -> void:
	var v: Dictionary = sim.vehicles[i]
	var k := kit(sim)
	if float(k.step_t) != sim.time:
		_begin_step(sim, k)
	if v.has("parked"):
		v.cruise = 0.0
		return
	if v.has("shed_t") and sim.time >= float(v.shed_t):
		_shed(sim, v)
	v.erase("queued")
	v.erase("stop_line")
	if bool(v.off):
		return
	var lane := sim.plan.def.lane_at(float(v.side))
	var front := float(v.s) + float(v.half)
	if not (k.spills as Array).is_empty():
		_around_spills(sim, k, v, lane, front)
	if (k.runaway_of as Dictionary).has(String(v.id)):
		_runaway(sim, i, v, k.runaway_of[String(v.id)])
	if v.has("blind"):
		return
	var brake := QUEUE_BRAKE
	for h: Dictionary in k.stops:
		if not LevelSim._covers(h, lane):
			continue
		var line := float(h.at) - float(setting(h, "gap"))
		var room := line - front
		if room < -STOP_PASSED or room > STOP_RANGE or sim.hazard_state(h) != "active":
			continue
		brake = float(setting(h, "brake"))
		var allowed := stop_speed(room, brake)
		if allowed < float(v.cruise):
			v.cruise = allowed
			v.stop_line = line
			_queued(sim, v, String(h.id), brake)
	# Between two lanes (round a load, or back): the vehicle ahead in the lane it is
	# moving into sets its pace as well, before the two are level.
	var into := sim.plan.lane_offset(float(v.lane))
	if not v.has("side_target") and absf(float(v.side) - into) > 0.4:
		var n := ahead_of(sim, i, into)
		if not n.is_empty():
			var gap := float(n.s) - float(n.half) - front
			v.cruise = minf(float(v.cruise), maxf(maxf(float(n.v), 0.0) + (gap - float(v.keep) - 1.0) * 0.8, 0.0))
			if n.has("queued") or n.has("parked"):
				var a2 := float(n.get("queue_brake", brake))
				var room2 := gap - float(v.keep) + float(n.v) * float(n.v) / (2.0 * LevelSim.BRAKE)
				if stop_speed(room2, a2) < float(v.cruise):
					v.cruise = stop_speed(room2, a2)
					_queued(sim, v, String(n.get("queued", "parked")), a2)
	# Behind a queued or parked vehicle: stop behind where it will stand.
	var o := ahead_of(sim, i)
	if not o.is_empty() and (o.has("queued") or o.has("parked")):
		var a := float(o.get("queue_brake", brake))
		# (The one ahead may stop as hard as a driver can: count only that much of its way.)
		var room := float(o.s) - float(o.half) - front - float(v.keep) + float(o.v) * float(o.v) / (2.0 * LevelSim.BRAKE)
		var allowed := stop_speed(room, a)
		if allowed < float(v.cruise):
			v.cruise = allowed
			_queued(sim, v, String(o.get("queued", "parked")), a)

## The speed to want with `room` metres left to stand in, braking at `a`:
## under the speed that just stops there by what the driver's lag adds, so the
## vehicle itself is on that curve and not past it.
static func stop_speed(room: float, a: float) -> float:
	return maxf(sqrt(2.0 * a * maxf(room, 0.0)) - a / DRIVER_GAIN, 0.0)

## The nearest vehicle ahead of vehicle `i` on the same piece of road and in
## its lane (or `side` metres right of the driving line), within AHEAD_RANGE
## ({} when there is none). Vehicles are in order from the front of the road
## to the back.
static func ahead_of(sim: LevelSim, i: int, side := NAN) -> Dictionary:
	var v: Dictionary = sim.vehicles[i]
	var where := sim._where(v)
	var at := float(v.side) if is_nan(side) else side
	for j in range(i - 1, -1, -1):
		var o: Dictionary = sim.vehicles[j]
		if float(o.s) - float(v.s) > AHEAD_RANGE:
			break
		if sim._where(o) == where and absf(float(o.side) - at) < LevelSim.LANE_TOLERANCE:
			return o
	return {}

static func _queued(sim: LevelSim, v: Dictionary, why: String, brake: float) -> void:
	v.queued = why
	v.queue_brake = brake
	var st: Dictionary = sim._hazard.get(why, {})
	if not st.is_empty() and not st.has("queue_t"):
		st.queue_t = sim.time
		sim.log.append({"t": sim.time, "what": "queue", "id": v.id, "why": "the first to stop for %s" % why})

# ---- parked flows -------------------------------------------------------------------

## An event's release: the flow's parked vehicles drive.
static func release(sim: LevelSim, flow_id: String) -> void:
	var any := false
	for v: Dictionary in sim.vehicles:
		if String(v.flow) == flow_id and v.has("parked"):
			v.erase("parked")
			any = true
	if any:
		sim.log.append({"t": sim.time, "what": "release", "id": flow_id, "why": "set driving by an event"})

# ---- a truck sheds its load -----------------------------------------------------------

## An event fired a hazard: a load_spill picks its truck.
static func fired(sim: LevelSim, h: Dictionary) -> void:
	if String(h.type) != "load_spill":
		return
	var lo := sim.player_s + float(setting(h, "ahead"))
	var hi := sim.player_s + float(setting(h, "within"))
	var pick := {}
	for v: Dictionary in sim.vehicles:
		if bool(v.wreck) or bool(v.off) or v.has("shed_t") or v.has("doom_t") or v.has("parked") or v.has(LevelCrossing.KEY):
			continue
		var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
		if not bool(spec.get("cargo", false)) or not spec.has("empty"):
			continue
		if not LevelSim._covers(h, sim.plan.def.lane_at(float(v.side))):
			continue
		var rear := float(v.s) - float(v.half)
		if rear < lo or rear > hi:
			continue
		if pick.is_empty() or float(v.s) < float(pick.s):
			pick = v
	if pick.is_empty():
		sim.log.append({"t": sim.time, "what": "no_spill", "id": String(h.id),
			"why": "no loaded truck %.0f to %.0f m ahead of the runner in its lanes" % [float(setting(h, "ahead")), float(setting(h, "within"))]})
		return
	pick.shed_t = sim.time + float(h.warn)
	pick.shed_by = String(h.id)
	(sim._hazard[String(h.id)] as Dictionary).truck = String(pick.id)
	sim.log.append({"t": sim.time, "what": "warn", "id": pick.id, "why": "sheds its load (%s)" % h.id, "until": float(pick.shed_t)})

## The load goes: the truck is the empty kind from now on, and the stretch
## its load slides over is a spill zone in its lane.
static func _shed(sim: LevelSim, v: Dictionary) -> void:
	var hazard_id := String(v.get("shed_by", ""))
	var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
	v.erase("shed_t")
	if not spec.has("empty") or bool(v.off) or bool(v.wreck):
		return
	v.kind = String(spec.empty)
	v.shed = hazard_id
	var st: Dictionary = sim._hazard.get(hazard_id, {})
	var h := {}
	for ph: Dictionary in sim.plan.hazards:
		if String(ph.id) == hazard_id:
			h = ph
	if st.is_empty() or h.is_empty():
		return
	var rear := float(v.s) - float(v.half)
	if not st.has("zones"):
		st.zones = []
	st.zones.append({"from": rear - ZONE_BEFORE, "to": rear + float(setting(h, "length")), "lane": sim.plan.def.lane_at(float(v.side)),
		"t": sim.time, "truck": String(v.id), "v": float(v.v)})
	sim.log.append({"t": sim.time, "what": "spill", "id": v.id, "why": "its load lies in the lane from %.0f m (%s)" % [rear, hazard_id]})

## The spill zones of the plan so far: {hazard, from, to, lane, t, truck, v}
## (`t` and `v`: the plan time the load went and the truck's speed then).
static func zones(sim: LevelSim) -> Array:
	var out: Array = []
	for h: Dictionary in kit(sim).spills:
		for z: Dictionary in (sim._hazard.get(String(h.id), {}) as Dictionary).get("zones", []):
			var zone := z.duplicate()
			zone.hazard = String(h.id)
			out.append(zone)
	return out

## A driver and the loads in its lane: around them when the hazard names a
## lane with room, else slower behind the flashing truck and to a stop short
## of the load.
static func _around_spills(sim: LevelSim, k: Dictionary, v: Dictionary, lane: int, front: float) -> void:
	var rear := float(v.s) - float(v.half)
	if v.has("swerved"):
		var sw: Dictionary = v.swerved
		if not sw.has("past"):
			for z: Dictionary in (sim._hazard.get(String(sw.hazard), {}) as Dictionary).get("zones", []):
				if String(z.truck) == String(sw.truck):
					sw.past = float(z.to) + BACK_AFTER
			if not sw.has("past") and sim.time > float(sw.t) + BACK_LATEST:
				sw.past = -INF
		if sw.has("past") and int(sw.back) != 0 and rear > float(sw.past) and has_room(sim, v, int(sw.from)):
			v.home = int(sw.from)
			v.lane = int(sw.from)
			v.erase("swerved")
			sim.log.append({"t": sim.time, "what": "back", "id": v.id, "why": "past the load of %s" % sw.hazard})
		return
	for h: Dictionary in k.spills:
		var to_lane := int(setting(h, "swerve_to"))
		# The truck flashing before it sheds: move over now, or drop back.
		for t: Dictionary in k.shedders:
			# (A truck that shed earlier in this step is a zone now.)
			if not t.has("shed_t") or String(t.shed_by) != String(h.id) or String(t.id) == String(v.id):
				continue
			var gap := float(t.s) - float(t.half) - front
			if gap < 0.0 or gap > LevelSim.CAUTION_RANGE or absf(float(t.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE \
					or sim._where(t) != sim._where(v):
				continue
			if _swerve(sim, v, h, to_lane, lane, String(t.id), NAN):
				return
			# No way round: stop short of where the load will lie when it goes.
			var line := float(t.s) - float(t.half) + float(t.v) * maxf(float(t.shed_t) - sim.time, 0.0) - ZONE_BEFORE - STOP_SHORT
			var slow := stop_speed(line - front, QUEUE_BRAKE)
			if slow < float(v.cruise):
				v.cruise = slow
				v.stop_line = line
				_queued(sim, v, String(h.id), QUEUE_BRAKE)
		for z: Dictionary in (sim._hazard[String(h.id)] as Dictionary).get("zones", []):
			if int(z.lane) != lane or rear > float(z.to):
				continue
			var dist := float(z.from) - front
			if dist > maxf(float(v.v), 5.0) * SWERVE_LOOK + 20.0:
				continue
			if dist >= float(v.v) * SWERVE_LEAST and _swerve(sim, v, h, to_lane, lane, String(z.truck), float(z.to) + BACK_AFTER):
				return
			# No way round: stop short of the load and stay.
			var room := dist - STOP_SHORT
			if room < -STOP_PASSED:
				continue          # already in it: it drives through
			var allowed := stop_speed(room, QUEUE_BRAKE)
			if allowed < float(v.cruise):
				v.cruise = allowed
				v.stop_line = float(z.from) - STOP_SHORT
				_queued(sim, v, String(h.id), QUEUE_BRAKE)
				if float(v.v) < 0.5:
					v.stuck = true

static func _swerve(sim: LevelSim, v: Dictionary, h: Dictionary, to_lane: int, lane: int, truck: String, past: float) -> bool:
	if to_lane == 0 or to_lane == lane or v.has("stuck") or v.has("up") or not has_room(sim, v, to_lane):
		return false
	v.swerved = {"hazard": String(h.id), "truck": truck, "from": int(v.home), "back": int(setting(h, "back")), "t": sim.time}
	if not is_nan(past):
		v.swerved.past = past
	v.home = to_lane
	v.lane = to_lane
	v.side_rate = SWERVE_RATE
	sim.log.append({"t": sim.time, "what": "swerve", "id": v.id, "why": "moves to lane %d around the load of %s" % [to_lane, h.id]})
	return true

## Is there room for `v` in `to_lane` right now: nobody alongside, and enough
## distance to the vehicles ahead and behind there for the seconds the move takes?
static func has_room(sim: LevelSim, v: Dictionary, to_lane: int) -> bool:
	var side := sim.plan.lane_offset(float(to_lane))
	var where := sim._where(v)
	for o: Dictionary in sim.vehicles:
		if String(o.id) == String(v.id) or sim._where(o) != where:
			continue
		if absf(float(o.side) - side) >= LevelSim.LANE_TOLERANCE and int(o.lane) != to_lane:
			continue
		var rel := float(o.s) - float(v.s)
		if absf(rel) > 90.0:
			continue
		var gap := absf(rel) - float(o.half) - float(v.half)
		var closing := float(v.v) - float(o.v) if rel >= 0.0 else float(o.v) - float(v.v)
		var keep := float(v.keep) if rel >= 0.0 else float(o.keep)
		if gap < keep + maxf(closing, 0.0) * 3.0 + ROOM_MARGIN:
			return false
	return true

# ---- the runaway ------------------------------------------------------------------------

static func _runaway(sim: LevelSim, i: int, v: Dictionary, h: Dictionary) -> void:
	var st: Dictionary = sim._hazard[String(h.id)]
	if st.has("hit_t"):
		return
	var o := ahead_of(sim, i)
	var gap := float(o.s) - float(o.half) - float(v.s) - float(v.half) if not o.is_empty() else INF
	if v.has("blind"):
		v.cruise = float(v.base_speed)
		if gap <= CONTACT or sim.time >= float(st.impact_t) + RAM_GRACE:
			_impact(sim, h, st, v, o)
		return
	if not bool(st.on) or o.is_empty():
		return
	var warn := float(h.warn)
	if not o.has("queued"):
		# Far enough back that the horn can give its whole warning when the queue forms.
		v.cruise = minf(float(v.cruise), maxf(float(o.v) + (gap - float(v.base_speed) * (warn + HORN_LEAD)) * 0.5, 0.0))
		return
	var a := float(o.get("queue_brake", QUEUE_BRAKE))
	var est := (gap + float(o.v) * float(o.v) / (2.0 * a)) / maxf(float(v.v), 1.0)
	if est > warn:
		st.watching = true
		return
	if est < warn - 0.3 and not st.has("watching"):
		st.hit_t = -1.0        # the queue formed too close for a fair warning: it brakes like anyone
		return
	# The horn: it will not brake. The last `reach` queued vehicles ahead are what it hits.
	v.blind = true
	st.fires.append(sim.hazard_time())
	st.impact_t = sim.time + est
	st.vehicle = String(v.id)
	var hit: Array = []
	var where := sim._where(v)
	for j in range(i - 1, -1, -1):
		var q: Dictionary = sim.vehicles[j]
		if hit.size() >= int(setting(h, "reach")) or float(q.s) - float(v.s) > AHEAD_RANGE:
			break
		if sim._where(q) != where or absf(float(q.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE:
			continue
		if not q.has("queued") or bool(q.wreck):
			break
		hit.append(String(q.id))
		sim._doom(q, est + RAM_GRACE + DOOM_AFTER, "shunted by %s" % v.id)
	st.hit = hit
	sim._doom(v, est + RAM_GRACE + DOOM_AFTER, "ran into the queue")
	sim.log.append({"t": sim.time, "what": "horn", "id": v.id, "why": "%s: does not brake, rams %s in %.1f s" % [h.id, o.id, est], "until": sim.time + est})

static func _impact(sim: LevelSim, h: Dictionary, st: Dictionary, v: Dictionary, o: Dictionary) -> void:
	st.hit_t = sim.time
	if not v.has("held") and not o.is_empty():
		v.s = minf(float(v.s), float(o.s) - float(o.half) - float(v.half))
		v.v = 0.0
	v.queued = String(h.id)         # the drivers behind stop behind the wreck
	v.queue_brake = QUEUE_BRAKE
	sim._wreck(v, "ran into the queue")
	for id: String in st.get("hit", []):
		var q := sim.find(id)
		if not q.is_empty():
			sim._wreck(q, "shunted by %s" % v.id)
	sim.log.append({"t": sim.time, "what": "shunt", "id": v.id, "why": "%s: hits %s" % [h.id, ", ".join(PackedStringArray(st.get("hit", [])))]})
