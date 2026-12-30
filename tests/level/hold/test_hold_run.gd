## leave after the hold in the running game (LevelRun,
## physical bodies, LevelHold's game side) on the hold fixture
## (fixtures/hold_road.gd). A runner stands still on the start van:
##   - roof time adds up only while they stand on it; at the hold (4.5 s on
##     Standard) the plan logs the signal, the body is warned (horn), shows
##     the level's hazard lights (their "doomed" mark is the leave time) and
##     the lit strip; LEAVE_SIGNAL s later the move starts;
##   - the default move swerves off to the right: the body leaves the road
##     over its edge and falls, the plan's vehicle is gone, and the runner
##     falls with it far enough that kill_depth ends the attempt;
##   - nothing else is wrecked and no other body leaves its lane;
##   - a restart is identical: the formation has no roof time and no order,
##     and two restarts replay signal, move and the fall the same way.
## Then each other mode once (brake, tip, exit, road_end): its move, its plan
## end and what it does to the runner and to the driver behind.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hold/fixtures/hold_road.gd")
const TICK := 1.0 / 120.0
const START := "start.start#0"

var lab: Lab

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	lab = Lab.make(self)
	var run := _make("")
	var a := await _stand(run, "the level start")
	_report_swerve(a, run)
	var b := await _stand(run, "a restart (1)")
	var c := await _stand(run, "a restart (2)")
	ok(not b.is_empty() and not c.is_empty() and absf(float(b.signal_t) - float(c.signal_t)) < 0.001 and absf(float(b.leave_t) - float(c.leave_t)) < 0.001
		and absf(float(b.leave_s) - float(c.leave_s)) < 0.05 and absf(float(b.gone_t) - float(c.gone_t)) < 0.15 and absf(float(a.signal_t) - float(b.signal_t)) < 0.001,
		"a restart replays the hold identically: signal %.2f/%.2f s, move %.2f/%.2f s at %.2f/%.2f m, gone %.2f/%.2f s" % [
			b.signal_t, c.signal_t, b.leave_t, c.leave_t, b.leave_s, c.leave_s, b.gone_t, c.gone_t])
	run.queue_free()
	for mode: String in ["brake", "tip", "exit", "road_end"]:
		var r := _make(mode)
		var m := await _stand(r, mode)
		_report_mode(mode, m, r)
		r.queue_free()
		await physics_frame
	lab.release_all()
	done()

func _make(variant: String) -> LevelRun:
	var run := LevelRun.create(FIXTURE.make(variant))
	ok(run.problems.is_empty(), "'%s': the fixture loads: %s" % [variant, run.problems])
	root.add_child(run)
	run.build()
	return run

