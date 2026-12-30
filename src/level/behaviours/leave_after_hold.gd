## Leave after the hold (level rule 2 "Nothing lasts"): a
## moving vehicle that carries the runner starts to leave. Its roof time adds
## up while the runner stands on it (and is not reset when they step off); at
## LevelCatalog.HOLD_TIME (by difficulty) it signals for
## LevelCatalog.LEAVE_SIGNAL seconds and then leaves the way its flow says,
## for good. The level word, the data check, the plan's motion, the route
## search's standing budget, the validator, the running level, the bot and the
## map all read it from here; the shared files call in with one line each.
##
## Which levels: those that say b.rules("build3") (active()). The World 1 and
## World 2 levels of build 2 do not, and nothing of this touches them.
##
## Which vehicles (holdable()): every vehicle of a flow on the main road or an
## upper road while it drives, wherever it is in the level. Not a parked one, a
## fixed structure, a wreck, a vehicle on an on-ramp or an exit lane, oncoming
## traffic, cross traffic (its road ends: LevelCrossing), a slider or a truck
## in the air off a kicker: their roofs do not count and they do not leave
## this way (the rules worker's validator holds standing on them to the hold time).
##
## The word: b.flow(..).leaves(mode := "swerve_off", settings := {}) then
## .only([..]) or .every(n, offset) like every behaviour (and through a
## cluster, which forwards it). Without the word a holdable vehicle leaves by
## DEFAULT. Data: {type: "leaves", mode, side, exit}.
##   swerve_off  {side: out|left|right} it steers off the road over that edge
##               (out: the nearer edge; on an upper road, away from the main
##               road) and falls. The default.
##   exit        {exit: id} it moves out to that exit's lane and leaves by it
##               (the take_exit machinery's lane, nose and drop); fired where
##               it is not inside the exit's approach (LevelSim.EXIT_APPROACH
##               before the nose to the nose), it swerves off instead, to
##               `side` when that is left or right, else to the exit's side.
##               Write it for a cluster that is in the approach whenever it can
##               carry a rider (the validator checks the swerve elsewhere).
##   brake       it brakes hard (BRAKE_DECEL) to a stand and is a wreck there; the
##               drivers behind see its lights from the signal on and stop.
##   tip         it rolls over onto its side (TIP_SPIN) and is a wreck.
##   road_end    it drives on and goes off the road at the next gap ahead; with
##               no gap ahead it swerves off to the nearer edge instead.
##
## THE FAMILY CONTRACT (design notes): two plan-vehicle keys
## any behaviour may set, read by the routes, the bot and the level run:
##   roof_until  (ROOF_UNTIL) plan time from which the vehicle's roof is not a
##               place to stand: the route search loses a rider still on it at
##               that time and refuses a landing that comes down at or after
##               it; the bot does not land on it or stay on it past then
##               (car.doom_in). Hold sets it at the signal: the leave moment.
##   order       (ORDER) {warn_t, t, move, dir, exit?, why}: the level run warns
##               the body from warn_t (Vehicle.warn: horn; the level's hazard
##               lights, whose "doomed" mark the bot reads; LevelSlide.Strip,
##               the lit strip a slide uses; both indicators through the hazard
##               flag) and at t gives it `move` once (swerve_off, exit, brake,
##               tip, road_end), and the plan moves the plan vehicle by the same
##               move from t (step()). A behaviour that sets ORDER in the plan
##               gets all of that without new hooks.
##
## The plan stays independent of the runner. The plan of the map, the
## validator and the restart formations never has a rider, so it never has a
## hold leave. At run time the level's own live LevelSim (a clone of the
## section's formation) takes the order: run_step() adds roof time to the plan
## vehicle under the runner each plan step and starts the order at the hold.
## A restart places a fresh clone of the formation, so roof times, signals
## and leavers of the attempt before are gone: a restart is identical every
## time. Once the move starts the plan vehicle is the leaver's, as a slider is
## LevelSlide's: it leads nobody in the plan (`off` on a swerve or an exit),
## the level run gives its body no other order, never releases it to rails and
## never makes a new body for it; the plan reads the body back while it has
## one (it is `held`) and moves it itself when it has none. It is gone from the
## plan when it is past the paved edge (swerve_off), at the exit's end (exit),
## at the gap (road_end, LevelSim's own gap rule), or it stays as a wreck in
## its lane (brake, tip: the lane behind stops, LevelSim._caution). Its body
## then falls on its own (swerve_off, road_end: Traffic frees it 60 m down;
## run_keeps_going()), or is removed with the exit's traffic. A runner still on
## it when the roof goes falls with it (kill_depth), is carried off by the exit
## (the exit's own failure), or is thrown off the wreck (brake, tip).
##
## The route search (LevelRoutes.search, ride(), landing_refused(), carry()):
## a per-route budget per roof. A route may stand on one roof at most HOLD +
## SIGNAL seconds in all (its visits add up); a roof whose time on the route
## reached HOLD has left for the rest of that route. Two arrivals on one roof
## keep the search's rule of the earlier one.
##
## The validator (findings()): a leave must be safe whenever it fires. For
## every holdable vehicle of the live plan and each restart formation, every
## SAMPLE seconds while it is between the start and the finish: a swerve's
## path off the road (its lane outward, its body and SWEEP_MARGIN along the
## road for the time it takes to clear the edge) holds no other vehicle and no
## exit lane, on-ramp, upper road or crossing on that side; a brake leaves the
## driver behind room to stop; a road end has a gap ahead; an exit is fired
## inside its approach (else it is a swerve, checked as one).
class_name LevelHold
extends RefCounted

