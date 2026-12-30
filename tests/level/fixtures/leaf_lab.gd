## A test fixture, not a shipped level: a spillway leaf (LevelLeaf) across L1
## and L2 at 200 m, its stop line at 198 m. L1: road trains and empty
## flatbeds (the catchers stop with their fronts 18 m past the leaf through a rise); L2:
## road trains. Steam jets in L3 at 300 m and in L2 at 360 m.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-leaf-lab", "Leaf lab").world(2, 8).idea("A hinged span that rises")
	b.look("night_port").music("w1").random_seed(8)
	b.road().lanes(3).straight(900)
	b.stars(40.0, 50.0, 70.0)
	b.finish(800).kill_depth(4.0)
	b.section("start").at(40)
	b.start_vehicle("van", 3, 15.0)
	# Rises at 3.0 s and every 8.0 s after (1.0 s up, 0.5 s held, 1.0 s down); bells 1.0 s before.
	b.hazard("leaf", "spillway_leaf").at(200).lanes([1, 2]).cycle(8.0, 2.5, 3.0).warn(1.0).param("behind", 60.0)
	b.flow("l1").lane(1).kinds(["double_trailer", "flatbed"]).speed(20.0).gap(8.0).front(120.0).count(8) \
		.queue(198, "leaf", {"accel": 4.0, "to_speed": 24.0, "catch": 18.0})
	b.flow("l2").lane(2).kinds(["double_trailer"]).speed(17.0).gap(6.0).front(100.0).count(5) \
		.queue(198, "leaf", {"accel": 4.0, "to_speed": 22.0})
	b.hazard("j1", "steam_jet").at(300).lanes([3]).cycle(2.4, 0.6, 0.0).warn(0.7)
	b.hazard("j2", "steam_jet").at(360).lanes([2]).cycle(2.4, 0.6, 1.2).warn(0.7)
