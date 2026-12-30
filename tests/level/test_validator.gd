## The level validator: a sound level passes every hard rule on every
## difficulty, each fixture that breaks one rule fails exactly that rule with
## a message that says what and where, the report has its documented shape,
## and the command's exit codes are right.
extends "res://tests/level/check.gd"

const FIX := "res://tests/level/fixtures/"
const ValBase := preload("res://tests/level/fixtures/val_base.gd")

func _init() -> void:
	# A sound level passes every hard rule on every difficulty.
	var good := LevelValidator.validate(LevelBuilder.from_script(FIX + "val_good.gd"))
	ok(bool(good.ok), "the well-formed fixture passes: %s" % [_failing_all(good)])
	for diff: String in LevelValidator.DIFFICULTIES:
		ok(bool(good.difficulties[diff].ok), "val_good passes every hard rule on %s" % diff)
	_shape(good)
	var text := LevelValidator.text(good)
	ok(text.split("\n").size() <= 80, "the text report of a normal level stays under 80 lines (%d)" % text.split("\n").size())
	ok(text.contains("  1 No passive win                  PASS      PASS      PASS"), "the text report has a PASS or FAIL per rule and difficulty")
	ok(text.find("Hard rule") < text.find("Review prompts"), "hard rules come before the review notes")
	_has(good, "standard", "fair_restart", "a restart is no shortcut", "a checkpoint's restart is compared with arriving live")
	_has(good, "standard", "fair_restart", "arriving live late", "late arrivals are checked")
	_has(good, "brutal", "fair_restart", "brutal has no checkpoints", "brutal has no checkpoints to check")
	_has(good, "standard", "no_passive_win", "landing on an L3 van", "one transfer then idle is broken down by where you land")
	_has(good, "standard", "actionable_warning", "takes exit 'off3'", "a vehicle taking an exit is a forced move with its indicator warning")
	_has(good, "standard", "reachable", "Tightest transfer", "the safe line reports its tightest transfer")
	var review_ids: Array = good.review.map(func(n: Dictionary) -> String: return n.id)
	ok(review_ids == ["length", "road", "pace", "lines", "lane_speeds", "checkpoints", "moments", "coins", "stranded", "unbuilt"],
		"every review prompt is reported: %s" % [review_ids])

	# The sample level is kept as a failing example: its par (48 s) is looser
	# than riding a fast-lane van. val_sample_ok.gd is the same level with
	# star times that fit its traffic, and passes.
	var sample_report := LevelValidator.validate(sample(), ["standard"])
	ok(_failing(sample_report, "standard") == ["no_passive_win"], "the sample as written fails only rule 1: %s" % [_failing(sample_report, "standard")])
	_has(sample_report, "standard", "no_passive_win", "landing on an L3 van (2 in reach): best finishes at 36.2 s on fast#1, 2 stars (par 48 s)", "and names the van that carries an idle rider in under par")
	var ok_def := LevelBuilder.from_script(FIX + "val_sample_ok.gd")
	var ok_report := LevelValidator.validate(ok_def)
	ok(bool(ok_report.ok), "the sample with fitting star times passes every hard rule on every difficulty: %s" % [_failing_all(ok_report)])
	var sample_json := OS.get_user_data_dir().path_join("validator-sample-%d.json" % OS.get_process_id())
	ok(ok_def.save(sample_json) == OK, "it saves as a LevelDef JSON file for the command")

	# One fixture per hard rule, each breaking exactly that rule.
	var data := _breaks("val_data", "sound_data", "unknown hazard type 'laser_gat'; did you mean 'laser_gate'?", ["standard"])
	var skipped := 0
	for r: Dictionary in data.difficulties.standard.rules:
		skipped += 1 if bool(r.skipped) else 0
	ok(skipped == LevelValidator.RULES.size() - 1 and data.review.is_empty(), "with unsound data the other rules are skipped, not guessed")
	_breaks("val_passive", "no_passive_win", "Passive win: one best transfer from mid#12", ["standard"])
	_breaks("val_reach", "reachable", "No safe line", ["standard"])
	_breaks("val_warning", "actionable_warning", "seen from 5 m", ["standard"])
	var restart := _breaks("val_restart", "fair_restart", "standing on the start vehicle mid.start#0 kills the runner 0.8 s after the restart (swept off by g-cp", ["standard", "brutal"])
	ok(bool(restart.difficulties.brutal.ok), "rule 4 has nothing to check on brutal, so the restart fixture passes there")
	var traffic := _breaks("val_traffic", "traffic", "flow 'late' of the later section 'mid' is described (at 13.7 s) where flow 'mid' already is", ["standard"])
	var crash_findings: Array = traffic.difficulties.standard.rules[5].findings.filter(func(f: Dictionary) -> bool: return not bool(f.ok))
	ok(crash_findings.size() == 1, "only the overlap the level wrote is a failure; the queue behind the crash is a pile-up: %s" % [crash_findings.map(func(f: Dictionary) -> String: return f.text)])

	# Declared lines, the fast line's needs, and what is not built yet.
	var lines := LevelValidator.validate(_lines_level(), ["standard"])
	ok(_failing(lines, "standard") == ["reachable"], "an unreachable safe-line step and a fast line without needs fail rule 2 only: %s" % [_failing(lines, "standard")])
	_has(lines, "standard", "reachable", "Line 'safe' step 2 (120 m, lane 2, onto the bus): no transfer from lane 1 into lane 2", "a safe line's unreachable step is named with its distance and lanes")
	_has(lines, "standard", "reachable", "Line 'fast' states no needs", "a fast line that cannot make three stars at Flow 0 must say what it needs")
	ok(LevelValidator._unbuilt(_lines_level()).is_empty(), "a bus is available to level authors")
	var future := _lines_level()
	future.data.hazards.append({"type": "ice_roof"})
	has_text(LevelValidator._sound_data(future, []).findings.map(func(f: Dictionary) -> String: return f.text),
		"not built in the game yet: hazard types ice_roof", "an unbuilt hazard is a note")
	ok(bool(lines.difficulties.standard.rules[0].ok), "and not a failure")

	# Pickups (level_pickups.gd): one over the lane-2 roofs is in reach, one 12 m up is not, and none is needed.
	var picks := LevelValidator.validate(_pickups_level(), ["standard"])
	ok(_failing(picks, "standard") == ["reachable"], "a pickup out of reach fails rule 2 only: %s" % [_failing(picks, "standard")])
	_has(picks, "standard", "reachable", "Pickup 'p_near' (shield, 300 m, 4.2 m up, lane 2.0): in reach from ", "a pickup in reach names the roof that carries a runner to it")
	_has(picks, "standard", "reachable", "Pickup 'p_high' (nitro, 300 m, 12.0 m up, lane 2.0): no roof carries a runner to it", "a pickup out of reach is named, with where it is")
	_has(picks, "standard", "reachable", "No pickup is needed: the route search takes none", "and the report says none is needed")

	# Forced moves and windows: exits, wreck_at and a timed hazard that never opens long enough.
	var warn := LevelValidator.validate(_warning_level(), ["standard"])
	ok(_failing(warn, "standard") == ["actionable_warning"], "short warnings fail rule 3 only: %s" % [_failing(warn, "standard")])
	_has(warn, "standard", "actionable_warning", "indicators from only 10 m before it at 20 m/s give 0.5 s of warning", "an exit signalled too late fails")
	_has(warn, "standard", "actionable_warning", "only 0.5 s of hazard lights", "a wreck_at with too little warning fails")
	_has(warn, "standard", "actionable_warning", "open for only 0.3 s between active times", "a timed kill hazard open under 0.6 s fails")

	_command(sample_json)
	DirAccess.remove_absolute(sample_json)
	done()

