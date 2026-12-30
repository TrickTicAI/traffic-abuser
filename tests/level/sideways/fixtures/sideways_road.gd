## A test fixture, not a shipped level: a straight three-lane
## road and one cluster of four. The runner starts on its flatbed in lane 2
## (vehicle 2). The van ahead of it in lane 3 (vehicle 1) cuts in to lane 2 at
## CUT_AT, into the short space in front of the flatbed; the flatbed in lane 3
## (vehicle 3) goes off the map to the right at OFF_AT; the van in lane 1
## (vehicle 4) changes to lane 2 at CHANGE_AT, behind the flatbed, and later
## swerves round to lane 1 and back at ROUND_AT. Further up, flow "late" (lane 1) is open
## road to leap to.
##
## make(variant) builds one of the variants the tests need; "" is the good
## level. Each broken one breaks one rule of LevelSideways (see test_plan).
extends RefCounted

const PATH := "res://tests/level/sideways/fixtures/sideways_road.gd"
const CUT_AT := 260.0
const OFF_AT := 380.0
const CHANGE_AT := 300.0
const ROUND_AT := 520.0

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-sideways-road", "Sideways road").world(1, 1).idea("A cluster where one truck cuts in and one goes off the map")
	b.look("night_port").music("w1").random_seed(9)
	var road := b.road().lanes(3)
	if variant == "bend":
		road.straight(OFF_AT - 40.0).arc(40, 300).straight(900)
	else:
		road.straight(1400)
	if variant == "exit":
		road.exit("ex_r", OFF_AT + 20.0, "right")
	b.stars(50.0, 60.0, 70.0).ranks(100, 200, 300, 400)
	b.finish(1000.0).kill_depth(4.0)

	b.section("start").at(40)
	b.start_on("c1", 2)
	var c := b.cluster("c1").at(100).speed(18)
	c.add("van", 3)
	c.cut_in(CUT_AT, 2, 0.6 if variant == "short" else 1.0)
	c.add("flatbed", 2, 2.0 if variant == "ram" else 12.0)
	c.add("flatbed", 2 if variant == "lane2" else 3, 30)
	c.off_map(OFF_AT, "right")
	c.add("van", 1, 40)
	c.lane_change(CHANGE_AT, 2).swerve_round(ROUND_AT, "left")
	if variant == "crowd":
		# A van driving in lane 2 right where vehicle 4 changes into it.
		b.vehicle("crowd", "van", 2, 62, 18)
	b.flow("late").lane(1).kinds(["flatbed"]).speed(18).gaps([30]).front(250).count(2)

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