## Place the level start, stand a runner on the start van and do nothing.
func _stand(run: LevelRun, where: String) -> Dictionary:
	await physics_frame
	var start := run.place(0)
	if start == null:
		ok(false, "%s: a start vehicle" % where)
		return {}
	var v0 := run.sim.find(START)
	ok(not v0.has(LevelHold.ROOF) and not v0.has(LevelHold.ORDER), "%s: the placed formation has no roof time and no order" % where)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var m := {"signal_t": NAN, "leave_t": NAN, "leave_s": NAN, "gone_t": NAN, "gone_why": "", "warned": 0, "warned_t": NAN, "lights": false, "strip": false,
		"doomed": NAN, "roof_at_signal": NAN, "off_road_t": NAN, "fell": NAN, "others_wrecked": [], "worst_lane": 0.0, "worst_id": "", "wreck": false,
		"stood": NAN, "thrown": false, "failed": "", "side_max": 0.0, "follow_gap": INF, "follow_wreck": false, "roof_until": NAN, "on_at_move": false}
	var failed := func(reason: String) -> void: m.failed = reason
	run.failed.connect(failed)
	var body := run.body_of(START)
	body.warned.connect(func(_v: Vehicle) -> void:
		m.warned = int(m.warned) + 1
		m.warned_t = run.sim.time)
	player.thrown.connect(func(_by: Object, _speed: float) -> void: m.thrown = true)
	var road := run.road
	var seen := run.sim.log.size()
	var ticks := 0
	while ticks < 120 * 16:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		for i in range(seen, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			if String(e.id) != START:
				continue
			match String(e.what):
				"signal":
					m.signal_t = float(e.t)
					m.roof_at_signal = float(run.sim.find(START).get(LevelHold.ROOF, NAN))
					m.roof_until = float(run.sim.find(START).get(LevelHold.ROOF_UNTIL, NAN))
				"leave":
					m.leave_t = float(e.t)
					m.leave_s = body.s if is_instance_valid(body) else NAN
					m.on_at_move = is_instance_valid(body) and player.ground == body
				"gone":
					m.gone_t = float(e.t)
					m.gone_why = String(e.why)
		seen = run.sim.log.size()
		if is_instance_valid(body):
			m.lights = bool(m.lights) or body.find_child("HazardLights", false, false) != null
			m.strip = bool(m.strip) or body.find_child("SlideStrip", false, false) != null
			if body.has_meta("doomed"):
				m.doomed = float(body.get_meta("doomed"))
			m.wreck = bool(m.wreck) or body.is_wreck
			m.side_max = maxf(float(m.side_max), body.side)
			if not is_nan(float(m.leave_t)) and is_nan(float(m.off_road_t)) and body.side - body.hull.aabb.size.x * 0.5 > road.half_width():
				m.off_road_t = run.clock
			if body.is_wreck and absf(body.speed) < LevelHold.STAND and is_nan(float(m.stood)):
				m.stood = run.clock
		var drop := road.path.point(player_s(run, player)).y - player.global_position.y
		if drop > run.kill_depth and is_nan(float(m.fell)):
			m.fell = run.clock
		for vid: String in run.bodies:
			if vid == START:
				continue
			var o := run.body_of(vid)
			if o == null or o.has_meta("fixture"):
				continue
			if o.is_wreck and not (m.others_wrecked as Array).has(vid):
				(m.others_wrecked as Array).append(vid)
			if vid.begins_with("follow"):
				var me := run.body_of(START)
				if me != null:
					m.follow_gap = minf(float(m.follow_gap), me.s - me.half_length - o.s - o.half_length)
				m.follow_wreck = bool(m.follow_wreck) or o.is_wreck
			else:
				var err := absf(o.side - run.plan.lane_offset(float(run.def.lane_at(o.lane_offset))))
				if err > float(m.worst_lane):
					m.worst_lane = err
					m.worst_id = "%s at %.0f m" % [vid, o.s]
		if not is_nan(float(m.leave_t)) and run.clock > float(m.leave_t) + 6.0:
			break
	run.failed.disconnect(failed)
	print("STAND %s: %s" % [where, m])
	player.queue_free()
	return m

func player_s(run: LevelRun, player: Player) -> float:
	return run.road.track_s(player.global_position, run.player_s)

func _report_swerve(m: Dictionary, run: LevelRun) -> void:
	var hold := float(LevelCatalog.HOLD_TIME.standard)
	near(float(m.signal_t), hold, 0.15, "the start van signals at the hold (plan time; the runner stood on it from 0)")
	near(float(m.roof_at_signal), hold, 0.11, "its roof time at the signal is the hold")
	ok(int(m.warned) == 1 and absf(float(m.warned_t) - float(m.signal_t)) < 0.15, "its body is warned once, at the signal (the horn): %d at %.2f s" % [m.warned, m.warned_t])
	ok(bool(m.lights) and bool(m.strip), "it flashes the hazard lights and carries the lit strip (lights %s, strip %s)" % [m.lights, m.strip])
	near(float(m.doomed), hold + LevelCatalog.LEAVE_SIGNAL, 0.11, "the lights' doomed mark (what the bot reads) is the leave time")
	near(float(m.roof_until), hold + LevelCatalog.LEAVE_SIGNAL, 0.11, "the plan's roof_until is the leave time")
	near(float(m.leave_t), hold + LevelCatalog.LEAVE_SIGNAL, 0.15, "the move starts %s s after the signal" % LevelCatalog.LEAVE_SIGNAL)
	ok(bool(m.on_at_move), "the runner still stood on it when it moved")
	ok(not is_nan(float(m.off_road_t)) and float(m.off_road_t) - float(m.leave_t) < 3.5, "its body is wholly past the right edge %.2f s after the move" % (float(m.off_road_t) - float(m.leave_t)))
	ok(String(m.gone_why).begins_with("swerved off the road") and float(m.gone_t) - float(m.leave_t) < 3.5, "the plan's van is gone: %s at %.2f s" % [m.gone_why, m.gone_t])
	ok(not is_nan(float(m.fell)), "the runner falls with it below the kill depth (%.2f s)" % float(m.fell))
	ok((m.others_wrecked as Array).is_empty(), "no other vehicle is wrecked: %s" % [m.others_wrecked])
	ok(float(m.worst_lane) < 0.6, "no other body leaves its lane (worst %.2f m: %s)" % [m.worst_lane, m.worst_id])

func _report_mode(mode: String, m: Dictionary, run: LevelRun) -> void:
	var leave := float(LevelCatalog.HOLD_TIME.standard) + LevelCatalog.LEAVE_SIGNAL
	near(float(m.leave_t), leave, 0.15, "%s: the move starts at the hold and the signal" % mode)
	ok(bool(m.lights) and bool(m.strip) and int(m.warned) == 1, "%s: warned once, lights and strip" % mode)
	match mode:
		"brake":
			ok(bool(m.wreck) and not is_nan(float(m.stood)), "brake: the van brakes to a stand and is a wreck (stood at %.2f s)" % float(m.stood))
			ok(bool(m.thrown), "brake: the runner on it is thrown off when it stands")
			ok(not bool(m.follow_wreck) and float(m.follow_gap) > 0.5, "brake: the van behind stops short of it (closest %.2f m) and is no wreck" % float(m.follow_gap))
		"tip":
			ok(bool(m.wreck), "tip: the van tips over and is a wreck")
			ok(bool(m.thrown), "tip: the runner on it is thrown off")
			ok(not bool(m.follow_wreck) and float(m.follow_gap) > 0.5, "tip: the van behind stops short of it (closest %.2f m)" % float(m.follow_gap))
		"exit":
			ok(float(m.side_max) > run.plan.lane_offset(3.0) + 3.0, "exit: its body moves out to the exit lane (side %.2f m)" % float(m.side_max))
			ok(String(m.gone_why).begins_with("left by exit ex") or String(m.failed) != "", "exit: it leaves by the exit (%s), carrying the runner off (%s)" % [m.gone_why, m.failed])
		"road_end":
			ok(String(m.gone_why).begins_with("fell into gap"), "road_end: it drives off the road end (%s)" % m.gone_why)
			ok(not is_nan(float(m.fell)), "road_end: the runner falls with it")
	ok((m.others_wrecked as Array).is_empty() or mode == "brake" or mode == "tip", "%s: no other vehicle wrecked: %s" % [mode, m.others_wrecked])
