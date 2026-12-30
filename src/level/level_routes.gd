## Route search over a LevelTrace: which vehicles can a runner be standing on,
## and when, given how they move. It walks the recording frame by frame and
## asks LevelReach whether each transfer has a take-off and landing window.
##
## One search answers several of the level rules, by changing the runner:
##   idle(0)   rides the start vehicle and never touches a key
##   idle(1)   makes the best single transfer available, then never moves again
##   safe()    base speed (Flow 0), keeps a margin, will not stand on wrecks
##   fast(n)   top speed at Flow n, uses everything
## It is a search on the plan, so it proves what the level's layout allows.
## It does not prove a physical run: that is the bot's job in the game.
class_name LevelRoutes
extends RefCounted

const SEARCH_RANGE := 50.0        # metres along the road within which a transfer is considered
const NO_WAY := {"ok": false}      # kept for a transfer that cannot be made
const GATE := "the gate"           # a route's last transfer when it ends in a jump through the finish gate

## A runner who does not steer between transfers. `transfers` is how many
## transfers they may make in total (0: ride the start vehicle only). Their
## transfers are as good as the game allows, so "this runner cannot get two
## stars" holds for any real player who does the same.
static func idle(transfers: int) -> Dictionary:
	return {"name": "idle, %d transfer%s" % [transfers, "" if transfers == 1 else "s"], "speed": LevelReach.run_speed(1),
		"double": true, "margin": 1.0, "edge": 0.0, "dwell": 0.0, "max_transfers": transfers, "ducks": false, "wrecks": true}

## The safe line's runner: Flow 0, 10 % of every reach kept in hand, feet
## 0.3 m inside each roof, 0.8 s on a roof before leaving it, slides under
## what can be slid under, never uses a wreck.
static func safe() -> Dictionary:
	return {"name": "safe line (Flow 0)", "speed": LevelReach.run_speed(0), "double": true, "margin": 0.9, "edge": 0.3,
		"dwell": 0.8, "max_transfers": -1, "ducks": true, "wrecks": false}

## A beginner on a level's safe line: the safe runner with single jumps only
## and no slide, who stays in the lanes that line names.
static func beginner(lanes: Array) -> Dictionary:
	var r := safe()
	r.name = "beginner (Flow 0, single jumps, no slide, lanes %s)" % [lanes]
	r.double = false
	r.ducks = false
	r.lanes = lanes
	r.kicks = false          # no wall kicks off retaining panels either
	return r

## The fastest runner the level allows at a Flow level: full reach, no margin.
static func fast(flow_level: int) -> Dictionary:
	return {"name": "fast line (Flow %d)" % flow_level, "speed": LevelReach.run_speed(flow_level), "double": true,
		"margin": 1.0, "edge": 0.1, "dwell": 0.3, "max_transfers": -1, "ducks": true, "wrecks": true}

## The id of the vehicle a section starts on.
static func start_vehicle(plan: LevelPlan, section: int) -> String:
	var st: Dictionary = plan.sections[section].start
	return "%s#%d" % [st.flow, int(st.index)]

