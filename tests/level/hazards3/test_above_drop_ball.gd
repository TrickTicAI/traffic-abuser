## hazards from above: the drop and the wrecking ball, plan side
## (LevelAbove, src/level/hazards/above.gd) on the above-road fixture
## (fixtures/above_road.gd, variants "drop", "girder", "ball"; a van in L3 just
## behind the start van is the way out): the catalog entries and the data
## check; the drop lands on the plan clock, crushes the start van (its roof
## gone from then) and leaves a stopped load in each of its lanes; the ball
## swings on its cycle, knocks the start van one lane over (an empty one) and
## throws a rider who stays; a replanned level does all of it the same; the
## route search (an idle rider dies, safe and fast runners finish on the L3
## van); the validator (warnings on every difficulty, Easy longer, Brutal
## at least 1 s; a knock into a taken lane fails); and the map.
## Played at the shipped movement preset; nothing here runs the game.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/above_road.gd")
const START := "start.start#0"

func _initialize() -> void:
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_word()
	_drop()
	_ball()
	_routes()
	_findings()
	_map()
	done()

func _word() -> void:
	for t: String in ["drop", "wrecking_ball"]:
		ok(LevelCatalog.HAZARDS.has(t) and String(LevelCatalog.HAZARDS[t].effect) == "above" and bool(LevelCatalog.HAZARDS[t].timed),
			"the catalog lists a timed hazard '%s' with the effect LevelAbove reads" % t)
	for v: String in ["drop", "girder", "ball"]:
		var def: LevelDef = FIXTURE.make(v)
		ok(def.check().is_empty() and (LevelBuilder.problems(def) as Array).is_empty(), "'%s': the fixture is sound data: %s" % [v, def.check()])
	var d: Dictionary = FIXTURE.make("drop").data.duplicate(true)
	(d.hazards as Array)[0].params.object = "piano"
	has_text(LevelDef.from_data(d).check(), "piano", "an unknown drop object is a problem")
	var d2: Dictionary = FIXTURE.make("ball").data.duplicate(true)
	(d2.hazards as Array)[0].period = 0.0
	(d2.hazards as Array)[0].active = 0.0
	ok(not LevelDef.from_data(d2).check().is_empty(), "a wrecking ball without a cycle is a problem: %s" % [LevelDef.from_data(d2).check()])

func _log(tr: LevelTrace, what: String) -> Array:
	var out: Array = []
	for e: Dictionary in tr.log:
		if String(e.what) == what:
			out.append(e)
	return out

func _drop() -> void:
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	for v: String in ["drop", "girder"]:
		var plan := LevelPlan.make(FIXTURE.make(v))
		var tr := plan.live_trace()
		var crushed := _log(tr, "crushed")
		ok(crushed.size() == 1 and String(crushed[0].id) == START and absf(float(crushed[0].t) - (meet + 0.2)) <= 2.0 * LevelPlan.DT + 0.001,
			"'%s': it lands as planned (%.1f s after the van's front passes under) and crushes the start van and nothing else: %s" % [v, 0.2, crushed])
		var landed := _log(tr, "landed")
		ok(landed.size() == (2 if v == "girder" else 1), "'%s': a stopped load stays in each of its lanes: %s" % [v, landed.map(func(e: Dictionary) -> String: return String(e.id))])
		var gone := true
		for o: Dictionary in tr.frame_at(meet + 0.5).vehicles:
			if String(o.id) == START:
				gone = false
		ok(gone, "'%s': the crushed van is off the road after it" % v)
		var plan2 := LevelPlan.make(FIXTURE.make(v))
		var again := plan2.live_trace()
		ok(str(_log(again, "crushed")) == str(crushed) and str(_log(again, "landed")) == str(landed), "'%s': a replanned level drops the same" % v)

