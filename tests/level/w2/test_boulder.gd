## Boulders (hazard type falling_object, LevelRocks), in the plan and in the
## running game, on the rock lab fixture: the warning time (release to
## impact), a chute's rock that stays and the traffic that goes round it, a
## boulder latched to one vehicle that lands where that vehicle is (the ring on
## a moving roof), a direct hit that kills, the throw within 5 m, the wreck,
## a fuel tanker's common fuse, the Big One's fixed rolling path, and the
## validator's proof that a ring on a roof leaves a way off. The plan and the
## game agree on each impact's time and place. Counts physics ticks and plan
## steps; no clock.
extends "res://tests/level/check.gd"

const LAB_LEVEL := "res://tests/level/fixtures/rock_lab.gd"
const TICK := 1.0 / 120.0
const STEP := 0.1

var lab: Lab
var run: LevelRun
var hz: LevelHazards
var player: Player
var struck_log: Array = []
var _props: Array[Node] = []

func _initialize() -> void:
	await process_frame
	var def := LevelBuilder.from_script(LAB_LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "the rock lab is sound: %s" % [LevelBuilder.problems(def)])
	if not LevelBuilder.problems(def).is_empty():
		done()
		return
	_catalog()
	_plan(def)
	_kills()
	_validator(def)
	lab = Lab.make(self)
	await _game()
	lab.release_all()
	done()

func _catalog() -> void:
	var k: Dictionary = LevelCatalog.HAZARDS.falling_object
	ok(bool(k.built) and String(k.effect) == "rock" and String(k.needs) == "forced_move" and float(k.params.size) == 3.0 and float(k.params.rattle) == 1.0,
		"falling_object is built: a 3.0 m rock, 1.0 s of rattle, a forced move")
	ok(LevelCatalog.BEHAVIOURS.has("go_round") and LevelCatalog.VEHICLES.has("boulder") and bool(LevelCatalog.VEHICLES.boulder.prop),
		"the go_round behaviour and the boulder prop are in the vocabulary")
	near(LevelRocks.THROW, 5.0, 0.0, "the impact throws within 5 m")
	ok(LevelRocks.THROW_OUT == 9.0 and LevelRocks.THROW_UP == 5.0, "at 9 m/s out and 5 up")

# ---- the plan ---------------------------------------------------------------------------

