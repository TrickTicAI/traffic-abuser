## One moving example of each kind, close enough to materialise together.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-fleet", "Fleet lab").world(2, 1)
	b.road().lanes(3).straight(650)
	b.stars(18, 24, 32).finish(600)
	b.section("start").at(50)
	b.start_vehicle("crane_truck", 2, 18)
	b.vehicle("saloon", "bus", 1, 50, 18)
	b.vehicle("wedge", "ramp_truck", 3, 50, 18)
	b.vehicle("tipper", "dump_truck", 1, 85, 18)
	b.vehicle("train", "double_trailer", 2, 85, 18)
