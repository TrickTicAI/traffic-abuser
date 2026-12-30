## A test level for a lift finale that leaves the leaf empty (
## LevelLift.empty_leaf): the runner's own start van is the lift's last truck
## and the only vehicle the reroute parks up the leaf (the lift lists from 1 m
## behind the runner, and nothing else drives in L2). It parks at the crest,
## signals and falls off the leaf's right side, so when the plan ends the leaf
## stands empty. On the far bank, in L1, the "far" van waits, parked, until the
## runner is up the leaf, then drives on at its own speed and carries the
## runner over the line 60 m past the tip. Not a World 1 level.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-lift-last-truck-empty", "Empty Leaf").world(1, 8)
	b.idea("The runner rides the last truck up the leaf; it falls, and the receiver carries the runner home")
	b.look("night_port", "", "", "rain").music("w1").random_seed(118)
	b.road().lanes(2).straight(800) \
		.gap("lift", 420, 460).lift("lift", 420, 40, {"rate": 1.5, "max": 45, "delay": 1.0, "deadline_angle": 40, "lamps": 5,
			"fail": "Missed the last exit", "booms": 380, "lanes": [2], "from": -1, "to": 160, "reroute_delay": 0.5, "speed": 26,
			"water_from": 380, "water": 20}) \
		.last_truck("s1.start", 18.0) \
		.receiver("far")
	b.dress("port_approach").dress("viaduct_water", 420)
	b.stars(18.0, 30.0, 45.0)
	b.finish(520).kill_depth(4)

	b.section("s1").at(260)
	b.start_vehicle("van", 2, 18)
	# The far-bank receiver: parked past the tip until the runner is up the leaf.
	b.flow("far").lane(1).kinds(["van"]).speed(7).count(1).front(470).parked()
	b.event("e_lift").when_player_passes(290).raise("lift")
	b.event("e_far").when_player_passes(455).release("far")