const TYPE := "leaves"
const MODES := ["swerve_off", "exit", "brake", "tip", "road_end"]
const SIDES := ["out", "left", "right"]
const DEFAULT := {"type": TYPE, "mode": "swerve_off", "side": "out"}
## The level rule tag that switches the hold on (b.rules(RULE)).
const RULE := "build3"
## The family's plan keys (see the header).
const ROOF_UNTIL := "roof_until"
const ORDER := "order"
## Hold's own keys on a live plan vehicle: seconds the runner stood on it, and
## that its move has started.
const ROOF := "roof"
const LEAVING := "hold_leaving"
## m/s sideways a swerve takes the plan's vehicle and the body's driver off its line.
const SWERVE_RATE := 3.5
## Metres past the paved edge (beyond half the vehicle's width) where a swerver is off the road.
const CLEAR_MARGIN := 0.5
## m/s2 of a brake leave (plan and body).
const BRAKE_DECEL := 7.0
## Under this speed a braking leaver stands.
const STAND := 0.4
## A tip: rad/s of roll given to the body, and seconds from the move to the plan's wreck.
const TIP_SPIN := 2.2
const TIP_WRECK := 0.6
## A leaver is gone from the plan this long after its move at the latest.
const MAX_LEAVE := 8.0
## A runner still on a braking leaver when it stands, or on a tipping one, is thrown back and up.
const THROW_BACK := 3.0
const THROW_UP := 4.5
## The validator looks every SAMPLE seconds and adds SWEEP_MARGIN metres at each end of a swerver's body.
const SAMPLE := 0.5
const SWEEP_MARGIN := 4.0
## The drivers behind a brake leaver brake at LevelSim.CAUTION_BRAKE from the
## signal and stop LevelSim.CAUTION_STOP short; this much more is the margin.
const BRAKE_ROOM := 2.0
const MOVE_WORDS := {"swerve_off": "swerves off", "exit": "takes the exit", "brake": "brakes to a wreck",
	"tip": "tips over", "road_end": "drives off the road end"}

# ---- the rule, the numbers and the word --------------------------------------------------

## Whether a level has the hold: it says b.rules("build3"). Takes a LevelPlan or a LevelDef.
static func active(p: Object) -> bool:
	if p is LevelPlan:
		if not p.has_meta("hold_on"):         # kept on the plan: the route search asks every frame
			p.set_meta("hold_on", active((p as LevelPlan).def))
		return bool(p.get_meta("hold_on"))
	var def := p as LevelDef
	if def == null:
		return false
	var tag: Variant = def.data.get("rules", "")
	return (tag is Array and (tag as Array).has(RULE)) or (tag is String and tag == RULE)      # LevelRules.word stores the tag

## Seconds on one roof before it signals, on the plan's difficulty.
static func hold_time(plan: LevelPlan) -> float:
	if plan.difficulty == LevelCatalog.EXTREME:
		return float(plan.def.data.get("extreme_hold", LevelCatalog.HOLD_TIME.extreme))
	return float(LevelCatalog.HOLD_TIME.get(plan.difficulty, LevelCatalog.HOLD_TIME.standard))

## Seconds a route may stand on one roof in all: the hold and the signal (INF without the hold).
static func budget(plan: LevelPlan) -> float:
	return hold_time(plan) + LevelCatalog.LEAVE_SIGNAL if active(plan) else INF

## Whether this vehicle (of a LevelSim or a LevelTrace frame) counts roof time and leaves.
static func holdable(v: Dictionary) -> bool:
	return not (v.has("fixture") or v.has("parked") or bool(v.get("wreck", false)) or bool(v.get("off", false)) or v.has("on")
		or v.has(LevelCrossing.KEY) or v.has("prop") or v.has(LevelSlide.SLIDING) or v.has("air") or v.has("fly") or v.has(LEAVING)
		or v.has(LevelLift.STATION))       # parked up a lift bridge: its roof lasts until the lamps run out (level_lift.gd)

## The behaviour LevelBuilder.FlowPart.leaves() adds.
static func behaviour(mode: String, settings: Dictionary) -> Dictionary:
	var b := {"type": TYPE, "mode": mode}
	for key: String in settings:
		b[key] = settings[key]
	return b

