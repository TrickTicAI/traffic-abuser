## A test level for the lift bridge's last truck and far-bank receiver
## (LevelLift's header, "THE LAST TRUCK" and "RECEIVERS"). A
## short two-lane road to a lift bridge: when the runner passes the trigger,
## the L2 vans ahead are parked up the rising leaf, the "crest" van leading
## them from the crest. Eighteen seconds after the trigger it signals (horn,
## hazard lights) and falls off the leaf's near (right) side into the water. On
## the far bank, in L1, the "far" van waits, parked, until the runner is up the leaf, then
## drives on at its own speed (the lift leaves it alone): the last jump is from
## the crest van onto it, and it carries the runner over the line 60 m past
## the leaf's tip, too far for a leap through the gate. Not a World 1 level.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-lift-last-truck", "Last Truck").world(1, 8)
	b.idea("The last truck crests the rising leaf with the runner and falls; the runner leaps to the moving receiver")
	b.look("night_port", "", "", "rain").music("w1").random_seed(118)
	b.road().lanes(2).straight(800) \
		.gap("lift", 420, 460).lift("lift", 420, 40, {"rate": 1.5, "max": 45, "delay": 1.0, "deadline_angle": 40, "lamps": 5,
			"fail": "Missed the last exit", "booms": 380, "lanes": [2], "from": 20, "to": 160, "reroute_delay": 0.5, "speed": 26,
			"water_from": 380, "water": 20}) \
		.last_truck("crest", 18.0) \
		.receiver("far")
	b.dress("port_approach").dress("viaduct_water", 420)
	b.stars(18.0, 30.0, 45.0)
	b.finish(520).kill_depth(4)

	b.section("s1").at(260)
	b.start_vehicle("van", 2, 18)
	# L2: vans 4 m apart ahead of the start van, then the crest van at their head.
	b.flow("l2").lane(2).kinds(["van"]).speed(18).gap(4).fill_ahead_of("s1.start", 330)
	b.flow("crest").lane(2).kinds(["van"]).speed(18).count(1).ahead_of("l2", 4)
	# The far-bank receiver: parked past the tip until the runner is up the leaf.
	b.flow("far").lane(1).kinds(["van"]).speed(7).count(1).front(470).parked()
	b.event("e_lift").when_player_passes(290).raise("lift")
	b.event("e_far").when_player_passes(455).release("far")
