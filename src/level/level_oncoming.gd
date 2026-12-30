## Oncoming traffic, and the crashes it causes: the plan side.
##
## A flow written with a negative speed drives the other way down its lane:
## an oncoming flow. Its vehicles are in the plan's list like every other
## (marked `on`), with a negative `v`; their front bumper is their low end,
## vehicle 0 is the one furthest down the road, and they come in at the far
## end of the simulated stretch and leave at the near end. They keep their
## distance to each other the way all drivers do, and they are a road piece
## of their own ("on"): your traffic and theirs only meet where this file
## says so.
##
## Three hazard types use them (LevelCatalog.HAZARDS):
##   head_on     fired by an event: the nearest oncoming vehicle that is still
##               `warn` seconds short of the crossover at `at` sounds its horn
##               for exactly `warn` seconds before it gets there,
##               misses the cone line there, moves into lane `to_lane` over
##               `jink` seconds and runs the wrong way down it until it hits
##               the first vehicle it meets. Your traffic in that lane that
##               can still stop does, `stop` metres before the crossover, and
##               stays stopped (the ruling: a crash's followers stay stopped).
##   wreck_pile  `count` still wrecks in its lane from the start, the last
##               one's front at `at`; traffic stops behind them and stays.
##   broadside   fired by an event: an oncoming vehicle of its own comes down
##               lane `lane`, horn sounding for `warn` seconds, turns at
##               `from` and slides on an authored path to a stop across the
##               whole road with its near face at `at`, within `slide`
##               seconds. Then it is a fixed place to stand, one slab per
##               lane (fixtures, see LevelFixture). Traffic in the hazard's
##               lanes stops `gap` metres short of it from the horn on, and
##               so do the oncoming drivers behind the truck, on its far
##               side. Oncoming vehicles the slide would catch up with give
##               way at the horn (the slide starts faster than they drive).
##
## Stopping is LevelQueue's: a vehicle held at a line is driven by
## LevelQueue.drive with that line and no signal, so it brakes to a stand
## with its bumper there, the next one `gap` behind it, and never moves again.
##
## Also here, because they are about crossing oncoming lanes and still
## things: whether a jump across a lane is hit by what comes down it
## (flight_hit), and the leap through the finish from something standing
## still (leap).
class_name LevelOncoming
extends RefCounted

const TYPES := ["head_on", "wreck_pile", "broadside"]
## Kinds of the wrecks of a pile, front one first, repeating.
const PILE_KINDS := ["van", "sweeper", "van"]
const PILE_GAP := 1.0
const STOP_GAP := 3.0
const STOP_BRAKE := 7.0
## A driver who cannot stop this far short of a line drives through.
const STOP_MARGIN := 2.0
## The slabs a broadside leaves, by lane: the carrier lies across the road
## with its cab over the right shoulder, so its upper deck is over every lane
## but the leftmost, where its ramp is.
const SLAB_DECK := "broadside_deck"
const SLAB_TAIL := "broadside_tail"
const SLAB_DEPTH := 2.6

static func is_flow(f: Dictionary) -> bool:
	return float(f.get("speed", 0.0)) < 0.0

# ---- flows ------------------------------------------------------------------------

## Where the middle of vehicle k of an oncoming flow is at plan time t: its
## front (the low end) at `front`, the rest behind it up the road.
static func nominal_s(plan: LevelPlan, flow: Dictionary, k: int, t: float, anchor: float, base: float) -> float:
	var lay := plan.layout(flow)
	var n := int(lay.n)
	var r := posmod(k, n)
	var q := (k - r) / n
	var front := base + float(flow.front) + (float(q) * float(lay.period) + float(lay.prefix[r])) \
		+ plan.jitter(String(flow.id), k, "s") * float(flow.jitter.gap)
	return front + float(lay.lengths[r]) * 0.5 + plan.nominal_speed(flow, k) * (t - anchor)