## What is wrong with one `leaves` behaviour of flow `f` (LevelDef.check).
static func check(def: LevelDef, f: Dictionary, b: Dictionary, out: Array[String]) -> void:
	var what := "flow '%s' leaves" % f.get("id", "")
	var mode := String(b.get("mode", "swerve_off"))
	if not MODES.has(mode):
		out.append("%s: mode '%s' is not one of %s" % [what, mode, ", ".join(MODES)])
		return
	if b.has("side") and not SIDES.has(String(b.side)):
		out.append("%s: side '%s' is out, left or right" % [what, b.side])
	if mode == "exit" and def.find_road("exits", String(b.get("exit", ""))).is_empty():
		out.append("%s: mode exit names exit '%s', which the road does not have (settings {\"exit\": id})" % [what, b.get("exit", "")])
	if mode != "exit" and String(b.get("exit", "")) != "":
		out.append("%s: an exit is a setting of mode exit, not of %s" % [what, mode])
	if float(f.get("speed", 0.0)) < 0.0:
		out.append("%s: oncoming traffic does not take the hold's leave" % what)

## The leave a vehicle of flow `flow_id` with number `k` takes: its flow's last
## `leaves` behaviour that selects it, else DEFAULT.
static func leave_of(plan: LevelPlan, flow_id: String, k: int) -> Dictionary:
	var f := _flow(plan, flow_id)
	var pick: Dictionary = DEFAULT
	for b: Dictionary in f.get("behaviours", []):
		if String(b.type) == TYPE and LevelSim._selected(b, k):
			pick = b
	return pick

## Half a vehicle's length (a LevelSim vehicle has it; a trace snapshot has its kind).
static func _half(v: Dictionary) -> float:
	return float(v.get("half", float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5))

static func _flow(plan: LevelPlan, flow_id: String) -> Dictionary:
	if not plan.has_meta("hold_flows"):
		var by := {}
		for f: Dictionary in plan.flows:
			by[String(f.id)] = f
		plan.set_meta("hold_flows", by)
	return (plan.get_meta("hold_flows") as Dictionary).get(flow_id, {})

## The road a vehicle is on: [its middle's offset right of the main driving line, half its paved width].
static func _road_of(plan: LevelPlan, v: Dictionary) -> Array:
	if v.has("up"):
		var u := plan.def.upper_road(String(v.up))
		return [u.centre, float(u.lanes) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER]
	return [0.0, float(plan.lanes) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER]

## +1 to the right, -1 to the left: where a swerve of leave `b` goes from where `v` is.
static func side_dir(plan: LevelPlan, v: Dictionary, b: Dictionary) -> float:
	match String(b.get("side", "out")):
		"left":
			return -1.0
		"right":
			return 1.0
	if b.has("exit") and String(b.get("mode", "")) == "exit":
		return 1.0 if String(plan.def.find_road("exits", String(b.exit)).get("side", "right")) == "right" else -1.0
	if v.has("up"):
		return plan.def.upper_road(String(v.up)).side_sign      # away from the main road
	var lane := plan.def.lane_at(float(v.side))
	return -1.0 if lane - 1 < plan.lanes - lane else 1.0       # the nearer edge; the middle of an odd road goes right

## Metres sideways a swerver at `side` has left to go until it is off its road.
static func to_clear(plan: LevelPlan, v: Dictionary, dir: float) -> float:
	var r := _road_of(plan, v)
	var width := float(LevelCatalog.VEHICLES[String(v.kind)].width)
	return maxf(float(r[1]) + width * 0.5 + CLEAR_MARGIN - (float(v.side) - float(r[0])) * dir, 0.0)

# ---- the plan at run time ----------------------------------------------------------------------

## LevelRun.tick, each plan step before the plan moves: a plan step of roof
## time for the vehicle the runner stands on, and its order at the hold; then
## the countdown on that roof and the HUD (LevelHoldCue, hold_cue.gd).
static func run_step(run: LevelRun, player: Player) -> void:
	_add_roof(run, player)
	if run.sim != null:
		LevelHoldCue.follow(run, player)

static func _add_roof(run: LevelRun, player: Player) -> void:
	if run.sim == null or player == null or not is_instance_valid(player) or not player.alive or not active(run.plan):
		return
	if not player.on_ground or not (player.ground is Vehicle):
		return
	var v := run.sim.find(String((player.ground as Node).get_meta("plan_id", "")))
	if v.is_empty() or not holdable(v) or v.has(ORDER):
		return
	v[ROOF] = float(v.get(ROOF, 0.0)) + LevelPlan.DT
	if float(v[ROOF]) + 0.001 >= hold_time(run.plan):
		start(run.sim, v, leave_of(run.plan, String(v.flow), int(v.k)), "held %s s" % _n(float(v[ROOF])))

## The order for leave `b`: signal from now, the move LEAVE_SIGNAL seconds on.
## Its roof is gone from then (ROOF_UNTIL). Logged "signal".
static func start(sim: LevelSim, v: Dictionary, b: Dictionary, why: String) -> void:
	var mode := String(b.get("mode", "swerve_off"))
	var t := sim.time + LevelCatalog.LEAVE_SIGNAL
	var o := {"warn_t": sim.time, "t": t, "move": mode, "dir": side_dir(sim.plan, v, b), "why": why}
	if mode == "exit":
		o.exit = String(b.exit)
	v[ORDER] = o
	v[ROOF_UNTIL] = t
	var g := next_gap(sim.plan, float(v.s) + _half(v)) if mode == "road_end" and not v.has("up") else {}
	if not g.is_empty():         # it drives on to the road end: its roof lasts until the gap
		v[ROOF_UNTIL] = maxf(t, sim.time + (float(g.from) - float(v.s) - _half(v)) / maxf(float(v.v), 1.0))
	if mode == "brake" or mode == "tip":
		v.doom_stop = true          # the drivers behind see its lights and stop short (LevelSim._caution)
	sim.log.append({"t": sim.time, "what": "signal", "id": v.id, "why": "%s: %s at %s s" % [why, MOVE_WORDS[mode], _n(t)], "until": t})

