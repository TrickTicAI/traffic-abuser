## A LevelList fixture for test_held_back: a sound level held back from the build.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fx-held", "Held").world(1, 2).idea("Not in the build yet")
	b.hold_back("it does not pass at the shipped preset yet")
	b.road().straight(1000)
	b.stars(40.0, 50.0, 80.0).finish(900)
	b.section("a").at(100)
	b.start_vehicle("van", 1, 20.0)
