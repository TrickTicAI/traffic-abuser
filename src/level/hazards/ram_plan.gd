## The cluster ram, the plan side: a long low ram that comes
## up beside a cluster (LevelCluster) and pushes the whole cluster sideways,
## one lane over or off the road. The game's node is hazards/ram.gd; the level
## system calls this through LevelRoadHazards (hazards/road_hazards.gd).
##
## The word (written in the documents' units with the builder's words):
##   b.hazard("ram", "cluster_ram").at(300).lanes([2]).warn(1.5)
##       .param("cluster", "c").param("side", "left").param("shove", "aside").starts_off()
##   b.event("e").when_player_passes(150).hazard("ram", "fire")
## `at` is where the map marks it and `lanes` the cluster's lane; the ram is
## where the cluster is when it is fired. The cluster's vehicles must drive in
## one lane. Fired, the ram is
## there at once in the lane on the far side from `side`, alongside the
## cluster (from its last vehicle's rear to its first's front, plus END_PAD
## each end), and the cluster's vehicles are locked to it: from then on they
## all go at the speed the first one had, side by side with the ram. It shows
## its warning (the lit face strip and beacons; Easy widens it, Brutal
## tightens it, never under 1 s from a written 1 s or more), then pushes at
## `push` m/s across the road:
##   aside   one lane over toward `side`; there they drive on as before (their
##           home lane is the new one) and the ram drops back and leaves
##   off     over that edge of the road: they are gone, the ram leaves
## A rider is carried by an aside push (its roof moves sideways: the routes
## and the bot see the window); an off push takes the roof away (roof_until,
## set at the fire, so foretold by the whole warning). The ram kills a runner
## who touches it.
##
## Its state is the plan's (sim.hazard_switch(id).ram and each locked
## vehicle's KEY), so a restart and every clone replay it identically.
class_name LevelRam
extends RefCounted

const TYPE := "cluster_ram"
const STATE := "ram"
## Plan key on a locked vehicle (and its trace snapshot).
const KEY := "ram_push"
## The ram's size: across the road, its height; its length is the cluster's
## span plus END_PAD at each end (stand-in; design notes).
const DEPTH := 3.0
const HEIGHT := 2.6
const END_PAD := 2.0
## Metres between the ram's face and the cluster's sides while it warns.
const FACE_GAP := 0.3
## Past the paved edge an off push goes this far beyond the vehicle's half width.
const EDGE_PAD := 0.6
## After the push the ram drops back at this rate (m/s2) and is gone after LEAVE s.
const DROP_BACK := 3.0
const LEAVE := 4.0
## Drivers behind the ram in its lane stop this far short of it.
const STOP_GAP := 4.0
const STOP_BRAKE := 6.0
const MODES := ["aside", "off"]
const SIDES := ["left", "right"]

# ---- the data ----------------------------------------------------------------------------------

static func param(h: Dictionary, name: String) -> Variant:
	return (h.get("params", {}) as Dictionary).get(name, LevelCatalog.HAZARDS[TYPE].params[name])

static func dir_of(h: Dictionary) -> float:
	return -1.0 if String(param(h, "side")) == "left" else 1.0

static func push_rate(h: Dictionary) -> float:
	return maxf(float(param(h, "push")), 0.5)

static func prepare(orig: Dictionary, hz: Dictionary, difficulty: String) -> Dictionary:
	var out := hz.duplicate(true)
	var own: Dictionary = (orig.get("variants", {}) as Dictionary).get(difficulty, {})
	if not own.has("warn"):
		var w := float(hz.warn)
		var scaled := w * float(LevelCatalog.DIFFICULTY[difficulty].hazard_time_scale)
		if w + 0.0001 >= LevelCatalog.WARN_FORCED_MOVE:
			scaled = maxf(scaled, LevelCatalog.WARN_FORCED_MOVE)
		out.warn = scaled
	# Active: the push and the drop back (an aside push is one lane; off at most three).
	out.active = LevelCatalog.LANE_WIDTH * 3.0 / push_rate(out) + LEAVE
	return out

