## Barrels and loose cargo rolling down the road, the plan
## side: where each one is at any time, what it does to the traffic it meets
## and to the runner, and what the validator, the route search, the bot and
## the map read of it. The game's node is hazards/barrels.gd; the level
## system calls this through LevelRoadHazards (hazards/road_hazards.gd).
##
## The word (written in the documents' units with the builder's words):
##   b.hazard("bz", "barrels").at(400).lanes([2]).warn(1.5)
##       .param("count", 3).param("gap", 7).param("kinds", ["oil", "crate"])
##       .param("approach", 9).starts_off()
##   b.event("e").when_player_passes(150).hazard("bz", "fire")
## Fired, `count` barrels stand in each of its lanes from `at` up the road,
## `gap` metres apart, their lamps flashing (oil and explosive drums: the rim
## lamps; crates: the corner lamps) and chevrons lit on the road ahead, for
## the warning (Easy widens it, Brutal tightens it, never under 1 s from a
## written 1 s or more). Then they roll and bounce head-on down their lanes
## at `approach` m/s, to `to` (0: TRAVEL metres) where they leave the road.
## Kinds cycle over `kinds` barrel by barrel:
##   oil, crate    the first vehicle it meets is wrecked (it brakes to a stand)
##                 and the barrel is smashed
##   explosive     it blows up where it meets a vehicle: the tanker's blast
##                 (LevelCatalog.BLAST, LevelFire's rules and blasts.gd): the
##                 vehicles within its wreck reach are wrecked, the runner
##                 within its kill radius dies, within its throw radius is thrown
## A runner on a vehicle a barrel meets loses the roof then (LevelHold's
## roof_until, foretold LOOKAHEAD seconds ahead, so the route search and the
## bot get off in time). A rolling barrel kills a runner who touches it.
##
## Its state is the plan's (sim.hazard_switch(id).barrels: what each barrel
## met and when), so a restart and every clone replay it identically.
##
## With .param("roof", flow or cluster) and .param("vehicle", n) it is one
## drum strapped on that vehicle's roof instead, that snaps its strap, rocks
## lit for the warning, then rolls across (or along) the roof and falls off
## the far side: LevelRoofDrum (hazards/roof_drum_plan.gd) has its word.
class_name LevelBarrels
extends RefCounted

const TYPE := "barrels"
## The hit state in the hazard's switch dictionary (cloned with the sim).
const STATE := "barrels"
## A vehicle whose roof_until is this hazard's prediction (so it may move it).
const ROOF := "bz_roof"
## The models' sizes (design notes, contract w1/hazard-models-road): a
## drum's radius and its half width across the road (its long axis), a
## crate's half sizes.
const DRUM_R := 0.917
const DRUM_HALF_W := 1.21
const CRATE := Vector3(0.96, 0.77, 0.89)
const KINDS := {"oil": "hz_oil_drum", "explosive": "hz_explosive_drum", "crate": "hz_cargo_crate"}
## Metres it bounces up at most, and the metres of road one bounce takes.
const BOUNCE_LEN := 5.0
## Metres it rolls when the level gives no `to`.
const TRAVEL := 300.0
## Seconds ahead a roof's end is foretold, and how much before the hit it is.
const LOOKAHEAD := 3.0
const ROOF_MARGIN := 0.3
## The validator's: the most barrels in one lane.
const MAX_COUNT := 4

# ---- the data ----------------------------------------------------------------------------------

static func param(h: Dictionary, name: String) -> Variant:
	return (h.get("params", {}) as Dictionary).get(name, LevelCatalog.HAZARDS[TYPE].params[name])

static func roll_speed(h: Dictionary) -> float:
	return maxf(float(param(h, "approach")), 0.5)

static func end_s(h: Dictionary) -> float:
	var to := float(param(h, "to"))
	return to if to > 0.0 and to < float(h.at) else float(h.at) - TRAVEL

## Every barrel of the hazard: [{n, lane, k, kind, s0, side}] (side filled by the caller's plan).
static func barrels(h: Dictionary) -> Array:
	var out: Array = []
	if LevelRoofDrum.on_roof(h):
		return out          # a drum on a roof is not on the road (roof_drum_plan.gd)
	var kinds: Array = param(h, "kinds")
	var count := int(param(h, "count"))
	var gap := float(param(h, "gap"))
	var n := 0
	for k in count:
		for l: Variant in h.lanes:
			out.append({"n": n, "lane": int(l), "k": k, "kind": String(kinds[n % kinds.size()]) if not kinds.is_empty() else "oil",
				"s0": float(h.at) + float(k) * gap})
			n += 1
	return out

