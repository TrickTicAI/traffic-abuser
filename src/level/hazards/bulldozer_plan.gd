## Bulldozer (the maintainer's "bulldozers coming on 1-2 lanes"):
## the plan side of the hazard type `bulldozer`. The plan, the data check,
## the route search, the validator, the map and the bot read it from here
## (through LevelRoadHazards, which the shared files call with one line each);
## the game's node is hazards/bulldozer.gd.
##
## The word: b.hazard(id, "bulldozer").at(S).lanes([2]) (or two lanes)
##   .param("approach", 7)      m/s down the road once it moves (scaled like every speed)
##   .param("to", S2)           where it stops being on the road (0: TRAVEL metres on)
##   .param("shove", "off")     what it does to what it meets: "off" the road, or "aside"
##   .param("side", "out")      which way: "out" (the nearer edge), "left" or "right"
##   .warn(1.5)                 seconds it stands lit before it moves (forced move: >= 1 s)
## and an event fires it: b.event(..).when_player_passes(P).hazard(id, "fire").
## Easy widens the warning (x1.2), Brutal tightens it (/1.15) but never under
## the 1 s rule (prepare()); a difficulty variant that writes `warn` is used as written.
##
## The plan, on the hazards' clock from its fire time tf:
##   appear   at tf one bulldozer per lane stands blade first with its blade
##            face at `at` (its body runs LENGTH metres on up the road), lit and
##            sounding its horn: the warning, `warn` seconds. It does not move.
##   drive    from tf + warn it drives head-on down its lane at `approach`
##            until its blade is at `to`; then it is gone (state off).
##   stop     a vehicle of yours in its lane whose front is short of the blade
##            sees it from tf: if it can stop (its braking at STOP_BRAKE and
##            the blade's coming closer, with STOP_MARGIN to spare) it stops
##            STOP_GAP short of the blade and stays (`caution`: its lights
##            flash, the drivers behind stop behind it). One that cannot drives on.
##   shove    a vehicle whose front reaches the blade (CONTACT) is the
##            bulldozer's: it moves along the road with the blade (so it never
##            passes through it) and sideways at SHOVE_RATE toward `side`
##            until it is clear of the bulldozer, then only sideways:
##            aside  into the next lane (a lane of the road that is not another
##                   bulldozer's), where it stops as a wreck (`doom_stop`: the
##                   drivers behind it in that lane stop short);
##            off    over the paved edge, and gone (its body falls).
##            Aside to a lane the road does not have is off. The path is pure
##            arithmetic on the clock (pose()): the game holds the body on it
##            (kinematic), so no route depends on where a free collision ends.
##   rider    off, or a vehicle that met the blade faster than RAM_SPEED (it
##            was rammed, not pushed): its roof is gone at contact
##            (LevelHold.ROOF_UNTIL, the behaviour family's key), predicted
##            from the moment the vehicle stops for it, so the route search and
##            the bot see it coming. Aside after a stop: the rider is carried
##            (the roof slides SHOVE_RATE sideways; no landing on it while it
##            does), and the vehicle is a wreck after.
##   kill     while it drives, touching its blade, body or cab kills
##            (Hazard.volumes()); the route search refuses a jump whose arc
##            passes through it (flight_hit()).
## The log: "stops" (a driver stops for it), "shove" {hazard, mode, early,
## rammed, speed, until} and "gone"/"wreck" as usual.
##
## The validator (findings()): a shove during the warning (it appeared on top
## of a vehicle, or one ran into it while it stood: "early"); a shove whose
## sideways path meets another vehicle; an off over an edge with something
## beside the road (an exit, a ramp, an upper road, a crossing); an aside wreck
## the lane behind cannot stop for. The 1 s warning is rule 3's (timed hazard).
class_name LevelBulldozer
extends RefCounted

