## a drum on a roof in the running game (LevelRun, physical
## bodies, hazards/barrels.gd's roof branch) on the roof drum fixture
## (fixtures/roof_drum.gd). A runner stands still on a roof while the plan
## plays:
##   - on the convoy van in lane 3: before the fire the drum rides strapped on
##     c's tanker; fired, the strap is gone and the rim lamps flash while it
##     rocks; at the plan's roll it rolls across the tanker's roof to the left
##     (its place on the tanker moves over the roof's width), falls off below
##     the roof and is gone; the runner is untouched;
##   - a restart replays it: the same window;
##   - on the tanker, in the drum's path: never hurt during the warning (a
##     warning before any kill), crushed once it rolls, within its window;
##   - variant "along": the drum on c's van rolls back along the roof.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/roof_drum.gd")
const TICK := 1.0 / 120.0

var lab: Lab

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	lab = Lab.make(self)
	var run := _make("")
	var a := await _watch(run, "convoy#9", "c_1#0", false, "the level start")
	ok(bool(a.strapped), "before the fire the drum rides strapped on the tanker's roof (%s m above the road)" % a.rest_y)
	ok(bool(a.strap_gone) and bool(a.lit), "fired, the strap is gone and its lamps flash (%d lamps)" % int(a.lamps))
	ok(not is_nan(float(a.t0)) and absf(float(a.moved_at) - float(a.t0)) < 0.1, "it rolls at the plan's roll (%.2f s; plan %.2f s)" % [float(a.moved_at), float(a.t0)])
	ok(float(a.rocked) > deg_to_rad(3.0) and float(a.rock_shift) < 0.05, "during the warning it rocks in place (%.1f deg, %.2f m)" % [rad_to_deg(float(a.rocked)), float(a.rock_shift)])
	ok(float(a.min_x) < float(a.start_x) - 1.5, "it rolls across the roof to the left (from x %.2f to %.2f on the tanker)" % [float(a.start_x), float(a.min_x)])
	ok(bool(a.fell), "it falls off below the roof")
	ok(bool(a.hidden_after), "then it is gone")
	ok(bool(a.alive) and String(a.died) == "", "the runner on the convoy is untouched (died '%s')" % a.died)
	var b := await _watch(run, "convoy#9", "c_1#0", false, "a restart")
	ok(absf(float(a.t0) - float(b.t0)) < 0.01 and absf(float(a.moved_at) - float(b.moved_at)) < 0.05, "a restart replays it (%.2f / %.2f s)" % [float(a.t0), float(b.t0)])
	var c := await _watch(run, "c_1#0", "c_1#0", true, "on the tanker in its path")
	ok(not bool(c.died_early), "on the tanker: nothing hurts during the warning (died at %.2f s, roll %.2f s)" % [float(c.died_at), float(c.t0)])
	ok(String(c.died) == "crushed" and float(c.died_at) >= float(c.t0) - 0.02 and float(c.died_at) <= float(c.t1) + 0.1,
		"on the tanker in its path: crushed while it rolls (%s at %.2f s; window %.2f-%.2f s)" % [c.died, float(c.died_at), float(c.t0), float(c.t1)])
	run.queue_free()
	await physics_frame
	var along := _make("along")
	var d := await _watch(along, "convoy#9", "c_2#0", false, "along")
	ok(float(d.max_z) > float(d.start_z) + 3.0 and bool(d.fell), "along: it rolls back along the van's roof (z %.2f to %.2f) and falls off" % [float(d.start_z), float(d.max_z)])
	along.queue_free()
	lab.release_all()
	done()

func _make(variant: String) -> LevelRun:
	var run := LevelRun.create(FIXTURE.make(variant))
	ok(run.problems.is_empty(), "'%s': the fixture loads: %s" % [variant, run.problems])
	root.add_child(run)
	run.build()
	return run

