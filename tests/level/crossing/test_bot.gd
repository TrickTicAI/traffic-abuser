## the level bot rides a cross van over a crossing, then a
## flatbed that slides wide at a tight bend, in the real dressed game at the
## movement preset the game ships with (fixtures/cross_and_bend.gd).
##
## The plan first: the fixture is sound data; the level validator passes
## every hard rule on Easy, Standard and Brutal; the crossing's findings
## pass; the safe line steps on a cross van and on the slider; from a cross
## van's roof the step-off to the slider is open at least STEP_OFF_OPEN s
## (LevelCrossing.transfer at the safe line's speed and margins); and with
## the cross traffic taken away neither the idle runner nor the Flow 1 fast
## runner gets over (no straight or double jump skips the crossing). A Flow 4
## runner does: a running double jump of 17.3 m from the held van's roof to
## the slider's deck. That is a known limit of this fixture, not asserted:
## every metre added to that gap is a metre on the get-on or the step-off,
## and the bot makes those with about half a metre to spare.
##
## Then Standard on three seeds from the start (bot_runs.gd judges each run).
## Standard from each checkpoint, Easy and Brutal: test_bot_restarts.gd.
extends "res://tests/level/crossing/bot_runs.gd"

const SEEDS := [1, 2, 3]
const STEP_OFF_OPEN := 0.8

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT and Tuning.active().preset != "first", "played at the shipped preset (%s)" % Tuning.active().preset)
	_plan()
	for s: int in SEEDS:
		judge(await play("standard", s), "standard seed %d" % s)
	done()

func _plan() -> void:
	var def := LevelBuilder.from_script(FIXTURE)
	ok(def.check().is_empty(), "the fixture passes LevelDef.check(): %s" % [def.check()])
	var rep := LevelValidator.validate(def)
	for diff: String in ["easy", "standard", "brutal"]:
		var failed: Array = []
		var rules: Array = (rep.difficulties as Dictionary).get(diff, {}).get("rules", [])
		for r: Dictionary in rules:
			if bool(r.hard) and not bool(r.ok):
				var why: Array = []
				for f: Dictionary in r.findings:
					if not bool(f.ok):
						why.append(String(f.text).substr(0, 200))
				failed.append("%s %s: %s" % [r.number, r.title, why])
		ok(rules.size() == LevelValidator.RULES.size() and failed.is_empty(), "%s: the validator passes every hard rule: %s" % [diff, failed])
	for diff: String in ["standard", "easy", "brutal"]:
		var plan := LevelPlan.make(def, diff)
		var trace := plan.live_trace()
		var bad: Array = []
		for f: Dictionary in LevelCrossing.findings(plan, [["the live plan", trace]]):
			if not bool(f.ok):
				bad.append(f.text)
		ok(bad.is_empty(), "%s: the crossing's own findings pass: %s" % [diff, bad])
		var res := LevelRoutes.search(trace, LevelRoutes.start_vehicle(plan, 0), 0.0, LevelRoutes.safe())
		var cross := false
		var slider := false
		for tr: Dictionary in res.transfers:
			cross = cross or String(tr.to).begins_with(CROSS)
			slider = slider or String(tr.to) == SLIDER
		ok(bool(res.finished) and cross and slider, "%s: the safe line steps on a cross van and on the slider: %s" % [diff, res.transfers])
		var open := _step_off_open(trace)
		ok(float(open.best) >= STEP_OFF_OPEN, "%s: from a cross roof the step-off to the slider is open %.1f s (at least %.1f; %s)" % [diff, float(open.best), STEP_OFF_OPEN, open.van])
		var d := def.data.duplicate(true)
		d.road.crossings = []
		var bare := LevelPlan.make(LevelDef.from_data(d), diff)
		for runner: Dictionary in [LevelRoutes.idle(1), LevelRoutes.fast(1)]:
			var none := LevelRoutes.search(bare.live_trace(), LevelRoutes.start_vehicle(bare, 0), 0.0, runner)
			ok(not bool(none.finished), "%s: without the cross traffic the %s does not get over: %s" % [diff, runner.name, none.end])

## The longest stretch of plan frames in which some cross van's roof has the
## slider in reach (the safe line's speed, double jump, margin and edge).
func _step_off_open(trace: LevelTrace) -> Dictionary:
	var safe := LevelRoutes.safe()
	var dt := float(trace.frames[1].t) - float(trace.frames[0].t)
	var from := {}
	var out := {"best": 0.0, "van": "none"}
	for f: Dictionary in trace.frames:
		var b: Dictionary = f.by_id.get(SLIDER, {})
		for id: String in f.by_id:
			if not id.begins_with(CROSS):
				continue
			var x := {} if b.is_empty() else LevelCrossing.transfer(f.by_id[id], b, float(safe.speed), bool(safe.double), float(safe.margin), float(safe.edge))
			if not x.is_empty() and bool(x.ok):
				if not from.has(id):
					from[id] = float(f.t)
				var span := float(f.t) - float(from[id]) + dt
				if span > float(out.best):
					out = {"best": span, "van": "%s from %.1f s" % [id, float(from[id])]}
			else:
				from.erase(id)
	return out
