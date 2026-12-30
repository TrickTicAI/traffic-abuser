## hazards from above: the laser, plan side (LevelAbove,
## src/level/hazards/above.gd) on the above-road fixture
## (fixtures/above_road.gd): the catalog entry and the data check, the beam's
## geometry on the plan clock (a pulse stands at `at`, a sweep turns about its
## post and back), the route search (an idle rider is hit, a runner who
## presses keys hops a low beam, a high one misses a van's rider), the cut
## (a beam through a van's body dooms it at the meeting time and its roof is
## gone from then: no route survives on it), a restart that replays the same
## cut, the validator's warning findings on every difficulty, and the map.
## Played at the shipped movement preset; nothing here runs the game.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/above_road.gd")
const START := "start.start#0"

func _initialize() -> void:
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_word()
	_geometry()
	_routes()
	_cut()
	_findings()
	_map()
	done()

func _word() -> void:
	ok(LevelCatalog.HAZARDS.has("laser") and String(LevelCatalog.HAZARDS.laser.effect) == "above" and bool(LevelCatalog.HAZARDS.laser.timed),
		"the catalog lists a timed hazard 'laser' with the effect LevelAbove reads")
	for v: String in ["sweep", "pulse", "cut", "high"]:
		var def: LevelDef = FIXTURE.make(v)
		ok(def.check().is_empty() and (LevelBuilder.problems(def) as Array).is_empty(), "'%s': the fixture is sound data: %s" % [v, def.check()])
	var d: Dictionary = FIXTURE.make("sweep").data.duplicate(true)
	(d.hazards as Array)[0].params.mode = "spin"
	has_text(LevelDef.from_data(d).check(), "mode 'spin' is pulse or sweep", "an unknown mode is a problem")
	var d2: Dictionary = FIXTURE.make("pulse").data.duplicate(true)
	(d2.hazards as Array)[0].period = 0.0
	(d2.hazards as Array)[0].active = 0.0
	has_text(LevelDef.from_data(d2).check(), "a laser needs .cycle(period, active)", "a laser without a cycle is a problem")

func _geometry() -> void:
	var plan := LevelPlan.make(FIXTURE.make("pulse"))
	var h: Dictionary = plan.hazards[0]
	var w0 := float(h.phase)
	ok(is_nan(LevelAbove.beam_z(plan.def, h, 0.0, w0 - 0.1)), "a pulse is off before its active time")
	near(LevelAbove.beam_z(plan.def, h, 0.0, w0 + 0.1), 0.0, 0.0001, "a pulse stands across at its place while on")
	near(LevelAbove.beam_z(plan.def, h, 0.0, w0 - 0.1, true), 0.0, 0.0001, "an event-fired pulse is live outside the cycle")
	var sp := LevelPlan.make(FIXTURE.make("sweep"))
	var hs: Dictionary = sp.hazards[0]
	var s0 := float(hs.phase)
	var act := float(hs.active)
	var px := LevelAbove.post_x(sp.def, hs)
	ok(px > sp.lane_offset(3.0), "the sweep's post stands right of the right lane (%.2f m)" % px)
	var arc := deg_to_rad(35.0)
	near(LevelAbove.beam_z(sp.def, hs, 0.0, s0 + 0.0001), absf(px) * tan(arc), 0.05, "the first pass starts %s degrees ahead" % 35)
	near(LevelAbove.beam_z(sp.def, hs, 0.0, s0 + act * 0.5), 0.0, 0.05, "and is square across halfway")
	near(LevelAbove.beam_z(sp.def, hs, 0.0, s0 + act - 0.0001), -absf(px) * tan(arc), 0.05, "and ends as far behind")
	near(LevelAbove.beam_z(sp.def, hs, 0.0, s0 + float(hs.period) + 0.0001), -absf(px) * tan(arc), 0.05, "the next pass goes back")
	near(LevelAbove.reach(sp.def, hs), maxf(absf(px - (sp.lane_offset(1.0) - 1.8)), absf(px - (sp.lane_offset(3.0) + 1.8))) * tan(arc), 0.01,
		"its reach along the road is the far lane edge's")

