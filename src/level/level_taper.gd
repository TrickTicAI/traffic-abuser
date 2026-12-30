## Lane tapers: a lane of the road ends, and the traffic in it merges into
## slots the next lane leaves for it (World 2, "Variable lane count, forced
## merges": simplified to reserved slots, otherwise brake; nobody is shoved).
##
## A taper is a hazard of type "lane_taper" (b.taper(id, lane, from, to,
## into)): its lane narrows from `at` to `to` and is gone from `to` on (until
## `until`, when the road widens again; 0 is never). The closed lane is drawn
## over the road and walled or hatched off in the game (hazards/lane_taper.gd).
##
## Two flow behaviours drive the traffic:
##   leave_slots(from, room)  each selected vehicle (use .every(n, offset))
##       holds back from the one ahead of it in its lane, from `from` on, so
##       that `room` metres stay free between them: a slot. Once something has
##       merged into the slot it keeps its ordinary distance again.
##   merge(taper)  a vehicle of the closing lane looks for a slot in the taper's
##       `into` lane from LOOK metres before the lane's end and lines up with
##       it (the first merger to choose a slot holds it), signals SIGNAL
##       seconds (not before SIGNAL_FROM metres ahead of the taper), then
##       moves over in MOVE seconds. With no slot it brakes to stand
##       STOP_SHORT metres before the lane's end and waits there.
##
## Everything here is a function of the plan simulation's state, so the
## map, the route search, the validator and the running game (whose drivers
## take their lane and cruise speed from the plan) all see the same merges.
class_name LevelTaper
extends RefCounted

const LOOK := 160.0             # metres before the lane's end a merger starts to line up with a slot
const SIGNAL_FROM := 25.0       # metres before the taper's start from which it may signal
const SIGNAL := 1.2             # seconds of indicators before the move
const MOVE := 1.0               # seconds the move into the slot takes
const MATCH := 2.0              # m/s from the slot's speed that count as matched
const MARGIN := 2.0             # metres a merger wants clear ahead of and behind it in the slot
const STOP_BRAKE := 3.0         # m/s2 a merger with no slot brakes at
const STOP_SHORT := 2.0         # metres before the lane's end it stands
const RANGE := 45.0
## How far along the other lane a merger looks to see its gaps (one with no
## end within this is open road).
const SEE := 300.0             # metres either side a slot is looked for
## A vehicle this close behind a merger (bumper to bumper, metres) makes it drop back gently.
const TAIL := 12.0
## m/s2 a merger (or the one it moves in front of) makes up a speed difference at.
const MAKE_UP := 2.0
const CATCH_UP := 6.0           # m/s above its own cruise a merger may drive to reach its slot
const SLOT_EASE := 2.5          # m/s at most that a vehicle leaving a slot drops below the one ahead

## The plan's lane_taper hazards.
static func tapers(plan: LevelPlan) -> Array:
	var out: Array = []
	for h: Dictionary in plan.hazards:
		if String(h.type) == "lane_taper":
			out.append(h)
	return out

static func taper(plan: LevelPlan, taper_id: String) -> Dictionary:
	for h: Dictionary in plan.hazards:
		if String(h.id) == taper_id and String(h.type) == "lane_taper":
			return h
	return {}

static func _param(h: Dictionary, name: String) -> Variant:
	return h.params.get(name, LevelCatalog.HAZARDS.lane_taper.params[name])

## Where the lane is gone from, and where it comes back (INF: never).
static func span(h: Dictionary) -> Vector2:
	var until := float(_param(h, "until"))
	return Vector2(float(_param(h, "to")), until if until > 0.0 else INF)

## Is `lane` closed at distance s (past the end of a taper of it)?
static func closed(plan: LevelPlan, lane: int, s: float) -> bool:
	for h: Dictionary in tapers(plan):
		if (h.lanes as Array).has(lane) or (h.lanes as Array).has(float(lane)):
			var sp := span(h)
			if s >= sp.x and s < sp.y:
				return true
	return false