## Half its length along the road, half its width across, its height (bounce left out).
static func size_of(kind: String) -> Vector3:
	return Vector3(CRATE.z, CRATE.x, CRATE.y * 2.0) if kind == "crate" else Vector3(DRUM_R, DRUM_HALF_W, DRUM_R * 2.0)

static func bounce(h: Dictionary) -> float:
	return maxf(float(param(h, "bounce")), 0.0)

## Seconds it rolls (the last barrel to the end).
static func roll_time(h: Dictionary) -> float:
	var count := int(param(h, "count"))
	return (float(h.at) + float(count - 1) * float(param(h, "gap")) - end_s(h)) / roll_speed(h)

static func prepare(orig: Dictionary, hz: Dictionary, difficulty: String) -> Dictionary:
	if LevelRoofDrum.on_roof(hz):
		return LevelRoofDrum.prepare(orig, hz, difficulty)
	var out := hz.duplicate(true)
	var own: Dictionary = (orig.get("variants", {}) as Dictionary).get(difficulty, {})
	if not own.has("warn"):
		var w := float(hz.warn)
		var scaled := w * float(LevelCatalog.DIFFICULTY[difficulty].hazard_time_scale)
		if w + 0.0001 >= LevelCatalog.WARN_FORCED_MOVE:
			scaled = maxf(scaled, LevelCatalog.WARN_FORCED_MOVE)
		out.warn = scaled
	out.active = roll_time(out)
	return out

static func check(def: LevelDef, h: Dictionary, out: Array[String]) -> void:
	if LevelRoofDrum.on_roof(h):
		LevelRoofDrum.check(def, h, out)
		return
	var what := "hazard '%s'" % h.id
	var lanes: Array = h.get("lanes", [])
	if lanes.is_empty() or lanes.size() > 3:
		out.append("%s: barrels roll down one to three lanes, not %d" % [what, lanes.size()])
	for l: Variant in lanes:
		if not def.upper_of(int(l)).is_empty():
			out.append("%s: lane %s is on an upper road; barrels roll on the main road" % [what, def.lane_name(int(l))])
	var count := int(param(h, "count"))
	if count < 1 or count > MAX_COUNT:
		out.append("%s: count is 1 to %d barrels a lane, not %d" % [what, MAX_COUNT, count])
	if float(param(h, "gap")) < 2.5:
		out.append("%s: gap is at least 2.5 m between barrels in a lane" % what)
	if float(param(h, "approach")) <= 0.0:
		out.append("%s: approach is how fast they roll down the road, above 0 m/s" % what)
	var kinds: Variant = param(h, "kinds")
	if not (kinds is Array) or (kinds as Array).is_empty():
		out.append("%s: kinds is a list of \"oil\", \"explosive\" and \"crate\"" % what)
	else:
		for k: Variant in kinds:
			if not KINDS.has(String(k)):
				out.append("%s: kind '%s' is not one of \"oil\", \"explosive\", \"crate\"" % [what, k])
	var to := float(param(h, "to"))
	if to > 0.0 and to >= float(h.at):
		out.append("%s: to (%s m) is where they leave the road, down the road from at (%s m): below it" % [what, LevelDef.tidy(str(to)), LevelDef.tidy(str(h.at))])
	for f: Dictionary in def.data.flows:
		if float(f.get("speed", 0.0)) < 0.0 and (lanes.has(int(f.get("lane", 0))) or lanes.has(float(f.get("lane", 0)))):
			out.append("%s: lane %s carries oncoming flow '%s'; barrels roll head-on down one of your lanes" % [what, f.lane, f.id])

# ---- the clock ---------------------------------------------------------------------------------

static func fired_at(sim: LevelSim, h: Dictionary) -> float:
	var fires: Array = sim.hazard_switch(String(h.id)).fires
	return float(fires[0]) if not fires.is_empty() else NAN

## What barrel n met: {t, s, id, kind} or empty.
static func hit_of(sim: LevelSim, h: Dictionary, n: int) -> Dictionary:
	var st: Dictionary = sim.hazard_switch(String(h.id)).get(STATE, {})
	return st.get(n, {})