const TYPE := "bulldozer"
## Plan keys on a vehicle (and its trace snapshot): the shove under way, the
## coming shove's window, the stop decisions by hazard id.
const KEY := "dz_shove"
const NEXT := "dz_next"
const HELD := "dz_held"
## The bulldozer's size, the model's (hz_bulldozer.glb, design notes,
## contract w1/hazard-models-road): blade face to the rear of the tracks, the
## full width, the beacon's top; the blade; the body behind it to its roof.
const LENGTH := 6.04
const WIDTH := 3.55
const BODY_WIDTH := 3.55
const HEIGHT := 3.78
const BLADE_HEIGHT := 2.0
const BLADE_DEPTH := 0.85
const BODY_HEIGHT := 3.57
## The model's blade face from its root (+Z).
const MODEL_FRONT := 3.104
## Behind a vehicle in its lane, drivers brake this hard to stop this far
## short of where the blade will carry it (_room_cap).
const ROOM_BRAKE := 5.0
const ROOM_MARGIN := 1.0
## Metres it drives when the level gives no `to`.
const TRAVEL := 400.0
## Drivers stop this far short of the blade, braking at most this hard, and
## only when they can with this much to spare.
const STOP_GAP := 3.0
const STOP_BRAKE := 7.0
const STOP_MARGIN := 2.0
## A front this close to the blade is in contact.
const CONTACT := 0.3
## m/s sideways a shoved vehicle moves.
const SHOVE_RATE := 4.0
## Faster than this into the blade is a ram: its rider is thrown.
const RAM_SPEED := 3.0
## Metres between a shoved body and the bulldozer's when it counts as clear of it.
const CLEAR_PAD := 0.3
## Metres past the paved edge an off shove goes before it is gone.
const EDGE_PAD := 0.6
## The predicted roof end comes this much before the predicted contact.
const ROOF_MARGIN := 0.3
## The most the nose of a shoved vehicle turns away from the blade (degrees).
const TURN_DEG := 14.0
## Validator: metres along the road a shove's path keeps clear of other bodies.
const SWEEP_MARGIN := 1.0
const SAMPLE := 0.1
const MODES := ["off", "aside"]
const SIDES := ["out", "left", "right"]

# ---- the data ----------------------------------------------------------------------------------

static func param(h: Dictionary, name: String) -> Variant:
	return (h.get("params", {}) as Dictionary).get(name, LevelCatalog.HAZARDS[TYPE].params[name])

static func approach(h: Dictionary) -> float:
	return maxf(float(param(h, "approach")), 0.5)

## Where its blade stops being on the road.
static func end_s(h: Dictionary) -> float:
	var to := float(param(h, "to"))
	return to if to > 0.0 and to < float(h.at) else float(h.at) - TRAVEL

## Seconds it drives.
static func drive_time(h: Dictionary) -> float:
	return (float(h.at) - end_s(h)) / approach(h)

## LevelPlan.make (through LevelRoadHazards.prepare): the difficulty's warning
## and the active time (its drive). `orig` is the level's entry with its variants.
static func prepare(orig: Dictionary, hz: Dictionary, difficulty: String) -> Dictionary:
	var out := hz.duplicate(true)
	var own: Dictionary = (orig.get("variants", {}) as Dictionary).get(difficulty, {})
	if not own.has("warn"):
		var w := float(hz.warn)
		var scaled := w * float(LevelCatalog.DIFFICULTY[difficulty].hazard_time_scale)
		if w + 0.0001 >= LevelCatalog.WARN_FORCED_MOVE:
			scaled = maxf(scaled, LevelCatalog.WARN_FORCED_MOVE)
		out.warn = scaled
	out.active = drive_time(out)
	return out

## What is wrong with one bulldozer (LevelDef._check_hazards).
static func check(def: LevelDef, h: Dictionary, out: Array[String]) -> void:
	var what := "hazard '%s'" % h.id
	var lanes: Array = h.get("lanes", [])
	if lanes.size() > 2:
		out.append("%s: a bulldozer drives down one or two lanes, not %d" % [what, lanes.size()])
	for l: Variant in lanes:
		if not def.upper_of(int(l)).is_empty():
			out.append("%s: lane %s is on an upper road; a bulldozer drives on the main road" % [what, def.lane_name(int(l))])
	if not MODES.has(String(param(h, "shove"))):
		out.append("%s: shove is \"off\" or \"aside\", not '%s'" % [what, param(h, "shove")])
	if not SIDES.has(String(param(h, "side"))):
		out.append("%s: side is \"out\", \"left\" or \"right\", not '%s'" % [what, param(h, "side")])
	if float(param(h, "approach")) <= 0.0:
		out.append("%s: approach is its speed down the road, above 0 m/s" % what)
	var to := float(param(h, "to"))
	if to > 0.0 and to >= float(h.at):
		out.append("%s: to (%s m) is where it stops, down the road from at (%s m): below it" % [what, LevelDef.tidy(str(to)), LevelDef.tidy(str(h.at))])
	for f: Dictionary in def.data.flows:
		if float(f.get("speed", 0.0)) < 0.0 and (lanes.has(int(f.get("lane", 0))) or lanes.has(float(f.get("lane", 0)))):
			out.append("%s: lane %s carries oncoming flow '%s'; a bulldozer comes head-on down one of your lanes" % [what, f.lane, f.id])

