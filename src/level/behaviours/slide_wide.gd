## Slide wide: a flow behaviour in which a chosen vehicle
## loses the bend on a sharp turn and slides off the road, over the outside
## edge and off the map. The level word, the plan, the validator, the route
## search, the running level, the map and the bot all read it from here; the
## level system's shared files call in with one line each.
##
## The word: b.flow(..).slide_wide(at, warn := 2.0, dir := 0) then .only([..])
## or .every(n, offset). `at` is metres along the road; `warn` seconds; `dir`
## +1 to the right, -1 to the left, 0 to the outside of the arc at `at`.
## Data: a behaviour {type: "slide_wide", at, warn, dir} like any other.
##
## The plan (LevelSim, through drive() and step()):
##   signal  From `warn` seconds before its front bumper reaches `at` (worked
##           out from the vehicle's speed then, so it holds at any preset) the
##           vehicle carries `slide_t`, the plan time of the slide, and the
##           log has "signal" (why "slides wide at <at>").
##   slide   At slide_t it is logged "slide" and marked `sliding`: it is `off`
##           (not a place to stand, it finishes nothing, it leads nobody) and
##           it leaves its lane outward at a steady sideways rate that takes
##           its whole body past the paved edge in the vehicle's measured
##           clear time for its lane (Vehicle.SLIDE_CLEAR_TIME from the outer
##           lane, SLIDE_CLEAR_TIME_MIDDLE from the one next to it), slowing at
##           what its sliding tyres give (PLAN_DECEL). Its `turn` (the map's
##           measure of a truck turned on the road, as LevelOncoming's
##           broadside has it) is the nose-in angle of the slide.
##   gone    One clear time after slide_t it is gone (log "gone", why "slid
##           wide"). A vehicle the game holds keeps the body's place and
##           speed meanwhile (the game reads them back); it is gone from the
##           plan at the same moment.
## The trace copies slide_t, slide_warn, slide_dir and `sliding` (snap()).
##
## The routes (LevelRoutes): a rider on it when it slides is lost
## (rider_lost(): "slid wide off the road at <t> s"); no jump may land on it
## at or after slide_t, and no runner may be in the air inside a slide's
## swept area while it sweeps, landing there included (flight_hit()).
##
## The validator (LevelValidator._traffic, findings()): the swept area, the
## arc, the warning, the speed, the finish and what stands beside the road.
## The data check (LevelDef.check, check()): its settings and its lane.
##
## The game (LevelRun._sync_bodies, run_slide() and run_signal()): from the
## signal a body is on its wheels, warned (Vehicle.warn: its `warned` signal
## sounds the horn), flashing the level's hazard lights (LevelRun._hazard_lights,
## the doomed vehicle's path: its "doomed" mark holds slide_t, so the bot
## knows) and carrying a lit strip that picks it out (Strip: along the
## outward edge of its deck or roof and across its rear, a chase running
## outward; fleet lenses, no collision); at slide_t its body gets
## Vehicle.slide_wide(dir) once, with a tyre squeal, and is left to the
## physics from then on: no orders, no line, no new body, no wreck. When the
## plan drops it the level run leaves the body to fall (Traffic frees it 60 m
## down; run_keeps_falling()). A runner on it falls with it: kill_depth ends
## the attempt.
##
## The map (MapStrip, MapMoments, LevelMap): a mark at `at` in the flow's
## lane, an arrow curving off the road to the slide's side with the warning
## time (draw_marks()); a moment's picture during each slide (moments()); the
## flow's words (words()).
##
## The bot (BotWorld._add_car, bot_read()): its roof is leaving at slide_t,
## so the bot does not land on it or stay on it past then, and a slider is
## leaving the road.
class_name LevelSlide
extends RefCounted