func _routes() -> void:
	for v: String in ["sweep", "pulse"]:
		var plan := LevelPlan.make(FIXTURE.make(v))
		var tr := plan.live_trace()
		var idle := LevelRoutes.search(tr, START, 0.0, LevelRoutes.idle(0))
		ok(not bool(idle.finished) and String(idle.end).contains("hit by laser l1"), "'%s': a rider who never presses a key is hit: %s" % [v, idle.end])
		var safe := LevelRoutes.search(tr, START, 0.0, LevelRoutes.safe())
		ok(bool(safe.finished), "'%s': the safe line hops the beam and finishes (%s)" % [v, safe.end])
		var beginner := LevelRoutes.search(tr, START, 0.0, LevelRoutes.beginner([1, 2, 3]))
		ok(bool(beginner.finished), "'%s': a beginner's single jump clears it too (%s)" % [v, beginner.end])
		var low := LevelAbove.band(plan.hazards[0])
		ok(low.y - float(LevelCatalog.VEHICLES.van.top) <= LevelAbove.HOP_CLEAR, "'%s': the beam's top is %.2f m over a van's roof: a hop" % [v, low.y - float(LevelCatalog.VEHICLES.van.top)])
		ok(not plan.live_trace().log.any(func(e: Dictionary) -> bool: return String(e.what) == "cut"), "'%s': a beam over the vans' roofs cuts nothing" % v)
	var high := LevelPlan.make(FIXTURE.make("high"))
	var r := LevelRoutes.search(high.live_trace(), START, 0.0, LevelRoutes.idle(0))
	ok(bool(r.finished), "a beam over a van rider's head misses even a rider who does nothing (%s)" % r.end)
	ok(LevelAbove.answer(high.hazards[0], 3.2) == "over a van's roof" and LevelAbove.answer(LevelPlan.make(FIXTURE.make("pulse")).hazards[0], 3.2) == "jump it from a van"
		and LevelAbove.answer(LevelPlan.make(FIXTURE.make("cut")).hazards[0], 3.2) == "cuts a van, leave it", "the map's answers: over, jump, leave")

func _cut() -> void:
	var plan := LevelPlan.make(FIXTURE.make("cut"))
	var tr := plan.live_trace()
	var cut := {}
	var wreck := {}
	for e: Dictionary in tr.log:
		if String(e.what) == "cut" and not cut.has(String(e.id)):
			cut[String(e.id)] = float(e.t)
		if String(e.what) == "wreck":
			wreck[String(e.id)] = String(e.why)
	ok(cut.has(START), "a beam at 2.6-3.0 m cuts the van it meets while on, the start van: %s" % [cut.keys()])
	ok(not cut.has("c1_1") and not cut.has("c1_2"), "the cluster's vans beside it pass while it is dark and are not cut")
	ok(String(wreck.get(START, "")) == "cut by laser l1", "the cut van is a wreck at the cut: %s" % wreck.get(START, "none"))
	# Doomed ahead of the meeting: hazard lights from then, and its roof ends at the cut.
	var frame: Dictionary = tr.frames[tr.index_at(float(cut[START]) + 0.2)]
	var v: Dictionary = frame.by_id.get(START, {})
	ok(v.has(LevelHold.ROOF_UNTIL), "the cut van carries roof_until in the trace")
	var until := float(v.get(LevelHold.ROOF_UNTIL, NAN))
	ok(until - float(cut[START]) >= 1.0, "it is doomed %.2f s before the cut (hazard lights)" % (until - float(cut[START])))
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	ok(absf(until - meet) <= 0.3, "the cut is where its front meets the beam: %.2f s (the van's front at the beam at %.2f s)" % [until, meet])
	for runner: Dictionary in [LevelRoutes.idle(0), LevelRoutes.safe(), LevelRoutes.fast(4)]:
		var r := LevelRoutes.search(tr, START, 0.0, runner)
		ok(not bool(r.finished) and String(r.end).contains("its roof was gone"), "%s: lost with the cut roof: %s" % [runner.name, r.end])
	# A restart replays it: the formation at the start and a fresh live plan cut at the same times.
	var again := LevelPlan.make(FIXTURE.make("cut"))
	var cut2 := {}
	for e: Dictionary in again.live_trace().log:
		if String(e.what) == "cut" and not cut2.has(String(e.id)):
			cut2[String(e.id)] = float(e.t)
	ok(cut2 == cut, "a second plan cuts the same vans at the same times")
	var sim := LevelSim.new(plan)
	sim.formation(0)
	sim.advance_to(meet + 1.0)
	var v2 := sim.find(START)
	ok(not v2.is_empty() and bool(v2.wreck) and is_equal_approx(float(v2.get(LevelHold.ROOF_UNTIL, NAN)), until), "the restart formation's run cuts the start van at the same moment")

