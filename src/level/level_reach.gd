## Jump reach, worked out the way the design asks: in the frame of the roof
## the runner leaves. Nothing here knows about "a gap of so many metres on the
## road"; it asks whether a runner can leave one moving standing surface and
## arrive on another, given both heights and both velocities.
class_name LevelReach
extends RefCounted

## Seconds in the air for a single jump that lands `rise` metres higher
## (negative is lower), or -1 when a single jump cannot get that high.
## `v0` replaces the jump speed for a take-off that adds its own (a launch:
## the climb of a ramp, a kicking bed).
static func air_time(rise: float, v0 := -1.0) -> float:
	var j := LevelTuning.value("jump") if v0 < 0.0 else v0
	var apex := j * j / (2.0 * LevelTuning.value("g_up"))
	if rise > apex:
		return -1.0
	return j / LevelTuning.value("g_up") + sqrt(2.0 * (apex - rise) / LevelTuning.value("g_down"))

## The same with the built-in double jump used at the top of the first jump.
static func air_time_double(rise: float, v0 := -1.0) -> float:
	var j := LevelTuning.value("jump") if v0 < 0.0 else v0
	var apex := j * j / (2.0 * LevelTuning.value("g_up")) \
		+ LevelTuning.value("double") * LevelTuning.value("double") / (2.0 * LevelTuning.value("g_up"))
	if rise > apex:
		return -1.0
	return j / LevelTuning.value("g_up") + LevelTuning.value("double") / LevelTuning.value("g_up") \
		+ sqrt(2.0 * (apex - rise) / LevelTuning.value("g_down"))

## Top running speed at a Flow level.
static func run_speed(flow_level: int) -> float:
	return LevelTuning.value("run") + LevelTuning.value("flow_step") * float(clampi(flow_level, 0, 4))

## The runner's body for the hull checks: a capsule of Player.RADIUS, tested
## as three balls above the feet.
const BODY_RADIUS := 0.34
const BODY_BALLS := [0.34, 0.9, 1.46]
## A top that touches another and is no more than this much higher is stepped
## or hopped onto without a check (a slope written as steps, a cab roof).
const STEP_UP := 1.7

static var _hulls := {}           # vehicle kind -> Hull, or null when it has no hull file
static var _flights := {}         # a flight's key -> is it clear of both hulls
static var _from := {}            # "kind|top|double|speed" -> the tops a runner can take off from
static var _spans := {}           # vehicle kind -> [lowest top, highest top, furthest reach along the road]

## Forget what was worked out with other movement numbers (LevelTuning calls this).
static func forget() -> void:
	_flights.clear()
	_from.clear()
	_spans.clear()

## Height above the take-off point `t` seconds into a jump (the double jump
## used at the top of the first).
static func arc_height(t: float, use_double: bool, v0 := -1.0) -> float:
	var j := LevelTuning.value("jump") if v0 < 0.0 else v0
	var up := j / LevelTuning.value("g_up")
	if t <= up:
		return j * t - 0.5 * LevelTuning.value("g_up") * t * t
	var h := j * j / (2.0 * LevelTuning.value("g_up"))
	t -= up
	if use_double:
		var up2 := LevelTuning.value("double") / LevelTuning.value("g_up")
		if t <= up2:
			return h + LevelTuning.value("double") * t - 0.5 * LevelTuning.value("g_up") * t * t
		h += LevelTuning.value("double") * LevelTuning.value("double") / (2.0 * LevelTuning.value("g_up"))
		t -= up2
	return h - 0.5 * LevelTuning.value("g_down") * t * t

## The collision hull of a vehicle kind (null for a kind that is not built).
static func hull_of(kind: String) -> Hull:
	if not _hulls.has(kind):
		var spec: Dictionary = LevelCatalog.VEHICLES[kind]
		var model := String(spec.get("model", kind))
		var there := bool(spec.get("built", false)) and FileAccess.file_exists("res://assets/models/%s.hull.json" % model)
		_hulls[kind] = Hull.of(model) if there else null
	return _hulls[kind]

