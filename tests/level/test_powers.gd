## What the ability system does to a level of the level system (the four
## hooks it has there): a Freeze holds the level's hazards still on their own
## clock while traffic drives on; a Pulse shot sets off a fuel tanker of the
## plan and reaches a hazard part made for it; a trick made with a power pays
## into the level's score under the level's own rules; and a level lists
## pickups. The real Abilities node, the real level run, real bodies; reads
## state and steps physics ticks.
extends "res://tests/level/check.gd"

const TICK := 1.0 / 120.0
const LEVEL := "res://tests/level/fixtures/powers.gd"

## What a level run asks of the game that holds it.
class Holder extends Node:
	var abilities: Abilities
	var automated := false

## A hazard a shot trips.
class Trip extends Hazard:
	var hits := 0
	func pulsed(_at: Vector3, _direction: Vector3) -> void:
		hits += 1

var run: LevelRun
var player: Player
var ab: Abilities

func _initialize() -> void:
	await process_frame
	var lab := Lab.make(self)
	var holder := Holder.new()
	root.add_child(holder)
	ab = Abilities.new()
	holder.add_child(ab)
	holder.abilities = ab
	run = LevelRun.create(LEVEL)
	ok(run.problems.is_empty(), "the fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build(holder)

	# A level lists its pickups where the game puts them: a place along the road, a side, a height.
	var pickups: Array = run.def.data.pickups
	ok(pickups.size() == 2 and String(pickups[0].kind) == "freeze" and absf(float(pickups[0].side) - run.def.lane_offset(2.0)) < 0.001
		and absf(float(pickups[1].side) - run.def.lane_offset(1.0)) < 0.001 and float(pickups[0].height) == 4.4 and float(pickups[0].at) == 300.0,
		"the builder's pickups are in the level data by distance, side and height: %s" % [pickups])
	var kinds_known := true
	for kind: String in LevelCatalog.PICKUPS:
		kinds_known = kinds_known and AbilityData.PICKUPS.has(kind)
	ok(kinds_known and LevelCatalog.PICKUPS.size() == AbilityData.PICKUPS.size(), "the level catalog's pickup kinds are the ability system's")

	var start := run.place(0)
	player = lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	ab.bind(player)
	run.begin()
	var hz := run.hazards as LevelHazards
	var arm := hz.hazard("arm1") as Hazard
	var box := hz.hazard("box1") as Hazard
	ok(hz.is_in_group("hazards") and hz.has_method("set_frozen"), "the level's hazards are in the group a Freeze tells")

	# ---- Freeze ---------------------------------------------------------------------
	# The arm is down from 1.0 to 2.6 s of every 4 s. Frozen at 1.4 s for the pickup's 3 s.
	await _until(1.4)
	ok(arm.state == "active", "the arm is down at 1.4 s")
	var van_at := float(run.sim.find(String(start.get_meta("plan_id"))).s)
	ok(ab.give_pickup("freeze") and ab.press("pickup") and ab.hazards_frozen and run.hazards_frozen, "a Freeze reaches the level run")
	await _ticks(2)
	var held_clock := run.hazard_clock
	var held_angle := float(arm.get("angle"))
	var moved := 0.0
	var states := {}
	while run.clock < 4.0:
		await _ticks(1)
		moved = maxf(moved, absf(float(arm.get("angle")) - held_angle))
		states[arm.state] = true
	near(run.hazard_clock, held_clock, 0.0001, "the hazards' clock stands still while the plan clock runs on to %.1f s" % run.clock)
	ok(moved < 0.0001 and states.keys() == ["active"], "the arm does not move and stays down (it would have been up from 2.6 s): moved %.4f rad, states %s" % [moved, states.keys()])
	ok(LevelPlan.cycle_state(arm.data, run.clock) == "off", "(on the plan clock it would be up now)")
	var fires: Array = run.sim.hazard_switch("box1").fires
	ok(fires.size() == 1 and absf(float(fires[0]) - held_clock) < 0.12 and box.state == "warn",
		"a container an event drops during the Freeze starts its fall on the held clock and hangs there: fired at %s, state %s" % [fires, box.state])
	ok(float(run.sim.find(String(start.get_meta("plan_id"))).s) - van_at > 45.0, "traffic drives on: the start van went %.0f m in that time" \
		% (float(run.sim.find(String(start.get_meta("plan_id"))).s) - van_at))
	while ab.hazards_frozen and run.clock < 6.0:
		await _ticks(1)
	near(run.sim.hazard_delay, 3.0, 0.05, "the Freeze ends after its 3 s and the hazards are that much behind the plan clock")
	ok(not run.hazards_frozen, "and the level run knows it is over")
	await _until(4.8)
	ok(arm.state == "active" and box.state == "warn", "afterwards everything goes on from where it stopped: at 4.8 s the arm is still down (%s) and the container still on its way (%s)" % [arm.state, box.state])
	await _until(6.0)
	ok(arm.state == "off" and LevelPlan.cycle_state(arm.data, 6.0) == "active" and box.state == "active",
		"at 6.0 s the arm is up (unfrozen it would be down again) and the container has landed: arm %s, container %s" % [arm.state, box.state])

	# ---- power tricks ---------------------------------------------------------------
	var shown: Array = []
	run.score.trick.connect(func(n: String, pts: int, m: int) -> void: shown.append([n, pts, m]))
	var flow := run.score.flow
	var before := run.score.score
	ab.tricks.trick.emit("stomp", 100, "plain#0", "STOMP")
	ok(run.score.score - before == 100 * (1 + flow) and int(run.score.counts.get("stomp", 0)) == 1 and shown == [["STOMP", 100 * (1 + flow), 1 + flow]],
		"a trick made with a power pays into the level's score, times 1 + Flow, under its own name: %s" % [shown])
	ab.tricks.trick.emit("stomp", 100, "plain#0", "STOMP")
	ok(int(run.score.counts.get("stomp", 0)) == 1, "the same target pays the same trick once in 10 s")
	ab.tricks.trick.emit("power_hop", 50, "plain#0", "DASH HOP")
	ok(int(run.score.counts.get("power_hop", 0)) == 1 and String(shown[-1][0]) == "DASH HOP" and run.score.flow == flow,
		"a hop with a power pays its 50 and does not raise Flow by itself")

	# ---- Pulse ------------------------------------------------------------------------
	var fuel := run.body_of("fuel#0")
	var plain := run.body_of("plain#0")
	ok(fuel != null and plain != null, "the tanker and the van ahead are physical")
	before = run.score.score
	ab.pulse_hit.emit(plain, plain.global_position)
	ok(not bool(run.sim.find("plain#0").wreck) and run.score.score == before, "a Pulse shot at a van does nothing to the plan and pays nothing here")
	var shot_at := run.clock
	ab.pulse_hit.emit(fuel, fuel.global_position)
	ok(bool(run.sim.find("fuel#0").wreck) and fuel.is_wreck, "a Pulse shot at a fuel tanker sets it off: it is a wreck in the plan and in the world at once")
	ok(run.score.score - before == 75 * (1 + run.score.flow) and int(run.score.counts.get("pulse_hit", 0)) == 1 and String(shown[-1][0]) == "PULSE HIT",
		"and pays the Pulse hit")
	ab.pulse_hit.emit(fuel, fuel.global_position)
	ok(int(run.score.counts.get("pulse_hit", 0)) == 1, "once per tanker")
	var blew := -1.0
	while run.clock < shot_at + 2.6 and blew < 0.0:
		await _ticks(1)
		for e: Dictionary in run.sim.log:
			if String(e.what) == "explode" and String(e.id) == "fuel#0":
				blew = float(e.t)
	near(blew - shot_at, LevelSim.EXPLOSION_DELAY, 0.15, "it blows the tanker's own 2 s after the shot")
	ok(player.alive, "the runner, 60 m behind it, is untouched")

	# A hazard part made to take a shot passes it to its hazard; no part of today's hazards does.
	var trip := Trip.new()
	root.add_child(trip)
	var part := StaticBody3D.new()
	trip.add_child(part)
	trip.takes_pulses(part)
	ok(part.has_method("pulse_hit"), "a hazard part made with takes_pulses() is something a Pulse shot tells")
	part.call("pulse_hit", Vector3.ZERO, Vector3.FORWARD)
	ok(trip.hits == 1, "and the shot reaches its hazard")
	var takers := 0
	for body: Node in hz.find_children("*", "StaticBody3D", true, false):
		if body.has_method("pulse_hit"):
			takers += 1
	ok(takers == 0, "a beam, an arm or a container does not take a shot (and so pays no Pulse hit)")
	trip.queue_free()

	# ---- a restart ----------------------------------------------------------------------
	get_nodes_in_group("hazards").map(func(n: Node) -> void: n.call("set_frozen", true))
	ok(run.hazards_frozen, "frozen again")
	run.place(0)
	ok(not run.hazards_frozen and run.sim.hazard_delay == 0.0 and run.hazard_clock == run.clock, "a restart starts the hazards on the plan clock, not frozen")
	lab.release_all()
	done()

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		run.tick(player, TICK)

func _until(t: float) -> void:
	var guard := 0
	while run.clock < t and guard < 4000:
		await _ticks(1)
		guard += 1
