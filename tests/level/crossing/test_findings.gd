## what the validator says about a crossing
## (LevelCrossing.findings, from the validator's traffic rule): cross traffic
## that meets another vehicle, a rider carried off too soon to leave, and a
## summary per crossing. Plan only, at the shipped movement preset.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/crossing/fixtures/cross_step.gd"

func _initialize() -> void:
	_clean()
	_validator()
	_overlaps()
	_forced_move()
	done()

func _def(extra := Callable(), edit := Callable()) -> LevelDef:
	var b := LevelBuilder.new()
	b.source = FIXTURE
	(load(FIXTURE).new() as Object).call("define", b)
	if extra.is_valid():
		extra.call(b)
	var def := b.build()
	if edit.is_valid():
		var d := def.data.duplicate(true)
		edit.call(d)
		def = LevelDef.from_data(d)
	return def

func _findings(def: LevelDef) -> Array:
	var plan := LevelPlan.make(def, "standard")
	var traces: Array = [["the live plan", plan.live_trace()]]
	for i in plan.checkpoints:
		if i > 0:
			traces.append(["the restart at '%s'" % plan.sections[i].id, plan.restart_trace(i)])
	return LevelCrossing.findings(plan, traces)

func _failed(list: Array) -> Array:
	return list.filter(func(f: Dictionary) -> bool: return not bool(f.ok))

func _with(list: Array, part: String) -> Dictionary:
	for f: Dictionary in list:
		if String(f.text).contains(part):
			return f
	return {}

func _clean() -> void:
	var list := _findings(_def())
	for f: Dictionary in list:
		print("  ", "ok   " if bool(f.ok) else "FAIL ", f.text)
	ok(_failed(list).is_empty(), "the fixture's crossing passes every crossing finding")
	ok(not _with(list, "Cross traffic meets nothing").is_empty(), "it says the cross traffic meets nothing")
	var fm := _with(list, "Cross traffic 'x1_a' (crossing x1): a rider who lands")
	ok(bool(fm.get("ok", false)), "it judges the rider's forced move on x1_a: %s" % fm.get("text", "none"))
	ok(not _with(list, "Crossing x1 at 500 m: 2 lanes").is_empty(), "and sums the crossing up")
	for f: Dictionary in list:
		ok(f.has("ok") and f.has("text") and f.has("at") and f.has("t") and f.has("ids"), "a finding has the validator's shape: %s" % [f.keys()])
		break

func _validator() -> void:
	var report := LevelValidator.validate(_def(), ["standard"])
	var traffic := {}
	for r: Dictionary in report.difficulties.standard.rules:
		if String(r.id) == String(LevelValidator.RULES[5].id):
			traffic = r
	ok(not traffic.is_empty() and not _with(traffic.findings, "Crossing x1 at").is_empty(),
		"the validator's traffic rule carries the crossing's findings: %s" % [traffic.get("findings", []).map(func(f: Dictionary) -> String: return f.text)])
	ok(bool(traffic.get("ok", false)), "and passes on the fixture")
	ok(not (report.review as Array).is_empty(), "the review notes are worked out for a level with a crossing")

func _overlaps() -> void:
	# A van parked across cross lane 2's path on the main road.
	var blocked := _def(func(b: LevelBuilder) -> void:
		b.flow("blocker").lane(2).kinds(["van"]).speed(10).front(403).count(1).parked())
	var list := _findings(blocked)
	var f := _with(list, "and blocker#0 are in one place")
	ok(not f.is_empty() and not bool(f.ok) and String(f.text).contains("x1_a#0") and String(f.text).contains("Fix:"),
		"a vehicle standing in the crossing's way fails, naming both, the time and a fix: %s" % f.get("text", _failed(list)))
	ok((f.get("ids", []) as Array).has("blocker#0") and f.get("t", null) != null, "with the ids and the time")
	# Two cross streams in one cross lane, from both sides, at the same moment.
	var head_on := _def(Callable(), func(d: Dictionary) -> void:
		var other: Dictionary = (d.road.crossings[0].flows[0] as Dictionary).duplicate(true)
		other.id = "x1_b"
		other.from = "right"
		d.road.crossings[0].flows.append(other))
	var g := _with(_findings(head_on), "(crossing x1) and x1_b#")
	ok(not g.is_empty() and not bool(g.ok) and String(g.text).contains("x1_a#"), "two cross vehicles in one place fail too: %s" % g.get("text", "none"))

func _forced_move() -> void:
	var quick := _def(Callable(), func(d: Dictionary) -> void:
		d.road.crossings[0].ride_out = 8.0
		d.road.crossings[0].flows[0].speed = 34.0)
	var list := _findings(quick)
	var f := _with(list, "Cross traffic 'x1_a' (crossing x1)")
	print("  ", f.get("text", "none"))
	ok(not f.is_empty() and not bool(f.ok) and String(f.text).contains("forced move, which needs 1 s") and String(f.text).contains("ride_out"),
		"cross vans at 34 m/s with 8 m of road past the main road leave a rider too little time: %s" % f.get("text", "none"))