func _ball() -> void:
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	var def: LevelDef = FIXTURE.make("ball")
	var plan := LevelPlan.make(def)
	var h: Dictionary = plan.hazards[0]
	var g := LevelAbove.ball_geo(def, h)
	near(float(g.py), 9.0, 0.001, "the pivot is the art's, 9.0 m up at chain 6.12")
	near(float(g.py) - float(g.chain), 2.88, 0.001, "the ball's centre is 2.88 m up at the bottom of its swing")
	var w := LevelAbove.window(h, meet)
	var p0 := LevelAbove.ball_pose(def, h, float(w[0]))
	var p1 := LevelAbove.ball_pose(def, h, float(w[0]) + float(h.active))
	ok(signf(p0.x - float(g.px)) == -signf(p1.x - float(g.px)) and p0.x > float(g.px), "it swings from the right across to the left in an active time (%.1f to %.1f m)" % [p0.x, p1.x])
	var p2 := LevelAbove.ball_pose(def, h, float(w[0]) + float(h.period) + float(h.active))
	ok(p2.x > float(g.px), "and back the next time (%.1f m)" % p2.x)
	var tr := plan.live_trace()
	var knocks := _log(tr, "knock")
	ok(knocks.size() == 1 and String(knocks[0].id) == START and String(knocks[0].why).contains("lane 1"), "it knocks the start van into the empty lane 1, nothing else: %s" % [knocks])
	ok(_log(tr, "knock_blocked").is_empty(), "no knock into a taken lane")
	var lane := -1
	for o: Dictionary in tr.frame_at(meet + 2.0).vehicles:
		if String(o.id) == START:
			lane = int(o.lane)
	ok(lane == 1, "the plan has the knocked van in lane 1 after it (lane %d)" % lane)
	var plan2 := LevelPlan.make(FIXTURE.make("ball"))
	ok(str(_log(plan2.live_trace(), "knock")) == str(knocks), "a replanned level knocks the same")

func _routes() -> void:
	for v: String in ["drop", "girder", "ball"]:
		var plan := LevelPlan.make(FIXTURE.make(v))
		var tr := plan.live_trace()
		var idle := LevelRoutes.search(tr, START, 0.0, LevelRoutes.idle(0))
		ok(not bool(idle.finished) and (String(idle.end).contains("crushed") or String(idle.end).contains("wrecking ball")), "'%s': a rider who stays dies: %s" % [v, idle.end])
		for r: Dictionary in [LevelRoutes.safe(), LevelRoutes.fast(3)]:
			var res := LevelRoutes.search(tr, START, 0.0, r)
			ok(bool(res.finished), "'%s': %s finishes (by the L3 van): %s" % [v, r.name, res.end])

func _findings() -> void:
	for v: String in ["drop", "ball"]:
		for diff: String in LevelCatalog.DIFFICULTIES:
			var plan := LevelPlan.make(FIXTURE.make(v), diff)
			var found := LevelAbove.warnings(plan)
			ok(not found.is_empty() and found.all(func(f: Dictionary) -> bool: return bool(f.ok)), "'%s' %s: the warnings pass: %s" % [v, diff, _texts(found)])
			ok(float(plan.hazards[0].warn) >= 1.0, "'%s' %s: at least 1 s of warning (%.2f s)" % [v, diff, float(plan.hazards[0].warn)])
	ok(float(LevelPlan.make(FIXTURE.make("ball"), "easy").hazards[0].warn) > float(LevelPlan.make(FIXTURE.make("ball")).hazards[0].warn), "Easy warns longer")
	ok(float(LevelPlan.make(FIXTURE.make("ball"), "brutal").hazards[0].period) < float(LevelPlan.make(FIXTURE.make("ball")).hazards[0].period), "Brutal swings more often")
	var d: Dictionary = FIXTURE.make("drop").data.duplicate(true)
	(d.hazards as Array)[0].warn = 0.6
	has_text(_texts(LevelAbove.warnings(LevelPlan.make(LevelDef.from_data(d)))), "only 0.6 s of warning", "a 0.6 s drop warning fails")
	var d2: Dictionary = FIXTURE.make("ball").data.duplicate(true)
	(d2.hazards as Array)[0].params.side = "left"         # swinging the other way it knocks the start van into the L3 van's lane
	var left := LevelPlan.make(LevelDef.from_data(d2))
	var bad := LevelAbove.findings(left, [["the live plan", left.live_trace()]])
	ok(_texts(bad).any(func(t: String) -> bool: return t.contains("taken") or t.contains("where")) and bad.any(func(f: Dictionary) -> bool: return not bool(f.ok)),
		"a knock into a taken lane fails: %s" % [_texts(bad)])
	for v: String in ["drop", "ball"]:
		var rule5: Dictionary = (LevelValidator.validate(FIXTURE.make(v), ["standard"]).difficulties.standard.rules as Array)[5]
		has_text(_texts(rule5.findings), "Hazards from above", "'%s': rule 5 says what the hazard did to the traffic" % v)

func _map() -> void:
	for v: Array in [["drop", "above-d1"], ["girder", "above-d1"], ["ball", "above-w1"]]:
		var svg := LevelMap.draw(FIXTURE.make(String(v[0]))).to_svg()
		ok(svg.contains(String(v[1])), "'%s': the map marks it (group %s)" % v)

func _texts(list: Array) -> Array:
	var out: Array = []
	for f: Dictionary in list:
		out.append(String(f.text))
	return out
