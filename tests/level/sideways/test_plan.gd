## sideways moves, the data and plan side (LevelSideways). On a
## straight road with one cluster (fixtures/sideways_road.gd): the words'
## data (saved and loaded byte for byte, the data check), the plan's signal
## and move at the vehicle's own times and rates, the off_map's leave and a
## rider lost with it, the trace's windows and the routes' landing rule, the
## validator's findings on each broken variant and none on the good level,
## the old swerve unchanged, and the map. Plan only, at the shipped preset.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/sideways/fixtures/sideways_road.gd")
const CUTTER := "c1_1#0"
const OFF_ONE := "c1_3#0"
const CHANGER := "c1_4#0"

func _initialize() -> void:
	var def: LevelDef = FIXTURE.make()
	ok(LevelBuilder.problems(def).is_empty(), "the sideways fixture builds clean: %s" % [LevelBuilder.problems(def)])
	_data(def)
	var plan := LevelPlan.make(def)
	_moves(plan)
	_off_map(plan)
	_routes(plan)
	_findings(def)
	_old_swerve()
	_map(def)
	done()

func _types(def: LevelDef, id: String) -> Array:
	return (def.find("flows", id).behaviours as Array).map(func(b: Dictionary) -> String: return String(b.type))

func _data(def: LevelDef) -> void:
	ok(_types(def, "c1_1") == ["cut_in"] and _types(def, "c1_3") == ["off_map"] and _types(def, "c1_4") == ["lane_change", "swerve_round"],
		"the words are behaviours of the cluster's vehicles: %s %s %s" % [_types(def, "c1_1"), _types(def, "c1_3"), _types(def, "c1_4")])
	var b: Dictionary = def.find("flows", "c1_1").behaviours[0]
	near(float(b.at), LevelTuning.along(FIXTURE.CUT_AT), 0.001, "`at` is scaled along the road")
	ok(int(b.to_lane) == 2 and is_equal_approx(float(b.warn), 1.0), "to_lane and warn are as written: %s" % [b])
	var off: Dictionary = def.find("flows", "c1_3").behaviours[0]
	ok(String(off.side) == "right" and is_equal_approx(float(off.warn), 1.5), "off_map's side and its default warn 1.5 s: %s" % [off])
	for t: String in LevelSideways.TYPES:
		ok(LevelCatalog.BEHAVIOURS.has(t), "the catalog lists %s" % t)
	var text := def.to_json()
	var back := LevelDef.from_json(text)
	ok(back != null and back.to_json() == text and back.check().is_empty(), "a level with sideways moves saves to JSON, loads back byte for byte and checks clean")
	has_text(Array(FIXTURE.make("lane2").check()), "an off_map leaves from the outer lane", "an off_map from a middle lane is refused")
	var bad := def.data.duplicate(true)
	for f: Dictionary in bad.flows:
		for x: Dictionary in f.behaviours:
			if String(x.type) == "cut_in":
				x.to_lane = 4
			if String(x.type) == "swerve_round":
				x.side = "up"
	var msgs := Array(LevelDef.from_data(bad).check())
	has_text(msgs, "lane 4 is not a lane of the main road", "a target lane off the road is refused")
	has_text(msgs, "side is \"left\" or \"right\"", "a side that is not left or right is refused")

func _event(log: Array, id: String, what: String, nth := 0) -> Dictionary:
	var n := 0
	for e: Dictionary in log:
		if String(e.id) == id and String(e.what) == what:
			if n == nth:
				return e
			n += 1
	return {}