const TYPE := "slide_wide"
## Plan keys on a vehicle (and its trace snapshot).
const SLIDE_T := "slide_t"
const SLIDING := "sliding"
const DEFAULT_WARN := 2.0
## Where the vehicle's measured bounds hold (tests/vehicle/test_slide.gd).
const MAX_RADIUS := 150.0
const MIN_RADIUS := 45.0
const MAX_SPEED := 27.5
## The bounds were measured with the slide called this far into the arc, and
## the arc running on past the travel.
const ARC_LEAD := 15.0
## A slide must start this far before the finish.
const FINISH_ROOM := 60.0
## m/s2 the plan's slider loses along the road while it slides: the share of
## grip its tyres keep (Vehicle.SLIDE_GRIP) times gravity.
static var PLAN_DECEL := Vehicle.SLIDE_GRIP * float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
## Nose-in angle (degrees off the road's direction) the plan and the map give
## a slider at its full turn, and how long the turn takes to build.
const MAP_TURN_DEG := 15.0
const TURN_TIME := 0.4
## Metres added at each end of the slider's body when the validator asks
## what is in its way (the body and the plan part by this much at most; see
## the run test).
const SWEEP_MARGIN := 4.0
## Metres before `at` and past the travel in which nothing may stand or drive
## beside the road on the slide's side (an exit lane, an on-ramp, an upper
## road, a crossing).
const SIDE_BEFORE := 10.0
const SIDE_AFTER := 20.0

# ---- the word and the data -----------------------------------------------------------------

## The behaviour LevelBuilder.FlowPart.slide_wide() adds. `at` is scaled along
## the road like every place; warn and dir are as written.
static func behaviour(at: float, warn: float, dir: int) -> Dictionary:
	return {"type": TYPE, "at": LevelTuning.along(at), "warn": warn, "dir": dir}

## What is wrong with one slide_wide behaviour of flow `f` (LevelDef.check).
static func check(def: LevelDef, f: Dictionary, b: Dictionary, out: Array[String]) -> void:
	var what := "flow '%s' slide_wide" % f.get("id", "")
	if not b.has("at"):
		return            # the general check reports the missing setting
	var at := float(b.at)
	if at < 0.0 or at > def.road_length():
		out.append("%s: %s m is off the road (0 to %.0f m)" % [what, b.at, def.road_length()])
		return
	if float(b.get("warn", DEFAULT_WARN)) <= 0.0:
		out.append("%s: warn must be above 0 s (the validator wants %s s)" % [what, LevelDef.tidy(str(LevelCatalog.WARN_FORCED_MOVE))])
	var d := int(b.get("dir", 0))
	if not [-1, 0, 1].has(d):
		out.append("%s: dir is -1 (left), 0 (the outside of the arc) or 1 (right), not %s" % [what, b.get("dir")])
		return
	if float(f.get("speed", 0.0)) < 0.0:
		out.append("%s: oncoming traffic does not slide wide" % what)
		return
	var lane := int(f.get("lane", 1))
	if not def.upper_of(lane).is_empty():
		out.append("%s: lane %s is on an upper road; a slide is on the main road" % [what, def.lane_name(lane)])
		return
	var k := curvature(def.road_path(), at)
	if d == 0 and k == 0.0:
		out.append("%s: at %s m the road is straight, so it has no outside to slide to; put `at` on an arc or give dir" % [what, b.at])
		return
	var dir := resolve_dir(def.road_path(), b)
	var outside := lanes_outside(def.lanes(), lane, dir)
	if outside > 1:
		out.append("%s: from lane %d it would cross %d lanes to the %s edge; the vehicle's slide is measured from the outer lane and the one next to it (Vehicle.SLIDE_CLEAR_TIME_MIDDLE)" % [
			what, lane, outside, "right" if dir > 0.0 else "left"])

## The road's curvature at s (1/m, positive turning left; 0 on a straight).
static func curvature(path: RoadPath, s: float) -> float:
	return float(path._piece(s).k)

## +1 to the right, -1 to the left: the behaviour's own dir, or the outside of
## the arc at `at` (a left arc has its outside on the right).
static func resolve_dir(path: RoadPath, b: Dictionary) -> float:
	var d := int(b.get("dir", 0))
	if d != 0:
		return float(signi(d))
	return -1.0 if curvature(path, float(b.at)) < 0.0 else 1.0

## How many lanes of a road of `lanes` lie outside lane `lane` toward `dir`.
static func lanes_outside(lanes: int, lane: int, dir: float) -> int:
	return lanes - lane if dir > 0.0 else lane - 1

## The vehicle's measured clear time and travel along the road for a slide
## with `outside` lanes outside its own.
static func clear_time(outside: int) -> float:
	return Vehicle.SLIDE_CLEAR_TIME if outside <= 0 else Vehicle.SLIDE_CLEAR_TIME_MIDDLE

static func travel(outside: int) -> float:
	return Vehicle.SLIDE_TRAVEL if outside <= 0 else Vehicle.SLIDE_TRAVEL_MIDDLE