## Earliest finish for a runner who is standing on vehicle `start_id` at plan
## time `start_t`. Returns:
##   finished     reached the finish line
##   finish_t     plan time of the finish (with a nominal start this is the timer)
##   transfers    [{t, from, to, needs, air, slack, s}] of the route found
##   needs_double true when the route uses the double jump
##   reached_s    farthest distance any route got to
##   end          when not finished: why the best attempt stopped
static func search(trace: LevelTrace, start_id: String, start_t: float, runner: Dictionary) -> Dictionary:
	var plan := trace.plan
	var goal: Dictionary = runner.get("goal", {})
	var lift := plan.lift
	var lift_end := ""
	var dt := trace.dt
	var unlimited := int(runner.max_transfers) < 0
	var layers: Array = [{}]
	if not unlimited:
		for i in int(runner.max_transfers):
			layers.append({})
	var first := trace.index_at(start_t)
	var result := {"finished": false, "finish_t": -1.0, "transfers": [], "needs_double": false,
		"reached_s": -INF, "end": "", "runner": runner.name}
	if not (trace.frames[first].by_id as Dictionary).has(start_id):
		result.end = "start vehicle %s is not on the road at %.1f s" % [start_id, start_t]
		return result
	layers[0][start_id] = {"since": first, "path": [], "top": int(runner.get("start_top", LevelReach.main_top(String(trace.frames[first].by_id[start_id].kind)))),
		"kind": String(trace.frames[first].by_id[start_id].kind)}
	var dwell := ceili(float(runner.dwell) / dt)
	# What a transfer's answer depends on besides the two vehicles: the runner's reach and the movement numbers.
	var reach_key := "|%s|%s|%s|%s|%d" % [runner.speed, runner.double, runner.margin, runner.edge, LevelTuning.now().hash()]
	var only: Array = runner.get("lanes", [])
	var kicks := not LevelPanels.walls(plan).is_empty()
	var climbs := LevelClimb.any(plan)
	var last_end := ""
	for i in range(first, trace.frames.size()):
		var frame: Dictionary = trace.frames[i]
		var by_id: Dictionary = frame.by_id
		if bool(result.finished) and float(frame.t) >= float(result.finish_t):
			break           # no later arrival at the bridge finishes sooner
		var answers: Dictionary = trace.reach.get_or_add(i, {})
		if lift != null and trace.lift_t0 >= 0.0 and float(frame.t) - trace.lift_t0 > lift.deadline:
			last_end = "missed the last exit: the lamps ran out %.1f s after the bridge's trigger" % lift.deadline
			for layer: Dictionary in layers:
				layer.clear()
			break
		for u in range(layers.size() - 1, -1, -1):
			var layer: Dictionary = layers[u]
			for id: String in layer.keys():
				var st: Dictionary = layer[id]
				if int(st.since) > i:
					continue
				var v: Dictionary = by_id.get(id, {})
				if v.is_empty():
					last_end = "%s: %s" % [id, _why_gone(trace, id)]
					layer.erase(id)
					continue
				if v.has("up") and bool(v.off):
					# Its road has left the main road's side: nothing is in reach from it and it finishes nothing.
					last_end = "%s left with the %s road at %.1f s" % [id, v.up, frame.t]
					layer.erase(id)
					continue
				var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
				if String(st.get("kind", v.kind)) != String(v.kind):
					# Its load went from under the runner (a load_spill): the tops they stood on are gone.
					last_end = "%s shed its load at %.1f s" % [id, frame.t]
					layer.erase(id)
					continue
				if v.has(LevelSlide.SLIDING): last_end = LevelSlide.rider_lost(id, v, frame); layer.erase(id); continue       # it slid wide with the rider (behaviours/slide_wide.gd)
				if LevelHold.ride(plan, st, id, v, frame, dt): last_end = String(st.hold_end); layer.erase(id); continue       # its hold ran out, or its roof is gone (behaviours/leave_after_hold.gd)
				var killer := killed_by(plan, frame, v, spec, runner)
				if killer != "":
					last_end = "on %s at %.1f s: %s" % [id, frame.t, killer]
					layer.erase(id)
					continue
				# Optional search to a particular place on a live roof. Only
				# arrivals aimed at that spot enter the layer for its vehicle.
				if not goal.is_empty() and id == goal.id and not v.wreck:
					result.arrived = frame.t
					result.transfers = st.path
					return result
				var nose := -INF if v.has(LevelCrossing.KEY) else float(v.s) + _front(spec)       # a cross roof finishes nothing: it leaves the map (level_crossing.gd)
				result.reached_s = maxf(float(result.reached_s), nose)
				if lift != null and trace.lift_t0 < 0.0 and float(v.s) >= lift.trigger_at:
					# A level with a lift bridge: from the bridge's trigger on, this runner's own
					# arrival starts the lift (the endgame recording, shifted to now; level_lift.gd).
					var got := LevelLift.hand_over(trace, frame, i, v, st, u, runner)
					var reached := maxf(float(result.reached_s), float(got.reached_s))
					if bool(got.finished) and (not bool(result.finished) or float(got.finish_t) < float(result.finish_t)):
						result = got
					elif not bool(got.finished):
						last_end = String(got.end)
						lift_end = String(got.end)
					result.reached_s = reached
					layer.erase(id)
					continue
				if nose >= plan.finish_at and not LevelKickers.through_gate(plan, v, spec):
					last_end = "on %s at %.1f s: passed under the floor of the finish line" % [id, frame.t]
					layer.erase(id)
					continue
				if nose >= plan.finish_at:
					result.finished = true
					result.finish_t = float(frame.t)
					result.transfers = st.path
					for tr: Dictionary in st.path:
						result.needs_double = bool(result.needs_double) or tr.needs == "double jump"
					return result
				# The gate is crossed in the air: from something standing still (LevelOncoming.leap),
				# or, once a lift bridge is up, from the front of the traffic parked on it (LevelLift.gate_leap).
				if (unlimited or u < layers.size() - 1) and i >= int(st.since) + dwell and not (bool(v.wreck) and not bool(runner.wrecks)):
					var lp := LevelLift.gate_leap(trace, frame, v, st, runner) if lift != null and trace.lift_t0 >= 0.0 else LevelOncoming.leap(plan, v, runner)
					if not lp.is_empty():
						result.finished = true
						result.finish_t = float(frame.t) + float(lp.air)
						result.transfers = (st.path as Array).duplicate()
						result.transfers.append({"t": frame.t, "from": id, "to": GATE, "needs": lp.needs, "air": lp.air, "slack": lp.slack, "s": v.s})
						for tr: Dictionary in result.transfers:
							result.needs_double = bool(result.needs_double) or tr.needs == "double jump"
						return result
				if bool(v.wreck):
					last_end = "%s is a wreck (%s)" % [id, _why_wreck(trace, id)]
					if not bool(runner.wrecks):
						layer.erase(id)
						continue
				if (not unlimited and u >= layers.size() - 1) or i < int(st.since) + dwell:
					continue
				var target: Dictionary = layer if unlimited else layers[u + 1]
				# The vehicles in range of this one in this frame, in the frame's order: kept on the
				# recording, because every search over it (and every layer) asks again.
				var close: Dictionary = trace.near.get_or_add(i, {})
				if not close.has(id):
					var list: Array = []
					for b: Dictionary in frame.vehicles:
						if absf(float(b.s) - float(v.s)) <= SEARCH_RANGE + LevelGorge.search_extra(b) and String(b.id) != id and not bool(b.off):
							list.append(b)
					close[id] = list
				for b: Dictionary in close[id]:
					if bool(b.wreck) and not bool(runner.wrecks):
						continue
					if not only.is_empty() and not b.has(LevelCrossing.KEY) and not only.has(plan.def.lane_at(float(b.side))):       # a cross roof is in no lane of the list
						continue
					if target.has(b.id) and int(target[b.id].since) <= i + 4:
						continue
					# The same pair in the same frame is asked about by search after search of the
					# same runner (a lift bridge starts one per arrival): the answer is kept.
					var kick := bool(runner.get("kicks", true)) and kicks
					var key := "%s|%s|%d|%s%s" % [id, b.id, int(st.get("top", -1)), kick, reach_key]
					var pin: Dictionary = goal if goal.get("id", "") == b.id else {}
					if not pin.is_empty():
						key += str(pin)
					var w: Dictionary
					if answers.has(key):
						w = answers[key]
					else:
						var pair := LevelLift.posed(lift, frame, v, b, runner)       # on a raised leaf: the roofs' places and motion (level_lift.gd)
						if not kick and not climbs and LevelReach.out_of_reach(pair[0], pair[1], float(runner.speed) * float(runner.margin), float(runner.edge)):
							answers[key] = NO_WAY      # further apart than any jump carries: the full check says no as well
							continue
						w = LevelReach.transfer(pair[0], pair[1], float(runner.speed), bool(runner.double), float(runner.margin), float(runner.edge), int(st.get("top", -1)), pin)
						if not bool(w.ok) and pin.is_empty() and kick:
							w = LevelPanels.kick(plan, v, b, float(runner.speed), float(runner.margin), float(runner.edge))    # off a retaining panel (level_panels.gd)
						if not bool(w.ok) and pin.is_empty() and climbs:
							w = LevelClimb.better(w, LevelClimb.kick(plan, float(frame.t), v, b, float(runner.speed), float(runner.margin), float(runner.edge)))    # a dump's kick up a terrace (level_climb.gd)
						answers[key] = w if bool(w.ok) else NO_WAY
					if not bool(w.ok):
						continue
					if _jump_meets_beam(plan, frame, v, b, w) != "":
						continue
					if lift != null and LevelLift.flight_hit(trace, frame, v, b, w, runner): continue       # into the rising leaf of a raised lift bridge (level_lift.gd)
					if LevelAbove.flight_hit(plan, frame, v, b, w): continue       # through a live laser or the ball's swing (hazards/above.gd)
					if LevelOncoming.flight_hit(frame, v, b, w) != "":
						continue        # across a lane with something coming down it
					if LevelCrossing.flight_hit(frame, v, b, w) != "": continue       # across a cross lane with something coming across it (level_crossing.gd)
					if LevelSlide.flight_hit(plan, frame, v, b, w): continue       # lands on a slider too late, or flies through a slide's swept area (behaviours/slide_wide.gd)
					if LevelHold.landing_refused(plan, st, b, frame, w): continue       # its roof is gone by then, or its hold is used up on this route (behaviours/leave_after_hold.gd)
					if LevelSideways.flight_hit(plan, frame, v, b, w): continue       # lands on a roof moving sideways, or on or through an off_map (behaviours/sideways.gd)
					if LevelRoadHazards.flight_hit(plan, frame, v, b, w): continue       # lands on a shoved roof, or flies through a bulldozer (hazards/road_hazards.gd)
					var land := i + maxi(ceili(float(w.air) / dt), 1)
					if target.has(b.id) and int(target[b.id].since) <= land:
						continue
					var path: Array = (st.path as Array).duplicate()
					path.append({"t": frame.t, "from": id, "to": b.id, "needs": w.needs, "air": w.air, "slack": w.slack, "s": v.s})
					target[b.id] = {"since": land, "path": path, "top": int(w.to_index), "kind": String(b.kind)}
					LevelHold.carry(st, id, target[b.id], String(b.id))       # the route's roof times (behaviours/leave_after_hold.gd)
	if bool(result.finished):
		return result
	var any := false
	for layer: Dictionary in layers:
		any = any or not layer.is_empty()
	result.end = "still on the road when the plan ended at %.0f s" % trace.end_time() if any else last_end
	if lift_end != "":
		result.end = lift_end        # the furthest any of this runner's ways got: to the bridge, and no further
	return result