func _moves(plan: LevelPlan) -> void:
	var live := plan.live_trace()
	var sig := _event(live.log, CUTTER, "signal")
	var mv := _event(live.log, CUTTER, "move")
	ok(not sig.is_empty() and not mv.is_empty(), "the cutter is logged signal and move: %s %s" % [sig, mv])
	if sig.is_empty() or mv.is_empty():
		return
	near(float(sig.until) - float(sig.t), 1.0, LevelPlan.DT + 0.001, "its signal comes warn (1 s) before the move")
	near(float(mv.t), float(sig.until), LevelPlan.DT * 0.5 + 0.001, "the move is logged at its time")
	var before: Dictionary = live.frame_at(float(sig.t) - LevelPlan.DT).by_id[CUTTER]
	var front := float(before.s) + float(LevelCatalog.VEHICLES.van.length) * 0.5 + float(before.v) * (float(sig.until) - float(sig.t))
	near(front, LevelTuning.along(FIXTURE.CUT_AT), 0.3, "its front reaches `at` when it moves")
	var l2 := plan.lane_offset(2.0)
	var l3 := plan.lane_offset(3.0)
	var half: Dictionary = live.frame_at(float(mv.t) + 0.5).by_id[CUTTER]
	near(absf(float(half.side) - l3), (0.5 + LevelPlan.DT) * LevelSideways.RATE.cut_in, 0.05, "half a second (and the step it is logged in) in, it has moved at the cut-in's rate (3.6 m/s)")
	var done_t := float(mv.until)
	near(done_t - float(mv.t), absf(l3 - l2) / LevelSideways.RATE.cut_in - LevelPlan.DT, 0.01, "a lane in 1 s (from the step before the one it is logged in)")
	near(float(live.frame_at(done_t + 0.2).by_id[CUTTER].side), l2, 0.01, "and then it is in lane 2")
	# The lane change and the swerve round of vehicle 4.
	var lc := _event(live.log, CHANGER, "move", 0)
	var out := _event(live.log, CHANGER, "move", 1)
	var back := _event(live.log, CHANGER, "move", 2)
	ok(not lc.is_empty() and not out.is_empty() and not back.is_empty(), "vehicle 4 changes lane, swerves out and comes back: %s / %s / %s" % [lc, out, back])
	if not back.is_empty():
		near(float(lc.until) - float(lc.t), absf(l3 - l2) / Vehicle.LANE_CHANGE_SPEED - LevelPlan.DT, 0.01, "the lane change moves at the drivers' 1.6 m/s")
		near(float(live.frame_at(float(lc.until) + 0.3).by_id[CHANGER].side), l2, 0.01, "after it, lane 2")
		near(float(live.frame_at(float(out.until) + 0.3).by_id[CHANGER].side), plan.lane_offset(1.0), 0.01, "round: out to lane 1")
		var ran := float(live.frame_at(float(back.t) - LevelPlan.DT).by_id[CHANGER].s) - float(live.frame_at(float(out.until)).by_id[CHANGER].s)
		near(ran, LevelSideways.ROUND_HOLD, LevelTuning.along(18.0) * LevelPlan.DT + 0.3, "it runs ROUND_HOLD metres in lane 1 before it comes back")
		near(float(live.frame_at(float(back.until) + 0.3).by_id[CHANGER].side), l2, 0.01, "and comes back to lane 2")
	var bad := 0
	for e: Dictionary in live.log:
		if ["overlap", "pileup", "wreck"].has(String(e.what)):
			bad += 1
	ok(bad == 0, "nobody rams anybody in the live plan (%d overlaps, pile-ups or wrecks)" % bad)
	# The trace's windows: from the signal, the routes know where the cutter goes.
	var at_sig: Dictionary = live.frame_at(float(sig.t)).by_id[CUTTER]
	var mvw: Array = at_sig.get("mv", [])
	ok(mvw.size() == 1 and absf(float(mvw[0][0]) - float(sig.until)) < 0.001 and absf(float(mvw[0][3]) - l2) < 0.001, "the trace carries its move's window from the signal: %s" % [mvw])
	var early: Dictionary = live.frame_at(float(sig.t) - 2.0).by_id[CUTTER]
	ok(early.has("mv"), "and a coming move LOOK_AHEAD s before (from its words)")