## Is the runner's body, feet at `feet` in the vehicle's own frame (x right,
## y up, z back), inside the vehicle's hull or its strapped cargo?
static func in_hull(kind: String, feet: Vector3) -> bool:
	var spec: Dictionary = LevelCatalog.VEHICLES[kind]
	if bool(spec.get("fixture", false)):
		# A fixed structure: each top is a solid slab from its underside up.
		for top: Array in spec.tops:
			var lo := Vector3(-float(top[3]) * 0.5, float(spec.get("under", 0.0)), -float(top[1]))
			var hi := Vector3(float(top[3]) * 0.5, float(top[2]), -float(top[0]))
			for up: float in BODY_BALLS:
				var p := feet + Vector3(0.0, up, 0.0)
				if p.distance_to(p.clamp(lo, hi)) < BODY_RADIUS - 0.04:
					return true
		return false
	var h := hull_of(kind)
	if h == null:
		return false
	var cargo: Array = h.cargo if bool(LevelCatalog.VEHICLES[kind].get("cargo", false)) else []
	for up: float in BODY_BALLS:
		var p := feet + Vector3(0.0, up, 0.0)
		if h.sdf(p) < BODY_RADIUS - 0.04:
			return true
		for c: Dictionary in cargo:
			var d: Vector3 = (p - (c.center as Vector3)).abs() - (c.size as Vector3) * 0.5
			if maxf(d.x, maxf(d.y, d.z)) < BODY_RADIUS - 0.04:
				return true
	return false

## The highest solid point of a vehicle kind (its hull and cargo), metres above the road.
static func hull_top(kind: String) -> float:
	if bool(LevelCatalog.VEHICLES[kind].get("fixture", false)):
		return float(LevelCatalog.VEHICLES[kind].top)
	var h := hull_of(kind)
	if h == null:
		return -INF
	var top := h.aabb.end.y
	if bool(LevelCatalog.VEHICLES[kind].get("cargo", false)):
		for c: Dictionary in h.cargo:
			top = maxf(top, (c.center as Vector3).y + (c.size as Vector3).y * 0.5)
	return top

## Does a jump from top `ta` of a vehicle of kind `a_kind` to top `tb` of one
## of kind `b_kind` pass clear of both hulls? Places are metres ahead of a's
## middle (`pa` take-off, `pb` landing, in a's frame) and right of a's centre
## (`la`, `lb`); b's middle is `rel_s` ahead and `dside` right of a's at
## take-off and gains `dv` m/s on it. A hop is not only its two ends: the
## flatbed's headboard stands between its deck and the vehicle ahead.
static func flight_clear(a_kind: String, b_kind: String, ta: Array, tb: Array, pa: float, la: float, pb: float, lb: float,
		rel_s: float, dside: float, dv: float, air: float, use_double: bool, lift := 0.0, dvy := 0.0, v0 := -1.0) -> bool:
	# `lift`: how far b's road is above a's at take-off; `dvy`: how fast that grows; `v0`: a launch's take-off speed up.
	var key := "%s|%s|%.1f,%.1f|%.1f,%.1f|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [a_kind, b_kind, float(ta[0]), float(ta[2]), float(tb[0]), float(tb[2]),
		roundi(pa * 10.0), roundi(la * 10.0), roundi(pb * 10.0), roundi(lb * 10.0), roundi(rel_s * 10.0), roundi(dside * 10.0), roundi(dv * 4.0), int(use_double),
		roundi(lift * 10.0), roundi(dvy * 4.0), roundi(v0 * 4.0)]
	if _flights.has(key):
		return _flights[key]
	var clear := true
	var n := clampi(ceili(Vector2(pb - pa, lb - la).length() / 0.3), 8, 40)
	for k in range(1, n):
		var f := float(k) / float(n)
		var t := air * f
		var x := lerpf(pa, pb, f)
		var l := lerpf(la, lb, f)
		var y := float(ta[2]) + arc_height(t, use_double, v0)
		# Over the top just left: only coming down through it is a hit.
		if x >= float(ta[0]) and x <= float(ta[1]) and absf(l - LevelCatalog.top_side(ta)) <= float(ta[3]) * 0.5:
			clear = y >= float(ta[2]) - 0.02
		else:
			clear = not in_hull(a_kind, Vector3(l, y, -x))
		if clear:
			var xb := x - (rel_s + dv * t)
			var lb2 := l - dside
			var yb := y - lift - dvy * t
			if xb >= float(tb[0]) and xb <= float(tb[1]) and absf(lb2 - LevelCatalog.top_side(tb)) <= float(tb[3]) * 0.5:
				clear = yb >= float(tb[2]) - 0.02
			else:
				clear = not in_hull(b_kind, Vector3(lb2, yb, -xb))
		if not clear:
			break
	_flights[key] = clear
	return clear

