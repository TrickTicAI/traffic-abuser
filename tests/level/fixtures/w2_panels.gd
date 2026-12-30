## A test fixture, not a shipped level: four lanes; retaining panels close
## round L1 and L2 (the slot, 0.9 m out) from 100 to 400 m, and round L1
## alone 5.2 m apart (the needle, 0.8 m out) from 450 to 600 m.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-w2-panels", "Panels").world(2, 4).idea("Kickable retaining panels")
	b.look("night_port").random_seed(5)
	b.road().lanes(4).straight(700)
	b.stars(40.0, 50.0, 70.0).ranks(2000, 4000, 7000, 10000)
	b.finish(650)
	b.section("start").at(40)
	b.start_vehicle("van", 1, 16.0)
	b.panels("slot", 100, 400, [1, 2]).on("brutal", {"params": {"to": 400.0, "side": "both", "offset": 1.4}})
	b.panels("needle", 450, 600, [1], "both", 0.8)
