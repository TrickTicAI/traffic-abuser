extends "res://tests/level/w2/level_proof.gd"

func _initialize() -> void:
	await process_frame
	const PATH := "res://levels/w2/01_dust_off.gd"
	await prove(PATH, "pilot", [], 2.5, 14.5)
	var merge := preload("res://src/level/rolling_merge.gd").new(LevelBuilder.new(), 15.0, 45.0)
	merge.add("test", "van", 1, 10.0)
	for offset: float in [-6.0, -1.0, 1.0]:
		var gate := merge.centre("test", offset)
		near(merge.crossing_time("test", gate), offset, 0.001, "Scanner timing before, during and after acceleration")
	var plan := LevelPlan.make(LevelBuilder.from_script(PATH))
	check_opening(plan, "start", {"rim_scan": "dust", "drill_scan": "drill", "bank_scan": "rim", "finish_scan": "gravel"})
	check_scanner(plan, "dust", "rim_scan")

	var ridge := plan.def.upper_on("right")
	var edge := float(ridge.end.at)
	ok(not ridge.cliff and float(ridge.gap) >= 4.5 and plan.def.upper_road("ridge").height(edge) >= 7.0,
			"An open ridge a full jump sideways and seven metres above the highway")
	ok(is_zero_approx(plan.path.heading(edge)) and plan.path.heading(edge + 160.0) > deg_to_rad(40),
			"The straight convoy ends above a left turn")
	var fallen := {}
	for frame: Dictionary in plan.live_trace().frames:
		if frame.t > 20.0:
			break
		for truck: Dictionary in frame.vehicles:
			if truck.flow in ["mail", "loose"] and truck.s >= edge and truck.wreck:
				fallen[truck.flow] = true
	ok(fallen.size() == 2, "Both lead vans go over the edge before the last van is lost")
	var restart := await play(PATH, "standard", 1, "crest_stop")
	ok(restart.finished and restart.deaths == 0, "The lower road clears from a fresh checkpoint without a retry")
	done()

func check_actions(events: Array) -> void:
	ok(events.any(func(e: Dictionary) -> bool:
		return e.what == "takeoff" and e.from.begins_with("dust#") and e.to.begins_with("ore#") \
				and float(e.window.slack) >= 0.5),
			"The first diagonal landing keeps at least half a metre in hand")
	ok(events.any(func(e: Dictionary) -> bool: return e.what == "hop" and e.on.begins_with("dust#")),
			"The runner jumps the first live beam")
	ok(events.any(func(e: Dictionary) -> bool:
		return e.what == "takeoff" and e.from.begins_with("lip#") and e.to.begins_with("pilot#")),
			"The runner commits to the lower truck from the last van")
