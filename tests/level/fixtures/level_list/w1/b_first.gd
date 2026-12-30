## A LevelList fixture: world 1, level 1, with a dare.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fx-w1-first", "First").world(1, 1).idea("The first one")
	b.road().straight(1000)
	b.stars(30.0, 45.0, 70.0).ranks(1000, 2000, 3000, 4000).finish(900)
	b.dare("no-double-jump", "Finish without a double jump")
	b.section("a").at(100)
	b.start_vehicle("van", 1, 20.0)
	b.coin("c1", 300, 2, 4.0)
