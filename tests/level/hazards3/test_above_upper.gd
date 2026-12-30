## hazards from above over an upper road, plan side (LevelAbove,
## src/level/hazards/above.gd) on the above-upper fixture (fixtures/above_upper.gd:
## a one-lane pier 2 m up on the left of a three-lane road, the runner on a
## pier van, vans in L1 beside it the way out): the word .param("road", id)
## and its data check; a ball over the pier strikes the pier van (knocked off
## the pier's outer edge, its roof gone) and throws a rider who stays; one
## swinging the other way knocks it down onto the main road, which the
## validator fails; a main-road ball whose arc reaches the pier strikes there
## too; the route search (an idle rider dies, safe and fast runners jump down
## to L1 and finish); warnings on every difficulty; the map marks it on the
## pier's lane. A laser over the pier, its beam above the pier's deck: a
## rider who stays is hit, runners who hop or leave finish; a low one cuts
## the pier van and nothing on the main road. Played at the shipped movement
## preset; nothing here runs the game.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/above_upper.gd")
const START := "start.start#0"

func _initialize() -> void:
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_word()
	_ball()
	_main_ball()
	_routes()
	_findings()
	_laser()
	_map()
	done()

func _word() -> void:
	ok(LevelCatalog.HAZARDS.wrecking_ball.params.has("road") and LevelCatalog.HAZARDS.laser.params.has("road"), "the wrecking ball and the laser have a `road` setting in the catalog")
	for v: String in ["ball", "ball_in", "main_ball", "laser", "laser_cut"]:
		var def: LevelDef = FIXTURE.make(v)
		ok(def.check().is_empty() and (LevelBuilder.problems(def) as Array).is_empty(), "'%s': the fixture is sound data: %s %s" % [v, def.check(), LevelBuilder.problems(def)])
	var def0: LevelDef = FIXTURE.make("ball")
	near(LevelAbove.base(def0, def0.data.hazards[0]), FIXTURE.DECK, 0.01, "the ball stands on the pier's deck, %.1f m up" % FIXTURE.DECK)
	var d: Dictionary = def0.data.duplicate(true)
	(d.hazards as Array)[0].params.erase("road")
	has_text(LevelDef.from_data(d).check(), "param(\"road\"", "upper lanes without the road word are refused, and the message names it")
	var d2: Dictionary = def0.data.duplicate(true)
	(d2.hazards as Array)[0].lanes = [1]
	has_text(LevelDef.from_data(d2).check(), "not on the upper road 'pier'", "a main lane under road 'pier' is refused")
	var d3: Dictionary = def0.data.duplicate(true)
	(d3.hazards as Array)[0].params.road = "express"
	has_text(LevelDef.from_data(d3).check(), "not an upper road", "an unknown road is refused")
	var d4: Dictionary = def0.data.duplicate(true)
	(d4.hazards as Array)[0].at = def0.upper_road("pier").to + 10.0
	has_text(LevelDef.from_data(d4).check(), "not beside the main road", "a ball where the pier is not beside the road is refused")

func _log(tr: LevelTrace, what: String) -> Array:
	var out: Array = []
	for e: Dictionary in tr.log:
		if String(e.what) == what:
			out.append(e)
	return out

func _ball() -> void:
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	var def: LevelDef = FIXTURE.make("ball")
	var plan := LevelPlan.make(def)
	var h: Dictionary = plan.hazards[0]
	var g := LevelAbove.ball_geo(def, h)
	near(float(g.px), def.lane_offset(0.0), 0.001, "the pivot is over the pier's lane")
	near(float(LevelAbove.ball_pose(def, h, float(h.phase) + float(h.active) * 0.5).y), FIXTURE.DECK + 2.88, 0.01, "the ball's lowest is 2.88 m above the pier's deck")
	var tr := plan.live_trace()
	var knocks := _log(tr, "knock")
	print("ball knocks: %s" % [knocks])
	ok(knocks.size() == 1 and String(knocks[0].id) == START and String(knocks[0].why).contains("off the pier road to the left") and absf(float(knocks[0].t) - meet) < 1.0,
		"it strikes the pier van as it passes under (%.1f s) and knocks it off the pier's outer edge, nothing else: %s" % [meet, knocks])
	ok(_log(tr, "knock_down").is_empty() and _log(tr, "knock_blocked").is_empty(), "outward: no knock down onto the main road, none into a taken lane")
	var gone := _log(tr, "gone").filter(func(e: Dictionary) -> bool: return String(e.id) == START)
	ok(gone.size() == 1 and String(gone[0].why).contains("swerved off"), "the plan has the pier van gone over the edge: %s" % [gone])
	var plan2 := LevelPlan.make(FIXTURE.make("ball"))
	ok(str(_log(plan2.live_trace(), "knock")) == str(knocks), "a replanned level knocks the same")

func _main_ball() -> void:
	var def: LevelDef = FIXTURE.make("main_ball")
	var plan := LevelPlan.make(def)
	var tr := plan.live_trace()
	var knocks := _log(tr, "knock")
	print("main ball knocks: %s" % [knocks])
	ok(knocks.any(func(e: Dictionary) -> bool: return String(e.id) == START and String(e.why).contains("pier")),
		"a ball over L1 whose arc reaches the pier strikes the pier van there: %s" % [knocks])
	var idle := LevelRoutes.search(tr, START, 0.0, LevelRoutes.idle(0))
	ok(not bool(idle.finished) and _struck(idle.end), "and a rider who stays on its roof goes with it: %s" % idle.end)