# ---- the clock ---------------------------------------------------------------------------------

## The hazards' time it was first fired at (NAN: not yet).
static func fired_at(sim: LevelSim, h: Dictionary) -> float:
	var fires: Array = sim.hazard_switch(String(h.id)).fires
	return float(fires[0]) if not fires.is_empty() else NAN

## Where its blade face is at hazards' time `ht` (NAN when it is not on the road).
static func blade_at(h: Dictionary, tf: float, ht: float) -> float:
	if is_nan(tf) or ht < tf - 0.0001:
		return NAN
	var u := ht - tf - float(h.warn)
	if u <= 0.0:
		return float(h.at)
	var b := float(h.at) - approach(h) * u
	return NAN if b < end_s(h) - 0.0001 else b

## The same, never NAN once it appeared: held at `to` after (a shove's path).
static func _blade_path(h: Dictionary, tf: float, ht: float) -> float:
	var u := maxf(ht - tf - float(h.warn), 0.0)
	return maxf(float(h.at) - approach(h) * u, end_s(h))

## m/s along the road its blade moves at `ht` (0 while it stands).
static func blade_speed(h: Dictionary, tf: float, ht: float) -> float:
	return -approach(h) if not is_nan(blade_at(h, tf, ht)) and ht - tf > float(h.warn) else 0.0

## +1 right, -1 left: where the bulldozer in `lane` shoves.
static func shove_dir(plan: LevelPlan, h: Dictionary, lane: int) -> float:
	match String(param(h, "side")):
		"left":
			return -1.0
		"right":
			return 1.0
	var lanes: Array = (h.lanes as Array).map(func(l: Variant) -> int: return int(l))
	if lanes.size() > 1:
		return -1.0 if lane == lanes.min() else 1.0      # two side by side: each away from the other
	return -1.0 if lane - 1 < plan.lanes - lane else 1.0

## "aside" or "off" for the bulldozer in `lane` shoving to `dir`.
static func shove_mode(plan: LevelPlan, h: Dictionary, lane: int, dir: float) -> String:
	if String(param(h, "shove")) != "aside":
		return "off"
	var to := lane + int(dir)
	if to < 1 or to > plan.lanes or (h.lanes as Array).has(float(to)) or (h.lanes as Array).has(to):
		return "off"
	return "aside"

# ---- the plan ----------------------------------------------------------------------------------

## Vehicles the bulldozer has nothing to do with.
static func _exempt(v: Dictionary) -> bool:
	return v.has("fixture") or v.has("on") or v.has("up") or v.has("prop") or v.has(LevelCrossing.KEY) or v.has(LevelSlide.SLIDING) \
		or v.has("fly") or v.has(LevelHold.LEAVING) or bool(v.get("off", false))

## LevelSim.step, for every vehicle before its driver: true while a shove
## moves it (its own motion, not a driver's). A front that reaches a blade
## starts the shove.
static func step(sim: LevelSim, v: Dictionary, list: Array) -> bool:
	if v.has(KEY):
		return _shove_step(sim, v, list)
	if _exempt(v):
		return false
	var ht := sim.hazard_time()
	for h: Dictionary in list:
		var tf := fired_at(sim, h)
		var b := blade_at(h, tf, ht)
		if is_nan(b):
			continue
		for l: Variant in h.lanes:
			if absf(float(v.side) - sim.plan.lane_offset(float(l))) >= LevelSim.LANE_TOLERANCE:
				continue
			var front := float(v.s) + float(v.half)
			# Called one step early: by the next step's move they would meet.
			var closing := maxf(float(v.v), 0.0) - blade_speed(h, tf, ht + LevelPlan.DT)
			if front >= b - CONTACT - closing * LevelPlan.DT and float(v.s) - float(v.half) <= b + LENGTH:
				_start(sim, v, h, int(l), tf, b, ht)
				return _shove_step(sim, v, list)
	return false