## The plan time at which a runner whose route is `transfers` (from a search
## that started on `start_id`) first has the middle of the vehicle underfoot
## past distance `at`.
static func pass_time(trace: LevelTrace, start_id: String, transfers: Array, at: float) -> float:
	var on := start_id
	var next := 0
	for frame: Dictionary in trace.frames:
		while next < transfers.size() and float(transfers[next].t) + float(transfers[next].air) <= float(frame.t) + 0.001:
			on = String(transfers[next].to)
			next += 1
		var v: Dictionary = frame.by_id.get(on, {})
		if not v.is_empty() and float(v.s) >= at:
			return float(frame.t)
	return trace.end_time()

## Stars for a finish at plan time t on the plan's difficulty (0 when not finished).
static func stars(plan: LevelPlan, result: Dictionary) -> int:
	if not bool(result.finished):
		return 0
	var t := float(result.finish_t)
	var n := 3 if t <= plan.fast else (2 if t <= plan.par else 1)
	return mini(n, int(plan.rules.star_cap))

static func _front(spec: Dictionary) -> float:
	var front := -INF
	for top: Array in spec.tops:
		front = maxf(front, float(top[1]))
	return front

## A jump is not carried through an active beam or arm: the runner crosses its
## plane standing or sliding on a vehicle. The id of the hazard a transfer
## from `v` to `b` would be in the air across ("" when none).
static func _jump_meets_beam(plan: LevelPlan, frame: Dictionary, v: Dictionary, b: Dictionary, w: Dictionary) -> String:
	if bool(v.off) or bool(b.off):
		return ""
	var from_lane := plan.def.lane_at(float(v.side))
	var to_lane := plan.def.lane_at(float(b.side))
	var s0 := float(v.s) + float(w.from_top[0])
	var s1 := float(b.s) + float(b.v) * float(w.air) + float(w.to_top[1])
	var lo := minf(s0, float(b.s) + float(b.v) * float(w.air) + float(w.to_top[0])) - 0.5
	var hi := maxf(s1, float(v.s) + float(w.from_top[1])) + 0.5
	for h: Dictionary in plan.hazards:
		if String(frame.hazards[h.id]) != "active" or LevelCatalog.HAZARDS[String(h.type)].effect != "roof_sweep":
			continue
		if float(h.at) < lo or float(h.at) > hi:
			continue
		for l: Variant in h.lanes:
			if int(l) == from_lane or int(l) == to_lane:
				return String(h.id)
	return ""