## Start an oncoming flow: the vehicles already on the simulated stretch.
static func start_flow(sim: LevelSim, f: Dictionary, anchor: float) -> void:
	var plan := sim.plan
	var count := int(f.count)
	var base := sim.player_s if bool(f.relative) else 0.0
	var st := {"flow": f, "anchor": anchor, "base": base, "next_k": 0, "count": count}
	sim._flow[String(f.id)] = st
	var k0 := 0
	var k1 := count - 1
	if count == 0:
		var lay := plan.layout(f)
		var pitch := float(lay.period) / float(lay.n)
		var head := base + float(f.front) + float(f.speed) * (sim.time - anchor)
		k0 = floori((plan.lo - head) / pitch) - int(lay.n) - 2
		k1 = k0 + ceili((plan.hi - plan.lo) / pitch) + 2 * int(lay.n) + 6
	var next := k0
	for k in range(k0, k1 + 1):
		var s := nominal_s(plan, f, k, sim.time, anchor, base)
		next = k
		if s > plan.hi:
			break               # not on the stretch yet: it comes in later (enter)
		next = k + 1
		if s >= plan.lo:
			sim.vehicles.append(sim._make(f, k, s))
	st.next_k = next

## Vehicles of a running oncoming flow that have reached the far end of the stretch.
static func enter(sim: LevelSim, st: Dictionary) -> void:
	var plan := sim.plan
	var f: Dictionary = st.flow
	while int(st.count) == 0 or int(st.next_k) < int(st.count):
		var k := int(st.next_k)
		var s := nominal_s(plan, f, k, sim.time, float(st.anchor), float(st.base))
		if s > plan.hi:
			break
		st.next_k = k + 1
		if s < plan.lo:
			continue
		var v := sim._make(f, k, s)
		var blocked := false
		for o: Dictionary in sim.vehicles:
			if not o.has("on") or absf(float(o.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE:
				continue
			var room := s - float(v.half) - float(o.s) - float(o.half)
			if room > -2.0 * (float(o.half) + float(v.half)) and room < (40.0 if absf(float(o.v)) < absf(float(v.v)) - 2.0 else 1.0):
				blocked = true      # a queue has backed up to where it would come in
				break
		if not blocked:
			sim.vehicles.append(v)

# ---- one step of the hazards ----------------------------------------------------------

## The level start: a pile's wrecks are on the road from the first moment.
static func reset(sim: LevelSim) -> void:
	for h: Dictionary in sim.plan.hazards:
		if String(h.type) != "wreck_pile":
			continue
		var lane := int(h.lanes[0])
		var front := float(h.at)
		for n in int(_param(h, "count")):
			var kind: String = PILE_KINDS[n % PILE_KINDS.size()]
			var half := float(LevelCatalog.VEHICLES[kind].length) * 0.5
			sim.vehicles.append({"id": "%s#%d" % [h.id, n], "flow": String(h.id), "k": n, "kind": kind, "s": front - half,
				"side": sim.plan.lane_offset(float(lane)), "lane": lane, "home": lane, "v": 0.0, "base_speed": 0.0, "cruise": 0.0,
				"half": half, "wreck": true, "wreck_t": 0.0, "why": "pile", "keep": STOP_GAP, "off": false, "still": true})
			front -= 2.0 * half + PILE_GAP

## Once a plan step, before the vehicles move: fired hazards pick their
## vehicle, and the lines your traffic stops at are worked out.
static func step(sim: LevelSim) -> void:
	for h: Dictionary in sim.plan.hazards:
		var st: Dictionary = sim._hazard[String(h.id)]
		if (st.fires as Array).is_empty() or st.has("x"):
			continue
		match String(h.type):
			"head_on":
				_fire_head_on(sim, h, st)      # tried again every step until a vehicle is coming
			"broadside":
				_fire_broadside(sim, h, st)

static func _param(h: Dictionary, name: String) -> Variant:
	return h.params.get(name, LevelCatalog.HAZARDS[String(h.type)].params.get(name))

static func _fire_head_on(sim: LevelSim, h: Dictionary, st: Dictionary) -> void:
	var at := float(h.at)
	var lane := int(h.lanes[0])
	var side := sim.plan.lane_offset(float(lane))
	var pick := {}
	for v: Dictionary in sim.vehicles:
		if not v.has("on") or bool(v.wreck) or v.has("cross") or v.has("slide") or absf(float(v.side) - side) >= LevelSim.LANE_TOLERANCE:
			continue
		# Still `warn` seconds short of the crossover, the nearest such.
		if float(v.s) - float(v.half) - at < absf(float(v.v)) * float(h.warn):
			continue
		if pick.is_empty() or float(v.s) < float(pick.s):
			pick = v
	if pick.is_empty():
		return
	var to := int(_param(h, "to_lane"))
	pick.cross = {"hazard": String(h.id), "at": at, "to": to,
		"rate": LevelCatalog.LANE_WIDTH * absf(float(to - lane)) / maxf(float(_param(h, "jink")), 0.1)}
	# The horn and the flashing lights start exactly `warn` before it leaves its
	# lane, and that is when your drivers react.
	var until := sim.time + (float(pick.s) - float(pick.half) - at) / maxf(absf(float(pick.v)), 0.1)
	pick.horn_from = until - float(h.warn)
	pick.horn_until = until
	st.x = String(pick.id)
	st.horn_t = until - float(h.warn)
	st.until = until
	st.line = at - float(_param(h, "stop"))
	sim.log.append({"t": sim.time, "what": "horn", "id": pick.id, "why": String(h.id), "from": pick.horn_from, "until": until})

static func _fire_broadside(sim: LevelSim, h: Dictionary, st: Dictionary) -> void:
	var plan := sim.plan
	var kind := String(_param(h, "kind"))
	var lane := int(_param(h, "lane"))
	var speed := float(_param(h, "approach"))
	var half := float(LevelCatalog.VEHICLES[kind].length) * 0.5
	var side := plan.lane_offset(float(lane))
	var s := float(_param(h, "from")) + speed * float(h.warn) + half
	# Its own vehicle, where the horn's time puts it; an oncoming one in its place gives way,
	# and so does one ahead of it that its slide would catch up with.
	var gain := slide_gain(float(_param(h, "from")) + half - (float(h.at) + SLAB_DEPTH * 0.5), float(_param(h, "slide")), speed)
	var kept: Array = []
	for o: Dictionary in sim.vehicles:
		var apart := float(o.s) - s
		if o.has("on") and absf(float(o.side) - side) < LevelSim.LANE_TOLERANCE and apart < float(o.half) + half + 8.0 \
				and apart > -(float(o.half) + half + 8.0 + gain):
			sim.log.append({"t": sim.time, "what": "cleared", "id": o.id, "why": "in the way of %s" % h.id})
		else:
			kept.append(o)
	sim.vehicles = kept
	var id := "%s#0" % h.id
	var v := {"id": id, "flow": String(h.id), "k": 0, "kind": kind, "s": s, "side": side, "lane": lane, "home": lane,
		"v": -speed, "base_speed": -speed, "cruise": -speed, "half": half, "wreck": false, "wreck_t": -1.0, "why": "",
		"keep": LevelSim.KEEP_GAP, "off": false, "on": true,
		"slide": {"hazard": String(h.id), "from": float(_param(h, "from")), "to": float(h.at) + SLAB_DEPTH * 0.5, "time": float(_param(h, "slide"))}}
	v.horn_from = sim.time
	v.horn_until = sim.time + float(h.warn)
	sim.vehicles.append(v)
	st.x = id
	st.horn_t = sim.time
	sim.log.append({"t": sim.time, "what": "horn", "id": id, "why": String(h.id), "from": sim.time, "until": v.horn_until})

# ---- lines your traffic stops at -----------------------------------------------------------

## The stop lines in force: [{hazard, lane, at, always}]. `always`: the thing
## has been there from the start, so every driver has seen it in time.
static func lines(sim: LevelSim) -> Array:
	var out: Array = []
	for h: Dictionary in sim.plan.hazards:
		var st: Dictionary = sim._hazard[String(h.id)]
		match String(h.type):
			"wreck_pile":
				var back := float(h.at)
				for n in int(_param(h, "count")):
					back -= float(LevelCatalog.VEHICLES[PILE_KINDS[n % PILE_KINDS.size()]].length) + (PILE_GAP if n > 0 else 0.0)
				out.append({"hazard": String(h.id), "lane": int(h.lanes[0]), "at": back - STOP_GAP, "always": true})
			"head_on":
				# `clear_by`: a driver whose tail is past `clear_at` by then is through before the truck swings in.
				if st.has("line") and sim.time >= float(st.horn_t) - 0.001:
					out.append({"hazard": String(h.id), "lane": int(_param(h, "to_lane")), "at": float(st.line), "always": false,
						"clear_by": float(st.until), "clear_at": float(h.at) + 2.0})
			"broadside":
				if st.has("x"):
					for l: Variant in h.lanes:
						out.append({"hazard": String(h.id), "lane": int(l), "at": float(h.at) - STOP_GAP, "always": false})
	return out

## The speed the driver of vehicle `i` (one of yours) holds for the stop
## lines in its lane, given the cruise speed it would otherwise hold. A
## driver who cannot stop in time when a line appears drives through.
static func cap(sim: LevelSim, i: int, cruise: float) -> float:
	var v: Dictionary = sim.vehicles[i]
	var list := lines(sim)
	if list.is_empty() or v.has("up") or bool(v.off):
		return cruise
	var front := float(v.s) + float(v.half)
	var lane := sim.plan.def.lane_at(float(v.side))
	var best := {}
	for ln: Dictionary in list:
		if int(ln.lane) != lane or front > float(ln.at) + LevelQueue.THROUGH:
			continue
		if not v.has("held_by"):
			v.held_by = {}
		if not (v.held_by as Dictionary).has(ln.hazard):
			var need := pow(maxf(float(v.v), 0.0), 2.0) / (2.0 * STOP_BRAKE) + STOP_MARGIN
			var through: bool = ln.has("clear_by") and float(v.s) - float(v.half) + float(v.v) * (float(ln.clear_by) - sim.time) >= float(ln.clear_at)
			v.held_by[ln.hazard] = bool(ln.always) or (front + need <= float(ln.at) and not through)
		if bool(v.held_by[ln.hazard]) and (best.is_empty() or float(ln.at) < float(best.at)):
			best = ln
	if best.is_empty():
		return cruise
	if not v.has("stops_for"):
		v.stops_for = String(best.hazard)
		sim.log.append({"t": sim.time, "what": "stops", "id": v.id, "why": "for %s" % best.hazard})
	return LevelQueue.drive(sim, i, {"at": float(best.at), "gap": STOP_GAP, "brake": STOP_BRAKE, "to_speed": cruise}, cruise)

# ---- the oncoming drivers ------------------------------------------------------------------

## One step of oncoming vehicle number `i` of the simulation's list (sorted
## front to back along the road, so what is ahead of it comes later).
static func drive(sim: LevelSim, i: int, dt: float) -> void:
	var v: Dictionary = sim.vehicles[i]
	var plan := sim.plan
	if v.has("slide") and _slide(sim, v, dt):
		return
	var cruise := absf(float(v.base_speed))
	var front := float(v.s) - float(v.half)
	if v.has("cross"):
		var c: Dictionary = v.cross
		if not v.has("crossed") and front <= float(c.at):
			v.crossed = true
			v.lane = int(c.to)
			sim.log.append({"t": sim.time, "what": "jink", "id": v.id, "why": String(c.hazard)})
		if v.has("crossed") and _head_on(sim, v):
			return
	# The nearest thing ahead of it (down the road) in its lane sets the pace.
	var desired := cruise
	var rest := _rest_line(sim, v)      # a truck ahead that is about to lie across the road
	if rest > -INF:
		desired = minf(desired, _stop_speed(front - rest))
	for j in range(i + 1, sim.vehicles.size()):
		var o: Dictionary = sim.vehicles[j]
		if float(v.s) - float(o.s) > 120.0:
			break
		if not (o.has("on") or o.has("fixture")) or bool(o.off) or absf(float(o.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE:
			continue
		var gap := front - float(o.s) - float(o.half)
		if gap < -1.0 and not o.has("fixture") and not v.has("held"):
			sim.log.append({"t": sim.time, "what": "pileup" if bool(o.wreck) else "overlap", "id": v.id, "why": "runs into %s" % o.id})
			sim._wreck(v, "ran into %s" % o.id)
			sim._wreck(o, "hit by %s" % v.id)
			v.v = 0.0
			return
		var lead := 0.0 if bool(o.wreck) or o.has("fixture") else maxf(-float(o.v), 0.0)
		var safe := (STOP_GAP if lead < 0.5 else float(v.keep)) + absf(float(v.v)) * LevelSim.HEADWAY
		desired = minf(desired, lead + (gap - safe) * 0.8)
		# And never faster than it can still brake from: closing at 0.8 per second of
		# room is too late from a fast lane (the room to stop in grows with the square
		# of the speed, so it is not the same at every traffic scale).
		desired = minf(desired, sqrt(lead * lead + 2.0 * STOP_BRAKE * maxf(gap - safe, 0.0)))
		break
	desired = maxf(desired, 0.0)
	v.cruise = -desired
	if v.has("held"):
		return                  # a physical vehicle in the game: its place and speed come from there
	var speed := maxf(-float(v.v), 0.0)
	speed = maxf(speed + clampf((desired - speed) * 3.0, -LevelSim.BRAKE, LevelSim.ACCEL) * dt, 0.0)
	v.v = -speed
	v.s = float(v.s) - speed * dt
	var rate := float(v.cross.rate) if v.has("crossed") else LevelSim.LANE_CHANGE_SPEED
	v.side = move_toward(float(v.side), plan.lane_offset(float(v.lane)), rate * dt)

## The speed an oncoming driver holds `room` metres before a line it stops at:
## what it can still brake from at STOP_BRAKE, and gently for the last metres.
static func _stop_speed(room: float) -> float:
	return maxf(minf(room * 0.8, sqrt(2.0 * STOP_BRAKE * maxf(room, 0.0))), 0.0)

## Where the front of oncoming vehicle `v` must stop for a broadside truck that
## has sounded its horn and is not at rest yet: STOP_GAP short of the far face
## of where it will lie. Only for the drivers behind the truck: those ahead of
## it are through before it gets there. -INF when there is no such line. (Once
## the truck is at rest its slabs are in the list, and the pace rule stops them.)
static func _rest_line(sim: LevelSim, v: Dictionary) -> float:
	var line := -INF
	for h: Dictionary in sim.plan.hazards:
		if String(h.type) != "broadside":
			continue
		var st: Dictionary = sim._hazard[String(h.id)]
		if not st.has("x") or st.has("at_rest") or String(st.x) == String(v.id):
			continue
		var x := sim.find(String(st.x))
		if not x.is_empty() and float(v.s) > float(x.s):
			line = maxf(line, float(h.at) + SLAB_DEPTH + STOP_GAP)
	return line

## The most a sliding truck gains on a vehicle that drives on ahead of it at
## `speed`: the slide covers `dist` metres in `time` seconds and starts at
## twice its mean speed (slide_pose).
static func slide_gain(dist: float, time: float, speed: float) -> float:
	var lead := 2.0 * dist - speed * time
	return lead * lead / (4.0 * dist) if lead > 0.0 and dist > 0.0 else 0.0

## One step of an oncoming wreck: it slides on down the road to a stand. One
## the game wrecked on its way across (it met something before the plan
## called it) is the head-on all the same.
static func wrecked(sim: LevelSim, v: Dictionary, dt: float) -> void:
	if v.has("slide") and not v.has("settled"):
		_slide(sim, v, dt)      # the game calls a truck that is turning across the road a wreck: its slide goes on
		return
	if v.has("crossed") and not v.has("hit_t"):
		var near := {}
		for o: Dictionary in sim.vehicles:
			if o.has("on") or o.has("fixture") or bool(o.off) or o.has("up") or o.has(LevelCrossing.KEY) or absf(float(o.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE + 1.0:
				continue
			if near.is_empty() or absf(float(o.s) - float(v.s)) < absf(float(near.s) - float(v.s)):
				near = o
		v.hit_t = sim.time
		var st: Dictionary = sim._hazard[String(v.cross.hazard)]
		st.hit_t = sim.time
		st.hit_s = float(v.s) - float(v.half)
		sim.log.append({"t": sim.time, "what": "headon", "id": v.id, "why": "hits %s" % near.get("id", "nothing"), "hazard": String(v.cross.hazard), "s": st.hit_s})
		if not near.is_empty() and absf(float(near.s) - float(v.s)) < float(near.half) + float(v.half) + 6.0:
			sim._wreck(near, "head-on with %s" % v.id)
			near.hit_t = sim.time
	if v.has("held"):
		return
	var speed := maxf(-float(v.v) - LevelSim.BRAKE * dt, 0.0)
	v.v = -speed
	v.s = float(v.s) - speed * dt

## A vehicle that has crossed into your lane: has it met something? Then both
## are wrecks where they stand.
static func _head_on(sim: LevelSim, v: Dictionary) -> bool:
	var front := float(v.s) - float(v.half)
	var hit := {}
	for o: Dictionary in sim.vehicles:
		if o.has("on") or o.has("fixture") or bool(o.off) or o.has("up") or o.has(LevelCrossing.KEY) or float(o.s) >= float(v.s) \
				or absf(float(o.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE:
			continue
		# Called one step early: the game's two bodies must not meet at full speed before the plan says so.
		var closing := absf(float(v.v)) + maxf(float(o.v), 0.0)
		if front - float(o.s) - float(o.half) <= 0.3 + closing * LevelPlan.DT and (hit.is_empty() or float(o.s) > float(hit.s)):
			hit = o
	if hit.is_empty():
		return false
	sim.log.append({"t": sim.time, "what": "headon", "id": v.id, "why": "hits %s" % hit.id, "hazard": String(v.cross.hazard), "s": front})
	sim._wreck(v, "head-on with %s" % hit.id)
	sim._wreck(hit, "head-on with %s" % v.id)
	for w: Dictionary in [v, hit]:
		w.hit_t = sim.time
		if not w.has("held"):
			w.v = 0.0
	var st: Dictionary = sim._hazard[String(v.cross.hazard)]
	st.hit_t = sim.time
	st.hit_s = front
	return true

## The broadside's slide: from the place it turns at, on an authored path, to
## a stand across the road. True while (and after) it slides.
static func _slide(sim: LevelSim, v: Dictionary, _dt: float) -> bool:
	var sl: Dictionary = v.slide
	if not sl.has("t0"):
		if float(v.s) - float(v.half) > float(sl.from):
			return false
		sl.t0 = sim.time
		sl.s0 = float(v.s)
		sl.side0 = float(v.side)
		v.off = true            # nobody stands on it while it slides
		sim.log.append({"t": sim.time, "what": "slide", "id": v.id, "why": String(sl.hazard)})
	var u := clampf((sim.time - float(sl.t0)) / maxf(float(sl.time), 0.1), 0.0, 1.0)
	var pose := slide_pose(sl, u)
	v.v = (pose.x - float(v.s)) / LevelPlan.DT
	v.s = pose.x
	v.side = pose.y
	v.turn = pose.z
	v.cruise = 0.0
	if u >= 1.0 and not v.has("settled"):
		v.settled = true
		v.v = 0.0
		v.wreck = true
		v.wreck_t = sim.time
		v.why = "came to rest across the road"
		sim._hazard[String(sl.hazard)].at_rest = true
		_settle(sim, v)
	return true

## Where a sliding vehicle is `u` of the way through its slide (0 to 1):
## (distance along the road, metres right of the driving line, how far it has
## turned: 0 driving down its lane, 1 square across the road). It leaves fast
## and comes to rest gently.
static func slide_pose(sl: Dictionary, u: float) -> Vector3:
	var e := 1.0 - (1.0 - u) * (1.0 - u)
	return Vector3(lerpf(float(sl.s0), float(sl.to), e), lerpf(float(sl.side0), 0.0, e), smoothstep(0.0, 0.85, u))

## It has stopped: from now on it is one fixed slab per lane, each a place to stand.
static func _settle(sim: LevelSim, v: Dictionary) -> void:
	var plan := sim.plan
	var hid := String(v.slide.hazard)
	for lane in range(1, plan.lanes + 1):
		var kind := SLAB_TAIL if lane == 1 else SLAB_DECK
		sim.vehicles.append({"id": "%s.l%d#0" % [hid, lane], "flow": hid, "k": lane, "kind": kind, "s": float(v.s),
			"side": plan.lane_offset(float(lane)), "lane": lane, "home": lane, "v": 0.0, "base_speed": 0.0, "cruise": 0.0,
			"half": SLAB_DEPTH * 0.5, "wreck": false, "wreck_t": -1.0, "why": "", "keep": STOP_GAP, "off": false, "fixture": true})
	sim.log.append({"t": sim.time, "what": "broadside", "id": v.id, "why": hid, "s": float(v.s)})

# ---- reach ---------------------------------------------------------------------------------

static var _mirrored := {}

## A vehicle's standing surfaces as [from, to, height, width] along the road:
## the catalog's for one of yours, turned end for end for an oncoming one.
static func tops_of(v: Dictionary) -> Array:
	var kind := String(v.kind)
	var tops: Array = LevelCatalog.VEHICLES[kind].tops
	if not v.get("on", false):
		return tops
	if not _mirrored.has(kind):
		var out: Array = []
		for t: Array in tops:
			var reversed := [-float(t[1]), -float(t[0]), t[2], t[3]]
			if t.size() > 4:
				reversed.append(-LevelCatalog.top_side(t))
			out.append(reversed)
		_mirrored[kind] = out
	return _mirrored[kind]

## A jump from `a` to `b` (trace vehicles) that LevelReach found (`w`, with
## its take-off `pa` and landing `pb`, metres ahead of a's middle): is it hit
## on the way by an oncoming vehicle in a lane it crosses? The id of that
## vehicle, or "". Oncoming traffic closes at twice a lane's speed, so a
## lane that is empty at take-off need not be when the runner is over it.
static func flight_hit(frame: Dictionary, a: Dictionary, b: Dictionary, w: Dictionary) -> String:
	if not w.has("pa"):
		return ""
	var lo := minf(float(a.side), float(b.side))
	var hi := maxf(float(a.side), float(b.side))
	if hi - lo < LevelCatalog.LANE_WIDTH * 1.5:
		return ""               # next lane: nothing is between them
	var air := float(w.air)
	var s0 := float(a.s) + float(w.pa)
	var s1 := float(a.s) + float(w.pb) + float(a.v) * air
	var y0 := float(w.from_top[2])
	var use_double := String(w.needs) == "double jump"
	for o: Dictionary in frame.vehicles:
		if not o.get("on", false) or bool(o.off) or float(o.side) <= lo + 1.0 or float(o.side) >= hi - 1.0 or o.id == b.id or o.id == a.id:
			continue
		var spec: Dictionary = LevelCatalog.VEHICLES[String(o.kind)]
		var half_w := float(spec.width) * 0.5 + LevelReach.BODY_RADIUS
		var half_l := float(spec.length) * 0.5 + LevelReach.BODY_RADIUS
		var top := maxf(float(spec.top), LevelReach.hull_top(String(o.kind)))
		for k in 17:
			var f := float(k) / 16.0
			var t := air * f
			var side := lerpf(float(a.side) + float(w.get("la", 0.0)), float(a.side) + float(w.get("lb", float(b.side) - float(a.side))), f)
			if absf(side - float(o.side)) > half_w:
				continue
			var s := lerpf(s0, s1, f)
			var y := y0 + LevelReach.arc_height(t, use_double)
			if y < top and absf(s - (float(o.s) + float(o.v) * t)) <= half_l:
				return String(o.id)
	return ""

## The leap through the finish from something that is standing still (a
## wreck, a fixed structure, a stopped vehicle): the gate is a plane, and a
## runner who crosses it in the air has finished whatever is beyond. Seconds
## from the take-off to the plane, or -1 when the jump comes down short.
## Nothing that still drives is judged this way: it carries its rider there.
static func leap(plan: LevelPlan, v: Dictionary, runner: Dictionary) -> Dictionary:
	if absf(float(v.v)) > 0.5 or bool(v.off) or v.has("up") or v.get("on", false):
		return {}
	var best := {}
	for top: Array in tops_of(v):
		var dist := plan.finish_at - (float(v.s) + float(top[1]) - float(runner.edge))
		if dist <= 0.0:
			continue
		for use_double: bool in [false, true]:
			if use_double and not bool(runner.double):
				continue
			var air := LevelReach.air_time_double(-float(top[2])) if use_double else LevelReach.air_time(-float(top[2]))
			var slack := float(runner.speed) * air * float(runner.margin) - dist
			if slack >= 0.0 and (best.is_empty() or (not use_double and best.needs != "jump")):
				best = {"air": dist / float(runner.speed), "needs": "double jump" if use_double else "jump", "slack": slack}
				break
	return best

## Is a runner standing on `v` in this frame taken by a head-on? ("" when not.)
static func struck(frame: Dictionary, v: Dictionary) -> String:
	if v.has("hit_t") and absf(float(frame.t) - float(v.hit_t)) < LevelPlan.DT * 0.6:
		return "its head-on crash (%s)" % v.id
	return ""
