## Slide wide: the vehicle side of an authored event.
## A van, a flatbed and a tanker at 22.5 and 27.5 m/s on 45, 60 and 90 m arcs
## of a three-lane road, from the outer lane and from the middle lane, are
## warned and a second later told to slide_wide() (to the outside of the
## arc). From the call it is measured how long until the whole hull is outside
## the paved edge and how far along the road it went meanwhile; the bounds the
## level plan reads (Vehicle.SLIDE_CLEAR_TIME and SLIDE_TRAVEL from the outer
## lane, SLIDE_CLEAR_TIME_MIDDLE and SLIDE_TRAVEL_MIDDLE from the middle one)
## must hold, and from the outer lane the median clear time is 1.3 to 1.5 s.
## And on every case: the step-out reads first (at the end of SLIDE_STEP the
## nose is in, the front still on its lane line and the rear out), it
## never crosses into the lane inside its own, the nose turns 15 to 35°
## toward the inside of its travel,
## it does not roll over or stop on the road, it is no wreck, it goes over the
## edge, falls and does not come back (Traffic removes it 60 m down). Also: a
## slider leads nobody from the call, keeps the vehicles layer and its strapped
## cargo, slides to the other side on a right-hand arc and to the right on a
## straight, and the same call on the same tick gives the same path twice.
## Counted in physics ticks; no clock is read.
extends SceneTree

const T := 1.0 / 120.0
const KINDS: Array[String] = ["van", "flatbed", "tanker"]
const AT := 15.0                  # the slide starts this far into the arc (the vehicle's middle)

var check: Check
var world: Node3D

func _initialize() -> void:
	await process_frame
	check = Check.new("vehicle/test_slide")
	world = Node3D.new()
	world.name = "World"
	root.add_child(world)
	var cases: Array[Dictionary] = []
	for kind in KINDS:
		for speed: float in [22.5, 27.5]:
			for radius: float in [45.0, 60.0, 90.0]:
				for lane: int in [2, 1]:
					cases.append({"kind": kind, "speed": speed, "radius": radius, "arc": 90.0, "lane": lane})
	cases.append({"kind": "van", "speed": 27.5, "radius": 45.0, "arc": -90.0, "lane": 0, "extra": "right-hand arc"})
	cases.append({"kind": "flatbed", "speed": 27.5, "radius": 0.0, "arc": 0.0, "lane": 2, "extra": "straight"})
	cases.append({"kind": "flatbed_crates", "speed": 27.5, "radius": 45.0, "arc": 90.0, "lane": 2, "extra": "cargo"})
	cases.append({"kind": "van", "speed": 22.5, "radius": 60.0, "arc": 90.0, "lane": 2, "extra": "follower"})
	var runs := await _drive(cases)
	_report(runs)
	await _repeat()
	check.finish(self)

## Drive every case at once, each on its own road; returns the measured runs.
func _drive(cases: Array[Dictionary], record := false) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	for i in cases.size():
		var c: Dictionary = cases[i]
		var rig := BendRig.make(world, Vector3(float(i % 7) * 1000.0, 0.0, float(i / 7) * 700.0), c.radius, c.arc)
		var v := rig.spawn(c.kind, c.lane, 25.0, c.speed)
		var run := c.duplicate()
		run.merge({"rig": rig, "v": v, "call_s": rig.arc_start() + AT if c.radius > 0.0 else 100.0, "called": -1, "clear": -1,
			"travel": 0.0, "inner": INF, "beta": 0.0, "beta_end": 0.0, "tilt": 0.0, "slowest": INF, "wrecked": "", "back": false,
			"gone": -1, "layer": 0, "signals": 0, "cargo": v.cargo_shapes.size(), "loose": 0, "led": false, "path": [], "dir": 0.0})
		v.slid.connect(func(_v: Vehicle) -> void: run.signals = int(run.signals) + 1)
		if c.get("extra", "") == "follower":
			run.follower = rig.spawn("van", c.lane, 25.0 - 22.0, c.speed)
		runs.append(run)
	var tick := 0
	var busy := true
	while busy and tick < 120 * 20:
		await physics_frame
		tick += 1
		busy = false
		for r in runs:
			if int(r.gone) >= 0:
				continue
			busy = true
			_step(r, tick, record)
	return runs

