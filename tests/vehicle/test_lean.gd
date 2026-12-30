## The lean on a tight bend. The lean is drawn: the
## model and the strapped cargo's models roll, the collision hull does not.
##   1. The hull stays level across: its roll against the road on a 45 m bend
##      at 27.5 m/s (and every other bend here) stays under 1.5°, for every
##      kind the levels drive.
##   2. The drawn lean (Vehicle.lean) for each radius and speed: about 3° at
##      150 m and 22.5 m/s, 7 to 8.5° at 45 m and 22.5 to 27.5 m/s, never past
##      Vehicle.LEAN_CAP_DEG; to the outside of the bend both ways; eased in
##      and out (no snap at the arc's ends); none at all on a 220 m arc (an
##      upper road's swing) or a 500 m one: the bend model runs only under
##      200 m.
##   3. The drawn roof stays over the hull's roof: at each vehicle's largest
##      drawn lean, read from the models' transforms, the drawn main top is
##      within 0.05 m sideways of the hull's at its centre line and within
##      0.2 m up or down at its edges; strapped cargo's models roll with it.
##   4. A runner (the real Player, standing still with no input) on a van's
##      roof and on an empty flatbed's deck is carried round the whole 45 m
##      arc at 27.5 m/s: still grounded on the same vehicle at the end, moved
##      less than 0.25 m in the vehicle's frame, never thrown, never dead.
##   5. In the style of tests/edge_jumps.gd: a jump pressed 0.5 m and 0.05 m
##      before each side edge of a van's roof on a 45 m arc at 27.5 m/s, left
##      and right, through real key and mouse events, has edge_jumps' take-off
##      numbers, a press 0.5 m before is a "jump" and one 0.05 m before is the
##      same kind of take-off as on a straight at that speed (no roof taken
##      for a rounded lip).
##   6. A wreck's drawn lean eases out; spilled crates' models start where
##      they were drawn and come level with their bodies (nothing snaps).
## The player runs on the shipped default movement preset. Counted in physics
## ticks; no clock is read.
extends SceneTree

const T := 1.0 / 120.0

var check: Check
var lab: Lab

func _initialize() -> void:
	await process_frame
	check = Check.new("vehicle/test_lean")
	Tuning.pin(Tuning.default_preset())
	lab = Lab.make(self)
	await _angles()
	await _wreck_and_spill()
	await _riders()
	lab.queue_free()
	await physics_frame
	await _edge_jumps()
	check.finish(self)

## How far the hull rolls against the road (rad, positive to the right).
static func hull_roll(v: Vehicle) -> float:
	return asin(clampf(v.global_transform.basis.y.dot(v.road.path.right(v.s)), -1.0, 1.0))

## The models' roll on the hull now, read from the model's transform.
static func drawn_roll(v: Vehicle) -> Transform3D:
	return v.visual.transform * (v.visual.get_meta("lean_rest") as Transform3D).affine_inverse()