# ---- the plan --------------------------------------------------------------------------------

## LevelSim._drive, for each slide_wide behaviour that selects this vehicle:
## the signal, then the slide.
static func drive(sim: LevelSim, v: Dictionary, b: Dictionary) -> void:
	if v.has(SLIDING) or bool(v.wreck) or bool(v.off) or v.has("up") or v.has("on"):
		return
	var at := float(b.at)
	var front := float(v.s) + float(v.half)
	var speed := maxf(float(v.v), 0.0)
	if not v.has(SLIDE_T):
		if v.has("slide_past"):
			return
		if front > at + speed * LevelPlan.DT * 1.5:
			v.slide_past = true      # first seen already past it: its moment was before the plan had it
			return
		if speed <= 0.1 or at - front > speed * float(b.get("warn", DEFAULT_WARN)):
			return
		v[SLIDE_T] = sim.time + maxf(at - front, 0.0) / speed
		v.slide_warn = float(b.get("warn", DEFAULT_WARN))
		v.slide_at = at
		v.slide_dir = resolve_dir(sim.plan.path, b)
		sim.log.append({"t": sim.time, "what": "signal", "id": v.id, "why": "slides wide at %s" % LevelDef.tidy(str(snappedf(at, 0.1))),
			"until": v[SLIDE_T]})
	if sim.time + LevelPlan.DT * 0.5 >= float(v[SLIDE_T]):
		_start(sim, v)

static func _start(sim: LevelSim, v: Dictionary) -> void:
	var dir := float(v.slide_dir)
	var lane := sim.plan.def.lane_at(float(v.side))
	var outside := lanes_outside(sim.plan.lanes, lane, dir)
	var width := float(LevelCatalog.VEHICLES[String(v.kind)].width)
	var paved := float(sim.plan.lanes) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER
	var clear := clear_time(outside)
	v[SLIDING] = true
	v.off = true
	v.slide_from = float(v.side)
	v.slide_lane = lane
	v.slide_end = sim.time + clear
	v.slide_rate = maxf(paved + width * 0.5 + 0.1 - float(v.side) * dir, 0.0) / clear
	v.slide_v0 = float(v.v)
	v.slide_s0 = float(v.s)
	v.turn = 0.0
	v.erase("side_target")
	sim.log.append({"t": sim.time, "what": "slide", "id": v.id, "why": "slides wide off lane %d to the %s" % [lane, "right" if dir > 0.0 else "left"],
		"until": v.slide_end})

## LevelSim.step for a vehicle that is sliding: its own motion, not a driver's.
static func step(sim: LevelSim, v: Dictionary, dt: float) -> void:
	var u := sim.time - (float(v.slide_end) - clear_time(lanes_outside(sim.plan.lanes, int(v.slide_lane), float(v.slide_dir))))
	v.turn = -float(v.slide_dir) * MAP_TURN_DEG / 90.0 * clampf(u / TURN_TIME, 0.0, 1.0)
	if not v.has("held"):
		v.v = maxf(float(v.v) - PLAN_DECEL * dt, 0.0)
		v.s = float(v.s) + float(v.v) * dt
		v.side = float(v.side) + float(v.slide_dir) * float(v.slide_rate) * dt
	if sim.time + LevelPlan.DT * 0.5 >= float(v.slide_end):
		v.gone = "slid wide"

## What a trace keeps of it (LevelTrace._grab).
static func snap(v: Dictionary, s: Dictionary) -> void:
	if not v.has(SLIDE_T):
		return
	s[SLIDE_T] = v[SLIDE_T]
	s.slide_warn = v.slide_warn
	s.slide_dir = v.slide_dir
	s.slide_at = v.slide_at
	if v.has(SLIDING):
		s[SLIDING] = true
		s.slide_lane = v.slide_lane

# ---- the routes ------------------------------------------------------------------------------

## A rider on `v` in this frame is lost when it is sliding ("" when not).
static func rider_lost(id: String, v: Dictionary, frame: Dictionary) -> String:
	if not v.has(SLIDING):
		return ""
	return "%s slid wide off the road at %s s with the runner on it (signal from %s s)" % [id,
		_n(float(v[SLIDE_T])), _n(float(v[SLIDE_T]) - float(v.slide_warn))]

