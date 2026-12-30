## A test fixture, not a shipped level: a two-lane road with a
## one-lane upper road on the right (lane 3) from 200 to UPPER_TO m. The
## runner starts on the van "pier_van" on the upper road; a van "main" drives
## on the main road. Ridden past the upper road's end, the van leaves with its
## road and its roof is gone (the plan's routes: "left with the road").
extends RefCounted

const PATH := "res://tests/level/upper/fixtures_upper_end.gd"
const UPPER_TO := 420.0

func define(b: LevelBuilder) -> void:
	b.level("fixture-upper-end", "Upper end").world(1, 1).idea("Ride an upper road's van past the road's end")
	b.look("night_port").music("w1").random_seed(3)
	b.road().lanes(2).straight(1400).upper("pier", "right", 1, 200, UPPER_TO, [[200, 1.5], [UPPER_TO, 1.5]])
	b.stars(50.0, 60.0, 70.0).ranks(100, 200, 300, 400)
	b.finish(1100.0).kill_depth(4.0)
	b.section("start").at(220)
	b.start_on("pier_van", 0)
	b.vehicle("pier_van", "van", 3, 260, 18)
	b.vehicle("main", "van", 1, 250, 18)

static func make() -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.call("define", b)
	return b.build()
