## A LevelList fixture: world 2, level 1.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fx-w2-first", "Third").world(2, 1).idea("World two")
	b.road().straight(1000)
	b.stars(35.0, 45.0, 70.0).finish(900)
	b.section("a").at(100)
	b.start_vehicle("van", 1, 20.0)