## Where barrel `b` is along the road at hazards' time `ht`, unhit (NAN when
## it is not on the road): standing at s0 for the warning, then rolling down.
static func pos(h: Dictionary, b: Dictionary, tf: float, ht: float) -> float:
	if is_nan(tf) or ht < tf - 0.0001:
		return NAN
	var s := float(b.s0) - roll_speed(h) * maxf(ht - tf - float(h.warn), 0.0)
	return NAN if s < end_s(h) - 0.0001 else s

## Metres rolled at `ht` (for its turn and bounce).
static func rolled(h: Dictionary, tf: float, ht: float) -> float:
	return roll_speed(h) * maxf(ht - tf - float(h.warn), 0.0)

## How high it is off the road (its bottom) after `dist` metres.
static func lift(h: Dictionary, dist: float) -> float:
	return bounce(h) * absf(sin(dist * PI / BOUNCE_LEN))

# ---- the plan ----------------------------------------------------------------------------------

static func _exempt(v: Dictionary) -> bool:
	return v.has("gone") or v.has("fixture") or v.has("up") or v.has(LevelCrossing.KEY) or v.has("fly") or bool(v.get("off", false))

## LevelSim.step, after every vehicle moved (and after LevelFire cleared the
## blasts of the step): barrels meet vehicles; roofs about to be hit are foretold.
static func after(sim: LevelSim, list: Array) -> void:
	var ht := sim.hazard_time()
	for v: Dictionary in sim.vehicles:
		if v.has(ROOF):
			v.erase(LevelHold.ROOF_UNTIL)          # a fresh prediction each step; a hit keeps its own
			v.erase(ROOF)
	for h: Dictionary in list:
		if LevelRoofDrum.on_roof(h):
			LevelRoofDrum.after(sim, h)
			continue
		var tf := fired_at(sim, h)
		if is_nan(tf):
			continue
		var sw: Dictionary = sim.hazard_switch(String(h.id))
		if not sw.has(STATE):
			sw[STATE] = {}
		var hits: Dictionary = sw[STATE]
		var rolling := ht - tf > float(h.warn)
		var t_roll := tf + float(h.warn) - ht + sim.time           # plan time it starts to roll
		for b: Dictionary in barrels(h):
			if hits.has(int(b.n)):
				continue
			var bs := pos(h, b, tf, ht)
			if is_nan(bs):
				continue
			var sz := size_of(String(b.kind))
			var side := sim.plan.lane_offset(float(b.lane))
			var met := {}
			var nearest := INF
			for v: Dictionary in sim.vehicles:
				if _exempt(v):
					continue
				var vw := float(LevelCatalog.VEHICLES[String(v.kind)].width) * 0.5
				if absf(float(v.side) - side) >= vw + sz.y:
					continue
				var front := float(v.s) + float(v.half)
				var rear := float(v.s) - float(v.half)
				if front >= bs - sz.x and rear <= bs + sz.x:
					if met.is_empty() or float(v.s) > float(met.s):
						met = v
				elif front < bs - sz.x and not bool(v.wreck):
					# Ahead of it on its lane: when they meet.
					var gap := bs - sz.x - front
					var vv := maxf(float(v.v), 0.0)
					var t_hit := INF
					if rolling:
						t_hit = sim.time + gap / maxf(vv + roll_speed(h), 0.1)
					elif vv > 0.0 and vv * (t_roll - sim.time) >= gap:
						t_hit = sim.time + gap / vv
					else:
						t_hit = t_roll + (gap - vv * maxf(t_roll - sim.time, 0.0)) / maxf(vv + roll_speed(h), 0.1)
					if t_hit - sim.time < LOOKAHEAD and t_hit < nearest:
						nearest = t_hit
						_foretell(v, t_hit - ROOF_MARGIN, sim.time)
			if not met.is_empty():
				_hit(sim, h, b, met, bs, side, not rolling, hits)

static func _foretell(v: Dictionary, t: float, now: float) -> void:
	t = maxf(t, now)
	if v.has(LevelHold.ROOF_UNTIL) and not v.has(ROOF):
		v[LevelHold.ROOF_UNTIL] = minf(float(v[LevelHold.ROOF_UNTIL]), t)
		return
	v[LevelHold.ROOF_UNTIL] = minf(float(v.get(LevelHold.ROOF_UNTIL, INF)), t)
	v[ROOF] = true

