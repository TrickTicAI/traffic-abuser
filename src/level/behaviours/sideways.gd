## Sideways moves: flow behaviours in which a chosen vehicle
## suddenly goes right or left, signalled first so a runner on a roof can
## read it. The maintainer's verdict on build 2 asks for trucks that "suddenly go
## right and left and slide off the map". The level words, the plan, the
## validator, the route search, the running level, the map and the bot all
## read them from here; the level system's shared files call in with one line
## each (as behaviours/slide_wide.gd does).
##
## The words, on a flow (b.flow(..)) or a cluster (b.cluster(..)), selected
## with .only([..]) / .every(n, offset) as every behaviour is. `at` is metres
## along the road (where the front bumper is when the move starts); `warn` is
## seconds of signal before that on Standard (scaled by the difficulty's
## hazard_time_scale, as the other timed warnings are):
##   .lane_change(at, to_lane, warn := 1.5)   an ordinary change, 1.6 m/s sideways
##   .cut_in(at, to_lane, warn := 1.0)         a sharp change into a short space, 3.6 m/s
##   .swerve(at, to_lane, back_at := -1, warn) a quick change (2.4 m/s), back on passing back_at;
##                                             without `warn` it is the old swerve, unchanged
##                                             (no signal, the drivers' 1.6 m/s; see is_move())
##   .swerve_round(at, side, warn := 1.0)      out one lane to `side` ("left"/"right") and back
##                                             ROUND_HOLD metres later: round something in its lane
##   .off_map(at, side, warn := 1.5)           on a straight, from the outer lane on `side`, it
##                                             leaves the road over the edge and falls off the map
## Data: a behaviour {type, at, to_lane | side, warn, back_at} like any other.
##
## The plan (LevelSim._drive, one line before its match): from `warn` seconds
## before its front reaches `at` (worked out from its speed then) the vehicle
## carries a move in v.sideways[behaviour index] {type, t0, t1, from, to, dir,
## warn} and the log has "signal"; at t0 its lane becomes the target and its
## side moves there at the move's rate (v.side_rate; the game's body gets the
## same rate), logged "move" with `until` the moment it is in its new lane. A
## swerve or swerve_round comes back the same way. An off_map carries
## LevelSlide's keys (slide_t, then sliding with its own clear time on a
## straight, OFF_CLEAR_TIME), so the slide's plan step, rider loss, game body
## (Vehicle.slide_wide), hazard lights and lit strip, and the bot's doom
## apply to it unchanged; it is logged "off_map" (not "slide") and v.off_map.
##
## The trace (LevelTrace._grab, snap()): `mv`, the windows [t0, t1, side0,
## side1] of its signalled and coming moves, so the routes know where each
## roof is during a flight; `off_map` on a vehicle due to leave.
##
## The routes (LevelRoutes): no landing on a roof that moves more than
## LAND_SLIP sideways between the jump and LAND_SETTLE after its landing; no
## landing on an off_map vehicle at or after it leaves, nor a flight through
## its swept area while it sweeps (flight_hit()). A rider on it when it leaves
## is lost (LevelSlide.rider_lost, through `sliding`).
##
## The validator (LevelValidator._traffic, findings()): a signal under
## MIN_SIGNAL s on Standard; a move whose target lane is not clear (in every
## trace, every other vehicle stays CLEAR_MARGIN metres off the mover's body
## while it moves: a move must never ram another vehicle); an off_map off a
## straight, too near the finish, too fast, or with its side not clear (a
## feature beside the road, or a vehicle in its swept area).
## The data check (LevelDef._check_flows, check()): settings and lanes.
##
## The game (LevelRun._sync_bodies, run_signal()): from the signal until the
## move is done the body carries indicators on the side it moves to (amber
## lamps at its front and rear corners and along its roof edge, blinking) and
## LevelSlide's lit strip along that edge; both go when it is in its lane.
## An off_map's body is LevelSlide's (warned, hazard lights, slide_wide()).
## The dressing opens the barrier where an off_map leaves (openings(), from
## LevelCrossRun).
##
## The map: a mark at `at` in the flow's lane with an arrow to the target lane
## (or off the road) and the signal time (draw_marks()); the flow's words
## (words()); the log's lines (log_line()); a moment for each off_map.
##
## The bot (BotWorld._add_car, bot_read(); LevelBot._unsafe, bot_unsafe()):
## it does not land on a roof that is moving sideways or about to (from the
## signal it sees); an off_map's roof is LevelSlide's (doom at its time).
class_name LevelSideways
extends RefCounted

