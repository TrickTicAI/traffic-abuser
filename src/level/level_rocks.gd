## Boulders in the plan (hazard type `falling_object`): when each one lands,
## where, what it hits and what it leaves. Everything here is plan arithmetic
## on a LevelSim, so the map, the validator, the bot and the running game read
## one truth; the hazard node (hazards/falling_object.gd) only shows it.
##
## A boulder is released `warn` seconds before each of its impacts (an event's
## fire, or a turn of its cycle): `rattle` seconds of pebbles and dust at the
## release point on the cliff, then it falls the rest of the warning. From the
## release a lit ring and a shadow sit on its target. Three ways to aim it:
##
##   chute     no `target`, no `roll`: it lands on lane `lanes[0]` at `at`.
##   latched   `target` names one plan vehicle ("flow#k", chosen when the level
##             loads): it lands on that vehicle wherever it is at the impact,
##             and in the game it leads it, so the ring stays on that roof.
##             `target` "runner": the vehicle is chosen when an event fires it,
##             from where the runner is: the roof the runner stands on (`ahead`
##             0), or the first vehicle in the runner's lane whose rear is
##             `ahead` metres or more in front of the runner. Never a fuel
##             tanker. The plan's own runner has no roof and no lane: there it
##             is the vehicle of lane `lanes[0]` at (or `ahead` of) its place.
##   rolling   `roll` m/s (the Big One): it lands on the right shoulder at `at`
##             and rolls left across every lane on a fixed line, then off the
##             road on the far side.
##
## At the impact: a vehicle whose body is within the rock's radius of the
## impact point is wrecked (a fuel tanker then starts the common fuse,
## LevelFire); a runner on it dies; a runner whose vehicle's middle is within
## THROW metres is thrown (9 m/s out, 5 up). A rolling rock wrecks every vehicle
## it meets. What stays (`stays` 1): a chute's rock lies in its lane as a plan
## vehicle of kind "boulder" (a deadly prop, one per chute: later rocks of the
## same chute land on it); a latched rock lies on the wreck it hit (`rock` on
## that vehicle). Both are deadly to touch.
##
## Traffic and what the rocks leave: a flow with the `go_round` behaviour
## moves to a neighbouring lane with room before a rock or a wreck in its
## lane and comes back past it; with no room it stops short of it. It keeps
## off a chute's lit ring.
##
## The state lives on the simulation as `sim.rocks`:
##   impacts  the impacts of the last step: [{id, hazard, s, side, r, t}]
##   rolling  rolling rocks on the road: [{id, hazard, s, side, v, r, t0}]
##   targets  a "runner" boulder's vehicle, chosen at its last fire: hazard id -> vehicle id
class_name LevelRocks
extends RefCounted

const TYPE := "falling_object"
## A runner whose vehicle's middle is this close to an impact is thrown (m), at these speeds (m/s).
const THROW := 5.0
const THROW_OUT := 9.0
const THROW_UP := 5.0
## Where boulders come from: the cliff's edge, this high over the road and this far right of the outer lane's middle.
const CLIFF_HEIGHT := 32.0
const CLIFF_SIDE := 10.0
## A rolling rock lands this far right of the outer lane's middle (the shoulder)...
const SHOULDER := 4.0
## ...and is gone this far left of the inner lane's middle.
const ROLL_GONE := 6.0
## go_round: how far ahead a driver looks (seconds at its speed, plus metres), the
## least time it needs to pull out at speed, how far past the obstacle it comes back,
## how far short of it it stops when it cannot get round, and how hard it brakes.
const LOOK_TIME := 4.0
const LOOK_EXTRA := 20.0
const PULL_OUT := 1.2
const BACK_AFTER := 6.0
const STOP_SHORT := 4.0
const STOP_BRAKE := 8.0
const SWERVE_RATE := 2.4
## A vehicle a boulder hits is knocked sideways off the nearer edge of the road
## (the right one from the middle lane), braking as any wreck does, its rock on
## it: it goes over the edge this far outside the outer lane's middle, sideways
## at this speed, and is gone. So a hit leaves no wreck in the lanes and
## traffic flows on. A fuel tanker is not knocked aside: it stays and its common fuse runs (LevelFire).
const SHOVE_TO := 4.6
const SHOVE_RATE := 8.0
## Drivers see a ring and a rattling cliff: from the release of a latched
## boulder until it lands, the vehicle following its target in the same lane
## (within HOLD_RANGE) drops back to HOLD_BACK of the target's speed, so it can
## stop behind the wreck (the ones behind it follow it as usual).
const HOLD_BACK := 0.8
const HOLD_RANGE := 60.0