func _off_map(plan: LevelPlan) -> void:
	var live := plan.live_trace()
	var sig := _event(live.log, OFF_ONE, "signal")
	var off := _event(live.log, OFF_ONE, "off_map")
	var gone := _event(live.log, OFF_ONE, "gone")
	ok(not sig.is_empty() and not off.is_empty() and not gone.is_empty(), "the off_map flatbed is logged signal, off_map and gone")
	if gone.is_empty():
		return
	near(float(off.t) - float(sig.t), 1.5, LevelPlan.DT + 0.001, "its signal is 1.5 s")
	near(float(gone.t) - float(off.t), LevelSideways.OFF_CLEAR_TIME, LevelPlan.DT * 0.5 + 0.001, "it is gone OFF_CLEAR_TIME after it leaves")
	var at_sig: Dictionary = live.frame_at(float(sig.t)).by_id[OFF_ONE]
	ok(at_sig.has("slide_t") and bool(at_sig.get("off_map", false)), "from the signal the trace has its leave time (the slide's key) and marks it off_map")
	var last: Dictionary = live.frame_at(float(gone.t) - LevelPlan.DT).by_id.get(OFF_ONE, {})
	var paved := 3.0 * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER
	ok(not last.is_empty() and float(last.side) > paved - 1.0, "by then it is at the right edge (%.2f m, edge %.2f m)" % [float(last.get("side", 0.0)), paved])

func _routes(plan: LevelPlan) -> void:
	var live := plan.live_trace()
	var off := _event(live.log, OFF_ONE, "off_map")
	var idle := LevelRoutes.search(live, OFF_ONE, float(off.t) - 3.0, LevelRoutes.idle(0))
	ok(not bool(idle.finished) and String(idle.end).contains("off the road"), "a rider who stays on the off_map truck is lost with it: %s" % idle.end)
	var late := 0
	var moving := 0
	for id: String in ["c1_2#0", "c1_1#0", "c1_4#0", "late#0"]:
		var r := LevelRoutes.search(live, id, 0.0, LevelRoutes.fast(4))
		for tr: Dictionary in r.transfers:
			var land := float(tr.t) + float(tr.air)
			if String(tr.to) == OFF_ONE and land >= float(off.t):
				late += 1
	ok(late == 0, "no route lands on the off_map truck at or after it leaves")
	# The landing rule on a roof that moves sideways.
	var w := {"air": 0.6, "from_top": [-7.0, 4.0], "to_top": [-3.5, 1.6]}
	var v := {"s": 200.0, "side": plan.lane_offset(2.0)}
	var mover := {"s": 210.0, "v": 18.0, "side": plan.lane_offset(3.0), "mv": [[10.3, 11.3, plan.lane_offset(3.0), plan.lane_offset(2.0)]]}
	var still := {"s": 210.0, "v": 18.0, "side": plan.lane_offset(3.0)}
	var after := {"s": 210.0, "v": 18.0, "side": plan.lane_offset(3.0), "mv": [[12.0, 13.0, plan.lane_offset(3.0), plan.lane_offset(2.0)]]}
	var frame := {"t": 10.0, "vehicles": []}
	ok(LevelSideways.flight_hit(plan, frame, v, mover, w) and not LevelSideways.flight_hit(plan, frame, v, still, w) and not LevelSideways.flight_hit(plan, frame, v, after, w),
		"flight_hit: a landing on a roof that moves sideways then is refused; on a still one, or one that moves later, it is not")

func _traces(plan: LevelPlan) -> Array:
	var traces: Array = [["the live plan", plan.live_trace()]]
	for i in plan.checkpoints:
		if i > 0:
			traces.append(["the restart at '%s'" % plan.sections[i].id, plan.restart_trace(i)])
	return traces

func _fails(def: LevelDef) -> Array:
	var plan := LevelPlan.make(def)
	var out: Array = []
	for f: Dictionary in LevelSideways.findings(plan, _traces(plan)):
		if not bool(f.ok):
			out.append(String(f.text))
	return out

