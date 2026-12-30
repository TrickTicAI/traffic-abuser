## leave after the hold, the plan side (LevelHold) on the hold
## fixture (fixtures/hold_road.gd): the catalog's numbers, the word and its
## data check, the route search's per-roof standing budget on every
## difficulty (a runner who stands still is lost when the hold and the signal
## are over; a level without the rule is untouched; a route that hops forward
## finishes and never stands on one roof longer than the budget), the
## family's roof_until key, and the validator's leave-safety findings.
## Played at the shipped movement preset; nothing here runs the game.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hold/fixtures/hold_road.gd")
const START := "start.start#0"

func _initialize() -> void:
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_numbers()
	_word()
	_routes()
	_family()
	_findings()
	done()

func _numbers() -> void:
	ok(LevelCatalog.HOLD_TIME == {"easy": 6.0, "standard": 4.5, "brutal": 3.0, "extreme": 2.6}, "LevelCatalog.HOLD_TIME is easy 6, standard 4.5, brutal 3, extreme 2.6: %s" % [LevelCatalog.HOLD_TIME])
	ok(is_equal_approx(LevelCatalog.LEAVE_SIGNAL, 1.5), "LevelCatalog.LEAVE_SIGNAL is 1.5 s")
	ok(LevelCatalog.BEHAVIOURS.has(LevelHold.TYPE), "the catalog lists the behaviour 'leaves'")

func _word() -> void:
	var def: LevelDef = FIXTURE.make()
	ok(def.check().is_empty() and (LevelBuilder.problems(def) as Array).is_empty(), "the fixture is sound data: %s" % [LevelBuilder.problems(def)])
	ok((def.data.get("rules", []) as Array).has(LevelHold.RULE), "b.rules(\"build3\") is stored in the data's rules tags: %s" % [def.data.get("rules")])
	ok(LevelHold.active(def) and not LevelHold.active(FIXTURE.make("nohold")), "the hold is on only for a level with the rule")
	var convoy := def.find("flows", "convoy")
	var b: Dictionary = (convoy.behaviours as Array)[0]
	ok(String(b.type) == "leaves" and String(b.mode) == "swerve_off" and String(b.side) == "left", "the word is data: %s" % [b])
	var plan := LevelPlan.make(def)
	ok(String(LevelHold.leave_of(plan, "convoy", 3).side) == "left" and String(LevelHold.leave_of(plan, START.get_slice("#", 0), 0).mode) == "swerve_off",
		"a flow's leave, and the default without the word")
	var exit_def: LevelDef = FIXTURE.make("exit")
	ok(exit_def.check().is_empty(), "mode exit with a road exit is sound: %s" % [exit_def.check()])
	var d := exit_def.data.duplicate(true)
	for f: Dictionary in d.flows:
		for bb: Dictionary in f.behaviours:
			if String(bb.type) == "leaves":
				bb.exit = "nowhere"
	has_text(LevelDef.from_data(d).check(), "which the road does not have", "an exit the road does not have is a problem")
	var d2 := def.data.duplicate(true)
	(d2.flows as Array)[1].behaviours[0].mode = "vanish"
	has_text(LevelDef.from_data(d2).check(), "mode 'vanish' is not one of", "an unknown mode is a problem")
	var d3 := def.data.duplicate(true)
	(d3.flows as Array)[1].behaviours[0].side = "up"
	has_text(LevelDef.from_data(d3).check(), "side 'up' is out, left or right", "an unknown side is a problem")