## The `target` that means "chosen from the runner when fired".
const RUNNER := "runner"

static func fresh() -> Dictionary:
	return {"impacts": [], "rolling": [], "targets": {}}

static func is_rock(h: Dictionary) -> bool:
	return String(h.type) == TYPE

## A setting of a boulder: the level's value, else the catalog's default.
static func param(h: Dictionary, name: String) -> Variant:
	var params: Dictionary = h.get("params", {})
	return params[name] if params.has(name) else LevelCatalog.HAZARDS[TYPE].params[name]

static func radius(h: Dictionary) -> float:
	return float(param(h, "size")) * 0.5

## The vehicle a latched boulder is on: its `target`, or for a "runner" one
## the vehicle chosen at its last fire ("" before that).
static func target(sim: LevelSim, h: Dictionary) -> String:
	var t := String(param(h, "target"))
	if t != RUNNER:
		return t
	return String((sim.rocks.get("targets", {}) as Dictionary).get(String(h.id), "")) if sim != null else ""

## An event fired boulder `h` (LevelSim._act): a "runner" boulder picks its vehicle now.
static func fired(sim: LevelSim, h: Dictionary) -> void:
	if not is_rock(h) or String(param(h, "target")) != RUNNER:
		return
	var vid := _pick(sim, h)
	if not sim.rocks.has("targets"):
		sim.rocks.targets = {}
	sim.rocks.targets[String(h.id)] = vid
	sim.log.append({"t": sim.time, "what": "ring", "id": String(h.id), "why": "on %s" % (vid if vid != "" else "nothing: no vehicle there")})

static func _pick(sim: LevelSim, h: Dictionary) -> String:
	var ahead := float(param(h, "ahead"))
	if ahead <= 0.0 and sim.player_on != "":
		var on := sim.find(sim.player_on)
		if _takes_ring(on):
			return sim.player_on
	var lane := sim.player_lane if sim.player_lane > 0 else (int(h.lanes[0]) if not (h.lanes as Array).is_empty() else 1)
	var best := {}
	var best_d := INF
	for v: Dictionary in sim.vehicles:
		if not _takes_ring(v) or sim.plan.def.lane_at(float(v.side)) != lane:
			continue
		var d := 0.0
		if ahead > 0.0:
			d = float(v.s) - float(v.half) - sim.player_s - ahead
			if d < 0.0:
				continue
		else:
			d = maxf(absf(float(v.s) - sim.player_s) - float(v.half), 0.0)
		if d < best_d:
			best_d = d
			best = v
	return String(best.get("id", ""))

static func _takes_ring(v: Dictionary) -> bool:
	return not v.is_empty() and not bool(v.wreck) and not bool(v.off) and not v.has("gone") and not v.has("up") \
		and not v.has("prop") and not v.has("fixture") and not v.has("parked") and not LevelFire.is_fuel(v) \
		and String(v.kind) != "boulder"

## "chute", "latched" or "rolling".
static func aim(h: Dictionary) -> String:
	if String(param(h, "target")) != "":
		return "latched"
	return "rolling" if float(param(h, "roll")) > 0.0 else "chute"

## Seconds from the release to the impact, and of that the rattle.
static func warning(h: Dictionary) -> float:
	return float(h.warn)

static func rattle(h: Dictionary) -> float:
	return minf(float(param(h, "rattle")), float(h.warn))

