## The collapse wave (hazard type `collapse_wave`, LevelCollapse and
## hazards/collapse_wave.gd) on 2-5's trestle fixture
## (tests/level/fixtures/w2_collapse.gd: 300-620 m, 8 segments of 40 m, fired
## when the runner passes 300 m, delay 2.0 s, 25 m/s):
##  - plan: segment k drops at fire + 2.0 + 1.6 k s; the hazard warns 1.0 s
##    before the first drop and is active until the last; the L3 carrier at
##    20 m/s beside the runner falls with segment 1, the van 40 m behind with
##    segment 0, the L1 carrier far behind drives into the hole, the van just
##    ahead at 25 keeps ahead; fall_in tells each one's fall in advance;
##  - the wave is known to the validator (it starts where the runner is) and
##    to the game's road (a gap under the segments);
##  - fall_in also tells when a truck too slow for a kicker's gap leaves its
##    lip (the bridge fixture), and not for one that makes it;
##  - game: a segment is solid road until it drops; it cracks, sags 0.3 m and
##    sheds dust in its last second; a truck standing on it falls when it
##    drops; a restart puts it back.
## Reads plan state and counts physics ticks only.
extends "res://tests/level/check.gd"

const FIXTURE := "res://tests/level/fixtures/w2_collapse.gd"
const BRIDGE := "res://tests/level/fixtures/w2_bridge.gd"
const FIRE_AT := 5.0

func _initialize() -> void:
	await process_frame
	_plan()
	_kicker()
	await _game()
	done()

func _wave(plan: LevelPlan) -> Dictionary:
	for h: Dictionary in plan.hazards:
		if String(h.id) == "trestle":
			return h
	return {}

func _plan() -> void:
	var def := LevelBuilder.from_script(FIXTURE)
	ok(def != null and LevelBuilder.problems(def).is_empty(), "the trestle fixture loads: %s" % [LevelBuilder.problems(def) if def != null else "no level"])
	var plan := LevelPlan.make(def, "standard")
	var h := _wave(plan)
	var spans := LevelCollapse.spans(h)
	ok(spans.size() == 8 and is_equal_approx(float(spans[0].a0), 300.0) and is_equal_approx(float(spans[7].a1), 620.0),
		"8 segments of 40 m from 300 to 620 m (%d)" % spans.size())
	ok(LevelCollapse.road_gaps(plan) == [[300.0, 620.0]], "the game's road has a gap under them: %s" % [LevelCollapse.road_gaps(plan)])
	near(LevelCollapse.chase_trigger(plan), 300.0, 0.001, "the wave starts where the runner is (chase trigger)")
	near(LevelValidator.Run.new(plan).chase_at, 300.0, 0.001, "the validator paces each runner's plan to it")
	# The runner stands still at the start, then is at 300 m at t = 5 s.
	var sim := LevelSim.new(plan)
	sim.follow_reference = false
	sim.reset()
	sim.player_s = 20.0
	var predicted := {}
	var seen := {}
	var states := {}
	var fired := NAN
	while sim.time < 30.0:
		if sim.time >= FIRE_AT - 0.001:
			sim.player_s = 300.0
		sim.step(LevelPlan.DT)
		if is_nan(fired) and not is_nan(LevelCollapse.fired_at(sim, h)):
			fired = LevelCollapse.fired_at(sim, h)
			for v: Dictionary in sim.vehicles:
				predicted[String(v.flow)] = sim.time + LevelCollapse.fall_in(sim, v, sim.time)
		if not is_nan(fired):
			for key: float in [1.05, 2.05, 2.0 + 1.6 * 7.0 + 1.05]:
				if not states.has(key) and sim.hazard_time() >= fired + key:
					states[key] = sim.hazard_state(h)
	near(fired, FIRE_AT, LevelPlan.DT + 0.001, "fired as the runner passes 300 m")
	var drops: Array = []
	for e: Dictionary in sim.log:
		if e.what == "collapse":
			drops.append(float(e.t))
		if e.what == "gone":
			seen[String(e.id).get_slice("#", 0)] = [float(e.t), String(e.why)]
	var on_time := drops.size() == 8
	for k in drops.size():
		on_time = on_time and absf(float(drops[k]) - (fired + 2.0 + 1.6 * k)) <= LevelPlan.DT + 0.001
	ok(on_time, "segment k drops at fire + 2.0 + 1.6 k s: %s" % [drops.map(func(t: float) -> String: return "%.1f" % (t - fired))])
	ok(states.get(1.05, "") == "warn" and states.get(2.05, "") == "active" and states.get(2.0 + 1.6 * 7.0 + 1.05, "") == "off",
		"warns 1.0 s before the first drop, active until the last: %s" % [states])
	for c: Array in [["l3", "segment "], ["l2b", "segment 0"], ["l1", "segment 0"]]:
		var got: Array = seen.get(String(c[0]), [])
		ok(not got.is_empty() and String(got[1]).contains(String(c[1])), "%s falls with %s: %s" % [c[0], c[1], got])
		if not got.is_empty():
			near(float(predicted.get(c[0], INF)), float(got[0]), 0.25, "  fall_in told it at the fire (%.1f s ahead)" % (float(got[0]) - fired))
	ok(not seen.has("l2"), "the L2 van just ahead at 25 m/s keeps ahead of the wave (%s)" % [seen.get("l2", "never falls")])
	ok(is_inf(float(predicted.get("l2", 0.0))), "  and fall_in says it never falls (%s)" % predicted.get("l2", "-"))