func _findings(def: LevelDef) -> void:
	var good := _fails(def)
	ok(good.is_empty(), "the good level has no sideways finding: %s" % [good])
	for pair: Array in [
		["short", "only 0.6 s of signal on Standard", "a signal under 1 s"],
		["ram", "the target lane is not clear", "a cut-in beside another vehicle"],
		["crowd", "the target lane is not clear", "a lane change into a lane with a van in it"],
		["bend", "the road bends within its travel", "an off_map on a bend"],
		["exit", "the off_map side is not clear", "an exit beside an off_map"]]:
		var bad := FIXTURE.make(String(pair[0]))
		ok(LevelBuilder.problems(bad).is_empty(), "the '%s' variant builds: %s" % [pair[0], LevelBuilder.problems(bad)])
		has_text(_fails(bad), String(pair[1]), "a finding fires on %s" % pair[2])
	var report := LevelValidator.validate(def, ["standard"])
	var seen := false
	for r: Dictionary in report.difficulties.standard.rules:
		for f: Dictionary in r.findings:
			seen = seen or String(f.text).contains("sideways move's way is clear")
	ok(seen, "the validator's report carries the sideways findings")
	# On brutal the signal is scaled by its hazard time scale.
	var brutal := LevelPlan.make(def, "brutal")
	var sig := _event(brutal.live_trace().log, CUTTER, "signal")
	near(float(sig.get("until", 0.0)) - float(sig.get("t", 0.0)), float(LevelCatalog.DIFFICULTY.brutal.hazard_time_scale), LevelPlan.DT + 0.001, "on brutal the 1 s signal is scaled by the hazard time scale")

## A swerve without `warn` is the old one: no signal, the drivers' rate, no state.
func _old_swerve() -> void:
	var b := LevelBuilder.new()
	b.level("old-swerve", "Old swerve").world(1, 1)
	b.road().lanes(3).straight(800)
	b.stars(30.0, 40.0, 50.0).ranks(100, 200, 300, 400)
	b.finish(600.0)
	b.section("s").at(40)
	b.start_on("v", 0)
	b.vehicle("v", "van", 1, 60, 18).swerve(200, 2)
	var def := b.build()
	var beh: Dictionary = def.find("flows", "v").behaviours[0]
	ok(not beh.has("warn") and beh.keys().size() == 4, "the old swerve's data is as before: %s" % [beh])
	var live := LevelPlan.make(def).live_trace()
	ok(_event(live.log, "v#0", "signal").is_empty() and _event(live.log, "v#0", "move").is_empty(), "it logs no signal or move")
	var t := 0.0
	var started := -1.0
	while t < 20.0:
		var v: Dictionary = live.frame_at(t).by_id.get("v#0", {})
		if not v.is_empty() and started < 0.0 and float(v.side) > LevelPlan.make(def).lane_offset(1.0) + 0.01:
			started = t
		t += LevelPlan.DT
	var v1: Dictionary = live.frame_at(started + 1.0).by_id["v#0"]
	near(float(v1.side) - LevelPlan.make(def).lane_offset(1.0), Vehicle.LANE_CHANGE_SPEED * 1.0, 0.2, "and moves at the drivers' 1.6 m/s")

func _map(def: LevelDef) -> void:
	var map := LevelMap.draw(def)
	var svg := map.to_svg()
	ok(svg.contains('id="move-c1_1-cut_in-%d"' % roundi(LevelTuning.along(FIXTURE.CUT_AT))), "the cut-in is marked on the straightened road")
	ok(svg.contains('id="move-c1_3-off_map-%d"' % roundi(LevelTuning.along(FIXTURE.OFF_AT))), "and the off_map")
	ok(map._flow_words(def.find("flows", "c1_3")).contains("goes off the map to the right"), "the flow's words say it goes off the map: %s" % map._flow_words(def.find("flows", "c1_3")))
	var mo := false
	for m: Dictionary in map.moments:
		for title: String in m.titles:
			mo = mo or title.contains("goes off the map")
	ok(mo, "a moment shows the off_map")
	var written := map.save(ProjectSettings.globalize_path("res://build/test/sideways-map"))
	ok(written.size() >= 1, "the map is written: %s" % [written])