## The impacts of boulder `h` on the hazards' clock in (t0, t1]: [[time, key]].
## An event's fire lands `warn` later ("f<i>"); a turn of its cycle lands at
## the start of its active time ("c<k>").
static func impacts_between(sim: LevelSim, h: Dictionary, t0: float, t1: float) -> Array:
	var out: Array = []
	var st: Dictionary = sim.hazard_switch(String(h.id))
	var fires: Array = st.get("fires", [])
	for i in fires.size():
		var t := float(fires[i]) + float(h.warn)
		if t > t0 + 0.0001 and t <= t1 + 0.0001:
			out.append([t, "f%d" % i])
	var period := float(h.period)
	if bool(st.get("on", false)) and period > 0.0:
		var k0 := maxi(ceili((t0 + 0.0001 - float(h.phase)) / period), 0)
		var k1 := floori((t1 + 0.0001 - float(h.phase)) / period)
		for k in range(k0, k1 + 1):
			out.append([float(h.phase) + float(k) * period, "c%d" % k])
	return out

# ---- the plan -------------------------------------------------------------------------

## One step of the plan, after the vehicles have moved and before fire: the
## boulders that land in this step, and the rolling ones.
static func step(sim: LevelSim, dt: float) -> void:
	sim.rocks.impacts = []
	var now := sim.hazard_time()
	for h: Dictionary in sim.plan.hazards:
		if not is_rock(h):
			continue
		for imp: Array in impacts_between(sim, h, now - dt, now):
			_impact(sim, h, String(imp[1]))
	_roll(sim, dt)
	_slide(sim, dt)

static func _impact(sim: LevelSim, h: Dictionary, key: String) -> void:
	var r := radius(h)
	var id := "%s.%s" % [h.id, key]
	var at := Vector2(float(h.at), sim.plan.lane_offset(float(h.lanes[0])) if not (h.lanes as Array).is_empty() else 0.0)
	match aim(h):
		"rolling":
			var side := sim.plan.lane_offset(float(sim.plan.lanes)) + SHOULDER
			sim.rocks.rolling.append({"id": id, "hazard": String(h.id), "s": float(h.at), "side": side, "v": float(param(h, "roll")), "r": r, "t0": sim.time})
			sim.log.append({"t": sim.time, "what": "impact", "id": id, "why": "boulder %s lands on the shoulder and rolls" % h.id, "s": float(h.at), "side": side})
			sim.rocks.impacts.append({"id": id, "hazard": String(h.id), "s": float(h.at), "side": side, "r": r, "t": sim.time})
			return
		"latched":
			var v := sim.find(target(sim, h))
			if not v.is_empty() and not v.has("gone"):
				at = LevelFire.place(sim, v)
	sim.rocks.impacts.append({"id": id, "hazard": String(h.id), "s": at.x, "side": at.y, "r": r, "t": sim.time})
	var hit := ""
	for o: Dictionary in sim.vehicles:
		if o.has("gone") or o.has("up") or o.has("fixture") or o.has("prop") or bool(o.off):
			continue
		var hw := float(LevelCatalog.VEHICLES[String(o.kind)].width) * 0.5
		if LevelFire.body_distance(at, LevelFire.place(sim, o), float(o.half), hw) <= r:
			sim._wreck(o, "hit by boulder %s" % h.id)
			_shove(sim, o)
			if aim(h) == "latched" and String(o.id) == target(sim, h):
				o.rock = String(h.id)
			hit = String(o.id) if hit == "" else hit
	sim.log.append({"t": sim.time, "what": "impact", "id": id, "why": "boulder %s%s" % [h.id, " hits %s" % hit if hit != "" else " lands in the lane"], "s": at.x, "side": at.y})
	if aim(h) == "chute" and int(param(h, "stays")) != 0:
		var rid := "%s.rock" % h.id
		if sim.find(rid).is_empty():
			sim.vehicles.append({"id": rid, "flow": "", "k": 0, "kind": "boulder", "s": at.x, "side": at.y, "lane": int(h.lanes[0]),
				"home": int(h.lanes[0]), "v": 0.0, "base_speed": 0.0, "cruise": 0.0, "half": r, "wreck": true, "wreck_t": sim.time,
				"why": "landed", "keep": 0.0, "off": false, "prop": true, "hazard": String(h.id)})
			sim.log.append({"t": sim.time, "what": "landed", "id": rid, "why": "hazard %s" % h.id})