func _routes() -> void:
	var plan := LevelPlan.make(FIXTURE.make("ball"))
	var tr := plan.live_trace()
	var idle := LevelRoutes.search(tr, START, 0.0, LevelRoutes.idle(0))
	ok(not bool(idle.finished) and _struck(idle.end), "a rider who stays on the pier van is lost at the strike: %s" % idle.end)
	for r: Dictionary in [LevelRoutes.safe(), LevelRoutes.fast(3)]:
		var res := LevelRoutes.search(tr, START, 0.0, r)
		ok(bool(res.finished), "%s finishes (down to L1): %s" % [r.name, res.end])

func _findings() -> void:
	for diff: String in LevelCatalog.DIFFICULTIES:
		var plan := LevelPlan.make(FIXTURE.make("ball"), diff)
		var found := LevelAbove.warnings(plan)
		ok(not found.is_empty() and found.all(func(f: Dictionary) -> bool: return bool(f.ok)), "%s: the warnings pass: %s" % [diff, _texts(found)])
		ok(float(plan.hazards[0].warn) >= 1.0, "%s: at least 1 s of warning (%.2f s)" % [diff, float(plan.hazards[0].warn)])
	var good := LevelPlan.make(FIXTURE.make("ball"))
	var fine := LevelAbove.findings(good, [["the live plan", good.live_trace()]])
	ok(fine.all(func(f: Dictionary) -> bool: return bool(f.ok)), "an outward knock passes rule 5: %s" % [_texts(fine)])
	var inward := LevelPlan.make(FIXTURE.make("ball_in"))
	var bad := LevelAbove.findings(inward, [["the live plan", inward.live_trace()]])
	ok(bad.any(func(f: Dictionary) -> bool: return not bool(f.ok) and String(f.text).contains("inner edge")),
		"a knock off the pier's inner edge, onto the main road, fails: %s" % [_texts(bad)])
	var rule5: Dictionary = (LevelValidator.validate(FIXTURE.make("ball"), ["standard"]).difficulties.standard.rules as Array)[5]
	has_text(_texts(rule5.findings), "Hazards from above", "rule 5 says what the ball did to the traffic")

func _laser() -> void:
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	var def: LevelDef = FIXTURE.make("laser")
	var plan := LevelPlan.make(def)
	var h: Dictionary = plan.hazards[0]
	near(LevelAbove.base(def, h), FIXTURE.DECK, 0.01, "laser: it stands on the pier's deck")
	near(LevelAbove.post_x(def, h), LevelAbove.span(def, h).y + LevelAbove.POST_OUT_UPPER, 0.001, "laser: its post on the pier's shoulder")
	var tr := plan.live_trace()
	ok(_log(tr, "cut").is_empty(), "laser: 4.0 m over the pier's deck it cuts no van (roofs 3.2 m)")
	var idle := LevelRoutes.search(tr, START, 0.0, LevelRoutes.idle(0))
	ok(not bool(idle.finished) and String(idle.end).contains("hit by laser l1") and String(idle.end).contains("beam 6.0-6.4 m, roof 5.2 m"),
		"laser: a rider who never presses a key on the pier van is hit, heights above the main road: %s" % idle.end)
	for r: Dictionary in [LevelRoutes.safe(), LevelRoutes.fast(3)]:
		var res := LevelRoutes.search(tr, START, 0.0, r)
		ok(bool(res.finished), "laser: %s finishes (hops it or leaves): %s" % [r.name, res.end])
	var cut_plan := LevelPlan.make(FIXTURE.make("laser_cut"))
	var cut := cut_plan.live_trace()
	var cuts := _log(cut, "cut")
	ok(cuts.size() == 1 and String(cuts[0].id) == START and absf(float(cuts[0].t) - (meet - 3.0)) < 3.5,
		"laser at 2.6 m over the pier: it cuts the pier van and nothing on the main road below: %s" % [cuts])
	var lost := LevelRoutes.search(cut, START, 0.0, LevelRoutes.idle(0))
	ok(not bool(lost.finished), "laser at 2.6 m: a rider who stays is lost with the cut roof: %s" % lost.end)
	for diff: String in LevelCatalog.DIFFICULTIES:
		var found := LevelAbove.warnings(LevelPlan.make(FIXTURE.make("laser"), diff))
		ok(found.all(func(f: Dictionary) -> bool: return bool(f.ok)), "laser %s: the warnings pass" % diff)

func _map() -> void:
	var y_pier := _mark_y(FIXTURE.make("ball"), "w1")
	var y_main := _mark_y(FIXTURE.make("main_ball"), "w1")
	ok(not is_nan(y_pier) and not is_nan(y_main) and y_pier < y_main - 5.0, "the map marks it on the pier's lane, beside the road's L1 (mark at y %.1f, one over L1 at %.1f)" % [y_pier, y_main])
	var y_laser := _mark_y(FIXTURE.make("laser"), "l1")
	ok(absf(y_laser - y_pier) < 0.5, "and the laser over the pier there too (y %.1f)" % y_laser)

## Where the map draws a mark's top (the ball's arc, the laser's line), or NAN.
func _mark_y(def: LevelDef, id: String) -> float:
	var svg := LevelMap.draw(def).to_svg()
	var i := svg.find("<g id=\"above-%s\">" % id)
	var m := RegEx.create_from_string("(?:<path d=\"M [0-9.-]+ |<line x1=\"[0-9.-]+\" y1=\")([0-9.-]+)").search(svg, maxi(i, 0))
	return NAN if i < 0 or m == null else float(m.get_string(1))

## Thrown off by the ball, or its roof gone with the knock (off the pier) at the strike.
func _struck(end: String) -> bool:
	return end.contains("wrecking ball") or end.contains("roof was gone at 11.4")

func _texts(list: Array) -> Array:
	var out: Array = []
	for f: Dictionary in list:
		out.append(String(f.text))
	return out