static func _hit(sim: LevelSim, h: Dictionary, b: Dictionary, v: Dictionary, bs: float, side: float, early: bool, hits: Dictionary) -> void:
	var kind := String(b.kind)
	hits[int(b.n)] = {"t": sim.time, "s": bs, "id": String(v.id), "kind": kind}
	var word := "explosive drum" if kind == "explosive" else ("crate" if kind == "crate" else "oil drum")
	sim.log.append({"t": sim.time, "what": "barrel", "id": v.id, "hazard": String(h.id), "n": int(b.n), "kind": kind, "s": bs, "side": side,
		"early": early, "speed": float(v.v), "why": "a rolling %s of %s meets it at %.0f m%s" % [word, h.id, bs, " during its warning" if early else ""]})
	v.erase(ROOF)
	v[LevelHold.ROOF_UNTIL] = minf(float(v.get(LevelHold.ROOF_UNTIL, INF)), sim.time)     # the rider is thrown at the hit
	if kind == "explosive":
		var bid := "%s.%d" % [h.id, int(b.n)]
		sim.log.append({"t": sim.time, "what": "explode", "id": bid, "why": "a rolling explosive drum of %s met %s" % [h.id, v.id], "s": bs, "side": side})
		sim.fire.blasts.append({"id": bid, "s": bs, "side": side, "t": sim.time})
		var reach := float(LevelCatalog.BLAST.wreck)
		for o: Dictionary in sim.vehicles:
			if o.has("gone") or o.has("up") or o.has("prop") or o.has("fixture") or o.has(LevelCrossing.KEY):
				continue
			var half_width := float(LevelCatalog.VEHICLES[String(o.kind)].width) * 0.5
			if LevelFire.body_distance(Vector2(bs, side), LevelFire.place(sim, o), float(o.half), half_width) <= reach and not bool(o.wreck):
				sim._wreck(o, "explosion of %s" % bid)
				o.doom_stop = true          # the drivers behind see its lights and stop (LevelSim._caution)
	elif not bool(v.wreck):
		sim._wreck(v, "hit by a rolling %s of %s" % [word, h.id])
		v.doom_stop = true

# ---- the trace ---------------------------------------------------------------------------------

## LevelTrace._grab, per frame: every barrel on the road.
static func frame_list(sim: LevelSim, list: Array) -> Array:
	var out: Array = []
	var ht := sim.hazard_time()
	for h: Dictionary in list:
		var tf := fired_at(sim, h)
		if is_nan(tf):
			continue
		for b: Dictionary in barrels(h):
			if not hit_of(sim, h, int(b.n)).is_empty():
				continue
			var s := pos(h, b, tf, ht)
			if is_nan(s):
				continue
			out.append({"id": String(h.id), "n": int(b.n), "kind": String(b.kind), "lane": int(b.lane), "side": sim.plan.lane_offset(float(b.lane)),
				"s": s, "vs": -roll_speed(h) if ht - tf > float(h.warn) else 0.0, "rolling": ht - tf > float(h.warn), "top": size_of(String(b.kind)).z + bounce(h)})
	return out

# ---- the routes --------------------------------------------------------------------------------

## A flight through a rolling barrel (low, across its lane) is refused.
static func flight_hit(frame: Dictionary, a: Dictionary, b: Dictionary, w: Dictionary) -> bool:
	var list: Array = frame.get("barrels", [])
	if list.is_empty() or not w.has("pa"):
		return false
	var air := float(w.air)
	var s0 := float(a.s) + float(w.pa)
	var s1 := float(a.s) + float(w.pb) + float(a.v) * air
	var y0 := float(w.from_top[2])
	var use_double := String(w.needs) == "double jump"
	var r := LevelReach.BODY_RADIUS
	for bz: Dictionary in list:
		if not bool(bz.rolling):
			continue
		var sz := size_of(String(bz.kind))
		for k in 17:
			var f := float(k) / 16.0
			var u := air * f
			var side := lerpf(float(a.side) + float(w.get("la", 0.0)), float(a.side) + float(w.get("lb", float(b.side) - float(a.side))), f)
			if absf(side - float(bz.side)) > sz.y + r:
				continue
			var s := lerpf(s0, s1, f)
			var bs := float(bz.s) + float(bz.vs) * u
			if absf(s - bs) <= sz.x + r and y0 + LevelReach.arc_height(u, use_double) < float(bz.top) + 0.1:
				return true
	return false

# ---- the validator -----------------------------------------------------------------------------

