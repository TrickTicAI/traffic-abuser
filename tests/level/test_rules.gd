## The maintainer's rules after build 2 (LevelRules): each rule passes and fails on
## a small fixture, a build3 level fails hard and any other level only warns,
## the old levels' build-2 counts are in the table, and the report tool's exit
## codes are right.
extends "res://tests/level/check.gd"

const Base := preload("res://tests/level/fixtures/rules_base.gd")

func _init() -> void:
	LevelRules.build2_extra = {
		"fixture-rules-chain": {"easy": 120, "standard": 120, "brutal": 120},
		"fixture-rules-convoy": {"easy": 120, "standard": 120, "brutal": 120},
	}
	_word()
	_table()
	_clusters()
	_shapes_and_signals()
	_stand()
	_timeline()
	_length()
	var chain := _chain()
	_convoy()
	_window(chain)
	_command()
	done()

func _def(opts: Dictionary) -> LevelDef:
	var b := LevelBuilder.new()
	Base.define_level(b, opts)
	var def := b.build()
	ok(LevelBuilder.problems(def).is_empty(), "fixture %s builds without problems: %s" % [opts.get("id", ""), LevelBuilder.problems(def)])
	return def

func _rule(report: Dictionary, diff: String, id: String) -> Dictionary:
	for r: Dictionary in report.difficulties[diff].rules:
		if r.id == id:
			return r
	return {}

func _texts(r: Dictionary) -> Array:
	return (r.get("findings", []) as Array).map(func(f: Dictionary) -> String: return ("ok " if bool(f.ok) else "FAIL ") + String(f.text))

# ---- the word and the data ----------------------------------------------------------------

func _word() -> void:
	var def := _def({"id": "fixture-rules-word", "build3": true})
	ok(def.data.rules == ["build3"] and LevelRules.hard(def), "b.rules(\"build3\") stores the list the hold reads, and makes the rules hard")
	ok(not LevelRules.hard(_def({"id": "fixture-rules-soft"})), "a level that names no rule set is not held to them")
	var b := LevelBuilder.new()
	Base.define_level(b, {"id": "fixture-rules-bad"})
	b.rules("build4")
	has_text(LevelBuilder.problems(b.build()), "rules(\"build4\"): the rule sets are build3", "an unknown rule set is a problem at the script line")
	var data := def.data.duplicate(true)
	data.rules = ["nope"]
	has_text(LevelDef.from_data(data).check(), "rules 'nope' is not a rule set", "and in LevelDef data")
	ok(LevelValidator.RULES.any(func(r: Dictionary) -> bool: return r.id == LevelRules.ID), "the validator lists the rule")

func _table() -> void:
	for id: String in ["w1-01-clock-in", "w1-02-fast-lane", "w1-03-spill", "w1-04-double-decker", "w1-05-toll", "w1-06-contraflow", "w1-07-tanker-run", "w1-08-last-exit"]:
		for diff: String in LevelCatalog.DIFFICULTIES:
			ok(LevelRules.build2(id, diff) > 0, "build 2's count for %s on %s is in the table (%d)" % [id, diff, LevelRules.build2(id, diff)])
	ok(LevelRules.build2("w9-01-new", "standard") == -1, "a level that was not in build 2 has no count")

# ---- R1 ---------------------------------------------------------------------------------

func _van(id: String, flow: String, s: float, lane: int, plan: LevelPlan) -> Dictionary:
	return {"id": id, "flow": flow, "k": 0, "kind": "van", "s": s, "side": plan.lane_offset(float(lane)), "lane": lane, "v": 20.0, "wreck": false, "off": false}

