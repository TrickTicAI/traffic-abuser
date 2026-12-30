## The signalled crash on the plan (World 1 level 1, "The Crash"): an event
## picks a vehicle ahead of the runner, it shows hazard lights for its warning
## time and then wrecks, and the drivers behind it stop short of it instead of
## piling up. A crash nobody signalled still ends in a pile-up.
extends "res://tests/level/check.gd"

func _initialize() -> void:
	var def := LevelBuilder.from_script("res://tests/level/fixtures/clock_in_build2.gd")
	ok(LevelBuilder.problems(def).is_empty(), "Clock In loads: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var live := plan.live_trace()
	var warn := {}
	var wreck := {}
	var fired := -1.0
	var bad: Array = []
	var cautions := 0
	for e: Dictionary in live.log:
		match String(e.what):
			"event":
				if String(e.id) == "e_crash":
					fired = float(e.t)
			"warn":
				warn = e
			"wreck":
				if wreck.is_empty():
					wreck = e
				else:
					bad.append(e)
			"pileup", "overlap":
				bad.append(e)
			"caution":
				cautions += 1
	ok(fired > 0.0 and not warn.is_empty() and is_equal_approx(float(warn.t), fired), "the crash event starts one vehicle's hazard lights (%s at %.1f s)" % [warn.get("id", "none"), fired])
	ok(String(warn.get("id", "")).begins_with("l1_vans#"), "it is a van of the fast lane")
	var then: Dictionary = live.frame_at(fired)
	var picked: Dictionary = then.by_id.get(warn.get("id", ""), {})
	var runner_s := plan.ref_s(fired)
	var rear := float(picked.get("s", 0.0)) - 3.5
	ok(rear >= runner_s + 60.0 - 0.5 and rear <= runner_s + 60.0 + 10.5, "the nearest one whose rear is at least 60 m ahead of the runner (%.1f m ahead)" % (rear - runner_s))
	ok(not wreck.is_empty() and wreck.id == warn.id and absf(float(wreck.t) - float(warn.t) - 2.0) < 0.11, "it wrecks 2.0 s after its lights come on (%.1f s)" % (float(wreck.get("t", 0.0)) - float(warn.get("t", 0.0))))
	ok(bad.is_empty(), "nothing else wrecks and nothing piles up behind it: %s" % [bad.slice(0, 3)])
	ok(cautions >= 5, "the vans behind it put their own hazard lights on (%d)" % cautions)
	# Ten seconds later the lane behind the wreck stands still, in a queue with room between the vans.
	var later: Dictionary = live.frame_at(float(wreck.get("t", 0.0)) + 10.0)
	var w: Dictionary = later.by_id.get(warn.get("id", ""), {})
	var queue: Array = []
	for v: Dictionary in later.vehicles:
		if String(v.flow) == "l1_vans" and float(v.s) < float(w.get("s", 0.0)) and float(w.s) - float(v.s) < 60.0:
			queue.append(v)
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) > float(b.s))
	var stopped := not queue.is_empty()
	var least := INF
	var ahead_s := float(w.get("s", 0.0))
	for v: Dictionary in queue:
		stopped = stopped and float(v.v) < 0.3 and not bool(v.wreck)
		least = minf(least, ahead_s - float(v.s) - 7.0)
		ahead_s = float(v.s)
	ok(stopped and queue.size() >= 3, "the %d vans within 60 m behind the wreck are stopped, not wrecked" % queue.size())
	ok(least >= 2.0, "with room between them (smallest gap %.1f m)" % least)
	# Vans ahead of the wreck drive on.
	var free := 0
	for v: Dictionary in later.vehicles:
		if String(v.flow) == "l1_vans" and float(v.s) > float(w.get("s", 0.0)) + 5.0 and float(v.v) > 22.0:
			free += 1
	ok(free >= 3, "the fast lane ahead of the wreck drives on (%d vans at speed)" % free)
	done()