## LevelSim.step, for every vehicle before its driver: true when the order's
## move has it (its own motion, not a driver's). Before the move it drives on.
static func step(sim: LevelSim, v: Dictionary, dt: float) -> bool:
	if not v.has(ORDER):
		return false
	var o: Dictionary = v[ORDER]
	if not v.has(LEAVING):
		if sim.time + LevelPlan.DT * 0.5 < float(o.t):
			return false
		_begin(sim, v, o)
	match String(o.move):
		"swerve_off":
			if not v.has("held"):
				v.s = float(v.s) + float(v.v) * dt
				v.side = float(v.side) + float(o.dir) * SWERVE_RATE * dt
			if to_clear(sim.plan, v, float(o.dir)) <= 0.0 or sim.time >= float(o.t) + MAX_LEAVE:
				v.gone = "swerved off the road (%s)" % o.why
		"exit":
			var e: Dictionary = sim._exits[String(o.exit)]
			v.side_target = sim.side_lane(String(e.side))
			if not v.has("held"):
				v.s = float(v.s) + float(v.v) * dt
				v.side = move_toward(float(v.side), float(v.side_target), SWERVE_RATE * dt)
			if float(v.s) >= float(e.at):
				v.off = true            # past the nose, as the take_exit machinery has it
				v.leaving = String(e.id)
			if float(v.s) >= float(e.at) + float(e.get("length", 30.0)) or sim.time >= float(o.t) + MAX_LEAVE * 2.0:
				v.gone = "left by exit %s (%s)" % [e.id, o.why]
		"brake":
			if not v.has("held"):
				v.v = maxf(float(v.v) - BRAKE_DECEL * dt, 0.0)
				v.s = float(v.s) + float(v.v) * dt
			if float(v.v) <= STAND and not bool(v.wreck):
				sim._wreck(v, "braked to a stand (%s)" % o.why)
		"tip":
			if not v.has("held"):
				v.v = maxf(float(v.v) - LevelSim.BRAKE * dt, 0.0)
				v.s = float(v.s) + float(v.v) * dt
			if sim.time + LevelPlan.DT * 0.5 >= float(o.t) + TIP_WRECK and not bool(v.wreck):
				sim._wreck(v, "tipped over (%s)" % o.why)
		"road_end":
			# It drives on. LevelSim's gap rule takes it off the plan's rails; with
			# a body (held, which the rule skips) it is gone when its middle is over the gap.
			if v.has("held") and o.has("gap_from") and float(v.s) >= float(o.gap_from):
				v.gone = "fell into gap %s (%s)" % [o.gap, o.why]
			return false
	return true

static func _begin(sim: LevelSim, v: Dictionary, o: Dictionary) -> void:
	v[LEAVING] = true
	var front := float(v.s) + _half(v)
	if String(o.move) == "exit":
		var e: Dictionary = sim._exits.get(String(o.get("exit", "")), {})
		if e.is_empty() or v.has("up") or front < float(e.at) - LevelSim.EXIT_APPROACH or float(v.s) >= float(e.at):
			o.move = "swerve_off"      # not inside the exit's approach: it swerves off (to `side`, else the exit's side)
			o.why = String(o.why) + ", no exit in reach"
	if String(o.move) == "road_end":
		var g := next_gap(sim.plan, front)
		if g.is_empty() or v.has("up"):
			o.move = "swerve_off"
			o.dir = side_dir(sim.plan, v, DEFAULT)
			o.why = String(o.why) + ", no road end ahead"
		else:
			v[ROOF_UNTIL] = sim.time + maxf(float(g.from) - front, 0.0) / maxf(float(v.v), 1.0)
			o.gap = String(g.id)
			o.gap_from = float(g.from)
	if String(o.move) == "swerve_off":
		v.off = true                # not a place to stand, it finishes nothing and leads nobody in the plan
	v.erase("side_target")
	sim.log.append({"t": sim.time, "what": "leave", "id": v.id, "why": "%s (%s)" % [MOVE_WORDS[String(o.move)], o.why]})

## The first gap of the main road whose near edge is ahead of `front` (and before the plan's end).
static func next_gap(plan: LevelPlan, front: float) -> Dictionary:
	var best := {}
	for g: Dictionary in plan.def.data.road.gaps:
		if plan.lift != null and plan.lift.covers(g):
			continue          # a lift bridge's leaf is road
		if float(g.from) > front and float(g.from) < plan.hi and (best.is_empty() or float(g.from) < float(best.from)):
			best = g
	return best