## A jump that takes off at `t` and is `air` seconds in the air lands too late
## on `b`: it slides at or before the landing.
static func late_landing(b: Dictionary, t: float, air: float) -> bool:
	return b.has(SLIDE_T) and t + air >= float(b[SLIDE_T])

## A transfer from `v` to `b` (LevelReach.transfer's window `w`) taken in this
## frame is refused (LevelRoutes): it lands on a slider at or after its slide,
## or the runner is in the air inside a slide's swept area while it sweeps
## (that slider's lane and the lanes outside it, its body and SWEEP_MARGIN at
## each end along the road). The runner's path is taken as a straight line
## from the middle of the top left to the middle of the top landed on.
static func flight_hit(plan: LevelPlan, frame: Dictionary, v: Dictionary, b: Dictionary, w: Dictionary) -> bool:
	if not has_slides(plan):
		return false
	var t := float(frame.t)
	var air := float(w.air)
	if late_landing(b, t, air):
		return true
	var p0 := Vector2(float(v.s) + (float(w.from_top[0]) + float(w.from_top[1])) * 0.5, float(v.side))
	var p1 := Vector2(float(b.s) + float(b.v) * air + (float(w.to_top[0]) + float(w.to_top[1])) * 0.5, float(b.side))
	for o: Dictionary in frame.vehicles:
		if not o.has(SLIDE_T):
			continue
		var clear := clear_time(lanes_outside(plan.lanes, _lane_of(plan, o), float(o.slide_dir)))
		var a := maxf(t, float(o[SLIDE_T]))
		var z := minf(t + air, float(o[SLIDE_T]) + clear)
		if a > z:
			continue
		var dir := float(o.slide_dir)
		var inner := plan.lane_offset(float(_lane_of(plan, o))) * dir - LevelCatalog.LANE_WIDTH * 0.5 - LevelCatalog.CAPSULE_RADIUS
		var half := float(LevelCatalog.VEHICLES[String(o.kind)].length) * 0.5 + SWEEP_MARGIN + LevelCatalog.CAPSULE_RADIUS
		for i in 7:
			var u := lerpf(a, z, float(i) / 6.0)
			var p := p0.lerp(p1, clampf((u - t) / maxf(air, 0.001), 0.0, 1.0))
			var os := float(o.s) + float(o.v) * (u - t)
			if p.y * dir > inner and absf(p.x - os) < half:
				return true
	return false

## Whether any flow of the plan slides (kept on the plan: the route search asks for every jump).
static func has_slides(plan: LevelPlan) -> bool:
	if not plan.has_meta("slides"):
		var any := false
		for f: Dictionary in plan.flows:
			for b: Dictionary in f.behaviours:
				any = any or String(b.type) == TYPE
		plan.set_meta("slides", any)
	return bool(plan.get_meta("slides"))

## The lane a slider slides from (the one it was in at the slide; before it, the one it is in).
static func _lane_of(plan: LevelPlan, o: Dictionary) -> int:
	return int(o.slide_lane) if o.has("slide_lane") else plan.def.lane_at(float(o.side))

# ---- the validator ---------------------------------------------------------------------------

## Every slide's findings (LevelValidator._traffic): in each trace, the swept
## area must be empty; and per behaviour the arc, the warning, the speed, the
## finish and the road's sides.
static func findings(plan: LevelPlan, traces: Array) -> Array:
	var out: Array = []
	var any := false
	for f: Dictionary in plan.flows:
		for b: Dictionary in f.behaviours:
			if String(b.type) != TYPE:
				continue
			any = true
			out.append_array(_static_findings(plan, f, b))
	if not any:
		return out
	var clashes := 0
	var slides := 0
	for pair: Array in traces:
		var tr: LevelTrace = pair[1]
		for e: Dictionary in tr.log:
			if String(e.what) != "slide":
				continue
			slides += 1
			var found := _sweep(plan, tr, String(e.id), float(e.t), String(pair[0]))
			clashes += found.size()
			out.append_array(found)
	if clashes == 0:
		out.append(_f(true, "Every slide's swept area is empty: %d slide%s in the live plan and the restart formations, each sweeping its lane and the lanes outside it for its clear time, %s m added at each end of its body." % [
			slides, "" if slides == 1 else "s", _n(SWEEP_MARGIN)]))
	return out