func _plan(def: LevelDef) -> void:
	var plan := LevelPlan.make(def, "standard")
	var sim := LevelSim.new(plan)
	sim.reset()
	var ch := _hazard(plan, "ch")
	var bl := _hazard(plan, "bl")
	# Warning time: from release (impact - 3.55) the hazard warns; then it lands.
	var states := {}	# "%.1f" plan time -> [chute, latched]
	var target_at := Vector2.ZERO
	var held_back := true
	while sim.time < 12.0 - 0.0001:
		sim.step(STEP)
		var t := "%.1f" % sim.time
		states[t] = [sim.hazard_state(ch), sim.hazard_state(bl)]
		if sim.time > 2.15 and sim.time < 5.5:
			held_back = held_back and float(sim.find("tail#0").cruise) <= float(sim.find("v0#0").v) * LevelRocks.HOLD_BACK + 0.01
		if t == "5.5":
			target_at = LevelFire.place(sim, sim.find("v0#0"))
	ok(states["0.4"][0] == "off" and states["0.5"][0] == "warn" and states["3.9"][0] == "warn" and states["4.0"][0] == "active",
		"the chute warns from its release at 0.45 s and lands at 4.0 s: %s" % [[states["0.4"][0], states["0.5"][0], states["3.9"][0], states["4.0"][0]]])
	ok(states["1.9"][1] == "off" and states["2.1"][1] == "warn" and states["5.5"][1] == "warn" and states["5.6"][1] == "active",
		"the latched one rings from 2.0 s and lands at 5.55 s (3.55 s: 1.0 s rattle, 2.55 s fall)")
	var imp := _first(sim.log, "impact", "bl.f0")
	ok(not imp.is_empty() and is_equal_approx(float(imp.t), 5.6), "it lands on the first plan step at or after 5.55 s (%s)" % imp.get("t", -1))
	var v0 := sim.find("v0#0")
	ok(bool(v0.get("wreck", false)) and String(v0.get("rock", "")) == "bl" and String(v0.why).begins_with("hit by boulder bl"),
		"it wrecks the one vehicle it is latched to, wherever it went, and lies on its wreck (%s)" % v0.get("why", ""))
	ok(not imp.is_empty() and absf(float(imp.s) - (target_at.x + 2.0)) < 2.5 and absf(float(imp.side) - target_at.y) < 0.2,
		"it lands where its target is (impact %.1f m side %.1f; the van was at %.1f m a step before)" % [float(imp.get("s", 0)), float(imp.get("side", 0)), target_at.x])
	ok(not bool(sim.find("esc#0").get("wreck", false)), "the escort alongside is not hit")
	var tail := sim.find("tail#0")
	ok(held_back, "the van following the target drops back to %.0f%% of its speed while the ring is on it" % (LevelRocks.HOLD_BACK * 100.0))
	var tail_crash := false
	for e: Dictionary in sim.log:
		tail_crash = tail_crash or ((e.what == "pileup" or e.what == "overlap") and String(e.id) == "tail#0")
	ok(not bool(tail.wreck) and not tail_crash, "and stops or goes round the wreck without running into it (now %.0f m)" % float(tail.s))
	ok(not v0.has("shove") and not v0.has("gone"), "a wreck in the middle lane stays where it is")
	# The chute's rock stays, one per chute, and traffic goes round it.
	var rock := sim.find("ch.rock")
	ok(not rock.is_empty() and String(rock.kind) == "boulder" and absf(float(rock.s) - 300.0) < 0.01 and int(rock.lane) == 3,
		"the chute's rock lies in L3 at 300 m")
	var rocks := 0
	for v: Dictionary in sim.vehicles:
		rocks += 1 if String(v.kind) == "boulder" else 0
	ok(rocks == 1, "later rocks of the chute land on the first: %d rock in the lane" % rocks)
	while sim.time < 30.0 - 0.0001:
		sim.step(STEP)
	var swerves := 0
	var backs := 0
	var crashes: Array = []
	for e: Dictionary in sim.log:
		if e.what == "swerve" and String(e.why).contains("round ch.rock"):
			swerves += 1
		if e.what == "back":
			backs += 1
		if (e.what == "pileup" or e.what == "overlap") and String(e.id).begins_with("l3#"):
			crashes.append(e)
	ok(swerves >= 3 and backs >= 3, "the L3 vans go round the rock by L2 and come back (%d out, %d back)" % [swerves, backs])
	ok(crashes.is_empty(), "none of them runs into it: %s" % [crashes])
	var passed := 0
	for v: Dictionary in sim.vehicles:
		if String(v.id).begins_with("l3#") and float(v.s) > 320.0 and not bool(v.wreck):
			passed += 1
	ok(passed >= 3, "%d L3 vans are past the rock and driving" % passed)
	# A fuel tanker hit by a boulder starts the common fuse: 2.0 s, then the blast.
	var hit := _first(sim.log, "wreck", "fx#0")
	var strobe := _first(sim.log, "strobe", "fx#0")
	var boom := _first(sim.log, "explode", "fx#0")
	ok(not hit.is_empty() and String(hit.why).contains("boulder bx") and not strobe.is_empty() and not boom.is_empty()
		and is_equal_approx(float(boom.t) - float(hit.t), 2.0),
		"a fuel tanker the boulder hits strobes and blows 2.0 s later (%s -> %s)" % [hit.get("t", -1), boom.get("t", -1)])
	ok(not sim.find("fx#0").has("shove"), "a fuel tanker is not knocked aside: it stays for its fuse")
	var off := _first(sim.log, "gone", "lone#0")
	var lone_hit := _first(sim.log, "impact", "bm.f0")
	ok(String(off.get("why", "")) == "knocked off the road" and not lone_hit.is_empty() and float(off.t) - float(lone_hit.t) < 1.0,
		"a van hit in the outer lane is knocked off the road's edge and gone within a second (%s at %s)" % [off.get("why", ""), off.get("t", -1)])
	# The Big One lands on the shoulder at 5.6 s and rolls across at 7 m/s.
	_big_one(def, "standard", 7.0)
	_big_one(def, "easy", 5.0)

func _big_one(def: LevelDef, difficulty: String, speed: float) -> void:
	var plan := LevelPlan.make(def, difficulty)
	var sim := LevelSim.new(plan)
	sim.reset()
	var path: Array = []
	while sim.time < 9.0 - 0.0001:
		sim.step(STEP)
		for rr: Dictionary in sim.rocks.rolling:
			path.append([sim.time, float(rr.s), float(rr.side)])
	var land := _first(sim.log, "impact", "big.f0")
	ok(not land.is_empty() and is_equal_approx(float(land.t), 5.6) and is_equal_approx(float(land.side), plan.lane_offset(3.0) + LevelRocks.SHOULDER),
		"%s: the Big One lands on the right shoulder at 5.6 s (%s)" % [difficulty, land])
	var straight := path.size() > 5
	for p: Array in path:
		straight = straight and is_equal_approx(float(p[1]), 900.0)
	var rate := (float(path[0][2]) - float(path[-1][2])) / (float(path[-1][0]) - float(path[0][0])) if path.size() > 1 else 0.0
	ok(straight and absf(rate - speed) < 0.01, "%s: it rolls left on a fixed line at 900 m, %.2f m/s" % [difficulty, rate])
	var off := _first(sim.log, "rolled_off", "big.f0")
	ok(not off.is_empty(), "%s: and leaves the road on the far side (%s)" % [difficulty, off.get("t", "never")])
	var van := _first(sim.log, "wreck", "rollhit#0")
	ok(not van.is_empty() and String(van.why).contains("boulder big"), "%s: it wrecks the van in its way (%s)" % [difficulty, van.get("why", "missed")])