## What a trace keeps of it (LevelTrace._grab): the family keys and whether it is leaving.
static func snap(v: Dictionary, s: Dictionary) -> void:
	if v.has(ROOF_UNTIL):
		s[ROOF_UNTIL] = v[ROOF_UNTIL]
	if v.has(LEAVING):
		s[LEAVING] = true

# ---- the routes --------------------------------------------------------------------------------

## LevelRoutes.search, for a rider's state `st` on `v` in this frame: adds the
## frame to its roof time and says whether the rider is lost (st.hold_end says
## why): the roof's budget on this route ran out, or the roof is gone (ROOF_UNTIL).
static func ride(plan: LevelPlan, st: Dictionary, id: String, v: Dictionary, frame: Dictionary, dt: float) -> bool:
	if v.has(ROOF_UNTIL) and float(frame.t) + 0.001 >= float(v[ROOF_UNTIL]):
		st.hold_end = "%s: its roof was gone at %s s with the runner on it" % [id, _n(float(v[ROOF_UNTIL]))]
		return true
	if not active(plan) or not holdable(v):
		return false
	st.stood = float(st.get("stood", 0.0)) + dt
	if float(st.stood) > budget(plan) + 0.001:
		st.hold_end = "%s left at %s s with the runner on it: stood %s s on it (the hold %s s, then %s s of signal)" % [
			id, _n(float(frame.t)), _n(float(st.stood) - dt), _n(hold_time(plan)), _n(LevelCatalog.LEAVE_SIGNAL)]
		return true
	return false

## LevelRoutes.search, a transfer from `id` (state `st`) to `b` in this frame
## with window `w`: refused when b's roof is gone by the landing, or b has
## already used up its hold on this route.
static func landing_refused(plan: LevelPlan, st: Dictionary, b: Dictionary, frame: Dictionary, w: Dictionary) -> bool:
	if b.has(ROOF_UNTIL) and float(frame.t) + float(w.air) >= float(b[ROOF_UNTIL]):
		return true
	if not active(plan) or not holdable(b):
		return false
	var used: Dictionary = st.get("used", {})
	return float(used.get(String(b.id), 0.0)) + 0.001 >= hold_time(plan)

## LevelRoutes.search, the new state `to` of a transfer off `id`: the roof
## times of its route so far, and its own roof time to start from.
static func carry(st: Dictionary, id: String, to: Dictionary, to_id: String) -> void:
	if not st.has("stood") and not st.has("used"):
		return                      # no roof time on this route (a level without the hold)
	var used: Dictionary = (st.get("used", {}) as Dictionary).duplicate()
	if float(st.get("stood", 0.0)) > 0.0:
		used[id] = float(st.stood)
	to.used = used
	to.stood = float(used.get(to_id, 0.0))

# ---- the validator -----------------------------------------------------------------------------

## Every hold finding (LevelValidator._traffic): none for a level without the hold.
static func findings(plan: LevelPlan, traces: Array) -> Array:
	var out: Array = []
	if not active(plan):
		return out
	var bad := 0
	var looked := 0
	var seen := {}
	var modes := {}
	for pair: Array in traces:
		var tr: LevelTrace = pair[1]
		var every := maxi(roundi(SAMPLE / tr.dt), 1)
		var i := 0
		while i < tr.frames.size():
			var frame: Dictionary = tr.frames[i]
			for v: Dictionary in frame.vehicles:
				if not holdable(v) or float(v.s) < plan.start_at or float(v.s) > plan.finish_at:
					continue
				looked += 1
				var b := leave_of(plan, String(v.flow), int(v.k))
				modes[String(b.get("mode", "swerve_off"))] = true
				var f := _fire(plan, frame, v, b)
				if f.is_empty():
					continue
				var key := "%s|%s|%s" % [v.flow, f.key, pair[0]]
				if seen.has(key):
					continue
				seen[key] = true
				bad += 1
				out.append(_f(false, "In %s, at %s s: %s" % [pair[0], _n(float(frame.t)), f.text], v.s, frame.t, f.ids))
			i += every
	var hold := hold_time(plan)
	if bad == 0:
		out.append(_f(true, "Nothing lasts: on %s a moving roof carries the runner %s s, signals %s s and leaves (%s); every leave is safe wherever it fires (%d looks at holdable vehicles every %s s in the live plan and the restart formations)." % [
			plan.difficulty, _n(hold), _n(LevelCatalog.LEAVE_SIGNAL), ", ".join(modes.keys()) if not modes.is_empty() else "no holdable vehicle", looked, _n(SAMPLE)]))
	return out