static func check(def: LevelDef, h: Dictionary, out: Array[String]) -> void:
	var what := "hazard '%s'" % h.id
	var cid := String(param(h, "cluster"))
	var flows := LevelCluster.members(def, cid)
	if flows.is_empty():
		out.append("%s: cluster '%s' is not a cluster of this level (b.cluster)" % [what, cid])
		return
	var lanes := {}
	for fid: String in flows:
		lanes[int(def.find("flows", fid).lane)] = true
	if lanes.size() != 1:
		out.append("%s: cluster '%s' drives in lanes %s; a ram pushes a cluster in one lane" % [what, cid, lanes.keys()])
		return
	var lane: int = lanes.keys()[0]
	var own: Array = (h.get("lanes", []) as Array).map(func(l: Variant) -> int: return int(l))
	if own != [lane]:
		out.append("%s: .lanes([%d]): the lane of cluster '%s' it pushes, not %s" % [what, lane, cid, own])
	if not def.upper_of(lane).is_empty():
		out.append("%s: cluster '%s' is on an upper road; a ram pushes on the main road" % [what, cid])
	if not SIDES.has(String(param(h, "side"))):
		out.append("%s: side is \"left\" or \"right\", not '%s'" % [what, param(h, "side")])
	if not MODES.has(String(param(h, "shove"))):
		out.append("%s: shove is \"aside\" or \"off\", not '%s'" % [what, param(h, "shove")])
	var to := lane + int(dir_of(h))
	if String(param(h, "shove")) == "aside" and (to < 1 or to > int(def.data.road.lanes)):
		out.append("%s: there is no lane to the %s of lane %d to push cluster '%s' into: .param(\"shove\", \"off\") or the other side" % [what, param(h, "side"), lane, cid])
	if float(param(h, "push")) <= 0.0:
		out.append("%s: push is how fast it pushes across the road, above 0 m/s" % what)

# ---- the clock ---------------------------------------------------------------------------------

static func fired_at(sim: LevelSim, h: Dictionary) -> float:
	var fires: Array = sim.hazard_switch(String(h.id)).fires
	return float(fires[0]) if not fires.is_empty() else NAN

## Metres pushed across the road at hazards' time `ht` (0 during the warning).
static func pushed(h: Dictionary, st: Dictionary, ht: float) -> float:
	return clampf(push_rate(h) * (ht - float(st.tf) - float(h.warn)), 0.0, float(st.total))

## The ram's rear and its middle across the road at `ht`, and its speed: {s, side, vs, len}.
static func ram_at(h: Dictionary, st: Dictionary, ht: float) -> Dictionary:
	var u := ht - float(st.ht0)
	var s := float(st.rear0) + float(st.u) * u
	var vs := float(st.u)
	var t_end := float(st.t_end)
	if ht > t_end:
		var back := ht - t_end
		s = float(st.rear0) + float(st.u) * (t_end - float(st.ht0)) + float(st.u) * back - 0.5 * DROP_BACK * back * back
		vs = float(st.u) - DROP_BACK * back
	return {"s": s, "side": float(st.side0) + float(st.dir) * pushed(h, st, ht), "vs": vs, "len": float(st.len)}

# ---- the plan ----------------------------------------------------------------------------------

## LevelSim.step (through LevelRoadHazards.step), per vehicle: a locked
## vehicle goes with the ram (true: the driver does not move it). The lock
## happens on the first step after the fire.
static func step(sim: LevelSim, v: Dictionary, list: Array) -> bool:
	for h: Dictionary in list:
		var tf := fired_at(sim, h)
		if is_nan(tf):
			continue
		var sw: Dictionary = sim.hazard_switch(String(h.id))
		if not sw.has(STATE):
			_lock(sim, h, tf, sw)
	if not v.has(KEY):
		return false
	var lk: Dictionary = v[KEY]
	if lk.has("done"):
		return false
	var h := _find(list, String(lk.hz))
	var st: Dictionary = sim.hazard_switch(String(h.id))[STATE]
	var ht := sim.hazard_time()
	v.s = float(lk.s0) + float(st.u) * (ht - float(st.ht0))
	v.side = float(lk.side0) + float(st.dir) * pushed(h, st, ht)
	v.v = float(st.u)
	v.cruise = float(st.u)
	v.erase("side_target")
	if ht + 0.0001 < float(st.t_end):
		return true
	if String(st.mode) == "off":
		v.gone = "pushed off the road by %s" % h.id
		return true
	lk.done = true
	v.lane = int(st.to_lane)
	v.home = int(st.to_lane)
	v.side = sim.plan.lane_offset(float(st.to_lane))
	return true

