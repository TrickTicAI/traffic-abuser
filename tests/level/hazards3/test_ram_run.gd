## the cluster ram in the running game (LevelRun, physical
## bodies, hazards/cluster_ram.gd) on the ram fixture (fixtures/ram_road.gd).
## A runner stands still on a roof while the plan plays:
##   - on the convoy van in lane 4: the ram appears at its fire beside the
##     cluster with its lamps; the cluster's bodies are held on the plan's path
##     (body and plan agree every tick) through the warning and the push, then
##     let go in lane 1 at speed, no wrecks; nothing else is touched;
##   - a restart replays it: the same bodies end in the same places;
##   - on c_1: the rider is carried aside and still stands on it, alive;
##   - variant "off": the rider on c_1 goes over the edge with it and falls.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/ram_road.gd")
const TICK := 1.0 / 120.0
const IDS := ["c_1#0", "c_2#0", "c_3#0"]

var lab: Lab

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	lab = Lab.make(self)
	var run := _make("")
	var a := await _watch(run, "convoy#9", "the level start")
	var lane1 := run.plan.lane_offset(1.0)
	ok(not is_nan(float(a.visible_at)) and absf(float(a.visible_at) - float(a.fired)) < 0.15, "the ram appears at its fire (%.2f s, fired %.2f s)" % [float(a.visible_at), float(a.fired)])
	ok(int(a.lamps) >= 3, "it carries the face strip and two beacons (%d lamps)" % int(a.lamps))
	ok(bool(a.frozen) and float(a.worst_err) < 0.05, "the cluster's bodies are held on the plan's path (worst %.3f m: %s)" % [float(a.worst_err), a.worst_id])
	ok((a.ends as Dictionary).size() == 3 and (a.ends as Dictionary).values().all(func(x: float) -> bool: return absf(x - lane1) < 0.4),
		"then let go in lane 1: %s" % [a.ends])
	ok(bool(a.released) and float(a.end_speed) > 10.0, "back to the traffic at speed (%.1f m/s)" % float(a.end_speed))
	ok((a.wrecked as Array).is_empty(), "nothing is wrecked: %s" % [a.wrecked])
	ok(bool(a.alive) and String(a.failed) == "", "the runner in lane 4 is untouched")
	var b := await _watch(run, "convoy#9", "a restart")
	ok(_same(a.ends, b.ends), "a restart replays the ram: %s / %s" % [a.ends, b.ends])
	var c := await _watch(run, "c_1#0", "riding c_1")
	ok(bool(c.alive) and String(c.ground) == "c_1#0" and String(c.failed) == "", "riding c_1: the rider is carried aside and still stands on it, alive (ground %s, failed '%s')" % [c.ground, c.failed])
	run.queue_free()
	await physics_frame
	var off := _make("off")
	var d := await _watch(off, "c_1#0", "off, riding c_1")
	ok(not is_nan(float(d.fell)) or String(d.failed) != "", "off: the rider goes over the edge with c_1 and falls (fell %.2f s, failed '%s')" % [float(d.fell), d.failed])
	off.queue_free()
	lab.release_all()
	done()

func _same(x: Dictionary, y: Dictionary) -> bool:
	if x.size() != y.size() or x.is_empty():
		return false
	for k: String in x:
		if not y.has(k) or absf(float(x[k]) - float(y[k])) > 0.1:
			return false
	return true

func _make(variant: String) -> LevelRun:
	var run := LevelRun.create(FIXTURE.make(variant))
	ok(run.problems.is_empty(), "'%s': the fixture loads: %s" % [variant, run.problems])
	root.add_child(run)
	run.build()
	return run

func _watch(run: LevelRun, on: String, where: String) -> Dictionary:
	await physics_frame
	run.place(0)
	var m := {"fired": NAN, "visible_at": NAN, "lamps": 0, "frozen": false, "worst_err": 0.0, "worst_id": "", "ends": {}, "released": false, "end_speed": 0.0,
		"wrecked": [], "alive": true, "failed": "", "ground": "", "fell": NAN}
	var body := run.body_of(on)
	if body == null:
		ok(false, "%s: a body for %s" % [where, on])
		return m
	var player := lab.spawn_player(body.global_transform * (body.stand_point() + Vector3.UP * 0.01), 0.0, body.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var failed := func(reason: String) -> void: m.failed = reason
	run.failed.connect(failed)
	var hz: Hazard = null
	for n: Node in run.find_children("*", "Hazard", true, false):
		if (n as Hazard).id == "ram":
			hz = n
	var seen := run.sim.log.size()
	var ticks := 0
	var done_at := NAN
	while ticks < 120 * 20:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		for i in range(seen, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			if String(e.what) == "event" and String(e.id) == "e_ram":
				m.fired = float(e.t)
		seen = run.sim.log.size()
		var node := hz.get_node_or_null("Ram") as Node3D if hz != null else null
		if node != null and node.visible and is_nan(float(m.visible_at)):
			m.visible_at = run.clock
			m.lamps = hz.lamps().size()
		var st: Dictionary = run.sim.hazard_switch("ram").get(LevelRam.STATE, {})
		for id: String in IDS:
			var v := run.sim.find(id)
			var o := run.body_of(id)
			if v.is_empty() or o == null or not v.has(LevelRam.KEY) or st.is_empty():
				continue
			var lk: Dictionary = v[LevelRam.KEY]
			if not lk.has("done"):
				m.frozen = bool(m.frozen) or o.freeze
				var ps := float(lk.s0) + float(st.u) * (run.hazard_clock - float(st.ht0))
				var pside := float(lk.side0) + float(st.dir) * LevelRam.pushed(hz.data, st, run.hazard_clock)
				var err := Vector2(o.s - ps, o.side - pside).length()
				if err > float(m.worst_err):
					m.worst_err = err
					m.worst_id = "%s at %.2f s" % [id, run.clock]
			elif is_nan(done_at):
				done_at = run.clock
			elif run.clock > done_at + 1.0 and not (m.ends as Dictionary).has(id):
				m.ends[id] = o.side
				m.released = bool(m.released) or not o.freeze
				m.end_speed = o.speed
		for vid: String in run.bodies:
			var o := run.body_of(vid)
			if o != null and o.is_wreck and not (m.wrecked as Array).has(vid):
				(m.wrecked as Array).append(vid)
		var drop := run.road.path.point(run.road.track_s(player.global_position, run.player_s)).y - player.global_position.y
		if drop > run.kill_depth and is_nan(float(m.fell)):
			m.fell = run.clock
		if (m.ends as Dictionary).size() == 3 or not is_nan(float(m.fell)) or String(m.failed) != "":
			break
		if not is_nan(float(m.fired)) and run.clock > float(m.fired) + 10.0:
			break
	m.alive = player.alive
	m.ground = String((player.ground as Node).get_meta("plan_id", "")) if player.ground != null and is_instance_valid(player.ground) else ""
	run.failed.disconnect(failed)
	print("WATCH %s: %s" % [where, m])
	player.queue_free()
	return m