## What the route search counts: a direct hit kills; the safe runner counts a throw within 5 m as the end.
func _kills() -> void:
	var spec: Dictionary = LevelCatalog.VEHICLES.van
	var frame := {"impacts": [{"id": "x.f0", "hazard": "x", "s": 100.0, "side": 0.0, "r": 1.5, "t": 1.0}]}
	var on := {"id": "a#0", "kind": "van", "s": 101.0, "side": 0.0}
	var near_van := {"id": "b#0", "kind": "van", "s": 100.0, "side": 3.6}
	var far_van := {"id": "c#0", "kind": "van", "s": 108.0, "side": 3.6}
	ok(LevelRocks.kills(null, frame, on, spec, LevelRoutes.fast(2)).begins_with("hit by"), "a runner on the vehicle it lands on dies")
	ok(LevelRocks.kills(null, frame, near_van, spec, LevelRoutes.safe()).begins_with("thrown"), "the safe runner beside it (3.6 m) is thrown")
	ok(LevelRocks.kills(null, frame, near_van, spec, LevelRoutes.fast(2)) == "", "a fast runner beside it rides the throw out")
	ok(LevelRocks.kills(null, frame, far_van, spec, LevelRoutes.safe()) == "", "8.8 m away nothing happens")
	ok(LevelRocks.kills(null, {}, {"id": "ch.rock", "kind": "boulder", "s": 0.0, "side": 0.0}, LevelCatalog.VEHICLES.boulder, LevelRoutes.fast(2)) != "",
		"a landed rock is no place to stand")

## Rule 3: the ring on the start van leaves a way off (the escort alongside); the lone van's does not.
func _validator(def: LevelDef) -> void:
	var plan := LevelPlan.make(def, "standard")
	var out: Array = []
	LevelRocks.check(plan, plan.live_trace(), out)
	var by := {}
	for f: Dictionary in out:
		by[String(f.ids[0])] = f
	ok(by.has("bl") and bool(by.bl.ok), "the validator proves the ring on the start van leaves a way off: %s" % by.get("bl", {}).get("text", ""))
	ok(by.has("bx"), "and checks the one on the fuel tanker: %s" % by.get("bx", {}).get("text", ""))
	ok(by.has("bm") and not bool(by.bm.ok), "and fails the ring on a van nobody can leave: %s" % by.get("bm", {}).get("text", ""))
	var esc := LevelRocks.escape(plan, plan.live_trace(), "v0#0", 2.0, 5.55)
	ok(bool(esc.ok) and float(esc.first) <= 2.6, "the way off is open from %.1f s, %s" % [float(esc.first), esc.to])

# ---- the game ---------------------------------------------------------------------------