func _step(r: Dictionary, tick: int, record: bool) -> void:
	if not is_instance_valid(r.v) or (r.v as Vehicle).is_queued_for_deletion():
		r.gone = tick
		return
	var v: Vehicle = r.v
	var rig: BendRig = r.rig
	var road := rig.road
	if int(r.called) < 0:
		if v.s >= float(r.call_s) - float(r.speed) and not v.hazard:
			v.warn()
		if v.s >= float(r.call_s):
			r.called = tick
			r.call_at = v.s
			v.slide_wide()
			r.dir = v._slide_dir
			r.layer = v.collision_layer
			if r.has("follower"):
				r.led = (r.follower as Vehicle).leader == v
		return
	var since := tick - int(r.called)
	if record and since <= 360:
		(r.path as Array).append(v.global_position)
	if r.has("follower") and since <= 60 and (r.follower as Vehicle).leader == v:
		r.led = true
	var dir: float = r.dir
	# The hull's box corners, how far each is to the outside of the road.
	var box := v.hull.aabb
	var inner := INF                  # the corner furthest to the inside, metres right of the centre line times dir
	var all_out := true
	for x in [box.position.x, box.end.x]:
		for y in [box.position.y, box.end.y]:
			for z in [box.position.z, box.end.z]:
				var w := v.global_transform * Vector3(x, y, z)
				var side := road.side_at(w, road.track_s(w, v.s)) * dir
				inner = minf(inner, side)
				var edge := road.right_edge() if dir > 0.0 else -road.left_edge()
				all_out = all_out and side > edge
	var on_road := absf(v.side) < road.half_width()
	var fwd := -v.global_transform.basis.z
	var vel := v.linear_velocity
	var beta := angle_difference(atan2(-vel.x, -vel.z), atan2(-fwd.x, -fwd.z)) * dir   # + nose toward the inside
	if since == roundi(Vehicle.SLIDE_STEP / T):
		# The end of the step-out: how far the nose is in, the front's middle
		# and the rear's middle out of the lane line.
		r.step_beta = beta
		for end: String in ["front", "rear"]:
			var w := v.global_transform * Vector3(0.0, 1.0, box.position.z if end == "front" else box.end.z)
			r["step_" + end] = (road.side_at(w, road.track_s(w, v.s)) - road.lane_offset(int(r.lane))) * dir
	if int(r.clear) < 0:
		r.inner = minf(float(r.inner), inner)
		r.beta = maxf(float(r.beta), beta)
		if on_road:
			r.tilt = maxf(float(r.tilt), rad_to_deg(acos(clampf(v.global_transform.basis.y.y, -1.0, 1.0))))
			r.slowest = minf(float(r.slowest), Vector2(vel.x, vel.z).length())
		if v.is_wreck:
			r.wrecked = v.wreck_reason
		r.loose = get_nodes_in_group("cargo").size()
		if all_out:
			r.clear = since
			r.travel = v.s - float(r.call_at)
			r.beta_end = beta
			r.cargo_after = v.cargo_shapes.size()
	elif absf(v.side) < road.half_width() + 0.5 and v.global_position.y > road.path.point(v.s).y - 2.0:
		r.back = true

func _report(runs: Array[Dictionary]) -> void:
	var table := {}
	var worst := {"outer": [0.0, 0.0], "middle": [0.0, 0.0]}
	var outer_times: Array[float] = []
	for r in runs.filter(func(r: Dictionary) -> bool: return not r.has("extra")):
		var name := "%s %.1f m/s on %.0f m from the %s lane" % [r.kind, r.speed, r.radius, "outer" if int(r.lane) == 2 else "middle"]
		var t := float(r.clear) * T
		table[name] = "clear in %.2f s after %.1f m, nose %.0f° in (%.0f° at the edge), tilt %.0f°, slowest %.1f m/s; after the step-out nose %.0f° in, front %.2f m and rear %.2f m out" % [t, r.travel, rad_to_deg(r.beta), rad_to_deg(r.beta_end), r.tilt, r.slowest,
			rad_to_deg(float(r.get("step_beta", 0.0))), float(r.get("step_front", 0.0)), float(r.get("step_rear", 0.0))]
		if int(r.lane) == 2:
			outer_times.append(t)
		check.ok("%s: the step-out reads before it goes: %.2f s after the call the nose is 8° or more in, the front's middle within 0.6 m of its lane line and the rear's 1 m or more out" % [name, Vehicle.SLIDE_STEP],
			rad_to_deg(float(r.get("step_beta", 0.0))) >= 8.0 and absf(float(r.get("step_front", INF))) <= 0.6 and float(r.get("step_rear", 0.0)) >= 1.0,
			"nose %.1f° in, front %.2f m, rear %.2f m out" % [rad_to_deg(float(r.get("step_beta", 0.0))), float(r.get("step_front", INF)), float(r.get("step_rear", 0.0))])
		var key := "outer" if int(r.lane) == 2 else "middle"
		worst[key] = [maxf(float(worst[key][0]), t), maxf(float(worst[key][1]), float(r.travel))]
		var limit := Vehicle.SLIDE_CLEAR_TIME if int(r.lane) == 2 else Vehicle.SLIDE_CLEAR_TIME_MIDDLE
		var travel := Vehicle.SLIDE_TRAVEL if int(r.lane) == 2 else Vehicle.SLIDE_TRAVEL_MIDDLE
		check.ok("%s: the whole hull is outside the paved edge within %.1f s and %.0f m" % [name, limit, travel],
			int(r.clear) >= 0 and t <= limit and float(r.travel) <= travel, "%.2f s, %.1f m" % [t, r.travel])
		_common(r, name)
	check.fact("slides (time to clear the edge, travel along the road)", table)
	check.fact("worst outer lane [s, m]", worst.outer)
	outer_times.sort()
	var median := (outer_times[outer_times.size() / 2] + outer_times[(outer_times.size() - 1) / 2]) * 0.5
	check.ok("from the outer lane the slide takes 1.3 to 1.5 s to clear the edge (the median of the 18 cases; slow enough to read)", median >= 1.3 and median <= 1.5,
		"median %.2f s, %.2f to %.2f s" % [median, outer_times[0], outer_times[-1]])
	check.fact("worst middle lane [s, m]", worst.middle)
	for r in runs.filter(func(r: Dictionary) -> bool: return r.has("extra")):
		var name := "%s %.1f m/s, %s" % [r.kind, r.speed, r.extra]
		match String(r.extra):
			"right-hand arc":
				check.ok(name + ": slide_wide() with no side goes to the left, the outside of a right-hand arc", float(r.dir) < 0.0 and int(r.clear) >= 0, "dir %.0f, clear in %.2f s" % [r.dir, float(r.clear) * T])
			"straight":
				check.ok(name + ": on a straight it goes to the right", float(r.dir) > 0.0 and int(r.clear) >= 0, "dir %.0f, clear in %.2f s after %.1f m" % [r.dir, float(r.clear) * T, r.travel])
			"cargo":
				check.ok(name + ": strapped cargo stays strapped (nothing loose on the road)", int(r.get("cargo_after", -1)) == int(r.cargo) and int(r.cargo) > 0 and int(r.loose) == 0,
					"%d strapped before, %d after, %d loose" % [r.cargo, r.get("cargo_after", -1), r.loose])
			"follower":
				check.ok(name + ": the van behind it in its lane stops treating it as its leader on the tick of the call", not bool(r.led))
		_common(r, name)

