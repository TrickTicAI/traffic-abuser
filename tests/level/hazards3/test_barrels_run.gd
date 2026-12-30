## rolling barrels in the running game (LevelRun, physical
## bodies, hazards/barrels.gd) on the barrels fixture (fixtures/barrels_road.gd).
## A runner stands still on a roof while the plan plays:
##   - on the convoy van in lane 3: the barrels appear at their fire with the
##     models' lamps, stand for the warning, roll down lane 2; where the plan
##     has the first meet c_1, c_1's body is wrecked and the barrels that met
##     it are gone; nothing else is wrecked and the runner is untouched;
##   - a restart replays it: the same hits at the same times;
##   - on c_1: the rider is thrown when the oil drum meets it;
##   - variant "boom": the explosive drum blows up in the game where the plan
##     has it (blasts.gd's fireball) and c_1's body is wrecked by it.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/barrels_road.gd")
const TICK := 1.0 / 120.0

var lab: Lab

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	lab = Lab.make(self)
	var run := _make("")
	var a := await _watch(run, "convoy#9", "the level start")
	ok(not is_nan(float(a.visible_at)) and absf(float(a.visible_at) - float(a.fired)) < 0.15, "the barrels appear at their fire (%.2f s, fired %.2f s)" % [float(a.visible_at), float(a.fired)])
	ok(int(a.lamps) >= 6, "each carries its model's lamps, flashing as the warning (%d lamps)" % int(a.lamps))
	ok(bool(a.rolled), "they roll: a barrel moved down the road and turned")
	ok((a.hits as Array).size() == 3, "three meet c_1: %s" % [a.hits])
	ok(not is_nan(float(a.body_wreck)) and absf(float(a.body_wreck) - float(a.first_hit)) < 0.15, "c_1's body is wrecked when the plan's oil drum meets it (%.2f s, hit %.2f s)" % [float(a.body_wreck), float(a.first_hit)])
	ok(bool(a.hidden_after), "a barrel that met c_1 is gone from the road")
	ok((a.others_wrecked as Array).is_empty(), "nothing else is wrecked: %s" % [a.others_wrecked])
	ok(bool(a.alive) and String(a.failed) == "", "the runner in lane 3 is untouched (failed '%s')" % a.failed)
	var b := await _watch(run, "convoy#9", "a restart")
	ok(a.hits == b.hits, "a restart replays the barrels: %s / %s" % [a.hits, b.hits])
	var c := await _watch(run, "c_1#0", "riding c_1")
	ok(bool(c.thrown) and absf(float(c.thrown_t) - float(c.first_hit)) < 0.15, "riding c_1: the rider is thrown when the oil drum meets it (%.2f s, hit %.2f s)" % [float(c.thrown_t), float(c.first_hit)])
	run.queue_free()
	await physics_frame
	var boom := _make("boom")
	var d := await _watch(boom, "convoy#9", "boom")
	ok(bool(d.fireball), "boom: the explosive drum blows up in the game (a fireball)")
	ok(String(d.c1_reason) == "event" or String(d.c1_reason) == "explosion", "boom: c_1's body is wrecked (%s)" % d.c1_reason)
	ok(bool(d.alive), "boom: the runner in lane 4 is out of its kill radius")
	boom.queue_free()
	lab.release_all()
	done()

func _make(variant: String) -> LevelRun:
	var run := LevelRun.create(FIXTURE.make(variant))
	ok(run.problems.is_empty(), "'%s': the fixture loads: %s" % [variant, run.problems])
	root.add_child(run)
	run.build()
	return run

func _watch(run: LevelRun, on: String, where: String) -> Dictionary:
	await physics_frame
	run.place(0)
	var m := {"fired": NAN, "visible_at": NAN, "lamps": 0, "rolled": false, "hits": [], "first_hit": NAN, "body_wreck": NAN, "hidden_after": false,
		"others_wrecked": [], "alive": true, "failed": "", "thrown": false, "thrown_t": NAN, "fireball": false, "c1_reason": ""}
	var body := run.body_of(on)
	if body == null:
		ok(false, "%s: a body for %s" % [where, on])
		return m
	var player := lab.spawn_player(body.global_transform * (body.stand_point() + Vector3.UP * 0.01), 0.0, body.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var failed := func(reason: String) -> void: m.failed = reason
	run.failed.connect(failed)
	player.thrown.connect(func(_by: Object, _speed: float) -> void:
		if not bool(m.thrown):
			m.thrown = true
			m.thrown_t = run.clock)
	var hz: Hazard = null
	for n: Node in run.find_children("*", "Hazard", true, false):
		if (n as Hazard).id == "bz":
			hz = n
	var first_pos := Vector3.INF
	var seen := run.sim.log.size()
	var ticks := 0
	while ticks < 120 * 20:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		for i in range(seen, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			if String(e.what) == "event" and String(e.id) == "e_bz":
				m.fired = float(e.t)
			if String(e.what) == "barrel":
				(m.hits as Array).append("%s %s@%.1f" % [e.kind, e.id, float(e.t)])
				if is_nan(float(m.first_hit)):
					m.first_hit = float(e.t)
		seen = run.sim.log.size()
		var b0 := hz.get_node_or_null("Barrel_0") as Node3D if hz != null else null
		if b0 != null and b0.visible:
			if is_nan(float(m.visible_at)):
				m.visible_at = run.clock
				m.lamps = hz.lamps().size()
				first_pos = b0.global_position
			elif b0.global_position.distance_to(first_pos) > 3.0:
				m.rolled = true
		if b0 != null and not is_nan(float(m.first_hit)) and run.clock > float(m.first_hit) + 0.2 and not b0.visible:
			m.hidden_after = true
		var c1 := run.body_of("c_1#0")
		if c1 != null and c1.is_wreck and is_nan(float(m.body_wreck)):
			m.body_wreck = run.clock
			m.c1_reason = c1.wreck_reason
		for vid: String in run.bodies:
			var o := run.body_of(vid)
			if o != null and vid != "c_1#0" and o.is_wreck and not (m.others_wrecked as Array).has(vid):
				(m.others_wrecked as Array).append(vid)
		if run.hazards != null and not (run.hazards.blasts.get("fireballs") as Array).is_empty():
			m.fireball = true
		if not is_nan(float(m.first_hit)) and run.clock > float(m.first_hit) + 3.0:
			break
	m.alive = player.alive
	run.failed.disconnect(failed)
	print("WATCH %s: %s" % [where, m])
	player.queue_free()
	return m