## The rule ids that fail on one difficulty.
func _failing(report: Dictionary, diff: String) -> Array:
	var out: Array = []
	for r: Dictionary in report.difficulties[diff].rules:
		if not bool(r.ok) and not bool(r.skipped):
			out.append(r.id)
	return out

func _failing_all(report: Dictionary) -> Array:
	var out: Array = []
	for diff: String in report.difficulties:
		for id: String in _failing(report, diff):
			if not out.has(id):
				out.append(id)
	return out

## The fixture fails exactly `rule` on each difficulty given where it fails
## at all, with a failing finding containing `phrase`. Returns the report.
func _breaks(fixture: String, rule: String, phrase: String, diffs: Array) -> Dictionary:
	var report := LevelValidator.validate(LevelBuilder.from_script(FIX + fixture + ".gd"), diffs)
	ok(not bool(report.ok), "%s fails" % fixture)
	for diff: String in diffs:
		if bool(report.difficulties[diff].ok) and diff == "brutal" and rule == "fair_restart":
			continue
		ok(_failing(report, diff) == [rule], "%s breaks exactly %s on %s: %s" % [fixture, rule, diff, _failing(report, diff)])
		var texts: Array = []
		for r: Dictionary in report.difficulties[diff].rules:
			if r.id == rule:
				for f: Dictionary in r.findings:
					if not bool(f.ok):
						texts.append(f.text)
		has_text(texts, phrase, "%s on %s says: %s" % [fixture, diff, phrase])
	return report