func _clusters() -> void:
	var plan := LevelPlan.make(_def({"id": "fixture-rules-c"}), "standard")
	var row := [_van("a", "x", 0.0, 2, plan), _van("b", "x", 9.0, 2, plan), _van("c", "x", 18.0, 3, plan), _van("d", "x", 40.0, 2, plan)]
	var groups := LevelRules.clusters(plan, row)
	ok(groups.size() == 2 and (groups[0] as Array).size() == 3, "vans 2 m apart (and in the next lane) are one cluster, one 15 m on is another: %s" % [groups.map(func(g: Array) -> int: return g.size())])
	plan.flows.append({"id": "k_1", "cluster": "k"})
	plan.flows.append({"id": "k_2", "cluster": "k"})
	var keyed := LevelRules.clusters(plan, [_van("p", "k_1", 0.0, 1, plan), _van("q", "k_2", 60.0, 3, plan)])
	ok(keyed.size() == 1, "the cluster word's key joins its vehicles whatever the gap")
	# The cluster word: its vehicles are one cluster however far apart it writes them.
	var b := LevelBuilder.new()
	b.level("fixture-rules-word-cluster", "Cluster word")
	b.road().lanes(3).straight(800)
	b.stars(20.0, 30.0, 45.0).finish(700)
	b.section("a").at(50)
	b.start_vehicle("van", 2, 20.0)
	b.cluster("k1").at(200).speed(20).add("van", 1).add("van", 3, 20)
	b.cluster("k2").at(300).speed(20).add("van", 2).add("van", 2, 9)
	var cdef := b.build()
	ok(LevelBuilder.problems(cdef).is_empty(), "the cluster fixture builds: %s" % [LevelBuilder.problems(cdef)])
	var cplan := LevelPlan.make(cdef, "standard")
	var first: Array = (cplan.live_trace().frames[0].vehicles as Array).filter(func(v: Dictionary) -> bool: return String(v.flow).begins_with("k"))
	var sizes := LevelRules.clusters(cplan, first).map(func(g: Array) -> int: return g.size())
	ok(sizes == [2, 2], "cluster k1 (13 m of open road and two lanes between its vans) and k2 are two clusters of two: %s" % [sizes])
	var wall: Array = []
	for l in [1, 2, 3]:
		for i in 4:
			wall.append(_van("w%d_%d" % [l, i], "x", 9.0 * i, l, plan))
	var full := LevelRules._three_full(plan, wall)
	ok(not full.is_empty() and full.lanes == "1-3", "three lanes of vans 2 m apart over 34 m are three lanes full: %s" % [full])
	ok(LevelRules._three_full(plan, [wall[0], wall[4], wall[8]]).is_empty(), "three vans abreast are not")

# ---- R3, R4 ---------------------------------------------------------------------------------

func _shapes_and_signals() -> void:
	var straight := LevelRules.shapes(_def({"id": "fixture-rules-s1"}))
	ok(straight.is_empty(), "one straight road has no shapes: %s" % [straight])
	var shaped := LevelRules.shapes(_def({"id": "fixture-rules-s2", "shaped": true}))
	ok(shaped.keys().size() == 3 and shaped.has("arc") and shaped.has("split") and shaped.has("merge"), "a 120 m bend, an exit and an entry are three shapes: %s" % [shaped])
	var plan := LevelPlan.make(_def({"id": "fixture-rules-m", "shaped": true, "moves": ["weave", "short_exit"]}), "standard")
	var sig := LevelRules.signals(plan)
	var late := sig.filter(func(s: Dictionary) -> bool: return not bool(s.ok))
	ok(late.size() == 2, "a weave (no signal) and an exit with 10 m of indicators (0.5 s) are signalled too late: %s" % [sig])
	ok(LevelRules.signals(LevelPlan.make(_def({"id": "fixture-rules-n"}), "standard")).is_empty(), "a level with no sideways moves has none to signal")
	var data := plan.def.data.duplicate(true)
	data.flows[0].behaviours = [{"type": "slide_wide", "at": 300.0, "warn": 0.5, "dir": 0}, {"type": "lane_change", "at": 200.0, "to_lane": 3},
		{"type": "cut_in", "at": 250.0, "to_lane": 1, "warn": 1.2}]
	var words := LevelRules.signals(LevelPlan.make(LevelDef.from_data(data), "standard")).filter(func(s: Dictionary) -> bool: return String(s.id) == String(data.flows[0].id))
	ok(words.size() == 3 and not bool(words[0].ok) and not bool(words[1].ok) and bool(words[2].ok),
		"each word's own warn is read (slide 0.5 s late, cut_in 1.2 s in time) and a word with no warn has no signal: %s" % [words])

# ---- R2 ---------------------------------------------------------------------------------

