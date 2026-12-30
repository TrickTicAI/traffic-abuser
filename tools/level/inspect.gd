## Prints what the plan makes of a level: problems, the crashes and overlaps of
## an undisturbed run, and what the route search finds for each kind of runner.
##   godot --headless --path . --script res://tools/level/inspect.gd -- res://levels/w1/01_clock_in.gd [difficulty]
extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var def := LevelBuilder.from_script(args[0])
	var problems := LevelBuilder.problems(def)
	for p in problems:
		print("PROBLEM ", p)
	if not problems.is_empty():
		quit(1)
		return
	for difficulty: String in (LevelCatalog.DIFFICULTIES if args.size() < 2 else [args[1]]):
		var plan := LevelPlan.make(def, difficulty)
		print("== %s  %s  finish %.0f m  stars %.1f / %.1f / %.1f  checkpoints %s" % [def.id(), difficulty, plan.finish_at, plan.fast, plan.par, plan.one_star, plan.checkpoints])
		for section: int in plan.checkpoints:
			var trace := plan.live_trace() if section == 0 else plan.restart_trace(section)
			var counts := {}
			for e: Dictionary in trace.log:
				counts[e.what] = int(counts.get(e.what, 0)) + 1
				if ["overlap", "pileup", "explode", "removed"].has(String(e.what)) or (e.what == "wreck"):
					print("   %6.1f s  %-8s %s  %s" % [e.t, e.what, e.id, e.why])
			var most := 0
			for fr: Dictionary in trace.frames:
				most = maxi(most, (fr.vehicles as Array).size())
			print("  section %d from %.1f s: log %s, at most %d plan vehicles" % [section, trace.t0, counts, most])
			var start := LevelRoutes.start_vehicle(plan, section)
			for runner: Dictionary in [LevelRoutes.idle(0), LevelRoutes.idle(1), LevelRoutes.safe(), LevelRoutes.fast(2), LevelRoutes.fast(4)]:
				var r := LevelRoutes.search(trace, start, trace.t0, runner)
				var t := float(r.get("finish_t", -1.0))
				print("    %-12s %s  %s  transfers %d  reached %.0f m  end: %s" % [runner.get("name", str(runner)), "FINISH %.1f s (%d stars)" % [t, LevelRoutes.stars(plan, r)] if r.finished else "no finish",
					"double" if r.get("needs_double", false) else "", (r.transfers as Array).size(), float(r.reached_s), r.get("end", "")])
	quit(0)