## Each case: [radius, arc (+ left), speed, lane, kinds]. Each vehicle on its
## own road, all driven at once.
func _angles() -> void:
	var three: Array[String] = ["van", "flatbed", "tanker"]
	var cases := [[150.0, 90.0, 22.5, 1, three], [150.0, -90.0, 27.5, 1, three], [90.0, 90.0, 22.5, 1, three], [60.0, -90.0, 22.5, 1, three],
		[45.0, 90.0, 22.5, 1, three], [45.0, -90.0, 22.5, 1, three], [45.0, 90.0, 27.5, 1, three], [45.0, -90.0, 27.5, 1, three], [45.0, 90.0, 18.0, 1, three],
		[45.0, 90.0, 27.5, 0, BendRig.KINDS], [45.0, -90.0, 27.5, 2, ["van"] as Array[String]],
		[220.0, 30.0, 27.5, 1, three], [500.0, 30.0, 27.5, 1, three]]
	var runs: Array[Dictionary] = []
	var n := 0
	for c: Array in cases:
		for kind: String in c[4]:
			var rig := BendRig.make(lab, Vector3(float(n % 6) * 1000.0, 0.0, float(n / 6) * 700.0), c[0], c[1])
			n += 1
			var v := rig.spawn(kind, c[3], 25.0, c[2])
			runs.append({"v": v, "rig": rig, "kind": kind, "radius": c[0], "arc": c[1], "speed": c[2], "lane": c[3],
				"peak": 0.0, "wrong": 0.0, "step": 0.0, "roll": 0.0, "mid": [], "centre": 0.0, "edge": 0.0, "cargo": 0.0, "at_peak": 0.0})
	var tick := 0
	var busy := true
	while busy and tick < 120 * 30:
		await physics_frame
		tick += 1
		busy = false
		for r in runs:
			var v: Vehicle = r.v
			var rig: BendRig = r.rig
			if v.s > rig.arc_end() + 40.0:
				continue
			busy = true
			var out := signf(r.arc)      # a left bend leans right (+)
			var l := v.lean * out        # to the outside, positive
			if absf(v.lean) >= float(r.peak):
				r.peak = absf(v.lean)
				_roof(r, v)
			r.wrong = minf(float(r.wrong), l)
			r.step = maxf(float(r.step), absf(v.lean - float(r.get("prev", v.lean))))
			r.prev = v.lean
			r.roll = maxf(float(r.roll), absf(hull_roll(v)))
			r.model = bool(r.get("model", false)) or v._bent or v._lean_target != 0.0 or v.lean != 0.0
			if v.s > rig.arc_start() + 20.0 and v.s < rig.arc_end() - 10.0:
				(r.mid as Array).append(l)
	for r in runs:
		var mid: Array = r.mid
		var mean := 0.0
		for x: float in mid:
			mean += x
		r.mean = rad_to_deg(mean / maxf(mid.size(), 1.0))
	var middle := runs.filter(func(r: Dictionary) -> bool: return int(r.lane) == 1)
	var by := func(radius: float, speed: float) -> Array:
		return middle.filter(func(r: Dictionary) -> bool: return r.radius == radius and r.speed == speed)
	var table := {}
	var rolls := {}
	for r in runs:
		var name := "%s %.0f m %s %.1f m/s lane %d" % [r.kind, r.radius, "left" if r.arc > 0.0 else "right", r.speed, r.lane]
		table[name] = "%.2f° held, %.2f° peak" % [r.mean, rad_to_deg(r.peak)]
		rolls[name] = "%.2f°" % rad_to_deg(r.roll)
	check.fact("drawn lean by kind and bend", table)
	check.fact("the hull's largest roll against the road", rolls)
	# 1. The hull.
	for r in runs.filter(func(r: Dictionary) -> bool: return r.radius == 45.0 and r.speed == 27.5):
		check.at_most("45 m %s at 27.5 m/s, lane %d: the %s's hull rolls under 1.5° (degrees)" % ["left" if r.arc > 0.0 else "right", r.lane, r.kind], rad_to_deg(r.roll), 1.5)
	var worst_roll := 0.0
	for r in runs:
		worst_roll = maxf(worst_roll, rad_to_deg(r.roll))
	check.at_most("every bend, every kind: the hull rolls under 1.5° (degrees)", worst_roll, 1.5)
	# 2. The drawn lean.
	for r in by.call(150.0, 22.5):
		check.close("150 m at 22.5 m/s: the %s is drawn leaning about 3° to the outside" % r.kind, float(r.mean), 3.0, 0.75)
	for speed: float in [22.5, 27.5]:
		for r in by.call(45.0, speed):
			check.ok("45 m %s at %.1f m/s: the %s is drawn leaning 6.5 to 8.5° to the outside" % ["left" if r.arc > 0.0 else "right", speed, r.kind],
				float(r.mean) >= 6.5 and float(r.mean) <= 8.5, "%.2f°" % r.mean)
	var tighter := true
	for kind: String in ["van", "flatbed", "tanker"]:
		var lean_of := func(radius: float, speed: float) -> float:
			return float(middle.filter(func(r: Dictionary) -> bool: return r.kind == kind and r.radius == radius and r.speed == speed and r.arc > 0.0)[0].mean)
		tighter = tighter and lean_of.call(45.0, 27.5) > lean_of.call(45.0, 22.5) and lean_of.call(45.0, 22.5) > lean_of.call(45.0, 18.0) \
			and lean_of.call(45.0, 22.5) > lean_of.call(90.0, 22.5) and lean_of.call(90.0, 22.5) > lean_of.call(150.0, 22.5)
	check.ok("more lean the tighter and the faster (45 m: 18 < 22.5 < 27.5 m/s; at 22.5 m/s: 150 < 90 < 45 m)", tighter)
	var worst_peak := 0.0
	var worst_wrong := 0.0
	var worst_step := 0.0
	for r in runs:
		if r.radius < 200.0:
			worst_peak = maxf(worst_peak, rad_to_deg(r.peak))
			worst_wrong = minf(worst_wrong, rad_to_deg(r.wrong))
			worst_step = maxf(worst_step, rad_to_deg(r.step) * 120.0)
	check.fact("the largest drawn lean (degrees)", snappedf(worst_peak, 0.01))
	check.at_most("never past Vehicle.LEAN_CAP_DEG (every kind, every bend, the inner lane too)", worst_peak, Vehicle.LEAN_CAP_DEG + 0.001)
	check.at_least("never drawn leaning to the inside of a bend", worst_wrong, -0.001)
	check.at_most("eased: the drawn lean never changes faster than 30°/s (10° over a third of a second)", worst_step, 30.0)
	for r in runs.filter(func(r: Dictionary) -> bool: return r.radius >= 200.0):
		check.ok("a %.0f m arc at 27.5 m/s: the bend model stays off for the %s (no lean, the old wheels)" % [r.radius, r.kind], not bool(r.get("model", false)),
			"natural roll %.2f°" % rad_to_deg(float(r.roll)))
	# 3. The drawn roof over the hull's.
	var roofs := {}
	for r in runs.filter(func(r: Dictionary) -> bool: return r.radius < 200.0 and float(r.peak) > 0.0):
		var key := String(r.kind)
		if not roofs.has(key) or float(r.peak) > float(roofs[key].peak):
			roofs[key] = r
	for key: String in roofs:
		var r: Dictionary = roofs[key]
		check.ok("%s at its largest drawn lean (%.2f°): the drawn main top is within 0.05 m sideways of the hull's at its centre line and 0.2 m up or down at its edges" % [key, rad_to_deg(r.at_peak)],
			float(r.centre) <= 0.05 and float(r.edge) <= 0.2, "centre %.3f m sideways, edges %.3f m up or down" % [r.centre, r.edge])
		if key == "flatbed_crates":
			check.at_most("flatbed_crates: the strapped crates' models roll with the model (m off it)", float(r.cargo), 0.001)
	for r in runs:
		(r.rig as BendRig).road.queue_free()
		(r.rig as BendRig).traffic.queue_free()
	await lab.ticks(2)