## The swept area of one slide in one trace: the slider's body (SWEEP_MARGIN
## more at each end) along the road, from its lane's inner line outward, at
## each frame from the slide until its clear time is over. Every other vehicle
## whose body enters it is a finding.
static func _sweep(plan: LevelPlan, tr: LevelTrace, id: String, t0: float, where: String) -> Array:
	var out: Array = []
	var first: Dictionary = tr.frame_at(t0).by_id.get(id, {})
	if first.is_empty():
		return out
	var dir := float(first.slide_dir)
	var lane := plan.def.lane_at(float(first.side))
	var outside := lanes_outside(plan.lanes, lane, dir)
	var clear := clear_time(outside)
	var inner := plan.lane_offset(float(lane)) * dir - LevelCatalog.LANE_WIDTH * 0.5
	var half := float(LevelCatalog.VEHICLES[String(first.kind)].length) * 0.5
	var s0 := float(first.s)
	var last := {}
	var hit := {}
	var i := tr.index_at(t0)
	while i < tr.frames.size() and float(tr.frames[i].t) <= t0 + clear + 0.001:
		var frame: Dictionary = tr.frames[i]
		var me: Dictionary = frame.by_id.get(id, last)
		last = me
		var a := float(me.s) - half - SWEEP_MARGIN
		var z := minf(float(me.s) + half + SWEEP_MARGIN, s0 + half + travel(outside) + SWEEP_MARGIN)
		for o: Dictionary in frame.vehicles:
			if String(o.id) == id or hit.has(o.id):
				continue
			var bo := LevelCrossing.body(o)
			var out_far := maxf(float(bo.l0) * dir, float(bo.l1) * dir)
			if out_far <= inner or float(bo.s1) <= a or float(bo.s0) >= z:
				continue
			hit[o.id] = true
			out.append(_f(false, "In %s, %s slides wide off lane %d at %s s and %s is in its swept area at %s s near %s m (lane %d and outward, %s to %s m along the road): a free collision the level did not write. Fix: keep that lane and the road's %s side clear from %s m to %s m for %s s from the slide, or move the slide." % [
				where, id, lane, _n(t0), o.id, _n(float(frame.t)), _n0(float(o.s)), lane, _n0(a), _n0(z), "right" if dir > 0.0 else "left",
				_n0(s0 - half - SWEEP_MARGIN), _n0(s0 + half + travel(outside) + SWEEP_MARGIN), _n(clear)], o.s, frame.t, [id, String(o.id)]))
		i += 1
	return out