func _stand() -> void:
	var b := LevelBuilder.new()
	b.level("fixture-rules-stand", "Stand").rules("build3")
	b.road().lanes(3).straight(1500)
	b.stars(40.0, 60.0, 90.0).finish(1400)
	b.section("a").at(50)
	b.start_vehicle("van", 2, 15.0)
	b.flow("park").lane(1).kinds(["van"]).speed(15.0).gap(5.0).front(120).count(1).parked()
	b.flow("doomed").lane(3).kinds(["van"]).speed(15.0).gap(5.0).front(90).count(1).wreck_at(120, 1.5)
	var def := b.build()
	ok(LevelBuilder.problems(def).is_empty(), "the standing fixture builds: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var tr := plan.live_trace()
	var limit := float(LevelCatalog.HOLD_TIME.standard) + LevelCatalog.LEAVE_SIGNAL
	var safe := LevelRoutes.safe()
	var moving := LevelRules.stand(plan, tr, "a.start#0", 0.0, safe, limit)
	near(float(moving.stand), limit, 0.001, "in a build3 level a moving roof is stood on for the hold and its signal, then it leaves (%s)" % moving.ends)
	var parked := LevelRules.stand(plan, tr, "park#0", 0.0, safe, limit)
	ok(float(parked.stand) > limit and String(parked.ends).contains("parked"), "a parked roof is not ended by the hold: %s s, %s" % [_n(parked.stand), parked.ends])
	var doomed := LevelRules.stand(plan, tr, "doomed#0", 0.0, safe, limit)
	ok(float(doomed.stand) < limit and String(doomed.ends).contains("wreck"), "a roof that is wrecked ends the standing: %s s, %s" % [_n(doomed.stand), doomed.ends])
	var data := def.data.duplicate(true)
	data.erase("rules")
	var soft := LevelPlan.make(LevelDef.from_data(data), "standard")
	var still := LevelRules.stand(soft, soft.live_trace(), "a.start#0", 0.0, safe, limit)
	ok(float(still.stand) > limit, "without build3 there is no hold: a moving roof is stood on longer (%s s, %s)" % [_n(still.stand), still.ends])

# ---- R5 timeline and signature --------------------------------------------------------------

func _timeline() -> void:
	var plan := LevelPlan.make(_def({"id": "fixture-rules-t"}), "standard")
	var ms := [{"t": 5.0, "s": 100.0, "hard": true, "why": "a 0.4 s window", "from": "a", "to": "b"}, {"t": 5.5, "s": 110.0, "hard": true, "why": "x", "from": "b", "to": "c"},
		{"t": 18.0, "s": 300.0, "hard": true, "why": "needs the double jump", "from": "c", "to": "d"}, {"t": 25.0, "s": 400.0, "hard": false, "why": "", "from": "d", "to": "e"},
		{"t": 40.0, "s": 700.0, "hard": true, "why": "a small landing", "from": "e", "to": "f"}]
	var tl := LevelRules._timeline(plan, ms, 50.0)
	ok(int(tl.count) == 3, "hard transfers under 1 s apart are one moment (%d)" % int(tl.count))
	ok(not (tl.worst as Dictionary).is_empty() and is_equal_approx(float(tl.worst.gap), 22.0) and String(tl.worst.where).contains("18 s"),
		"the longest stretch without one is named: %s" % [tl.worst])
	var late := LevelRules._timeline(plan, [{"t": 16.0, "s": 100.0, "hard": true, "why": "x", "from": "a", "to": "b"}], 20.0)
	ok(not (late.worst as Dictionary).is_empty() and String(late.worst.where).contains("the start"), "the first hard moment must come within 15 s of the start")
	var tail := LevelRules._timeline(plan, [{"t": 5.0, "s": 100.0, "hard": true, "why": "x", "from": "a", "to": "b"}], 30.0)
	ok(String(tail.worst.get("where", "")).contains("the finish"), "and the finish within 15 s of the last")
	var none := LevelRules._signature(plan.def, ms)
	ok(not bool(none.ok) and String(none.text).contains("no b.moment"), "a level without a signature moment fails it")
	var def := _def({"id": "fixture-rules-sig", "signature": 310.0})
	ok(bool(LevelRules._signature(def, ms).ok), "a signature moment within 30 m of a hard transfer is the signature leap")
	ok(not bool(LevelRules._signature(_def({"id": "fixture-rules-sig2", "signature": 400.0}), ms).ok), "one at a transfer that is not hard is not")

# ---- R7: length, checkpoints, a change of road --------------------------------------------

func _length() -> void:
	var def := _def({"id": "fixture-rules-len"})
	def.data.sections.append({"id": "cp", "at": 400.0, "time": -1.0, "easy_only": false})
	def.data.sections.append({"id": "easy", "at": 600.0, "time": -1.0, "easy_only": true})
	var ms := []
	for k in 6:
		ms.append({"t": 4.0 + 9.0 * k, "s": 100.0 + 160.0 * k, "hard": true, "why": "x", "from": "v%d" % k, "to": "v%d" % (k + 1),
			"road_from": "main", "road_to": "main", "s_from": 100.0 + 160.0 * k, "s_to": 110.0 + 160.0 * k})
	ms[3].road_to = "up:deck"
	var L := LevelRules._length(def, ms, 46.0, 12)
	ok(is_equal_approx(float(L.need), LevelRules.LENGTH_MIN) and int(L.hard) == 6 and (L.restarts as Array).size() == 1, "a 46 s line with six hard moments and one checkpoint (the easy-only one not counted): %s" % [L])
	ok(bool(L.restarts[0].after_hard) and is_equal_approx(float(L.restarts[0].t), 22.0), "the checkpoint at 400 m is passed at 22 s, after a hard moment")
	ok((L.worst as Dictionary).is_empty(), "no stretch between restarts is over %s s" % _n(LevelRules.RESTART_MAX))
	ok(String(L.change.get("what", "")).contains("upper road 'deck'"), "the change of road is the leap onto the upper road: %s" % [L.change])
	var f := LevelRules._length_findings(L)
	ok(f.all(func(x: Dictionary) -> bool: return bool(x.ok)), "and it meets R7: %s" % [f.map(func(x: Dictionary) -> String: return String(x.text))])
	var crowded := LevelRules._length_findings(LevelRules._length(def, ms, 46.0, 30))
	ok(crowded.any(func(x: Dictionary) -> bool: return not bool(x.ok) and String(x.text).begins_with("R7 vehicles: 30 met")), "30 vehicles in 46 s are over one per 3 s")
	var flat := ms.duplicate(true)
	flat[3].road_to = "main"
	def.data.road.gaps = [{"id": "cut", "from": 590.0, "to": 600.0}]
	flat[3].s_from = 585.0
	flat[3].s_to = 606.0
	ok(String(LevelRules._length(def, flat, 50.0, 12).change.get("what", "")).contains("over the road end 'cut'"), "a leap over a road gap changes road")
	def.data.road.gaps = []
	ok((LevelRules._length(def, flat, 50.0, 12).change as Dictionary).is_empty(), "transfers on the main road with no gap do not")
	def.data.sections = [def.data.sections[0], {"id": "late", "at": 950.0, "time": -1.0, "easy_only": false}]
	var gapped := LevelRules._length(def, ms, 50.0, 12)
	ok(not (gapped.worst as Dictionary).is_empty() and String(gapped.worst.where).contains("from the start to checkpoint 'late'"), "a checkpoint late in the level leaves a long stretch from the start: %s" % [gapped.worst])
	var b := LevelBuilder.new()
	Base.define_level(b, {"id": "fixture-rules-first"})
	b.world(1, 1)
	var first := LevelRules._length(b.build(), ms, 34.0, 10)
	ok(bool(first.first) and is_equal_approx(float(first.need), LevelRules.FIRST_LEVEL_MIN), "the world's first level needs %s s, not %s" % [_n(LevelRules.FIRST_LEVEL_MIN), _n(LevelRules.LENGTH_MIN)])

# ---- whole levels ------------------------------------------------------------------------------

## The chain: a build3 level built to meet every rule.
func _chain() -> LevelDef:
	var probe := _def({"id": "fixture-rules-chain", "build3": true, "shaped": true})
	var fx := LevelRules.facts(LevelValidator.Run.new(LevelPlan.make(probe, "standard")))
	ok(bool(fx.line.finished), "the chain's required line finishes: %s" % fx.line.end)
	var hard: Array = (fx.line.transfers as Array).filter(func(m: Dictionary) -> bool: return bool(m.hard))
	ok(hard.size() >= 4, "its leaps between pairs need the double jump, so they are hard (%d)" % hard.size())
	ok((fx.leaps as Array).size() >= 4, "and they are leaps across open road between clusters (%d)" % (fx.leaps as Array).size())
	ok(int(fx.clusters.largest) == 2 and (fx.clusters.big as Dictionary).is_empty() and (fx.clusters.full as Dictionary).is_empty(), "its clusters are the pairs: %s" % [fx.clusters])
	var at := float(hard[2].s) if hard.size() > 2 else 0.0
	var def := _def({"id": "fixture-rules-chain", "build3": true, "shaped": true, "signature": at})
	var report := LevelValidator.validate(def, ["easy", "standard"])
	for diff: String in ["easy", "standard"]:
		var r := _rule(report, diff, LevelRules.ID)
		var failures: Array = _texts(r).filter(func(t: String) -> bool: return t.begins_with("FAIL "))
		ok(failures.all(func(t: String) -> bool: return t.begins_with("FAIL R7")), "all other rules pass on %s: %s" % [diff, failures])
	var std := _rule(report, "standard", LevelRules.ID)
	# This World 1 fixture is short, stays on one road and has no checkpoint.
	var t7: Array = LevelRules.findings(LevelRules.facts(LevelValidator.Run.new(LevelPlan.make(def, "standard")))).map(func(f: Dictionary) -> String: return ("ok " if bool(f.ok) else "FAIL ") + String(f.text))
	has_text(t7, "FAIL R7 length: the line takes", "R7: under 45 s fails")
	has_text(t7, "FAIL R7 checkpoint: the level has none", "R7: no checkpoint fails")
	has_text(t7, "FAIL R7 change of road: the line never leaves the main road", "R7: one road fails")
	ok(not bool(std.ok), "R7 fails the World 1 build3 validator")
	has_text(_texts(std), "FAIL R7 length:", "the validator reports the short line")
	has_text(_texts(std), "R5 signature: 'sig'", "the signature leap is named")
	has_text(_texts(std), "R6 leaps:", "the leaps are counted")
	has_text(_texts(_rule(report, "easy", LevelRules.ID)), "R5 on easy: every hard transfer of the standard line", "easy keeps standard's hard transfers")
	# An easy line that routes round one of standard's hard transfers is a named failure (the entry is a
	# moment of the line: from, to, s, why), not a script error.
	var easy_fx := LevelRules.facts(LevelValidator.Run.new(LevelPlan.make(def, "easy")))
	if hard.size() > 0 and bool(easy_fx.line.finished):
		easy_fx.routed_round = [hard[0]]
		var rr_texts: Array = LevelRules.findings(easy_fx).map(func(f: Dictionary) -> String: return ("ok " if bool(f.ok) else "FAIL ") + String(f.text))
		has_text(rr_texts, "FAIL R5 on easy: the line routes round standard's hard transfer %s to %s" % [hard[0].from, hard[0].to], "a routed-round hard transfer fails by name")
	var text := LevelRules.text(LevelRules.facts(LevelValidator.Run.new(LevelPlan.make(def, "standard"))))
	ok(text.contains("Required line") and text.contains("HARD") and text.contains("LEAP") and text.contains("Hold check"), "the report text has the line, the hard moments, the leaps and the hold check")
	return def

## The convoy: three full lanes on one straight road.
func _convoy() -> void:
	var hard_def := _def({"id": "fixture-rules-convoy", "build3": true, "traffic": "convoy"})
	var report := LevelValidator.validate(hard_def, ["standard"])
	var r := _rule(report, "standard", LevelRules.ID)
	ok(not bool(r.ok) and not bool(report.ok), "a build3 convoy fails the rule")
	var texts := _texts(r)
	has_text(texts, "FAIL R1 scarcity:", "R1: too many vehicles for its build-2 count")
	has_text(texts, "FAIL R1 clusters:", "R1: one cluster of far more than 6")
	has_text(texts, "FAIL R1 three lanes full:", "R1: three lanes full for more than a passing moment")
	has_text(texts, "FAIL R4 road shapes: 0 of 3", "R4: one straight road")
	has_text(texts, "FAIL R6 leaps:", "R6: no leaps across open road")
	ok(bool(_rule(report, "standard", "no_passive_win").ok), "for a build3 level R2 replaces rule 1: %s" % [_texts(_rule(report, "standard", "no_passive_win"))])
	var soft := LevelValidator.validate(_def({"id": "fixture-rules-convoy", "traffic": "convoy"}), ["standard"])
	var w := _rule(soft, "standard", LevelRules.ID)
	ok(bool(w.ok) and (w.findings as Array).size() == 1, "the same level without build3 passes the rule with one finding")
	has_text(_texts(w), "Warning, not a failure (the level does not say b.rules(\"build3\")): it would fail R1 scarcity", "which is a warning naming what it would fail")

# ---- R5 windows -------------------------------------------------------------------------------

func _window(chain: LevelDef) -> void:
	var b := LevelBuilder.new()
	b.level("fixture-rules-window", "Window")
	b.road().lanes(3).straight(1500)
	b.stars(40.0, 60.0, 90.0).finish(1400)
	b.section("a").at(100)
	b.start_vehicle("van", 2, 15.0)
	b.flow("pass").lane(3).kinds(["van"]).speed(45.0).gap(5.0).front(20).count(1)
	var plan := LevelPlan.make(b.build(), "standard")
	var tr := plan.live_trace()
	var t := -1.0
	for fr: Dictionary in tr.frames:
		var a: Dictionary = fr.by_id.get("a.start#0", {})
		var v: Dictionary = fr.by_id.get("pass#0", {})
		if not a.is_empty() and not v.is_empty() and bool(LevelReach.transfer(a, v, LevelReach.run_speed(0), true, 1.0, 0.1).ok):
			t = float(fr.t)
			break
	ok(t >= 0.0, "a van passing at 30 m/s more comes in reach (%s s)" % _n(t))
	var w := LevelRules.window(plan, tr, "a.start#0", "pass#0", t)
	ok(float(w.window) < 3.0 and not bool(w.open), "it is in reach for a while as it goes by, not for good (%s s)" % _n(w.window))
	# A runner who comes down on the start van late in that window has only what is left of it.
	var last := t + float(w.window) - tr.dt
	var clipped := LevelRules.window(plan, tr, "a.start#0", "pass#0", last, last - 0.3)
	ok(float(clipped.window) <= LevelRules.HARD_WINDOW + 0.001, "landing on the take-off roof late leaves a %s s window: a hard moment" % _n(clipped.window))
	var cplan := LevelPlan.make(chain, "standard")
	var ctr := cplan.live_trace()
	var same := LevelRules.window(cplan, ctr, "chain#37", "chain#36", 1.0)
	ok(bool(same.open) and float(same.window) > 3.0, "two vans of a pair at one speed: the window stays open (%s s)" % _n(same.window))

# ---- the command --------------------------------------------------------------------------------

func _command() -> void:
	var base := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/level/rules.gd", "--"]
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), base + ["res://tests/level/fixtures/rules_convoy.gd"], output, true)
	ok(code == 1, "the report tool exits 1 when a build3 level fails a rule (%d)" % code)
	var out := String(output[0]) if not output.is_empty() else ""
	ok(out.contains("Vehicles met:") and out.contains("Road shapes (0)") and out.contains("Required line") and out.contains("Hold check") and out.contains("FAIL R4 road shapes"),
		"and prints the counts, shapes, line, hold check and findings")
	output.clear()
	code = OS.execute(OS.get_executable_path(), base + ["res://tests/level/fixtures/val_good.gd"], output, true)
	ok(code == 0 and String(output[0]).contains("warn "), "it exits 0 on a level that is not build3, with warnings (%d)" % code)
	code = OS.execute(OS.get_executable_path(), base + ["res://tests/level/fixtures/val_good.gd", "--difficulty=hard"], output, true)
	ok(code == 2, "and 2 on an unknown difficulty (%d)" % code)

func _n(x: Variant) -> String:
	return LevelValidator._n(x)
