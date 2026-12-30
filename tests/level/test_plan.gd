## The plan: reach worked out from moving roofs, the traffic simulation, the
## formation a checkpoint restart rebuilds, and the route search.
extends "res://tests/level/check.gd"

func _init() -> void:
	# Reach numbers are the design's own (Movement specification, "Jump result" and "Reach is relative").
	near(LevelReach.air_time(0.0), 0.78, 0.01, "air time of a flat jump")
	near(LevelReach.air_time(0.0) * LevelReach.run_speed(0), 7.8, 0.1, "flat reach at base speed, relative to the roof left")
	near(LevelReach.air_time(0.0) * LevelReach.run_speed(4), 10.1, 0.1, "flat reach at Flow 4")
	near(LevelReach.air_time(1.8), 0.51, 0.01, "air time from a 1.4 m flatbed to a 3.2 m van roof")
	near(4.0 * LevelReach.air_time(0.0), 3.1, 0.05, "a target 4 m/s faster costs 3.1 m of a flat jump")
	ok(LevelReach.air_time(2.0) < 0.0 and LevelReach.air_time_double(2.0) > 0.0, "a 2 m rise needs the double jump")

	# A transfer is judged from both vehicles' places, heights and speeds.
	var a := {"kind": "van", "s": 100.0, "side": 0.0, "v": 20.0}
	var same := {"kind": "van", "s": 112.4, "side": 0.0, "v": 20.0}      # roofs 6 m apart, same speed
	var faster := {"kind": "van", "s": 112.4, "side": 0.0, "v": 24.0}    # the same gap, pulling away at 4 m/s
	var slower := {"kind": "van", "s": 117.4, "side": 0.0, "v": 14.0}    # 11 m apart, coming back at 6 m/s
	ok(LevelReach.transfer(a, same, 10.0, false, 1.0, 0.0).ok, "a 6 m roof gap at equal speed is in reach")
	ok(not LevelReach.transfer(a, faster, 10.0, false, 1.0, 0.0).ok, "the same gap is out of reach when the target pulls away at 4 m/s")
	var dbl := LevelReach.transfer(a, faster, 10.0, true, 1.0, 0.0)
	ok(dbl.ok and dbl.needs == "double jump", "the double jump reaches it")
	ok(not LevelReach.transfer(a, {"kind": "van", "s": 117.4, "side": 0.0, "v": 20.0}, 10.0, false, 1.0, 0.0).ok, "an 11 m roof gap at equal speed is out of reach")
	ok(LevelReach.transfer(a, slower, 10.0, false, 1.0, 0.0).ok, "an 11 m gap closes when the target is 6 m/s slower")
	var low := {"kind": "flatbed", "s": 100.0, "side": 0.0, "v": 20.0}
	var high := {"kind": "carrier", "s": 100.0, "side": 3.6, "v": 20.0}
	ok(LevelReach.transfer(low, high, 10.0, false).ok, "from a flatbed the carrier is entered by its ramp, not its 3.8 m deck")
	# A tanker beside the flatbed's tail: its 3.47 m walkway is 2.07 m up, but its cab roof is a step on the way.
	var up := LevelReach.transfer(low, {"kind": "tanker", "s": 88.0, "side": 3.6, "v": 20.0}, 10.0, true)
	ok(up.ok and up.needs == "jump" and is_equal_approx(float(up.to_top[2]), 2.9), "from a flatbed's deck a tanker beside it is entered by its cab roof with a plain jump")

	var def := sample()
	var plan := LevelPlan.make(def)
	near(plan.ref_s(0.0), 40.0, 0.001, "the reference line starts at the start")
	near(plan.ref_s(18.0), 450.0, 0.001, "and is at the checkpoint at its section time")
	near(plan.ref_time(860.0), 36.0, 0.001, "and at the finish at the three-star time")
	ok(plan.checkpoints == [0, 1], "standard has the designed checkpoints")
	ok(LevelPlan.make(def, "brutal").checkpoints == [0], "brutal has none")

	# Difficulty: an authored variant is used as written, otherwise the default scale applies.
	var easy := LevelPlan.make(def, "easy")
	var brutal := LevelPlan.make(def, "brutal")
	near(float(easy.hazards[0].period), 4.0, 0.0001, "easy uses the hazard's authored period")
	near(float(easy.hazards[0].active), 1.2, 0.0001, "and leaves what the variant does not name")
	near(float(brutal.hazards[0].period), 3.0 / 1.15, 0.0001, "brutal without a variant runs 15 % faster")
	ok(LevelPlan.cycle_state(plan.hazards[0], 0.6) == "active" and LevelPlan.cycle_state(plan.hazards[0], 2.0) == "off"
		and LevelPlan.cycle_state(plan.hazards[0], 2.9) == "warn", "a cycle is active, off, then warns before the next active time")

	# The simulation is the same every time, and flows are where they were declared.
	var tr := plan.live_trace()
	var tr2 := LevelPlan.make(sample()).live_trace()
	ok(JSON.stringify(tr.frames[300].vehicles) == JSON.stringify(tr2.frames[300].vehicles), "two runs of the plan agree exactly")
	var mid0: Dictionary = tr.frames[0].by_id["mid#0"]
	near(float(mid0.s), 140.0, 0.001, "the front vehicle of a flow is at its head when the section starts")
	near(float(tr.frames[0].by_id["mid#2"].s), 100.0, 0.001, "the rest follow one spacing apart")
	var lead: Dictionary = tr.frame_at(18.0).by_id.get("lead#0", {})
	ok(not lead.is_empty() and absf(float(lead.s) - 640.0) < 1.0, "a flow of a later section is at its place at that section's time")
	ok(tr.frames[0].by_id.has("slow#10") and tr.frames[0].by_id.has("slow#-5"), "an endless flow fills the road ahead and behind")
	var overlaps := tr.log.filter(func(e: Dictionary) -> bool: return e.what == "overlap")
	ok(overlaps.is_empty(), "the sample's traffic never runs into itself: %s" % [overlaps])
	var spill := tr.log.filter(func(e: Dictionary) -> bool: return e.what == "event" and e.id == "spill")
	ok(spill.size() == 1 and absf(float(spill[0].t) - plan.ref_time(250.0)) <= 0.11, "a runner event fires when the reference line passes it")
	ok(tr.frame_at(12.0).by_id["mid#0"].wreck == true, "and its wreck action wrecks the vehicle")
	ok(tr.log.filter(func(e: Dictionary) -> bool: return e.what == "pileup").size() >= 1, "the convoy behind a wreck piles into it, logged as a pile-up, not as a level mistake")
	var stuck: Dictionary = tr.frame_at(40.0).by_id["start.start#0"]
	ok(float(stuck.v) < 0.5 and float(stuck.s) < float(tr.frame_at(40.0).by_id["mid#0"].s), "traffic behind a wreck ends up stopped behind it")
	ok(not tr.frames[0].by_id.has("mid.start#0"), "a checkpoint's start vehicle is not in live traffic")

	# The restart formation comes from the definition alone.
	var rt := plan.restart_trace(1)
	near(rt.t0, 18.0, 0.051, "a restart puts the plan clock at the section's time")
	var sv: Dictionary = rt.frames[0].by_id.get("mid.start#0", {})
	ok(not sv.is_empty() and absf(float(sv.s) + 3.5 - 450.0) < 0.001 and int(sv.lane) == 1, "the start vehicle's front is on the checkpoint line, in its lane")
	var crowd := 0
	for v: Dictionary in rt.frames[0].vehicles:
		if v.id != "mid.start#0" and int(v.lane) == 1 and absf(float(v.s) - 446.5) < 7.0 + 4.0:
			crowd += 1
	ok(crowd == 0, "traffic in the start vehicle's way is taken out of the formation")
	var other := tr.frame_at(18.0)
	var same_elsewhere := true
	for v: Dictionary in rt.frames[0].vehicles:
		if v.id != "mid.start#0" and (not other.by_id.has(v.id) or absf(float(other.by_id[v.id].s) - float(v.s)) > 0.001):
			same_elsewhere = false
	ok(same_elsewhere, "everything else is where live traffic is at that moment")
	ok(JSON.stringify(plan.restart_trace(1).frames[0].vehicles) == JSON.stringify(LevelPlan.make(sample()).restart_trace(1).frames[0].vehicles), "the formation is identical every time it is built")

	# Route search: what the layout allows each kind of runner.
	var start := LevelRoutes.start_vehicle(plan, 0)
	ok(start == "start.start#0", "the start vehicle id is flow#number")
	var idle0 := LevelRoutes.search(tr, start, 0.0, LevelRoutes.idle(0))
	ok(not idle0.finished and LevelRoutes.stars(plan, idle0) == 0, "riding the start van never finishes (it leaves by the exit): %s" % idle0.end)
	var safe := LevelRoutes.search(tr, start, 0.0, LevelRoutes.safe())
	ok(safe.finished and safe.transfers.size() >= 2, "a safe line exists at Flow 0 (%d transfers, %.1f s)" % [safe.transfers.size(), safe.finish_t])
	var fast0 := LevelRoutes.search(tr, start, 0.0, LevelRoutes.fast(0))
	var fast4 := LevelRoutes.search(tr, start, 0.0, LevelRoutes.fast(4))
	ok(fast4.finish_t <= fast0.finish_t and fast0.finish_t <= safe.finish_t, "more speed and less margin never make the best time worse")
	var prev := ""
	var chained := true
	for step: Dictionary in safe.transfers:
		chained = chained and (prev == "" or prev == step.from) and float(step.slack) >= 0.0
		prev = step.to
	ok(chained and safe.transfers[0].from == start, "the route is a chain of transfers, each with reach in hand")
	var from_restart := LevelRoutes.search(rt, LevelRoutes.start_vehicle(plan, 1), rt.t0, LevelRoutes.safe())
	ok(from_restart.finished, "the checkpoint's restart formation has a way on at Flow 0")
	ok(LevelRoutes.search(tr, "nobody#0", 0.0, LevelRoutes.safe()).end.contains("is not on the road"), "a start vehicle that is not there is reported")

	# A roof sweep takes an idle rider off a tall roof and spares a low one.
	var b := LevelBuilder.new()
	b.level("t-sweep", "Sweep")
	b.road().lanes(2).straight(600).exit("off", 300, "right").entry("on", 150, "left")
	b.stars(20.0, 30.0, 50.0).finish(500)
	b.section("a").at(50)
	b.start_vehicle("van", 1, 20.0)
	b.vehicle("low", "flatbed", 2, 57, 20.0)
	b.vehicle("leaver", "flatbed", 2, 127, 20.0).take_exit("off")
	b.vehicle("joiner", "van", 1, 100, 20.0).enter_by("on")
	b.flow("late").lane(2).kinds(["sweeper"]).speed(8.0).ahead_of_player(40.0)
	b.event("call").when_player_passes(100).spawn("late")
	b.hazard("g", "low_gantry").at(200).all_lanes().param("clearance", 4.4)
	var sweep_plan := LevelPlan.make(b.build())
	var st := sweep_plan.live_trace()
	var tall := LevelRoutes.search(st, "a.start#0", 0.0, LevelRoutes.idle(0))
	ok(not tall.finished and tall.end.contains("swept off by g"), "standing on a 3.2 m roof under a 4.4 m gantry is swept off: %s" % tall.end)
	ok(LevelRoutes.search(st, "low#0", 0.0, LevelRoutes.idle(0)).finished, "standing on a 1.4 m flatbed passes under it")
	ok(LevelRoutes.search(st, "a.start#0", 0.0, LevelRoutes.safe()).finished, "a runner who can slide or change roof gets through")
	ok(st.frame_at(8.0).by_id["leaver#0"].off == false and st.frame_at(9.5).by_id["leaver#0"].off == true
		and not st.frame_at(11.5).by_id.has("leaver#0"), "a vehicle sent to an exit is off the road past its nose, then gone")
	ok(st.frames[0].by_id["joiner#0"].off == true and st.frame_at(3.5).by_id["joiner#0"].off == false, "a vehicle on an on-ramp is off the road until it joins")
	var called := st.log.filter(func(e: Dictionary) -> bool: return e.what == "event" and e.id == "call")
	var late: Dictionary = st.frame_at(float(called[0].t)).by_id.get("late#0", {})
	ok(not late.is_empty() and absf(float(late.s) + 2.5 - (sweep_plan.ref_s(float(called[0].t)) + 40.0)) < 1.5, "a flow placed ahead of the runner appears that far ahead when its event fires")
	var left := LevelRoutes.search(st, "leaver#0", 0.0, LevelRoutes.idle(0))
	ok(left.end.contains("left by exit off"), "and its rider's end says so: %s" % left.end)
	done()
