## A drum on a roof, the plan side of the barrels hazard's
## `roof` option: one drum strapped on a named vehicle's roof that, fired,
## snaps its strap, rocks for the warning and then rolls across (or along)
## that roof and falls off the far side. The game's node is still
## hazards/barrels.gd (its roof branch); LevelBarrels hands roof hazards here.
##
## The word (written in the documents' units with the builder's words):
##   b.hazard("rd", "barrels").at(420).lanes([2]).warn(1.5)
##       .param("roof", "c").param("vehicle", 2)          # cluster c's vehicle 2
##       .param("roll", "across").param("side", "left").starts_off()
##   b.event("e").when_player_passes(300).hazard("rd", "fire")
## `roof` names a flow or a cluster; `vehicle` is the cluster's vehicle
## number (from 1, as b.start_on), or the flow's vehicle number (0 the front
## one). `lanes` is that vehicle's lane and `at` where the map marks it (the
## drum rides with the vehicle; where it rolls is where the vehicle is when
## the event fires plus the warning). `kinds` gives the drum (the first one:
## "oil" or "explosive"; an explosive drum here only looks different).
##   roll "across"  it rolls over the roof's width toward `side` and falls off
##                  that side (default)
##   roll "along"   it rolls back along the roof and falls off the rear
## It rolls at `roll_speed` m/s (2.5; a speed over the roof, not scaled with
## the traffic as `approach` is).
## Before the fire the drum rides strapped (harmless); fired, its strap
## snaps, its lamps flash and it rocks for the warning (Easy widens it, Brutal
## tightens it, never under 1 s from a written 1 s or more); while it rolls on
## the roof it kills a runner it touches; once off the roof it is harmless.
##
## The plan: the roof is swept from the moment it starts to roll until it is
## off: the vehicle's LevelHold.ROOF_UNTIL is the roll's start for that
## window (a rider is lost then, a landing that ends later is refused), and
## given back when the drum is off. KEY on the vehicle (kept in the trace)
## holds the window, for the route search (no landing within LAND_LEAD of the
## roll) and the validator. The bot reads ROOF_UNTIL as the roof's doom.
## Its state is the plan's (sim.hazard_switch(id).roof_drum), so a restart and
## every clone replay it identically.
class_name LevelRoofDrum
extends RefCounted

const STATE := "roof_drum"
## Plan key on the carrying vehicle, kept in the trace: {hz, t0, t1}.
const KEY := "roof_drum"
## The drum on a roof: the road model at this scale.
const SCALE := 0.75
const ROLLS := ["across", "along"]
const SIDES := ["left", "right"]
## Seconds it falls and lies on the road before it is gone (the game's look).
const FALL := 1.2
## The route search lands no runner on the roof this many seconds before the roll.
const LAND_LEAD := 1.0

# ---- the data ----------------------------------------------------------------------------------

static func on_roof(h: Dictionary) -> bool:
	return String((h.get("params", {}) as Dictionary).get("roof", "")) != ""

static func radius() -> float:
	return LevelBarrels.DRUM_R * SCALE

static func half_width() -> float:
	return LevelBarrels.DRUM_HALF_W * SCALE

static func speed(h: Dictionary) -> float:
	return maxf(float(LevelBarrels.param(h, "roll_speed")), 0.5)

static func dir_of(h: Dictionary) -> float:
	return -1.0 if String(LevelBarrels.param(h, "side")) == "left" else 1.0

static func along(h: Dictionary) -> bool:
	return String(LevelBarrels.param(h, "roll")) == "along"

static func kind_of(h: Dictionary) -> String:
	var kinds: Array = LevelBarrels.param(h, "kinds")
	return "explosive" if not kinds.is_empty() and String(kinds[0]) == "explosive" else "oil"

## The flow and the vehicle number in it that carries the drum.
static func flow_ref(def: LevelDef, h: Dictionary) -> Dictionary:
	var name := String(LevelBarrels.param(h, "roof"))
	var n := int(LevelBarrels.param(h, "vehicle"))
	if def.find("flows", name).is_empty() and not LevelCluster.members(def, name).is_empty():
		return {"flow": "%s_%d" % [name, n], "index": 0, "cluster": name}
	return {"flow": name, "index": n}

