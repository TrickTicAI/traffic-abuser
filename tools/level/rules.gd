## The maintainer's rules after build 2 for one level, as a level designer reads
## them while writing it (LevelRules, src/level/level_rules.gd):
##
##   godot --headless --path . --script res://tools/level/rules.gd -- \
##       <level .gd> [--difficulty=standard|easy|brutal|all] [--tuning=run=12.5,traffic=1.25]
##
## For each difficulty (standard alone unless asked; all: easy, standard,
## brutal, so easy is judged against standard's line) it prints the vehicles a
## runner meets now and in build 2, the clusters, the road shapes found, the
## sideways moves and their signals, the required line's transfers with each
## timing window, the hard moments with the seconds between them, the leaps
## between clusters, the hold check, and then the rule's findings
## (FAIL only for a level that says b.rules("build3"); warnings otherwise).
## R7 (length: 45 s, 33 s for the world's first level; four hard moments; a
## checkpoint after one, no restart stretch over 25 s; a change of road; one
## vehicle per 3 s) is judged on standard. Both this report and the World 1
## build3 validator fail a level that misses any part of R7.
## The game's shipped movement preset unless TA_PRESET or --tuning says
## otherwise. One difficulty of a World 1 level takes about 5 to 15 s.
##
## Exit codes: 0 the rules hold (or the level is not build3); 1 a rule fails
## on a build3 level; 2 the command could not run.
extends SceneTree

func _init() -> void:
	quit(_run())

func _run() -> int:
	var path := ""
	var asked := "standard"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--difficulty="):
			asked = a.trim_prefix("--difficulty=")
		elif a.begins_with("--tuning="):
			var changes := LevelTuning.parse(a.trim_prefix("--tuning="))
			if changes.is_empty():
				return _usage("--tuning takes numbers such as run=12.5,traffic=1.25")
			LevelTuning.use(changes)
		elif a.begins_with("--"):
			return _usage("unknown option '%s'" % a)
		else:
			path = a
	if path == "":
		return _usage("name a level script")
	if not path.begins_with("res://") and not path.is_absolute_path():
		path = "res://" + path.trim_prefix("")
	var diffs: Array = LevelCatalog.DIFFICULTIES if asked == "all" else [asked]
	for d: String in diffs:
		if not LevelCatalog.DIFFICULTIES.has(d):
			return _usage("unknown difficulty '%s'" % d)
	var def := LevelBuilder.from_script(path)
	var problems := LevelBuilder.problems(def)
	if not problems.is_empty():
		for p in problems:
			print("PROBLEM ", p)
		return 2
	print("Level %s \"%s\": rules %s. Built for: %s." % [def.id(), def.data.name, LevelRules.tag(def) if LevelRules.tag(def) != "" else "none named (warnings only)", LevelTuning.describe()])
	var failed := false
	for d: String in diffs:
		var run := LevelValidator.Run.new(LevelPlan.make(def, d))
		var fx := LevelRules.facts(run)
		print("")
		print(LevelRules.text(fx))
		print("Findings:")
		for f: Dictionary in LevelRules.findings(fx):
			var bad := not bool(f.ok)
			failed = failed or (bad and bool(fx.hard))
			print("  %s %s" % [("FAIL" if bool(fx.hard) else "warn") if bad else "ok  ", f.text])
	return 1 if failed else 0

func _usage(why: String) -> int:
	printerr("rules.gd: %s\nusage: godot --headless --path . --script res://tools/level/rules.gd -- <level .gd> [--difficulty=standard|easy|brutal|all] [--tuning=...]" % why)
	return 2