## Carried in under a fixed structure (a toll canopy): its solid underside
## takes a rider whose head is above it off the roof ("" when `v` is under
## none, or low enough to carry a rider through). It is as deep as the
## structure is long, so a slide does not last through it. Nobody can be
## standing on a roof that is under one.
static func under_structure(frame: Dictionary, v: Dictionary, spec: Dictionary) -> String:
	if bool(spec.get("fixture", false)):
		return ""
	for f: Dictionary in frame.get("fixtures", []):
		var fs: Dictionary = LevelCatalog.VEHICLES[String(f.kind)]
		var under := float(fs.get("skirt", fs.get("under", INF)))
		if float(spec.top) + LevelCatalog.STAND_HEIGHT <= under or absf(float(v.side) - float(f.side)) > float(fs.width) * 0.5:
			continue
		if float(v.s) + _front(spec) >= float(f.s) - float(fs.length) * 0.5 and float(v.s) - float(spec.length) * 0.5 <= float(f.s) + float(fs.length) * 0.5:
			return "thrown off by the underside of %s (%.1f m, roof %.1f m)" % [f.id, under, float(spec.top)]
	return ""

## What kills a runner standing on `v` in this frame ("" when nothing does).
static func killed_by(plan: LevelPlan, frame: Dictionary, v: Dictionary, spec: Dictionary, runner: Dictionary) -> String:
	if LevelOncoming.struck(frame, v) != "":
		return LevelOncoming.struck(frame, v)
	if bool(v.off):
		return ""
	var burnt := LevelFire.kills(plan, frame, v, spec, runner)
	if burnt != "":
		return burnt
	var under := under_structure(frame, v, spec)
	if under != "":
		return under
	var above := LevelAbove.kills(plan, frame, v, spec, runner)       # a laser, a drop, the wrecking ball (hazards/above.gd)
	if above != "": return above
	var rocked := LevelRocks.kills(plan, frame, v, spec, runner)
	if rocked != "":
		return rocked
	var lane := plan.def.lane_at(float(v.side))
	for h: Dictionary in plan.hazards:
		if String(frame.hazards[h.id]) != "active":
			continue
		var kit: Dictionary = LevelCatalog.HAZARDS[String(h.type)]
		var covered := false
		for l: Variant in h.lanes:
			covered = covered or int(l) == lane
		if not covered:
			continue
		var half := 0.5
		if kit.effect == "lane_kill":
			half = float(h.params.get("length", kit.params.get("length", 6.0))) * 0.5
		elif kit.effect != "roof_sweep":
			continue
		if float(v.s) + _front(spec) < float(h.at) - half or float(v.s) - float(spec.length) * 0.5 > float(h.at) + half:
			continue
		if kit.effect == "lane_kill":
			return "hit by %s" % h.id
		var clearance := float(h.params.get("clearance", kit.params.clearance))
		if float(spec.top) + LevelCatalog.STAND_HEIGHT <= clearance or bool(spec.get("fixture", false)):
			continue        # under it standing, or on a fixed structure, which is never carried into it
		if bool(runner.ducks) and float(spec.top) + LevelCatalog.SLIDE_HEIGHT + 0.15 <= clearance:
			continue
		return "swept off by %s (clearance %.1f m, roof %.1f m)" % [h.id, clearance, float(spec.top)]
	return ""

static func _why_gone(trace: LevelTrace, id: String) -> String:
	for e: Dictionary in trace.log:
		if e.what == "gone" and String(e.id) == id:
			return "%s at %.1f s" % [e.why, e.t]
	return "drove out of the level"

static func _why_wreck(trace: LevelTrace, id: String) -> String:
	for e: Dictionary in trace.log:
		if e.what == "wreck" and String(e.id) == id:
			return "%s at %.1f s" % [e.why, e.t]
	return "wrecked"