## Knock a wreck off the road: over the nearer edge (`toward` -1 left, 1 right,
## 0 the nearer). One in a middle lane stays where it is (it would cross a lane
## of traffic): the drivers behind stop or go round it.
static func _shove(sim: LevelSim, o: Dictionary, toward := 0.0) -> void:
	var lane := sim.plan.def.lane_at(float(o.side))
	if toward == 0.0 and lane > 1 and lane < sim.plan.lanes:
		return
	var right := toward > 0.0 or (toward == 0.0 and lane * 2 > sim.plan.lanes)
	if LevelFire.is_fuel(o):
		return
	o.shove = sim.plan.lane_offset(float(sim.plan.lanes)) + SHOVE_TO if right else sim.plan.lane_offset(1.0) - SHOVE_TO

## Wrecks a boulder knocked aside slide off the road's edge and are gone (a
## vehicle the game holds is moved the same way by the boulder's hazard, which
## lets the plan know when it is over the edge).
static func _slide(sim: LevelSim, dt: float) -> void:
	for o: Dictionary in sim.vehicles:
		if o.has("shove") and not o.has("held") and not o.has("gone"):
			o.side = move_toward(float(o.side), float(o.shove), SHOVE_RATE * dt)
			if is_equal_approx(float(o.side), float(o.shove)):
				o.gone = "knocked off the road"

## Rolling rocks move across the road and wreck what they meet; past the inner lane they are gone.
static func _roll(sim: LevelSim, dt: float) -> void:
	var kept: Array = []
	var gone_at := sim.plan.lane_offset(1.0) - ROLL_GONE
	for rr: Dictionary in sim.rocks.rolling:
		rr.side = float(rr.side) - float(rr.v) * dt
		var c := Vector2(float(rr.s), float(rr.side))
		for o: Dictionary in sim.vehicles:
			if bool(o.wreck) or o.has("gone") or o.has("up") or o.has("fixture") or o.has("prop") or bool(o.off):
				continue
			var hw := float(LevelCatalog.VEHICLES[String(o.kind)].width) * 0.5
			if LevelFire.body_distance(c, LevelFire.place(sim, o), float(o.half), hw) <= float(rr.r):
				sim._wreck(o, "hit by boulder %s" % rr.hazard)
				_shove(sim, o)      # off its nearer edge (never across lanes of traffic); the middle lane's stays
		if float(rr.side) < gone_at:
			sim.log.append({"t": sim.time, "what": "rolled_off", "id": rr.id, "why": "off the road on the far side"})
		else:
			kept.append(rr)
	sim.rocks.rolling = kept

## Where a rolling rock is at hazard time `now` (the game's clock runs between
## the plan's steps): Vector3(s, side, radius), or empty when it is not rolling.
static func rolling_at(sim: LevelSim, rock_id: String, now: float) -> Array:
	for rr: Dictionary in sim.rocks.rolling:
		if String(rr.id) == rock_id:
			return [float(rr.s), float(rr.side) - float(rr.v) * (now - sim.hazard_time()), float(rr.r)]
	return []

# ---- traffic round what the rocks leave -----------------------------------------------