## Where the drawn main top is against the hull's at this lean.
func _roof(r: Dictionary, v: Vehicle) -> void:
	var roll := drawn_roll(v)
	var top := {}
	var area := -1.0
	for t: Dictionary in v.hull.tops:
		var a := (float(t.x1) - float(t.x0)) * (float(t.z1) - float(t.z0))
		if not bool(t.get("cargo", false)) and a > area:
			area = a
			top = t
	var y := (float(top.y0) + float(top.y1)) * 0.5
	var z := (float(top.z0) + float(top.z1)) * 0.5
	var mid := Vector3((float(top.x0) + float(top.x1)) * 0.5, y, z)
	var edge := 0.0
	for x: float in [float(top.x0), float(top.x1)]:
		var p := Vector3(x, y, z)
		edge = maxf(edge, absf((roll * p - p).y))
	r.centre = absf((roll * mid - mid).x)
	r.edge = edge
	r.at_peak = v.lean
	var cargo := 0.0
	for m in v.cargo_visuals:
		var drawn: Transform3D = m.transform
		var want: Transform3D = roll * (m.get_meta("lean_rest") as Transform3D)
		cargo = maxf(cargo, drawn.origin.distance_to(want.origin) + (drawn.basis.x - want.basis.x).length() + (drawn.basis.y - want.basis.y).length())
	r.cargo = cargo

