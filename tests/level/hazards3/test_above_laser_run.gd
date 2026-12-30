## hazards from above: the laser in the running game (LevelRun,
## physical bodies, laser.gd) on the above-road fixture. A runner stands still
## on the start van, which drives through the beam while it is on:
##   - pulse and sweep (beam 4.0-4.4 m, the van's roof 3.2 m): the beam kills
##     them ("laser") as it meets them, at the plan's meeting time; the beam
##     shows only while the plan says on, the aim line only while it charges;
##     a sweep's pivot turns as LevelAbove.sweep_angle says; two restarts
##     replay the death at the same moment;
##   - high (5.2-5.6 m): it passes over their head, they ride on alive;
##   - cut (2.6-3.0 m): the van's body gets the plan's hazard lights before,
##     is a wreck from the cut, shows the lit cut, and the runner on its roof
##     is thrown off at the cut.
## The art model (hz_sweep_laser) is fitted: its beam is the one that shows.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/above_road.gd")
const TICK := 1.0 / 120.0
const START := "start.start#0"

var lab: Lab

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	lab = Lab.make(self)
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	for v: String in ["pulse", "sweep"]:
		var run := _make(v)
		var a := await _stand(run, v + " start")
		var b := await _stand(run, v + " restart")
		ok(String(a.died) == "laser" and absf(float(a.death_t) - meet) < 0.6, "%s: the beam kills the still rider ('%s') as the van meets it: %.2f s (meets %.2f s)" % [v, a.died, a.death_t, meet])
		ok(String(b.died) == "laser" and absf(float(a.death_t) - float(b.death_t)) < 0.02, "%s: a restart replays it: %.3f / %.3f s" % [v, a.death_t, b.death_t])
		ok(int(a.beam_wrong) == 0 and int(a.beam_on) > 0, "%s: the beam shows exactly while the plan says on (%d ticks on, %d wrong)" % [v, a.beam_on, a.beam_wrong])
		ok(int(a.aim_seen) > 0 and int(a.aim_wrong) == 0, "%s: the aim line flickers only while it charges (%d ticks shown, %d wrong)" % [v, a.aim_seen, a.aim_wrong])
		ok(bool(a.art), "%s: the art model's beam is the beam" % v)
		if v == "sweep":
			ok(float(a.turn_err) < 0.001 and float(a.turn_max) > 0.3, "sweep: the pivot turns as the plan's angle (worst %.4f rad, widest %.2f rad)" % [a.turn_err, a.turn_max])
		run.queue_free()
		await physics_frame
	var high := _make("high")
	var h := await _stand(high, "high")
	ok(String(h.died) == "" and float(h.end_t) > meet + 1.0, "high: the beam passes over the rider's head; alive at %.2f s" % float(h.end_t))
	high.queue_free()
	await physics_frame
	var cut_run := _make("cut")
	var c := await _stand(cut_run, "cut")
	ok(bool(c.lights) and float(c.doomed) > 0.0, "cut: the van shows hazard lights before the cut; doomed at %.2f s" % float(c.doomed))
	ok(bool(c.wreck) and bool(c.cut_mark), "cut: the van is a wreck from the cut and shows the lit cut")
	ok(bool(c.thrown), "cut: the runner on its roof is thrown off at the cut")
	cut_run.queue_free()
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
	var m := {"died": "", "death_t": NAN, "end_t": 0.0, "beam_on": 0, "beam_wrong": 0, "aim_seen": 0, "aim_wrong": 0, "turn_err": 0.0, "turn_max": 0.0,
		"lights": false, "doomed": 0.0, "wreck": false, "cut_mark": false, "thrown": false, "art": false}
	if start == null:
		ok(false, "%s: a start vehicle" % where)
		return m
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	player.thrown.connect(func(_by: Object, _speed: float) -> void: m.thrown = true)
	var hz := run.hazards.call("hazard", run.plan.hazards[0].id) as Hazard
	m.art = hz.find_child("Art", false, false) != null and String(hz.get("beam").name) == "beam_sweep"
	var body := run.body_of(START)
	var ticks := 0
	while ticks < 120 * 18:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		var st := run.sim.hazard_state(hz.data, run.clock)
		var beam := hz.get("beam") as Node3D
		if beam.visible:
			m.beam_on = int(m.beam_on) + 1
		if beam.visible != (st == "active"):
			m.beam_wrong = int(m.beam_wrong) + 1
		var aim := hz.get("aim") as Node3D
		if aim.visible:
			m.aim_seen = int(m.aim_seen) + 1
			if st != "warn":
				m.aim_wrong = int(m.aim_wrong) + 1
		if st == "active" and float(hz.get("dir")) != 0.0:
			var want := float(hz.get("dir")) * LevelAbove.sweep_angle(hz.data, run.hazard_clock)
			var piv := hz.get("pivot") as Node3D
			m.turn_err = maxf(float(m.turn_err), absf(piv.rotation.y - want))
			m.turn_max = maxf(float(m.turn_max), absf(piv.rotation.y))
		if is_instance_valid(body):
			m.lights = bool(m.lights) or body.find_child("HazardLights", false, false) != null
			if body.has_meta("doomed"):
				m.doomed = float(body.get_meta("doomed"))
			m.wreck = bool(m.wreck) or body.is_wreck
			m.cut_mark = bool(m.cut_mark) or body.find_child("LaserCut", false, false) != null
		if not player.alive:
			m.died = String(player.get("death_reason")) if player.get("death_reason") != null else "?"
			m.death_t = run.clock
			break
		m.end_t = run.clock
		if run.clock > (FIXTURE.AT - 40.0) / FIXTURE.SPEED + 2.5:
			break
	print("STAND %s: %s" % [where, m])
	player.queue_free()
	return m