## The top a runner put on a vehicle of this kind stands on: its largest.
static func main_top(kind: String) -> int:
	var tops: Array = LevelCatalog.VEHICLES[kind].tops
	var best := 0
	for i in tops.size():
		if (float(tops[i][1]) - float(tops[i][0])) * float(tops[i][3]) > (float(tops[best][1]) - float(tops[best][0])) * float(tops[best][3]):
			best = i
	return best

## The tops of a vehicle a runner standing on top `from` can take off from:
## that top, tops it steps onto, and tops a jump along the vehicle reaches
## with the hull in the way. From a flatbed's deck a single jump does not get
## over the headboard onto the cab; from the cab the deck is one hop down.
static func tops_from(kind: String, from: int, speed: float, allow_double: bool) -> Array:
	var key := "%s|%d|%d|%d" % [kind, from, int(allow_double), roundi(speed * 10.0)]
	if _from.has(key):
		return _from[key]
	var tops: Array = LevelCatalog.VEHICLES[kind].tops
	var reached := [from]
	var todo := [from]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		for j in tops.size():
			if reached.has(j):
				continue
			var ti: Array = tops[i]
			var tj: Array = tops[j]
			var apart := maxf(maxf(float(tj[0]) - float(ti[1]), float(ti[0]) - float(tj[1])), 0.0)
			var can := apart < 0.05 and float(tj[2]) - float(ti[2]) <= STEP_UP
			if not can:
				var here := {"kind": kind, "s": 0.0, "side": 0.0, "v": 0.0}
				can = bool(_between(here, here, ti, tj, speed, allow_double, 1.0, 0.3).ok)
			if can:
				reached.append(j)
				todo.append(j)
	_from[key] = reached
	return reached

## A quick "no" for a search that asks about every pair of vehicles near each
## other: true when `b` is further along the road from `a` than any jump
## carries, or higher than any jump gets, so that `transfer` says no as well.
## `run` is the runner's speed times the margin used. It looks at no surface:
## only at how far apart the two are, how fast they close, and the longest a
## jump between their heights can last.
static func out_of_reach(a: Dictionary, b: Dictionary, run: float, edge := 0.3) -> bool:
	if a.has("updraft"):
		return false
	var sa: Array = _span(String(a.kind))
	var sb: Array = _span(String(b.kind))
	var apart := absf(float(b.s) - float(a.s)) - float(sa[2]) - float(sb[2]) - 2.0 * edge
	if apart <= 0.0:
		return false
	# The lowest landing against the highest take-off: no jump between the two lasts longer.
	var rise := float(sb[0]) - float(sa[1]) + float(b.get("y", 0.0)) - float(a.get("y", 0.0))
	if a.has("g") and b.has("g"):
		rise += float(b.g) - float(a.g)        # a level with kickers: the road itself may lie lower there (as transfer)
	var air := air_time_double(rise)
	if air < 0.0:
		return true
	var dvy := absf(float(b.get("vy", 0.0)) - float(a.get("vy", 0.0)))
	if dvy > 0.001:
		air = air_time_double(rise - dvy * air)       # the landing may be falling away meanwhile
	return apart > (run + absf(float(b.v) - float(a.v))) * air

## A vehicle kind's tops in three numbers: [the lowest, the highest, how far
## from the vehicle's middle any of them reaches along the road].
static func _span(kind: String) -> Array:
	if not _spans.has(kind):
		var low := INF
		var high := -INF
		var far := 0.0
		for top: Array in LevelCatalog.VEHICLES[kind].tops:
			low = minf(low, float(top[2]))
			high = maxf(high, float(top[2]))
			far = maxf(far, maxf(absf(float(top[0])), absf(float(top[1]))))
		_spans[kind] = [low, high, far]
	return _spans[kind]