## How much of `lane` is gone at s: 0 open, 1 closed, in between along a taper.
static func narrowed(plan: LevelPlan, lane: int, s: float) -> float:
	var most := 0.0
	for h: Dictionary in tapers(plan):
		if not ((h.lanes as Array).has(lane) or (h.lanes as Array).has(float(lane))):
			continue
		var sp := span(h)
		if s >= sp.y:
			continue
		var a := float(h.at)
		most = maxf(most, clampf((s - a) / maxf(sp.x - a, 0.1), 0.0, 1.0))
	return most

## The lanes open at s, left to right.
static func open_lanes(plan: LevelPlan, s: float) -> Array[int]:
	var out: Array[int] = []
	for l in range(1, plan.lanes + 1):
		if not closed(plan, l, s):
			out.append(l)
	return out

# ---- driving (LevelSim._drive calls these) ------------------------------------------

## A behaviour of a flow for vehicle `v` (number i in the simulation's
## front-to-back order). Returns [cruise, lane].
static func drive(sim: LevelSim, v: Dictionary, i: int, b: Dictionary, cruise: float, lane: int) -> Array:
	match String(b.type):
		"leave_slots":
			return [_leave_slot(sim, v, i, b, cruise), lane]
		"merge":
			return _merge(sim, v, b, cruise, lane)
	return [cruise, lane]

static func _leave_slot(sim: LevelSim, v: Dictionary, i: int, b: Dictionary, cruise: float) -> float:
	var s := float(v.s)
	var until := float(b.get("to", -1.0))
	if s < float(b.from) or (until >= 0.0 and s >= until) or i < 0:
		v.erase("slot")
		return cruise
	var ahead := _ahead(sim, v, i)
	if ahead.is_empty() or String(ahead.flow) != String(v.flow):
		v.erase("slot")       # something merged in front of it: the slot is used
		return cruise
	v.slot = String(ahead.id)
	var gap := float(ahead.s) - float(ahead.half) - s - float(v.half)
	# Opened gently (at most SLOT_EASE slower than the one ahead), so the
	# vehicles behind it keep their distance without braking hard.
	var lead_v := maxf(float(ahead.v), 0.0)
	return minf(cruise, maxf(lead_v + (gap - float(b.room)) * 0.8, maxf(lead_v - SLOT_EASE, 0.0)))

## The nearest vehicle ahead of sim.vehicles[i] in its lane, on its piece of road.
static func _ahead(sim: LevelSim, v: Dictionary, i: int) -> Dictionary:
	for j in range(i - 1, -1, -1):
		var o: Dictionary = sim.vehicles[j]
		if float(o.s) - float(v.s) > 150.0:
			break
		if bool(o.off) or o.has("fixture") or o.has("up") or o.has(LevelCrossing.KEY):
			continue
		if absf(float(o.side) - float(v.side)) < LevelSim.LANE_TOLERANCE:
			return o
	return {}

