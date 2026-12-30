## Fire: a fuel tanker's blast and the chain front, in the plan and in the
## running game, on World 1 level 7 (Tanker Run) and on a small fixture.
##
## The blast, to the maintainer's ruling: strobe to blast 2.0 s on every
## difficulty; it kills within 5 m of the tank's centre, throws outward and up
## at 18 m/s at 5 m falling smoothly to 6 m/s at 15 m, and wrecks vehicles
## within 8 m. The front: 60 m behind the runner when its event fires, 24 m/s,
## a tanker strobes when it is 40 m behind it, the 15 m behind it burn up to
## 4.5 m, a restart rebuilds it 40 m behind the checkpoint with the tankers it
## would have reached already burnt out. A landed container is in the plan and
## comes back on a restart after it. Steps physics ticks and plan steps; no clock.
extends "res://tests/level/check.gd"

const LEVEL := "res://tests/level/fixtures/build2/07_tanker_run.gd"
const LAB_LEVEL := "res://tests/level/fixtures/fire_lab.gd"
const TICK := 1.0 / 120.0
const STEP := 0.1

var lab: Lab
var run: LevelRun
var hz: LevelHazards
var player: Player
var struck_log: Array = []
var near_log: Array = []
var _props: Array[Node] = []

func _initialize() -> void:
	await process_frame
	_rule()
	_plan_blast()
	_plan_front()
	_plan_level()
	lab = Lab.make(self)
	await _game_blast()
	await _game_front_and_container()
	await _game_level()
	lab.release_all()
	done()

# ---- the ruling ------------------------------------------------------------------------

func _rule() -> void:
	var b: Dictionary = LevelCatalog.BLAST
	ok(float(b.fuse) == 2.0 and float(b.kill) == 5.0 and float(b.throw) == 15.0 and float(b.wreck) == 8.0, "the ruling: fuse 2.0 s, kill 5 m, throw to 15 m, wreck 8 m: %s" % [b])
	near(LevelFire.throw_speed(5.0), 18.0, 0.001, "a throw is 18 m/s at 5 m")
	near(LevelFire.throw_speed(15.0), 6.0, 0.001, "6 m/s at 15 m")
	near(LevelFire.throw_speed(10.0), 12.0, 0.001, "12 m/s half way")
	near(LevelFire.throw_speed(15.01), 0.0, 0.001, "and nothing beyond 15 m")
	var falling := true
	var smooth := true
	for i in 100:
		var d := 5.0 + 0.1 * float(i)
		falling = falling and LevelFire.throw_speed(d + 0.1) <= LevelFire.throw_speed(d)
		smooth = smooth and LevelFire.throw_speed(d) - LevelFire.throw_speed(d + 0.1) < 0.2
	ok(falling and smooth, "it falls smoothly in between (no step larger than 0.2 m/s in 0.1 m)")
	for difficulty: String in LevelCatalog.DIFFICULTIES:
		var plan := LevelPlan.make(LevelBuilder.from_script(LAB_LEVEL), difficulty)
		var sim := _sim(plan)
		var strobe := _first(_run_until(sim, 4.0), "strobe", "fuel#0")
		var boom := _first(sim.log, "explode", "fuel#0")
		ok(not strobe.is_empty() and not boom.is_empty() and is_equal_approx(float(boom.t) - float(strobe.t), 2.0),
			"on %s a tanker blows 2.0 s after its strobe starts (%s -> %s)" % [difficulty, strobe.get("t", -1), boom.get("t", -1)])

# ---- the plan: one blast ---------------------------------------------------------------

