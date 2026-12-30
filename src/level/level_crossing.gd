## A crossing: a second road at a right angle across the main road, with its
## own traffic coming across on the plan clock. This file is the plan side:
## where the cross road lies, where every cross vehicle is at a plan time, and
## what the signal shows. (The game side, the road, the bodies and the lamps,
## is LevelCrossRun.)
##
## Level data: road.crossings = [{id, at, lanes, warn, ride_out, flows: [..]}].
##   at        the cross road's middle, metres along the main road
##   lanes     its lanes, 3.6 m each. Cross lane 1 is the one nearest the level
##             start (the first one the runner comes to).
##   warn      seconds the signal shows before a group's first bumper reaches
##             the main road
##   ride_out  metres past the main road's paved edge where the cross road
##             ends: the marked line. A cross vehicle whose front reaches it
##             leaves the map, and a runner still on it is lost.
##   flows     the streams: {id, lane, from, kinds, speed, gaps, count, first,
##             every, variants}. `from` is "left" or "right": the side of the
##             main road it comes from. `first` is the plan time at which the
##             front bumper of its first vehicle reaches the main road's near
##             paved edge; with `every` above 0 the group of `count` vehicles
##             comes again every that many seconds.
##
## Cross traffic is a pure function of the plan clock. It never brakes, it
## reacts to nothing and nothing in the plan reacts to it: the validator
## proves that it and the main road's traffic are never in one place
## (findings()), and that is the author's job to arrange.
##
## A cross vehicle is in the plan's list like every other vehicle, marked
## `xr` (its crossing's id). In the main road's own measure its `s` is fixed
## (its cross lane's middle), its `side` moves, its `v` is 0 and `vs` is its
## speed sideways (m/s, positive to the right); its `lane` is 0 and `off`
## false. Its tops are its kind's, turned: their length lies along `side`,
## their width along `s`, the front toward the way it drives.
##
## What else is here, each called from one line in the file named:
##   part()        the builder's b.crossing(id) (LevelBuilder.crossing)
##   check()       what is wrong with the data (LevelDef.check)
##   step()        the cross vehicles of the moment in the plan simulation,
##                 logged "spawn" and "gone" ("left the map on <crossing>")
##                 (LevelSim.reset and step); snap() what a trace keeps
##   transfer()    reach to, from and between cross roofs (LevelReach.transfer)
##   flight_hit()  a jump across a cross lane hit by its traffic (LevelRoutes)
##   findings()    what the validator says about a crossing (LevelValidator)
## The map's part is MapCross. Loops elsewhere that pick a vehicle by its
## place in a lane leave cross vehicles out (`xr`).
class_name LevelCrossing
extends RefCounted

const KEY := "xr"
const DEFAULT_WARN := 2.5      # seconds; the outside review found 2.0 s too short to read from a roof at speed
const DEFAULT_RIDE_OUT := 18.0
## A group that comes again is looked for this many repeats either way.
const _SPAN := 2

## The level's crossings (an empty list for a level without one).
static func list(def: LevelDef) -> Array:
	return def.data.road.get("crossings", [])

static func find(def: LevelDef, crossing_id: String) -> Dictionary:
	for c: Dictionary in list(def):
		if String(c.id) == crossing_id:
			return c
	return {}

## Half the main road's paved width at a crossing: its lanes and a shoulder.
static func main_half(def: LevelDef) -> float:
	return float(def.lanes()) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER

## Half the cross road's paved width (its extent along the main road).
static func cross_half(c: Dictionary) -> float:
	return float(c.lanes) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER

## Main-road metres of the middle of a cross lane (1 is nearest the start).
static func lane_s(c: Dictionary, lane: int) -> float:
	return float(c.at) + (float(lane) - float(int(c.lanes) + 1) * 0.5) * LevelCatalog.LANE_WIDTH

## +1 for a stream that drives to the main road's right (it comes from the left), -1 for the other way.
static func dir_of(stream: Dictionary) -> float:
	return 1.0 if String(stream.get("from", "left")) == "left" else -1.0

## How far across a vehicle's front bumper is from the main road's centre line
## when it comes into the plan and when it leaves it, measured the way the
## stream drives (negative: not at the centre line yet).
static func enter_u(def: LevelDef, c: Dictionary) -> float:
	return -(main_half(def) + float(c.get("ride_out", DEFAULT_RIDE_OUT)))

static func exit_u(def: LevelDef, c: Dictionary) -> float:
	return main_half(def) + float(c.get("ride_out", DEFAULT_RIDE_OUT))

## The streams of a crossing as they are on a difficulty.
static func streams(c: Dictionary, difficulty: String) -> Array:
	var out: Array = []
	for st: Dictionary in c.get("flows", []):
		out.append(LevelDef.with_variant(st, difficulty))
	return out

static func kind_of(stream: Dictionary, j: int) -> String:
	var kinds: Array = stream.kinds
	return String(kinds[posmod(j, kinds.size())])

## Metres from the front bumper of a group's first vehicle back to the front
## bumper of its vehicle j.
static func behind(stream: Dictionary, j: int) -> float:
	var gaps: Array = stream.gaps
	var d := 0.0
	for i in j:
		d += float(LevelCatalog.VEHICLES[kind_of(stream, i)].length) + float(gaps[i % gaps.size()])
	return d

## The plan time at which the front bumper of vehicle j of group g reaches the
## main road's near paved edge.
static func arrival(stream: Dictionary, g: int, j: int) -> float:
	return float(stream.first) + float(g) * float(stream.get("every", 0.0)) + behind(stream, j) / maxf(float(stream.speed), 0.1)