static func _lock(sim: LevelSim, h: Dictionary, tf: float, sw: Dictionary) -> void:
	var flows := LevelCluster.members(sim.plan.def, String(param(h, "cluster")))
	var members: Array = []
	for v: Dictionary in sim.vehicles:
		if flows.has(String(v.get("flow", ""))) and not v.has("gone") and not bool(v.wreck) and not bool(v.get("off", false)):
			members.append(v)
	if members.is_empty():
		sw[STATE] = {"none": true}
		sim.log.append({"t": sim.time, "what": "ram", "id": String(h.id), "hazard": String(h.id), "count": 0, "why": "cluster %s is not on the road" % param(h, "cluster")})
		return
	members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) > float(b.s) if float(a.s) != float(b.s) else String(a.id) < String(b.id))
	var first: Dictionary = members[0]
	var last: Dictionary = members[-1]
	var dir := dir_of(h)
	var lane := int(first.lane)
	var side := sim.plan.lane_offset(float(lane))
	var half_w := 0.0
	for v: Dictionary in members:
		half_w = maxf(half_w, float(LevelCatalog.VEHICLES[String(v.kind)].width) * 0.5)
	var mode := String(param(h, "shove"))
	var to_lane := lane + int(dir)
	var to_side := sim.plan.lane_offset(float(to_lane)) if mode == "aside" \
		else (float(sim.plan.lanes) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER + half_w + EDGE_PAD) * dir
	var total := absf(to_side - side)
	var ht := sim.hazard_time()
	var rear0 := float(last.s) - float(last.half) - END_PAD
	var st := {"tf": tf, "ht0": ht, "t0": sim.time, "u": maxf(float(first.v), 0.0), "lane": lane, "to_lane": to_lane, "dir": dir, "mode": mode,
		"total": total, "rear0": rear0, "len": float(first.s) + float(first.half) + END_PAD - rear0,
		"side0": side - dir * (half_w + FACE_GAP + DEPTH * 0.5), "half_w": half_w, "ids": members.map(func(v: Dictionary) -> String: return String(v.id))}
	st.t_end = tf + float(h.warn) + total / push_rate(h)
	var t_push := sim.time + tf + float(h.warn) - ht
	var t1 := sim.time + float(st.t_end) - ht
	sw[STATE] = st
	for v: Dictionary in members:
		v[KEY] = {"hz": String(h.id), "s0": float(v.s), "side0": side, "t0": t_push, "t1": t1, "mode": mode, "dir": dir}
		v.erase("side_target")
		v.erase("side_rate")
		if mode == "off":
			# Its roof leaves the road when its middle passes the paved edge.
			var edge := float(sim.plan.lanes) * LevelCatalog.LANE_WIDTH * 0.5
			v[LevelHold.ROOF_UNTIL] = minf(float(v.get(LevelHold.ROOF_UNTIL, INF)), t_push + maxf(edge - absf(side), 0.0) / push_rate(h))
	sim.log.append({"t": sim.time, "what": "ram", "id": String(h.id), "hazard": String(h.id), "count": members.size(), "mode": mode, "lane": lane,
		"until": t1, "s": rear0, "why": "%s comes up beside cluster %s (%d) in lane %d and pushes it %s to the %s" % [
			h.id, param(h, "cluster"), members.size(), lane, "off the road" if mode == "off" else "into lane %d" % to_lane, param(h, "side")]})

static func _find(list: Array, id: String) -> Dictionary:
	for h: Dictionary in list:
		if String(h.id) == id:
			return h
	return {}

## LevelSim.step (through LevelRoadHazards.cap): drivers coming up behind the
## ram in its lane stop short of it.
static func cap(sim: LevelSim, i: int, cruise: float, list: Array) -> float:
	var v: Dictionary = sim.vehicles[i]
	if v.has(KEY):
		return cruise
	var ht := sim.hazard_time()
	var best := cruise
	for h: Dictionary in list:
		var st: Dictionary = sim.hazard_switch(String(h.id)).get(STATE, {})
		if st.is_empty() or st.has("none") or ht > float(st.t_end) + LEAVE:
			continue
		var r := ram_at(h, st, ht)
		if absf(float(v.side) - float(r.side)) > DEPTH * 0.5 + float(LevelCatalog.VEHICLES[String(v.kind)].width) * 0.5:
			continue
		var front := float(v.s) + float(v.half)
		if front > float(r.s) + 0.5:
			continue
		var room := float(r.s) - front - STOP_GAP
		best = minf(best, maxf(float(r.vs), 0.0) + (sqrt(2.0 * STOP_BRAKE * room) if room > 0.2 else 0.0))
	return best

# ---- the trace ---------------------------------------------------------------------------------

