## A LevelList fixture for test_held_back: an ordinary level.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fx-open", "Open").world(1, 1).idea("In the build")
	b.road().straight(1000)
	b.stars(40.0, 50.0, 80.0).finish(900)
	b.section("a").at(100)
	b.start_vehicle("van", 1, 20.0)