## The groups of a stream that can have a vehicle between two plan times
## (inclusive numbers; one group, number 0, for a stream that comes once).
static func groups(def: LevelDef, c: Dictionary, stream: Dictionary, t0: float, t1: float) -> Vector2i:
	var every := float(stream.get("every", 0.0))
	if every <= 0.0:
		return Vector2i(0, 0)
	var speed := maxf(float(stream.speed), 0.1)
	var pass_time := (exit_u(def, c) - enter_u(def, c) + behind(stream, int(stream.count))) / speed
	var lo := floori((t0 - float(stream.first) - pass_time) / every) - _SPAN
	var hi := ceili((t1 - float(stream.first)) / every) + _SPAN
	return Vector2i(maxi(lo, 0), maxi(hi, 0))

## How far across the front bumper of vehicle j of group g is at plan time t,
## measured the way the stream drives from the main road's centre line. This
## holds outside the plan's window too: the game uses it for the approach.
static func front_u(def: LevelDef, stream: Dictionary, g: int, j: int, t: float) -> float:
	return -main_half(def) + float(stream.speed) * (t - arrival(stream, g, j))

## Every cross vehicle that is in the plan at plan time t, as plan vehicle
## entries (see the file's header for what marks them).
static func vehicles_at(plan: LevelPlan, t: float) -> Array:
	var out: Array = []
	var def := plan.def
	for c: Dictionary in list(def):
		var u_in := enter_u(def, c)
		var u_out := exit_u(def, c)
		for st: Dictionary in streams(c, plan.difficulty):
			var count := int(st.count)
			var span := groups(def, c, st, t, t)
			for g in range(span.x, span.y + 1):
				for j in count:
					var u := front_u(def, st, g, j, t)
					if u < u_in or u >= u_out:
						continue
					out.append(entry(c, st, g, j, u))
	return out

## The plan vehicle entry of vehicle j of group g of a stream whose front is
## `u` metres across.
static func entry(c: Dictionary, stream: Dictionary, g: int, j: int, u: float) -> Dictionary:
	var kind := kind_of(stream, j)
	var spec: Dictionary = LevelCatalog.VEHICLES[kind]
	var dir := dir_of(stream)
	var n := g * int(stream.count) + j
	return {"id": "%s#%d" % [stream.id, n], "flow": String(stream.id), "k": n, "kind": kind,
		"s": lane_s(c, int(stream.lane)), "side": dir * (u - float(spec.length) * 0.5),
		"lane": 0, "home": 0, "v": 0.0, "vs": dir * float(stream.speed), "base_speed": 0.0, "cruise": 0.0,
		"half": float(spec.width) * 0.5, "wreck": false, "wreck_t": -1.0, "why": "", "keep": 0.0, "off": false,
		KEY: String(c.id), "group": g, "j": j}

## What the crossing's signal knows at plan time t, for each side traffic can
## come from: {"left": {"in": s, "busy": bool}, "right": {..}}. `in` is the
## seconds until the next group's first bumper reaches the main road from
## that side (INF when none is coming); `busy` is true while a vehicle from
## that side is between the main road's paved edges. The lamps for a side
## show from `warn` seconds before an arrival until its group is clear.
static func signal_at(plan: LevelPlan, c: Dictionary, t: float) -> Dictionary:
	var def := plan.def
	var half := main_half(def)
	var out := {"left": {"in": INF, "busy": false}, "right": {"in": INF, "busy": false}}
	for st: Dictionary in streams(c, plan.difficulty):
		var side: Dictionary = out[String(st.get("from", "left"))]
		var span := groups(def, c, st, t, t + 60.0)
		for g in range(span.x, span.y + 1):
			var wait := arrival(st, g, 0) - t
			if wait >= 0.0:
				side["in"] = minf(float(side["in"]), wait)
			for j in int(st.count):
				var u := front_u(def, st, g, j, t)
				var length := float(LevelCatalog.VEHICLES[kind_of(st, j)].length)
				if u > -half and u - length < half:
					side.busy = true
	return out

## Whether a side's lamps show at plan time t (see signal_at).
static func lamp_on(plan: LevelPlan, c: Dictionary, t: float, side: String) -> bool:
	var sig: Dictionary = signal_at(plan, c, t)[side]
	return bool(sig.busy) or float(sig["in"]) <= float(c.get("warn", DEFAULT_WARN))

# ---- the builder -------------------------------------------------------------------------

## Limits a crossing is checked against (check()).
const MIN_WARN := 1.0
const RIDE_OUT_MIN := 8.0
const RIDE_OUT_MAX := 40.0
## Metres a crossing's paved width keeps from the finish and from a section start.
const CLEAR_OF := 60.0
## The swing of an upper road in or out (LevelUpper: 21.5 m sideways over 136 m).
const UPPER_SWING := 136.0
## An on-ramp's length before it joins (the design's 150 m).
const ENTRY_RUN := 150.0
const MAX_LANES := 4
const MAX_SPEED := 45.0
## What a stream's difficulty variant may change.
const STREAM_VARIANT_KEYS := ["speed", "gaps", "count", "first", "every", "kinds"]

## b.crossing(id): a crossing at `at`, then its streams (LevelBuilder.crossing).
static func part(b: LevelBuilder, crossing_id: String) -> Part:
	var c := {"id": crossing_id, "at": 0.0, "lanes": 2, "warn": DEFAULT_WARN, "ride_out": DEFAULT_RIDE_OUT, "flows": []}
	if not LevelBuilder._is_id(crossing_id, true):
		b._err("crossing id '%s' must be lower-case letters, digits, dashes, dots or underscores" % crossing_id)
	if not b.d.road.has("crossings"):
		b.d.road["crossings"] = []
	for o: Dictionary in b.d.road.crossings:
		if String(o.id) == crossing_id:
			b._err("crossing id '%s' is already used; this one is left out" % crossing_id)
			return Part.new(b, c)
	b._lines["crossing '%s'" % crossing_id] = b._where()
	(b.d.road.crossings as Array).append(c)
	return Part.new(b, c)