static func _start(sim: LevelSim, v: Dictionary, h: Dictionary, lane: int, tf: float, b: float, ht: float) -> void:
	var plan := sim.plan
	var dir := shove_dir(plan, h, lane)
	var mode := shove_mode(plan, h, lane, dir)
	var width := float(LevelCatalog.VEHICLES[String(v.kind)].width)
	var lane_side := plan.lane_offset(float(lane))
	var to_side := plan.lane_offset(float(lane + int(dir))) if mode == "aside" \
		else (float(plan.lanes) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER + width * 0.5 + EDGE_PAD) * dir
	var clear := lane_side + dir * ((WIDTH + width) * 0.5 + CLEAR_PAD)
	var side0 := float(v.side)
	var speed := float(v.v)
	var st := {"hz": String(h.id), "lane": lane, "tf": tf, "ht0": ht, "t0": sim.time, "b0": b, "s0": float(v.s), "side0": side0,
		"dir": dir, "mode": mode, "to": to_side, "early": ht < tf + float(h.warn) - 0.001, "rammed": speed > RAM_SPEED,
		"t_clear": ht + maxf((clear - side0) * dir, 0.0) / SHOVE_RATE, "t_end": ht + maxf((to_side - side0) * dir, 0.0) / SHOVE_RATE}
	st.t1 = sim.time + float(st.t_end) - ht
	v[KEY] = st
	v.erase(NEXT)
	v.erase("side_target")
	v.erase("side_rate")
	v.erase("caution")
	if mode == "off" or bool(st.rammed):
		v[LevelHold.ROOF_UNTIL] = sim.time        # the rider goes off the road with it, or is thrown at the blade
	else:
		v.erase(LevelHold.ROOF_UNTIL)
	if mode == "off":
		v.off = true                              # not a place to stand, leads nobody, finishes nothing
	sim.log.append({"t": sim.time, "what": "shove", "id": v.id, "hazard": String(h.id), "mode": mode, "early": bool(st.early),
		"rammed": bool(st.rammed), "speed": snappedf(speed, 0.01), "until": float(st.t1),
		"why": "%s shoves it %s to the %s at %s m%s" % [h.id, "off the road" if mode == "off" else "aside into lane %d" % (lane + int(dir)),
			"right" if dir > 0.0 else "left", _n0(b), " (rammed at %s m/s)" % _n(speed) if bool(st.rammed) else ""]})

static func _find(list: Array, id: String) -> Dictionary:
	for h: Dictionary in list:
		if String(h.id) == id:
			return h
	return {}

## Where a shoved vehicle is at hazards' time `ht`: (s, side, how far its nose
## has turned away: 0 to 1).
static func pose(h: Dictionary, st: Dictionary, ht: float) -> Vector3:
	var tf := float(st.tf)
	var u := maxf(ht, float(st.ht0))
	var along := _blade_path(h, tf, minf(u, float(st.t_clear))) - _blade_path(h, tf, float(st.ht0))
	var total := maxf((float(st.to) - float(st.side0)) * float(st.dir), 0.0)
	var lat := minf(SHOVE_RATE * (u - float(st.ht0)), total)
	return Vector3(float(st.s0) + along, float(st.side0) + float(st.dir) * lat, clampf(lat / LevelCatalog.LANE_WIDTH, 0.0, 1.0))

static func _shove_step(sim: LevelSim, v: Dictionary, list: Array) -> bool:
	var st: Dictionary = v[KEY]
	if st.has("done"):
		return false
	var h := _find(list, String(st.hz))
	var ht := sim.hazard_time()
	var p := pose(h, st, ht)
	var before := pose(h, st, ht - LevelPlan.DT)
	v.s = p.x
	v.side = p.y
	v.turn = p.z * TURN_DEG / 90.0
	v.v = (p.x - before.x) / LevelPlan.DT
	v.cruise = 0.0
	v.erase("side_target")
	if ht + 0.0001 < float(st.t_end):
		return true
	if String(st.mode) == "off":
		v.gone = "shoved off the road by %s" % st.hz
		return true
	st.done = true
	v.v = 0.0
	var lane := int(st.lane) + int(st.dir)
	v.lane = lane
	v.home = lane
	v.doom_stop = true                  # the drivers behind it in its new lane see its lights and stop
	sim._wreck(v, "shoved aside by %s" % st.hz)
	return true