## One vehicle, one step (LevelSim.step, after LevelIncidents.drive): a flow
## with `go_round` pulls out round a rock or a wreck in its lane, or stops short.
static func drive(sim: LevelSim, i: int) -> void:
	var v: Dictionary = sim.vehicles[i]
	if bool(v.off) or v.has("up") or v.has("parked") or not v.has("flow") or String(v.flow) == "":
		return
	_hold_back(sim, v)
	var b := _behaviour(sim, v)
	if b.is_empty():
		return
	var rear := float(v.s) - float(v.half)
	if v.has("around"):
		var ar: Dictionary = v.around
		if rear > float(ar.past) and LevelIncidents.has_room(sim, v, int(ar.from)) and _clear(sim, int(ar.from), float(v.s), float(ar.past)):
			v.home = int(ar.from)
			v.lane = int(ar.from)
			v.erase("around")
			sim.log.append({"t": sim.time, "what": "back", "id": v.id, "why": "past the obstacle"})
		return
	var front := float(v.s) + float(v.half)
	var look := maxf(float(v.v), 5.0) * LOOK_TIME + LOOK_EXTRA
	var lane := sim.plan.def.lane_at(float(v.side))
	var o := _obstacle(sim, v, lane, front, look)
	if o.is_empty():
		return
	var dist := float(o.s) - float(o.half) - front
	if dist >= float(v.v) * PULL_OUT:
		var lanes: Array = (b.get("lanes", []) as Array).map(func(x: Variant) -> int: return int(x))
		for to_lane: int in [lane - 1, lane + 1]:
			if to_lane < 1 or to_lane > sim.plan.lanes or (not lanes.is_empty() and not lanes.has(to_lane)):
				continue
			if not LevelIncidents.has_room(sim, v, to_lane) or not _clear(sim, to_lane, float(o.s) - float(o.half) - look, float(o.s) + float(o.half) + BACK_AFTER):
				continue
			v.around = {"from": int(v.home), "past": float(o.s) + float(o.half) + BACK_AFTER}
			v.home = to_lane
			v.lane = to_lane
			v.side_rate = SWERVE_RATE
			sim.log.append({"t": sim.time, "what": "swerve", "id": v.id, "why": "moves to lane %d round %s" % [to_lane, o.id]})
			return
	var allowed := LevelIncidents.stop_speed(dist - STOP_SHORT, STOP_BRAKE)
	if allowed < float(v.cruise):
		v.cruise = allowed
		if not v.has("caution"):
			# Stopping for it, it puts its hazard lights on: the drivers behind stop behind it (LevelSim._caution).
			v.caution = true
			sim.log.append({"t": sim.time, "what": "caution", "id": v.id, "why": "no way round %s" % o.id})

## A driver behind the target of a ring that is about to land backs off (HOLD_BACK).
static func _hold_back(sim: LevelSim, v: Dictionary) -> void:
	var now := sim.hazard_time()
	var lane := sim.plan.def.lane_at(float(v.side))
	for h: Dictionary in sim.plan.hazards:
		if not is_rock(h) or aim(h) != "latched":
			continue
		var tid := target(sim, h)
		if tid == "" or tid == String(v.id):
			continue
		var live := false
		for f: Variant in sim.hazard_switch(String(h.id)).get("fires", []):
			if now >= float(f) and now < float(f) + float(h.warn):
				live = true
		if not live:
			continue
		var t := sim.find(tid)
		if t.is_empty() or bool(t.wreck) or sim.plan.def.lane_at(float(t.side)) != lane:
			continue
		var gap := float(t.s) - float(t.half) - float(v.s) - float(v.half)
		if gap < 0.0 or gap > HOLD_RANGE:
			continue
		# Only the first one behind it: nothing else of its lane between them.
		var between := false
		for o: Dictionary in sim.vehicles:
			if o != v and o != t and float(o.s) > float(v.s) and float(o.s) < float(t.s) and sim.plan.def.lane_at(float(o.side)) == lane:
				between = true
				break
		if not between:
			v.cruise = minf(float(v.cruise), float(t.v) * HOLD_BACK)

static func _behaviour(sim: LevelSim, v: Dictionary) -> Dictionary:
	var f: Dictionary = (sim._flow.get(String(v.flow), {}) as Dictionary).get("flow", {})
	for b: Dictionary in f.get("behaviours", []):
		if String(b.type) == "go_round" and LevelSim._selected(b, int(v.k)):
			return b
	return {}

