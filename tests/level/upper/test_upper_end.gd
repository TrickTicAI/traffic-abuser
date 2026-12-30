## a held body on an upper road meets the plan's outcome at the
## road's end (fixtures_upper_end.gd). Before, LevelSim.step skipped
## _on_upper for a vehicle the game holds and LevelRun._read_bodies copies
## only its place, so the plan's vehicle never left (no `leaving`, never
## `off` or gone) and a runner rode it on past the road's authored end to
## the finish (Clock In, validation receipt 6031f6332685492e92686ccb0e8ef339).
## Now: the live plan (no body) loses a rider at the end; in the running game
## the held vehicle is marked leaving and off once its body passes the end,
## and when the plan drops it (LevelSim.UPPER_GONE past the end, as it drops
## an unheld one) a runner still on it is carried off (the run fails with
## "exit", LevelRun's way for a vehicle that leaves the level under the
## runner), never finishing. (The game is the more lenient of the two between
## the end and UPPER_GONE past it: Double Decker's finish is 15 m past its
## express road's end and its bot runs cross it on the express.) Played at the shipped preset;
## counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/upper/fixtures_upper_end.gd")
const TICK := 1.0 / 120.0
const VAN := "pier_van#0"

func _initialize() -> void:
	await process_frame
	var def: LevelDef = FIXTURE.make()
	ok(LevelBuilder.problems(def).is_empty(), "the fixture builds clean: %s" % [LevelBuilder.problems(def)])
	var end := LevelTuning.along(FIXTURE.UPPER_TO)
	var plan := LevelPlan.make(def)
	var idle := LevelRoutes.search(plan.live_trace(), VAN, 0.0, LevelRoutes.idle(0))
	ok(not bool(idle.finished) and String(idle.end).contains("left with the pier road"), "the plan: a rider who stays on the van is lost at the road's end: %s" % idle.end)
	var lab := Lab.make(self)
	var run := LevelRun.create(def)
	root.add_child(run)
	run.build()
	await physics_frame
	var start := run.place(0)
	ok(start != null and run.body_of(VAN) == start, "the runner starts on the upper van's body")
	if start == null:
		done()
		return
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var got := {"failed": "", "finished": false}
	run.failed.connect(func(why: String) -> void: got.failed = why)
	run.finished.connect(func(_s: float) -> void: got.finished = true)
	var past_t := NAN
	var gone_t := NAN
	var held_leaving := false
	var held_off := false
	var failed_t := NAN
	var ticks := 0
	while ticks < 120 * 40 and String(got.failed) == "" and not bool(got.finished):
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		var v := run.sim.find(VAN)
		if not v.is_empty() and v.has("held") and float(v.s) > end:
			if is_nan(past_t):
				past_t = run.clock
			held_leaving = held_leaving or v.has("leaving")
			held_off = held_off or bool(v.off)
		if v.is_empty() and not is_nan(past_t) and is_nan(gone_t):
			gone_t = run.clock
	var failed := String(got.failed)
	if failed != "":
		failed_t = run.clock
	print("UPPER_END past the end at %.2f s, gone from the plan at %.2f s, failed '%s' at %.2f s, leaving %s, off %s" % [past_t, gone_t, failed, failed_t, held_leaving, held_off])
	ok(not is_nan(past_t), "the held van's body passes the upper road's end (%.0f m)" % end)
	ok(held_leaving and held_off, "and the plan marks the held vehicle leaving and off the main road's reach (leaving %s, off %s)" % [held_leaving, held_off])
	ok(not is_nan(gone_t) and float(gone_t) - float(past_t) <= LevelSim.UPPER_GONE / LevelTuning.along(18.0) + 1.0, "the plan drops it %.2f s after the end (UPPER_GONE past it)" % (float(gone_t) - float(past_t)))
	ok(failed == "exit" and float(failed_t) - float(gone_t) <= 0.1, "the runner still on it is carried off then: failed '%s' %.2f s after the plan dropped it" % [failed, float(failed_t) - float(gone_t)])
	ok(not bool(got.finished), "and never finishes")
	lab.release_all()
	done()