## A crossing being written: b.crossing("x1").at(420).lanes(2).warn(2.5).ride_out(18)
## then each stream: .traffic("x1_l").lane(1).from("left").kinds(["van"]).speed(14)...
class Part extends RefCounted:
	var b: LevelBuilder
	var c: Dictionary
	func _init(p_b: LevelBuilder, p_c: Dictionary) -> void:
		b = p_b
		c = p_c

	## The cross road's middle, metres along the main road (scaled like every place along it).
	func at(distance: float) -> Part:
		c.at = LevelTuning.along(distance)
		return self

	## Its lanes, 3.6 m each; cross lane 1 is the one nearest the level start.
	func lanes(count: int) -> Part:
		c.lanes = count
		return self

	## Seconds the signal and the horn give before a group's first bumper reaches the main road.
	func warn(seconds: float) -> Part:
		c.warn = seconds
		return self

	## Metres past the main road's paved edge where the cross road ends: the marked line.
	func ride_out(metres: float) -> Part:
		c.ride_out = metres
		return self

	## A stream of cross traffic, in one cross lane.
	func traffic(stream_id: String) -> Stream:
		var st := {"id": stream_id, "lane": 1, "from": "left", "kinds": [], "speed": LevelTuning.along(14.0),
			"gaps": [LevelTuning.gap(8.0)], "count": 1, "first": 0.0, "every": 0.0, "variants": {}}
		if not LevelBuilder._is_id(stream_id, true):
			b._err("crossing '%s': traffic id '%s' must be lower-case letters, digits, dashes, dots or underscores" % [c.id, stream_id])
		b._lines["crossing '%s' traffic '%s'" % [c.id, stream_id]] = b._where()
		(c.flows as Array).append(st)
		return Stream.new(self, st)

## One stream of a crossing being written.
class Stream extends RefCounted:
	var part: Part
	var st: Dictionary
	func _init(p_part: Part, p_st: Dictionary) -> void:
		part = p_part
		st = p_st

	## Its cross lane (1 is nearest the level start).
	func lane(index: int) -> Stream:
		st.lane = index
		return self

	## "left" or "right": the side of the main road it comes from.
	func from(side: String) -> Stream:
		st.from = side
		return self

	## The kinds, repeated in this order through each group.
	func kinds(list: Array) -> Stream:
		st.kinds = list.duplicate()
		return self

	## Its speed across, m/s (scaled with the traffic).
	func speed(metres_per_second: float) -> Stream:
		st.speed = LevelTuning.along(metres_per_second)
		return self

	## The bumper-to-bumper gaps in a group, repeating (scaled with the jump).
	func gaps(list: Array) -> Stream:
		st.gaps = list.map(func(x: Variant) -> float: return LevelTuning.gap(float(x)))
		return self

	func gap(metres: float) -> Stream:
		st.gaps = [LevelTuning.gap(metres)]
		return self

	## Vehicles in a group.
	func count(vehicles: int) -> Stream:
		st.count = vehicles
		return self

	## The plan time at which the group's first front bumper reaches the main road's near paved edge.
	func first(seconds: float) -> Stream:
		st.first = seconds
		return self

	## The group comes again every that many seconds (0: once).
	func every(seconds: float) -> Stream:
		st.every = seconds
		return self

	## What changes on "easy" or "brutal": .on("easy", {"every": 9.0, "speed": 11}).
	func on(difficulty: String, changes: Dictionary) -> Stream:
		part.b._variant(st, "crossing '%s' traffic" % part.c.id, difficulty, changes)
		return self

	## The next stream of the same crossing.
	func traffic(stream_id: String) -> Stream:
		return part.traffic(stream_id)

# ---- checking the data ---------------------------------------------------------------------

## Everything wrong with a level's crossings as data (LevelDef.check() calls
## this): where a crossing may lie, and its streams' numbers on every difficulty.
static func check(def: LevelDef, out: Array[String]) -> void:
	var list: Variant = def.data.road.get("crossings", [])
	if typeof(list) != TYPE_ARRAY:
		out.append("road crossings must be a list")
		return
	var taken := {}
	for f: Dictionary in def.data.flows:
		taken[String(f.get("id", ""))] = "flow"
	for h: Dictionary in def.data.hazards:
		taken[String(h.get("id", ""))] = "hazard"
	var seen := {}
	var spans: Array = []
	for c: Dictionary in list:
		var what := "crossing '%s'" % c.get("id", "")
		if String(c.get("id", "")) == "" or seen.has(c.get("id", "")):
			out.append("%s needs an id of its own" % what)
		seen[c.get("id", "")] = true
		var lanes := int(c.get("lanes", 0))
		if lanes < 1 or lanes > MAX_LANES:
			out.append("%s has %d lanes; 1 to %d are supported" % [what, lanes, MAX_LANES])
			continue
		_check_place(def, c, what, out)
		var lo := float(c.get("at", 0.0)) - cross_half(c)
		var hi := float(c.get("at", 0.0)) + cross_half(c)
		for sp: Array in spans:
			if lo < float(sp[1]) and hi > float(sp[0]):
				out.append("%s overlaps crossing '%s'" % [what, sp[2]])
		spans.append([lo, hi, String(c.get("id", ""))])
		if float(c.get("warn", DEFAULT_WARN)) < MIN_WARN:
			out.append("%s: warn %s s is under the %s s a forced move needs" % [what, c.get("warn"), MIN_WARN])
		var ride := float(c.get("ride_out", DEFAULT_RIDE_OUT))
		if ride < RIDE_OUT_MIN or ride > RIDE_OUT_MAX:
			out.append("%s: ride_out %s m is outside %s to %s m" % [what, ride, RIDE_OUT_MIN, RIDE_OUT_MAX])
		if (c.get("flows", []) as Array).is_empty():
			out.append("%s has no traffic: add .traffic(id)..." % what)
		for st: Dictionary in c.get("flows", []):
			var sid := String(st.get("id", ""))
			var swhat := "%s traffic '%s'" % [what, sid]
			if sid == "" or taken.has(sid):
				out.append("%s: its id must be its own (%s)" % [swhat, ("a %s is called that" % taken[sid]) if taken.has(sid) else "it has none"])
			taken[sid] = "crossing stream"
			for diff: String in st.get("variants", {}):
				if not ["easy", "brutal", "extreme"].has(diff):
					out.append("%s: a variant is for easy, brutal or extreme, not '%s'" % [swhat, diff])
				for key: String in st.variants[diff]:
					if not STREAM_VARIANT_KEYS.has(key):
						out.append("%s: the %s variant cannot change '%s' (it may change %s)" % [swhat, diff, key, ", ".join(STREAM_VARIANT_KEYS)])
			var said := {}
			for diff: String in LevelCatalog.DIFFICULTIES:
				for m: String in _check_stream(def, c, LevelDef.with_variant(st, diff), swhat):
					if not said.has(m):
						said[m] = true
						out.append(m if diff == "standard" else "%s (on %s)" % [m, diff])

