## hazards from above: the drop and the wrecking ball in the
## running game (LevelRun, physical bodies, drop.gd and wrecking_ball.gd) on
## the above-road fixture. A runner stands still on the start van:
##   - drop (a container over L2) and girder (across L1-L2): the load hangs
##     from its crane, its shadow and lamps show in the warning, it falls and
##     kills them ("crushed") at the plan's landing; the landed load is there
##     and solid after it; a restart replays the death at the same moment;
##   - ball: the crane art's swing turns as the plan's pendulum, its shadow
##     lies under the ball, the ball throws the rider off at the plan's knock
##     and the van's body is pushed over a lane (the plan's knock).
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
	for v: String in ["drop", "girder"]:
		var run := _make(v)
		var a := await _stand(run, v + " start")
		var b := await _stand(run, v + " restart")
		ok(String(a.died) == "crushed" and absf(float(a.death_t) - (meet + 0.2)) < 0.35, "%s: the load falls on the still rider ('%s') at %.2f s (lands %.2f s)" % [v, a.died, a.death_t, meet + 0.2])
		ok(String(b.died) == "crushed" and absf(float(a.death_t) - float(b.death_t)) < 0.02, "%s: a restart replays it: %.3f / %.3f s" % [v, a.death_t, b.death_t])
		ok(bool(a.art), "%s: the load's art is used, and the side crane's rig (%s)" % [v, a.art_note])
		ok(int(a.hang) > 0 and int(a.shadow) > 0 and int(a.lamps) > 0, "%s: it hangs (%d ticks), its shadow (%d) and lamps (%d) show in the warning" % [v, a.hang, a.shadow, a.lamps])
		ok(int(a.shadow_early) == 0, "%s: no shadow before the warning" % v)
		ok(bool(a.solid), "%s: the landed load is there and solid after it lands" % v)
		run.queue_free()
		await physics_frame
	var ball := _make("ball")
	var c := await _stand(ball, "ball")
	var c2 := await _stand(ball, "ball restart")
	ok(bool(c.thrown) and absf(float(c.thrown_t) - meet) < 0.5, "ball: it throws the still rider off as it meets the van: %.2f s (meets %.2f s)" % [float(c.thrown_t), meet])
	ok(bool(c2.thrown) and absf(float(c.thrown_t) - float(c2.thrown_t)) < 0.02, "ball: a restart replays it: %.3f / %.3f s" % [float(c.thrown_t), float(c2.thrown_t)])
	ok(bool(c.art), "ball: the crane art is used (%s)" % c.art_note)
	ok(float(c.swing_err) < 0.001 and float(c.swing_max) > 0.3, "ball: the swing turns as the plan's pendulum (worst %.4f rad, widest %.2f rad)" % [c.swing_err, c.swing_max])
	ok(float(c.shadow_err) < 0.01, "ball: its shadow lies under the ball (worst %.3f m)" % float(c.shadow_err))
	ok(absf(float(c.side_after) - float(c.side_before)) > 2.5, "ball: the van's body is knocked a lane over (side %.1f m to %.1f m)" % [c.side_before, c.side_after])
	ball.queue_free()
	lab.release_all()
	done()

func _make(variant: String) -> LevelRun:
	var run := LevelRun.create(FIXTURE.make(variant))
	ok(run.problems.is_empty(), "'%s': the fixture loads: %s" % [variant, run.problems])
	root.add_child(run)
	run.build()
	return run

func _stand(run: LevelRun, where: String) -> Dictionary:
	await physics_frame
	var start := run.place(0)
	var m := {"died": "", "death_t": NAN, "thrown": false, "thrown_t": NAN, "art": false, "art_note": "", "hang": 0, "shadow": 0, "shadow_early": 0, "lamps": 0,
		"solid": false, "swing_err": 0.0, "swing_max": 0.0, "shadow_err": 0.0, "side_before": NAN, "side_after": NAN}
	if start == null:
		ok(false, "%s: a start vehicle" % where)
		return m
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	player.thrown.connect(func(_by: Object, _speed: float) -> void:
		if not bool(m.thrown):
			m.thrown = true
			m.thrown_t = run.clock)
	var hz := run.hazards.call("hazard", run.plan.hazards[0].id) as Hazard
	var ball := hz.type == "wrecking_ball"
	if ball:
		var art := hz.find_child("Art", false, false)
		m.art = art != null and hz.get("swing") != null and String((hz.get("swing") as Node).name) == "swing"
		m.art_note = "swing %s" % [hz.get("swing")]
	else:
		var crane := hz.find_child("Crane", false, false)
		var loads: Array = hz.get("loads")
		var load_art := (loads[0].node as Node3D).get_child_count() > 0 and (loads[0].node as Node3D).get_child(0) is Node3D and not ((loads[0].node as Node3D).get_child(0) is MeshInstance3D)
		var side_rig := crane != null and crane.find_child("trolley", true, false) != null
		m.art = load_art and (side_rig or String(LevelAbove.param(hz.data, "crane")) == "over")       # crane "over" has no art yet: a stand-in portal
		m.art_note = "crane %s, load %s" % [crane, (loads[0].node as Node3D).get_child(0)]
	var body := run.body_of(START)
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	var ticks := 0
	while ticks < 120 * 18:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		var st := run.sim.hazard_state(hz.data, run.clock)
		if ball:
			var pose := LevelAbove.ball_pose(run.def, hz.data, run.hazard_clock)
			var g: Dictionary = hz.get("g")
			var want := asin(clampf((pose.x - float(g.px)) / float(g.chain), -1.0, 1.0))
			var sw := hz.get("swing") as Node3D
			var got := -sw.rotation.z if bool(hz.get("turned")) else sw.rotation.z
			m.swing_err = maxf(float(m.swing_err), absf(got - want))
			m.swing_max = maxf(float(m.swing_max), absf(got))
			m.shadow_err = maxf(float(m.shadow_err), absf((hz.get("shadow") as Node3D).position.x - pose.x))
			if is_instance_valid(body):
				var side := hz.road_point(body.global_position).x
				if run.clock < meet - 1.0:
					m.side_before = side
				m.side_after = side
		else:
			var loads: Array = hz.get("loads")
			var shadows: Array = hz.get("shadows")
			if (loads[0].node as Node3D).visible and st == "warn":
				m.hang = int(m.hang) + 1
			if (shadows[0] as Node3D).visible:
				if st == "warn":
					m.shadow = int(m.shadow) + 1
				elif st == "off":
					m.shadow_early = int(m.shadow_early) + 1
			if hz.warning:
				m.lamps = int(m.lamps) + 1
			var landed: Array = hz.get("landed")
			var lb := landed[0] as StaticBody3D
			if lb.visible and not (lb.get_child(0) as CollisionShape3D).disabled:
				m.solid = true
		if not player.alive and String(m.died) == "":
			m.died = String(player.death_reason)
			m.death_t = run.clock
			if not ball:
				# keep going a little to see the landed load turn solid
				pass
		if run.clock > meet + (1.5 if ball else 0.6):
			break
	print("STAND %s: %s" % [where, m])
	player.queue_free()
	return m
