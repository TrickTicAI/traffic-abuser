## the bulldozer in the running game (LevelRun, physical
## bodies, hazards/bulldozer.gd) on the dozer fixture (fixtures/dozer_road.gd).
## A runner stands still on a roof while the plan plays:
##   - on the convoy van in lane 3: the bulldozer appears at its fire, blade
##     first at `at`, with the model (or the stand-in) and its lit lamps; it
##     stands for the warning, then drives head-on; the cluster's bodies stop
##     short, and each is held on the plan's shove path (body and plan agree
##     every tick, no body ever inside the blade) and ends a wreck standing in
##     lane 1; nothing in lanes 3 is touched;
##   - a restart replays it: the same shove times and the same end places;
##   - on c_1 (the cluster's front vehicle): the rider is carried aside and
##     still stands on it, alive, after the shove;
##   - variant "off": the rider on c_1 goes over the edge with it and falls.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/dozer_road.gd")
const TICK := 1.0 / 120.0
const RUNNER := "convoy#9"
const FRONT := "c_1#0"

var lab: Lab

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	lab = Lab.make(self)
	var run := _make("")
	var a := await _watch(run, RUNNER, "the level start")
	_report(a, run)
	var b := await _watch(run, RUNNER, "a restart")
	ok(not a.is_empty() and a.shoves == b.shoves and _same_ends(a.ends, b.ends),
		"a restart replays the bulldozer: shoves %s / %s, ends %s / %s" % [a.shoves, b.shoves, a.ends, b.ends])
	var c := await _watch(run, FRONT, "riding c_1")
	ok(bool(c.on_start), "riding c_1: the runner stands on c_1 when the bulldozer fires")
	ok(bool(c.alive) and String(c.ground) == FRONT and not bool(c.thrown),
		"aside after a stop: the rider is carried and still stands on c_1, alive (ground %s, alive %s, thrown %s, failed '%s')" % [c.ground, c.alive, c.thrown, c.failed])
	run.queue_free()
	await physics_frame
	var off := _make("off")
	var d := await _watch(off, FRONT, "off, riding c_1")
	ok(not is_nan(float(d.fell)) or String(d.failed) != "", "off: the rider goes over the edge with c_1 and falls (fell %.2f s, failed '%s')" % [float(d.fell), d.failed])
	ok(String(d.gone_why).begins_with("shoved off the road by dz"), "off: the plan's c_1 is gone: %s" % d.gone_why)
	off.queue_free()
	lab.release_all()
	done()

func _make(variant: String) -> LevelRun:
	var run := LevelRun.create(FIXTURE.make(variant))
	ok(run.problems.is_empty(), "'%s': the fixture loads: %s" % [variant, run.problems])
	root.add_child(run)
	run.build()
	return run

func _same_ends(x: Dictionary, y: Dictionary) -> bool:
	if x.size() != y.size() or x.is_empty():
		return false
	for k: String in x:
		if not y.has(k) or absf(float(x[k]) - float(y[k])) > 0.05:
			return false
	return true