static func _merge(sim: LevelSim, v: Dictionary, b: Dictionary, cruise: float, lane: int) -> Array:
	var h := taper(sim.plan, String(b.taper))
	if h.is_empty() or bool(v.off):
		return [cruise, lane]
	var into := int(_param(h, "into"))
	# A flow may merge twice (lane 3 into 2, later 2 into 1): `mg` is the state
	# of the merge under way (`mg_of` names its taper), `mg_done` the tapers done.
	var tid := String(b.taper)
	if (v.get("mg_done", []) as Array).has(tid):
		return [cruise, into]
	if v.has("mg_of") and String(v.mg_of) != tid:
		if not (v.get("mg_done", []) as Array).has(String(v.mg_of)) or not _closes(h, lane):
			return [cruise, lane]
		v.erase("mg")
		v.erase("mg_slot")
		v.erase("mg_t")
	v.mg_of = tid
	v.mg_pace = cruise          # the lane's own pace here (zones, waves), for a gap on open road
	var state := String(v.get("mg", ""))
	if state == "in":
		return [cruise, into]
	var front := float(v.s) + float(v.half)
	var end := float(_param(h, "to"))
	# It lines up from LOOK before the end, earlier when it is fast: the lane's end
	# starts slowing it STOP_BRAKE short of a stand, and a merge takes SIGNAL + MOVE.
	var look := maxf(LevelTuning.along(LOOK), cruise * cruise / (2.0 * STOP_BRAKE) + cruise * (SIGNAL + MOVE) * 2.0)
	if front < end - look or into < 1:
		return [_stop_cap(cruise, front, end) if into < 1 else cruise, lane]
	var into_side := sim.plan.lane_offset(float(into))
	# Its back past the lane's end (a physical truck that lagged its plan, pushed
	# over by the taper's edge): it is in the next lane, whatever its state. It
	# never stands there waiting for a slot.
	if state != "move" and float(v.s) - float(v.half) > end:
		v.mg = "move"
		v.erase("mg_t")
		state = "move"
		sim.log.append({"t": sim.time, "what": "merge", "id": v.id, "why": "past its lane's end: into lane %d" % into})
	if state == "move":
		v.side_rate = absf(sim.plan.lane_offset(float(lane)) - into_side) / MOVE
		var slot := _slot_of(sim, v, into_side)
		if not slot.is_empty():
			cruise = clampf(float(slot.v) + clampf((float(slot.mid) - float(v.s)) * 0.8, -CATCH_UP, CATCH_UP), 0.0, cruise + CATCH_UP)
		if absf(float(v.side) - into_side) < 0.05:
			v.mg = "in"
			var done: Array = v.get("mg_done", [])
			v.mg_done = done + [tid]
			v.erase("side_rate")
			v.erase("mg_slot")
			sim.log.append({"t": sim.time, "what": "merged", "id": v.id, "why": "into lane %d" % into})
		return [cruise, into]
	# It keeps to the slot it chose while that is still a gap it fits in.
	var slot := _slot_of(sim, v, into_side) if v.has("mg_slot") else {}
	if slot.is_empty() or absf(float(slot.mid) - float(v.s)) > LevelTuning.along(RANGE):
		slot = _find_slot(sim, v, into_side, end)
	if slot.is_empty():
		if state == "signal":
			sim.log.append({"t": sim.time, "what": "merge_lost", "id": v.id, "why": "its slot closed"})
		v.mg = "wait"
		v.erase("mg_slot")
		v.erase("mg_t")
		return [_stop_cap(cruise, front, end), lane]
	v.mg_slot = String(slot.key)
	var err := float(slot.mid) - float(v.s)
	var want := clampf(float(slot.v) + clampf(err * 0.8, -CATCH_UP, CATCH_UP), 0.0, cruise + CATCH_UP)
	# With a vehicle close behind in its own lane, it drops back gently (about
	# 3 m/s2) so that one keeps up; only the lane's end brakes harder.
	# Dropping back to a slot is gentle in any case (about 3 m/s2): a vehicle further
	# behind still reads it as an ordinary slowing.
	# (Not above the lane's own pace: a brake wave still slows it with the rest.)
	if _tailed(sim, v) or want < float(v.v) - 1.0:
		want = maxf(want, minf(float(v.v) - 1.0, cruise))
	# The lane's end slows it to a stand, except while it is alongside a slot it
	# matches with the signal and the move still over before the end: braking
	# then would lose it the slot's speed and with it the slot (one after the other,
	# down to a stand at the end).
	var going := _inside(v, slot, 1.0) and _matched(v, slot) \
			and front + maxf(float(v.v), 0.0) * (SIGNAL + MOVE) <= end + STOP_SHORT
	if not going:
		want = _stop_cap(want, front, end)
	if state != "signal":
		# It may signal from SIGNAL_FROM before the taper, earlier when it is fast: early
		# enough to be over before the lane's end starts slowing it.
		var sig_from := maxf(LevelTuning.along(SIGNAL_FROM), cruise * cruise / (2.0 * STOP_BRAKE) + cruise * (SIGNAL + MOVE) - (end - float(h.at)))
		if _inside(v, slot, 1.0) and _matched(v, slot) and front >= float(h.at) - sig_from:
			v.mg = "signal"
			v.mg_t = sim.time
			sim.log.append({"t": sim.time, "what": "signal", "id": v.id, "why": "merging into lane %d behind %s" % [into, slot.lead]})
		else:
			v.mg = "seek"
		return [want, lane]
	# The gap must still be there when it goes: one closing on it (the lane it goes
	# into speeding up out of a brake wave) sends it back to seeking.
	if not _inside(v, slot, -1.0) or not _matched(v, slot):
		v.mg = "seek"
		v.erase("mg_t")
		return [want, lane]
	# The move is over before the lane's end (a wall may stand just past it): too
	# late for that, it keeps signalling while the lane's end slows it.
	# It goes with clear room at both ends (it keeps signalling while it is only just inside).
	if sim.time - float(v.mg_t) >= SIGNAL - 0.001 and front + maxf(float(v.v), 0.0) * MOVE <= end + STOP_SHORT \
			and _inside(v, slot, MARGIN * 0.5):
		v.mg = "move"
		v.side_rate = absf(sim.plan.lane_offset(float(lane)) - into_side) / MOVE
		sim.log.append({"t": sim.time, "what": "merge", "id": v.id, "why": "moves into lane %d behind %s" % [into, slot.lead]})
		return [want, into]
	return [want, lane]