const TYPES := ["lane_change", "cut_in", "swerve", "swerve_round", "off_map"]
## Default signal seconds, by type.
const WARN := {"lane_change": 1.5, "cut_in": 1.0, "swerve": 1.0, "swerve_round": 1.0, "off_map": 1.5}
## m/s sideways, by type: the drivers' ordinary change, a merge's sharp move
## (LevelTaper.MOVE: a lane in 1 s), an incident's swerve (LevelIncidents.SWERVE_RATE).
const RATE := {"lane_change": Vehicle.LANE_CHANGE_SPEED, "cut_in": 3.6, "swerve": 2.4, "swerve_round": 2.4}
## Metres a swerve_round runs in the next lane once it is there, before it comes back.
const ROUND_HOLD := 20.0
## The least signal on Standard (a forced move for a rider).
const MIN_SIGNAL := LevelCatalog.WARN_FORCED_MOVE
## Metres every other vehicle keeps off a mover's body along the road while it moves.
const CLEAR_MARGIN := 1.0
## Metres added across: two bodies closer than half their widths plus this are side by side.
const SIDE_MARGIN := 0.2
## An off_map on a straight from the outer lane (Vehicle's header: 2.1 s and
## 56 m measured): the plan's clear time and travel, a little over that.
const OFF_CLEAR_TIME := 2.2
const OFF_TRAVEL := 58.0
## Plan keys.
const STATE := "sideways"
const OFF := "off_map"
## Routes: a landing is refused when its roof moves more than LAND_SLIP
## metres sideways between the jump and LAND_SETTLE seconds after landing.
const LAND_SLIP := 0.5
const LAND_SETTLE := 0.3
## Coming moves the trace announces this many seconds ahead (from the flow's words).
const LOOK_AHEAD := 4.0
## Bot: seconds round a landing in which its roof must not be moving sideways.
const BOT_BEFORE := 0.2
const BOT_AFTER := 0.5

# ---- the words and the data ------------------------------------------------------------------

## The behaviours LevelBuilder.FlowPart's words add. Places scale along the road.
static func lane_change(at: float, to_lane: int, warn: float) -> Dictionary:
	return {"type": "lane_change", "at": LevelTuning.along(at), "to_lane": to_lane, "warn": warn}

static func cut_in(at: float, to_lane: int, warn: float) -> Dictionary:
	return {"type": "cut_in", "at": LevelTuning.along(at), "to_lane": to_lane, "warn": warn}

## The swerve word: without `warn` (below 0) exactly the old behaviour's data.
static func swerve(at: float, to_lane: int, back_at: float, warn: float) -> Dictionary:
	var b := {"type": "swerve", "at": LevelTuning.along(at), "to_lane": to_lane, "back_at": LevelTuning.along(back_at) if back_at >= 0.0 else back_at}
	if warn >= 0.0:
		b.warn = warn
	return b

static func swerve_round(at: float, side: String, warn: float) -> Dictionary:
	return {"type": "swerve_round", "at": LevelTuning.along(at), "side": side, "warn": warn}

static func off_map(at: float, side: String, warn: float) -> Dictionary:
	return {"type": "off_map", "at": LevelTuning.along(at), "side": side, "warn": warn}

## A behaviour this file drives: every sideways type, a swerve only when it has a warn.
static func is_move(b: Dictionary) -> bool:
	var t := String(b.get("type", ""))
	return TYPES.has(t) and (t != "swerve" or b.has("warn"))

## Seconds of signal on the plan's difficulty.
static func warn_of(plan: LevelPlan, b: Dictionary) -> float:
	return float(b.get("warn", WARN.get(String(b.type), 1.0))) * float(plan.rules.get("hazard_time_scale", 1.0))

## +1 right, -1 left.
static func side_dir(side: String) -> float:
	return 1.0 if side == "right" else -1.0

## The lane a move goes to from `lane` (0 for an off_map: off the road).
static func target_lane(b: Dictionary, lane: int) -> int:
	match String(b.type):
		"swerve_round":
			return lane + int(side_dir(String(b.get("side", "right"))))
		"off_map":
			return 0
	return int(b.get("to_lane", lane))

## What is wrong with one sideways behaviour of flow `f` (LevelDef._check_flows).
static func check(def: LevelDef, f: Dictionary, b: Dictionary, out: Array[String]) -> void:
	if not is_move(b) or not b.has("at"):
		return
	var type := String(b.type)
	var what := "flow '%s' %s" % [f.get("id", ""), type]
	var at := float(b.at)
	if at < 0.0 or at > def.road_length():
		out.append("%s: %s m is off the road (0 to %.0f m)" % [what, b.at, def.road_length()])
	if float(b.get("warn", 0.0)) <= 0.0 and b.has("warn"):
		out.append("%s: warn must be above 0 s (the validator wants %s s)" % [what, LevelDef.tidy(str(MIN_SIGNAL))])
	if float(f.get("speed", 0.0)) < 0.0:
		return            # the general check refuses behaviours on oncoming traffic
	var lane := lane_before(f, b)
	if not def.upper_of(lane).is_empty():
		out.append("%s: lane %s is on an upper road; a sideways move is on the main road" % [what, def.lane_name(lane)])
		return
	if b.has("side") and not ["left", "right"].has(String(b.side)):
		out.append("%s: side is \"left\" or \"right\", not '%s'" % [what, b.side])
		return
	var lanes := def.lanes()
	match type:
		"lane_change", "cut_in", "swerve":
			var to := int(b.get("to_lane", 0))
			if to < 1 or to > lanes:
				out.append("%s: lane %d is not a lane of the main road (1 to %d)" % [what, to, lanes])
			elif to == lane:
				out.append("%s: it is in lane %d already" % [what, to])
		"swerve_round":
			var to := target_lane(b, lane)
			if to < 1 or to > lanes:
				out.append("%s: from lane %d there is no lane to the %s to go round in" % [what, lane, b.side])
		"off_map":
			var dir := side_dir(String(b.get("side", "")))
			var outside := LevelSlide.lanes_outside(lanes, lane, dir)
			if outside > 0:
				out.append("%s: from lane %d it would cross %d lane%s to the %s edge; an off_map leaves from the outer lane on its side (lane %d), where the vehicle's leave on a straight is measured" % [
					what, lane, outside, "" if outside == 1 else "s", b.side, lanes if dir > 0.0 else 1])