## The budget: HOLD + SIGNAL on one roof per route.
func _routes() -> void:
	var def: LevelDef = FIXTURE.make()
	for diff: String in LevelCatalog.DIFFICULTIES:
		var plan := LevelPlan.make(def, diff)
		var budget := float(LevelCatalog.HOLD_TIME[diff]) + LevelCatalog.LEAVE_SIGNAL
		near(LevelHold.budget(plan), budget, 0.001, "%s: the budget is the hold and the signal" % diff)
		var trace := plan.live_trace()
		var idle := LevelRoutes.search(trace, START, 0.0, LevelRoutes.idle(0))
		var left_at := String(idle.end).get_slice(" left at ", 1).get_slice(" s", 0).to_float()
		ok(not bool(idle.finished) and String(idle.end).contains("left at") and absf(left_at - budget) <= 0.15,
			"%s: a runner who stands still is lost when the start van leaves, %s s in: %s" % [diff, LevelDef.tidy(str(budget)), idle.end])
		var res := LevelRoutes.search(trace, START, 0.0, LevelRoutes.safe())
		ok(bool(res.finished), "%s: the safe line finishes by hopping forward: %s" % [diff, res.end if not bool(res.finished) else "%d transfers" % (res.transfers as Array).size()])
		var worst := _longest_stand(res, START, plan)
		ok(float(worst[0]) <= budget + 0.11, "%s: no roof of the route carries the runner longer than %s s (longest %s s on %s)" % [diff, LevelDef.tidy(str(budget)), snappedf(float(worst[0]), 0.1), worst[1]])
	var bare := LevelPlan.make(FIXTURE.make("nohold"))
	var ride := LevelRoutes.search(bare.live_trace(), START, 0.0, LevelRoutes.idle(0))
	ok(bool(ride.finished) and is_inf(LevelHold.budget(bare)), "without the rule nothing changes: the start van carries a still runner over the finish (%s)" % ride.end)
	# A roof whose hold this route used up has left for the rest of the route.
	var plan := LevelPlan.make(def)
	var st := {"used": {"convoy#4": 4.6}}
	var w := {"air": 0.6}
	var frame := {"t": 3.0}
	ok(LevelHold.landing_refused(plan, st, {"id": "convoy#4", "kind": "van", "wreck": false, "off": false}, frame, w)
		and not LevelHold.landing_refused(plan, st, {"id": "convoy#5", "kind": "van", "wreck": false, "off": false}, frame, w),
		"a landing on a roof whose hold the route used up is refused; on a fresh one it is not")
	var to := {}
	LevelHold.carry({"used": {"convoy#2": 1.0}, "stood": 2.5}, "convoy#3", to, "convoy#2")
	ok(is_equal_approx(float(to.used["convoy#3"]), 2.5) and is_equal_approx(float(to.stood), 1.0), "a transfer carries the route's roof times: %s" % [to])
	var parked := {"id": "p#0", "kind": "van", "wreck": false, "off": false, "parked": true}
	ok(not LevelHold.holdable(parked) and not LevelHold.holdable({"fixture": true}) and not LevelHold.holdable({"wreck": true})
		and LevelHold.holdable({"id": "a", "wreck": false, "off": false}), "parked vehicles, fixtures and wrecks do not count roof time")

## The longest the route stands on one roof: [seconds, id].
func _longest_stand(res: Dictionary, start: String, plan: LevelPlan) -> Array:
	var on := start
	var since := 0.0
	var per := {}
	for tr: Dictionary in res.transfers:
		per[on] = float(per.get(on, 0.0)) + float(tr.t) - since
		on = String(tr.to)
		since = float(tr.t) + float(tr.air)
	per[on] = float(per.get(on, 0.0)) + float(res.finish_t) - since
	var worst := [0.0, ""]
	for id: String in per:
		if float(per[id]) > float(worst[0]):
			worst = [float(per[id]), id]
	return worst

## roof_until: any behaviour may say a roof is gone from a plan time.
func _family() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var st := {}
	var v := {"id": "x#0", "kind": "van", "wreck": false, "off": false, "roof_until": 5.0}
	ok(not LevelHold.ride(plan, st, "x#0", v, {"t": 4.9}, 0.1) and LevelHold.ride(plan, {}, "x#0", v, {"t": 5.0}, 0.1),
		"a rider is lost when the roof's roof_until comes")
	ok(LevelHold.landing_refused(plan, {}, v, {"t": 4.5}, {"air": 0.6}) and not LevelHold.landing_refused(plan, {}, v, {"t": 4.0}, {"air": 0.6}),
		"a landing at or after roof_until is refused, one before it is not")
	var car := {"doom_in": INF}
	var run := _fake_run(plan, 10.0)
	LevelHold.bot_read(car, {"roof_until": 12.0}, run)
	run.free()
	ok(absf(float(car.doom_in) - 2.0) < 0.001, "the bot reads roof_until as its doom: %s" % [car])

func _fake_run(plan: LevelPlan, clock: float) -> LevelRun:
	var run := LevelRun.new()
	run.plan = plan
	run.sim = LevelSim.new(plan)
	run.sim.time = clock
	run.set_meta("fake", true)
	return run

func _findings() -> void:
	for variant: String in ["", "brake", "tip", "exit", "road_end"]:
		var plan := LevelPlan.make(FIXTURE.make(variant))
		var bad: Array = []
		var good := 0
		for f: Dictionary in LevelHold.findings(plan, [["the live plan", plan.live_trace()]]):
			if bool(f.ok):
				good += 1
			else:
				bad.append(f.text)
		ok(bad.is_empty() and good == 1, "'%s': every leave is safe wherever it fires: %s" % [variant, bad])
	var cross := LevelPlan.make(FIXTURE.make("cross"))
	var found: Array = []
	for f: Dictionary in LevelHold.findings(cross, [["the live plan", cross.live_trace()]]):
		if not bool(f.ok):
			found.append(f.text)
	has_text(found, "would swerve off to the right", "a convoy told to swerve right across a lane with a van in it is refused")
	ok(LevelHold.findings(LevelPlan.make(FIXTURE.make("nohold")), []).is_empty(), "a level without the rule has no hold findings")
	var report := LevelValidator.validate(FIXTURE.make(), ["standard"])
	var all := JSON.stringify(report)
	ok(all.contains("Nothing lasts"), "the validator reports the hold (rule 5's traffic findings)")