static func _closes(h: Dictionary, lane: int) -> bool:
	return (h.lanes as Array).has(lane) or (h.lanes as Array).has(float(lane))

## Something in v's own lane within TAIL metres behind it.
static func _tailed(sim: LevelSim, v: Dictionary) -> bool:
	for o: Dictionary in sim.vehicles:
		if o == v or bool(o.off) or o.has(LevelCrossing.KEY) or absf(float(o.side) - float(v.side)) >= LevelSim.LANE_TOLERANCE:
			continue
		var gap := (float(v.s) - float(v.half)) - (float(o.s) + float(o.half))
		if gap >= -0.5 and gap < TAIL:
			return true
	return false

## Close enough in speed to move over: within MATCH, or with room enough in
## the slot to make up the difference (a merger standing at the lane's end
## goes into a long gap and gets up to speed in it).
static func _matched(v: Dictionary, slot: Dictionary) -> bool:
	var dv := float(slot.v) - float(v.v)
	if absf(dv) <= MATCH:
		return true
	var spare := (float(v.s) - float(v.half)) - float(slot.nose) if dv > 0.0 else float(slot.rear) - (float(v.s) + float(v.half))
	# The gap closes at dv while it signals and moves over, then is made up at MAKE_UP.
	return spare >= absf(dv) * (SIGNAL + MOVE) + dv * dv / (2.0 * MAKE_UP) + MARGIN

## Is v alongside the slot with at least `clear` metres to spare at each end?
static func _inside(v: Dictionary, slot: Dictionary, clear: float) -> bool:
	return float(v.s) + float(v.half) <= float(slot.rear) - clear and float(v.s) - float(v.half) >= float(slot.nose) + clear

## The speed that stands the front STOP_SHORT metres before the lane's end.
static func _stop_cap(cruise: float, front: float, end: float) -> float:
	var room := end - STOP_SHORT - front
	return minf(cruise, sqrt(2.0 * STOP_BRAKE * room) if room > 0.05 else 0.0)