## The lane a flow's vehicle is in when move `b` starts: its own, changed by
## the moves for good (lane_change, cut_in, a swerve with no way back) that
## come before `b` along the road.
static func lane_before(f: Dictionary, b: Dictionary) -> int:
	var lane := int(f.get("lane", 1))
	var best := -INF
	for o: Dictionary in f.get("behaviours", []):
		if o == b or not is_move(o) or not ["lane_change", "cut_in", "swerve"].has(String(o.type)) or float(o.get("back_at", -1.0)) >= 0.0:
			continue
		if float(o.at) < float(b.at) and float(o.at) > best:
			best = float(o.at)
			lane = int(o.get("to_lane", lane))
	return lane

# ---- the plan --------------------------------------------------------------------------------

## LevelSim._drive, for each sideways behaviour that selects this vehicle (bi:
## its index in the flow's list). Returns the lane the driver wants.
static func drive(sim: LevelSim, v: Dictionary, b: Dictionary, bi: int, lane: int) -> int:
	if v.has(LevelSlide.SLIDING) or bool(v.wreck) or bool(v.off) or v.has("up") or v.has("on"):
		return lane
	var all: Dictionary = v.get(STATE, {})
	var key := str(bi)
	var st: Dictionary = all.get(key, {})
	if st.is_empty():
		var at := float(b.at)
		var front := float(v.s) + float(v.half)
		var speed := maxf(float(v.v), 0.0)
		if front > at + speed * LevelPlan.DT * 1.5:
			all[key] = {"past": true}       # first seen already past it: its moment was before the plan had it
			v[STATE] = all
			return lane
		var warn := warn_of(sim.plan, b)
		if speed <= 0.1 or at - front > speed * warn:
			return lane
		st = _begin(sim, v, b, lane, sim.time + maxf(at - front, 0.0) / speed, warn)
		all[key] = st
		v[STATE] = all
	if st.has("past") or st.has("done"):
		return int(st.get("end_lane", lane))
	if sim.time + LevelPlan.DT * 0.5 < float(st.t0):
		return lane
	var type := String(st.type)
	if type == "off_map":
		_start_off(sim, v, st)
		return lane
	if not st.has("moved"):
		st.moved = true
		# Its side moves from this step on (the frame of this time has one step of it).
		var d0 := absf(sim.plan.lane_offset(float(st.to)) - sim.plan.lane_offset(float(st.from)))
		st.t1 = sim.time - LevelPlan.DT + d0 / float(st.rate)
		if String(st.type) == "swerve_round":
			st.back_s = float(v.s) + maxf(float(v.v), 0.0) * d0 / float(st.rate) + ROUND_HOLD
		sim.log.append({"t": sim.time, "what": "move", "id": v.id, "why": _why(st), "until": float(st.t1), "to": int(st.to)})
	var s := float(v.s)
	var back := false
	match type:
		"swerve":
			back = float(b.get("back_at", -1.0)) >= 0.0 and s >= float(b.back_at)
		"swerve_round":
			back = s >= float(st.back_s)
	var want := int(st.to)
	if back:
		want = int(st.from)
		if not st.has("came_back"):
			st.came_back = sim.time
			var d := absf(sim.plan.lane_offset(float(st.from)) - sim.plan.lane_offset(float(st.to)))
			st.t2 = sim.time - LevelPlan.DT
			st.t3 = float(st.t2) + d / float(st.rate)
			sim.log.append({"t": sim.time, "what": "move", "id": v.id, "why": "%s: back to lane %d" % [type.replace("_", " "), int(st.from)], "until": float(st.t3), "to": int(st.from)})
	var target := sim.plan.lane_offset(float(want))
	if absf(float(v.side) - target) > 0.01:
		v.side_rate = float(st.rate)
	else:
		if is_equal_approx(float(v.get("side_rate", -1.0)), float(st.rate)):
			v.erase("side_rate")
		var has_back := type == "swerve_round" or (type == "swerve" and float(b.get("back_at", -1.0)) >= 0.0)
		if back or not has_back:
			st.done = true
			st.end_lane = want
	return want

## The move's state at its signal, and the signal in the log.
static func _begin(sim: LevelSim, v: Dictionary, b: Dictionary, lane: int, t0: float, warn: float) -> Dictionary:
	var type := String(b.type)
	var st := {"type": type, "t0": t0, "warn": warn, "at": float(b.at), "from": lane, "to": target_lane(b, lane), "rate": float(RATE.get(type, 2.4))}
	var speed := maxf(float(v.v), 0.1)
	if type == "off_map":
		st.dir = side_dir(String(b.side))
		st.t1 = t0 + OFF_CLEAR_TIME
		v[LevelSlide.SLIDE_T] = t0                 # LevelSlide's keys: the game's signal, the bot's doom
		v.slide_warn = warn
		v.slide_at = float(b.at)
		v.slide_dir = float(st.dir)
		v[OFF] = true
	else:
		var d := absf(sim.plan.lane_offset(float(st.to)) - sim.plan.lane_offset(float(lane)))
		st.dir = signf(sim.plan.lane_offset(float(st.to)) - sim.plan.lane_offset(float(lane)))
		st.t1 = t0 + d / float(st.rate)
		# The way back, as it is foreseen at the signal (the routes' and the bot's windows).
		if type == "swerve_round":
			st.back_s = float(v.s) + (t0 - sim.time) * speed + d / float(st.rate) * speed + ROUND_HOLD
			st.t2 = st.t1 + ROUND_HOLD / speed
			st.t3 = float(st.t2) + d / float(st.rate)
		elif type == "swerve" and float(b.get("back_at", -1.0)) >= 0.0:
			st.t2 = maxf(sim.time + (float(b.back_at) - float(v.s)) / speed, float(st.t1))
			st.t3 = float(st.t2) + d / float(st.rate)
	sim.log.append({"t": sim.time, "what": "signal", "id": v.id, "why": _why(st), "until": t0})
	return st