## The rules one behaviour must meet whatever the traffic does.
static func _static_findings(plan: LevelPlan, f: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	var at := float(b.at)
	var name := "Flow '%s' slides wide at %s m" % [f.id, _n0(at)]
	var ids := [String(f.id)]
	var dir := resolve_dir(plan.path, b)
	var side_word := "right" if dir > 0.0 else "left"
	var ok := true
	# The arc: the vehicle's bend model and the slide's measured bounds hold on arcs of 45 to 150 m.
	var p: Dictionary = plan.path._piece(at)
	var k := float(p.k)
	var radius := INF if k == 0.0 else 1.0 / absf(k)
	if radius > MAX_RADIUS:
		ok = false
		out.append(_f(false, "%s, where the road is %s: a slide is placed on an arc of %s m radius or tighter, where the vehicle's bend model and the slide's measured bounds (Vehicle.SLIDE_CLEAR_TIME, SLIDE_TRAVEL) hold; on a straight a slider takes about twice as long to leave. Fix: move `at` onto a sharp arc." % [
			name, "straight" if k == 0.0 else "an arc of %s m radius" % _n0(radius), _n0(MAX_RADIUS)], at, null, ids))
	elif radius < MIN_RADIUS - 0.01:
		ok = false
		out.append(_f(false, "%s on an arc of %s m radius: tighter than %s m, below which the vehicle's bend model and the slide's measured bounds do not hold. Fix: widen the arc to %s m or more." % [
			name, _n0(radius), _n0(MIN_RADIUS), _n0(MIN_RADIUS)], at, null, ids))
	else:
		var into := at - float(p.s0)
		var left := float(p.s0) + float(p.len) - at
		var outside_most := 1 if lanes_outside(plan.lanes, int(f.lane), dir) > 0 else 0
		if into < ARC_LEAD or left < travel(outside_most):
			ok = false
			out.append(_f(false, "%s, %s m into an arc of %s m with %s m of it left: the slide's bounds were measured from %s m into the arc with the arc running on past the travel (%s m). Fix: move `at` so it is %s m or more into the arc and %s m or more before its end." % [
				name, _n0(into), _n0(radius), _n0(left), _n0(ARC_LEAD), _n0(travel(outside_most)), _n0(ARC_LEAD), _n0(travel(outside_most))], at, null, ids))
		if dir * signf(k) > 0.0:
			out.append(_f(true, "%s to the %s, the inside of its arc: allowed (dir is the level's), but the bounds were measured to the outside." % [name, side_word], at, null, ids))
	# The warning: leaving the vehicle is a forced move.
	var warn := float(b.get("warn", DEFAULT_WARN))
	var need := LevelCatalog.WARN_FORCED_MOVE
	if warn + 0.001 < need:
		ok = false
		out.append(_f(false, "%s: only %s s of signal; anyone on it must leave, a forced move, which needs %s s. Fix: .slide_wide(%s, %s) or more." % [
			name, _n(warn), _n(need), _n0(at), _n(need)], at, null, ids))
	# The speed: the slide's bounds were measured up to 27.5 m/s.
	var fastest := float(f.speed) + float(f.get("jitter", {}).get("speed", 0.0))
	if fastest > MAX_SPEED + 0.001:
		ok = false
		out.append(_f(false, "%s: the flow drives at up to %s m/s; the slide's bounds hold up to %s m/s. Fix: slow the flow to %s m/s or less (after the preset's scaling)." % [
			name, _n(fastest), _n(MAX_SPEED), _n(MAX_SPEED)], at, null, ids))
	# The finish.
	if at > plan.finish_at - FINISH_ROOM:
		ok = false
		out.append(_f(false, "%s, %s m before the finish at %s m: a slide starts %s m or more before the finish. Fix: move `at` back to %s m or earlier." % [
			name, _n0(plan.finish_at - at), _n0(plan.finish_at), _n0(FINISH_ROOM), _n0(plan.finish_at - FINISH_ROOM)], at, null, ids))
	# Beside the road on the slide's side.
	var lane := int(f.lane)
	var outside := lanes_outside(plan.lanes, lane, dir)
	var a := at - SIDE_BEFORE
	var z := at + travel(outside) + SIDE_AFTER
	for what: String in _beside(plan, side_word, a, z):
		ok = false
		out.append(_f(false, "%s: %s on the %s side within its travel (%s to %s m), where the slider leaves the road. Fix: move the slide or that feature." % [
			name, what, side_word, _n0(a), _n0(z)], at, null, ids))
	if ok:
		out.append(_f(true, "%s to the %s (an arc of %s m): %s s of signal, up to %s m/s, %s m before the finish, nothing beside the road there; from lane %d it clears the edge in %s s over %s m (the vehicle's measured bounds)." % [
			name, side_word, _n0(radius), _n(warn), _n(fastest), _n0(plan.finish_at - at), lane, _n(clear_time(outside)), _n0(travel(outside))], at, null, ids))
	return out

## Road features beside the road on one side between two distances.
static func _beside(plan: LevelPlan, side: String, a: float, z: float) -> Array[String]:
	var out: Array[String] = []
	var road: Dictionary = plan.def.data.road
	for e: Dictionary in road.get("exits", []):
		if String(e.side) == side and float(e.at) - LevelSim.EXIT_APPROACH < z and float(e.at) + float(e.get("length", 30.0)) > a:
			out.append("exit '%s' (%s m)" % [e.id, _n0(float(e.at))])
	for e: Dictionary in road.get("entries", []):
		if String(e.side) == side and float(e.at) - LevelRun.RAMP_LENGTH < z and float(e.at) + LevelRun.MERGE_LENGTH > a:
			out.append("on-ramp '%s' (%s m)" % [e.id, _n0(float(e.at))])
	var u := plan.def.upper_on(side)
	if not u.is_empty():
		var geo := plan.def.upper_road(String(u.id))
		if geo.from - 40.0 < z and geo.to + LevelSim.UPPER_GONE > a:
			out.append("upper road '%s'" % u.id)
	for c: Dictionary in LevelCrossing.list(plan.def):
		if float(c.at) + LevelCrossing.cross_half(c) > a and float(c.at) - LevelCrossing.cross_half(c) < z:
			out.append("crossing '%s' (%s m)" % [c.id, _n0(float(c.at))])
	return out

# ---- the game --------------------------------------------------------------------------------

## LevelRun._sync_bodies, first for every plan vehicle: true when the slide
## has it and the level run must leave it alone (no orders, no line, no new
## body, no release). Its body, if it has one, gets slide_wide() once.
static func run_slide(run: LevelRun, v: Dictionary, body: Vehicle) -> bool:
	if not v.has(SLIDING):
		return false
	if body != null and not body.sliding:
		run_signal(run, v, body)
		body.slide_wide(float(v.slide_dir))
		var audio := Audio.shared()
		if audio != null:
			audio.play("tyre_squeal", {"follow": body, "owner": body})     # the bend is lost
	return true

## LevelRun._sync_bodies, after its orders: from the signal on a vehicle due to
## slide stays on its wheels, is warned and flashes the level's hazard lights.
static func run_signal(run: LevelRun, v: Dictionary, body: Vehicle) -> void:
	if not v.has(SLIDE_T) or body == null:
		return
	if not body.has_meta("slide_warned"):
		body.set_meta("slide_warned", run.sim.time)
		body.hazard = false
		body.warn()                         # its `warned` signal: the horn (GameSounds); warn() sets `hazard`
		if not body.has_meta("doomed"):
			run._hazard_lights(body, float(v[SLIDE_T]))     # the doomed vehicle's lights; "doomed" holds slide_t
		body.add_child(Strip.make(body, float(v.slide_dir)))
	body.hazard = true                      # Traffic keeps it off rails

## A lit strip that picks a slider out from its neighbours (fleet lenses,
## no collision): along the outward edge of its riding top (the deck or the
## roof the rider stands on) and across its rear at that height, lit in a
## chase that runs across the rear toward the slide's side and on along that
## edge, from the signal until the body is gone.
class Strip extends Node3D:
	const COLOR := Color(1.0, 0.12, 0.3)
	const RATE := 2.0           # chases a second
	const LIT := 0.35           # share of a chase each lamp is lit
	var _lamps: Array[MeshInstance3D] = []
	var _phase: Array[float] = []
	var _t := 0.0

	static func make(body: Vehicle, dir: float) -> Strip:
		var st := Strip.new()
		st.name = "SlideStrip"
		var mat := StandardMaterial3D.new()
		mat.albedo_color = COLOR
		mat.emission_enabled = true
		mat.emission = COLOR
		mat.emission_energy_multiplier = 8.0
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var top: Dictionary = body.riding_top()
		var box := body.hull.aabb
		var y := body.hull.top_height((float(top.x0) + float(top.x1)) * 0.5, (float(top.z0) + float(top.z1)) * 0.5, false) + 0.08
		var rear := box.end.z + 0.05
		var edge := (float(top.x1) if dir > 0.0 else float(top.x0)) + dir * 0.05
		var spots: Array[Vector3] = []
		var n_rear := 6
		for i in n_rear:
			var x := lerpf(box.position.x + 0.15, box.end.x - 0.15, (float(i) + 0.5) / float(n_rear))
			spots.append(Vector3(x, y, rear))
		spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x * dir < b.x * dir)
		var n_side := maxi(roundi((float(top.z1) - float(top.z0)) / 1.2), 3)
		for i in n_side:
			spots.append(Vector3(edge, y, lerpf(float(top.z1), float(top.z0), (float(i) + 0.5) / float(n_side))))
		for i in spots.size():
			var size := Vector3(0.5, 0.12, 0.12) if i < n_rear else Vector3(0.12, 0.12, 0.7)
			var lamp := FleetLights.lens(spots[i], size, mat)
			st.add_child(lamp)
			st._lamps.append(lamp)
			st._phase.append(float(i) / float(spots.size()))
		return st

	func _process(delta: float) -> void:
		_t += delta
		for i in _lamps.size():
			_lamps[i].visible = fposmod(_t * RATE - _phase[i], 1.0) < LIT or fposmod(_t * RATE - _phase[i], 1.0) > 1.0 - 0.02