## Free stretches of the `into` lane near v: {key, lead, mid, v}; the one
## a merger should take is the nearest whose middle is at most RANGE away,
## reserved slots (left by leave_slots) first, and none another merger holds.
static func _find_slot(sim: LevelSim, v: Dictionary, into_side: float, end: float) -> Dictionary:
	var taken := {}
	for o: Dictionary in sim.vehicles:
		if o != v and o.has("mg_slot") and ["seek", "signal", "move"].has(String(o.get("mg", ""))):
			taken[String(o.mg_slot)] = int(taken.get(String(o.mg_slot), 0)) + 1
	var best := {}
	var best_score := INF
	var need := float(v.half) * 2.0 + MARGIN * 2.0
	for slot: Dictionary in _slots(sim, v, into_side):
		# A long gap takes as many mergers as fit in it.
		if int(taken.get(String(slot.key), 0)) >= maxi(int((float(slot.rear) - float(slot.nose)) / need), 1):
			continue
		var err := float(slot.mid) - float(v.s)
		if absf(err) > LevelTuning.along(RANGE):
			continue
		if err > 0.0 and not _inside(v, slot, 0.0):
			# A slot ahead is caught up at about half CATCH_UP: it must be reached before the lane ends.
			# (One it is already alongside needs no catching up, however near the end.)
			var t := err / (CATCH_UP * 0.5)
			if float(v.s) + float(v.half) + (float(slot.v) + CATCH_UP * 0.5) * t > end - 15.0:
				continue
		# Dropping back to a slot is easier (the brakes are stronger than the engine).
		var score := (err * 2.0 if err > 0.0 else -err) - (100.0 if bool(slot.reserved) else 0.0)
		if score < best_score:
			best_score = score
			best = slot
	return best

## The slot v holds (by its key), wherever it is now.
static func _slot_of(sim: LevelSim, v: Dictionary, into_side: float) -> Dictionary:
	for slot: Dictionary in _slots(sim, v, into_side):
		if String(slot.key) == String(v.get("mg_slot", "")):
			return slot
	return {}

## Every gap in the lane at `into_side` within reach of v that v fits in.
static func _slots(sim: LevelSim, v: Dictionary, into_side: float) -> Array:
	var lane: Array = []
	for o: Dictionary in sim.vehicles:
		if o == v or bool(o.off) or o.has("fixture") or o.has("up") or o.has(LevelCrossing.KEY):
			continue
		if absf(float(o.s) - float(v.s)) > LevelTuning.along(SEE):
			continue
		if absf(float(o.side) - into_side) < LevelSim.LANE_TOLERANCE:
			lane.append(o)
	lane.sort_custom(func(a: Dictionary, c: Dictionary) -> bool:
		return float(a.s) > float(c.s) if float(a.s) != float(c.s) else String(a.id) < String(c.id))
	var need := float(v.half) * 2.0 + MARGIN * 2.0
	var out: Array = []
	for j in range(-1, lane.size()):
		var lead: Dictionary = lane[j] if j >= 0 else {}
		var follow: Dictionary = lane[j + 1] if j + 1 < lane.size() else {}
		var rear := float(lead.s) - float(lead.half) if not lead.is_empty() else float(v.s) + LevelTuning.along(SEE)
		var nose := float(follow.s) + float(follow.half) if not follow.is_empty() else float(v.s) - LevelTuning.along(SEE)
		if rear - nose < need:
			continue
		# Where in the gap v goes: as near where it is as fits (a long gap is
		# not aimed at its middle; open road ahead or behind is a gap without end).
		# (Aimed a metre further in than it needs, so a physical truck that lags its
		# plan still ends up inside.)
		var lo := nose + MARGIN + 1.0 + float(v.half)
		var hi := rear - MARGIN - 1.0 - float(v.half)
		var mid := clampf(float(v.s), lo, hi) if lo <= hi else (rear + nose) * 0.5
		# Open road both ways goes at the merger's own pace (its cruise), not its speed:
		# one that has slowed would otherwise never get going again.
		var speed := float(v.get("mg_pace", v.v))
		if not lead.is_empty() and not follow.is_empty():
			speed = (float(lead.v) + float(follow.v)) * 0.5
		elif not lead.is_empty():
			speed = float(lead.v)
		elif not follow.is_empty():
			speed = float(follow.v)
		out.append({"key": "%s|%s" % [lead.get("id", "-"), follow.get("id", "-")], "lead": String(lead.get("id", "open road")),
			"mid": mid, "rear": rear, "nose": nose, "v": speed, "reserved": not follow.is_empty() and String(follow.get("slot", "")) != ""})
	return out