## LevelSim.step, after the drivers' own caps: the speed that stops vehicle
## `i` short of a bulldozer's blade in its lane, when it can stop; the
## predicted end of its roof or the window of its shove for the routes and the bot.
static func cap(sim: LevelSim, i: int, cruise: float, list: Array) -> float:
	var v: Dictionary = sim.vehicles[i]
	if v.has(KEY) or _exempt(v):
		return cruise
	var ht := sim.hazard_time()
	var best := cruise
	for h: Dictionary in list:
		var tf := fired_at(sim, h)
		var b := blade_at(h, tf, ht)
		if is_nan(b):
			continue
		for l: Variant in h.lanes:
			var lane := int(l)
			if absf(float(v.side) - sim.plan.lane_offset(float(lane))) >= LevelSim.LANE_TOLERANCE:
				continue
			var front := float(v.s) + float(v.half)
			if front > b:
				continue
			var room := b - front
			var speed := maxf(float(v.v), 0.0)
			var held: Dictionary = v.get(HELD, {})
			var start_in := maxf(tf + float(h.warn) - ht, 0.0)
			if not held.has(String(h.id)):
				# The blade comes closer while it brakes, once the warning is over.
				var t_stop := speed / STOP_BRAKE
				var gain := approach(h) * maxf(t_stop - start_in, 0.0)
				held[String(h.id)] = speed * speed / (2.0 * STOP_BRAKE) + gain + STOP_MARGIN <= room - STOP_GAP or bool(v.wreck)
				v[HELD] = held
				if bool(held[String(h.id)]) and not bool(v.wreck):
					sim.log.append({"t": sim.time, "what": "stops", "id": v.id, "why": "for bulldozer %s" % h.id})
			var dir := shove_dir(sim.plan, h, lane)
			var mode := shove_mode(sim.plan, h, lane, dir)
			# When the blade will reach it: it stops (or not), then the blade comes on.
			var contact := ht
			if bool(held[String(h.id)]):
				var d_stop := minf(speed * speed / (2.0 * STOP_BRAKE), maxf(room - STOP_GAP, 0.0))
				contact = ht + start_in + maxf(room - d_stop, 0.0) / approach(h)
				if not bool(v.wreck):
					# Its closing on the blade, not its own speed, is what it brakes.
					var closing_max := sqrt(2.0 * STOP_BRAKE * (room - STOP_GAP)) if room - STOP_GAP > 0.2 else 0.0
					best = minf(best, maxf(closing_max + blade_speed(h, tf, ht), 0.0))
					v.caution = true            # its hazard lights; the drivers behind stop behind it (LevelSim._caution)
					best = minf(best, _room_cap(sim, v, h, b, front))
			else:
				contact = ht + room / maxf(speed + (approach(h) if start_in <= 0.0 else 0.0), 0.5)
			var t_plan := contact + sim.hazard_delay
			if mode == "off" or not bool(held[String(h.id)]):
				v[LevelHold.ROOF_UNTIL] = maxf(t_plan - ROOF_MARGIN, sim.time)
			else:
				v[NEXT] = {"t0": t_plan - ROOF_MARGIN, "t1": t_plan + LevelCatalog.LANE_WIDTH / SHOVE_RATE + ROOF_MARGIN}
	return best

## The blade carries a shoved vehicle back down its lane until it is clear
## sideways: so far back (with a margin) the one behind it stops.
static func carry_back(h: Dictionary, kind: String) -> float:
	var w := float(LevelCatalog.VEHICLES[kind].width)
	return approach(h) * ((WIDTH + w) * 0.5 + CLEAR_PAD) / SHOVE_RATE + SWEEP_MARGIN

## A driver stopping in the bulldozer's lane stops short of where the vehicle
## ahead of it there will be pushed back to: its speed cap for that. A
## vehicle being shoved goes back to its pose when clear of the blade; one not
## yet, by the carry-back from where it is. Braked gentler than STOP_BRAKE (the
## drivers ease toward their cruise, LevelSim) with a margin.
static func _room_cap(sim: LevelSim, v: Dictionary, h: Dictionary, b: float, front: float) -> float:
	var back := INF
	var ahead_v := 0.0
	for o: Dictionary in sim.vehicles:
		if o == v or o.has("gone") or float(o.s) <= float(v.s) or float(o.s) - float(o.half) > b + LENGTH:
			continue
		var rear := INF
		if o.has(KEY):
			var st: Dictionary = o[KEY]
			if String(st.hz) != String(h.id) or absf(float(st.side0) - float(v.side)) >= LevelSim.LANE_TOLERANCE:
				continue
			rear = minf(float(o.s), pose(h, st, float(st.t_clear)).x) - float(o.half)
		elif absf(float(o.side) - float(v.side)) < LevelSim.LANE_TOLERANCE:
			rear = float(o.s) - float(o.half) - carry_back(h, String(o.kind))
		if rear < back:
			back = rear
			ahead_v = 0.0 if o.has(KEY) else maxf(float(o.v), 0.0)
	if is_inf(back):
		return INF
	# The one ahead stops for the blade too: count only its own stopping room.
	var room := back + ahead_v * ahead_v / (2.0 * LevelSim.BRAKE) - front - ROOM_MARGIN
	return sqrt(2.0 * ROOM_BRAKE * room) if room > 0.2 else 0.0

# ---- the trace ---------------------------------------------------------------------------------