## The plan id of the carrying vehicle ("flow#n").
static func vehicle_id(def: LevelDef, h: Dictionary) -> String:
	var r := flow_ref(def, h)
	return "%s#%d" % [r.flow, int(r.index)]

## The roof it rolls on, in the vehicle's frame (x right, z back, as the
## hull): {x0, x1, z0, z1, top}, from the catalog's main top and width.
static func roof_of(kind: String) -> Dictionary:
	var spec: Dictionary = LevelCatalog.VEHICLES[kind]
	var top: Array = spec.tops[LevelReach.main_top(kind)]
	var hw := float(spec.width) * 0.5
	return {"x0": -hw, "x1": hw, "z0": -float(top[1]), "z1": -float(top[0]), "top": float(top[2])}

## Where the drum starts on the roof (vehicle frame, at roof height) and the
## metres it rolls until its middle is past the roof's edge.
static func start_of(h: Dictionary, kind: String) -> Vector3:
	var r := roof_of(kind)
	var zc := (float(r.z0) + float(r.z1)) * 0.5
	if along(h):
		return Vector3(0.0, float(r.top), float(r.z0) + radius())
	var hw := float(r.x1)
	return Vector3(-dir_of(h) * maxf(hw - radius() * 0.9, 0.0), float(r.top), zc)

static func roll_dist(h: Dictionary, kind: String) -> float:
	var r := roof_of(kind)
	if along(h):
		return float(r.z1) - (float(r.z0) + radius())
	return float(r.x1) + maxf(float(r.x1) - radius() * 0.9, 0.0)

## The way it rolls in the vehicle frame (unit vector).
static func way(h: Dictionary) -> Vector3:
	return Vector3(0.0, 0.0, 1.0) if along(h) else Vector3(dir_of(h), 0.0, 0.0)

static func prepare(orig: Dictionary, hz: Dictionary, difficulty: String) -> Dictionary:
	var out := hz.duplicate(true)
	var own: Dictionary = (orig.get("variants", {}) as Dictionary).get(difficulty, {})
	if not own.has("warn"):
		var w := float(hz.warn)
		var scaled := w * float(LevelCatalog.DIFFICULTY[difficulty].hazard_time_scale)
		if w + 0.0001 >= LevelCatalog.WARN_FORCED_MOVE:
			scaled = maxf(scaled, LevelCatalog.WARN_FORCED_MOVE)
		out.warn = scaled
	# Active: the longest roll a roof gives (the longest top along, a wide one across) and the fall.
	out.active = (20.0 if along(out) else 3.0) / speed(out) + FALL
	return out

static func check(def: LevelDef, h: Dictionary, out: Array[String]) -> void:
	var what := "hazard '%s'" % h.id
	var name := String(LevelBarrels.param(h, "roof"))
	var ref := flow_ref(def, h)
	var f := def.find("flows", String(ref.flow))
	if f.is_empty():
		if not LevelCluster.members(def, name).is_empty():
			out.append("%s: cluster '%s' has no vehicle %d (b.cluster(...).add: numbered from 1)" % [what, name, int(LevelBarrels.param(h, "vehicle"))])
		else:
			out.append("%s: roof '%s' is not a flow or a cluster of this level" % [what, name])
		return
	if int(ref.index) < 0 or int(ref.index) >= int(f.get("count", 1)):
		out.append("%s: flow '%s' has %d vehicle%s (numbered from 0), not a vehicle %d" % [what, ref.flow, int(f.get("count", 1)), "" if int(f.get("count", 1)) == 1 else "s", int(ref.index)])
	var lanes: Array = (h.get("lanes", []) as Array).map(func(l: Variant) -> int: return int(l))
	if lanes != [int(f.lane)]:
		out.append("%s: .lanes([%d]): the lane of the vehicle that carries the drum, not %s" % [what, int(f.lane), lanes])
	if not ROLLS.has(String(LevelBarrels.param(h, "roll"))):
		out.append("%s: roll is \"across\" or \"along\", not '%s'" % [what, LevelBarrels.param(h, "roll")])
	if not SIDES.has(String(LevelBarrels.param(h, "side"))):
		out.append("%s: side is \"left\" or \"right\", not '%s'" % [what, LevelBarrels.param(h, "side")])
	if int(LevelBarrels.param(h, "count")) != 1 and (h.get("params", {}) as Dictionary).has("count"):
		out.append("%s: a roof carries one drum (count 1)" % what)
	var kinds: Variant = LevelBarrels.param(h, "kinds")
	if kinds is Array and not (kinds as Array).is_empty() and not ["oil", "explosive"].has(String(kinds[0])):
		out.append("%s: the drum on a roof is \"oil\" or \"explosive\", not '%s'" % [what, kinds[0]])
	if float(LevelBarrels.param(h, "roll_speed")) <= 0.0:
		out.append("%s: roll_speed is how fast it rolls over the roof, above 0 m/s" % what)
	var kinds_of: Array = f.get("kinds", [])
	for k: Variant in kinds_of:
		var spec: Dictionary = LevelCatalog.VEHICLES.get(String(k), {})
		if not spec.is_empty() and (bool(spec.get("fixture", false)) or (spec.get("tops", []) as Array).is_empty()):
			out.append("%s: a %s has no roof for a drum" % [what, k])