static func _why(st: Dictionary) -> String:
	var at := LevelDef.tidy(str(snappedf(float(st.at), 0.1)))
	match String(st.type):
		"off_map":
			return "goes off the map to the %s at %s" % ["right" if float(st.dir) > 0.0 else "left", at]
		"swerve_round":
			return "swerves round to lane %d at %s and back" % [int(st.to), at]
	return "%s to lane %d at %s" % [String(st.type).replace("_", " "), int(st.to), at]

## An off_map's leave: LevelSlide's sliding state with a straight's clear time.
static func _start_off(sim: LevelSim, v: Dictionary, st: Dictionary) -> void:
	if v.has(LevelSlide.SLIDING):
		return
	var dir := float(st.dir)
	var width := float(LevelCatalog.VEHICLES[String(v.kind)].width)
	var paved := float(sim.plan.lanes) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER
	v[LevelSlide.SLIDING] = true
	v.off = true
	v.slide_from = float(v.side)
	v.slide_lane = sim.plan.def.lane_at(float(v.side))
	v.slide_end = sim.time + OFF_CLEAR_TIME
	v.slide_rate = maxf(paved + width * 0.5 + 0.1 - float(v.side) * dir, 0.0) / OFF_CLEAR_TIME
	v.slide_v0 = float(v.v)
	v.slide_s0 = float(v.s)
	v.turn = 0.0
	v.erase("side_target")
	st.moved = true
	sim.log.append({"t": sim.time, "what": OFF, "id": v.id, "why": _why(st), "until": float(v.slide_end)})

## The windows [t0, t1, side0, side1] of a vehicle's moves: signalled ones
## from its state, and (with `sim`) the coming ones its flow's words give it
## within LOOK_AHEAD seconds.
static func windows(plan: LevelPlan, v: Dictionary, sim: LevelSim = null) -> Array:
	var out: Array = []
	var all: Dictionary = v.get(STATE, {})
	for key: String in all:
		var st: Dictionary = all[key]
		if st.has("past") or String(st.get("type", "")) == "off_map":
			continue
		var a := plan.lane_offset(float(st.from))
		var z := plan.lane_offset(float(st.to))
		out.append([float(st.t0), float(st.t1), a, z])
		if st.has("t2"):
			out.append([float(st.t2), float(st.t3), z, a])
	if sim == null or not sim._flow.has(String(v.get("flow", ""))) or bool(v.wreck) or v.has("on") or v.has("up"):
		return out
	var f: Dictionary = sim._flow[String(v.flow)].flow
	var speed := maxf(float(v.v), 0.0)
	var list: Array = f.behaviours
	for bi in list.size():
		var b: Dictionary = list[bi]
		if not is_move(b) or String(b.type) == "off_map" or all.has(str(bi)) or not LevelSim._selected(b, int(v.k)) or speed <= 0.1:
			continue
		var t0 := sim.time + (float(b.at) - float(v.s) - float(v.half)) / speed
		if t0 < sim.time or t0 > sim.time + LOOK_AHEAD:
			continue
		var from := plan.def.lane_at(float(v.side))
		var to := target_lane(b, from)
		var a := plan.lane_offset(float(from))
		var z := plan.lane_offset(float(to))
		out.append([t0, t0 + absf(z - a) / float(RATE.get(String(b.type), 2.4)), a, z])
	return out

## Where the windows put the vehicle across the road at time u (`side` when none).
static func side_at(mv: Array, side: float, u: float) -> float:
	var best := side
	var latest := -INF
	for w: Array in mv:
		var a := float(w[0])
		if u < a or a < latest:
			continue
		latest = a
		var z := float(w[1])
		best = lerpf(float(w[2]), float(w[3]), clampf((u - a) / maxf(z - a, 0.001), 0.0, 1.0))
	return best

## What a trace keeps of it (LevelTrace._grab).
static func snap(sim: LevelSim, v: Dictionary, s: Dictionary) -> void:
	if v.has(OFF):
		s[OFF] = true
	if not v.has(STATE) and not _has_moves(sim, v):
		return
	var mv := windows(sim.plan, v, sim)
	if not mv.is_empty():
		s.mv = mv

static func _has_moves(sim: LevelSim, v: Dictionary) -> bool:
	if not sim._flow.has(String(v.get("flow", ""))):
		return false
	for b: Dictionary in (sim._flow[String(v.flow)].flow as Dictionary).behaviours:
		if is_move(b):
			return true
	return false

## Whether any flow of the plan has an off_map (kept on the plan).
static func has_off_map(plan: LevelPlan) -> bool:
	if plan == null:
		return false
	if not plan.has_meta("off_maps"):
		var any := false
		for f: Dictionary in plan.flows:
			for b: Dictionary in f.behaviours:
				any = any or String(b.type) == "off_map"
		plan.set_meta("off_maps", any)
	return bool(plan.get_meta("off_maps"))

# ---- the routes ------------------------------------------------------------------------------