## LevelTrace._grab, per vehicle: the shove (its window and way) and the coming one.
static func snap(v: Dictionary, s: Dictionary) -> void:
	if v.has(KEY):
		var st: Dictionary = v[KEY]
		s[KEY] = {"t0": float(st.t0), "t1": float(st.t1), "mode": st.mode, "hz": st.hz, "dir": st.dir, "side0": st.side0, "to": st.to}
	if v.has(NEXT):
		s[NEXT] = v[NEXT]

## LevelTrace._grab, per frame: where every bulldozer on the road is.
static func dozers(sim: LevelSim, list: Array) -> Array:
	var out: Array = []
	var ht := sim.hazard_time()
	for h: Dictionary in list:
		var tf := fired_at(sim, h)
		var b := blade_at(h, tf, ht)
		if is_nan(b):
			continue
		for l: Variant in h.lanes:
			out.append({"id": String(h.id), "lane": int(l), "side": sim.plan.lane_offset(float(l)), "b": b,
				"vb": blade_speed(h, tf, ht), "moving": ht - tf > float(h.warn)})
	return out

# ---- the routes --------------------------------------------------------------------------------

## LevelRoutes.search, a transfer from `a` to `b` in this frame with window
## `w`: refused when it lands on a roof a shove moves sideways around the
## landing, or its arc passes through a bulldozer that is driving.
static func flight_hit(_plan: LevelPlan, frame: Dictionary, a: Dictionary, b: Dictionary, w: Dictionary) -> bool:
	var t := float(frame.t)
	var air := float(w.air)
	for key: String in [KEY, NEXT]:
		if b.has(key):
			var win: Dictionary = b[key]
			if float(win.t0) < t + air + 0.5 and float(win.t1) > t + air - 0.2:
				return true
	var list: Array = frame.get("dozers", [])
	if list.is_empty() or not w.has("pa"):
		return false
	var s0 := float(a.s) + float(w.pa)
	var s1 := float(a.s) + float(w.pb) + float(a.v) * air
	var y0 := float(w.from_top[2])
	var use_double := String(w.needs) == "double jump"
	var r := LevelReach.BODY_RADIUS
	for dz: Dictionary in list:
		if not bool(dz.moving):
			continue
		for k in 17:
			var f := float(k) / 16.0
			var u := air * f
			var side := lerpf(float(a.side) + float(w.get("la", 0.0)), float(a.side) + float(w.get("lb", float(b.side) - float(a.side))), f)
			if absf(side - float(dz.side)) > WIDTH * 0.5 + r:
				continue
			var s := lerpf(s0, s1, f)
			var bs := float(dz.b) + float(dz.vb) * u
			if s >= bs - r and s <= bs + LENGTH + r and y0 + LevelReach.arc_height(u, use_double) < HEIGHT + 0.1:
				return true
	return false

# ---- the validator -----------------------------------------------------------------------------

static func findings(plan: LevelPlan, traces: Array, list: Array) -> Array:
	var out: Array = []
	for h: Dictionary in list:
		var bad := 0
		var shoves := 0
		var stops := 0
		var modes := {}
		var fired := false
		for pair: Array in traces:
			var tr: LevelTrace = pair[1]
			var seen := {}
			for e: Dictionary in tr.log:
				if String(e.what) == "stops" and String(e.why) == "for bulldozer %s" % h.id:
					stops += 1
					fired = true
				if String(e.what) != "shove" or String(e.get("hazard", "")) != String(h.id):
					continue
				fired = true
				shoves += 1
				modes[String(e.mode)] = true
				for f: Dictionary in _shove_findings(plan, tr, e, h, String(pair[0])):
					var key := String(f.key)
					if seen.has(key):
						continue
					seen[key] = true
					bad += 1
					out.append(_f(false, String(f.text), e.get("s", null), e.t, [String(h.id), String(e.id)]))
		if bad == 0:
			var lanes: Array[String] = []
			for l: Variant in h.lanes:
				lanes.append(str(int(l)))
			out.append(_f(true, "Bulldozer '%s' (lane%s %s): it stands lit for %s s on %s, then drives %s m head-on at %s m/s; %s" % [
				h.id, "" if lanes.size() == 1 else "s", ", ".join(lanes), _n(float(h.warn)), plan.difficulty, _n0(float(h.at) - end_s(h)), _n(approach(h)),
				("%d shove%s (%s) in the live plan and the restart formations, every one after its warning and on a clear way; %d driver%s stopped for it." % [
					shoves, "" if shoves == 1 else "s", ", ".join(modes.keys()), stops, "" if stops == 1 else "s"]) if fired
				else "nothing fires it in the live plan."], h.at, null, [String(h.id)]))
	return out

