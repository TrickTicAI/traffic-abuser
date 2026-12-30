## A level in the running game: the road is built, plan traffic becomes
## physical trucks near the runner, events act on them, and a checkpoint
## restart rebuilds its formation from the definition. Reads state only.
extends "res://tests/level/check.gd"

const TICK := 1.0 / 120.0

var run: LevelRun
var lab: Lab
var player: Player

func _initialize() -> void:
	await process_frame
	lab = Lab.make(self)
	run = LevelRun.create("res://tests/level/fixtures/sample_level.gd")
	ok(run.problems.is_empty() and run.id == "fixture-sample", "the sample level loads as a course: %s" % [run.problems])
	ok(LevelRun.create("res://tests/level/fixtures/bad_level.gd").problems.size() > 3, "a level with problems is reported, not played")
	root.add_child(run)
	run.build()
	ok(run.road != null and run.road.lanes == 3 and absf(run.finish_s - 860.0) < 0.001, "the road and the finish come from the definition")

	var began := Engine.get_physics_frames()
	var start := run.place(0)
	ok(start != null and start.get_meta("plan_id") == "start.start#0", "place(0) returns the start vehicle")
	near(start.s, 36.5, 0.01, "its front is on the start line")
	ok(run.bodies.size() >= 10 and run.bodies.size() <= 80, "traffic near the runner is physical, inside the budget of 80: %d" % run.bodies.size())
	ok(run.sim.vehicles.size() > run.bodies.size(), "the rest stays on the plan's rails: %d of %d" % [run.bodies.size(), run.sim.vehicles.size()])
	var far := false
	for id: String in run.bodies:
		far = far or absf((run.bodies[id] as Vehicle).s - 40.0) > LevelRun.FAR_AHEAD
	ok(not far, "nothing physical is out of the runner's range")

	_stand_on(start)
	# Before the first input nothing moves on the plan clock.
	await _ticks(30)
	near(run.plan_time, 0.0, 0.0001, "the plan clock waits for begin()")
	var s_begin := start.s          # the game holds the physics still until the first input; this test does not
	run.begin()
	await _ticks(600)
	near(run.plan_time, 5.0, 0.11, "the plan clock runs with the game: 600 ticks are 5 s")
	ok(player.alive and player.ground == start, "a runner who does nothing rides the start vehicle")
	var worst_speed := 0.0
	var wrecks := 0
	for v: Dictionary in run.sim.vehicles:
		if not v.has("held"):
			continue
		var body := run.bodies[v.id] as Vehicle
		if body.is_wreck:
			wrecks += 1
		else:
			worst_speed = maxf(worst_speed, absf(body.speed - float(v.cruise)))
	ok(wrecks == 0, "five seconds of plain driving wreck nothing")
	ok(worst_speed < 1.5, "physical vehicles drive at the speed the plan orders (worst %.2f m/s off)" % worst_speed)
	near(start.s, s_begin + 20.0 * 5.0, 3.0, "the start vehicle is where its speed puts it")
	var mid1 := run.bodies.get("mid#1", null) as Vehicle
	var mid2 := run.bodies.get("mid#2", null) as Vehicle
	ok(mid1 != null and mid2 != null and absf((mid1.s - mid2.s) - 20.0) < 1.5, "a convoy keeps the gap it was written with")

	# The runner passes 250 m: the event wrecks the front van of the middle lane, for real.
	var guard := 0
	while run.player_s < 262.0 and guard < 3000:
		await _ticks(10)
		guard += 10
	var mid0 := run.bodies.get("mid#0", null) as Vehicle
	ok(mid0 != null and mid0.has_meta("doomed") and not mid0.is_wreck and mid0.has_node("HazardLights"),
		"the spill event first puts the physical van's hazard lights on (runner at %.0f m)" % run.player_s)
	while run.player_s < 282.0 and guard < 3000:
		await _ticks(10)
		guard += 10
	ok(mid0 != null and mid0.is_wreck, "and 1.2 s later wrecks it (runner at %.0f m)" % run.player_s)
	ok(run.sim.find("mid#0").wreck == true, "and the plan knows it")

	# Checkpoint: passing 450 m is remembered; a restart there is the authored formation.
	var reached: Array = []
	run.checkpoint_reached.connect(func(i: int, t: float) -> void: reached.append([i, t]))
	player.free()
	player = lab.spawn_player(run.road.frame(455.0, 3.6).origin + Vector3(0.0, 9.0, 0.0), 0.0, Vector3.ZERO)
	await _ticks(2)
	ok(reached.size() == 1 and reached[0][0] == 1 and run.restart_section == 1, "passing the checkpoint line is recorded once")
	began = Engine.get_physics_frames()
	var again := run.place(run.restart_section)
	ok(Engine.get_physics_frames() - began == 0, "a restart rebuilds the formation within the tick")
	ok(again != null and again.get_meta("plan_id") == "mid.start#0" and absf(again.s - 446.5) < 0.01 and again.lane == 0,
		"the restart puts the checkpoint's start vehicle on its line")
	near(run.plan_time, 18.0, 0.051, "and the plan clock at the section's time")
	var first := _places()
	again = run.place(1)
	ok(JSON.stringify(first) == JSON.stringify(_places()), "the formation is the same every time")
	ok(run.sim.find("mid#0").wreck == true, "what earlier events did is part of it (the van wrecked at 250 m)")
	_stand_on(again)
	await _ticks(240)
	ok(player.alive and player.ground == again, "the restarted runner stands on the start vehicle while the world runs at once")
	near(run.plan_time, 20.0, 0.11, "a checkpoint restart does not wait for an input")

	# The finish.
	var finished: Array = []
	run.finished.connect(func(t: float) -> void: finished.append(t))
	player.free()
	player = lab.spawn_player(run.road.frame(861.0, 0.0).origin + Vector3(0.0, 12.0, 0.0), 0.0, Vector3.ZERO)
	await _ticks(2)
	ok(finished.size() == 1, "crossing the finish line alive, in the air, finishes the level")
	ok(is_equal_approx(player.coyote_time, float(LevelCatalog.DIFFICULTY.standard.coyote)) and player.free_saves == 0,
		"Rush Hour gives the runner the standard coyote time and no free save")

	# Easy: a longer coyote time and one free save a section, on the runner itself.
	player.free()
	run.free()
	run = LevelRun.create("res://tests/level/fixtures/sample_level.gd", "easy")
	root.add_child(run)
	run.build()
	_stand_on(run.place(0))
	run.begin()
	await _ticks(3)
	near(player.coyote_time, float(LevelCatalog.DIFFICULTY.easy.coyote), 0.001, "Sunday Driver lengthens the runner's coyote time")
	ok(player.free_saves == 1, "and gives one free save")
	var saves: Array = []
	player.saved.connect(func(why: String) -> void: saves.append(why))
	player.die("test touch")
	await _ticks(3)
	ok(player.alive and player.free_saves == 0 and saves == ["test touch"], "the first deadly touch is saved, not a death")
	_stand_on(run.place(0))
	run.begin()
	await _ticks(2)
	ok(player.free_saves == 1, "a restart gives the save back")
	lab.release_all()
	done()

func _stand_on(v: Vehicle) -> void:
	if player != null and is_instance_valid(player):
		player.free()
	var top: Dictionary = v.hull.tops[0]
	var local := Vector3(0.0, float(top.y0) + 0.01, (float(top.z0) + float(top.z1)) * 0.5)
	player = lab.spawn_player(v.global_transform * local, run.road.path.heading(v.s), v.linear_velocity)
	player.kill_height = -1000.0

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		run.tick(player, TICK)

func _places() -> Array:
	var out: Array = []
	for v: Dictionary in run.sim.vehicles:
		out.append([v.id, snappedf(float(v.s), 0.001), v.lane, v.wreck])
	out.sort_custom(func(a: Array, b: Array) -> bool: return String(a[0]) < String(b[0]))
	return out
