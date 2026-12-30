## A map test fixture, not a shipped level: a short two-lane road with a gap,
## a ramp and every hazard the game has built (plus one it has not), to
## stress the map's hazard symbols, states and labels.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-map-hazards", "Hazard Alley").world(1, 3).idea("Every hazard in a row on a short two-lane road, ending over a gap")
	b.look("night_port").random_seed(3)
	b.road().lanes(2).straight(520).gap("jump", 400, 425).ramp("kicker", 400, 2, 10.0, 1.6).surface_zone("ice1", 180, 230, "ice")
	b.stars(20.0, 26.0, 40.0)
	b.finish(500)

	b.section("go").at(20)
	b.start_vehicle("van", 1, 22.0)
	b.flow("left").lane(1).kinds(["van", "flatbed"]).speed(21.0).gap(10.0).front(200).count(8)
	b.flow("right").lane(2).kinds(["carrier"]).speed(24.0).gap(14.0).front(120).count(5).take_ramp("kicker", 30.0)
	b.hazard("gantry", "low_gantry").at(90).all_lanes()
	b.hazard("arm", "barrier_arm").at(150).all_lanes().cycle(3.0, 1.2, 0.4).warn(0.8)
	b.hazard("crates", "crate_spill").at(210).lanes([1])
	b.hazard("block", "roadblock").at(330).lanes([1])
	b.hazard("box", "falling_container").at(270).lanes([2]).starts_off().warn(1.2)
	b.hazard("laser", "laser_gate").at(370).all_lanes().cycle(2.0, 0.6).warn(0.6)
	b.event("drop").when_player_passes(220).hazard("box", "fire")
	b.event("open").at_time(6.0).hazard("laser", "off")
	b.coin("c1", 150, 1.5, 4.0)
	b.coin_arc("c-gap", 402, 424, 2, 5, 4.0, 2.0)
	b.line("safe", "safe").step(20, 1, "start van").step(300, 2, "away from the roadblock")
	b.line("fast", "fast").needs("double jump").step(20, 1).step(120, 2, "onto the carriers").step(400, 2, "off the ramp")