## Where a crossing lies: a straight, level stretch of the main road, clear
## of the road's features, the finish and the section starts, and of hazards.
static func _check_place(def: LevelDef, c: Dictionary, what: String, out: Array[String]) -> void:
	var at := float(c.get("at", 0.0))
	var half := cross_half(c)
	var lo := at - half
	var hi := at + half
	var length := def.road_length()
	if lo < 0.0 or hi > length:
		out.append("%s: %s m is off the road (its paved width must lie within 0 to %.0f m)" % [what, at, length])
		return
	var s := 0.0
	for p: Dictionary in def.data.road.pieces:
		var n := absf(deg_to_rad(float(p.arc))) * float(p.radius) if p.has("arc") else float(p.get("straight", 0.0))
		if s < hi and s + n > lo:
			if p.has("arc"):
				out.append("%s: it lies on an arc (%s to %s m); a crossing needs a straight" % [what, snappedf(s, 0.1), snappedf(s + n, 0.1)])
			elif float(p.get("rise", 0.0)) != 0.0:
				out.append("%s: it lies on a slope (%s to %s m); a crossing needs level road" % [what, snappedf(s, 0.1), snappedf(s + n, 0.1)])
		s += n
	var road: Dictionary = def.data.road
	var feature := func(kind: String, fid: Variant, a: float, z: float) -> void:
		if lo < z and hi > a:
			out.append("%s: it is over %s '%s' (%s to %s m)" % [what, kind, fid, snappedf(a, 0.1), snappedf(z, 0.1)])
	for g: Dictionary in road.get("gaps", []):
		feature.call("gap", g.id, float(g.from), float(g.to))
	for e: Dictionary in road.get("exits", []):
		feature.call("exit", e.id, float(e.at) - LevelSim.EXIT_APPROACH, float(e.at) + float(e.get("length", 30.0)))
	for e: Dictionary in road.get("entries", []):
		feature.call("on-ramp", e.id, float(e.at) - ENTRY_RUN, float(e.at))
	for r: Dictionary in road.get("ramps", []):
		feature.call("ramp", r.id, float(r.at) - float(r.get("length", 8.0)), float(r.at) + float(r.get("length", 8.0)))
	for k: Dictionary in road.get("kickers", []):
		feature.call("kicker", k.id, float(k.at) - float(k.get("length", 20.0)), float(k.at))
	for u: Dictionary in road.get("upper", []):
		feature.call("upper road", u.id, float(u.from) - UPPER_SWING, float(u.to) + UPPER_SWING)
	var near := func(name: String, at_s: float) -> void:
		var apart := maxf(lo - at_s, at_s - hi)
		if apart < CLEAR_OF:
			out.append("%s: its paved width is %s m from %s; keep %s m" % [what, snappedf(maxf(apart, 0.0), 0.1), name, CLEAR_OF])
	near.call("the finish", def.finish_at())
	for sec: Dictionary in def.data.sections:
		near.call("the start of section '%s'" % sec.id, float(sec.at))
	for h: Dictionary in def.data.hazards:
		var span := _hazard_span(h)
		if lo < span.y and hi > span.x:
			out.append("%s: hazard '%s' (%s to %s m) is inside its footprint" % [what, h.id, snappedf(span.x, 0.1), snappedf(span.y, 0.1)])

## Where along the main road a hazard stands: from its `at` to its `to`, or
## its length about its `at`, or just its place.
static func _hazard_span(h: Dictionary) -> Vector2:
	var at := float(h.get("at", 0.0))
	var params: Dictionary = h.get("params", {})
	if params.has("to") and float(params.to) > at:
		return Vector2(at, float(params.to))
	var length := float(params.get("length", LevelCatalog.HAZARDS.get(String(h.get("type", "")), {}).get("params", {}).get("length", 0.0)))
	return Vector2(at - length * 0.5, at + length * 0.5)