static func snap(v: Dictionary, s: Dictionary) -> void:
	if v.has(KEY):
		s[KEY] = (v[KEY] as Dictionary).duplicate()

static func frame_list(sim: LevelSim, list: Array) -> Array:
	var out: Array = []
	var ht := sim.hazard_time()
	for h: Dictionary in list:
		var st: Dictionary = sim.hazard_switch(String(h.id)).get(STATE, {})
		if st.is_empty() or st.has("none") or ht > float(st.t_end) + LEAVE:
			continue
		var r := ram_at(h, st, ht)
		r.id = String(h.id)
		r.pushing = ht > float(st.tf) + float(h.warn)
		out.append(r)
	return out

# ---- the routes --------------------------------------------------------------------------------

## A landing on a roof while the ram pushes it, or a low flight through the ram, is refused.
static func flight_hit(frame: Dictionary, a: Dictionary, b: Dictionary, w: Dictionary) -> bool:
	var t := float(frame.t)
	var air := float(w.air)
	if b.has(KEY):
		var win: Dictionary = b[KEY]
		if float(win.t0) - 0.2 < t + air + 0.5 and float(win.t1) > t + air - 0.2:
			return true
	var list: Array = frame.get("rams", [])
	if list.is_empty() or not w.has("pa"):
		return false
	var s0 := float(a.s) + float(w.pa)
	var s1 := float(a.s) + float(w.pb) + float(a.v) * air
	var y0 := float(w.from_top[2])
	var use_double := String(w.needs) == "double jump"
	var r := LevelReach.BODY_RADIUS
	for rm: Dictionary in list:
		for k in 17:
			var f := float(k) / 16.0
			var u := air * f
			var side := lerpf(float(a.side) + float(w.get("la", 0.0)), float(a.side) + float(w.get("lb", float(b.side) - float(a.side))), f)
			if absf(side - float(rm.side)) > DEPTH * 0.5 + r:
				continue
			var s := lerpf(s0, s1, f)
			var rs := float(rm.s) + float(rm.vs) * u
			if s >= rs - r and s <= rs + float(rm.len) + r and y0 + LevelReach.arc_height(u, use_double) < HEIGHT + 0.1:
				return true
	return false

# ---- the validator -----------------------------------------------------------------------------

static func findings(plan: LevelPlan, traces: Array, list: Array) -> Array:
	var out: Array = []
	for h: Dictionary in list:
		var bad := 0
		var pushes := 0
		var count := 0
		for pair: Array in traces:
			var tr: LevelTrace = pair[1]
			for e: Dictionary in tr.log:
				if String(e.what) != "ram" or String(e.get("hazard", "")) != String(h.id):
					continue
				pushes += 1
				count = maxi(count, int(e.count))
				if int(e.count) == 0:
					bad += 1
					out.append(LevelBulldozer._f(false, "In %s, at %s s: ram '%s' is fired when cluster '%s' is not on the road. Fix: fire it while the cluster drives." % [
						pair[0], LevelBulldozer._n(float(e.t)), h.id, param(h, "cluster")], h.at, e.t, [String(h.id)]))
					continue
				for f: Dictionary in _push_findings(plan, tr, e, h, String(pair[0])):
					bad += 1
					out.append(LevelBulldozer._f(false, String(f.text), e.get("s", null), e.t, [String(h.id)]))
		if bad == 0:
			out.append(LevelBulldozer._f(true, "Ram '%s' (cluster %s): it comes up beside the cluster, lit for %s s on %s, then pushes it %s to the %s at %s m/s; %s" % [
				h.id, param(h, "cluster"), LevelBulldozer._n(float(h.warn)), plan.difficulty, "off the road" if String(param(h, "shove")) == "off" else "one lane over",
				param(h, "side"), LevelBulldozer._n(push_rate(h)),
				("%d push%s of %d vehicles in the live plan and the restart formations, on a clear way." % [pushes, "" if pushes == 1 else "es", count]) if pushes > 0
				else "nothing fires it in the live plan."], h.at, null, [String(h.id)]))
	return out

