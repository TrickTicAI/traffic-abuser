## A test fixture, not a shipped level: a timed arm, a container an event
## drops, a fuel tanker and a plain van ahead, and a pickup, for the hooks the
## ability system has in a level (Freeze, Pulse hits, power tricks, pickups).
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-powers", "Powers").world(1, 1).idea("What the powers do to a level")
	b.look("night_port").music("w1").random_seed(5)
	b.road().lanes(3).straight(1700)
	b.stars(80.0, 100.0, 130.0)
	b.finish(1650).kill_depth(4.0)

	b.section("start").at(40)
	b.start_vehicle("van", 2, 20.0)
	b.vehicle("fuel", "fuel_tanker", 1, 110.0, 20.0)
	b.vehicle("plain", "van", 3, 110.0, 20.0)
	b.hazard("arm1", "barrier_arm").at(400).lanes([2, 3]).cycle(4.0, 1.6, 1.0).warn(0.8)
	b.hazard("box1", "falling_container").at(1000).lanes([3]).starts_off().warn(1.2)
	b.event("drop").at_time(3.0).hazard("box1", "fire")
	b.pickup("p_freeze", "freeze", 300, 2, 4.4)
	b.pickup("p_magnet", "coin_magnet", 320, 1, 4.4)
	b.coin("c1", 330, 2, 4.4)