func _plan_blast() -> void:
	var def := LevelBuilder.from_script(LAB_LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "the fire lab is sound: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var sim := _sim(plan)
	_run_until(sim, 2.9)
	var fuel := sim.find("fuel#0")
	ok(not fuel.is_empty() and fuel.has("fuse_t") and not bool(fuel.wreck) and float(fuel.v) > 19.0,
		"a strobing tanker keeps driving until it blows (%.1f m/s)" % float(fuel.get("v", 0.0)))
	# Distances from the tank's centre to each van's body, just before the blast.
	var dist := {}
	for id: String in ["ahead#0", "behind#0", "across#0"]:
		var v := sim.find(id)
		dist[id] = LevelFire.body_distance(LevelFire.place(sim, fuel), LevelFire.place(sim, v), float(v.half), float(LevelCatalog.VEHICLES.van.width) * 0.5)
	_run_until(sim, 3.2)
	ok(sim.find("fuel#0").is_empty(), "the tanker is gone after its blast")
	for id: String in dist:
		var wrecked := bool(sim.find(id).get("wreck", false))
		ok(wrecked == (float(dist[id]) <= 8.0), "the plan %s a van whose body is %.1f m from the tank's centre (%s)" % ["wrecks" if wrecked else "spares", dist[id], id])
	ok(float(dist["ahead#0"]) > 6.5 and float(dist["ahead#0"]) < 8.0 and float(dist["behind#0"]) > 8.0 and float(dist["behind#0"]) < 10.5,
		"and the fixture brackets the 8 m line (%.1f m inside, %.1f m outside)" % [dist["ahead#0"], dist["behind#0"]])
	# What a blast does to a runner on the plan: LevelRoutes.killed_by reads the trace.
	var trace := plan.live_trace()
	var frame := {}
	for f: Dictionary in trace.frames:
		if f.has("blasts"):
			frame = f
			break
	ok(not frame.is_empty() and String(frame.blasts[0].id) == "fuel#0", "the trace records the blast in the frame it happens in")
	var spec: Dictionary = LevelCatalog.VEHICLES.van
	var c := Vector2(float(frame.blasts[0].s), float(frame.blasts[0].side))
	for case: Array in [[3.0, "killed", "killed"], [9.0, "thrown", ""], [16.5, "", ""]]:
		var rider := {"s": c.x + float(case[0]) + float(spec.length) * 0.5, "side": c.y, "off": false, "kind": "van", "id": "x"}
		var safe := LevelRoutes.killed_by(plan, frame, rider, spec, LevelRoutes.safe())
		var fast := LevelRoutes.killed_by(plan, frame, rider, spec, LevelRoutes.fast(4))
		ok(_says(safe, String(case[1])) and _says(fast, String(case[2])),
			"on a roof %.1f m from a blast the safe line is %s, a fast line %s" % [case[0], "'%s'" % safe, "'%s'" % fast])

# ---- the plan: the front, the chain, the container, the restart ------------------------

func _plan_front() -> void:
	var plan := LevelPlan.make(LevelBuilder.from_script(LAB_LEVEL), "standard")
	var sim := _sim(plan)
	var started := {}
	var line_then := NAN
	var runner_then := NAN
	var speeds: Array = []
	var arm_errors: Array = []
	var zone_ok := true
	var last := NAN
	var seen := 0
	while sim.time < 60.0:
		var before := {}
		for v: Dictionary in sim.vehicles:
			before[String(v.id)] = float(v.s)
		sim.step(STEP)
		var line := LevelFire.front_at(sim, "fire")
		if started.is_empty() and not is_nan(line):
			started = _first(sim.log, "front", "fire")
			line_then = line
			runner_then = sim.player_s
		elif not is_nan(line) and not is_nan(last) and line < 1200.0:
			speeds.append((line - last) / STEP)
		last = line
		for e: Dictionary in sim.log.slice(seen):
			if String(e.what) == "strobe" and String(e.id).begins_with("chain") and not is_nan(line):
				arm_errors.append(line - (float(sim.find(String(e.id)).s) - 40.0))
		seen = sim.log.size()
		if not is_nan(line):
			for v: Dictionary in sim.vehicles:
				# Nothing drives in the burning stretch: what the line reached is a wreck.
				if not v.has("prop") and float(v.s) - float(v.half) < line - 0.5 and not bool(v.wreck):
					zone_ok = false
	ok(not started.is_empty(), "the front starts when the runner passes its event")
	near(runner_then - line_then, 60.0 - 24.0 * STEP, 0.01, "60 m behind the runner (it has moved one step when first seen)")
	var lo := INF
	var hi := -INF
	for v: float in speeds:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	ok(speeds.size() > 100 and absf(lo - 24.0) < 0.001 and absf(hi - 24.0) < 0.001, "and moves at 24 m/s, step after step (%d steps, %.2f to %.2f)" % [speeds.size(), lo, hi])
	var armed := arm_errors.size() >= 3
	for e: float in arm_errors:
		# Within one step of the line reaching 40 m behind the tanker (closing at 14 m/s).
		armed = armed and e >= -0.001 and e <= (24.0 - 10.0) * STEP + 0.01
	ok(armed, "each tanker up the road strobes as the line comes within 40 m of it (%d tankers, line past the mark by %s m)" % [arm_errors.size(), arm_errors.map(func(e: float) -> float: return snappedf(e, 0.01))])
	var chain_ok := true
	var n := 0
	for e: Dictionary in sim.log:
		if String(e.what) == "strobe" and String(e.id).begins_with("chain"):
			var boom := _first(sim.log, "explode", String(e.id))
			chain_ok = chain_ok and not boom.is_empty() and is_equal_approx(float(boom.t) - float(e.t), 2.0)
			n += 1
	ok(chain_ok and n >= 3, "and blows 2.0 s later: the chain (%d blasts)" % n)
	ok(zone_ok, "whatever the line reaches is wrecked")
	var out := _first(sim.log, "front_out", "fire")
	ok(not out.is_empty() and is_nan(LevelFire.front_at(sim, "fire")), "the front burns out at its end (1,200 m, %.1f s)" % float(out.get("t", -1.0)))
	near(float(out.get("t", 0.0)), float(started.t) + (1200.0 - (line_then - 24.0 * STEP)) / 24.0, 0.11, "after exactly the time 24 m/s takes")
	var mid := plan.live_trace().frames[150] as Dictionary
	ok(mid.has("fronts") and mid.fronts.has("fire"), "the trace carries the line for the map, the validator and the bot's world")
	ok(LevelFire.chase_trigger(plan) == 300.0, "the validator knows the front starts where the runner is (at 300 m)")
	var paced := plan.paced_trace(1.5)
	var t_ref := float(_first(plan.live_trace().log, "front", "fire").t)
	var t_slow := float(_first(paced.log, "front", "fire").t)
	near(t_slow, t_ref * 1.5, 0.11, "for a runner 1.5 times slower it starts 1.5 times later (%.1f s against %.1f s)" % [t_slow, t_ref])

	# The container: in the plan from its landing, and L1 stops behind it.
	var landed := _first(sim.log, "landed", "fc.0.1")
	near(float(landed.get("t", 0.0)), 3.0, 0.001, "the container lands when its warning ends (3.0 s) and the plan keeps it")
	var sim2 := _sim(plan)
	_run_until(sim2, 12.0)
	var box := sim2.find("fc.0.1")
	ok(not box.is_empty() and bool(box.wreck) and float(box.v) == 0.0 and is_equal_approx(float(box.s), 520.0), "as a stopped wreck in L1 at 520 m")
	var stopped := 0
	var clear := true
	for v: Dictionary in sim2.vehicles:
		if String(v.id).begins_with("queue"):
			stopped += 1 if float(v.v) < 0.1 else 0
			clear = clear and float(v.s) + float(v.half) <= 520.0 - 6.0 - 3.9
	ok(stopped >= 3 and clear, "the L1 vans behind it stop short of it (%d stopped, none within 3.9 m)" % stopped)
	var hit := false
	for e: Dictionary in sim2.log:
		hit = hit or (["overlap", "pileup"].has(String(e.what)) and (String(e.id).begins_with("queue") or String(e.why).contains("fc.")))
	ok(not hit, "and nothing runs into it")

	# A restart at the checkpoint: built from the definition.
	var at_cp := _sim(plan)
	at_cp.formation(1)
	near(LevelFire.front_at(at_cp, "fire"), 560.0, 0.001, "at a restart the front stands 40 m behind the checkpoint")
	var behind := 0
	var fuel_near := 0
	var fused := 0
	for v: Dictionary in at_cp.vehicles:
		if v.has("prop"):
			continue
		behind += 1 if float(v.s) - float(v.half) <= 560.0 else 0
		fuel_near += 1 if LevelFire.is_fuel(v) and float(v.s) <= 600.0 else 0
		fused += 1 if v.has("fuse_t") else 0
	ok(behind == 0, "nothing is left behind the line")
	ok(fuel_near == 0 and fused == 0, "the tankers within 40 m of it have already burnt out, and none is strobing")
	ok(not at_cp.find("fc.0.1").is_empty(), "the container that landed before the restart is in the formation")
	var quiet := true
	var seen2 := at_cp.log.size()
	var first_boom := INF
	var t0 := at_cp.time
	while at_cp.time < t0 + 6.0:
		at_cp.step(STEP)
		for e: Dictionary in at_cp.log.slice(seen2):
			if String(e.what) == "strobe" and float(e.t) < t0 + LevelFire.RESTART_QUIET - 0.001:
				quiet = false
			if String(e.what) == "explode":
				first_boom = minf(first_boom, float(e.t) - t0)
		seen2 = at_cp.log.size()
	ok(quiet and first_boom >= LevelFire.RESTART_QUIET + 2.0 - 0.001, "after a restart nothing strobes for 1.5 s, so nothing blows for 3.5 s (first blast %.1f s in)" % first_boom)
	near(LevelFire.front_at(at_cp, "fire"), 560.0 + 24.0 * 6.0, 0.05, "and the front runs on from there at 24 m/s")

# ---- the plan: Tanker Run itself ----------------------------------------------------------

func _plan_level() -> void:
	var def := LevelBuilder.from_script(LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "Tanker Run is sound: %s" % [LevelBuilder.problems(def)])
	for id: String in ["ex_t", "fire", "g1", "fc1", "ex_last"]:
		ok(not def.find("hazards", id).is_empty(), "it has the hazard the document names '%s'" % id)
	for case: Array in [["easy", 22.0, 90.0], ["standard", 24.0, 60.0], ["brutal", 25.0, 60.0]]:
		var plan := LevelPlan.make(def, String(case[0]))
		var sim := _sim(plan)
		var first := NAN
		var first_runner := NAN
		var second := NAN
		while sim.time < 12.0:
			sim.step(STEP)
			var line := LevelFire.front_at(sim, "fire")
			if is_nan(first) and not is_nan(line):
				first = line
				first_runner = sim.player_s
			elif not is_nan(first) and is_nan(second):
				second = line
		near((second - first) / STEP, float(case[1]), 0.001, "%s: the front runs at %.0f m/s" % [case[0], case[1]])
		near(first_runner - first, float(case[2]) - float(case[1]) * STEP, 0.01, "%s: and starts %.0f m behind the runner" % [case[0], case[2]])
		ok(first_runner >= 300.0 and first_runner < 300.0 + 3.5, "%s: as the runner passes 300 m" % case[0])
	var plan := LevelPlan.make(def, "standard")
	var sim := _sim(plan)
	_run_until(sim, 60.0)
	var teach := _first(sim.log, "explode", "k_teach#0")
	var last := _first(sim.log, "explode", "k_last#0")
	ok(not teach.is_empty() and not last.is_empty(), "the lesson's tanker and the last tanker both blow")
	var l3 := plan.lane_offset(3.0)
	var l1 := plan.lane_offset(1.0)
	ok(float(teach.side) - l3 > 8.0 + 1.3 and float(teach.side) > 15.0, "the lesson blows on its slip road, out of reach of the lanes (%.1f m outside L3)" % (float(teach.side) - l3))
	ok(l1 - float(last.side) > 8.0 + 1.3 and l1 - float(last.side) < 15.0 and absf(float(last.side)) > 15.0,
		"the last one blows %.1f m outside L1: a throw for a runner in L1, out of reach of L2, no wreck in the lanes" % (l1 - float(last.side)))
	near(float(last.s), 1365.0, 8.0, "near 1,365 m (%.0f m)" % float(last.s))
	var by_set_piece := 0
	for e: Dictionary in sim.log:
		if String(e.what) == "wreck" and (String(e.why) == "explosion of k_teach#0" or String(e.why) == "explosion of k_last#0"):
			by_set_piece += 1
	ok(by_set_piece == 0, "neither wrecks a vehicle")
	near(float(_first(sim.log, "landed", "fc1.0.1").get("t", 0.0)), 32.0, 0.001, "the container lands in L1 at 32.0 s")
	ok(_first(sim.log, "overlap", "").is_empty(), "no driving vehicle runs into another")
	var out := _first(sim.log, "front_out", "fire")
	ok(not out.is_empty() and String(out.why).contains("1360"), "the front burns out at 1,360 m")
	# Standing still loses; the safe line stays ahead. (The validator's own rules 1 and 2 say
	# the same on three difficulties; here on the plan a three-star runner meets.)
	var trace := plan.live_trace()
	var start := LevelRoutes.start_vehicle(plan, 0)
	var idle := LevelRoutes.search(trace, start, 0.0, LevelRoutes.idle(0))
	ok(not bool(idle.finished) and (String(idle.end).contains("fire") or String(idle.end).contains("blast") or String(idle.end).contains("burnt")),
		"a rider who never moves is caught: %s" % idle.end)
	var cp := _sim(plan)
	cp.formation(1)
	near(LevelFire.front_at(cp, "fire"), 680.0, 0.001, "a restart at cp_fire has the front at 680 m, 40 m behind it")
	var near_fuel := 0
	for v: Dictionary in cp.vehicles:
		near_fuel += 1 if LevelFire.is_fuel(v) and float(v.s) <= 720.0 else 0
	ok(near_fuel == 0, "with every tanker within 40 m of the front burnt out")

# ---- the game: a blast ---------------------------------------------------------------------

func _game_blast() -> void:
	_open(LAB_LEVEL)
	var at := run.road.frame(900.0, 0.0).origin
	var measured: Array = []
	for case: Array in [[4.5, "kill"], [5.5, "throw"], [8.0, "throw"], [10.0, "throw"], [12.0, "throw"], [14.5, "throw"], [15.5, "near"], [17.0, "none"]]:
		await _restart()
		var dist: float = case[0]
		# The runner's centre exactly `dist` level metres from the blast, ahead of it.
		_platform(900.0 + dist - 1.5, 900.0 + dist + 1.5, 0.0, 0.3, 2.0)
		_runner(900.0 + dist, 0.0, 0.3)
		await _ticks(10)
		var before := player.linear_velocity
		var throws: int = player.stats.throws
		hz.explode("test", at)
		await _ticks(1)
		var gained := player.linear_velocity - before
		match String(case[1]):
			"kill":
				ok(not player.alive and player.death_reason == "explosion" and _count(struck_log, ["test", "kill"]) == 1, "game: a runner %.1f m from a blast dies" % dist)
			"throw":
				var want := LevelFire.throw_speed(dist)
				measured.append("%.1f m: %.1f m/s" % [dist, gained.length()])
				ok(player.alive and player.stats.throws == throws + 1 and absf(gained.length() - want) < 0.6,
					"game: %.1f m from a blast the runner is thrown at %.1f m/s (the ruling: %.1f)" % [dist, gained.length(), want])
				# Outward (the runner stands ahead of the blast: -z is ahead) and up.
				ok(gained.z < -0.5 * want and gained.y > 0.4 * want and absf(gained.x) < 0.5, "game: outward and up (%s)" % gained)
			"near":
				ok(player.alive and player.stats.throws == throws and _count(near_log, "test") == 1 and struck_log.is_empty(), "game: %.1f m away is a near miss, not a throw" % dist)
			"none":
				ok(player.alive and player.stats.throws == throws and near_log.is_empty() and struck_log.is_empty(), "game: %.1f m away nothing happens" % dist)
	print("  measured throws: ", ", ".join(measured))
	# Vehicles: measured from the blast's centre to the body.
	await _restart()
	var spots := {}
	for case: Array in [["in7", 7.0], ["out9", 9.0], ["far", 40.0]]:
		var v := run.traffic.spawn("van", 1, 940.0, 0.0)
		v.cruise_speed = 0.0
		var rear := v.hull.aabb.end.z                      # metres from its middle to its rear (+z is back)
		v.global_transform = run.road.frame(900.0 + float(case[1]) + rear, 0.0)
		v.reset_physics_interpolation()
		spots[case[0]] = v
	var side := run.traffic.spawn("van", 2, 900.0, 0.0)       # beside the blast, one lane over
	side.cruise_speed = 0.0
	await _ticks(20)
	var d7 := hz.blasts.call("body_distance", spots.in7, at) as float
	var d9 := hz.blasts.call("body_distance", spots.out9, at) as float
	var ds := hz.blasts.call("body_distance", side, at) as float
	hz.explode("test", at)
	await _ticks(3)
	ok((spots.in7 as Vehicle).is_wreck and (spots.in7 as Vehicle).wreck_reason == "explosion", "game: a van whose body is %.1f m from a blast is wrecked" % d7)
	ok(not (spots.out9 as Vehicle).is_wreck and not (spots.far as Vehicle).is_wreck, "game: one %.1f m away is not, nor one 40 m away" % d9)
	ok(side.is_wreck, "game: a van in the next lane beside it is (%.1f m)" % ds)
	ok(d7 > 6.5 and d7 < 8.0 and d9 > 8.0 and d9 < 9.5, "game: the two vans bracket the 8 m line (%.2f and %.2f m)" % [d7, d9])

	# The plan's own blast in the game: lamps from the strobe, the fireball at the fuse's end, the same wrecks.
	await _restart()
	var flashed_at := -1.0
	var blew_at := -1.0
	var moving := false
	while run.clock < 3.6:
		await _ticks(1)
		if flashed_at < 0.0 and (hz.blasts.get("warning_ids") as Array).has("fuel#0"):
			flashed_at = run.clock
		if flashed_at >= 0.0 and blew_at < 0.0 and run.bodies.has("fuel#0") and run.clock > 2.5:
			moving = (run.bodies["fuel#0"] as Vehicle).linear_velocity.length() > 15.0 and not (run.bodies["fuel#0"] as Vehicle).is_wreck
		if blew_at < 0.0 and not (hz.blasts.get("fireballs") as Array).is_empty():
			blew_at = run.clock
	near(flashed_at, 1.0, 0.11, "game: the tanker's lamps strobe from the moment the plan sets it off")
	near(blew_at, 3.0, 0.11, "game: and the fireball comes 2.0 s later")
	ok(moving, "game: it drives on, unwrecked, while it strobes")
	var hazard := hz.hazard("ex") as Hazard
	ok(hazard != null and String(hazard.get("tanker_id")) == "fuel#0" and absf(float(hazard.get("blows_at")) - blew_at) < 0.02,
		"game: hazard 'ex' names its tanker and the moment it blows (%s at %.2f s)" % [hazard.get("tanker_id") if hazard != null else "?", float(hazard.get("blows_at")) if hazard != null else -1.0])
	for id: String in ["ahead#0", "behind#0", "across#0"]:
		var body := run.bodies.get(id, null) as Vehicle
		var planned := bool(run.sim.find(id).get("wreck", false))
		ok(body != null and body.is_wreck == planned, "game and plan agree on %s: %s" % [id, "wrecked" if planned else "not wrecked"])
	var fb: Dictionary = {}
	while run.clock < 4.0:
		await _ticks(1)
		if not (hz.blasts.get("fireballs") as Array).is_empty():
			fb = (hz.blasts.get("fireballs") as Array)[0]
	ok(not fb.is_empty() and ((fb.parts as Array)[1][0] as MeshInstance3D).scale.x > 6.0, "game: the fireball is as wide as the wreck radius (%.1f m across) while it burns" %
		(((fb.parts as Array)[1][0] as MeshInstance3D).scale.x * 2.0 if not fb.is_empty() else 0.0))
	while run.clock < 6.2:
		await _ticks(1)
	ok((hz.blasts.get("fireballs") as Array).is_empty(), "game: and is gone 2.8 s after the blast, on the plan clock")

# ---- the game: the front and the container, on the fixture ---------------------------------

func _game_front_and_container() -> void:
	await _restart()
	var front := hz.hazard("fire") as Hazard
	ok(front != null and is_nan(float(front.get("line_s"))) and not (front.get("fire") as Node3D).visible and float(front.get("heat")) == 0.0, "game: no fire before the front starts")
	# The runner passes 300 m on a platform far above the road.
	_stand(305.0)
	await _ticks(13)
	var a := float(front.get("line_s"))
	var t_a := run.clock
	await _ticks(120)
	var b := float(front.get("line_s"))
	ok(not is_nan(a) and (front.get("fire") as Node3D).visible, "game: the wall of fire shows once it starts")
	ok(float(front.get("heat")) > 0.8 and (front.get("_embers") as CPUParticles3D).emitting, "game: 60 m ahead of it the sky is red and embers fly past (heat %.2f)" % float(front.get("heat")))
	near((b - a) / (run.clock - t_a), 24.0, 0.01, "game: its line moves at 24 m/s on the plan clock")
	near(a, LevelFire.front_at(run.sim, "fire", t_a), 0.001, "game: where the plan has it")
	var fire := front.get("fire") as Node3D
	near(run.road.track_s(fire.global_position, b), b, 0.05, "game: and the fire stands at the line")
	ok(front.volumes().size() == 1 and front.kill_boxes().size() == 1, "game: one deadly volume")
	var kb: AABB = front.kill_boxes()[0]
	near(kb.size.z, 15.0, 0.001, "game: 15 m deep")
	near(kb.size.y, 4.5, 0.001, "game: from the road to 4.5 m")
	near(kb.end.z, b, 0.001, "game: ending at the line")
	ok(kb.position.x <= run.road.lane_offset(0) - 1.8 and kb.end.x >= run.road.lane_offset(2) + 1.8, "game: across every lane")

	# A runner in the burning stretch dies; one above it or ahead of the line does not.
	for case: Array in [[-6.0, 3.0, true, "6 m behind the line on a 3 m roof"], [-6.0, 5.2, false, "above 4.5 m"], [6.0, 3.0, false, "6 m ahead of the line"]]:
		await _restart()
		_stand(305.0)
		await _ticks(60)
		# Put the runner beside the moving line, a fresh one each tick for a few ticks.
		var died := false
		for i in 12:
			var line := float(front.get("line_s"))
			_clear_props()
			_platform(line + float(case[0]) - 3.0, line + float(case[0]) + 3.0, 0.0, float(case[1]), 3.0)
			_runner(line + float(case[0]), 0.0, float(case[1]))
			await _ticks(1)
			died = died or not player.alive
			if died:
				break
		ok(died == bool(case[2]) and (not died or player.death_reason == "fire"), "game: a runner %s %s" % [case[3], "burns" if bool(case[2]) else "is safe"])

	# The container: it lands at 3.0 s, and a restart after that has it lying there.
	await _restart()
	var fc := hz.hazard("fc") as Hazard
	while run.clock < 3.3:
		await _ticks(1)
	var landed: Array = fc.get("landed")
	ok(landed.size() == 1, "game: the container has landed at 3.0 s")
	ok(not run.bodies.has("fc.0.1") and not run.sim.find("fc.0.1").is_empty(), "game: the plan's stand-in for it is not built as a vehicle")
	run.place(1)
	run.begin()
	_platform(590.0, 610.0, 7.0, 6.0)
	_runner(600.0, 7.0, 6.0)
	run.player_s = 600.0
	await _ticks(2)
	landed = fc.get("landed")
	ok(landed.size() == 1 and is_instance_valid(landed[0]), "game: after a restart at the checkpoint the landed container is there again")
	if landed.size() == 1:
		var where := run.road.track_s((landed[0] as Node3D).global_position, 520.0)
		near(where, 520.0, 0.3, "game: lying at 520 m")
		near(run.road.side_at((landed[0] as Node3D).global_position, where), run.road.lane_offset(0), 0.3, "game: in L1")
	near(float(front.get("line_s")), 560.0 + 24.0 * (run.clock - 17.0), 0.01, "game: and the front stands 40 m behind the checkpoint, moving again")
	ok((front.get("fire") as Node3D).visible, "game: on fire from the first frame")
	var queued := 0
	for id: String in run.bodies.keys():
		if id.begins_with("queue"):
			var body := run.bodies[id] as Vehicle
			queued += 1 if run.place_of(body).x + body.half_length <= 514.0 - 3.0 else 0
	var planned := 0
	for v: Dictionary in run.sim.vehicles:
		planned += 1 if String(v.id).begins_with("queue") else 0
	ok(queued == planned, "game: the L1 vans the plan still has stand behind it (%d of %d)" % [queued, planned])

# ---- the game: Tanker Run ---------------------------------------------------------------------

func _game_level() -> void:
	_open(LEVEL)
	ok(hz.problems.is_empty(), "game: every hazard of Tanker Run is built: %s" % [hz.problems])
	run.place(1)
	run.begin()
	_platform(710.0, 730.0, 9.0, 7.0)
	_runner(720.0, 9.0, 7.0)
	run.player_s = 720.0
	await _ticks(2)
	var front := hz.hazard("fire") as Hazard
	near(float(front.get("line_s")), 680.0 + 24.0 * (run.clock - 23.5), 0.01, "game: a restart at cp_fire has the fire 40 m behind the runner")
	ok((front.get("fire") as Node3D).visible, "game: and burning")
	var strobing: Array = []
	var fuel_close := 0
	for id: String in run.bodies.keys():
		var body := run.bodies[id] as Vehicle
		var pv := run.sim.find(id)
		if not pv.is_empty() and LevelFire.is_fuel(pv):
			fuel_close += 1 if run.place_of(body).x <= 720.0 else 0
			if pv.has("fuse_t"):
				strobing.append(id)
	ok(fuel_close == 0 and strobing.is_empty(), "game: no fuel tanker stands within 40 m of the fire, none strobes (%s)" % [strobing])
	var first_ball := -1.0
	while run.clock < 23.5 + 3.4:
		await _ticks(1)
		run.player_s = 720.0 + 29.0 * (run.clock - 23.5)
		if first_ball < 0.0 and not (hz.blasts.get("fireballs") as Array).is_empty():
			first_ball = run.clock - 23.5
	ok(first_ball < 0.0, "game: nothing blows in the first 3.4 s after the restart")
	# A boost truck's pad: +6 m/s along the truck, once per landing.
	run.place(0)
	run.begin()
	var truck: Vehicle = null
	for id: String in run.bodies.keys():
		if String((run.bodies[id] as Vehicle).get_meta("plan_kind", "")) == "boost_truck" and (truck == null or run.place_of(run.bodies[id]).x < run.place_of(truck).x):
			if run.place_of(run.bodies[id]).x > 60.0:
				truck = run.bodies[id]
	ok(truck != null, "game: there is a boost truck ahead of the start")
	if truck != null:
		var pad: Array = LevelCatalog.VEHICLES.boost_truck.pad
		var fired: Array = []
		hz.boost_pads.connect("boosted", func(vid: String) -> void: fired.append(vid))
		var mid := truck.global_transform * Vector3(0.0, 0.0, -(float(pad[0]) + float(pad[1])) * 0.5)
		player = lab.spawn_player(Vector3(mid.x, truck.global_position.y + float(LevelCatalog.VEHICLES.boost_truck.top) + 0.6, mid.z), 0.0, truck.linear_velocity)
		player.kill_height = -1000.0
		run.player_s = run.place_of(truck).x
		var forward := -truck.global_transform.basis.z
		var best := -INF
		var n := 0
		while n < 90 and fired.is_empty():
			await _ticks(1)
			n += 1
		for i in 3:
			await _ticks(1)
			best = maxf(best, (player.linear_velocity - truck.linear_velocity).dot(forward))
		ok(fired.size() == 1 and fired[0] == String(truck.get_meta("plan_id")), "game: landing on its pad fires the pad once (%s)" % [fired])
		near(best, float(LevelCatalog.VEHICLES.boost_truck.pad_speed), 1.0, "game: and the runner leaves it %.1f m/s faster along the truck" % best)
		await _ticks(40)
		ok(fired.size() == 1, "game: standing on does not fire it again")

# ---- helpers -----------------------------------------------------------------------------------

## "" wants nothing said; anything else must be in the text.
static func _says(text: String, want: String) -> bool:
	return text == "" if want == "" else text.contains(want)

## The runner on a platform 7 m above the road at `s`, to the right of the lanes.
func _stand(s: float) -> void:
	_clear_props()
	_platform(s - 10.0, s + 10.0, 9.0, 7.0)
	_runner(s, 9.0, 7.0)

func _sim(plan: LevelPlan) -> LevelSim:
	var sim := LevelSim.new(plan)
	sim.reset()
	return sim

func _run_until(sim: LevelSim, t: float) -> Array:
	while sim.time < t - 0.0001:
		sim.step(STEP)
	return sim.log

func _first(log: Array, what: String, id: String) -> Dictionary:
	for e: Dictionary in log:
		if String(e.what) == what and (id == "" or String(e.id) == id):
			return e
	return {}

func _open(path: String) -> void:
	if run != null and is_instance_valid(run):
		run.free()
	_clear_props()
	run = LevelRun.create(path)
	ok(run.problems.is_empty(), "%s loads: %s" % [path.get_file(), run.problems])
	root.add_child(run)
	run.build()
	hz = run.hazards as LevelHazards
	hz.near_miss.connect(func(hid: String) -> void: near_log.append(hid))
	hz.struck.connect(func(hid: String, effect: String) -> void: struck_log.append([hid, effect]))

## The level start: traffic rebuilt, hazards reset, the clock running, and
## the runner parked on a platform high above the road, out of everything's way.
func _restart() -> void:
	lab.release_all()
	_clear_props()
	run.place(0)
	run.begin()
	near_log.clear()
	struck_log.clear()
	_platform(10.0, 30.0, 9.0, 7.0)
	_runner(20.0, 9.0, 7.0)
	await _ticks(1)

func _clear_props() -> void:
	for p in _props:
		if is_instance_valid(p):
			p.free()
	_props.clear()

func _platform(s0: float, s1: float, side: float, top: float, width := 3.0) -> void:
	var mid := (s0 + s1) * 0.5
	_props.append(lab.floor_box(run.road.frame(mid, side).origin + Vector3.UP * top, Vector3(width, 0.4, s1 - s0)))

func _runner(s: float, side: float, height: float, velocity := Vector3.ZERO) -> void:
	player = lab.spawn_player(run.road.frame(s, side).origin + Vector3.UP * (height + 0.01), 0.0, velocity)
	player.kill_height = -1000.0
	run.player_s = s

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		run.tick(player, TICK)

func _count(log: Array, entry: Variant) -> int:
	var n := 0
	for e: Variant in log:
		n += 1 if e == entry else 0
	return n