## A flatbed with crates leaning on a 45 m arc is wrecked: its drawn lean eases
## out at the lean's rate (no snap), and each spilled crate's model starts where
## it was drawn and comes level with its own body within Vehicle.CARGO_EASE.
func _wreck_and_spill() -> void:
	var rig := BendRig.make(lab, Vector3(0.0, 0.0, -6000.0), 45.0, 90.0)
	var v := rig.spawn("flatbed_crates", 1, 25.0, 27.5)
	while v.s < rig.arc_start() + 30.0:
		await physics_frame
	var before := v.lean
	var drawn: Array[Transform3D] = []
	for m in v.cargo_visuals:
		drawn.append(m.global_transform)
	var models: Array[Node3D] = v.cargo_visuals.duplicate()
	v.wreck("event")
	var jump := 0.0
	for i in models.size():
		jump = maxf(jump, models[i].global_transform.origin.distance_to(drawn[i].origin))
	var step := 0.0
	var prev := v.lean
	var ticks := 0
	while v.lean != 0.0 and ticks < 240:
		await physics_frame
		ticks += 1
		step = maxf(step, absf(v.lean - prev))
		prev = v.lean
	var level := 0.0
	for m in models:
		if is_instance_valid(m):
			level = maxf(level, m.transform.origin.length() + (m.transform.basis.y - Vector3.UP).length())
	check.ok("a wreck leaning %.1f°: the drawn lean eases out (at most %.2f° a tick, gone in %d ticks)" % [rad_to_deg(before), rad_to_deg(step), ticks],
		absf(before) > deg_to_rad(5.0) and v.lean == 0.0 and rad_to_deg(step) <= Vehicle.LEAN_RATE_DEG * T + 0.001)
	check.at_most("its spilled crates' models start where they were drawn (m moved on the tick of the spill)", jump, 0.001)
	check.at_most("...and are level with their bodies once the lean is gone (m and basis off)", level, 0.001)
	rig.road.queue_free()
	rig.traffic.queue_free()
	await lab.clear()

## The runner on a van's roof and on a flatbed's deck round 45 m at 27.5 m/s,
## left and right. One at a time (the player is one body).
func _riders() -> void:
	for kind: String in ["van", "flatbed"]:
		for arc: float in [90.0, -90.0]:
			await _ride(kind, arc)

func _ride(kind: String, arc: float) -> void:
	var name := "a runner standing on a %s round 45 m %s at 27.5 m/s" % [("van's roof" if kind == "van" else "flatbed's deck"), "left" if arc > 0.0 else "right"]
	var rig := BendRig.make(lab, Vector3(0.0, 0.0, -3000.0), 45.0, arc)
	var v := rig.spawn(kind, 1, 5.0, 27.5)
	await lab.ticks(10)
	var spot := v.stand_point()
	var p := lab.spawn_player(v.global_transform * (spot + Vector3.UP * 0.05), 0.0, v.velocity_at(v.global_transform * spot))
	p.kill_height = -1000.0
	lab.release_all()
	var thrown := false
	var off_ticks := 0
	var start := Vector3.INF
	var drift := 0.0
	var peak_lean := 0.0
	var tick := 0
	while v.s < rig.arc_end() + 30.0 and tick < 120 * 12:
		await physics_frame
		tick += 1
		thrown = thrown or p.thrown_time > 0.0 or int(p.stats.throws) > 0
		var local := v.global_transform.affine_inverse() * p.global_position
		if v.s < rig.arc_start() - 10.0:
			start = local                  # settled on the straight: measure from here
			continue
		if not start.is_finite():
			continue
		drift = maxf(drift, (local - start).length())
		peak_lean = maxf(peak_lean, absf(v.lean))
		if not (p.on_ground and p.ground == v):
			off_ticks += 1
	check.ok(name + ": still standing on the same vehicle at the end", p.on_ground and p.ground == v and p.alive, "on ground %s, alive %s" % [p.on_ground, p.alive])
	check.at_most(name + ": moved in the vehicle's own frame (m)", drift, 0.25)
	check.ok(name + ": never thrown, never dead, never off it for more than 2 ticks", not thrown and p.alive and off_ticks <= 2 and p.death_reason == "",
		"thrown %s, ticks off %d, death '%s', drawn lean up to %.1f°" % [thrown, off_ticks, p.death_reason, rad_to_deg(peak_lean)])
	check.fact("%s drift (m)" % name, snappedf(drift, 0.001))
	await lab.clear()

