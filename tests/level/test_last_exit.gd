## World 1, level 8 "Last Exit": the lift bridge. On the plan: the leaf's
## angle against the clock, the lamps and the deadline per difficulty, who is
## parked where, that parked vehicles stay put while the leaf turns, and the
## last jump's window. In the running game, one stretch from the checkpoint
## before the bridge: the leaf turns on the level's clock, the trucks parked on
## it turn with it, and a runner who crosses the gate in the air has finished.
##
## TA_LAST_EXIT=full adds the long parts, which the suite does not run: the
## whole-level route searches (no idle rider finishes, the safe line does),
## the ride on to the deadline (the attempt fails with its own words) and a
## restart at the checkpoint (the same lift again).
## Reads state only; time is counted in ticks.
extends "res://tests/level/check.gd"

const LEVEL := "res://tests/level/fixtures/lift_last_exit.gd"
const TICK := 1.0 / 120.0
## The suite's ride ends this long after the lift starts (the leaf at 13.5 degrees, every truck at its station).
const SHORT_RIDE := 10.0

var full := OS.get_environment("TA_LAST_EXIT") == "full"

var lab: Lab
var run: LevelRun
var player: Player
var failed: Array = []
var finished: Array = []

func _initialize() -> void:
	await process_frame
	var def := LevelBuilder.from_script(LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "Last Exit is sound: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var lift := plan.lift
	ok(lift != null and is_equal_approx(lift.pivot, 1600.0) and is_equal_approx(lift.tip(), 1640.0) and is_equal_approx(lift.gate, 1640.0),
		"the level has a lift bridge: hinged at 1,600 m, 40 m long, the gate at its tip")

	# The leaf against the clock.
	near(rad_to_deg(lift.angle(1.0)), 0.0, 0.001, "the leaf is still down 1.0 s after the trigger")
	near(rad_to_deg(lift.angle(11.0)), 15.0, 0.001, "1.5 degrees a second from then: 15 degrees at 11 s")
	near(rad_to_deg(lift.angle(90.0)), 45.0, 0.001, "it stops at 45 degrees")
	near(lift.deadline, 1.0 + 40.0 / 1.5, 0.001, "the lamps run out as it reaches 40 degrees: 27.7 s")
	near(LevelPlan.make(def, "easy").lift.deadline, 1.0 + 40.0 / 1.2, 0.001, "on Easy it rises 1.2 degrees a second: 34.3 s")
	near(LevelPlan.make(def, "brutal").lift.deadline, 21.0, 0.001, "on Brutal 2.0 degrees a second: 21 s")
	ok(lift.lamps_lit(-1.0) == 5 and lift.lamps_lit(0.0) == 5 and lift.lamps_lit(lift.deadline / 5.0 + 0.01) == 4
		and lift.lamps_lit(lift.deadline - 0.05) == 1 and lift.lamps_lit(lift.deadline) == 0,
		"five lamps, one out every fifth of the deadline, the last as it ends")
	near(lift.kill_depth(1500.0, 4.0), 4.0, 0.001, "before the bridge the kill height is the level's")
	near(lift.kill_depth(1600.0, 4.0), 20.0, 0.001, "over the water it is the water, 20 m down")
	# The document's table: where the lead van's roof edge (32.6 m up the leaf, 3.2 m above it) is.
	for row: Array in [[10.0, 1631.5], [20.0, 1629.5], [30.0, 1626.6], [40.0, 1622.9]]:
		near(lift.where(lift.pivot + 32.6, 3.2, deg_to_rad(float(row[0]))).x, float(row[1]), 0.06, "the lead van's roof edge at %d degrees" % int(row[0]))

	# The plan from the checkpoint: nothing until the runner passes the trigger, then the reroute.
	var section := -1
	for i in plan.sections.size():
		if String(plan.sections[i].id) == "cp_lift":
			section = i
	ok(section > 0, "the level has the checkpoint cp_lift")
	var sim := LevelSim.new(plan)
	sim.formation(section)
	ok(sim.lift.is_empty(), "at the checkpoint the lift has not started")
	sim.follow_reference = false
	sim.player_s = lift.trigger_at - 5.0
	for i in 10:
		sim.step(LevelPlan.DT)
	ok(sim.lift.is_empty(), "and it does not start until the runner passes %d m" % int(lift.trigger_at))
	sim.player_s = lift.trigger_at + 1.0
	sim.step(LevelPlan.DT)
	ok(sim.lift.has("t0"), "passing it starts the lift")
	for i in 70:
		sim.step(LevelPlan.DT)
	var rows := _parked(sim, def)
	for lane: int in [2, 3]:
		var fronts: Array = rows.get(lane, [])
		var want := [lift.pivot + 34.5, lift.pivot + 25.5, lift.pivot + 16.5, lift.pivot + 7.5, lift.pivot - 3.0]
		var right := fronts.size() >= 6
		for k in mini(fronts.size(), want.size()):
			right = right and absf(float(fronts[k]) - float(want[k])) < 0.01
		ok(right, "L%d: four vehicles parked up the leaf, fronts 34.5, 25.5, 16.5 and 7.5 m up it, the rest on the deck from 3 m before the hinge: %s" % [lane, fronts])
	var boom_ok := true
	var boom_front := -INF
	for v: Dictionary in sim.vehicles:
		if def.lane_at(float(v.side)) == 1 and String(v.get("lift", "")) == "boom" and float(v.s) > lift.booms - 120.0:
			boom_front = maxf(boom_front, float(v.s) + float(v.half))
			boom_ok = boom_ok and float(v.s) + float(v.half) <= lift.booms - LevelLift.BOOM_STOP + 0.3
	ok(boom_ok and boom_front > lift.booms - 6.0, "L1 stops at its boom (the first one's front at %.1f m, the boom at %d m)" % [boom_front, int(lift.booms)])
	var before := _places(sim)
	for i in 150:
		sim.step(LevelPlan.DT)
	ok(JSON.stringify(before) == JSON.stringify(_places(sim)), "parked vehicles stay at their stations while the leaf turns under them (15 s later, %.0f degrees)" % rad_to_deg(lift.angle(lift.since(sim))))
	var crashes: Array = []
	for e: Dictionary in sim.log:
		if ["overlap", "pileup"].has(String(e.what)):
			crashes.append("%s %s" % [e.id, e.why])
	ok(crashes.is_empty(), "nothing runs into anything while the bridge fills: %s" % [crashes])

	# The last jump.
	var lead := {"kind": "van", "s": lift.pivot + 31.0, "v": 0.0}
	var at20 := lift.leap(lead, 0, deg_to_rad(20.0), lift.rate, LevelReach.run_speed(0), false, 0.9)
	ok(bool(at20.ok) and at20.needs == "jump", "from the lead van at 20 degrees a run and a single jump cross the gate, %.1f m above the far road" % float(at20.height))
	var single := lift.leap_window("van", LevelReach.run_speed(0), false, 0.9)
	ok(single.size() == 2 and float(single[0]) <= 5.0 and float(single[1]) >= 35.0, "a Flow 0 single jump does from %s degrees" % [single])
	var double := lift.leap_window("van", LevelReach.run_speed(0), true, 0.9)
	ok(double.size() == 2 and float(double[1]) >= 40.0, "and with the double jump up to the deadline's angle: %s" % [double])
	ok(not bool(lift.leap({"kind": "van", "s": lift.pivot - 6.5, "v": 0.0}, 0, deg_to_rad(20.0), lift.rate, LevelReach.run_speed(4), true).ok),
		"from a van parked on the deck before the leaf nothing reaches the gate")

	# Who finishes on the plan. Whole-level searches: the validator asks the same of every level in
	# level/test_levels, so here they run only in the full form.
	if full:
		var live := plan.live_trace()
		ok(live.endgame != null and live.endgame.lift_t0 >= 0.0, "the plan plays the bridge from the runner's own arrival at its trigger")
		var start := LevelRoutes.start_vehicle(plan, 0)
		var idle := LevelRoutes.search(live, start, 0.0, LevelRoutes.idle(1))
		ok(not bool(idle.finished), "a rider who makes one transfer and then nothing never finishes: %s" % idle.end)
		var back := plan.restart_trace(section)
		var rider := LevelRoutes.search(back, LevelRoutes.start_vehicle(plan, section), back.t0, LevelRoutes.idle(0))
		ok(not bool(rider.finished) and String(rider.end).contains("missed the last exit"), "a rider who does nothing from the checkpoint fails: %s" % rider.end)
		var beginner := LevelRoutes.search(live, start, 0.0, LevelRoutes.beginner([2, 3]))
		ok(bool(beginner.finished) and float(beginner.finish_t) <= plan.par and not bool(beginner.needs_double),
			"the safe line with single jumps finishes at %.1f s (two-star time %.1f s)" % [float(beginner.finish_t), plan.par])
		ok(bool(beginner.finished) and String((beginner.transfers as Array)[-1].to) == "the gate", "its last jump is the one through the gate")

	# ---- the running game -----------------------------------------------------------------
	lab = Lab.make(self)
	run = LevelRun.create(LEVEL)
	ok(run.problems.is_empty(), "Last Exit loads in the game: %s" % [run.problems])
	root.add_child(run)
	run.build()
	run.failed.connect(func(reason: String) -> void: failed.append([reason, run.lift_bridge.since]))
	run.finished.connect(func(_t: float) -> void: finished.append([player.on_ground, player.global_position.y]))
	var bridge := run.lift_bridge
	ok(bridge != null and bridge.leaf != null and (bridge.leaf.collision_layer & Layers.DEADLY) != 0, "the game builds the bridge; its leaf is road (deadly)")
	_ride(run.place(section))
	run.begin()
	ok(bridge.since < 0.0 and bridge.theta == 0.0 and bridge.lamps_lit == 5, "restarted at cp_lift: the leaf is down and five lamps are lit")
	var worst_angle := 0.0
	var worst_height := 0.0
	var worst_slip := 0.0
	var worst_id := ""
	var worst_pitch := 0.0
	var seen := {}
	var first := {}
	var guard := 0
	while failed.is_empty() and guard < 4600 and (full or bridge.since < SHORT_RIDE):
		await physics_frame
		run.tick(player, TICK)
		guard += 1
		if guard % 12 != 0 or bridge.since < 6.0:
			continue
		worst_angle = maxf(worst_angle, absf(bridge.theta - lift.angle(run.clock - float(run.sim.lift.t0))))
		worst_angle = maxf(worst_angle, absf(asin(clampf(-bridge.leaf.global_transform.basis.z.y, -1.0, 1.0)) - bridge.theta))
		for id: String in run.bodies:
			var body := run.body_of(id)
			var pv := run.sim.find(id)
			if body == null or not pv.has("stationed") or float(pv.station) - body.half_length < lift.pivot + 3.0:
				continue
			seen[id] = true
			var up := body.s - lift.pivot
			worst_height = maxf(worst_height, absf(body.global_position.y - run.road.path.point(lift.pivot).y - up * sin(bridge.theta)))
			worst_pitch = maxf(worst_pitch, absf(asin(clampf(-body.global_transform.basis.z.y, -1.0, 1.0)) - bridge.theta))
			# The plan's own length of it (a carrier's reaches past its body's middle-to-nose).
			var slip := absf(body.s + float(pv.half) - float(pv.station))
			if slip > worst_slip:
				worst_slip = slip
				worst_id = "%s, %s, %.2f m from its station %.1f s into the lift" % [id, body.kind, body.s + float(pv.half) - float(pv.station), bridge.since]
		if first.is_empty() and bridge.since >= 8.0:
			first = _stations(run)
	ok(seen.size() >= 6, "trucks are parked up the leaf in the game (%d seen on it)" % seen.size())
	ok(worst_angle < 0.002, "the leaf's angle follows the level's clock (off by %.4f rad at most)" % worst_angle)
	ok(worst_height < 0.35 and worst_pitch < 0.04, "trucks parked on the leaf rise and tip with it (off by %.2f m and %.3f rad at most, up to %.0f degrees)" % [worst_height, worst_pitch, rad_to_deg(bridge.theta)])
	ok(worst_slip < 0.5, "and stay at their stations on it (%.2f m at most: %s)" % [worst_slip, worst_id])
	ok(bridge.boom_broken(2) and bridge.boom_broken(3) and not bridge.boom_broken(1), "the rerouted trucks broke the L2 and L3 booms; L1's holds")
	if full:
		# The ride goes on to the deadline, and a restart builds the same lift again.
		ok(failed.size() == 1 and String(failed[0][0]) == "Missed the last exit", "a runner who only rides fails when the lamps run out: %s" % [failed])
		if not failed.is_empty():
			near(float(failed[0][1]), lift.deadline, 0.02, "at the deadline, on the level's clock")
		ok(bridge.lamps_lit == 0 and run.player_s < lift.pivot, "the last lamp is out and the rider never got onto the leaf (%.0f m)" % run.player_s)

		# A restart at the checkpoint rebuilds the same lift.
		failed.clear()
		_ride(run.place(section))
		ok(bridge.since < 0.0 and bridge.theta == 0.0 and bridge.lamps_lit == 5 and not bridge.boom_broken(2) and absf(bridge.leaf.global_transform.basis.z.y) < 0.0001,
			"after the restart the leaf is down again, the lamps lit, the booms whole")
		guard = 0
		while bridge.since < 8.0 and guard < 2400:
			await physics_frame
			run.tick(player, TICK)
			guard += 1
		ok(not first.is_empty() and JSON.stringify(first) == JSON.stringify(_stations(run)), "and the same trucks park at the same stations: %s" % [_stations(run)])

	# The gate is a plane: a runner in the air over it has finished.
	var top: Vehicle = null
	for id: String in run.bodies:
		var body := run.body_of(id)
		if body != null and run.sim.find(id).has("stationed") and run.def.lane_at(body.side) == 3 and (top == null or body.s > top.s):
			top = body
	ok(top != null and top.s > lift.pivot + 25.0, "the lead truck stands at the top of the leaf")
	if top != null:
		var fwd := -top.global_transform.basis.z
		player = lab.spawn_player(top.global_transform * Vector3(0.0, 3.6, -1.4), 0.0, Vector3(fwd.x, 0.0, fwd.z).normalized() * 10.0 + Vector3.UP * 9.0)
		player.kill_height = -1000.0
		guard = 0
		while finished.is_empty() and failed.is_empty() and guard < 400:
			await physics_frame
			run.tick(player, TICK)
			guard += 1
		ok(finished.size() == 1 and not bool(finished[0][0]) and float(finished[0][1]) > run.road.path.point(lift.gate).y,
			"jumping from its roof through the gate finishes the level in the air (%s)" % [finished])
	lab.release_all()
	done()

func _ride(start: Vehicle) -> void:
	player = lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0

## The fronts of the vehicles parked for the bridge on the plan, per lane, front to back.
func _parked(sim: LevelSim, def: LevelDef) -> Dictionary:
	var rows := {}
	for v: Dictionary in sim.vehicles:
		if not v.has("stationed"):
			continue
		var lane := def.lane_at(float(v.side))
		if not rows.has(lane):
			rows[lane] = []
		(rows[lane] as Array).append(snappedf(float(v.s) + float(v.half), 0.01))
	for lane: int in rows:
		(rows[lane] as Array).sort()
		(rows[lane] as Array).reverse()
	return rows

func _places(sim: LevelSim) -> Dictionary:
	var out := {}
	for v: Dictionary in sim.vehicles:
		if v.has("stationed"):
			out[String(v.id)] = [snappedf(float(v.s), 0.001), float(v.v)]
	return out

## Which plan vehicle parks at which station in the running game.
func _stations(p_run: LevelRun) -> Dictionary:
	var out := {}
	var ids: Array = []
	for v: Dictionary in p_run.sim.vehicles:
		if String(v.get("lift", "")) == "park":
			ids.append(String(v.id))
	ids.sort()
	for id: String in ids:
		out[id] = snappedf(float(p_run.sim.find(id).station), 0.01)
	return out
