## Exercise the level authoring path, Jolt contacts and reach geometry together.
extends "res://tests/level/check.gd"

const TRACK := "res://tests/level/fixtures/fleet_lab.gd"

func _initialize() -> void:
	await process_frame
	var lab := Lab.make(self)
	var run := LevelRun.create(TRACK)
	ok(run.problems.is_empty(), "the fleet fixture builds: %s" % [run.problems])
	if not run.problems.is_empty():
		run.free()
		done()
		return
	root.add_child(run)
	run.build()
	var start := run.place(0)
	ok(start != null and start == run.body_of("start.start#0"), "the crane is a valid starting vehicle")
	# Drop onto each moving roof from above. The expected heights are local
	# to the suspension, including the two slopes on the ramp.
	run.begin()
	for sample in [
		["start.start", "crane_truck", 0.54, 0.0, 3.6],
		["saloon", "bus", 0.0, 4.0, 3.1],
		["saloon", "bus", 0.0, -1.6, 3.39],
		["saloon", "bus", 0.0, 1.9, 3.44],
		["wedge", "ramp", 0.0, 4.05, 1.85],
		["wedge", "ramp", 0.0, -3.58, 3.96],
		["tipper", "dump_truck", 0.0, -3.0, 3.1],
		["train", "double", 0.0, -4.0, 4.0],
		["train", "double", 0.0, 7.0, 4.0],
	]:
		var body := run.body_of(sample[0] + "#0")
		ok(body != null and body.kind == sample[1] and body.visual != null, "%s spawned with its model" % sample[0])
		if body == null:
			continue
		var point := Vector3(sample[2], sample[4], sample[3])
		if body == start:
			point = body.stand_point()
			near(point.y, 3.6, 0.001, "the rider starts on the boom, clear of the cab")
		near(body.hull.top_height(point.x, point.z), sample[4], 0.01, "%s hull height" % body.kind)
		var player := lab.spawn_player(body.global_transform * (point + Vector3.UP * 0.5), 0, body.linear_velocity)
		for i in 48:
			await physics_frame
			run.tick(player, Lab.TICK)
		ok(player.alive and player.ground == body and body.speed > 12.0, "%s catches and carries the runner" % body.kind)
		near(body.to_local(player.global_position).y, sample[4], 0.13, "%s standing height" % body.kind)
	var crane := {"kind": "crane_truck", "s": 30.0, "side": 0.0, "v": 18.0}
	var van := {"kind": "van", "s": 30.0, "side": 3.6, "v": 18.0}
	var step := LevelReach.transfer(crane, van, 10.0, false)
	ok(step.ok and is_equal_approx(step.la, 1.08), "reach uses the right edge of the boom with 30 cm margin")
	crane.on = true
	near(LevelCrossing.rects(crane)[0].l0, -1.38, 0.001, "an oncoming boom is mirrored")
	crane[LevelCrossing.KEY] = "across"
	crane.vs = 18.0
	near(LevelCrossing.rects(crane)[0].s0, 28.62, 0.001, "the right of a crossing boom faces the start")
	ok(not is_finite(Hull.of("double").top_height(0, 1.4)), "the hitch gap is open")
	await lab.clear()
	run.free()
	done()
