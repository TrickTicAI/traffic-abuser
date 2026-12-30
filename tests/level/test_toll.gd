## Traffic that stops, on World 1 level 5 (Toll): queues that form behind a
## stop line without touching, the booth lamps against the plan clock, a queue
## that leaves in order on its green and stops again on amber, a queue that
## never moves, and the canopy: a fixed place to stand that the plan, the
## reach rules and a restart all use like a roof. Then the same in the running
## game: the canopy is a body to stand on, a restart puts the runner on it,
## the lamps show the plan's state and the physical trucks obey them.
## Reads state only.
extends "res://tests/level/check.gd"

const LEVEL := "res://tests/level/fixtures/build2/05_toll.gd"
const TICK := 1.0 / 120.0

func _initialize() -> void:
	await process_frame
	var def := LevelBuilder.from_script(LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "Toll is sound: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var line := 0.0
	var lamps := {}
	for h: Dictionary in plan.hazards:
		if String(h.id) == "lamps":
			lamps = h
			line = float(h.at)
	ok(not lamps.is_empty() and String(lamps.type) == "booth_lamps", "the level has its booth lamps, at the stop line (%.0f m)" % line)

	# ---- the lamps against the clock ---------------------------------------------------
	ok(LevelQueue.lamp(lamps, 1, 0.5) == "green" and LevelQueue.lamp(lamps, 1, 3.9) == "green", "L1 is green from 0 to 4 s")
	ok(LevelQueue.lamp(lamps, 1, 4.5) == "amber" and LevelQueue.lamp(lamps, 1, 5.5) == "red" and LevelQueue.lamp(lamps, 1, 9.9) == "red", "then amber for a second, then red")
	ok(LevelQueue.lamp(lamps, 3, 2.0) == "red" and LevelQueue.lamp(lamps, 3, 5.5) == "green" and LevelQueue.lamp(lamps, 3, 9.5) == "amber", "L3 takes its turn: green from 5 to 9 s, amber to 10")
	ok(LevelQueue.lamp(lamps, 1, 20.5) == "green" and LevelQueue.lamp(lamps, 3, 25.5) == "green", "and so on every 10 s")
	ok(LevelQueue.lamp(lamps, 2, 1.0) == "red" and LevelQueue.lamp(lamps, 2, 6.0) == "red" and LevelQueue.to_green(lamps, 2, 0.0) == INF, "the closed booth's lane is never green")
	near(LevelQueue.green_left(lamps, 3, 26.0), 3.0, 0.001, "at 26.0 s (the checkpoint's time) L3 is green with 3.0 s left")
	near(LevelQueue.to_green(lamps, 1, 26.0), 4.0, 0.001, "and L1 goes green 4.0 s later")
	var never_both := true
	var t := 0.0
	while t < 30.0:
		never_both = never_both and not (LevelQueue.lamp(lamps, 1, t) != "red" and LevelQueue.lamp(lamps, 3, t) != "red")
		t += 0.05
	ok(never_both, "the two open booths are never let go together")
	var easy := LevelPlan.make(def, "easy")
	var brutal := LevelPlan.make(def, "brutal")
	for h: Dictionary in easy.hazards:
		if String(h.id) == "lamps":
			ok(LevelQueue.lamp(h, 1, 4.5) == "green" and LevelQueue.lamp(h, 3, 6.5) == "green", "Easy: greens of 5 s")
	for h: Dictionary in brutal.hazards:
		if String(h.id) == "lamps":
			ok(LevelQueue.lamp(h, 1, 2.9) == "green" and LevelQueue.lamp(h, 1, 3.5) == "amber" and LevelQueue.lamp(h, 3, 4.5) == "green", "Brutal: greens of 3 s")

	# ---- the plan: queues form, leave in order, stop again --------------------------------
	var sim := LevelSim.new(plan)
	sim.reset()
	var canopy_s := NAN
	var closed_front := ""           # the front vehicle of the closed queue
	for v: Dictionary in sim.vehicles:
		if v.has("fixture"):
			canopy_s = float(v.s)
		elif def.lane_at(float(v.side)) == 2 and absf(float(v.s) + float(v.half) - line) < 0.01:
			closed_front = String(v.id)
	ok(not is_nan(canopy_s), "the canopy is in the plan's list as a fixture (its middle at %.0f m)" % canopy_s)
	ok(closed_front != "", "a van of the closed queue already stands with its front on the line as the level starts (%s)" % closed_front)
	var crossed := {}                # id -> {t, lamp, lane, order}
	var last_front := {}
	var last_v := {}
	var started := {}                # id -> first time it moved (the queue standing at L1's booth at the start)
	var hardest_brake := 0.0
	var hardest_pull := 0.0
	var closed_moved := 0.0
	var closed_at := NAN
	var red_fronts_ok := true
	var red_note := ""
	var smallest_gap := INF
	var canopy_moved := 0.0
	while sim.time < 45.0:
		sim.step(LevelPlan.DT)
		var by_lane := {1: [], 2: [], 3: []}
		for v: Dictionary in sim.vehicles:
			var id := String(v.id)
			if v.has("fixture"):
				canopy_moved = maxf(canopy_moved, absf(float(v.s) - canopy_s))
				continue
			var lane := def.lane_at(float(v.side))
			var front := float(v.s) + float(v.half)
			by_lane[lane].append(v)
			if id == closed_front:
				if is_nan(closed_at):
					closed_at = float(v.s)
				closed_moved = maxf(closed_moved, absf(float(v.s) - closed_at))
			if last_v.has(id) and bool(v.has("q_line")):
				var change := (float(v.v) - float(last_v[id])) / LevelPlan.DT
				# Joining the closed queue is the plain case: nothing but the queue to brake for.
				# (At an open booth an amber stops a rolling truck more than 8 m short, and those behind it, hard.)
				if lane == 2:
					hardest_brake = maxf(hardest_brake, -change)
				if front < line + 10.0:
					hardest_pull = maxf(hardest_pull, change)
			if id.begins_with("q1#") and not started.has(id) and float(v.v) > 0.05:
				started[id] = sim.time
			if last_front.has(id) and float(last_front[id]) < line + 0.5 and front >= line + 0.5:
				crossed[id] = {"t": sim.time, "lamp": LevelQueue.lamp(lamps, lane, sim.time), "lane": lane, "order": crossed.size(), "s": float(v.s),
					"committed": v.has("q_commit"), "amber_just_over": _amber_within(lamps, lane, sim.time)}
			last_front[id] = front
			last_v[id] = float(v.v)
		# While a lamp is red, whatever stands first before its line has its front on it, not past it.
		for lane: int in [1, 3]:
			if LevelQueue.lamp(lamps, lane, sim.time) != "red" or LevelQueue.lamp(lamps, lane, sim.time - 1.5) != "red":
				continue
			for v: Dictionary in by_lane[lane]:
				var front := float(v.s) + float(v.half)
				if front > line + 0.5 and front < line + 0.5 + float(v.half) * 2.0 and float(v.v) < 0.05:
					red_fronts_ok = false
					red_note = "%s stands across the line at %.1f s" % [v.id, sim.time]
		# Standing vehicles before the line keep their gap.
		for lane: int in [1, 2, 3]:
			var list: Array = by_lane[lane]
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) > float(b.s))
			for i in range(1, list.size()):
				var a: Dictionary = list[i - 1]
				var b: Dictionary = list[i]
				if float(a.s) + float(a.half) > line + 0.5:
					continue
				smallest_gap = minf(smallest_gap, float(a.s) - float(a.half) - float(b.s) - float(b.half))
	var bumps: Array = []
	for e: Dictionary in sim.log:
		if ["overlap", "pileup", "wreck"].has(String(e.what)):
			bumps.append("%s %s at %.1f s" % [e.what, e.id, float(e.t)])
	ok(bumps.is_empty(), "45 s of the plan: no vehicle runs into another as the queues form and leave: %s" % [bumps])
	ok(smallest_gap > 1.0, "queued vehicles never close to less than %.2f m (the stop gap is 2 m)" % smallest_gap)
	ok(hardest_brake > 2.0 and hardest_brake < 5.0, "traffic joining the closed queue brakes into it gently: %.1f m/s2 at most (4 asked for)" % hardest_brake)
	ok(hardest_pull < 3.6, "and pull away at the release's pace: %.1f m/s2 at most (3 asked for)" % hardest_pull)
	ok(closed_moved < 0.01, "the front van of the closed queue never moves (%.3f m)" % closed_moved)
	ok(canopy_moved == 0.0, "nor does the canopy")
	var on_red: Array = []
	var by_booth := {1: [], 3: []}
	for id: String in crossed:
		var c: Dictionary = crossed[id]
		# A truck within 8 m of the line when amber comes carries on; a slow one clears the line just after the red.
		if String(c.lamp) == "red" and not (bool(c.committed) and bool(c.amber_just_over)):
			on_red.append("%s at %.1f s" % [id, float(c.t)])
		by_booth[int(c.lane)].append(c)
	ok(crossed.size() >= 12, "%d trucks went through the two open booths in 45 s" % crossed.size())
	ok(on_red.is_empty(), "every one of them crossed its line on green or amber, or committed on amber and clear within 1.5 s of the red: %s" % [on_red])
	var in_order := true
	for lane: int in [1, 3]:
		var list: Array = by_booth[lane]
		for i in range(1, list.size()):
			in_order = in_order and float(list[i].t) >= float(list[i - 1].t)
	ok(in_order, "each queue leaves front first")
	ok(started.has("q1#0") and started.has("q1#1") and started.has("q1#2"), "the first three of the queue at the L1 booth went on the first green")
	if started.has("q1#0") and started.has("q1#1") and started.has("q1#2"):
		ok(float(started["q1#0"]) <= 0.21, "the front one at once (%.1f s)" % float(started["q1#0"]))
		ok(float(started["q1#1"]) - float(started["q1#0"]) >= 0.19 and float(started["q1#2"]) - float(started["q1#1"]) >= 0.19,
			"each next one 0.2 s after the one ahead (%.1f, %.1f, %.1f s)" % [float(started["q1#0"]), float(started["q1#1"]), float(started["q1#2"])])
	ok(red_fronts_ok, "a truck stopped by amber stands at the line, not across it: %s" % red_note)

	# ---- the canopy as a place to stand ---------------------------------------------------
	var live := plan.live_trace()
	var frame: Dictionary = live.frame_at(20.0)
	ok((frame.fixtures as Array).size() == 1 and String(frame.fixtures[0].id) == "canopy#0", "the recording carries the canopy as a fixture")
	var canopy: Dictionary = frame.by_id["canopy#0"]
	var front_van: Dictionary = frame.by_id[closed_front]
	var up := LevelReach.transfer(front_van, canopy, 10.0, false, 0.9, 0.3, LevelReach.main_top("van"))
	ok(bool(up.ok), "from the still van at the stop line a single jump at Flow 0 reaches the canopy roof, 1.7 m up (%s)" % [up.get("why", "ok")])
	var second := {}
	for v: Dictionary in frame.vehicles:
		if def.lane_at(float(v.side)) == 2 and not v.has("fixture") and float(v.s) < float(front_van.s) and (second.is_empty() or float(v.s) > float(second.s)):
			second = v
	var far := LevelReach.transfer(second, canopy, 10.0, false, 0.9, 0.3, LevelReach.main_top(String(second.kind)))
	ok(not bool(far.ok), "from the vehicle behind it the canopy is out of reach: the step up is only at the front")
	ok(LevelReach.in_hull("toll_canopy", Vector3(0.0, 4.6, 0.0)) and not LevelReach.in_hull("toll_canopy", Vector3(0.0, 4.95, 0.0)) and not LevelReach.in_hull("toll_canopy", Vector3(0.0, 2.0, 0.0)),
		"its slab is solid between the underside and the roof, open above and below")
	var under := frame.duplicate()
	var carried := {"id": "probe", "kind": "van", "s": canopy_s - 4.0, "side": def.lane_offset(1.0), "lane": 1, "v": 5.0, "wreck": false, "off": false}
	var why := LevelRoutes.killed_by(plan, under, carried, LevelCatalog.VEHICLES.van, LevelRoutes.idle(0))
	ok(why.contains("canopy"), "a rider carried under it on a van roof is thrown off (%s)" % why)
	carried.s = canopy_s - 40.0
	ok(not LevelRoutes.killed_by(plan, under, carried, LevelCatalog.VEHICLES.van, LevelRoutes.idle(0)).contains("canopy"), "and is not before it")
	ok(LevelRoutes.killed_by(plan, under, canopy, LevelCatalog.VEHICLES.toll_canopy, LevelRoutes.idle(0)) == "", "standing on it is safe")
	# Nobody arrives live on a roof that is under the canopy: the fair-restart rule
	# takes its arriving runner to stand on the nearest roof to the checkpoint's
	# line, and a van going through an open booth can be nearer than the canopy
	# is (found at the default preset on Easy, where it failed the level).
	var through := {}
	var through_t := 0.0
	for fr: Dictionary in live.frames:
		for v: Dictionary in fr.vehicles:
			if not bool(v.wreck) and not bool(v.off) \
					and LevelRoutes.under_structure(fr, v, LevelCatalog.VEHICLES[String(v.kind)]) != "" and absf(float(v.s) - canopy_s) > 1.0:
				through = v
				through_t = float(fr.t)
				break
		if not through.is_empty():
			break
	ok(not through.is_empty(), "the recording has a vehicle under the canopy (%s at %.1f s, %.1f m from its middle)" \
		% [through.get("id", "none"), through_t, absf(float(through.get("s", 0.0)) - canopy_s)])
	if not through.is_empty():
		var by_place := live.nearest_vehicle(live.index_at(through_t), float(through.s), 0, 40.0)
		var arrival := LevelValidator._arrival_vehicle(live, through_t, float(through.s))
		ok(String(by_place.id) == String(through.id), "it is the nearest roof to a line drawn through its own middle")
		ok(not arrival.is_empty() and String(arrival.id) != String(through.id) \
			and LevelRoutes.under_structure(live.frame_at(through_t), arrival, LevelCatalog.VEHICLES[String(arrival.kind)]) == "",
			"a runner arriving live at that line is not taken to stand on it, but on %s, which is under nothing" % arrival.get("id", "none"))
	ok(LevelValidator._arrival_vehicle(live, 26.0, canopy_s).get("id", "") == "canopy#0", "and at the checkpoint's own line, the canopy's middle, they stand on the canopy")
	# The plan judges a rider by the vehicle's highest top, so no vehicle that
	# passes an open booth may have a place low enough to be carried under the
	# valance on (a flatbed's deck would be one: found by the bot).
	var low: Array = []
	for f: Dictionary in def.data.flows:
		var passes := false
		for b: Dictionary in f.behaviours:
			passes = passes or (String(b.type) == "queue" and String(b.get("signal", "")) != "")
		if not passes:
			continue
		for kind: String in f.kinds:
			for top: Array in LevelCatalog.VEHICLES[kind].tops:
				if float(top[2]) + LevelCatalog.STAND_HEIGHT <= float(LevelCatalog.VEHICLES.toll_canopy.skirt):
					low.append("%s: %s has a top at %.2f m" % [f.id, kind, float(top[2])])
	ok(low.is_empty(), "no vehicle that passes an open booth can carry a standing rider under the canopy: %s" % str(low))
	var stay := LevelRoutes.search(live, "canopy#0", 26.0, LevelRoutes.idle(0))
	ok(not bool(stay.finished), "a runner who stands on the canopy and does nothing never finishes: %s" % stay.end)

	# ---- a restart on it --------------------------------------------------------------------
	var cp := -1
	for i in plan.sections.size():
		if String(plan.sections[i].id) == "cp_canopy":
			cp = i
	ok(cp > 0 and LevelRoutes.start_vehicle(plan, cp) == "canopy#0", "the checkpoint cp_canopy starts on the canopy, not on a vehicle")
	if cp > 0:
		var formation := LevelSim.new(plan)
		formation.formation(cp)
		near(formation.time, float(plan.sections[cp].time), 0.06, "its formation is the plan at the checkpoint's time")
		var there := false
		for v: Dictionary in formation.vehicles:
			there = there or (v.has("fixture") and String(v.id) == "canopy#0")
		ok(there, "with the canopy in it")

	# ---- the running game -------------------------------------------------------------------
	var lab := Lab.make(self)
	var run := LevelRun.create(LEVEL)
	ok(run.problems.is_empty(), "Toll loads in the game: %s" % [run.problems])
	root.add_child(run)
	run.build()
	var start := run.place(cp)
	ok(start is LevelFixture, "a restart at cp_canopy hands the game the canopy to stand on")
	var road_y := run.road.path.point(start.s).y
	near(start.global_transform.origin.y + 4.9 - road_y, 4.9, 0.05, "it stands on the road at 594 m")
	var feet := start.global_transform * (start.stand_point() + Vector3.UP * 0.01)
	near(feet.y - road_y, 4.9, 0.12, "the place to stand is its roof, 4.9 m up")
	var player := lab.spawn_player(feet, 0.0, start.velocity_at(feet))
	player.kill_height = -1000.0
	var lamp_node := run.hazards.call("hazard", "lamps") as Node
	ok(lamp_node != null and lamp_node.has_method("lamp_of"), "the booth lamps are built in the game")
	var agree := true
	var went := {}                   # physical trucks seen driving over a line: id -> the lamp then
	var fronts := {}
	var wrecks := {}
	var closed_body_moved := 0.0
	var closed_body_at := NAN
	var stood := 0
	var guard := 0
	var until := run.clock + 12.0
	while run.clock < until and guard < 2400:
		await physics_frame
		run.tick(player, TICK)
		guard += 1
		if player.on_ground and player.ground == start:
			stood += 1
		if guard % 3 != 0:
			continue
		for lane: int in [1, 2, 3]:
			agree = agree and String(lamp_node.call("lamp_of", lane)) == LevelQueue.lamp(lamps, lane, run.clock)
		for id: String in run.bodies:
			var body := run.body_of(id)
			if body == null or body is LevelFixture:
				continue
			if body.is_wreck:
				wrecks[id] = body.wreck_reason
			var front := body.s + body.half_length
			var lane := def.lane_at(body.side)
			if id == closed_front:
				if is_nan(closed_body_at):
					closed_body_at = body.s
				closed_body_moved = maxf(closed_body_moved, absf(body.s - closed_body_at))
			if fronts.has(id) and float(fronts[id]) < line + 0.5 and front >= line + 0.5:
				# Committed on amber counts as amber (see the plan's check above).
				went[id] = "amber" if LevelQueue.lamp(lamps, lane, run.clock) == "red" and _amber_within(lamps, lane, run.clock) \
					else LevelQueue.lamp(lamps, lane, run.clock)
			fronts[id] = front
	ok(player.alive and stood > guard * 9 / 10, "the runner stands on the canopy roof for the whole 12 s, alive (%d of %d ticks)" % [stood, guard])
	ok(agree, "the lamps in the game show what the plan clock says, every time they were read")
	ok(wrecks.is_empty(), "no physical truck wrecked at the plaza: %s" % [wrecks])
	ok(not is_nan(closed_body_at) and closed_body_moved < 0.3, "the closed queue's front van stands still in the game too (%.2f m)" % closed_body_moved)
	var physical_red: Array = []
	for id: String in went:
		if String(went[id]) == "red":
			physical_red.append(id)
	ok(went.size() >= 3, "%d physical trucks drove through an open booth under the runner" % went.size())
	ok(physical_red.is_empty(), "none of them on red: %s" % [physical_red])
	lab.release_all()
	done()

## Whether a lane's lamp was amber at some moment in the 1.5 s before t (its amber lasts 1 s).
func _amber_within(lamps: Dictionary, lane: int, t: float) -> bool:
	return LevelQueue.lamp(lamps, lane, t - 0.55) == "amber" or LevelQueue.lamp(lamps, lane, t - 1.5) == "amber"
