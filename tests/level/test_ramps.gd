## Exits and on-ramps in the running game, on World 1 level 2: the first
## convoy physically leaves by its exit lane and drops away below the road,
## and the convoy released behind it comes in on its on-ramp and merges, with
## nothing wrecked on the way. Reads state only.
extends "res://tests/level/check.gd"

const TICK := 1.0 / 120.0

func _initialize() -> void:
	await process_frame
	var lab := Lab.make(self)
	var run := LevelRun.create("res://tests/level/fixtures/fast_lane_build2.gd")
	ok(run.problems.is_empty(), "Fast Lane loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	var start := run.place(0)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	ok(run.bodies.size() <= LevelRun.MAX_BODIES + 12, "the physical vehicles at the start are near the budget of %d (%d; those within %d m of the runner are always there)" % [LevelRun.MAX_BODIES, run.bodies.size(), int(LevelRun.ALWAYS_NEAR)])

	var seen_a := {}             # l1_a vehicle -> lowest it got below the road
	var out_side := 0.0
	var ramp_far := 0.0           # furthest outside the left lane an l1_b vehicle was seen (coming in on the ramp)
	var merged := {}              # l1_b vehicles seen in lane 1 on the road
	var most := 0
	var wrecks := {}
	var guard := 0
	# Up to the first low gantry (560 m), which throws a runner standing on a van.
	while run.player_s < 545.0 and guard < 4200:
		await physics_frame
		run.tick(player, TICK)
		guard += 1
		if guard % 6 != 0:
			continue
		most = maxi(most, run.bodies.size())
		for id: String in run.bodies:
			var body := run.body_of(id)
			if body == null:
				continue
			if body.is_wreck:
				wrecks[id] = body.wreck_reason
			var below := run.road.frame(body.s, body.side).origin.y - body.global_position.y
			if id.begins_with("l1_a#"):
				seen_a[id] = maxf(float(seen_a.get(id, 0.0)), below)
				out_side = minf(out_side, body.side)
			elif id.begins_with("l1_b#"):
				ramp_far = maxf(ramp_far, run.road.lane_offset(0) - body.side)
				if body.s > 500.0 and absf(body.side - run.road.lane_offset(0)) < 0.5:
					merged[id] = true
	ok(player.alive and player.ground == start, "the runner rode the start van to %.0f m" % run.player_s)
	for id: String in run.bodies:
		var b := run.body_of(id)
		if b != null and id.begins_with("l1_b#") and b.s > 500.0 and absf(b.side - run.road.lane_offset(0)) < 0.5:
			merged[id] = true
	ok(wrecks.is_empty(), "nothing wrecked on the exit lane or the on-ramp: %s" % [wrecks])
	var dropped := 0
	for id: String in seen_a:
		if float(seen_a[id]) > 2.0:
			dropped += 1
	ok(seen_a.size() >= 5 and dropped >= 5, "the first convoy drove down its exit lane, below the road (%d of %d seen dropped over 2 m)" % [dropped, seen_a.size()])
	ok(out_side < run.road.lane_offset(0) - 4.0, "on the exit lane beside the left lane (side %.1f m)" % out_side)
	var left := true
	for id: String in run.bodies:
		left = left and not id.begins_with("l1_a#")
	ok(left, "and is gone from the world afterwards")
	ok(ramp_far > 12.0, "the next convoy was seen coming in on the on-ramp from outside the road (%.1f m out)" % ramp_far)
	ok(merged.size() >= 3, "and merged into the left lane (%d vehicles in lane 1 past 500 m)" % merged.size())
	ok(most <= LevelRun.MAX_BODIES + 12, "the physical vehicles stay near the budget: at most %d" % most)

	# On to the finish on the same van: the beams stand over L1 and L2 only and their
	# posts outside the exit lanes, so nothing may wreck, and the ride takes what the plan says.
	var end := {}
	run.finished.connect(func(t: float) -> void: end.t = t)
	var late := {}
	var furthest := 0.0
	while end.is_empty() and guard < 9000:
		await physics_frame
		run.tick(player, TICK)
		guard += 1
		if guard % 6 != 0:
			continue
		for id: String in run.bodies:
			var body := run.body_of(id)
			if body == null:
				continue
			furthest = maxf(furthest, body.s)
			if body.is_wreck:
				late[id] = "%s at %.0f m" % [body.wreck_reason, body.s]
	ok(late.is_empty(), "no vehicle wrecks on the whole ride, at the beams or at the end of the road: %s" % [late])
	var plan_t := (run.finish_s - run.plan.start_at) / 19.0
	ok(not end.is_empty() and absf(float(end.get("t", 0.0)) - plan_t) < 1.5, "the idle ride reaches the finish when the plan says (%.1f s; plan %.1f s)" % [float(end.get("t", -1.0)), plan_t])
	ok(player.alive and player.ground == start, "still on the start van")
	ok(furthest < run.road.to_s - 20.0, "traffic leaves the level before the road ends (furthest %.0f m of %.0f m)" % [furthest, run.road.to_s])
	lab.release_all()
	done()
