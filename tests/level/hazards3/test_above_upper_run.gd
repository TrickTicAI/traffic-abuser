## hazards from above over an upper road, in the running game
## (LevelRun, physical bodies on the pier's own traffic, wrecking_ball.gd) on
## the above-upper fixture's "ball" variant. A runner stands still on the
## pier van: the crane stands on the pier's deck (a pier under its mast), the
## swing turns as the plan's pendulum, its shadow lies on the pier's deck and
## on the van's roof as the van passes under it, the ball throws the rider
## off at the plan's strike and the van's body is knocked off the pier's
## outer edge; a restart replays it. The "laser" variant: the beam stands on
## the pier's deck between posts on its shoulders and kills the still rider
## on the pier van's roof ("laser") as the plan's beam meets it.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/above_upper.gd")
const TICK := 1.0 / 120.0
const START := "start.start#0"

var lab: Lab

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	lab = Lab.make(self)
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	var run := LevelRun.create(FIXTURE.make("ball"))
	ok(run.problems.is_empty(), "the fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	var hz := run.hazards.call("hazard", "w1") as Hazard
	near(hz.base_height, FIXTURE.DECK, 0.01, "the crane stands on the pier's deck")
	ok(hz.find_child("Pier", false, false) != null, "a pier holds its mast's foot up from the ground")
	var c := await _stand(run, "ball")
	var c2 := await _stand(run, "ball restart")
	ok(bool(c.on_pier), "the runner starts on the pier van's roof (%.2f m above the main road)" % float(c.feet))
	ok(bool(c.thrown) and absf(float(c.thrown_t) - meet) < 0.6, "it throws the still rider off as it meets the pier van: %.2f s (meets %.2f s)" % [float(c.thrown_t), meet])
	ok(bool(c2.thrown) and absf(float(c.thrown_t) - float(c2.thrown_t)) < 0.02, "a restart replays it: %.3f / %.3f s" % [float(c.thrown_t), float(c2.thrown_t)])
	ok(float(c.swing_err) < 0.001 and float(c.swing_max) > 0.3, "the swing turns as the plan's pendulum (worst %.4f rad, widest %.2f rad)" % [c.swing_err, c.swing_max])
	ok(float(c.shadow_err) < 0.01, "its shadow lies under the ball (worst %.3f m)" % float(c.shadow_err))
	near(float(c.shadow_deck), 0.03, 0.001, "on the pier's deck while nothing is under it")
	ok(absf(float(c.shadow_roof) - (float(LevelCatalog.VEHICLES.van.top) + 0.03)) < 0.01, "on the van's roof while it passes under (%.2f m above the deck)" % float(c.shadow_roof))
	ok(float(c.side_after) < float(c.side_before) - 2.0, "the van's body is knocked off the pier to the left, its outer edge (side %.1f m to %.1f m)" % [c.side_before, c.side_after])
	run.queue_free()
	await physics_frame
	await _laser(meet)
	lab.release_all()
	done()

func _laser(meet: float) -> void:
	var run := LevelRun.create(FIXTURE.make("laser"))
	ok(run.problems.is_empty(), "laser: the fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	var hz := run.hazards.call("hazard", "l1") as Hazard
	near(hz.base_height, FIXTURE.DECK, 0.01, "laser: it stands on the pier's deck")
	var sp := hz.lane_span()
	var posts := [hz.find_child("EmitterL", false, false) as Node3D, hz.find_child("EmitterR", false, false) as Node3D]
	ok(posts[0] != null and posts[1] != null and absf(posts[0].position.x - (sp.x - LevelAbove.POST_OUT_UPPER)) < 0.001 and absf(posts[1].position.x - (sp.y + LevelAbove.POST_OUT_UPPER)) < 0.001,
		"laser: its posts stand on the pier's shoulders, %.2f m outside its lane" % LevelAbove.POST_OUT_UPPER)
	await physics_frame
	var start := run.place(0)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var died := ""
	var died_t := NAN
	var ticks := 0
	while ticks < 120 * 16 and run.clock < meet + 1.5:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		if not player.alive and died == "":
			died = String(player.death_reason)
			died_t = run.clock
			break
	ok(died == "laser" and absf(died_t - meet) < 0.6, "laser: the beam over the pier kills the still rider on the pier van ('%s' at %.2f s, meets %.2f s)" % [died, died_t, meet])
	player.queue_free()
	run.queue_free()

func _stand(run: LevelRun, where: String) -> Dictionary:
	await physics_frame
	var start := run.place(0)
	var m := {"on_pier": false, "feet": NAN, "thrown": false, "thrown_t": NAN, "swing_err": 0.0, "swing_max": 0.0, "shadow_err": 0.0,
		"shadow_deck": NAN, "shadow_roof": NAN, "side_before": NAN, "side_after": NAN}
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
	var hz := run.hazards.call("hazard", "w1") as Hazard
	var body := run.body_of(START)
	var meet := (FIXTURE.AT - 40.0) / FIXTURE.SPEED
	var ticks := 0
	while ticks < 120 * 18:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		if ticks == 30:
			m.feet = hz.road_point(player.global_position).y
			m.on_pier = start.has_meta("upper") and player.ground == start and absf(float(m.feet) - FIXTURE.DECK - float(LevelCatalog.VEHICLES.van.top)) < 0.4
		var pose := LevelAbove.ball_pose(run.def, hz.data, run.hazard_clock)
		var g: Dictionary = hz.get("g")
		var want := asin(clampf((pose.x - float(g.px)) / float(g.chain), -1.0, 1.0))
		var sw := hz.get("swing") as Node3D
		var got := -sw.rotation.z if bool(hz.get("turned")) else sw.rotation.z
		m.swing_err = maxf(float(m.swing_err), absf(got - want))
		m.swing_max = maxf(float(m.swing_max), absf(got))
		var sh := hz.get("shadow") as Node3D
		m.shadow_err = maxf(float(m.shadow_err), absf(sh.position.x - pose.x))
		var v := run.sim.find(START)
		if not v.is_empty():
			if sh.position.y > 0.5 and absf(float(v.s) - float(hz.data.at)) < float(v.half) + 1.0:
				m.shadow_roof = sh.position.y if is_nan(float(m.shadow_roof)) else maxf(float(m.shadow_roof), sh.position.y)
			if absf(float(v.s) - float(hz.data.at)) > 20.0 and run.clock < meet:
				m.shadow_deck = sh.position.y
		if is_instance_valid(body):
			var side := hz.road_point(body.global_position).x
			if run.clock < meet - 1.0:
				m.side_before = side
			m.side_after = side
		if run.clock > meet + 1.5:
			break
	print("STAND %s: %s" % [where, m])
	player.queue_free()
	return m