## A transfer from `v` to `b` (LevelReach.transfer's window `w`) taken in this
## frame is refused (LevelRoutes): b's roof moves sideways too much round the
## landing; or b goes off the map at or before the landing; or the runner is
## in the air inside an off_map's swept area while it sweeps.
static func flight_hit(plan: LevelPlan, frame: Dictionary, v: Dictionary, b: Dictionary, w: Dictionary) -> bool:
	var t := float(frame.t)
	var air := float(w.air)
	if b.has("mv"):
		var side := float(b.side)
		var at_land := side_at(b.mv, side, t + air)
		if absf(at_land - side) > LAND_SLIP or absf(side_at(b.mv, side, t + air + LAND_SETTLE) - side) > LAND_SLIP:
			return true
	if not has_off_map(plan):
		return false
	if b.has(OFF) and b.has(LevelSlide.SLIDE_T) and t + air >= float(b[LevelSlide.SLIDE_T]):
		return true
	var p0 := Vector2(float(v.s) + (float(w.from_top[0]) + float(w.from_top[1])) * 0.5, float(v.side))
	var p1 := Vector2(float(b.s) + float(b.v) * air + (float(w.to_top[0]) + float(w.to_top[1])) * 0.5, float(b.side))
	for o: Dictionary in frame.vehicles:
		if not o.has(OFF) or not o.has(LevelSlide.SLIDE_T):
			continue
		var a := maxf(t, float(o[LevelSlide.SLIDE_T]))
		var z := minf(t + air, float(o[LevelSlide.SLIDE_T]) + OFF_CLEAR_TIME)
		if a > z:
			continue
		var dir := float(o.slide_dir)
		var lane := int(o.slide_lane) if o.has("slide_lane") else plan.def.lane_at(float(o.side))
		var inner := plan.lane_offset(float(lane)) * dir - LevelCatalog.LANE_WIDTH * 0.5 - LevelCatalog.CAPSULE_RADIUS
		var half := float(LevelCatalog.VEHICLES[String(o.kind)].length) * 0.5 + LevelSlide.SWEEP_MARGIN + LevelCatalog.CAPSULE_RADIUS
		for i in 7:
			var u := lerpf(a, z, float(i) / 6.0)
			var p := p0.lerp(p1, clampf((u - t) / maxf(air, 0.001), 0.0, 1.0))
			var os := float(o.s) + float(o.v) * (u - t)
			if p.y * dir > inner and absf(p.x - os) < half:
				return true
	return false

# ---- the validator ---------------------------------------------------------------------------

## Every sideways move's findings (LevelValidator._traffic).
static func findings(plan: LevelPlan, traces: Array) -> Array:
	var out: Array = []
	var any := false
	for f: Dictionary in plan.flows:
		for b: Dictionary in f.behaviours:
			if not is_move(b):
				continue
			any = true
			out.append_array(_static_findings(plan, f, b))
	if not any:
		return out
	var clashes := 0
	var moves := 0
	for pair: Array in traces:
		var tr: LevelTrace = pair[1]
		var seen := {}
		for e: Dictionary in tr.log:
			var what := String(e.what)
			if what != "move" and what != OFF:
				continue
			moves += 1
			var found := _sweep(plan, tr, e, String(pair[0]), seen)
			clashes += found.size()
			out.append_array(found)
	if clashes == 0:
		out.append(_f(true, "Every sideways move's way is clear: %d move%s in the live plan and the restart formations, each keeping every other vehicle %s m off its body along the road while it moves (an off_map its lane and outward for %s s)." % [
			moves, "" if moves == 1 else "s", _n(CLEAR_MARGIN), _n(OFF_CLEAR_TIME)]))
	return out

## One move in one trace: from its start until it is in its lane (an off_map:
## its clear time), every other vehicle beside the mover's body (or, for an
## off_map, in its lane and outward) and within its length and CLEAR_MARGIN
## along the road is a finding.
static func _sweep(plan: LevelPlan, tr: LevelTrace, e: Dictionary, where: String, seen: Dictionary) -> Array:
	var out: Array = []
	var id := String(e.id)
	var t0 := float(e.t)
	var t1 := float(e.get("until", t0))
	var first: Dictionary = tr.frame_at(t0).by_id.get(id, {})
	if first.is_empty():
		return out
	var off := String(e.what) == OFF
	var half := float(LevelCatalog.VEHICLES[String(first.kind)].length) * 0.5
	var width := float(LevelCatalog.VEHICLES[String(first.kind)].width) * 0.5
	var margin := LevelSlide.SWEEP_MARGIN if off else CLEAR_MARGIN
	var dir := float(first.get("slide_dir", 0.0))
	var inner := plan.lane_offset(float(plan.def.lane_at(float(first.side)))) * dir - LevelCatalog.LANE_WIDTH * 0.5
	var last := first
	var i := tr.index_at(t0)
	while i < tr.frames.size() and float(tr.frames[i].t) <= t1 + 0.001:
		var frame: Dictionary = tr.frames[i]
		var me: Dictionary = frame.by_id.get(id, last)
		last = me
		var a := float(me.s) - half - margin
		var z := float(me.s) + half + margin
		if off:
			z = minf(z, float(first.s) + half + OFF_TRAVEL + margin)
		for o: Dictionary in frame.vehicles:
			var key := "%s|%s|%s" % [id, o.id, e.what]
			if String(o.id) == id or seen.has(key) or o.has(LevelCrossing.KEY) or o.has("up") or (bool(o.off) and not o.has(LevelSlide.SLIDING)):
				continue
			var bo := LevelCrossing.body(o)
			if float(bo.s1) <= a or float(bo.s0) >= z:
				continue
			var beside: bool
			if off:
				beside = maxf(float(bo.l0) * dir, float(bo.l1) * dir) > inner
			else:
				beside = absf(float(o.side) - float(me.side)) < width + (float(bo.l1) - float(bo.l0)) * 0.5 + SIDE_MARGIN
			if not beside:
				continue
			seen[key] = true
			if off:
				out.append(_f(false, "In %s, %s goes off the map at %s s and %s is in its way at %s s near %s m (its lane and outward, %s to %s m along the road): the off_map side is not clear. Fix: keep that lane and the road's %s side clear for %s s from the leave, or move the off_map." % [
					where, id, _n(t0), o.id, _n(float(frame.t)), _n0(float(o.s)), _n0(a), _n0(z), "right" if dir > 0.0 else "left", _n(OFF_CLEAR_TIME)], o.s, frame.t, [id, String(o.id)]))
			else:
				out.append(_f(false, "In %s, %s (%s) meets %s at %s s near %s m: the target lane is not clear, the move would ram it (every other vehicle keeps %s m off a mover's body until it is in its lane at %s s). Fix: move the place, the lane or the other vehicle so the space is there when it moves." % [
					where, id, e.why, o.id, _n(float(frame.t)), _n0(float(o.s)), _n(CLEAR_MARGIN), _n(t1)], o.s, frame.t, [id, String(o.id)]))
		i += 1
	return out

