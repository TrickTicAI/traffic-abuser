## A test fixture, not a shipped level: every hazard the game builds, spaced
## along one straight road, plus a type it cannot build yet, a ramp and a gap.
## Only the start vehicle drives; the hazard tests bring their own platforms
## and vehicles.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-hazards", "Hazard Kit").world(1, 1).idea("Each hazard once")
	b.look("night_port").music("w1").random_seed(11)
	b.road().lanes(3).straight(1700).ramp("r1", 1300, 2, 8.0, 1.4).gap("gap1", 1300, 1308)
	b.stars(80.0, 100.0, 130.0)
	b.finish(1650).kill_depth(4.0)

	b.section("start").at(40)
	b.start_vehicle("van", 2, 20.0)
	b.hazard("g1", "low_gantry").at(200).all_lanes().warn(1.0)
	b.hazard("g2", "low_gantry").at(260).lanes([1]).param("sight", 20.0).warn(2.0)
	b.hazard("arm1", "barrier_arm").at(400).lanes([2, 3]).cycle(4.0, 1.6, 1.0).warn(0.8)
	b.hazard("rb1", "roadblock").at(600).lanes([1])
	b.hazard("cr1", "crate_spill").at(800).lanes([2]).param("count", 8).param("length", 16.0)
	b.hazard("box1", "falling_container").at(1000).lanes([3]).starts_off().warn(1.2)
	b.hazard("box2", "falling_container").at(1100).lanes([1]).cycle(6.0, 1.0, 3.0).warn(1.0)
	b.hazard("laser1", "laser_gate").at(1200).all_lanes().cycle(3.0, 1.0)
	b.event("drop").at_time(3.0).hazard("box1", "fire")