# ---- for the route checks ---------------------------------------------------------------

## A vehicle that merges from `from_lane` into `to_lane` within `near` metres
## of `at` between two plan times carries a rider over without a jump:
## {id, t, s} of the first such, or {}.
static func carried(trace: LevelTrace, plan: LevelPlan, from_lane: int, to_lane: int, at: float, near: float, t_lo: float, t_hi: float) -> Dictionary:
	if from_lane == to_lane:
		return {}
	# A taper that closes from_lane into to_lane whose approach (from LevelTuning.along(LOOK) before
	# its end) holds the line's step.
	var h := {}
	for t: Dictionary in tapers(plan):
		var sp := span(t)
		if _closes(t, from_lane) and int(_param(t, "into")) == to_lane and at >= sp.x - LevelTuning.along(LOOK) - near and at <= sp.x + near:
			h = t
	if h.is_empty():
		return {}
	var end := span(h).x
	var from_side := plan.lane_offset(float(from_lane))
	for i in range(trace.index_at(t_lo), trace.index_at(t_hi) + 1):
		var frame: Dictionary = trace.frames[i]
		for v: Dictionary in frame.vehicles:
			if String(v.get("mg", "")) != "move" or float(v.s) < end - LevelTuning.along(LOOK) - near or float(v.s) > end + near:
				continue
			if int(v.lane) == to_lane and absf(float(v.side) - from_side) < LevelCatalog.LANE_WIDTH * 0.5:
				return {"id": String(v.id), "t": float(frame.t), "s": float(v.s)}
	return {}

# ---- the map -------------------------------------------------------------------------

## Draws the closed part of each tapered lane on a row of the straightened
## road (MapStrip._row): grey with white hatching, a wedge along the taper.
static func draw_closed(strip: MapStrip, s0: float, s1: float, road_top: float) -> void:
	var plan := strip.plan
	var svg := strip.svg
	for h: Dictionary in tapers(plan):
		var lane := int(h.lanes[0])
		var into := int(_param(h, "into"))
		var dir := signf(float(into - lane)) if into > 0 else (-1.0 if lane == plan.lanes else 1.0)
		var sp := span(h)
		var a := maxf(float(h.at), s0)
		var b := minf(minf(sp.y, plan.hi), s1)
		if a >= b:
			continue
		# Lane fractions: y grows to the right (L1 on top), the outer edge is away from `dir`.
		var outer := float(lane) - dir * 0.5
		var pts := PackedVector2Array()
		var s := a
		var step := maxf((b - a) / 40.0, 2.0)
		var edge: Array[Vector2] = []
		while true:
			var f := narrowed(plan, lane, s) if s < sp.x else 1.0
			edge.append(Vector2(strip.x_of(s, s0), strip.y_of_lane(outer + dir * f, road_top)))
			if s >= b:
				break
			s = minf(s + step, b)
		for p: Vector2 in edge:
			pts.append(p)
		pts.append(Vector2(strip.x_of(b, s0), strip.y_of_lane(outer, road_top)))
		pts.append(Vector2(strip.x_of(a, s0), strip.y_of_lane(outer, road_top)))
		svg.polygon(pts, "#9a9a9a", "#ffffff", 1.0, "", "taper-" + MapSvg.safe_id(String(h.id)) + ("" if a == float(h.at) else "-%d" % roundi(s0)))
		var x := strip.x_of(a, s0) + 6.0
		var xb := strip.x_of(b, s0)
		var y_out := strip.y_of_lane(outer, road_top)
		while x < xb:
			var sx := s0 + (x - strip.x_of(s0, s0)) / maxf(strip.k, 0.0001)
			var f := narrowed(plan, lane, sx) if sx < sp.x else 1.0
			if f > 0.25:
				var y_in := strip.y_of_lane(outer + dir * f, road_top)
				svg.line(x, y_out, minf(x + absf(y_in - y_out), xb), y_in, "#ffffff", 1.0)
			x += 9.0
		if float(h.at) >= s0 and float(h.at) < s1:
			svg.text(strip.x_of(float(h.at), s0) + 2.0, strip.y_of_lane(float(lane), road_top) + 4.0,
				"L%d ends" % lane if into < 1 else "L%d merges into L%d" % [lane, into], 10.0, MapStyle.INK)