func _game() -> void:
	_open(LAB_LEVEL)
	await _restart()
	var node: Hazard = hz.call("hazard", "bl")
	var chute: Hazard = hz.call("hazard", "ch")
	ok(node != null and chute != null and node.get_script().resource_path.ends_with("falling_object.gd"), "the game builds the boulders from falling_object.gd")
	var ring_off := INF
	var rock_at := Vector3.INF
	var impact_clock := -1.0
	while run.clock < 6.2:
		await _ticks(1)
		# Halfway through the latched one's warning: the ring sits on the start van's roof.
		if ring_off == INF and run.clock >= 3.8:
			var body := run.body_of("v0#0")
			var d: Dictionary = node.drops.values()[0] if not node.drops.is_empty() else {}
			if body != null and not d.is_empty():
				var top := body.global_transform * Vector3(0.0, body.hull.aabb.end.y, 0.0)
				ring_off = Vector2((d.ring as Node3D).global_position.x - top.x, (d.ring as Node3D).global_position.z - top.z).length()
		if not node.drops.is_empty():
			rock_at = ((node.drops.values()[0] as Dictionary).rock as Node3D).global_position
		if impact_clock < 0.0 and node.get("_done").has("f0"):
			impact_clock = run.clock
	ok(ring_off < 0.3, "the ring stays on the start van's roof while it drives (%.2f m off)" % ring_off)
	var plan_imp := _first(run.sim.log, "impact", "bl.f0")
	ok(impact_clock >= 5.55 - 0.001 and impact_clock < 5.55 + 0.02, "the game lands it at %.3f s, the plan at the step after 5.55 s (%.1f)" % [impact_clock, float(plan_imp.get("t", -1))])
	var at := run.road.frame(float(plan_imp.get("s", 0)), float(plan_imp.get("side", 0))).origin
	ok(rock_at != Vector3.INF and Vector2(rock_at.x - at.x, rock_at.z - at.z).length() < 1.5,
		"and where the plan has it: %.2f m apart (the plan lands it on its next 0.1 s step) game s %.2f side %.2f plan s %.2f side %.2f" % [Vector2(rock_at.x - at.x, rock_at.z - at.z).length(),
		run.road.track_s(rock_at, 150.0), run.road.side_at(rock_at, run.road.track_s(rock_at, 150.0)), float(plan_imp.get("s", 0)), float(plan_imp.get("side", 0))])
	var v0 := run.body_of("v0#0")
	ok(v0 != null and v0.is_wreck, "the start van is a wreck")
	ok(chute.get("_kept").has("ch.rock") and node.get("_kept").has("on:v0#0"), "the chute's rock lies in L3 and the latched one on the wreck, both solid")
	# A direct hit: a runner standing where the chute lands dies when it lands.
	await _restart()
	_platform(290.0, 310.0, run.def.lane_offset(3.0), 0.6, 2.0)
	_runner(300.0, run.def.lane_offset(3.0), 0.6)
	while run.clock < 4.1 and player.alive:
		await _ticks(1)
	ok(not player.alive and player.death_reason == "boulder" and run.clock >= 3.5, "a runner where the chute lands dies as it lands (%s at %.2f s)" % [player.death_reason, run.clock])
	# The throw: a runner 4 m beside the next chute impact is thrown, not killed.
	await _restart()
	_platform(290.0, 310.0, run.def.lane_offset(3.0) - 4.0, 0.6, 2.0)
	_runner(300.0, run.def.lane_offset(3.0) - 4.0, 0.6)
	while run.clock < 4.1:
		await _ticks(1)
	ok(player.alive and struck_log.has(["ch", "throw"]), "a runner 4 m from the impact is thrown and lives (%s)" % [struck_log])
	# The Big One in the game: it rolls across where the plan has it.
	while run.clock < 6.6:
		await _ticks(1)
	var big: Hazard = hz.call("hazard", "big")
	var kept: Dictionary = big.get("_kept")
	var plan_roll := LevelRocks.rolling_at(run.sim, "big.f0", run.hazard_clock)
	ok(kept.has("big.f0") and not plan_roll.is_empty(), "the Big One is rolling at 6.6 s")
	if kept.has("big.f0") and not plan_roll.is_empty():
		var g := (kept["big.f0"] as Node3D).global_position
		var want := run.road.frame(float(plan_roll[0]), float(plan_roll[1])).origin
		ok(Vector2(g.x - want.x, g.z - want.z).length() < 0.05, "in the game exactly where the plan rolls it")
	ok(not big.call("bot_drops").is_empty(), "the bot is told which lanes it will cross and when")

func _hazard(plan: LevelPlan, hid: String) -> Dictionary:
	for h: Dictionary in plan.hazards:
		if String(h.id) == hid:
			return h
	return {}

func _first(log: Array, what: String, id: String) -> Dictionary:
	for e: Dictionary in log:
		if String(e.what) == what and (id == "" or String(e.id) == id):
			return e
	return {}

func _open(path: String) -> void:
	run = LevelRun.create(path)
	ok(run.problems.is_empty(), "%s loads: %s" % [path.get_file(), run.problems])
	root.add_child(run)
	run.build()
	hz = run.hazards as LevelHazards
	hz.struck.connect(func(hid: String, effect: String) -> void: struck_log.append([hid, effect]))

func _restart() -> void:
	lab.release_all()
	for p in _props:
		if is_instance_valid(p):
			p.free()
	_props.clear()
	run.place(0)
	run.begin()
	struck_log.clear()
	_platform(10.0, 30.0, 9.0, 7.0)
	_runner(20.0, 9.0, 7.0)
	await _ticks(1)

func _platform(s0: float, s1: float, side: float, top: float, width := 3.0) -> void:
	_props.append(lab.floor_box(run.road.frame((s0 + s1) * 0.5, side).origin + Vector3.UP * top, Vector3(width, 0.4, s1 - s0)))

func _runner(s: float, side: float, height: float) -> void:
	player = lab.spawn_player(run.road.frame(s, side).origin + Vector3.UP * (height + 0.01), 0.0, Vector3.ZERO)
	player.kill_height = -1000.0
	run.player_s = s

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		run.tick(player, TICK)