func _findings() -> void:
	for diff: String in LevelCatalog.DIFFICULTIES:
		var plan := LevelPlan.make(FIXTURE.make("sweep"), diff)
		var found := LevelAbove.warnings(plan)
		ok(not found.is_empty() and found.all(func(f: Dictionary) -> bool: return bool(f.ok)), "%s: the sweep's warnings pass: %s" % [diff, _texts(found)])
	var easy := LevelPlan.make(FIXTURE.make("sweep"), "easy")
	near(float(easy.hazards[0].warn), 1.2, 0.001, "Easy warns 20 % longer (1.2 s)")
	near(float(easy.hazards[0].period), 3.6, 0.001, "and runs the cycle 20 % slower")
	var brutal := LevelPlan.make(FIXTURE.make("sweep"), "brutal")
	near(float(brutal.hazards[0].warn), 1.0, 0.001, "Brutal keeps the 1 s warning")
	ok(float(brutal.hazards[0].period) < 3.0, "and tightens the cycle (%.2f s)" % float(brutal.hazards[0].period))
	var d: Dictionary = FIXTURE.make("sweep").data.duplicate(true)
	(d.hazards as Array)[0].warn = 0.7
	(d.hazards as Array)[0].params.thick = 0.1
	var bad := LevelAbove.warnings(LevelPlan.make(LevelDef.from_data(d)))
	has_text(_texts(bad), "only 0.7 s of warning", "a 0.7 s warning fails")
	has_text(_texts(bad), "does not read at speed", "a 0.1 m beam fails")
	var d2: Dictionary = FIXTURE.make("sweep").data.duplicate(true)
	(d2.hazards as Array)[0].period = 2.4
	(d2.hazards as Array)[0].active = 1.4
	has_text(_texts(LevelAbove.warnings(LevelPlan.make(LevelDef.from_data(d2)))), "runs into the active time", "a warning with no dark gap before it fails")
	var report := LevelValidator.validate(FIXTURE.make("sweep"), ["standard"])
	var rule3: Dictionary = (report.difficulties.standard.rules as Array)[3]
	ok(bool(rule3.ok), "the validator's rule 3 passes for the sweep: %s" % [_texts(rule3.findings)])
	var rule5: Dictionary = (report.difficulties.standard.rules as Array)[5]
	has_text(_texts(rule5.findings), "Hazards from above", "rule 5 says what the hazards did to the traffic")

func _map() -> void:
	for v: String in ["sweep", "pulse", "cut"]:
		var svg := LevelMap.draw(FIXTURE.make(v)).to_svg()
		ok(svg.contains("above-l1"), "'%s': the map marks the laser (group above-l1; its words are drawn as glyphs)" % v)

func _texts(list: Array) -> Array:
	var out: Array = []
	for f: Dictionary in list:
		out.append(String(f.text))
	return out