## The problems of one stream as it is on one difficulty.
static func _check_stream(def: LevelDef, c: Dictionary, st: Dictionary, what: String) -> Array:
	var out: Array = []
	var lane := int(st.get("lane", 0))
	if lane < 1 or lane > int(c.lanes):
		out.append("%s: lane %d does not exist (cross lanes are 1 to %d)" % [what, lane, int(c.lanes)])
	if not ["left", "right"].has(String(st.get("from", ""))):
		out.append("%s: from must be \"left\" or \"right\", not '%s'" % [what, st.get("from", "")])
	var kinds: Array = st.get("kinds", [])
	if kinds.is_empty():
		out.append("%s has no vehicle kinds: call .kinds([...])" % what)
	var bad_kind := false
	for k: Variant in kinds:
		var spec: Dictionary = LevelCatalog.VEHICLES.get(String(k), {})
		if spec.is_empty():
			out.append("%s: unknown vehicle kind '%s'" % [what, k])
			bad_kind = true
		elif not bool(spec.get("built", false)) or bool(spec.get("fixture", false)) or bool(spec.get("prop", false)):
			out.append("%s: '%s' is not a vehicle that is built to drive" % [what, k])
			bad_kind = true
		elif bool(spec.get("explodes", false)):
			out.append("%s: '%s' explodes, and a cross vehicle cannot burn or blow up: it keeps to its clock" % [what, k])
	var speed := float(st.get("speed", 0.0))
	if speed <= 0.0 or speed > MAX_SPEED:
		out.append("%s: speed %s m/s must be above 0 and at most %s" % [what, speed, MAX_SPEED])
	var count := int(st.get("count", 0))
	if count < 1:
		out.append("%s: count must be 1 or more" % what)
	var gaps: Array = st.get("gaps", [])
	if gaps.is_empty():
		out.append("%s has no gap: call .gap(metres) or .gaps([...])" % what)
	for g: Variant in gaps:
		if count > 1 and float(g) < LevelCatalog.MIN_GAP:
			out.append("%s: a gap of %s m is under the %s m vehicles keep bumper to bumper" % [what, snappedf(float(g), 0.01), LevelCatalog.MIN_GAP])
			break
	var every := float(st.get("every", 0.0))
	if every < 0.0:
		out.append("%s: every must be 0 (once) or above" % what)
	elif every > 0.0 and not bad_kind and not kinds.is_empty() and not gaps.is_empty() and speed > 0.0 and count >= 1:
		var pass_t := pass_time(st)
		if every < pass_t:
			out.append("%s: every %s s is shorter than the %s s the group takes to pass; the next group would run into it" % [what, every, snappedf(pass_t, 0.01)])
	return out

## Seconds a group of a stream takes to pass one point, with one gap after it
## before the next group may come: the shortest `every`.
static func pass_time(stream: Dictionary) -> float:
	var count := int(stream.count)
	var last := float(LevelCatalog.VEHICLES[kind_of(stream, count - 1)].length)
	var least := INF
	for g: Variant in stream.gaps:
		least = minf(least, float(g))
	return (behind(stream, count - 1) + last + least) / maxf(float(stream.speed), 0.1)

# ---- the plan simulation -------------------------------------------------------------------

## Once a plan step (LevelSim.step, after the main road's traffic has come in,
## and LevelSim.reset): sim.vehicles then holds exactly vehicles_at(plan,
## sim.time) for the cross entries. One that has come in is logged "spawn";
## one that has reached the marked line is logged "gone", why "left the map on
## <crossing>", which is what a rider still on it is told. Nothing is kept in
## the simulation: the entries are worked out from the clock again every step,
## so a clone and a restart formation need nothing of their own. An entry
## that stays keeps whatever else is put on it (the game's `held`); the plan's
## own fields are written over.
static func step(sim: LevelSim) -> void:
	if list(sim.plan.def).is_empty():
		return
	var now: Array = vehicles_at(sim.plan, sim.time)
	var by_id := {}
	for e: Dictionary in now:
		by_id[String(e.id)] = e
	var kept: Array = []
	var had := {}
	for v: Dictionary in sim.vehicles:
		if not v.has(KEY):
			kept.append(v)
			continue
		var e: Dictionary = by_id.get(String(v.id), {})
		if e.is_empty():
			sim.log.append({"t": sim.time, "what": "gone", "id": v.id, "why": "left the map on %s" % v[KEY]})
			continue
		v.merge(e, true)
		had[String(v.id)] = true
		kept.append(v)
	for e: Dictionary in now:
		if not had.has(String(e.id)):
			kept.append(e)
			sim.log.append({"t": sim.time, "what": "spawn", "id": e.id, "why": "comes across %s" % e[KEY]})
	sim.vehicles = kept

## What a trace frame keeps of a cross vehicle (LevelTrace._grab): its crossing and its speed across.
static func snap(v: Dictionary, out: Dictionary) -> void:
	if v.has(KEY):
		out[KEY] = v[KEY]
		out.vs = v.vs

# ---- reach ---------------------------------------------------------------------------------

## A vehicle's standing surfaces as they lie on the ground at the moment of a
## trace frame: [{s0, s1, l0, l1, h, i}], `s` along the main road, `l`
## sideways (metres right of the driving line), `h` above the main road, `i`
## the top's number in the kind's list. A cross vehicle's tops are its kind's
## turned to the way it drives: their length along `side`, their width along
## `s`, the front toward its speed across. Anything else is LevelReach's:
## length along `s` (an oncoming vehicle's turned end for end).
static func rects(v: Dictionary) -> Array:
	var out: Array = []
	var y := float(v.get("y", 0.0))
	if v.has(KEY):
		var dir := 1.0 if float(v.get("vs", 0.0)) >= 0.0 else -1.0
		var tops: Array = LevelCatalog.VEHICLES[String(v.kind)].tops
		for i in tops.size():
			var t: Array = tops[i]
			var a := float(v.side) + dir * float(t[0])
			var b := float(v.side) + dir * float(t[1])
			var centre := float(v.s) - dir * LevelCatalog.top_side(t)
			out.append({"s0": centre - float(t[3]) * 0.5, "s1": centre + float(t[3]) * 0.5,
				"l0": minf(a, b), "l1": maxf(a, b), "h": float(t[2]) + y, "i": i})
	else:
		var tops: Array = LevelOncoming.tops_of(v)
		for i in tops.size():
			var t: Array = tops[i]
			var centre := float(v.side) + LevelCatalog.top_side(t)
			out.append({"s0": float(v.s) + float(t[0]), "s1": float(v.s) + float(t[1]),
				"l0": centre - float(t[3]) * 0.5, "l1": centre + float(t[3]) * 0.5, "h": float(t[2]) + y, "i": i})
	return out