## LevelRun._sync_bodies, for a body whose plan vehicle is gone: a slider is
## left to fall (Traffic frees it once it is far below the road).
static func run_keeps_falling(body: Vehicle) -> bool:
	return body.sliding

# ---- the bot ----------------------------------------------------------------------------------

## BotWorld._add_car: its roof is leaving at slide_t (the bot does not land on
## it or stay past then), and a slider is leaving the road.
static func bot_read(car: Dictionary, pv: Dictionary, clock: float) -> void:
	if pv.has(SLIDE_T):
		car.doom_in = minf(float(car.doom_in), float(pv[SLIDE_T]) - clock)
	if pv.has(SLIDING) or (car.body != null and (car.body as Vehicle).sliding):
		car.leaving = true

# ---- the map ----------------------------------------------------------------------------------

## The flow's words on the map (LevelMap).
static func words(b: Dictionary) -> String:
	var d := int(b.get("dir", 0))
	return "slides wide at %s (signal %s, %s)" % [MapStyle.metres(float(b.at)), MapStyle.secs(float(b.get("warn", DEFAULT_WARN))),
		"to the outside" if d == 0 else ("to the right" if d > 0 else "to the left")]

## A moment's picture during each slide of the live plan that the three-star
## run's window shows (MapMoments.choose).
static func moments(plan: LevelPlan, add: Callable) -> void:
	var live := plan.live_trace()
	for e: Dictionary in live.log:
		if String(e.what) != "slide":
			continue
		var t := float(e.t) + 0.5
		var v: Dictionary = live.frame_at(t).by_id.get(String(e.id), {})
		if v.is_empty():
			continue
		var r := plan.ref_s(t)
		if float(v.s) >= r - MapMoments.BEHIND + 5.0 and float(v.s) <= r + MapMoments.AHEAD - 5.0:
			add.call(snappedf(t, 0.1), "hazard", "%s slides wide off the road" % e.id)