# ---- checks -------------------------------------------------------------------------

## Data checks of a taper (LevelDef._check_hazards).
static func check_taper(def: LevelDef, h: Dictionary, out: Array[String]) -> void:
	var what := "hazard '%s'" % h.id
	var to := float(h.params.get("to", 0.0))
	if to <= float(h.at):
		out.append("%s: a taper ends (\"to\" %s m) after it begins (%s m)" % [what, to, h.at])
	var into := int(h.params.get("into", 0))
	if into != 0 and (into < 1 or into > def.lanes() or (h.lanes as Array).has(into) or (h.lanes as Array).has(float(into))):
		out.append("%s: \"into\" lane %d is not an open lane of the road" % [what, into])
	var until := float(h.params.get("until", 0.0))
	if until > 0.0 and until <= to:
		out.append("%s: the lane comes back (\"until\" %s m) before it is gone (%s m)" % [what, until, to])
	var mark := String(h.params.get("mark", "hatch"))
	if not ["hatch", "cones", "wall", "none"].has(mark):
		out.append("%s: mark '%s' is not hatch, cones, wall or none" % [what, mark])

## Data checks of a merge behaviour (LevelDef flows).
static func check_merge(def: LevelDef, f: Dictionary, b: Dictionary, out: Array[String]) -> void:
	var h := def.find("hazards", String(b.get("taper", "")))
	if h.is_empty() or String(h.get("type", "")) != "lane_taper":
		out.append("flow '%s': merge names '%s', which is not a lane_taper of the level" % [f.id, b.get("taper", "")])
		return
	# The flow's own lane, or the lane an earlier merge of the flow takes it into.
	var lanes := [int(f.lane)]
	for e: Dictionary in f.get("behaviours", []):
		if e == b:
			break
		if String(e.get("type", "")) == "merge":
			var eh := def.find("hazards", String(e.get("taper", "")))
			if not eh.is_empty():
				lanes.append(int(eh.params.get("into", 0)))
	var closes := false
	for l: int in lanes:
		closes = closes or _closes(h, l)
	if not closes:
		out.append("flow '%s': merge('%s'): the flow drives in lane %d, but that taper closes lane %s" % [f.id, h.id, lanes[-1], h.lanes])

