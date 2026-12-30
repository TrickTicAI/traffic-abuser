## A test fixture, not a shipped level: a load shed in a lane whose drivers
## have nowhere to go (`swerve_to` 0), so they stop short of it; a spill fired
## where no loaded truck is in range; and a parked flow an event releases.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-spill-stop", "Spill stop").world(1, 1).idea("A load goes and the lane behind it stops")
	b.look("night_port").music("w1").random_seed(5)
	b.road().lanes(2).straight(1200)
	b.stars(50.0, 70.0, 90.0)
	b.finish(1100).kill_depth(4.0)

	b.section("start").at(40)
	b.start_vehicle("van", 2, 20.0)
	b.flow("loads").lane(1).kinds(["van", "flatbed_crates", "van", "van"]).speed(20).gap(5).fill(-60, 400)
	b.flow("vans").lane(2).kinds(["van"]).speed(20).gap(8).fill(60, 400)
	b.flow("lot").lane(2).kinds(["van"]).speed(18).gap(4).fill_from(700, 740).parked()
	b.hazard("sp1", "load_spill").at(100).lanes([1]).param("ahead", 20).param("within", 80).warn(2.5)
	b.hazard("sp_none", "load_spill").at(200).lanes([2]).warn(2.5)
	b.event("e_sp1").when_player_passes(100).hazard("sp1", "fire")
	b.event("e_none").when_player_passes(200).hazard("sp_none", "fire")
	b.event("e_go").at_time(6.0).release("lot")