## The nearest rock or wreck ahead of `front` in `lane` within `look` metres.
static func _obstacle(sim: LevelSim, v: Dictionary, lane: int, front: float, look: float) -> Dictionary:
	var best := {}
	for o: Dictionary in sim.vehicles:
		if o == v or not bool(o.wreck) or o.has("gone") or o.has("up") or o.has("fixture") or bool(o.off) or _aside(sim, o):
			continue
		if sim.plan.def.lane_at(float(o.side)) != lane:
			continue
		var d := float(o.s) - float(o.half) - front
		if d < -1.0 or d > look:
			continue
		if best.is_empty() or float(o.s) < float(best.s):
			best = o
	# A chute's lit ring on the lane ahead: the driver sees where it will land and treats the
	# spot as taken from the release (one who is already on it drives on).
	for h: Dictionary in sim.plan.hazards:
		if not is_rock(h) or aim(h) != "chute" or (h.lanes as Array).is_empty() or int(h.lanes[0]) != lane:
			continue
		if sim.hazard_state(h) != "warn":
			continue
		var r := radius(h)
		var d := float(h.at) - r - front
		if d < -1.0 or d > look:
			continue
		if best.is_empty() or float(h.at) < float(best.s):
			best = {"id": "%s (ring)" % h.id, "s": float(h.at), "half": r}
	return best

## A wreck being knocked off the road: it is out of the lane before the driver
## behind, held back by the ring (HOLD_BACK), gets there. Not in its way.
static func _aside(_sim: LevelSim, o: Dictionary) -> bool:
	return o.has("shove")

## No rock or wreck in `lane` between two distances.
static func _clear(sim: LevelSim, lane: int, from: float, to: float) -> bool:
	for o: Dictionary in sim.vehicles:
		if not bool(o.wreck) or o.has("gone") or o.has("up") or bool(o.off) or _aside(sim, o):
			continue
		if sim.plan.def.lane_at(float(o.side)) == lane and float(o.s) + float(o.half) >= from and float(o.s) - float(o.half) <= to:
			return false
	return true

# ---- traces, routes and the validator -------------------------------------------------

## LevelTrace: the impacts of this step and the rolling rocks, on the frame.
static func grab(sim: LevelSim, frame: Dictionary) -> void:
	if not (sim.rocks.impacts as Array).is_empty():
		frame.impacts = (sim.rocks.impacts as Array).duplicate(true)
	if not (sim.rocks.rolling as Array).is_empty():
		frame.rolling = (sim.rocks.rolling as Array).duplicate(true)

## What a boulder does to a runner standing on trace vehicle `v` in `frame`
## (LevelRoutes.killed_by): "" when nothing. A rock is no place to stand; a
## direct hit kills; a runner who keeps clear of trouble (the safe line) also
## counts a throw as the end of the ride.
static func kills(_plan: LevelPlan, frame: Dictionary, v: Dictionary, spec: Dictionary, runner: Dictionary) -> String:
	if String(v.kind) == "boulder":
		return "on the boulder %s" % v.id
	if v.has("rock"):
		return "under the boulder of %s" % v.rock
	var half := float(spec.length) * 0.5
	var hw := float(spec.width) * 0.5
	var at := Vector2(float(v.s), float(v.get("real_side", v.side)))
	for imp: Dictionary in frame.get("impacts", []):
		var c := Vector2(float(imp.s), float(imp.side))
		if LevelFire.body_distance(c, at, half, hw) <= float(imp.r):
			return "hit by boulder %s" % imp.hazard
		if not bool(runner.get("wrecks", true)) and c.distance_to(at) <= THROW:
			return "thrown by boulder %s" % imp.hazard
	for rr: Dictionary in frame.get("rolling", []):
		if LevelFire.body_distance(Vector2(float(rr.s), float(rr.side)), at, half, hw) <= float(rr.r):
			return "hit by the rolling boulder %s" % rr.hazard
	return ""

## The validator (rule 3): every latched boulder leaves the runner on its
## target a way off before it lands. From the release, a safe-line runner on
## the target must have a transfer (LevelReach, Flow 0, the safe line's
## margins) to a vehicle that is no wreck, lands at least LAND_BEFORE seconds
## before the impact, and is not hit itself for SURVIVE seconds after landing.
const LAND_BEFORE := 0.3
const SURVIVE := 1.0
const REACT := 0.5