## Findings for the validator's traffic rule: no vehicle drives on in a lane
## after it is gone, every merger reaches its slot, and no intended line
## stands in a closed lane. Each is {ok, text, at, t, ids}.
static func findings(plan: LevelPlan, traces: Array) -> Array:
	var out: Array = []
	if tapers(plan).is_empty():
		return out
	for pair: Array in traces:
		var tr: LevelTrace = pair[1]
		var seen := {}
		for frame: Dictionary in tr.frames:
			for v: Dictionary in frame.vehicles:
				# (A parked vehicle stands on what is left of the lane: a shoulder, a ledge.)
				if bool(v.off) or v.has("up") or v.has("fixture") or v.has("parked") or v.has(LevelCrossing.KEY) or seen.has(v.id):
					continue
				var lane := plan.def.lane_at(float(v.side))
				var front := float(v.s) + float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5
				if closed(plan, lane, front - 1.0) and absf(float(v.side) - plan.lane_offset(float(lane))) < 0.9:
					seen[v.id] = true
					out.append({"ok": false, "text": "In %s, %s drives in lane %d at %.0f m (%.1f s), where that lane is gone. Fix: give its flow .merge(taper) or .take_exit(), or end it before the taper." % [
						pair[0], v.id, lane, front, float(frame.t)], "at": front, "t": float(frame.t), "ids": [String(v.id)]})
		for f: Dictionary in plan.flows:
			for b: Dictionary in f.behaviours:
				if String(b.type) != "merge":
					continue
				var h := taper(plan, String(b.taper))
				var waited := 0
				var merged := 0
				for frame_v: Dictionary in tr.frames[-1].vehicles:
					# Standing at the end with no slot (one still on its way when the plan ends is not stuck).
					var fv_front := float(frame_v.s) + float(LevelCatalog.VEHICLES[String(frame_v.kind)].length) * 0.5
					if String(frame_v.flow) == String(f.id) and String(frame_v.get("mg", "")) == "wait" \
							and _closes(h, plan.def.lane_at(float(frame_v.side))) and absf(float(frame_v.v)) < 0.5 \
							and fv_front >= float(_param(h, "to")) - STOP_SHORT - 10.0:
						waited += 1
				for e: Dictionary in tr.log:
					if String(e.what) == "merged" and String(e.id).begins_with(String(f.id) + "#"):
						merged += 1
				if waited > 0:
					out.append({"ok": false, "text": "In %s, %d vehicle%s of flow '%s' found no slot at taper '%s' and stand%s at its end. Fix: leave slots in lane %d (.leave_slots(from, room).every(n)) one for each vehicle of '%s'." % [
						pair[0], waited, "" if waited == 1 else "s", f.id, h.get("id", ""), "s" if waited == 1 else "", int(_param(h, "into")) if not h.is_empty() else 0, f.id],
						"at": float(_param(h, "to")) if not h.is_empty() else null, "t": null, "ids": [String(f.id)]})
				elif pair[0] == traces[0][0]:
					out.append({"ok": true, "text": "Taper '%s': %d vehicle%s of flow '%s' signal %s s and move over in %s s into slots in lane %d; none is left standing." % [
						h.get("id", ""), merged, "" if merged == 1 else "s", f.id, SIGNAL, MOVE, int(_param(h, "into")) if not h.is_empty() else 0],
						"at": float(h.get("at", 0.0)), "t": null, "ids": [String(f.id)]})
	for l: Dictionary in plan.def.data.lines:
		var steps: Array = l.steps
		for si in steps.size():
			var st: Dictionary = steps[si]
			var upto := float(steps[si + 1].at) if si + 1 < steps.size() else plan.finish_at
			for h: Dictionary in tapers(plan):
				var sp := span(h)
				if ((h.lanes as Array).has(int(st.lane)) or (h.lanes as Array).has(float(st.lane))) and upto > sp.x + 0.5 and float(st.at) < sp.y:
					out.append({"ok": false, "text": "Line '%s' is in lane %d from %.0f to %.0f m, but taper '%s' closes it at %.0f m. Fix: a step out of lane %d before %.0f m." % [
						l.id, int(st.lane), float(st.at), upto, h.id, sp.x, int(st.lane), sp.x], "at": sp.x, "t": null, "ids": [String(l.id)]})
	if out.is_empty() or out.all(func(x: Dictionary) -> bool: return bool(x.ok)):
		out.append({"ok": true, "text": "No vehicle or intended line is in a lane after a taper has closed it.", "at": null, "t": null, "ids": []})
	return out