## What is wrong with one shove (log entry `e` of trace `tr`): [{key, text}].
static func _shove_findings(plan: LevelPlan, tr: LevelTrace, e: Dictionary, h: Dictionary, where: String) -> Array:
	var out: Array = []
	var id := String(e.id)
	var first: Dictionary = tr.frame_at(float(e.t)).by_id.get(id, {})
	if first.is_empty() or not first.has(KEY):
		return out
	var st: Dictionary = first[KEY]
	var mode := String(st.mode)
	var dir := float(st.dir)
	var word := "right" if dir > 0.0 else "left"
	if bool(e.early):
		out.append({"key": "early", "text": "In %s, at %s s: %s meets bulldozer '%s' at %s m while it still shows its warning (%s s from when it appears): a rider on it gets less than the warning. Fix: fire it when its lane is clear for a stop before `at` (from %s m/s that is %s m), or move `at`." % [
			where, _n(float(e.t)), id, h.id, _n0(float(first.s)), _n(float(h.warn)), _n(float(e.speed)), _n0(float(e.speed) * float(e.speed) / (2.0 * STOP_BRAKE) + STOP_GAP + STOP_MARGIN)]})
	var kind := String(first.kind)
	var half := float(LevelCatalog.VEHICLES[kind].length) * 0.5
	var width := float(LevelCatalog.VEHICLES[kind].width) * 0.5
	var lo := minf(float(st.side0), float(st.to)) - width
	var hi := maxf(float(st.side0), float(st.to)) + width
	var i := tr.index_at(float(e.t))
	var last := first
	while i < tr.frames.size() and float(tr.frames[i].t) <= float(st.t1) + 0.001:
		var frame: Dictionary = tr.frames[i]
		var me: Dictionary = frame.by_id.get(id, last)
		last = me
		for o: Dictionary in frame.vehicles:
			if String(o.id) == id or o.has(KEY) or o.has("up") or o.has(LevelCrossing.KEY) or (bool(o.off) and not o.has(LevelSlide.SLIDING)):
				continue
			var ow := float(LevelCatalog.VEHICLES[String(o.kind)].width) * 0.5
			var ohalf := float(LevelCatalog.VEHICLES[String(o.kind)].length) * 0.5
			# Carried back into the one behind it in its own lane.
			if absf(float(o.side) - float(me.side)) < width + ow and absf(float(o.s) - float(me.s)) < half + ohalf:
				out.append({"key": "hits:" + String(o.id), "text": "In %s, at %s s: bulldozer '%s' carries %s back into %s at %s m while it shoves it. Fix: a wider gap behind it in the bulldozer's lane (the blade carries it %s m back), or fire it earlier so the drivers stop apart." % [
					where, _n(float(frame.t)), h.id, id, o.id, _n0(float(me.s)), _n(carry_back(h, kind))]})
				break
			# Only what is on its way out: beside the lane it left, toward the shove.
			if (float(o.side) - float(st.side0)) * dir < LevelCatalog.LANE_WIDTH * 0.5:
				continue
			if float(o.side) + ow < lo or float(o.side) - ow > hi:
				continue
			if absf(float(o.s) - float(me.s)) < half + ohalf + SWEEP_MARGIN:
				out.append({"key": "hits:" + String(o.id), "text": "In %s, at %s s: bulldozer '%s' shoves %s %s to the %s at %s m across %s, which is there then. Fix: keep the lane%s to its %s clear where the bulldozer meets traffic, or .param(\"side\", \"%s\")." % [
					where, _n(float(frame.t)), h.id, id, "off the road" if mode == "off" else "aside", word, _n0(float(me.s)), o.id,
					"s" if mode == "off" else "", word, "left" if dir > 0.0 else "right"]})
				break
		i += 1
	if mode == "off":
		var beside := LevelSlide._beside(plan, word, float(first.s) - half - SWEEP_MARGIN, float(first.s) + half + SWEEP_MARGIN)
		if not beside.is_empty():
			out.append({"key": "beside", "text": "In %s, at %s s: bulldozer '%s' shoves %s off the road to the %s at %s m, where %s runs beside the road. Fix: .param(\"side\", \"%s\") or shove \"aside\", or move it." % [
				where, _n(float(e.t)), h.id, id, word, _n0(float(first.s)), beside[0], "left" if dir > 0.0 else "right"]})
	else:
		var end: Dictionary = tr.frame_at(float(st.t1))
		var me: Dictionary = end.by_id.get(id, {})
		if not me.is_empty():
			var behind := {}
			for o: Dictionary in end.vehicles:
				if String(o.id) == id or bool(o.off) or o.has("up") or o.has(KEY) or absf(float(o.side) - float(me.side)) >= LevelSim.LANE_TOLERANCE or float(o.s) >= float(me.s):
					continue
				if behind.is_empty() or float(o.s) > float(behind.s):
					behind = o
			if not behind.is_empty():
				var gap := float(me.s) - half - float(behind.s) - float(LevelCatalog.VEHICLES[String(behind.kind)].length) * 0.5
				var vf := maxf(float(behind.v), 0.0)
				var need := vf * vf / (2.0 * LevelSim.CAUTION_BRAKE) + LevelSim.CAUTION_STOP
				if gap < need:
					out.append({"key": "behind:" + String(behind.id), "text": "In %s, at %s s: bulldozer '%s' leaves %s as a wreck in lane %d at %s m with %s %s m behind it at %s m/s: it needs %s m to stop. Fix: shove \"off\", or a wider gap in that lane." % [
						where, _n(float(st.t1)), h.id, id, int(st.lane) + int(dir), _n0(float(me.s)), behind.id, _n0(gap), _n(vf), _n0(need)]})
	return out