## A vehicle's velocity on the ground: (along the main road, sideways).
static func velocity(v: Dictionary) -> Vector2:
	return Vector2(float(v.get("v", 0.0)), float(v.get("vs", 0.0)))

## Can a runner on vehicle `a` get onto vehicle `b` now, where either of them
## is a cross vehicle? The arguments and the result are LevelReach.transfer's
## ({ok, air, needs, slack, from_top, to_top, to_index, pa, pb, la, lb}),
## which hands such pairs here.
##
## Both roofs are rectangles on the ground, each moving with its own two-axis
## velocity. The runner leaves with roof a's velocity plus up to `speed` x
## `margin` in any direction, rises and falls as LevelReach.air_time and
## air_time_double say for the two tops' heights, and must come down inside
## roof b (`edge` inside its sides) where b is at the moment of landing, not
## where it is at take-off: from a truck doing 22 m/s, a cross roof 2.5 m
## wide is under the runner for about a tenth of a second, so only the
## landing moment counts. As for oncoming roofs, the jump is judged by its two
## ends: the flight is not checked against either vehicle's hull.
##
## `from_top` and `to_top` are the tops as they lie on the main road's ruler,
## [from, to, height, width] about the vehicle's middle in `s` (for a cross
## vehicle: its width along `s`, its length as the width). `pa` and `la` are
## the take-off point on the ground, metres ahead of and right of a's middle;
## `pb` and `lb` the landing point in a's frame, so that on the ground it is
## a.s + pb + a.v x air ahead and a.side + lb + a.vs x air to the right.
static func transfer(a: Dictionary, b: Dictionary, speed: float, allow_double: bool, margin := 1.0, edge := 0.3, from_top := -1) -> Dictionary:
	var best := {"ok": false, "air": 0.0, "needs": "", "slack": -INF}
	var ra := rects(a)
	var rb := rects(b)
	var known := from_top >= 0 and from_top < ra.size()
	var usable: Array = LevelReach.tops_from(String(a.kind), from_top, speed, allow_double) if known else []
	var plain: Array = LevelReach.tops_from(String(a.kind), from_top, speed, false) if known and allow_double else usable
	var dv := velocity(b) - velocity(a)
	for ta: Dictionary in ra:
		if known and not usable.has(int(ta.i)):
			continue
		for tb: Dictionary in rb:
			var w := _rect_jump(a, ta, tb, dv, speed, allow_double, margin, edge)
			if known and bool(w.ok) and not plain.has(int(ta.i)):
				w.needs = "double jump"      # to get to that take-off top on the vehicle itself
			var better: bool
			if bool(w.ok):
				better = not bool(best.ok) or (w.needs == "jump" and best.needs != "jump") \
					or (w.needs == best.needs and float(w.slack) > float(best.slack))
			else:
				better = not bool(best.ok) and float(w.slack) > float(best.slack)
			if better:
				best = w
				best.to_index = int(tb.i)
	return best

## One top to another (rects()), `dv` b's velocity less a's.
static func _rect_jump(a: Dictionary, ta: Dictionary, tb: Dictionary, dv: Vector2, speed: float, allow_double: bool,
		margin: float, edge: float) -> Dictionary:
	var a_s := float(a.s)
	var a_l := float(a.side)
	var from_top := [float(ta.s0) - a_s, float(ta.s1) - a_s, float(ta.h), float(ta.l1) - float(ta.l0)]
	var to_top := [float(tb.s0) - a_s, float(tb.s1) - a_s, float(tb.h), float(tb.l1) - float(tb.l0)]
	var best := {"ok": false, "air": 0.0, "needs": "", "slack": -INF, "from_top": from_top, "to_top": to_top}
	var rise := float(tb.h) - float(ta.h)
	for use_double: bool in [false, true]:
		if use_double and not allow_double:
			continue
		var air := LevelReach.air_time_double(rise) if use_double else LevelReach.air_time(rise)
		if air < 0.0:
			continue
		var needs := "double jump" if use_double else "jump"
		var reach := speed * air * margin
		# In a's frame: where b's top is at the moment the runner comes down.
		var take_s := _shrunk(float(ta.s0), float(ta.s1), edge)
		var take_l := _shrunk(float(ta.l0), float(ta.l1), edge)
		var land_s := _shrunk(float(tb.s0), float(tb.s1), edge) + Vector2.ONE * dv.x * air
		var land_l := _shrunk(float(tb.l0), float(tb.l1), edge) + Vector2.ONE * dv.y * air
		var ps := _closest(take_s, land_s)
		var pl := _closest(take_l, land_l)
		var slack := reach - Vector2(ps.y - ps.x, pl.y - pl.x).length()
		if slack < 0.0:
			if slack > float(best.slack):
				best = {"ok": false, "air": air, "needs": needs, "slack": slack, "from_top": from_top, "to_top": to_top}
			continue
		return {"ok": true, "air": air, "needs": needs, "slack": slack, "from_top": from_top, "to_top": to_top,
			"pa": ps.x - a_s, "pb": ps.y - a_s, "la": pl.x - a_l, "lb": pl.y - a_l}
	return best

## An interval drawn in by `edge` at both ends (to its middle when it is narrower).
static func _shrunk(lo: float, hi: float, edge: float) -> Vector2:
	if hi - lo <= 2.0 * edge:
		return Vector2.ONE * (lo + hi) * 0.5
	return Vector2(lo + edge, hi - edge)