# ---- the clock ---------------------------------------------------------------------------------

## The window, in plan time, in which the drum sweeps the roof: [t0, t1] (empty before the fire).
static func window(sim: LevelSim, h: Dictionary) -> Array:
	var st: Dictionary = sim.hazard_switch(String(h.id)).get(STATE, {})
	if st.is_empty() or st.has("none"):
		return []
	var ht := sim.hazard_time()
	var t0 := sim.time + float(st.tf) + float(h.warn) - ht
	return [t0, t0 + float(st.dist) / speed(h)]

# ---- the plan ----------------------------------------------------------------------------------

## LevelSim.step (through LevelBarrels.after), each step: on the first step
## after the fire it finds the vehicle; while the window is to come or under
## way the vehicle's roof ends at the roll; after it the roof is given back.
static func after(sim: LevelSim, h: Dictionary) -> void:
	var tf := LevelBarrels.fired_at(sim, h)
	if is_nan(tf):
		return
	var sw: Dictionary = sim.hazard_switch(String(h.id))
	var vid := vehicle_id(sim.plan.def, h)
	if not sw.has(STATE):
		var v0 := sim.find(vid)
		if v0.is_empty() or v0.has("gone") or bool(v0.wreck) or bool(v0.get("off", false)):
			sw[STATE] = {"none": true}
			sim.log.append({"t": sim.time, "what": "roof_drum", "id": vid, "hazard": String(h.id), "none": true,
				"why": "%s is not on the road when %s is fired" % [vid, h.id]})
			return
		sw[STATE] = {"tf": tf, "vid": vid, "dist": roll_dist(h, String(v0.kind)), "kind": String(v0.kind)}
		var w0 := window(sim, h)
		sim.log.append({"t": sim.time, "what": "roof_drum", "id": vid, "hazard": String(h.id), "t0": w0[0], "t1": w0[1], "s": float(v0.s),
			"side": float(v0.side), "why": "the strap of %s's drum snaps on %s: it rolls %s at %.1f s" % [h.id, vid, LevelBarrels.param(h, "roll"), float(w0[0])]})
	var st: Dictionary = sw[STATE]
	if st.has("none") or st.has("done"):
		return
	var v := sim.find(String(st.vid))
	if v.is_empty():
		st.done = true
		return
	var w := window(sim, h)
	v[KEY] = {"hz": String(h.id), "t0": w[0], "t1": w[1]}
	var cur := float(v.get(LevelHold.ROOF_UNTIL, INF))
	var other := float(st.prev) if st.has("applied") and is_equal_approx(cur, float(st.applied)) else cur
	if sim.time >= float(w[1]):
		# Off the roof: whatever else ends the roof stays, the drum's end goes.
		if is_inf(other):
			v.erase(LevelHold.ROOF_UNTIL)
		else:
			v[LevelHold.ROOF_UNTIL] = other
		st.done = true
		sim.log.append({"t": sim.time, "what": "roof_drum_off", "id": String(st.vid), "hazard": String(h.id), "why": "%s's drum is off %s" % [h.id, st.vid]})
		return
	st.prev = other
	st.applied = minf(other, float(w[0]))
	v[LevelHold.ROOF_UNTIL] = float(st.applied)

# ---- the trace ---------------------------------------------------------------------------------