# ---- the bot -----------------------------------------------------------------------------------

## BotWorld._add_car: a roof a shove moves sideways (now or soon) is no place
## to land then (LevelBot reads car.moves through LevelSideways.bot_unsafe).
static func bot_read(car: Dictionary, pv: Dictionary, clock: float) -> void:
	for key: String in [KEY, NEXT]:
		if pv.has(key):
			var w: Dictionary = pv[key]
			if key == KEY and (w.has("done") or String(w.get("mode", "")) == "off"):
				continue
			var t0 := float(w.get("t0", clock))
			var t1 := float(w.get("t1", t0))
			var moves: Array = car.get("moves", [])
			moves.append([t0 - clock, t1 - clock])
			car.moves = moves

# ---- the map -----------------------------------------------------------------------------------

## On the straightened road: at `at` in each of its lanes, a yellow block with
## its blade toward the runner, an arrow down the road to `to`, and the shove's
## arrow to its side; the warning above it.
static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float, list: Array) -> void:
	for h: Dictionary in list:
		var at := float(h.at)
		if at < s0 or at > s1:
			continue
		strip.svg.open("bulldozer-%s" % MapSvg.safe_id(String(h.id)))
		for l: Variant in h.lanes:
			var lane := int(l)
			var y := strip.y_of_lane(float(lane), road_top)
			var x := strip.x_of(at, s0)
			var x_end := strip.x_of(maxf(end_s(h), s0), s0)
			strip.svg.line(x_end, y, x, y, "#b07a00", 1.6, "4 2")
			strip.svg.polygon(PackedVector2Array([Vector2(x_end, y), Vector2(x_end + 5.0, y - 3.0), Vector2(x_end + 5.0, y + 3.0)]), "#b07a00")
			strip.svg.rect(x, y - 4.5, 12.0, 9.0, "#f2b400", "#5a3e00", 1.2)
			strip.svg.line(x - 1.0, y - 5.5, x - 1.0, y + 5.5, "#222222", 2.2)
			var dir := shove_dir(strip.plan, h, lane)
			var mode := shove_mode(strip.plan, h, lane, dir)
			strip.svg.path("M %s %s Q %s %s %s %s" % [MapSvg.n(x - 3.0), MapSvg.n(y), MapSvg.n(x - 8.0), MapSvg.n(y), MapSvg.n(x - 10.0), MapSvg.n(y + dir * (11.0 if mode == "off" else 7.0))],
				"none", "#c0392b", 1.6)
		var top := strip.y_of_lane(float((h.lanes as Array).min()), road_top) - 7.0
		strip.svg.text(strip.x_of(at, s0), top, "dozer %s, shoves %s" % [MapStyle.secs(float(h.warn)), String(param(h, "shove"))], 9.0, "#8a5a00", "start", true)
		strip.svg.close()

# ---- words -------------------------------------------------------------------------------------

static func _f(ok: bool, text: String, at: Variant = null, t: Variant = null, ids: Array = []) -> Dictionary:
	return {"ok": ok, "text": text, "at": null if at == null else snappedf(float(at), 0.1),
		"t": null if t == null else snappedf(float(t), 0.1), "ids": ids}

static func _n(x: float) -> String:
	return LevelDef.tidy(str(snappedf(x, 0.01)))

static func _n0(x: float) -> String:
	return LevelDef.tidy(str(snappedf(x, 1.0)))