func _common(r: Dictionary, name: String) -> void:
	check.ok(name + ": it never crosses into the lane inside its own", float(r.inner) >= float(r.rig.road.lane_offset(int(r.lane))) * float(r.dir) - Road.LANE_WIDTH * 0.5,
		"innermost corner %.2f m, lane line %.2f m" % [r.inner, float(r.rig.road.lane_offset(int(r.lane))) * float(r.dir) - Road.LANE_WIDTH * 0.5])
	check.ok(name + ": the rear steps out: the nose turns 15 to 35° toward the inside of its travel", rad_to_deg(r.beta) >= 15.0 and rad_to_deg(r.beta) <= 35.0, "%.1f°" % rad_to_deg(r.beta))
	check.ok(name + ": no wreck, no roll-over (tilt under 40°) and no stop while on the road", String(r.wrecked) == "" and float(r.tilt) < 40.0 and float(r.slowest) > 8.0,
		"wreck '%s', tilt %.1f°, slowest %.1f m/s" % [r.wrecked, r.tilt, r.slowest])
	check.ok(name + ": over the edge, never back, fallen off the map (Traffic removed it)", int(r.clear) >= 0 and not bool(r.back) and int(r.gone) >= 0,
		"back %s, removed %.1f s after the call" % [r.back, float(int(r.gone) - int(r.called)) * T])
	check.ok(name + ": sliding, one slid signal, still on the vehicles layer", int(r.signals) == 1 and int(r.layer) == Layers.VEHICLES, "%d signals, layer %d" % [r.signals, r.layer])

## The same call on the same tick twice, each in a fresh world: the same path.
func _repeat() -> void:
	var paths := []
	for i in 2:
		world.free()
		world = Node3D.new()
		world.name = "World"
		root.add_child(world)
		await physics_frame
		var runs := await _drive([{"kind": "flatbed", "speed": 27.5, "radius": 45.0, "arc": 90.0, "lane": 1}, {"kind": "tanker", "speed": 22.5, "radius": 90.0, "arc": -90.0, "lane": 0}] as Array[Dictionary], true)
		paths.append(runs.map(func(r: Dictionary) -> Array: return [r.called, r.path]))
	var worst := 0.0
	var same := true
	for j in 2:
		same = same and paths[0][j][0] == paths[1][j][0] and (paths[0][j][1] as Array).size() == (paths[1][j][1] as Array).size() and (paths[0][j][1] as Array).size() > 300
		if same:
			for k in (paths[0][j][1] as Array).size():
				worst = maxf(worst, (paths[0][j][1][k] as Vector3).distance_to(paths[1][j][1][k]))
	check.ok("the same slide twice (the same call on the same tick, a fresh world each time) follows the same path", same and worst == 0.0, "largest difference %.6f m over 3 s" % worst)
