## sideways moves in the running game (LevelRun, physical
## bodies, LevelSideways' game side), on the sideways fixture
## (fixtures/sideways_road.gd), riding the cluster's flatbed: the cutter's
## body shows its indicators and lit strip on its right side... no, on the
## side it moves to (left, into lane 2) at least 1 s before it moves, cuts in
## and is in lane 2 by the plan's time plus a driver's lag, never wrecked, and
## the signal goes when it is in; the off_map flatbed's body is warned and
## told to slide_wide() at the plan's times, leaves over the right edge within
## the clear time, falls and is freed; nobody is wrecked; a runner left on the
## off_map flatbed falls with it and dies. Played at the shipped movement
## preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/sideways/fixtures/sideways_road.gd")
const TICK := 1.0 / 120.0
const CUTTER := "c1_1#0"
const OFF_ONE := "c1_3#0"

var lab: Lab
var run: LevelRun

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	lab = Lab.make(self)
	run = LevelRun.create(FIXTURE.make())
	ok(run.problems.is_empty(), "the fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	await physics_frame
	await _ride()
	await _rider()
	lab.release_all()
	done()

func _ride() -> void:
	var start := run.place(0)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var l2 := run.plan.lane_offset(2.0)
	var l3 := run.plan.lane_offset(3.0)
	var m := {"sig_t": NAN, "sig_side": 0.0, "move_t": NAN, "in_t": NAN, "off_t": NAN, "plan_move": NAN, "plan_until": NAN,
		"plan_off": NAN, "plan_off_sig": NAN, "warned_t": NAN, "slid_t": NAN, "clear_t": NAN, "freed": NAN, "cut_wreck": false,
		"wrecks": [], "strip": false, "lamps_side": 0.0}
	var cutter: Vehicle = null
	var off_body: Vehicle = null
	var seen := run.sim.log.size()
	var ticks := 0
	while ticks < 120 * 35:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		for i in range(seen, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			if String(e.id) == CUTTER and String(e.what) == "move" and is_nan(float(m.plan_move)):
				m.plan_move = float(e.t)
				m.plan_until = float(e.until)
			if String(e.id) == OFF_ONE and String(e.what) == "signal":
				m.plan_off_sig = float(e.t)
			if String(e.id) == OFF_ONE and String(e.what) == "off_map":
				m.plan_off = float(e.t)
		seen = run.sim.log.size()
		var c := run.body_of(CUTTER)
		if c != null and c != cutter:
			cutter = c
		if cutter != null and is_instance_valid(cutter):
			var sig := cutter.find_child("SideSignal", false, false)
			if sig != null and is_nan(float(m.sig_t)):
				m.sig_t = run.clock
				var lamps_x := 0.0
				for lamp: Node in sig.get_children():
					lamps_x += signf((lamp as Node3D).position.x)
				m.lamps_side = lamps_x
				m.strip = cutter.find_child("SideStrip", false, false) != null
			if is_nan(float(m.move_t)) and absf(cutter.side - l3) > 0.2:
				m.move_t = run.clock
			if is_nan(float(m.in_t)) and absf(cutter.side - l2) < 0.4:
				m.in_t = run.clock
			if not is_nan(float(m.in_t)) and is_nan(float(m.off_t)) and sig == null:
				m.off_t = run.clock
			m.cut_wreck = bool(m.cut_wreck) or cutter.is_wreck
		var o := run.body_of(OFF_ONE)
		if o != null and o != off_body:
			off_body = o
			off_body.warned.connect(func(_v: Vehicle) -> void: m.warned_t = run.sim.time)
			off_body.slid.connect(func(_v: Vehicle) -> void: m.slid_t = run.sim.time)
		if off_body != null and is_instance_valid(off_body):
			if not is_nan(float(m.slid_t)) and is_nan(float(m.clear_t)) and _all_out(off_body):
				m.clear_t = run.clock - float(m.slid_t)
		elif not is_nan(float(m.slid_t)) and is_nan(float(m.freed)):       # (a freed body compares equal to null)
			m.freed = run.clock
		for vid: String in run.bodies:
			var b := run.body_of(vid)
			if b != null and b.is_wreck and not (m.wrecks as Array).has(vid):
				(m.wrecks as Array).append(vid)
		if not is_nan(float(m.freed)) and not is_nan(float(m.off_t)):
			break
	print("RIDE: %s" % [m])
	# The cut-in.
	ok(not is_nan(float(m.sig_t)) and float(m.lamps_side) < 0.0, "the cutter shows its indicators on its left, the side it moves to (lamp sides %+.0f)" % float(m.lamps_side))
	ok(bool(m.strip), "and the lit strip along that edge")
	ok(not is_nan(float(m.move_t)) and float(m.move_t) - float(m.sig_t) >= 1.0 - 0.05, "the signal shows %.2f s before the body moves (1 s on Standard)" % (float(m.move_t) - float(m.sig_t)))
	ok(not is_nan(float(m.in_t)) and float(m.in_t) <= float(m.plan_until) + 1.5, "its body is in lane 2 at %.2f s (the plan's %.2f s, a driver's lag allowed)" % [float(m.in_t), float(m.plan_until)])
	ok(not is_nan(float(m.off_t)), "the signal goes once it is in its lane (%.2f s)" % float(m.off_t))
	ok(not bool(m.cut_wreck), "the cutter is never a wreck")
	# The off_map.
	near(float(m.warned_t), float(m.plan_off_sig), 0.15, "the off_map body is warned at the plan's signal")
	near(float(m.slid_t), float(m.plan_off), 0.15, "and told to slide_wide() at the plan's leave time")
	ok(not is_nan(float(m.clear_t)) and float(m.clear_t) <= LevelSideways.OFF_CLEAR_TIME, "its whole hull is over the right edge within %.1f s (%.2f s)" % [LevelSideways.OFF_CLEAR_TIME, float(m.clear_t)])
	ok(not is_nan(float(m.freed)), "it falls and is freed (at %.1f s)" % float(m.freed))
	ok((m.wrecks as Array).is_empty(), "nobody is wrecked: %s" % [m.wrecks])

func _all_out(v: Vehicle) -> bool:
	var road := run.road
	var box := v.hull.aabb
	for x: float in [box.position.x, box.end.x]:
		for z: float in [box.position.z, box.end.z]:
			var w := v.global_transform * Vector3(x, box.position.y, z)
			if road.side_at(w, road.track_s(w, v.s)) <= road.right_edge():
				return false
	return true

## A runner left standing on the off_map flatbed falls with it.
func _rider() -> void:
	run.place(0)
	run.begin()
	var body := run.body_of(OFF_ONE)
	ok(body != null, "the off_map flatbed has a body at the start")
	if body == null:
		return
	await physics_frame
	var stand := body.stand_point()
	var player := lab.spawn_player(body.global_transform * (stand + Vector3.UP * 0.01), 0.0, body.velocity_at(body.global_transform * stand))
	var slid := NAN
	var ticks := 0
	while player.alive and ticks < 120 * 30:
		await physics_frame
		player.kill_height = run.road.path.point(run.player_s).y - run.kill_depth
		run.tick(player, TICK)
		ticks += 1
		if is_nan(slid) and is_instance_valid(body) and body.sliding:
			slid = run.clock
	ok(not is_nan(slid) and not player.alive and run.clock > slid,
		"a runner who stays on it goes off the map with it and dies in the fall %.1f s after it leaves: '%s'" % [run.clock - slid, player.death_reason])