## The nearest points of two intervals: (on the first, on the second); the
## middle of their overlap when they overlap.
static func _closest(p: Vector2, q: Vector2) -> Vector2:
	if p.y < q.x:
		return Vector2(p.y, q.x)
	if q.y < p.x:
		return Vector2(p.x, q.y)
	var m := (maxf(p.x, q.x) + minf(p.y, q.y)) * 0.5
	return Vector2(m, m)

# ---- the route search ----------------------------------------------------------------------

## Samples along a flight for flight_hit.
const FLIGHT_SAMPLES := 32

## A jump from `a` to `b` (trace vehicles) that LevelReach found (`w`): is the
## runner hit on the way by a cross vehicle? The id of that vehicle, or "".
## The flight runs straight on the ground from the take-off point to the
## landing point at the runner's height above the take-off top, while every
## cross vehicle drives on across; it is hit where it is lower than a cross
## vehicle's highest point (its hull) inside its body. A cross lane that is
## empty at take-off need not be when the runner is over it.
static func flight_hit(frame: Dictionary, a: Dictionary, b: Dictionary, w: Dictionary) -> String:
	if not w.has("pa"):
		return ""
	var air := float(w.air)
	var p0 := Vector2(float(a.s) + float(w.pa), float(a.side) + float(w.la))
	var p1 := Vector2(float(a.s) + float(w.pb), float(a.side) + float(w.lb)) + velocity(a) * air
	var y0 := float(w.from_top[2]) + float(a.get("y", 0.0))
	var use_double := String(w.needs) == "double jump"
	var lo := Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y))
	var hi := Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y))
	for o: Dictionary in frame.vehicles:
		if not o.has(KEY) or String(o.id) == String(a.id) or String(o.id) == String(b.id):
			continue
		var spec: Dictionary = LevelCatalog.VEHICLES[String(o.kind)]
		var half_s := float(spec.width) * 0.5 + LevelReach.BODY_RADIUS
		var half_l := float(spec.length) * 0.5 + LevelReach.BODY_RADIUS
		var vs := float(o.get("vs", 0.0))
		var l_a := float(o.side) + minf(0.0, vs * air) - half_l
		var l_b := float(o.side) + maxf(0.0, vs * air) + half_l
		if float(o.s) + half_s < lo.x or float(o.s) - half_s > hi.x or l_b < lo.y or l_a > hi.y:
			continue            # nowhere near the flight
		var top := maxf(float(spec.top), LevelReach.hull_top(String(o.kind)))
		for k in range(1, FLIGHT_SAMPLES):
			var f := float(k) / float(FLIGHT_SAMPLES)
			var t := air * f
			if y0 + LevelReach.arc_height(t, use_double) >= top:
				continue
			var p := p0.lerp(p1, f)
			if absf(p.x - float(o.s)) <= half_s and absf(p.y - (float(o.side) + vs * t)) <= half_l:
				return String(o.id)
	return ""

# ---- the validator -------------------------------------------------------------------------

## Metres a cross vehicle keeps clear of every other vehicle along its way.
const CLEAR := 2.0

## What the validator says about a level's crossings (its traffic rule calls
## this with the live plan and every restart formation), in its finding shape
## {ok, text, at, t, ids}:
##   (a) a cross vehicle and any other vehicle in one place in any frame (its
##       body and CLEAR metres along its way, against the other's body);
##   (b) a rider's forced move: from the first moment the safe line's runner
##       can land on a cross roof to the moment it is lost at the marked line
##       is at least the forced-move warning (LevelCatalog.WARN_FORCED_MOVE),
##       judged like a vehicle that takes an exit;
##   (c) per crossing, what the plan makes of it.
static func findings(plan: LevelPlan, traces: Array) -> Array:
	var out: Array = []
	var def := plan.def
	if list(def).is_empty():
		return out
	var clashes := 0
	for pair: Array in traces:
		var tr: LevelTrace = pair[1]
		var seen := {}
		for frame: Dictionary in tr.frames:
			for x: Dictionary in frame.vehicles:
				if not x.has(KEY):
					continue
				var bx := body(x)
				for o: Dictionary in frame.vehicles:
					if String(o.id) == String(x.id):
						continue
					var key := "%s|%s" % ([o.id, x.id] if o.has(KEY) and String(o.id) < String(x.id) else [x.id, o.id])
					if seen.has(key):
						continue
					var bo := body(o)
					if bx.s0 < bo.s1 and bx.s1 > bo.s0 and bx.l0 - CLEAR < bo.l1 and bx.l1 + CLEAR > bo.l0:
						seen[key] = true
						clashes += 1
						out.append(_clash(plan, String(pair[0]), frame, x, o))
	if clashes == 0:
		out.append({"ok": true, "text": "Cross traffic meets nothing in the live plan or any restart formation: every cross vehicle keeps %s m clear of every other vehicle along its way." % _num(CLEAR),
			"at": null, "t": null, "ids": []})
	out.append_array(_forced(plan, plan.live_trace()))
	for c: Dictionary in list(def):
		out.append(_summary(plan, c))
	return out

## A vehicle's body on the ground at a frame: {s0, s1, l0, l1}.
static func body(v: Dictionary) -> Dictionary:
	var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
	var along := float(spec.length) * 0.5
	var across := float(spec.width) * 0.5
	if v.has(KEY):
		var t := along
		along = across
		across = t
	return {"s0": float(v.s) - along, "s1": float(v.s) + along, "l0": float(v.side) - across, "l1": float(v.side) + across}