func _kicker() -> void:
	var def := LevelBuilder.from_script(BRIDGE)
	var plan := LevelPlan.make(def, "standard")
	var sim := LevelSim.new(plan)
	sim.reset()
	var lip := float(def.find_road("kickers", "deck_end").at)
	var van := {"id": "x#0", "kind": "van", "s": lip - 50.0, "v": LevelTuning.along(25.0), "side": def.lane_offset(2.0), "half": 3.0}
	var carrier := {"id": "y#0", "kind": "carrier", "s": lip - 50.0, "v": LevelTuning.along(30.0), "side": def.lane_offset(1.0), "half": 9.0}
	near(LevelCollapse.fall_in(sim, van, 0.0), 50.0 / LevelTuning.along(25.0), 0.01, "a van at 25 m/s 50 m before the lip leaves the road at the lip (fall_in)")
	ok(is_inf(LevelCollapse.fall_in(sim, carrier, 0.0)), "a carrier at 30 m/s that makes the gap does not (%s)" % LevelCollapse.fall_in(sim, carrier, 0.0))

func _game() -> void:
	var run := LevelRun.create(FIXTURE)
	ok(run.problems.is_empty(), "the trestle fixture runs: %s" % [run.problems])
	if not run.problems.is_empty():
		return
	root.add_child(run)
	run.build()
	run.place(0)
	run.traffic.rails_beyond = INF
	ok(not run.road.has_surface(400.0) and run.road.has_surface(299.0) and run.road.has_surface(621.0), "the road is a gap under the trestle")
	var node: Node = run.hazards.call("hazard", "trestle")
	ok(node != null and (node.get("segments") as Array).size() == 8, "the hazard builds 8 segments")
	if node == null:
		return
	var seg: Dictionary = node.segments[1]
	var shape := seg.shape as CollisionShape3D
	var home: Transform3D = seg.home
	# A truck standing on segment 1 (340-380 m, lane 2).
	var v := run.traffic.spawn("flatbed", 1, 362.0, 0.0)
	v.cruise_speed = 0.0
	var road_y := run.road.path.point(362.0).y
	var ticks := 0
	var fired := false
	var drop_t := NAN
	var cracked := false
	var sagged := 0.0
	var dusty := false
	var held_up := false
	var fell := false
	var collide_before := false
	var collide_after := true
	while ticks < 120 * 16:
		var focus := 300.0 if ticks >= 120 else 20.0
		run.watch(focus, 1.0 / 120.0)
		await physics_frame
		ticks += 1
		if OS.get_environment("TA_DEBUG") != "" and ticks % 30 == 0:
			print("t %d truck %s" % [ticks, str(v.global_position) + " s %.1f wheels %d" % [v.s, v.wheels_down] if is_instance_valid(v) else "gone"])
		if not fired and not is_nan(LevelCollapse.fired_at(run.sim, node.data)):
			fired = true
			drop_t = LevelCollapse.drop_time(run.sim, node.data, seg.span)
		if is_nan(drop_t):
			continue
		var u := run.hazard_clock - drop_t
		if u > -0.3 and u < -0.1:
			cracked = (seg.crack as Node3D).visible
			sagged = home.origin.y - (seg.root as Node3D).global_position.y
			dusty = (seg.dust as CPUParticles3D).emitting if seg.dust is CPUParticles3D else (seg.dust as Node3D).visible
			collide_before = not shape.disabled
			held_up = is_instance_valid(v) and v.global_position.y > road_y - 1.0
		if u > 0.2 and u < 0.3:
			collide_after = not shape.disabled
		if u > 0.0 and (not is_instance_valid(v) or v.global_position.y < road_y - 5.0):
			fell = true
		if u > 2.5:
			break
	ok(fired, "the wave fires as the runner passes 300 m in the game")
	ok(collide_before and held_up, "segment 1 is solid road until it drops: a truck stands on it (solid %s, truck at %s m against the road's %.1f)" % [
		collide_before, "%.1f" % v.global_position.y if is_instance_valid(v) else "gone", road_y])
	ok(cracked and dusty, "in its last second it shows its crack and sheds dust")
	near(sagged, 0.3 * 0.8, 0.1, "and sags toward 0.3 m")
	ok(not collide_after, "at the drop its body lets go")
	ok(fell, "the truck on it falls (gone from the road)")
	# A restart puts the trestle back.
	run.place(0)
	run.watch(20.0, 1.0 / 120.0)
	await physics_frame
	await physics_frame
	ok(not shape.disabled and (seg.root as Node3D).global_transform.origin.is_equal_approx(home.origin), "a restart puts segment 1 back whole and solid")
	if is_instance_valid(v):
		run.traffic.remove(v)
	run.queue_free()
	await physics_frame
