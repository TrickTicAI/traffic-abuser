## A test fixture, not a shipped level: 2-5's trestle on its own. A collapse
## wave over 300-620 m (8 segments of 40 m) fired when the runner passes
## 300 m; segment k drops 2.0 + 1.6 k s later (a wave at 25 m/s). One truck
## per lane, placed so that at t = 5 s (when test_collapse moves the runner to
## 300 m) the L3 carrier at 20 m/s is beside the runner (it is caught), the L2
## van at 25 is just ahead (it keeps ahead), a second L2 van is 40 m behind
## (the first segment drops under it), and an L1 carrier at 26 far behind
## drives into the hole.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-w2-collapse", "Trestle").world(2, 5).idea("The trestle falls in behind you")
	b.look("dry_run").music("w2").random_seed(5)
	b.road().lanes(3).straight(300).straight(320).straight(400)
	b.stars(40.0, 50.0, 60.0)
	b.finish(900)
	b.section("start").at(20)
	b.start_vehicle("van", 2, 0.0)
	b.flow("l3").lane(3).kinds(["carrier"]).speed(20.0).front(210.0).count(1)
	b.flow("l2").lane(2).kinds(["van"]).speed(25.0).front(190.0).count(1)
	b.flow("l2b").lane(2).kinds(["van"]).speed(25.0).front(150.0).count(1)
	b.flow("l1").lane(1).kinds(["carrier"]).speed(26.0).front(0.0).count(1)
	b.hazard("trestle", "collapse_wave").at(300).all_lanes().warn(1.0) \
		.param("to", 620.0).param("segment", 40.0).param("front_speed", 25.0).param("delay", 2.0)
	b.event("wave").when_player_passes(300).hazard("trestle", "fire")