## Can a runner on vehicle `a` get onto vehicle `b` right now? Both are
## vehicle entries of a LevelTrace frame. `speed` is the runner's top speed
## relative to the roof left; `margin` (0 to 1) is how much of the reach may
## be used; `edge` keeps the feet that far inside both surfaces. `from_top`
## is the top of `a` the runner came down on (-1: any of them): the take-off
## is from a top that one leads to (tops_from). The flight is checked against
## both vehicles' hulls, not only its two ends.
##
## Returns {ok, air, needs, slack, from_top, to_top, to_index}: `needs` is
## "jump" or "double jump", `air` the seconds in the air, `slack` the metres
## of reach left over (negative when out of reach: how far short; -INF with
## `blocked` when in reach but a hull is in the way).
static func transfer(a: Dictionary, b: Dictionary, speed: float, allow_double: bool, margin := 1.0, edge := 0.3, from_top := -1, pin := {}) -> Dictionary:
	if not pin.is_empty() and (a.has(LevelCrossing.KEY) or b.has(LevelCrossing.KEY)):
		return {"ok": false}
	if a.has(LevelCrossing.KEY) or b.has(LevelCrossing.KEY): return LevelCrossing.transfer(a, b, speed, allow_double, margin, edge, from_top)       # a cross roof (level_crossing.gd)
	var best := {"ok": false, "air": 0.0, "needs": "", "slack": -INF}
	# A tipped bed has its own tops; an oncoming vehicle's are turned end for end.
	var a_tops: Array = LevelDump.entry_tops(a) if a.has("tops") else LevelOncoming.tops_of(a)
	var b_tops: Array = LevelDump.entry_tops(b) if b.has("tops") else LevelOncoming.tops_of(b)
	var known := from_top >= 0 and from_top < a_tops.size()
	var usable: Array = tops_from(String(a.kind), from_top, speed, allow_double) if known else []
	var plain: Array = tops_from(String(a.kind), from_top, speed, false) if known and allow_double else usable
	for ia in a_tops.size():
		if known and not usable.has(ia):
			continue
		for ib in b_tops.size():
			var top: Array = b_tops[ib]
			if not pin.is_empty():
				# Collapse the landing interval to the exact point on this roof.
				if pin.kind != b.kind or int(pin.top) != ib or absf(pin.x - LevelCatalog.top_side(top)) > float(top[3]) * 0.5 - edge \
						or pin.z < top[0] + edge or pin.z > top[1] - edge:
					continue
				top = top.duplicate()
				top[0] = pin.z - edge
				top[1] = pin.z + edge
			var w := _between(a, b, a_tops[ia], top, speed, allow_double, margin, edge, pin)
			if known and bool(w.ok) and not plain.has(ia):
				w.needs = "double jump"      # to get to that take-off top on the vehicle itself
			var better: bool
			if bool(w.ok):
				# Among ways that work: a single jump before a double, then the most room.
				better = not bool(best.ok) or (w.needs == "jump" and best.needs != "jump") \
					or (w.needs == best.needs and float(w.slack) > float(best.slack))
			else:
				better = not bool(best.ok) and float(w.slack) > float(best.slack)
			if better:
				best = w
				best.to_index = ib
	return best