## What is wrong with `v` leaving by `b` from this frame ({} when nothing):
## {key, text, ids}.
static func _fire(plan: LevelPlan, frame: Dictionary, v: Dictionary, b: Dictionary) -> Dictionary:
	var mode := String(b.get("mode", "swerve_off"))
	var front := float(v.s) + _half(v)
	var id := String(v.id)
	if mode == "exit":
		var e := plan.def.find_road("exits", String(b.get("exit", "")))
		if not e.is_empty() and not v.has("up") and front >= float(e.at) - LevelSim.EXIT_APPROACH and float(v.s) < float(e.at):
			return {}               # inside the exit's approach: it moves out and leaves by the exit
		mode = "swerve_off"         # elsewhere it swerves off (to `side`, else the exit's side)
	if mode == "road_end":
		if not next_gap(plan, front).is_empty() and not v.has("up"):
			return {}
		b = DEFAULT
		mode = "swerve_off"
		if not v.has("up") and next_gap(plan, front).is_empty():
			return {"key": "road_end", "ids": [id],
				"text": "%s (flow '%s') leaves by road_end at %s m but no road gap lies ahead of it, so it would swerve off instead. Fix: put a gap ahead of where its riders stand, or choose another mode." % [id, v.flow, _n0(float(v.s))]}
	if mode == "brake":
		return _brake_room(plan, frame, v)
	if mode == "tip":
		return _brake_room(plan, frame, v)
	return _sweep(plan, frame, v, b)

## A swerve from where `v` is now: what lies on its way off the road.
static func _sweep(plan: LevelPlan, frame: Dictionary, v: Dictionary, b: Dictionary) -> Dictionary:
	var dir := side_dir(plan, v, b)
	var word := "right" if dir > 0.0 else "left"
	var clear := to_clear(plan, v, dir) / SWERVE_RATE + 1.0       # the body trails the plan by about a second
	var half := _half(v) + SWEEP_MARGIN
	var travel := maxf(float(v.v), 0.0) * clear
	var id := String(v.id)
	if not v.has("up"):
		var beside := LevelSlide._beside(plan, word, float(v.s) - half, float(v.s) + travel + half)
		if not beside.is_empty():
			return {"key": "beside:" + beside[0], "ids": [id],
				"text": "%s (flow '%s') would swerve off to the %s at %s m, where %s runs beside the road. Fix: .leaves(\"swerve_off\", {\"side\": \"%s\"}) or another mode for this flow, or move it." % [
					id, v.flow, word, _n0(float(v.s)), beside[0], "left" if dir > 0.0 else "right"]}
	var me := float(v.side) * dir
	for o: Dictionary in frame.vehicles:
		if String(o.id) == id or (o.has("up") != v.has("up")):
			continue
		var bo := LevelCrossing.body(o)
		var o_far := maxf(float(bo.l0) * dir, float(bo.l1) * dir)
		if o_far <= me + LevelCatalog.LANE_WIDTH * 0.5:
			continue                # not outside it (its own lane, or the other way)
		for n in 5:
			var u := clear * float(n) / 4.0
			var vs := float(v.s) + maxf(float(v.v), 0.0) * u
			var os := float(o.s) + float(o.v) * u
			if absf(os - vs) < half + _half(o):
				return {"key": "hits:" + String(o.flow), "ids": [id, String(o.id)],
					"text": "%s (flow '%s') would swerve off to the %s at %s m across %s, which is beside it then. A leave fires whenever a rider's hold runs out, so its way off the road must always be clear. Fix: .leaves(\"swerve_off\", {\"side\": \"%s\"}) (or brake or tip), or keep the lanes to its %s clear." % [
						id, v.flow, word, _n0(float(v.s)), o.id, "left" if dir > 0.0 else "right", word]}
	return {}