func _has(report: Dictionary, diff: String, rule: String, phrase: String, what: String) -> void:
	var texts: Array = []
	for r: Dictionary in report.difficulties[diff].rules:
		if r.id == rule:
			for f: Dictionary in r.findings:
				texts.append(f.text)
	has_text(texts, phrase, what)

## The documented report shape, and that it is plain JSON.
func _shape(report: Dictionary) -> void:
	var keys := ["level", "name", "ok", "difficulties", "review", "assumptions"]
	var has_all := true
	for k in keys:
		has_all = has_all and report.has(k)
	ok(has_all and report.level == "fixture-val-good" and report.difficulties.keys() == ["easy", "standard", "brutal", "extreme"], "the report has level, name, ok, difficulties, review and assumptions")
	var rule: Dictionary = report.difficulties.standard.rules[1]
	ok(rule.id == "no_passive_win" and rule.hard == true and rule.has("title") and rule.findings is Array, "each rule has id, title, hard, ok and findings")
	var f: Dictionary = rule.findings[0]
	ok(f.has("ok") and f.has("text") and f.has("at") and f.has("t") and f.ids is Array, "each finding has ok, text, at, t and ids")
	var n: Dictionary = report.review[0]
	ok(n.has("id") and n.has("title") and n.has("text") and n.has("value"), "each review note has id, title, text and value")
	has_text(report.assumptions, "1.2 s", "the scripted-wreck warning is stated as an assumption")
	has_text(report.assumptions, "in the air are not modelled", "warnings in the air are stated as not modelled")
	var again: Variant = JSON.parse_string(JSON.stringify(report))
	ok(again is Dictionary and again.level == report.level and (again.difficulties.standard.rules as Array).size() == LevelValidator.RULES.size(),
		"the report is plain JSON")

## Two lanes: a safe line that steps onto a bus that is never in reach, and a fast line that names no needs.
func _lines_level() -> LevelDef:
	var b := LevelBuilder.new()
	b.level("t-lines", "Lines")
	b.road().lanes(2).straight(600)
	b.stars(10.0, 15.0, 30.0).finish(500)
	b.section("a").at(50)
	b.start_vehicle("van", 1, 20.0)
	b.vehicle("far", "bus", 2, 300, 20.0)
	b.line("safe", "safe").step(50, 1, "start van").step(120, 2, "onto the bus")
	b.line("fast", "fast").step(50, 1)
	return b.build()

## The sound fixture with two pickups over lane 2 at 300 m: 1 m over a van roof, and 12 m up.
func _pickups_level() -> LevelDef:
	var b := LevelBuilder.new()
	ValBase.define_level(b, {"id": "fixture-val-pickups"})
	b.pickup("p_near", "shield", 300, 2, 4.2)
	b.pickup("p_high", "nitro", 300, 2, 12.0)
	return b.build()

