## A test fixture, not a shipped level: a fuel tanker that an event wrecks at
## 1 s, so it goes off 2 s later (LevelSim.EXPLOSION_DELAY).
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-tanker", "Tanker").world(1, 1).idea("A fuel tanker goes off")
	b.look("night_port").music("w1").random_seed(3)
	b.road().lanes(3).straight(800)
	b.stars(30.0, 40.0, 60.0)
	b.finish(700).kill_depth(4.0)

	b.section("start").at(40)
	b.start_vehicle("van", 2, 16.0)
	b.vehicle("fuel", "fuel_tanker", 1, 120.0, 16.0)
	b.event("boom").at_time(1.0).wreck("fuel", 0, 0.0)