## The rules one behaviour must meet whatever the traffic does.
static func _static_findings(plan: LevelPlan, f: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	var type := String(b.type)
	var at := float(b.at)
	var name := "Flow '%s' %s at %s m" % [f.id, type.replace("_", " "), _n0(at)]
	var ids := [String(f.id)]
	var ok := true
	# The signal, on Standard: the written warn.
	var warn := float(b.get("warn", WARN.get(type, 1.0)))
	if warn + 0.001 < MIN_SIGNAL:
		ok = false
		out.append(_f(false, "%s: only %s s of signal on Standard; a rider must read it from the roof and may have to leave, which needs %s s. Fix: a warn of %s s or more." % [
			name, _n(warn), _n(MIN_SIGNAL), _n(MIN_SIGNAL)], at, null, ids))
	if type == "off_map":
		var dir := side_dir(String(b.get("side", "right")))
		var side_word := "right" if dir > 0.0 else "left"
		# On a straight: from 5 m before to its travel past, no arc.
		var bend := false
		var s := at - 5.0
		while s <= at + OFF_TRAVEL:
			bend = bend or LevelSlide.curvature(plan.path, clampf(s, 0.0, plan.def.road_length())) != 0.0
			s += 5.0
		if bend:
			ok = false
			out.append(_f(false, "%s: the road bends within its travel (%s to %s m); an off_map is measured on a straight. Fix: move it onto a straight, or use .slide_wide() on the bend." % [
				name, _n0(at - 5.0), _n0(at + OFF_TRAVEL)], at, null, ids))
		var fastest := float(f.speed) + float(f.get("jitter", {}).get("speed", 0.0))
		if fastest > LevelSlide.MAX_SPEED + 0.001:
			ok = false
			out.append(_f(false, "%s: the flow drives at up to %s m/s; the leave is measured up to %s m/s. Fix: slow it." % [name, _n(fastest), _n(LevelSlide.MAX_SPEED)], at, null, ids))
		if at > plan.finish_at - LevelSlide.FINISH_ROOM:
			ok = false
			out.append(_f(false, "%s, %s m before the finish: an off_map starts %s m or more before the finish. Fix: move `at` back to %s m or earlier." % [
				name, _n0(plan.finish_at - at), _n0(LevelSlide.FINISH_ROOM), _n0(plan.finish_at - LevelSlide.FINISH_ROOM)], at, null, ids))
		var a := at - LevelSlide.SIDE_BEFORE
		var z := at + OFF_TRAVEL + LevelSlide.SIDE_AFTER
		for what: String in LevelSlide._beside(plan, side_word, a, z):
			ok = false
			out.append(_f(false, "%s: %s on the %s side within its travel (%s to %s m), where it leaves the road: the off_map side is not clear. Fix: move the off_map or that feature." % [
				name, what, side_word, _n0(a), _n0(z)], at, null, ids))
		if ok:
			out.append(_f(true, "%s to the %s: %s s of signal on Standard, on a straight, nothing beside the road there; it clears the edge in %s s over %s m." % [
				name, side_word, _n(warn), _n(OFF_CLEAR_TIME), _n0(OFF_TRAVEL)], at, null, ids))
	elif ok:
		out.append(_f(true, "%s: %s s of signal on Standard, %s m/s sideways." % [name, _n(warn), _n(float(RATE.get(type, 2.4)))], at, null, ids))
	return out

# ---- the game --------------------------------------------------------------------------------

## LevelRun._sync_bodies, after its orders: from a move's signal until it is
## in its lane the body carries indicators and a lit strip on that side.
static func run_signal(run: LevelRun, v: Dictionary, body: Vehicle) -> void:
	if body == null or not v.has(STATE):
		return
	var now := run.sim.time
	var live := ""
	var dir := 0.0
	var all: Dictionary = v[STATE]
	for key: String in all:
		var st: Dictionary = all[key]
		if st.has("past") or not st.has("t0"):
			continue
		var t0 := float(st.t0)
		var t1 := float(st.t1)
		if now >= t0 - float(st.warn) - 0.05 and now <= t1 + 0.2:
			live = key
			dir = float(st.dir)
		elif st.has("t2") and st.has("came_back") and now <= float(st.t3) + 0.2:
			live = key + "b"
			dir = -float(st.dir)
	var shown := String(body.get_meta("side_signal", ""))
	if shown == live:
		return
	for n: Node in body.get_children():
		if n.name == "SideSignal" or n.name == "SideStrip":
			n.queue_free()
	body.set_meta("side_signal", live)
	if live == "" or dir == 0.0:
		return
	body.add_child(Indicator.make(body, dir))
	if not v.has(OFF):          # an off_map's strip is LevelSlide's
		var strip := LevelSlide.Strip.make(body, dir)
		strip.name = "SideStrip"
		body.add_child(strip)

## Amber indicators on one side: lamps at its front and rear corners and a
## row along its roof edge (readable from a roof), blinking.
class Indicator extends Node3D:
	const COLOR := Color(1.0, 0.6, 0.05)
	const HZ := 2.0
	var _lamps: Array[MeshInstance3D] = []
	var _t := 0.0

	static func make(body: Vehicle, dir: float) -> Indicator:
		var ind := Indicator.new()
		ind.name = "SideSignal"
		var mat := StandardMaterial3D.new()
		mat.albedo_color = COLOR
		mat.emission_enabled = true
		mat.emission = COLOR
		mat.emission_energy_multiplier = 7.0
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var box := body.hull.aabb
		var x := (box.end.x if dir > 0.0 else box.position.x) + dir * 0.06
		var spots: Array[Vector3] = [Vector3(x, box.position.y + 1.2, box.position.z + 0.2), Vector3(x, box.position.y + 1.2, box.end.z - 0.2)]
		var top: Dictionary = body.riding_top()
		var y := body.hull.top_height((float(top.x0) + float(top.x1)) * 0.5, (float(top.z0) + float(top.z1)) * 0.5, false) + 0.2
		var edge := (float(top.x1) if dir > 0.0 else float(top.x0)) + dir * 0.1
		for z: float in [float(top.z0) + 0.3, (float(top.z0) + float(top.z1)) * 0.5, float(top.z1) - 0.3]:
			spots.append(Vector3(edge, y, z))
		for i in spots.size():
			var size := Vector3(0.2, 0.3, 0.5) if i < 2 else Vector3(0.25, 0.25, 0.9)
			var lamp := FleetLights.lens(spots[i], size, mat)
			ind.add_child(lamp)
			ind._lamps.append(lamp)
		return ind

	func _process(delta: float) -> void:
		_t += delta
		var on := SignalPalette.blink(_t, HZ, 0.55)
		for l in _lamps:
			l.visible = on

## LevelCrossRun.slide_openings: where an off_map leaves the road the dressing
## leaves its side open, as for a slide. {flow, sigma, s0, s1}.
static func openings(run: LevelRun) -> Array:
	var out: Array = []
	if run.plan == null or not has_off_map(run.plan):
		return out
	for f: Dictionary in run.plan.flows:
		var longest := 0.0
		for k: Variant in f.get("kinds", []):
			longest = maxf(longest, float(LevelCatalog.vehicle(String(k)).get("length", 12.0)))
		for b: Dictionary in f.get("behaviours", []):
			if String(b.type) == "off_map":
				out.append({"flow": String(f.id), "sigma": side_dir(String(b.side)), "s0": float(b.at) - LevelSlide.SIDE_BEFORE, "s1": float(b.at) + OFF_TRAVEL + longest})
	return out

# ---- the bot ----------------------------------------------------------------------------------

## BotWorld._add_car: the windows (seconds from now) in which its roof moves
## sideways, from the signals it shows.
static func bot_read(car: Dictionary, pv: Dictionary, clock: float) -> void:
	if not pv.has(STATE):
		return
	var mv: Array = []
	for key: String in pv[STATE]:
		var st: Dictionary = pv[STATE][key]
		if st.has("past") or String(st.get("type", "")) == "off_map" or st.has("done"):
			continue
		mv.append([float(st.t0) - clock, float(st.t1) - clock])
		if st.has("t2"):
			mv.append([float(st.t2) - clock, float(st.t3) - clock])
	if not mv.is_empty():
		car.moves = mv

## LevelBot._unsafe: a landing at t_land (seconds from now) on a roof that is
## moving sideways then is refused.
static func bot_unsafe(c: Dictionary, t_land: float) -> String:
	for w: Array in c.get("moves", []):
		if float(w[0]) < t_land + BOT_AFTER and float(w[1]) > t_land - BOT_BEFORE:
			return "it moves sideways at the landing (%.1f to %.1f s)" % [float(w[0]), float(w[1])]
	return ""

# ---- the map ----------------------------------------------------------------------------------

## The flow's words on the map (LevelMap).
static func words(b: Dictionary) -> String:
	var warn := MapStyle.secs(float(b.get("warn", WARN.get(String(b.type), 1.0))))
	match String(b.type):
		"off_map":
			return "goes off the map to the %s at %s (signal %s)" % [b.side, MapStyle.metres(float(b.at)), warn]
		"swerve_round":
			return "swerves round to the %s at %s and back (signal %s)" % [b.side, MapStyle.metres(float(b.at)), warn]
		"swerve":
			var back := " and back at %s" % MapStyle.metres(float(b.back_at)) if float(b.get("back_at", -1.0)) >= 0.0 else ""
			return "swerves to %s at %s%s (signal %s)" % [MapStyle.lane_name(int(b.to_lane)), MapStyle.metres(float(b.at)), back, warn]
	return "%s to %s at %s (signal %s)" % [String(b.type).replace("_", " "), MapStyle.lane_name(int(b.to_lane)), MapStyle.metres(float(b.at)), warn]

## The log's line for a signal, a move or an off_map ("" for any other entry).
static func log_line(m: LevelMap, e: Dictionary) -> String:
	var t := float(e.t)
	var why := String(e.get("why", ""))
	match String(e.what):
		"move":
			return "%.1f s\tMoves sideways: %s, %s (in its lane at %s)" % [t, m.vehicle_words(String(e.id), t), why, MapStyle.secs(float(e.get("until", t)))]
		OFF:
			return "%.1f s\tLeaves the road: %s %s, off the map at %s" % [t, m.vehicle_words(String(e.id), t), why, MapStyle.secs(float(e.get("until", t)))]
		"signal":
			if why.begins_with("goes off the map") or why.contains(" to lane "):
				return "%.1f s\tSignals: %s %s, from %s" % [t, m.vehicle_words(String(e.id), t), why, MapStyle.secs(float(e.get("until", t)))]
	return ""

## A moment's picture during each off_map of the live plan in the three-star window (MapMoments.choose).
static func moments(plan: LevelPlan, add: Callable) -> void:
	if not has_off_map(plan):
		return
	var live := plan.live_trace()
	for e: Dictionary in live.log:
		if String(e.what) != OFF:
			continue
		var t := float(e.t) + 0.5
		var v: Dictionary = live.frame_at(t).by_id.get(String(e.id), {})
		if v.is_empty():
			continue
		var r := plan.ref_s(t)
		if float(v.s) >= r - MapMoments.BEHIND + 5.0 and float(v.s) <= r + MapMoments.AHEAD - 5.0:
			add.call(snappedf(t, 0.1), "hazard", "%s goes off the map" % e.id)

## On the straightened road (MapStrip._row): at each move's `at`, in its
## flow's lane, an arrow to its target lane (an off_map: off the road), with
## the signal time.
static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float) -> void:
	for f: Dictionary in strip.plan.flows:
		for b: Dictionary in f.behaviours:
			if not is_move(b):
				continue
			var at := float(b.at)
			if at < s0 or at > s1:
				continue
			var type := String(b.type)
			var lane := lane_before(f, b)
			var speed := maxf(float(f.get("speed", 18.0)), 1.0)
			var y0 := strip.y_of_lane(float(lane), road_top)
			var x0 := strip.x_of(at, s0)
			var y1: float
			var run_len := 0.0
			if type == "off_map":
				var dir := side_dir(String(b.side))
				y1 = strip.y_of_lane(0.5 if dir < 0.0 else float(strip.plan.lanes) + 0.5, road_top) + dir * (MapStrip.BAND - 3.0)
				run_len = OFF_TRAVEL
			else:
				var to := target_lane(b, lane)
				y1 = strip.y_of_lane(float(to), road_top)
				run_len = absf(float(to - lane)) * LevelCatalog.LANE_WIDTH / float(RATE.get(type, 2.4)) * speed
			var x1 := strip.x_of(minf(at + run_len, s1), s0)
			var color := MapStyle.PROBLEM if type == "off_map" or type == "cut_in" else String(MapStyle.STATE.warn)
			var id := "move-%s-%s-%s" % [MapSvg.safe_id(String(f.id)), type, roundi(at)]
			strip.svg.open(id)
			strip.svg.circle(x0, y0, 3.2, color, "#ffffff", 1.0)
			var mx := x0 + (x1 - x0) * 0.55
			strip.svg.path("M %s %s Q %s %s %s %s" % [MapSvg.n(x0), MapSvg.n(y0), MapSvg.n(mx), MapSvg.n(y0), MapSvg.n(x1), MapSvg.n(y1)], "none", color, 2.0)
			var tip := Vector2(x1, y1)
			var back := (Vector2(mx, y0) - tip).normalized()
			var across := Vector2(-back.y, back.x)
			strip.svg.polygon(PackedVector2Array([tip, tip + back * 7.0 + across * 3.5, tip + back * 7.0 - across * 3.5]), color)
			var label := {"lane_change": "lane", "cut_in": "cut-in", "swerve": "swerve", "swerve_round": "round", "off_map": "off map"}[type] as String
			strip.svg.text(x0 + 5.0, y0 - 6.0, "%s %s" % [label, MapStyle.secs(float(b.get("warn", WARN.get(type, 1.0))))], 11.0, color, "start", true)
			strip.svg.close()

# ---- words ------------------------------------------------------------------------------------

static func _f(ok: bool, text: String, at: Variant = null, t: Variant = null, ids: Array = []) -> Dictionary:
	return {"ok": ok, "text": text, "at": null if at == null else snappedf(float(at), 0.1),
		"t": null if t == null else snappedf(float(t), 0.1), "ids": ids}

static func _n(x: float) -> String:
	return LevelDef.tidy(str(snappedf(x, 0.01)))

static func _n0(x: float) -> String:
	return LevelDef.tidy(str(snappedf(x, 1.0)))