static func check(plan: LevelPlan, live: LevelTrace, out: Array) -> void:
	for h: Dictionary in plan.hazards:
		if not is_rock(h) or aim(h) != "latched":
			continue
		var target := String(param(h, "target"))
		var t_imp := -1.0
		for e: Dictionary in live.log:
			if target == RUNNER and e.what == "ring" and String(e.id) == String(h.id):
				target = String(e.why).trim_prefix("on ")
			if e.what == "impact" and String(e.id).begins_with("%s." % h.id):
				t_imp = float(e.t)
				break
		var name := "Boulder '%s' (latched on %s)" % [h.id, target]
		if t_imp < 0.0:
			out.append({"ok": true, "text": "%s: does not land in the live plan (not fired, or its target is gone)." % name, "at": null, "t": null, "ids": [String(h.id)]})
			continue
		var w := escape(plan, live, target, t_imp - float(h.warn), t_imp)
		if bool(w.ok):
			out.append({"ok": true, "text": "%s: ring from %.1f s, impact %.1f s. A safe-line runner on it can leave from %.1f to %.1f s (%s), %.1f s after the ring at the earliest." % [
				name, t_imp - float(h.warn), t_imp, w.first, w.last, w.to, float(w.first) - (t_imp - float(h.warn))],
				"at": snappedf(float(h.at), 0.1), "t": snappedf(t_imp, 0.1), "ids": [String(h.id)]})
		else:
			out.append({"ok": false, "text": "%s: ring from %.1f s, impact %.1f s, and a safe-line runner on %s has no way off before it lands (%s). Fix: put a vehicle within a Flow 0 hop of it (same speed ahead, or alongside a little faster)." % [
				name, t_imp - float(h.warn), t_imp, target, w.why], "at": snappedf(float(h.at), 0.1), "t": snappedf(t_imp, 0.1), "ids": [String(h.id)]})

## The take-off times off `target` between `release` + REACT and the impact
## that reach a safe vehicle: {ok, first, last, to, why}.
static func escape(plan: LevelPlan, trace: LevelTrace, target: String, release: float, impact: float) -> Dictionary:
	var runner := LevelRoutes.safe()
	var res := {"ok": false, "first": INF, "last": -INF, "to": "", "why": "no vehicle in reach"}
	var i0 := trace.index_at(release + REACT)
	var i1 := trace.index_at(impact)
	for i in range(i0, i1 + 1):
		var frame: Dictionary = trace.frames[i]
		var v: Dictionary = frame.by_id.get(target, {})
		if v.is_empty():
			res.why = "%s is not on the road at %.1f s" % [target, frame.t]
			break
		for b: Dictionary in frame.vehicles:
			if String(b.id) == target or bool(b.wreck) or bool(b.off) or absf(float(b.s) - float(v.s)) > LevelRoutes.SEARCH_RANGE:
				continue
			var w := LevelReach.transfer(v, b, float(runner.speed), true, float(runner.margin), float(runner.edge))
			if not bool(w.ok) or float(frame.t) + float(w.air) > impact - LAND_BEFORE:
				continue
			if not _survives(plan, trace, String(b.id), float(frame.t) + float(w.air), runner):
				continue
			res.ok = true
			res.first = minf(float(res.first), float(frame.t))
			res.last = maxf(float(res.last), float(frame.t))
			if res.to == "":
				res.to = "first to %s by %s" % [b.id, w.needs]
			break
	return res

static func _survives(plan: LevelPlan, trace: LevelTrace, id: String, from: float, runner: Dictionary) -> bool:
	for i in range(trace.index_at(from), trace.index_at(from + SURVIVE) + 1):
		var frame: Dictionary = trace.frames[i]
		var b: Dictionary = frame.by_id.get(id, {})
		if b.is_empty() or bool(b.wreck):
			return false
		if LevelRoutes.killed_by(plan, frame, b, LevelCatalog.VEHICLES[String(b.kind)], runner) != "":
			return false
	return true