## An exit signalled 10 m before, a wreck_at with 0.5 s of lights, and an arm open for 0.3 s.
func _warning_level() -> LevelDef:
	var b := LevelBuilder.new()
	b.level("t-warn", "Warnings")
	b.road().lanes(2).straight(800).exit("x", 400, "right")
	b.stars(10.0, 15.0, 30.0).finish(600)
	b.section("a").at(50)
	b.start_vehicle("van", 1, 20.0)
	b.vehicle("leaver", "van", 2, 100, 20.0).take_exit("x", 10.0)
	b.vehicle("crasher", "van", 2, 300, 20.0).wreck_at(450, 0.5)
	b.hazard("arm", "barrier_arm").at(560).lanes([2]).cycle(1.0, 0.7).warn(0.6)
	return b.build()

## The command: exit 0 on a passing level, 1 on a failing one, 2 when it cannot run; --out writes both files.
func _command(passing_json: String) -> void:
	var out_dir := OS.get_user_data_dir().path_join("validator-test-%d" % OS.get_process_id())
	var base := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/level/validate.gd", "--"]
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), base + ["--level=" + passing_json, "--difficulty=standard", "--out=" + out_dir], output, true)
	ok(code == 0, "the command exits 0 on a level that passes, read from LevelDef JSON (%d)" % code)
	ok(String(output[0]).contains("PASS: no hard rule fails on standard"), "and prints the report")
	ok(FileAccess.file_exists(out_dir.path_join("fixture-sample-ok.validation.json")) and FileAccess.file_exists(out_dir.path_join("fixture-sample-ok.validation.txt")),
		"--out writes <level id>.validation.json and .txt")
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(out_dir.path_join("fixture-sample-ok.validation.json")))
	ok(written is Dictionary and written.level == "fixture-sample-ok" and written.ok == true, "the written JSON is the report")
	code = OS.execute(OS.get_executable_path(), base + ["--level=res://tests/level/fixtures/val_data.gd", "--difficulty=standard"], output, true)
	ok(code == 1, "the command exits 1 when a hard rule fails (%d)" % code)
	code = OS.execute(OS.get_executable_path(), base + ["--level=res://tests/level/fixtures/no_such_level.gd"], output, true)
	ok(code == 2, "the command exits 2 when the level cannot be read (%d)" % code)
	code = OS.execute(OS.get_executable_path(), base + ["--level=res://tests/level/fixtures/val_good.gd", "--difficulty=hard"], output, true)
	ok(code == 2, "the command exits 2 on an unknown difficulty (%d)" % code)
	# A folder: every level script under it (also in folders below), then a summary.
	var folder := OS.get_user_data_dir().path_join("validator-levels-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder.path_join("w9"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path(FIX + "val_data.gd"), folder.path_join("w9/01_data.gd"))
	output.clear()
	code = OS.execute(OS.get_executable_path(), base + ["--level=" + folder, "--difficulty=standard", "--out=" + out_dir], output, true)
	ok(code == 1, "a folder with a failing level exits 1 (%d)" % code)
	ok(String(output[0]).contains("validate: 1 level on standard: 0 pass, 1 fail (fixture-val-data)") and String(output[0]).contains("FAIL fixture-val-data"),
		"and prints each level's verdict and a summary")
	ok(FileAccess.file_exists(out_dir.path_join("fixture-val-data.validation.json")), "every level's report is written to --out")
	DirAccess.remove_absolute(folder.path_join("w9/01_data.gd"))
	code = OS.execute(OS.get_executable_path(), base + ["--level=" + folder], output, true)
	ok(code == 0, "a folder without level scripts has nothing to fail (%d)" % code)
	DirAccess.remove_absolute(folder.path_join("w9"))
	DirAccess.remove_absolute(folder)
	for f in DirAccess.get_files_at(out_dir):
		DirAccess.remove_absolute(out_dir.path_join(f))
	DirAccess.remove_absolute(out_dir)
