## A test fixture, not a shipped level: fire in a small space. A fuel tanker
## in L1 that a hazard sets off, with vans at measured distances around it; a
## chain front that an event starts behind the runner; a container that lands
## in L1 before the checkpoint, so a restart there must rebuild it.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-fire-lab", "Fire lab").world(1, 1).idea("Blasts, a fire front and a landed container")
	b.look("night_port").music("w1").random_seed(5)
	b.road().lanes(3).straight(1600)
	b.stars(40.0, 50.0, 70.0)
	b.finish(1500).kill_depth(4.0)

	b.section("start").at(40)
	b.start_vehicle("van", 2, 20.0)
	# The blast: tanker "fuel" in L1, all at 20 m/s so the distances hold.
	b.vehicle("fuel", "fuel_tanker", 1, 200.0, 20.0)
	# The tank's centre is at 193.5 m (the tanker is 13 m long); a van is 7 m long and 2.5 m wide.
	b.vehicle("ahead", "van", 2, 207.5, 20.0)          # its rear 7 m ahead of the tank's centre: 7.4 m away
	b.vehicle("behind", "van", 2, 185.0, 20.0)         # its front 8.5 m behind it: 8.8 m away
	b.vehicle("across", "van", 3, 197.0, 20.0)         # two lanes over, level with the tank: 6 m away
	b.hazard("ex", "tanker_blast").at(260).lanes([1]).param("flow", "fuel").warn(2.0)
	b.event("e_ex").at_time(1.0).hazard("ex", "fire")
	# The front: slow tankers up the road in L3 for it to reach.
	b.flow("chain").lane(3).kinds(["fuel_tanker"]).speed(10.0).gap(40.0).fill(420.0, 800.0)
	b.hazard("fire", "fire_front").at(300).all_lanes().param("to", 1200)
	b.event("e_fire").when_player_passes(300).hazard("fire", "fire")
	# The container: lands in L1 at 3.0 s; the L1 vans behind it stop short.
	b.flow("queue").lane(1).kinds(["van"]).speed(20.0).gap(12.0).fill(330.0, 420.0)
	b.hazard("fc", "falling_container").at(520).lanes([1]).warn(1.5)
	b.event("e_fc").at_time(1.5).hazard("fc", "fire")

	b.section("cp").at(600).time(17.0)
	b.start_vehicle("van", 2, 20.0)
