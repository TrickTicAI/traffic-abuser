## Lane tapers (LevelTaper, hazards/lane_taper.gd) on a fixture: lane 3 of
## three ends from 200 to 240 m and its three vans merge into the slots lane 2
## leaves in front of every second vehicle. The plan: each van lines up,
## signals 1.2 s, moves over in 1.0 s, takes a slot of its own and nobody
## runs into anybody; nothing drives on in lane 3 past 240 m; with no slots
## the vans stand before the lane's end and the validator says so; a line
## that rides a merging van is carried over. The running game: the closed
## lane is drawn, and a runner standing on the first van is carried into
## lane 2 by the physical truck, alive. Reads state only; counts ticks.
extends "res://tests/level/check.gd"

const FIXTURE := "res://tests/level/fixtures/w2_taper.gd"
const TICK := 1.0 / 120.0

func _initialize() -> void:
	await process_frame
	var def := LevelBuilder.from_script(FIXTURE)
	ok(LevelBuilder.problems(def).is_empty(), "the taper fixture is sound: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var h := LevelTaper.taper(plan, "t3")
	ok(not h.is_empty() and String(h.type) == "lane_taper", "b.taper() makes a lane_taper hazard")

	# ---- where the lane is ------------------------------------------------------------
	ok(not LevelTaper.closed(plan, 3, 199.0) and not LevelTaper.closed(plan, 3, 239.0) and LevelTaper.closed(plan, 3, 241.0) and LevelTaper.closed(plan, 3, 650.0),
		"lane 3 is open to 240 m and gone after it")
	ok(not LevelTaper.closed(plan, 2, 400.0) and Array(LevelTaper.open_lanes(plan, 400.0)) == [1, 2], "lanes 1 and 2 stay open")
	near(LevelTaper.narrowed(plan, 3, 220.0), 0.5, 0.001, "half of lane 3 is gone half way along the taper")

	# ---- the plan: three merges into three slots ------------------------------------------
	var tr := plan.live_trace()
	var signal_t := {}
	var move_t := {}
	var in_t := {}
	var leads := {}
	var bad: Array = []
	for e: Dictionary in tr.log:
		var id := String(e.id)
		match String(e.what):
			"signal":
				signal_t[id] = float(e.t)
				leads[id] = String(e.why).get_slice("behind ", 1)
			"merge":
				move_t[id] = float(e.t)
			"merged":
				in_t[id] = float(e.t)
			"overlap", "pileup", "wreck", "merge_lost":
				bad.append(e)
	ok(bad.is_empty(), "nobody runs into anybody and no merge is called off: %s" % [bad])
	ok(in_t.size() == 3 and in_t.has("l3#0") and in_t.has("l3#1") and in_t.has("l3#2"), "all three lane-3 vans end in lane 2: %s" % [in_t.keys()])
	for id: String in in_t:
		near(float(move_t.get(id, -9.0)) - float(signal_t.get(id, 0.0)), LevelTaper.SIGNAL, 0.11, "%s signals 1.2 s before it moves" % id)
		near(float(in_t[id]) - float(move_t.get(id, 0.0)), LevelTaper.MOVE, 0.11, "%s moves over in 1.0 s" % id)
	var lead_set := {}
	for id: String in leads:
		lead_set[leads[id]] = true
	ok(lead_set.size() == 3, "each van takes a slot of its own (behind %s)" % [leads.values()])
	var reserved := true
	for id: String in leads:
		var k := int(String(leads[id]).get_slice("#", 1))
		# The slot is behind it, in front of a vehicle leave_slots selects (every 2nd from 1),
		# or the open road behind lane 2's last vehicle (a gap without end).
		reserved = reserved and (k % 2 == 0 or k == 13)
	ok(reserved, "each slot is one lane 2 left on purpose (in front of vehicles 1, 3, 5 ...) or the open road behind its last")
	var in_closed := 0
	var signal_before := true
	# Signalling starts SIGNAL_FROM before the taper, earlier at speed: so that signal and
	# move are over before the lane's end starts slowing the merger (LevelTaper).
	var cruise := LevelTuning.along(20.0)
	var sig_from := maxf(LevelTuning.along(LevelTaper.SIGNAL_FROM), cruise * cruise / (2.0 * LevelTaper.STOP_BRAKE) \
			+ cruise * (LevelTaper.SIGNAL + LevelTaper.MOVE) - (240.0 - float(h.at)))
	for frame: Dictionary in tr.frames:
		for v: Dictionary in frame.vehicles:
			var front := float(v.s) + float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5
			if def.lane_at(float(v.side)) == 3 and front > 241.0:
				in_closed += 1
			if String(v.get("mg", "")) == "signal" and front < float(h.at) - sig_from - 0.5:
				signal_before = false
	ok(in_closed == 0, "nothing is in lane 3 past the lane's end in any frame (%d)" % in_closed)
	ok(signal_before, "nobody signals before %.0f m ahead of the taper (at %.0f m/s)" % [sig_from, cruise])

	# ---- the validator --------------------------------------------------------------------
	var report := LevelValidator.validate(def, ["standard"])
	var rules: Array = report.difficulties.standard.rules
	var traffic_ok := false
	var traffic_text := ""
	var carried := false
	for r: Dictionary in rules:
		for f: Dictionary in r.findings:
			if String(f.text).begins_with("Taper 't3'"):
				traffic_text = String(f.text)
				traffic_ok = bool(f.ok)
			if String(f.text).contains("carries its rider over") and bool(f.ok):
				carried = true
		if String(r.id) == "traffic":
			ok(bool(r.ok), "the traffic rule passes: %s" % [r.findings.filter(func(x: Dictionary) -> bool: return not bool(x.ok))])
	ok(traffic_ok, "the validator reports the merges: %s" % traffic_text)
	ok(carried, "the safe line's step into lane 2 is a ride on the merging van, not a jump")

	# ---- with no slots: the vans wait before the end ------------------------------------------
	var nb := LevelBuilder.new()
	nb.source = FIXTURE
	var inst: Object = (load(FIXTURE) as GDScript).new()
	inst.set("no_slots", true)
	inst.call("define", nb)
	var none_def := nb.build()
	var none_plan := LevelPlan.make(none_def, "standard")
	var none_tr := none_plan.live_trace()
	var standing := 0
	var past := 0
	for v: Dictionary in none_tr.frames[-1].vehicles:
		if String(v.flow) == "l3":
			var front := float(v.s) + float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5
			if absf(float(v.v)) < 0.2 and front <= 240.0:
				standing += 1
			if front > 240.5:
				past += 1
	var none_crash := false
	for e: Dictionary in none_tr.log:
		none_crash = none_crash or ["overlap", "pileup"].has(String(e.what))
	ok(past == 0 and not none_crash, "with no slots no van drives past the lane's end or into anything")
	ok(standing >= 1, "with no slots the vans brake and stand before the end (%d standing)" % standing)
	var none_report := LevelValidator.validate(none_def, ["standard"])
	var flagged := false
	for r: Dictionary in none_report.difficulties.standard.rules:
		for f: Dictionary in r.findings:
			flagged = flagged or (not bool(f.ok) and String(f.text).contains("found no slot at taper 't3'"))
	ok(flagged, "the validator fails a level whose mergers find no slot")

	# ---- data checks -----------------------------------------------------------------------
	var bb := LevelBuilder.new()
	bb.level("bad-taper", "Bad").world(2, 4)
	bb.road().lanes(2).straight(400)
	bb.stars(30.0, 40.0, 60.0)
	bb.finish(300)
	bb.section("s").at(0)
	bb.start_vehicle("van", 1, 20.0).merge("nope")
	bb.taper("t", 2, 200, 150, 2)
	var probs := LevelBuilder.problems(bb.build())
	has_text(probs, "merge names 'nope'", "a merge must name a lane_taper")
	has_text(probs, "a taper ends", "a taper must end after it begins")
	has_text(probs, "\"into\" lane 2 is not an open lane", "a taper cannot merge into its own lane")

	# ---- the map ----------------------------------------------------------------------------
	var svg := LevelMap.draw(def).to_svg()
	ok(svg.contains("id=\"taper-t3\""), "the map draws the closed lane")

	# ---- the running game --------------------------------------------------------------------
	var lab := Lab.make(self)
	var run := LevelRun.create(FIXTURE)
	ok(run.problems.is_empty(), "the fixture loads in the game: %s" % [run.problems])
	root.add_child(run)
	run.build()
	var node := run.hazards.call("hazard", "t3") as Node3D
	ok(node != null and node.get_node_or_null("Hatch") != null and node.get_node_or_null("Cones") != null and node.get_node_or_null("EdgeLine") != null,
		"the game draws the taper: hatching, an edge line and cones")
	var start := run.place(0)
	ok(start != null and String(start.get_meta("plan_id", "")) == "l3#0", "the runner starts on the first lane-3 van")
	var feet := start.global_transform * (start.stand_point() + Vector3.UP * 0.01)
	var player := lab.spawn_player(feet, 0.0, start.velocity_at(feet))
	player.kill_height = -1000.0
	run.begin()
	var stood := 0
	var guard := 0
	var blinked := false
	var left_at := -1.0
	var in_at := -1.0
	var lane3 := def.lane_offset(3.0)
	var lane2 := def.lane_offset(2.0)
	while guard < 120 * 16:
		await physics_frame
		run.tick(player, TICK)
		guard += 1
		if not is_instance_valid(start):
			break
		if player.on_ground and player.ground == start:
			stood += 1
		var ind := start.get_node_or_null("Indicators") as Node3D
		blinked = blinked or (ind != null and ind.visible)
		if left_at < 0.0 and absf(start.side - lane3) > 0.1:
			left_at = float(guard) * TICK
		if in_at < 0.0 and absf(start.side - lane2) < 0.1:
			in_at = float(guard) * TICK
	ok(blinked, "the van blinks its indicators before it moves")
	ok(left_at > 0.0 and in_at > left_at, "the physical van leaves lane 3 (%.2f s) and is in lane 2 (%.2f s)" % [left_at, in_at])
	# The plan moves the lane line over in 1.0 s; the truck's pure-pursuit steering follows
	# that line a few tenths of a second behind.
	near(in_at - left_at, LevelTaper.MOVE, 0.4, "the physical move takes about 1.0 s")
	ok(player.alive and stood > guard * 8 / 10, "the runner rides it over, alive (%d of %d ticks on it)" % [stood, guard])
	var body_end := start.s + start.half_length if is_instance_valid(start) else 0.0
	ok(body_end > 260.0 and absf(start.side - lane2) < 0.3, "and is carried on past the lane's end in lane 2 (front at %.0f m)" % body_end)
	done()