## Place the level start, stand a runner on the roof of `on` and do nothing.
func _watch(run: LevelRun, on: String, where: String) -> Dictionary:
	await physics_frame
	run.place(0)
	var m := {"fired": NAN, "visible_at": NAN, "model": false, "lamps": 0, "lit": false, "shoves": [], "ends": {}, "worst_err": 0.0, "worst_id": "",
		"into_blade": -INF, "others_wrecked": [], "touched": [], "on_start": false, "alive": true, "ground": "", "thrown": false, "fell": NAN,
		"failed": "", "gone_why": "", "frozen": false}
	var body := run.body_of(on)
	if body == null:
		ok(false, "%s: a body for %s" % [where, on])
		return {}
	var player := lab.spawn_player(body.global_transform * (body.stand_point() + Vector3.UP * 0.01), 0.0, body.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var failed := func(reason: String) -> void: m.failed = reason
	run.failed.connect(failed)
	player.thrown.connect(func(_by: Object, _speed: float) -> void: m.thrown = true)
	var hz: Hazard = null
	for n: Node in run.find_children("*", "Hazard", true, false):
		if (n as Hazard).id == "dz":
			hz = n
	var seen := run.sim.log.size()
	var ticks := 0
	var done_at := NAN
	while ticks < 120 * 24:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		for i in range(seen, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			match String(e.what):
				"event":
					if String(e.id) == "e_dz":
						m.fired = float(e.t)
						m.on_start = player.ground != null and String((player.ground as Node).get_meta("plan_id", "")) == on
				"shove":
					(m.shoves as Array).append("%s@%.1f" % [e.id, float(e.t)])
				"gone":
					if String(e.id) == on:
						m.gone_why = String(e.why)
		seen = run.sim.log.size()
		if hz != null:
			var node := hz.get_node_or_null("Dozer_%d" % int(hz.data.lanes[0])) as Node3D
			if node != null and node.visible and is_nan(float(m.visible_at)):
				m.visible_at = run.clock
				m.model = node.get_node("Model").find_child("light_blade_strip", true, false) != null
				m.lamps = hz.lamps().size()
			m.lit = bool(m.lit) or (hz.warning and hz.state == "warn")
		var b := LevelBulldozer.blade_at(hz.data, LevelBulldozer.fired_at(run.sim, hz.data), run.hazard_clock) if hz != null else NAN
		for v: Dictionary in run.sim.vehicles:
			var vid := String(v.id)
			var o := run.body_of(vid)
			if o == null or o.has_meta("fixture"):
				continue
			if v.has(LevelBulldozer.KEY):
				m.frozen = bool(m.frozen) or o.freeze
				var p := LevelBulldozer.pose(hz.data, v[LevelBulldozer.KEY], run.hazard_clock)
				var err := Vector2(o.s - p.x, o.side - p.y).length() if not (v[LevelBulldozer.KEY] as Dictionary).has("done") else absf(o.side - float(v.side))
				if err > float(m.worst_err):
					m.worst_err = err
					m.worst_id = "%s at %.1f s" % [vid, run.clock]
				if (v[LevelBulldozer.KEY] as Dictionary).has("done"):
					m.ends[vid] = o.side
			elif o.is_wreck and not str(m.others_wrecked).contains(vid + "("):
				(m.others_wrecked as Array).append("%s(%s @%.1f s %.0f m)" % [vid, o.wreck_reason, run.clock, o.s])
			if not is_nan(b) and absf(o.side - run.plan.lane_offset(2.0)) < (LevelBulldozer.WIDTH + o.hull.aabb.size.x) * 0.5 - 0.1 \
					and o.s - o.half_length < b + LevelBulldozer.LENGTH:
				m.into_blade = maxf(float(m.into_blade), o.s + o.half_length - b)
			if vid.begins_with("convoy") and absf(o.side - run.plan.lane_offset(3.0)) > 0.6 and not (m.touched as Array).has(vid):
				(m.touched as Array).append(vid)
		var drop := run.road.path.point(run.road.track_s(player.global_position, run.player_s)).y - player.global_position.y
		if drop > run.kill_depth and is_nan(float(m.fell)):
			m.fell = run.clock
		if not is_nan(float(m.fired)) and is_nan(done_at) and (m.ends as Dictionary).size() >= 3:
			done_at = run.clock
		if not is_nan(done_at) and run.clock > done_at + 1.5:
			break
		if not is_nan(float(m.fell)) or String(m.failed) != "":
			if run.clock > float(m.fired) + 12.0 or not is_nan(float(m.fell)):
				break
	m.alive = player.alive
	m.ground = String((player.ground as Node).get_meta("plan_id", "")) if player.ground != null and is_instance_valid(player.ground) else ""
	run.failed.disconnect(failed)
	print("WATCH %s: %s" % [where, m])
	player.queue_free()
	return m

func _report(m: Dictionary, run: LevelRun) -> void:
	var h: Dictionary = run.plan.hazards.filter(func(x: Dictionary) -> bool: return String(x.id) == "dz")[0]
	ok(not is_nan(float(m.fired)) and absf(float(m.visible_at) - float(m.fired)) < 0.15, "the bulldozer appears at its fire (%.2f s, fired %.2f s)" % [float(m.visible_at), float(m.fired)])
	ok(bool(m.model) and int(m.lamps) >= 2, "it carries the model's lamps, the blade strip and beacon flashing (%d lamps)" % int(m.lamps))
	ok(bool(m.lit), "it shows its warning while it stands")
	ok((m.shoves as Array).size() == 3, "it shoves the cluster's three: %s" % [m.shoves])
	ok(bool(m.frozen), "the shoved bodies are held kinematic")
	ok(float(m.worst_err) < 0.05, "each held body keeps to the plan's shove path (worst %.3f m: %s)" % [float(m.worst_err), m.worst_id])
	ok(float(m.into_blade) < LevelBulldozer.CONTACT + 0.15, "no body is ever into the blade in its lane (deepest %.2f m)" % float(m.into_blade))
	var lane1 := run.plan.lane_offset(1.0)
	ok((m.ends as Dictionary).size() == 3 and (m.ends as Dictionary).values().all(func(x: float) -> bool: return absf(x - lane1) < 0.1),
		"each ends a wreck standing in lane 1: %s" % [m.ends])
	ok((m.others_wrecked as Array).is_empty(), "nothing else is wrecked: %s" % [m.others_wrecked])
	ok((m.touched as Array).is_empty(), "nothing in the runner's lane leaves it: %s" % [m.touched])
	ok(bool(m.alive) and String(m.failed) == "", "the runner standing in lane 3 is untouched (failed '%s')" % m.failed)
	near(float(h.warn), 1.5, 0.001, "Standard's warning is the written 1.5 s")
