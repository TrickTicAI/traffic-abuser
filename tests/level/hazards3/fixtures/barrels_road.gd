## A test fixture, not a shipped level: a straight road with
## rolling barrels. The runner starts on the last van of a convoy of ten vans
## 7 m apart in the outer right lane (hop along it to the finish at 560 m). A
## cluster of three vehicles drives up lane 2 ahead of the runner. When the
## runner passes 150 m the barrels appear at 400 m, stand lit for their
## warning, then roll head-on down lane 2 into the cluster.
##
## make(variant):
##   ""        three lanes; three barrels in lane 2 (oil, crate, oil): the first
##             wrecks c_1, the others smash on the wreck
##   "boom"    four lanes, the convoy in lane 4, the cluster and one explosive
##             drum in lane 1: it blows up at c_1 and wrecks what is in reach
##   "early"   as "", fired when the cluster is already at the barrels: they
##             are met during the warning (the validator refuses it)
## Written in the documents' units with the builder's words.
extends RefCounted

const PATH := "res://tests/level/hazards3/fixtures/barrels_road.gd"

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-barrels-road", "Barrels road").world(1, 1).idea("Barrels roll head-on down a lane into the trucks")
	b.look("night_port").music("w1").random_seed(13)
	var lanes := 4 if variant == "boom" else 3
	var mine := lanes
	var theirs := 1 if variant == "boom" else 2
	b.road().lanes(lanes).straight(800)
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(560).kill_depth(4.0)

	b.section("start").at(40)
	b.flow("convoy").lane(mine).kinds(["van"]).speed(16).gaps([7]).front(175).count(10)
	b.start_on("convoy", 9)
	b.cluster("c").at(200).speed(16).add("van", theirs).add("van", theirs, 12).add("flatbed", theirs, 26)
	var bz := b.hazard("bz", "barrels").at(400).lanes([theirs]).warn(1.5).param("approach", 9.0).starts_off()
	if variant == "boom":
		bz.param("count", 1).param("kinds", ["explosive"])
	else:
		bz.param("count", 3).param("gap", 6.0).param("kinds", ["oil", "crate"])
	b.event("e_bz").when_player_passes(250 if variant == "early" else 150).hazard("bz", "fire")

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
