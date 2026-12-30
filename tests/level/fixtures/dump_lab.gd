## A test fixture, not a shipped level: dump trucks on a straight road. Three
## dumps in L2 at 21 m/s that kick at 120 m and 400 m; one dump in L3 at
## 17 m/s whose bed tips at 80 m and comes down at 600 m.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-dump-lab", "Dump lab").world(2, 2).idea("Beds that tip and kick")
	b.look("night_port").music("w1").random_seed(7)
	b.road().lanes(3).straight(1400)
	b.stars(40.0, 50.0, 70.0)
	b.finish(1300).kill_depth(4.0)
	b.section("start").at(40)
	b.start_vehicle("van", 1, 21.0)
	b.flow("kickers").lane(2).kinds(["dump_truck"]).speed(21.0).gap(9.0).front(80.0).count(3).kick([120.0, 400.0])
	b.flow("tipper").lane(3).kinds(["dump_truck"]).speed(17.0).gap(9.0).front(60.0).count(1).tip(80.0, 600.0)
