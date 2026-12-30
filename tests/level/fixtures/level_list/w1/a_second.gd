## A LevelList fixture: world 1, level 2 (its file name sorts first on purpose).
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fx-w1-second", "Second").world(1, 2).idea("The second one")
	b.road().straight(1000)
	b.stars(40.0, 50.0, 80.0).finish(900)
	b.section("a").at(100)
	b.start_vehicle("van", 1, 20.0)
	b.coin_line("c", 200, 260, 2, 3, 4.0)
