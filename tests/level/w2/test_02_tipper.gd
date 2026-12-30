extends "res://tests/level/w2/level_proof.gd"

func _initialize() -> void:
	await process_frame
	const PATH := "res://levels/w2/02_tipper.gd"
	await prove(PATH, "belt", [], 2.5, 11.5)
	var plan := LevelPlan.make(LevelBuilder.from_script(PATH))
	check_opening(plan, "tipper", {"pit_scan": "pickup", "ore_scan": "ore", "sieve_scan": "sieve", "shift_scan": "empty"})
	check_scanner(plan, "pickup", "pit_scan")

	# The high beam can be passed by sliding on the roof or stepping
	# down to the cab. Standing still on the main roof must fail.
	var trace := plan.live_trace()
	var idle := LevelRoutes.idle(0)
	var upright := LevelRoutes.search(trace, "ore#0", 10.0, idle)
	ok(String(upright.end).contains("hit by laser ore_scan"), "The ore scanner hits an upright rider")
	idle.ducks = true
	var low := LevelRoutes.search(trace, "ore#0", 10.0, idle)
	ok(not String(low.end).contains("ore_scan") and low.reached_s > LevelTuning.along(245), "A slide clears the high scanner")

	ok(float(plan.def.upper_on("left").gap) >= 5.0, "Open air separates the conveyor from the approach")
	ok(plan.def.upper_road("conveyor").height(LevelTuning.along(605)) > 7.0, "The return is a drop from the high conveyor")
	var restart := await play(PATH, "standard", 1, "hopper_stop")
	ok(restart.finished and restart.deaths == 0, "A fresh checkpoint start clears the climb and drop without a second retry")
	done()

func check_actions(events: Array) -> void:
	ok(events.any(func(e: Dictionary) -> bool: return e.what == "hop" and e.on.begins_with("pickup#")),
			"The runner jumps the first live beam")
	ok(events.any(func(e: Dictionary) -> bool:
		return e.what == "duck" and e.get("beam") == "ore_scan" and (e.mode == "slide" or (
				e.mode == "stand" and e.on == "ore#0/cab_roof" and e.feet <= e.limit))),
			"The runner slides or gets onto the low cab to clear the high beam")
