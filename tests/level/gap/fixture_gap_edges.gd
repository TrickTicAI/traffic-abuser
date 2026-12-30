## A test fixture, not a shipped level: a three-lane road with
## three road ends, to see how their banks read (LevelGapEdges): "trench"
## from 300 to 340 m (the default edge), "canal" from 560 to 580 m (edge
## "water") and "plain" from 760 to 770 m (edge "none"). Vans in lane 2 drive
## into the trench and fall, as any gap has them. The runner stands on a
## parked van in lane 3 at 120 m.
##
## make(variant):
##   ""       as above
##   "none"   every gap with edge "none" (the plan must be the same)
##   "still"  no vans in lane 2 (nothing lies in the trench before its far wall)
## Written in the documents' units with the builder's words.
extends RefCounted

const PATH := "res://tests/level/gap/fixture_gap_edges.gd"
const TRENCH := [300.0, 340.0]
const CANAL := [560.0, 580.0]

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-gap-edges", "Gap edges").world(1, 1).idea("Road ends that read as road ends")
	b.look("night_port").music("w1").random_seed(4)
	var none := variant == "none"
	b.road().lanes(3).straight(1000) \
		.gap("trench", TRENCH[0], TRENCH[1], "none" if none else "trench") \
		.gap("canal", CANAL[0], CANAL[1], "none" if none else "water") \
		.gap("plain", 760, 770, "none")
	b.stars(50.0, 60.0, 70.0).ranks(100, 200, 300, 400)
	b.finish(950.0).kill_depth(4.0)
	b.section("start").at(110)
	b.start_on("stand", 0)
	b.vehicle("stand", "van", 3, 120, 0).parked()
	if variant != "still":
		b.flow("into").lane(2).kinds(["van", "flatbed"]).speed(18).gaps([10]).front(260).count(3)

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