## Jumps off the side edges of a van on a 45 m arc at 27.5 m/s, the way
## tests/edge_jumps.gd jumps off a van on a 150 m one (its tolerances), on the
## shipped default preset. The same presses on a straight at the same speed
## are the reference: a press 0.05 m before an edge comes within a tick of the
## edge at this preset's run speed, so it may fire as "coyote" there too; on
## the arc each press must fire as the same kind as on the straight, and a
## press 0.5 m before must be a "jump".
func _edge_jumps() -> void:
	var edge_lab := EdgeLab.make(self, Tuning.DEFAULT)
	var t := Tuning.active()
	await physics_frame
	var straight := {}
	for arc: float in [0.0, 170.0, -170.0]:
		var wrong: Array[String] = []
		var rows: Array[String] = []
		var rolls := 0.0
		for edge: String in ["left", "right"]:
			for d: float in [0.5, 0.05]:
				var pieces: Array = [{"straight": 4000.0}] if arc == 0.0 else [{"straight": 250.0}, {"arc": arc, "radius": 45.0}, {"straight": 400.0}]
				await edge_lab.load_road([EdgeLab.vehicle("van", 1, 255.0, 27.5)], pieces)
				var v := edge_lab.mine
				await edge_lab.ticks(12)
				rolls = maxf(rolls, absf(hull_roll(v)))
				var r := await edge_lab.jump(edge, "turn", {"before": d}, "", false, 1)
				var key := "%s %.2f" % [edge, d]
				var row := "%s %.2f m: %s %.2f out %.2f up apex %.2f (drawn lean %.1f°, s %.0f)" % [edge, d, str(r.fired), r.take_out, r.take_up, r.apex, rad_to_deg(v.lean), v.s]
				rows.append(row)
				if arc == 0.0:
					straight[key] = r.how
					continue
				var in_arc := v.s < 250.0 + deg_to_rad(absf(arc)) * 45.0
				var want: String = "jump" if d >= 0.5 else String(straight.get(key, "jump"))
				if (r.fired as Array).is_empty() or r.how != want or absf(float(r.take_out) - t.run_speed) > 0.7 or absf(float(r.take_up) - t.jump_speed) > 0.2 or float(r.apex) < t.apex() - 0.06 or not in_arc:
					wrong.append("%s (want a %s)" % [row, want])
		var where := "a straight" if arc == 0.0 else "a 45 m %s arc" % ("left" if arc > 0.0 else "right")
		check.fact("jumps off the side edges of a van on %s at 27.5 m/s (run %.2f, jump %.2f m/s; hull roll up to %.2f°)" % [where, t.run_speed, t.jump_speed, rad_to_deg(rolls)], rows)
		if arc != 0.0:
			check.ok("a van on %s at 27.5 m/s: a press 0.5 m before either side edge is a full \"jump\", one 0.05 m before the same take-off as on a straight, all inside edge_jumps' tolerances" % where,
				wrong.is_empty(), "; ".join(wrong))
	edge_lab.game.queue_free()
	await process_frame