## A brake (or a tip): the driver behind in its lane sees the lights from the
## signal and must stop short of where it will stand.
static func _brake_room(plan: LevelPlan, frame: Dictionary, v: Dictionary) -> Dictionary:
	var behind := {}
	for o: Dictionary in frame.vehicles:
		if String(o.id) == String(v.id) or bool(o.off) or o.has(LevelCrossing.KEY) or absf(float(o.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE:
			continue
		if o.has("up") != v.has("up") or float(o.s) >= float(v.s):
			continue
		if behind.is_empty() or float(o.s) > float(behind.s):
			behind = o
	if behind.is_empty():
		return {}
	var vl := maxf(float(v.v), 0.0)
	var vf := maxf(float(behind.v), 0.0)
	var gap := float(v.s) - _half(v) - float(behind.s) - _half(behind)
	var room := gap + vl * LevelCatalog.LEAVE_SIGNAL + vl * vl / (2.0 * BRAKE_DECEL)
	var need := vf * vf / (2.0 * LevelSim.CAUTION_BRAKE) + LevelSim.CAUTION_STOP + BRAKE_ROOM
	if room >= need:
		return {}
	return {"key": "brake:" + String(behind.flow), "ids": [String(v.id), String(behind.id)],
		"text": "%s (flow '%s') would brake to a stand at %s m with %s %s m behind it at %s m/s: it needs %s m to stop and has %s m. Fix: a wider gap behind it, or another mode." % [
			v.id, v.flow, _n0(float(v.s)), behind.id, _n0(gap), _n(vf), _n0(need), _n0(room)]}

# ---- the game ----------------------------------------------------------------------------------

## LevelRun._sync_bodies, first for every plan vehicle: true when its move has
## started and the level run must leave it alone (no other orders, no new body,
## no release to rails). Its body, if it has one, gets the move once.
static func run_order(run: LevelRun, v: Dictionary, body: Vehicle) -> bool:
	if not v.has(ORDER) or not v.has(LEAVING):
		return false
	var o: Dictionary = v[ORDER]
	var move := String(o.move)
	if body == null:
		return move != "road_end"       # no body: the plan moves it; never a new one
	if not body.has_meta("hold_move"):
		run_signal(run, v, body)
		body.set_meta("hold_move", move)
		var dir := float(o.dir)
		match move:
			"swerve_off":
				# Far past its own road's edge (an upper road's body steers on that road's own line).
				body.pull_over((float(_road_of(run.plan, v)[1]) + body.hull.aabb.size.x + 6.0) * dir, SWERVE_RATE)
				_through_dressing(run, body)
			"brake":
				body.brake = BRAKE_DECEL
			"tip":
				body.on_rails = false
				body.angular_velocity += body.global_transform.basis.z * (-dir * TIP_SPIN)
				body.linear_velocity += Vector3.UP * 1.5
				_throw_rider(run, body)
		_sound(body, move)
	match move:
		"exit":
			if v.has("side_target") and body.lane_target != float(v.side_target):
				body.pull_over(float(v.side_target), SWERVE_RATE)
			if v.has("leaving"):
				body.set_meta("leaving", String(v.leaving))       # carried off by the exit: the exit's own failure
		"brake":
			body.cruise_speed = 0.0
			if body.speed <= STAND and not body.is_wreck:
				body.crash(0.4 * float(o.dir))
				_throw_rider(run, body)
		"road_end":
			body.hazard = true
			return false            # the level run's orders go on: it drives to the gap
	if bool(v.wreck) and not body.is_wreck:
		body.wreck("hold")          # the plan wrecked it (a tip's moment)
	body.hazard = true              # Traffic keeps it off rails
	if (float(v.s) - run.player_s < -LevelRun.FAR_BEHIND) and not run._under_runner(body):
		run._release(v, body)       # a wreck left behind: off the plan's roads like any
	return true

## LevelRun._sync_bodies, after its orders: from the order's warn_t the body is
## warned once (the horn), flashes the level's hazard lights (their "doomed"
## mark holds the move's time, which the bot reads) and carries the lit strip.
static func run_signal(run: LevelRun, v: Dictionary, body: Vehicle) -> void:
	if not v.has(ORDER) or body == null:
		return
	var o: Dictionary = v[ORDER]
	if not body.has_meta("hold_warned"):
		body.set_meta("hold_warned", run.sim.time)
		body.hazard = false
		body.warn()                         # its `warned` signal: the horn (GameSounds); warn() sets `hazard`
		if not body.has_meta("doomed"):
			run._hazard_lights(body, float(o.t))
		body.add_child(LevelSlide.Strip.make(body, float(o.dir)))
	body.hazard = true

## LevelRun._sync_bodies, for a body whose plan vehicle is gone: a swerver or
## a road-end leaver goes on falling (Traffic frees it far below the road).
static func run_keeps_going(body: Vehicle) -> bool:
	return ["swerve_off", "road_end"].has(String(body.get_meta("hold_move", "")))

## A swerver goes through the dressed world's edge barriers and anything else
## the look stands beside the road (where a hold leave fires is not known
## before the run, so the look cannot open the edge for it as it does for a
## slide): its body and its wheel rays leave the dressing's solid and top
## bodies out. The road and everything of the level itself still hold it.
static func _through_dressing(run: LevelRun, body: Vehicle) -> void:
	var tree := run.get_tree()
	if tree == null:
		return
	var skip: Array[RID] = []
	for name: String in ["DressingSolid", "DressingTops"]:
		for n: Node in tree.root.find_children(name, "StaticBody3D", true, false):
			body.add_collision_exception_with(n)
			skip.append((n as StaticBody3D).get_rid())
	if not skip.is_empty():
		body._ray.exclude = skip

static func _throw_rider(run: LevelRun, body: Vehicle) -> void:
	var p: Player = run._player
	if p == null or not is_instance_valid(p) or not p.alive or p.ground != body:
		return
	var back := run.road.path.forward(body.s)
	p.throw(-back * THROW_BACK + Vector3.UP * THROW_UP, body)

static func _sound(body: Vehicle, move: String) -> void:
	var audio := Audio.shared()
	if audio != null and (move == "swerve_off" or move == "brake" or move == "tip"):
		audio.play("tyre_squeal", {"follow": body, "owner": body})

# ---- the bot -----------------------------------------------------------------------------------

## BotWorld._add_car: a roof that has signalled is gone at its ROOF_UNTIL
## (doom_in); any holdable roof has `hold_left`, the seconds it still carries a
## runner (from now for the one underfoot, from the landing for another); a
## swerver or an exit leaver is leaving the road.
static func bot_read(car: Dictionary, pv: Dictionary, run: LevelRun) -> void:
	if pv.is_empty() or run.plan == null:
		return
	if pv.has(ROOF_UNTIL):
		car.doom_in = minf(float(car.doom_in), float(pv[ROOF_UNTIL]) - run.clock)
		car.hold_left = float(pv[ROOF_UNTIL]) - run.clock
	elif active(run.plan) and holdable(pv):
		car.hold_left = budget(run.plan) - float(pv.get(ROOF, 0.0))
	if pv.has(LEAVING) and pv.has(ORDER) and ["swerve_off", "exit"].has(String(pv[ORDER].move)):
		car.leaving = true

## LevelBot._must_leave for the roof underfoot: its hold runs out within `prep` seconds.
static func bot_must_leave(car: Dictionary, prep: float) -> String:
	if float(car.get("hold_left", INF)) < prep:
		return "its hold runs out in %.1f s" % float(car.hold_left)
	return ""

## LevelBot._unsafe for a target: it would carry the runner less than `need`
## seconds after the landing (a roof that has signalled is the doom rule's).
static func bot_unsafe(c: Dictionary, need: float) -> String:
	if not c.has("hold_left") or float(c.get("doom_in", INF)) < INF:
		return ""
	if float(c.hold_left) < need:
		return "its hold leaves %.1f s on it" % float(c.hold_left)
	return ""

# ---- the map -----------------------------------------------------------------------------------

## The flow's words on the map (LevelMap).
static func words(b: Dictionary) -> String:
	var mode := String(b.get("mode", "swerve_off"))
	var how := String(MOVE_WORDS.get(mode, mode))
	if mode == "swerve_off":
		how += " to the %s" % ("outer edge" if String(b.get("side", "out")) == "out" else String(b.side))
	elif mode == "exit":
		how = "takes exit '%s'" % b.get("exit", "")
	return "leaves after its hold: %s" % how

## On the straightened road (MapStrip._row), in a level with the hold: at each
## holdable flow's first vehicle as its section starts, an amber ring with the
## hold time and a short arrow that shows the move (off the road to its side,
## a bar for a brake, a turn for a tip, a stop line for a road end).
static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float) -> void:
	if not active(strip.plan):
		return
	var hold := hold_time(strip.plan)
	for f: Dictionary in strip.plan.flows:
		if bool(f.get("parked", false)) or float(f.get("speed", 0.0)) < 0.0 or (f.kinds as Array).is_empty() \
				or bool(LevelCatalog.vehicle(String(f.kinds[0])).get("fixture", false)):
			continue
		var at := float(f.get("front", -INF))
		if at < s0 or at > s1:
			continue
		var b := leave_of(strip.plan, String(f.id), 0)
		var mode := String(b.get("mode", "swerve_off"))
		var lane := int(f.lane)
		var y := strip.y_of_lane(float(lane), road_top)
		var x := strip.x_of(at, s0)
		var probe := {"side": strip.plan.lane_offset(float(lane)), "kind": String(f.kinds[0])}
		if not strip.plan.def.upper_of(lane).is_empty():
			probe.up = String(strip.plan.def.upper_of(lane).id)
		var dir := side_dir(strip.plan, probe, b)
		strip.svg.open("hold-%s" % MapSvg.safe_id(String(f.id)))
		strip.svg.circle(x + 9.0, y, 5.5, "#ffffff", "#e08a00", 1.8)
		strip.svg.path("M %s %s L %s %s L %s %s" % [MapSvg.n(x + 9.0), MapSvg.n(y - 3.5), MapSvg.n(x + 9.0), MapSvg.n(y), MapSvg.n(x + 11.5), MapSvg.n(y + 1.5)],
			"none", "#e08a00", 1.4)
		var tip := Vector2(x + 24.0, y)
		match mode:
			"swerve_off", "exit":
				tip = Vector2(x + 24.0, y + dir * 9.0)
				strip.svg.path("M %s %s Q %s %s %s %s" % [MapSvg.n(x + 15.0), MapSvg.n(y), MapSvg.n(x + 21.0), MapSvg.n(y), MapSvg.n(tip.x), MapSvg.n(tip.y)], "none", "#e08a00", 1.6)
			"brake":
				strip.svg.line(x + 17.0, y - 4.0, x + 17.0, y + 4.0, "#e08a00", 2.2)
			"tip":
				strip.svg.path("M %s %s A 4 4 0 1 1 %s %s" % [MapSvg.n(x + 16.0), MapSvg.n(y), MapSvg.n(x + 22.0), MapSvg.n(y)], "none", "#e08a00", 1.6)
			"road_end":
				strip.svg.line(x + 15.0, y, x + 21.0, y, "#e08a00", 1.6)
				strip.svg.line(x + 22.0, y - 4.0, x + 22.0, y + 4.0, "#e08a00", 2.2)
		strip.svg.text(x + 16.0, y - 6.0, MapStyle.secs(hold), 10.0, "#b06a00", "start", true)
		strip.svg.close()

# ---- words -------------------------------------------------------------------------------------

static func _f(ok: bool, text: String, at: Variant = null, t: Variant = null, ids: Array = []) -> Dictionary:
	return {"ok": ok, "text": text, "at": null if at == null else snappedf(float(at), 0.1),
		"t": null if t == null else snappedf(float(t), 0.1), "ids": ids}

static func _n(x: float) -> String:
	return LevelDef.tidy(str(snappedf(x, 0.01)))

static func _n0(x: float) -> String:
	return LevelDef.tidy(str(snappedf(x, 1.0)))
