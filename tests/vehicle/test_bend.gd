## Tight bends on wheels. Every built vehicle kind the
## level catalog drives takes a 90° arc of 45, 60, 90 and 150 m (the centre
## line's radius), left and right, entered from a straight and left onto one,
## at 18, 22.5 and 27.5 m/s, three abreast on a three-lane road (inner, middle
## and outer lane). Over the arc and 40 m of straight either side each one
## must hold:
##   - its middle within 0.5 m of its lane line,
##   - its speed within 1 m/s of cruise_speed (the plan does not slow for bends),
##   - no wreck (tilt, spin or impact) and all four wheels on the road,
##   - no touch with the vehicle beside it (the clearance between the boxes
##     round their hulls, every 6 ticks; the solver's own contact list is no
##     use here, it reports pairs within its 0.8 m speculative distance).
## tests/vehicle/test_bend_rails.gd runs the same on rails. Counted in physics
## ticks; no clock is read.
extends SceneTree

const SPEEDS: Array[float] = [18.0, 22.5, 27.5]
const RADII: Array[float] = [45.0, 60.0, 90.0, 150.0]
const MARGIN := 40.0              # metres of straight either side of the arc that count
const LANE_TOL := 0.5
const SPEED_TOL := 1.0

var rails := false
var check: Check

func test_name() -> String:
	return "vehicle/test_bend"

func _initialize() -> void:
	await process_frame
	check = Check.new(test_name())
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var runs: Array[Dictionary] = []
	var pairs: Array = []
	var n := 0
	for radius in RADII:
		for dir: float in [1.0, -1.0]:
			for speed in SPEEDS:
				for j in 3:
					var origin := Vector3(float(n % 9) * 1000.0, 0.0, float(n / 9) * 700.0)   # far enough apart that no two roads meet
					n += 1
					var rig := BendRig.make(world, origin, radius, 90.0 * dir)
					if rails:
						rig.traffic.focus_s = -100000.0
						rig.traffic.rails_beyond = 0.0
					var row: Array[Dictionary] = []
					for lane in 3:
						var kind: String = BendRig.KINDS[(j * 3 + lane) % BendRig.KINDS.size()]
						var v := rig.spawn(kind, lane, 0.0, speed)
						v.on_rails = rails
						var run := {"v": v, "kind": kind, "lane": lane, "radius": radius, "dir": dir, "speed": speed,
							"from": rig.arc_start() - MARGIN, "to": rig.arc_end() + MARGIN,
							"err": 0.0, "dv": 0.0, "wheels": 4, "touch": "", "clear": INF, "done": false, "wreck": "", "mode_ok": true}
						runs.append(run)
						row.append(run)
					pairs.append([row[0], row[1]])
					pairs.append([row[1], row[2]])
	var tick := 0
	var left := runs.size()
	while left > 0 and tick < 120 * 30:
		await physics_frame
		tick += 1
		left = 0
		for r in runs:
			if r.done:
				continue
			if not is_instance_valid(r.v):
				r.done = true
				r.touch = "fell off the road"
				r.err = INF
				continue
			var v: Vehicle = r.v
			left += 1
			if v.s < float(r.from):
				continue
			if v.s > float(r.to):
				r.done = true
				continue
			r.err = maxf(float(r.err), absf(v.side - v.lane_offset))
			r.dv = maxf(float(r.dv), absf(v.speed - v.cruise_speed))
			r.wheels = mini(int(r.wheels), v.wheels_down)
			r.mode_ok = bool(r.mode_ok) and v.on_rails == rails
			if v.is_wreck and String(r.wreck) == "":
				r.wreck = v.wreck_reason
		if tick % 6 == 0:
			for p: Array in pairs:
				var a: Dictionary = p[0]
				var b: Dictionary = p[1]
				if not is_instance_valid(a.v) or not is_instance_valid(b.v):
					continue
				var va: Vehicle = a.v
				if va.s >= float(a.from) and va.s <= float(a.to):
					var c := BendRig.clearance(va, b.v)
					a.clear = minf(float(a.clear), c)
					b.clear = minf(float(b.clear), c)
					if c <= 0.0 and String(a.touch) == "":
						a.touch = (b.v as Vehicle).name
	check.ok("every vehicle drove the whole arc and its straights within 30 s", left == 0, "%d left after %d ticks" % [left, tick])
	check.ok("every vehicle was %s the whole way" % ("on rails" if rails else "on its wheels"), runs.all(func(r: Dictionary) -> bool: return bool(r.mode_ok)))
	_report(runs)
	check.finish(self)

func _report(runs: Array[Dictionary]) -> void:
	var mode := "on rails" if rails else "on wheels"
	var worst := {}
	for radius in RADII:
		for dir: float in [1.0, -1.0]:
			for speed in SPEEDS:
				var group := runs.filter(func(r: Dictionary) -> bool: return r.radius == radius and r.dir == dir and r.speed == speed)
				var name := "%s, %.0f m %s at %.1f m/s" % [mode, radius, "left" if dir > 0.0 else "right", speed]
				var e := _max_of(group, "err")
				var dv := _max_of(group, "dv")
				var wrecks := group.filter(func(r: Dictionary) -> bool: return String(r.wreck) != "" or String(r.touch) == "fell off the road")
				var lifted := group.filter(func(r: Dictionary) -> bool: return int(r.wheels) < 4)
				var touched := group.filter(func(r: Dictionary) -> bool: return String(r.touch) != "")
				var gap := INF
				for r in group:
					gap = minf(gap, float(r.clear))
				check.ok("%s: every kind's middle stays within %.1f m of its lane line" % [name, LANE_TOL], float(e[0]) <= LANE_TOL, "worst %.3f m (%s)" % [e[0], e[1]])
				check.ok("%s: every kind's speed stays within %.1f m/s of cruise" % [name, SPEED_TOL], float(dv[0]) <= SPEED_TOL, "worst %.3f m/s (%s)" % [dv[0], dv[1]])
				check.ok("%s: no wreck, four wheels on the road throughout" % name, wrecks.is_empty() and lifted.is_empty(),
					"wrecks %s, lifted %s" % [_names(wrecks), _names(lifted)])
				check.ok("%s: side by side in neighbouring lanes, nobody touches (hull clearance every 6 ticks)" % name, touched.is_empty() and gap > 0.02,
					"touches %s, closest %.2f m" % [_names(touched), gap])
				for r in group:
					var k := "%s %.0f %.1f" % [r.kind, radius, speed]
					worst[k] = maxf(float(worst.get(k, 0.0)), float(r.err))
	check.fact("lane error by kind, radius and speed (m)", worst)

static func _max_of(group: Array, key: String) -> Array:
	var best := -1.0
	var who := ""
	for r: Dictionary in group:
		if float(r[key]) > best:
			best = float(r[key])
			who = "%s lane %d" % [r.kind, r.lane]
	return [best, who]

static func _names(group: Array) -> String:
	return "none" if group.is_empty() else ", ".join(group.map(func(r: Dictionary) -> String:
		if String(r.wreck) != "":
			return "%s lane %d %s" % [r.kind, r.lane, r.wreck]
		return "%s lane %d%s" % [r.kind, r.lane, (" touched " + String(r.touch)) if String(r.touch) != "" else " wheels %d" % r.wheels]))