## What is wrong with one push (log entry `e`): a vehicle where the ram
## appears, or in the way of the pushed cluster: [{text}].
static func _push_findings(_plan: LevelPlan, tr: LevelTrace, e: Dictionary, h: Dictionary, where: String) -> Array:
	var out: Array = []
	var ids: Array = []
	var seen := {}
	var i := tr.index_at(float(e.t))
	while i < tr.frames.size() and float(tr.frames[i].t) <= float(e.until) + 0.001:
		var frame: Dictionary = tr.frames[i]
		i += 1
		var rams: Array = (frame.get("rams", []) as Array).filter(func(r: Dictionary) -> bool: return String(r.id) == String(h.id))
		if rams.is_empty():
			continue
		var r: Dictionary = rams[0]
		var pushed: Array = frame.vehicles.filter(func(v: Dictionary) -> bool: return v.has(KEY) and String(v[KEY].hz) == String(h.id))
		if ids.is_empty():
			ids = pushed.map(func(v: Dictionary) -> String: return String(v.id))
		for o: Dictionary in frame.vehicles:
			if o.has(KEY) or o.has("up") or o.has(LevelCrossing.KEY) or bool(o.get("off", false)) or seen.has(String(o.id)):
				continue
			var spec: Dictionary = LevelCatalog.VEHICLES[String(o.kind)]
			var ow := float(spec.width) * 0.5
			var oh := float(spec.length) * 0.5
			# Inside the ram.
			if absf(float(o.side) - float(r.side)) < DEPTH * 0.5 + ow and float(o.s) + oh > float(r.s) and float(o.s) - oh < float(r.s) + float(r.len):
				seen[String(o.id)] = true
				out.append({"text": "In %s, at %s s: ram '%s' comes up where %s drives, in the lane beside cluster %s. Fix: keep that lane clear beside the cluster when it is fired." % [
					where, LevelBulldozer._n(float(frame.t)), h.id, o.id, param(h, "cluster")]})
				continue
			# In the way of a pushed one.
			for p: Dictionary in pushed:
				var pw := float(LevelCatalog.VEHICLES[String(p.kind)].width) * 0.5
				var ph := float(LevelCatalog.VEHICLES[String(p.kind)].length) * 0.5
				if absf(float(o.side) - float(p.side)) < ow + pw and absf(float(o.s) - float(p.s)) < oh + ph:
					seen[String(o.id)] = true
					out.append({"text": "In %s, at %s s: ram '%s' pushes %s into %s. Fix: keep the lane%s to the %s of cluster %s clear when it is fired, or the other side." % [
						where, LevelBulldozer._n(float(frame.t)), h.id, p.id, o.id, "s" if String(param(h, "shove")) == "off" else "", param(h, "side"), param(h, "cluster")]})
					break
	return out

# ---- the bot -----------------------------------------------------------------------------------

## A roof the ram pushes aside moves sideways in its window (car.moves).
static func bot_read(car: Dictionary, pv: Dictionary, clock: float) -> void:
	if not pv.has(KEY):
		return
	var w: Dictionary = pv[KEY]
	if w.has("done") or String(w.mode) == "off":
		return
	var moves: Array = car.get("moves", [])
	moves.append([float(w.t0) - clock, float(w.t1) - clock])
	car.moves = moves

# ---- the map -----------------------------------------------------------------------------------

static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float, list: Array) -> void:
	for h: Dictionary in list:
		var at := float(h.at)
		if at < s0 or at > s1:
			continue
		var flows := LevelCluster.members(strip.plan.def, String(param(h, "cluster")))
		if flows.is_empty():
			continue
		var lane := int(strip.plan.def.find("flows", flows[0]).lane)
		var dir := dir_of(h)
		strip.svg.open("ram-%s" % MapSvg.safe_id(String(h.id)))
		var y := strip.y_of_lane(float(lane), road_top)
		var y_ram := y - dir * 6.0
		var x := strip.x_of(at, s0)
		strip.svg.rect(x - 14.0, y_ram - 2.5, 28.0, 5.0, "#f2b400", "#5a3e00", 1.0)
		var y_to := y + dir * (10.0 if String(param(h, "shove")) == "off" else 6.0)
		for dx: float in [-8.0, 0.0, 8.0]:
			strip.svg.line(x + dx, y_ram + dir * 2.5, x + dx, y_to, "#c0392b", 1.4)
			strip.svg.polygon(PackedVector2Array([Vector2(x + dx, y_to + dir * 2.0), Vector2(x + dx - 2.0, y_to), Vector2(x + dx + 2.0, y_to)]), "#c0392b")
		strip.svg.text(x - 14.0, minf(y_ram, y) - 6.0, "ram %s, pushes %s %s" % [MapStyle.secs(float(h.warn)), param(h, "cluster"), param(h, "shove")], 9.0, "#8a5a00", "start", true)
		strip.svg.close()