## One top to another: the nearest take-off and landing first; when a hull is
## in the way of that flight, take-offs further back and landings further in.
static func _between(a: Dictionary, b: Dictionary, ta: Array, tb: Array, speed: float, allow_double: bool, margin: float, edge: float, pin := {}) -> Dictionary:
	var best := {"ok": false, "air": 0.0, "needs": "", "slack": -INF, "from_top": ta, "to_top": tb}
	var a_kind := String(a.kind)
	var b_kind := String(b.kind)
	var dv := float(b.v) - float(a.v)
	var rel_s := float(b.s) - float(a.s)
	var dside := float(b.side) - float(a.side)
	# The two may be on roads at different heights (an upper road), one of them climbing.
	var lift := float(b.get("y", 0.0)) - float(a.get("y", 0.0))
	var dvy := float(b.get("vy", 0.0)) - float(a.get("vy", 0.0))
	if a.has("g") and b.has("g"):
		lift += float(b.g) - float(a.g)        # a level with kickers: the road itself may lie lower there
	# Up a kicker or in the air off one: the take-off carries the roof's climb,
	# and a flying roof falls (LevelKickers). Worked out in the world's frame.
	var moving := bool(a.get("air", false)) or bool(b.get("air", false)) \
		or absf(float(a.get("vy", 0.0))) > 0.3 or absf(float(b.get("vy", 0.0))) > 0.3
	var level := float(tb[2]) - float(ta[2]) + lift
	# The hull check knows a vehicle from its front: one that drives the other
	# way is judged by its two ends only.
	var plain: bool = a.get("on", false) or b.get("on", false) or (absf(level) <= 0.05 and absf(lift) <= 0.05 and absf(dvy) <= 0.05 \
		and hull_top(a_kind) <= float(ta[2]) + 0.05 and hull_top(b_kind) <= float(tb[2]) + 0.05)
	var side_a := maxf(float(ta[3]) * 0.5 - edge, 0.0)
	var side_b := maxf(float(tb[3]) * 0.5 - edge, 0.0)
	var centre_a := LevelCatalog.top_side(ta)
	var centre_b := dside + LevelCatalog.top_side(tb)
	var delta := centre_b - centre_a
	var la := centre_a + clampf(delta, -side_a, side_a)
	var lb := centre_b + clampf(-delta, -side_b, side_b)
	if (bool(LevelCatalog.VEHICLES[a_kind].get("fixture", false)) or bool(LevelCatalog.VEHICLES[b_kind].get("fixture", false))) \
			and maxf(centre_a - side_a, centre_b - side_b) <= minf(centre_a + side_a, centre_b + side_b):
		# A fixed structure reaches over the lane sideways (a canopy over a van): no sideways part at all.
		la = clampf(0.0, maxf(centre_a - side_a, centre_b - side_b), minf(centre_a + side_a, centre_b + side_b))
		lb = la
	if not pin.is_empty():
		lb = dside + float(pin.x)
		la = clampf(lb, centre_a - side_a, centre_a + side_a)
	# A vent changes the take-off speed only where this top actually
	# intersects its intake. Keep the hull, reach and landing tests.
	if a.has("updraft") and not moving:
		var vent: Dictionary = a.updraft
		var pa := float(vent.at) - LevelUpdraft.RADIUS - float(a.s)
		var rise := float(vent.rise)
		if pa >= float(ta[0]) + edge and pa <= float(ta[1]) - edge and level < rise and float(ta[2]) <= LevelUpdraft.INTAKE:
			var impulse := sqrt(2.0 * LevelTuning.value("g_up") * rise)
			var air := impulse / LevelTuning.value("g_up") + sqrt(2.0 * (rise - level) / LevelTuning.value("g_down"))
			var offset := rel_s + dv * air
			var pb := offset + clampf(pa - offset, float(tb[0]) + edge, float(tb[1]) - edge)
			var slack := speed * air * margin - Vector2(pb - pa, lb).length()
			if slack >= 0.0 and flight_clear(a_kind, b_kind, ta, tb, pa, 0.0, pb, lb, rel_s, dside, dv, air, false, lift, dvy, impulse):
				return {"ok": true, "air": air, "needs": "vent", "slack": slack, "from_top": ta, "to_top": tb, "pa": pa, "pb": pb, "la": 0.0, "lb": lb}
	# A launch from this top (a tipped bed's front, a kicking pad): more speed up, and the run's share along.
	var launch := LevelDump.launch(a, ta, speed)
	var v0 := LevelTuning.value("jump") + float(launch.up) if not launch.is_empty() else -1.0
	for use_double in [false, true]:
		if use_double and not allow_double:
			continue
		var rise := level
		var air := air_time_double(rise, v0) if use_double else air_time(rise, v0)
		if moving and not a.has("up") and not b.has("up"):
			air = air_moving(level, a, b, use_double)
		elif air >= 0.0 and absf(dvy) > 0.001:
			# The landing road climbs or falls during the flight: it is met where it will be.
			rise = level + dvy * air
			air = air_time_double(rise, v0) if use_double else air_time(rise, v0)
		if air < 0.0:
			continue
		var needs := "double jump" if use_double else "jump"
		var reach := (speed * float(launch.keep) + float(launch.fwd) if not launch.is_empty() else speed) * air * margin
		# Along the road, in the frame of `a`: where `b`'s surface is when the runner comes down.
		var b0 := rel_s + float(tb[0]) + dv * air + edge
		var b1 := rel_s + float(tb[1]) + dv * air - edge
		var a0 := float(ta[0]) + edge
		var a1 := float(ta[1]) - edge
		# A narrow gap between rooftop fittings cannot take a landing with this margin.
		if a0 > a1 or b0 > b1:
			continue
		var pa := a1
		var pb := b0
		var back := -1.0           # which way "further back" is on a, and "further in" on b
		if a0 > b1:
			pa = a0
			pb = b1
			back = 1.0
		elif b0 <= a1:
			pa = clampf((maxf(a0, b0) + minf(a1, b1)) * 0.5, a0, a1)
			pb = pa
		var slack := reach - Vector2(pb - pa, lb - la).length()
		if a.has("wind"):
			# In a gust band: the wind carries part of the trip, or the runner leans against it (level_wind.gd).
			var drift := LevelWind.reach_drift(a, pa, la, pb, lb, air)
			if not pin.is_empty():
				slack = reach - (Vector2(pb - pa, lb - la) - drift).length()
			elif drift.length() > 0.01:
				slack = LevelWind.reach_slack(reach, drift, a0, a1, b0, b1, side_a, side_b, delta)
		if slack < 0.0:
			if not bool(best.ok) and not best.has("blocked") and slack > float(best.slack):
				best = {"ok": false, "air": air, "needs": needs, "slack": slack, "from_top": ta, "to_top": tb}
			continue
		if plain or moving or flight_clear(a_kind, b_kind, ta, tb, pa, la, pb, lb, rel_s, dside, dv, air, use_double, lift, dvy, v0):
			return {"ok": true, "air": air, "needs": needs, "slack": slack, "from_top": ta, "to_top": tb, "pa": pa, "pb": pb, "la": la, "lb": lb}
		# Something is in the way of the shortest flight: try others.
		var found := -INF
		var found_at := Vector2(pa, pb)
		for i in 6:
			var pa2 := clampf(pa + back * 0.7 * float(i), minf(a0, a1), maxf(a0, a1))
			for j in 3:
				var pb2 := clampf(pb - back * 0.6 * float(j), minf(b0, b1), maxf(b0, b1))
				if i == 0 and j == 0:
					continue
				var slack2 := reach - Vector2(pb2 - pa2, lb - la).length()
				if slack2 >= 0.0 and slack2 > found and flight_clear(a_kind, b_kind, ta, tb, pa2, la, pb2, lb, rel_s, dside, dv, air, use_double, lift, dvy, v0):
					found = slack2
					found_at = Vector2(pa2, pb2)
		if found >= 0.0:
			return {"ok": true, "air": air, "needs": needs, "slack": found, "from_top": ta, "to_top": tb, "pa": found_at.x, "pb": found_at.y, "la": la, "lb": lb}
		if not bool(best.ok):
			best = {"ok": false, "air": air, "needs": needs, "slack": -INF, "blocked": true, "from_top": ta, "to_top": tb}
	return best

## Seconds in the air of a jump from top-to-top `level` metres up (b's top
## above a's at take-off) when the roofs move up and down: the runner leaves
## with a's climb added to the jump and falls by the world's gravity (22 up,
## 30 down); a roof in the air (`air`) falls at the vehicles' gravity. The
## landing is the moment the runner, coming down onto it, meets b's top.
## -1 when the jump never comes down onto it.
static func air_moving(level: float, a: Dictionary, b: Dictionary, use_double: bool) -> float:
	var dt := 1.0 / 120.0
	var vy := LevelTuning.value("jump") + float(a.get("vy", 0.0))
	var y := 0.0
	var yb := level
	var vb := float(b.get("vy", 0.0))
	var gb := LevelSim.VEHICLE_GRAVITY if bool(b.get("air", false)) else 0.0
	var doubled := not use_double
	var t := 0.0
	while t < 4.0:
		t += dt
		var g := LevelTuning.value("g_up") if vy > 0.0 else LevelTuning.value("g_down")
		vy -= g * dt
		if not doubled and vy <= 0.0:
			vy = LevelTuning.value("double")
			doubled = true
		y += vy * dt
		vb -= gb * dt
		yb += vb * dt
		if vy < vb and y <= yb:
			return t
	return -1.0