static func findings(plan: LevelPlan, traces: Array, list: Array) -> Array:
	var out: Array = []
	for h: Dictionary in list:
		if LevelRoofDrum.on_roof(h):
			out.append_array(LevelRoofDrum.findings(plan, traces, h))
			continue
		var bad := 0
		var hits := 0
		var booms := 0
		var fired := false
		for pair: Array in traces:
			var tr: LevelTrace = pair[1]
			var seen := {}
			for e: Dictionary in tr.log:
				if String(e.what) == "event":
					fired = fired or _fires(plan, String(e.id), String(h.id))
				if String(e.what) != "barrel" or String(e.get("hazard", "")) != String(h.id):
					continue
				fired = true
				hits += 1
				booms += 1 if String(e.kind) == "explosive" else 0
				if bool(e.early) and not seen.has("early:" + String(e.id)):
					seen["early:" + String(e.id)] = true
					bad += 1
					out.append(LevelBulldozer._f(false, "In %s, at %s s: %s of barrels '%s' meets %s at %s m while it still shows its warning (%s s from when they appear): a rider on it gets less than the warning. Fix: fire it when its lanes are clear %s m ahead of `at`, or move `at`." % [
						pair[0], LevelBulldozer._n(float(e.t)), {"oil": "an oil drum", "explosive": "an explosive drum", "crate": "a crate"}[String(e.kind)], h.id, e.id, LevelBulldozer._n0(float(e.s)), LevelBulldozer._n(float(h.warn)),
						LevelBulldozer._n0(float(e.speed) * float(h.warn) + 5.0)], e.s, e.t, [String(h.id), String(e.id)]))
		if bad == 0:
			var lanes: Array[String] = []
			for l: Variant in h.lanes:
				lanes.append(str(int(l)))
			out.append(LevelBulldozer._f(true, "Barrels '%s' (lane%s %s, %d a lane, %s): they stand lit for %s s on %s, then roll %s m head-on at %s m/s; %s" % [
				h.id, "" if lanes.size() == 1 else "s", ", ".join(lanes), int(param(h, "count")), ", ".join(param(h, "kinds")), LevelBulldozer._n(float(h.warn)), plan.difficulty,
				LevelBulldozer._n0(float(h.at) - end_s(h)), LevelBulldozer._n(roll_speed(h)),
				("%d hit%s (%d explosion%s) in the live plan and the restart formations, every one after the warning." % [hits, "" if hits == 1 else "s", booms, "" if booms == 1 else "s"]) if fired
				else "nothing fires it in the live plan."], h.at, null, [String(h.id)]))
	return out

static func _fires(plan: LevelPlan, event_id: String, hz: String) -> bool:
	for ev: Dictionary in plan.def.data.get("events", []):
		if String(ev.id) != event_id:
			continue
		for a: Dictionary in ev.get("actions", []):
			if String(a.get("type", "")) == "hazard" and String(a.get("target", "")) == hz:
				return true
	return false

# ---- the map -----------------------------------------------------------------------------------

## On the straightened road: a row of round marks from `at` up the road in each
## of its lanes (red for an explosive drum, brown for oil, tan for a crate),
## an arrow down the road to `to`; the warning and the kinds above it.
static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float, list: Array) -> void:
	for h: Dictionary in list:
		if LevelRoofDrum.on_roof(h):
			LevelRoofDrum.draw_marks(strip, s0, s1, road_top, h)
			continue
		var at := float(h.at)
		if at < s0 or at > s1:
			continue
		strip.svg.open("barrels-%s" % MapSvg.safe_id(String(h.id)))
		for l: Variant in h.lanes:
			var y := strip.y_of_lane(float(int(l)), road_top)
			var x_end := strip.x_of(maxf(end_s(h), s0), s0)
			strip.svg.line(x_end, y, strip.x_of(at, s0), y, "#8a4b08", 1.4, "3 2")
			strip.svg.polygon(PackedVector2Array([Vector2(x_end, y), Vector2(x_end + 5.0, y - 3.0), Vector2(x_end + 5.0, y + 3.0)]), "#8a4b08")
		for b: Dictionary in barrels(h):
			var x := strip.x_of(minf(float(b.s0), s1), s0)
			var y := strip.y_of_lane(float(b.lane), road_top)
			var fill: String = {"explosive": "#d0302a", "oil": "#5b3a1a", "crate": "#c8a060"}[String(b.kind)]
			strip.svg.circle(x, y, 3.2, fill, "#222222", 0.8)
		var top := strip.y_of_lane(float((h.lanes as Array).min()), road_top) - 7.0
		strip.svg.text(strip.x_of(at, s0), top, "barrels %s: %s" % [MapStyle.secs(float(h.warn)), ", ".join(param(h, "kinds"))], 9.0, "#8a4b08", "start", true)
		strip.svg.close()