static func snap(v: Dictionary, s: Dictionary) -> void:
	if v.has(KEY):
		s[KEY] = (v[KEY] as Dictionary).duplicate()

# ---- the routes --------------------------------------------------------------------------------

## A landing on the drum's roof from LAND_LEAD before its roll until it is off is refused.
static func flight_hit(frame: Dictionary, b: Dictionary, w: Dictionary) -> bool:
	if not b.has(KEY):
		return false
	var win: Dictionary = b[KEY]
	var land := float(frame.t) + float(w.air)
	return land > float(win.t0) - LAND_LEAD and land < float(win.t1) + 0.1

# ---- the validator -----------------------------------------------------------------------------

static func findings(plan: LevelPlan, traces: Array, h: Dictionary) -> Array:
	var out: Array = []
	var bad := 0
	var rolls: Array = []
	for pair: Array in traces:
		var tr: LevelTrace = pair[1]
		for e: Dictionary in tr.log:
			if String(e.what) != "roof_drum" or String(e.get("hazard", "")) != String(h.id):
				continue
			if bool(e.get("none", false)):
				bad += 1
				out.append(LevelBulldozer._f(false, "In %s, at %s s: drum '%s' is fired when %s is not on the road. Fix: fire it while %s drives." % [
					pair[0], LevelBulldozer._n(float(e.t)), h.id, e.id, e.id], h.at, e.t, [String(h.id)]))
				continue
			rolls.append("in %s from %s to %s s" % [pair[0], LevelBulldozer._n(float(e.t0)), LevelBulldozer._n(float(e.t1))])
	if bad == 0:
		var vid := vehicle_id(plan.def, h)
		out.append(LevelBulldozer._f(true, "Drum '%s' on %s's roof: its strap snaps and it rocks lit for %s s on %s, then rolls %s%s at %s m/s and falls off; %s" % [
			h.id, vid, LevelBulldozer._n(float(h.warn)), plan.difficulty, LevelBarrels.param(h, "roll"), "" if along(h) else " to the %s" % LevelBarrels.param(h, "side"),
			LevelBulldozer._n(speed(h)), ("the roof is swept %s (no rider, no landing then)." % "; ".join(rolls)) if not rolls.is_empty()
			else "nothing fires it in the live plan."], h.at, null, [String(h.id)]))
	return out

# ---- the map -----------------------------------------------------------------------------------

## At `at` in the vehicle's lane: a drum (a circle) on a roof (a box) and an
## arrow the way it rolls off; the warning and the vehicle above it.
static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float, h: Dictionary) -> void:
	var at := float(h.at)
	if at < s0 or at > s1:
		return
	var lane := float(int((h.lanes as Array)[0]))
	strip.svg.open("roofdrum-%s" % MapSvg.safe_id(String(h.id)))
	var x := strip.x_of(at, s0)
	var y := strip.y_of_lane(lane, road_top)
	strip.svg.rect(x - 10.0, y - 4.0, 20.0, 8.0, "none", "#8a4b08", 1.0)
	var fill := "#d0302a" if kind_of(h) == "explosive" else "#5b3a1a"
	strip.svg.circle(x, y, 3.2, fill, "#222222", 0.8)
	if along(h):
		strip.svg.line(x, y, x - 16.0, y, "#8a4b08", 1.4)
		strip.svg.polygon(PackedVector2Array([Vector2(x - 19.0, y), Vector2(x - 15.0, y - 3.0), Vector2(x - 15.0, y + 3.0)]), "#8a4b08")
	else:
		# Left of the driving line is up the strip (lane 1 on top).
		var dy := -12.0 if dir_of(h) < 0.0 else 12.0
		strip.svg.line(x, y, x, y + dy, "#8a4b08", 1.4)
		strip.svg.polygon(PackedVector2Array([Vector2(x, y + dy * 1.25), Vector2(x - 3.0, y + dy), Vector2(x + 3.0, y + dy)]), "#8a4b08")
	strip.svg.text(x - 10.0, y - 8.0, "roof drum %s on %s, rolls %s" % [MapStyle.secs(float(h.warn)), vehicle_id(strip.plan.def, h), LevelBarrels.param(h, "roll")], 9.0, "#8a4b08", "start", true)
	strip.svg.close()