static func _clash(plan: LevelPlan, where: String, frame: Dictionary, x: Dictionary, o: Dictionary) -> Dictionary:
	var c := find(plan.def, String(x[KEY]))
	var near_edge := float(c.at) - cross_half(c)
	var fix: String
	if o.has(KEY):
		fix = "change the `first` or `every` of '%s' or of '%s' so that they cross apart" % [x.flow, o.flow]
	else:
		fix = "keep the main road clear while it crosses: hold its traffic short of the crossing (a traffic_stop before %s m, the near edge) or move '%s's `first` or `every`" % [
			_num(snappedf(near_edge, 1.0)), x.flow]
	return {"ok": false, "text": "In %s, cross vehicle %s (crossing %s) and %s are in one place at %s s near %s m: cross traffic keeps to its clock and stops for nothing, so it needs %s m clear along its way. Fix: %s." % [
		where, x.id, x[KEY], o.id, _num(snappedf(float(frame.t), 0.1)), _num(snappedf(float(x.s), 1.0)), _num(CLEAR), fix],
		"at": snappedf(float(x.s), 0.1), "t": snappedf(float(frame.t), 0.1), "ids": [String(x.id), String(o.id)]}

## (b): per stream, the shortest time from the first landing on one of its
## vehicles to the marked line.
static func _forced(plan: LevelPlan, live: LevelTrace) -> Array:
	var out: Array = []
	var need := LevelCatalog.WARN_FORCED_MOVE
	var lost := {}
	for e: Dictionary in live.log:
		if e.what == "gone" and String(e.why).begins_with("left the map on "):
			lost[String(e.id)] = float(e.t)
	var worst := {}            # stream id -> {id, land, lost, from, runner}
	for runner: Dictionary in [LevelRoutes.safe()]:
		var first := {}            # cross id -> {land, from}
		for i in live.frames.size():
			var frame: Dictionary = live.frames[i]
			for x: Dictionary in frame.vehicles:
				# One still in the plan when the recording ends is never judged: its end is not known.
				if not x.has(KEY) or first.has(String(x.id)) or not lost.has(String(x.id)):
					continue
				for a: Dictionary in frame.vehicles:
					if String(a.id) == String(x.id) or bool(a.off) or bool(a.wreck) or absf(float(a.s) - float(x.s)) > LevelRoutes.SEARCH_RANGE:
						continue
					var w := LevelReach.transfer(a, x, float(runner.speed), bool(runner.double), float(runner.margin), float(runner.edge))
					# A landing counts only while the roof is still in the plan when the runner comes down.
					if bool(w.ok) and float(frame.t) + float(w.air) < float(lost[String(x.id)]):
						first[String(x.id)] = {"land": float(frame.t) + float(w.air), "from": String(a.id)}
						break
		for id: String in first:
			var flow := id.get_slice("#", 0)
			var until := float(lost[id])
			var window := until - float(first[id].land)
			if not worst.has(flow) or window < float(worst[flow].window):
				worst[flow] = {"id": id, "land": float(first[id].land), "lost": until, "from": String(first[id].from), "window": window, "runner": String(runner.name)}
	for c: Dictionary in list(plan.def):
		for st: Dictionary in streams(c, plan.difficulty):
			var sid := String(st.id)
			if not worst.has(sid):
				out.append({"ok": true, "text": "Cross traffic '%s' (crossing %s): the safe line's runner can never land on it, so it forces no move." % [sid, c.id],
					"at": snappedf(lane_s(c, int(st.lane)), 0.1), "t": null, "ids": [sid]})
				continue
			var wv: Dictionary = worst[sid]
			var head := "Cross traffic '%s' (crossing %s): a rider who lands on %s as early as the safe line can (from %s at %s s) is carried to the marked line %s s later" % [
				sid, c.id, wv.id, wv.from, _num(snappedf(float(wv.land), 0.1)), _num(snappedf(float(wv.window), 0.01))]
			if float(wv.window) + 0.001 >= need:
				out.append({"ok": true, "text": "%s; leaving it is a forced move, which needs %s s." % [head, _num(need)],
					"at": snappedf(lane_s(c, int(st.lane)), 0.1), "t": snappedf(float(wv.land), 0.1), "ids": [sid, String(wv.id)]})
			else:
				out.append({"ok": false, "text": "%s: only that long; leaving it is a forced move, which needs %s s. Fix: a longer .ride_out() (now %s m) or a slower .speed() (now %s m/s)." % [
					head, _num(need), _num(float(c.get("ride_out", DEFAULT_RIDE_OUT))), _num(snappedf(float(st.speed), 0.1))],
					"at": snappedf(lane_s(c, int(st.lane)), 0.1), "t": snappedf(float(wv.land), 0.1), "ids": [sid, String(wv.id)]})
	return out

## (c): a crossing as the live plan has it.
static func _summary(plan: LevelPlan, c: Dictionary) -> Dictionary:
	var live := plan.live_trace()
	var ids := {}
	var lit := 0
	for frame: Dictionary in live.frames:
		for v: Dictionary in frame.vehicles:
			if String(v.get(KEY, "")) == String(c.id):
				ids[String(v.id)] = true
	var step := 0.5
	var t := live.t0
	var n := 0
	while t <= live.end_time():
		var on := lamp_on(plan, c, t, "left") or lamp_on(plan, c, t, "right")
		lit += 1 if on else 0
		n += 1
		t += step
	return {"ok": true, "text": "Crossing %s at %s m: %d lane%s, %d cross vehicle%s in the live plan, ride_out %s m; its lamps show %s s before each group and are lit %d%% of the plan's %s s." % [
		c.id, _num(snappedf(float(c.at), 1.0)), int(c.lanes), "" if int(c.lanes) == 1 else "s", ids.size(), "" if ids.size() == 1 else "s",
		_num(float(c.get("ride_out", DEFAULT_RIDE_OUT))), _num(float(c.get("warn", DEFAULT_WARN))), roundi(100.0 * float(lit) / maxf(float(n), 1.0)), _num(snappedf(live.end_time(), 1.0))],
		"at": snappedf(float(c.at), 0.1), "t": null, "ids": [String(c.id)]}

static func _num(x: float) -> String:
	return LevelDef.tidy(str(x))