## On the straightened road (MapStrip._row): at each slide's `at`, in its
## flow's lane, an arrow curving off the road to the slide's side, with the
## signal time.
static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float) -> void:
	for f: Dictionary in strip.plan.flows:
		for b: Dictionary in f.behaviours:
			if String(b.type) != TYPE:
				continue
			var at := float(b.at)
			if at < s0 or at > s1:
				continue
			var dir := resolve_dir(strip.plan.path, b)
			var lane := int(f.lane)
			var outside := lanes_outside(strip.plan.lanes, lane, dir)
			var y0 := strip.y_of_lane(float(lane), road_top)
			var edge := strip.y_of_lane(0.5 if dir < 0.0 else float(strip.plan.lanes) + 0.5, road_top)
			var y1 := edge + dir * (MapStrip.BAND - 3.0)
			var x0 := strip.x_of(at, s0)
			var x1 := strip.x_of(minf(at + travel(outside), s1), s0)
			var id := "slide-%s-%s" % [MapSvg.safe_id(String(f.id)), roundi(at)]
			strip.svg.open(id)
			strip.svg.circle(x0, y0, 3.2, MapStyle.PROBLEM, "#ffffff", 1.0)
			var mx := x0 + (x1 - x0) * 0.55
			strip.svg.path("M %s %s Q %s %s %s %s" % [MapSvg.n(x0), MapSvg.n(y0), MapSvg.n(mx), MapSvg.n(y0), MapSvg.n(x1), MapSvg.n(y1)],
				"none", MapStyle.PROBLEM, 2.2)
			# The arrowhead points along the curve's last stretch (from its control point to its end).
			var tip := Vector2(x1, y1)
			var back := (Vector2(mx, y0) - tip).normalized()
			var across := Vector2(-back.y, back.x)
			strip.svg.polygon(PackedVector2Array([tip, tip + back * 8.0 + across * 4.0, tip + back * 8.0 - across * 4.0]), MapStyle.PROBLEM)
			var label := "slide %s" % MapStyle.secs(float(b.get("warn", DEFAULT_WARN)))
			strip.svg.text(x0 + 5.0, y0 - dir * 6.0 + (3.0 if dir < 0.0 else 0.0), label, 11.0, MapStyle.PROBLEM, "start", true)
			strip.svg.close()

# ---- words ------------------------------------------------------------------------------------

static func _f(ok: bool, text: String, at: Variant = null, t: Variant = null, ids: Array = []) -> Dictionary:
	return {"ok": ok, "text": text, "at": null if at == null else snappedf(float(at), 0.1),
		"t": null if t == null else snappedf(float(t), 0.1), "ids": ids}

static func _n(x: float) -> String:
	return LevelDef.tidy(str(snappedf(x, 0.01)))

static func _n0(x: float) -> String:
	return LevelDef.tidy(str(snappedf(x, 1.0)))