func _watch(run: LevelRun, on: String, carrier: String, in_path: bool, where: String) -> Dictionary:
	await physics_frame
	run.place(0)
	var m := {"t0": NAN, "t1": NAN, "fired": NAN, "strapped": false, "rest_y": NAN, "strap_gone": false, "lit": false, "lamps": 0, "moved_at": NAN,
		"start_x": NAN, "start_z": NAN, "min_x": INF, "max_z": -INF, "fell": false, "hidden_after": false, "alive": true, "died": "", "died_at": NAN,
		"died_early": false, "rocked": 0.0, "rock_shift": 0.0}
	var body := run.body_of(on)
	if body == null:
		ok(false, "%s: a body for %s" % [where, on])
		return m
	var feet := body.global_transform * (body.stand_point() + Vector3.UP * 0.01)
	var hz: Hazard = null
	for n: Node in run.find_children("*", "Hazard", true, false):
		if (n as Hazard).id == "rd":
			hz = n
	if in_path:
		# On the roof where the drum rolls: across its middle, at the drum's place along the tanker.
		var st := LevelRoofDrum.start_of(hz.data, body.kind)
		feet = body.global_transform * Vector3(0.0, body.hull.top_height(0.0, st.z, false) + 0.01, st.z)
	var player := lab.spawn_player(feet, 0.0, body.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var died := func(reason: String) -> void:
		m.died = reason
		m.died_at = run.clock
		m.died_early = not is_nan(float(m.t0)) and run.clock < float(m.t0) - 0.02
	player.died.connect(died)
	var seen := run.sim.log.size()
	var ticks := 0
	var drum: Node3D = hz.get_node_or_null("RoofDrum") if hz != null else null
	var strap: Node3D = drum.get_node_or_null("Strap") if drum != null else null
	var rest := Vector3.INF
	while ticks < 120 * 16:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		for i in range(seen, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			if String(e.what) == "roof_drum" and String(e.get("hazard", "")) == "rd" and not bool(e.get("none", false)):
				m.t0 = float(e.t0)
				m.t1 = float(e.t1)
				m.fired = float(e.t)
		seen = run.sim.log.size()
		var car := run.body_of(carrier)
		if drum == null or car == null:
			continue
		var local := car.global_transform.affine_inverse() * drum.global_position
		if drum.visible and is_nan(float(m.fired)) and strap != null and strap.visible:
			m.strapped = true
			m.rest_y = snappedf(local.y, 0.01)
		if not is_nan(float(m.fired)) and run.clock < float(m.t0) - 0.05 and drum.visible:
			m.strap_gone = strap != null and not strap.visible
			if rest == Vector3.INF:
				rest = local
			m.rock_shift = maxf(float(m.rock_shift), local.distance_to(rest))
			var tilt := drum.global_transform.basis.y.angle_to(car.global_transform.basis.y)
			m.rocked = maxf(float(m.rocked), tilt)
			m.lamps = hz.lamps().size()
			for mi: MeshInstance3D in hz.lamps():
				if mi.material_override == Hazard.lamp_material(mi.get_meta("color"), true):
					m.lit = true
		if drum.visible and not is_nan(float(m.t0)):
			if is_nan(float(m.start_x)) and run.clock < float(m.t0):
				m.start_x = local.x
				m.start_z = local.z
			if run.clock >= float(m.t0) - 0.2:
				if is_nan(float(m.moved_at)) and rest != Vector3.INF and Vector2(local.x - rest.x, local.z - rest.z).length() > 0.1:
					m.moved_at = run.clock
				m.min_x = minf(float(m.min_x), local.x)
				m.max_z = maxf(float(m.max_z), local.z)
				if local.y < float(LevelRoofDrum.roof_of(car.kind).top) - 0.5:
					m.fell = true
		if not is_nan(float(m.t1)) and run.clock > float(m.t1) + LevelRoofDrum.FALL + 1.0 and not drum.visible:
			m.hidden_after = true
		if not is_nan(float(m.t1)) and run.clock > float(m.t1) + LevelRoofDrum.FALL + 2.0:
			break
	m.alive = player.alive
	player.died.disconnect(died)
	print("WATCH %s: %s" % [where, m])
	player.queue_free()
	return m
