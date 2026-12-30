## A test fixture, not a shipped level: a straight road with a
## bulldozer. The runner starts on a van in the outer right lane; a convoy of
## vans 7 m apart drives beside and ahead of it there (hop along it to the
## finish at 560 m). A cluster of three vehicles drives up the bulldozer's
## lane ahead of the runner. When the runner passes 150 m the bulldozer
## appears blade first at 400 m, stands lit for its warning, then drives
## head-on down its lane: the cluster stops short of it, and it shoves each
## vehicle aside or off the road.
##
## make(variant):
##   ""        three lanes; the bulldozer in lane 2 shoves aside to the left,
##             into lane 1, which is empty there
##   "off"     three lanes; the bulldozer and the cluster in lane 1, shoved
##             off the road over the left edge
##   "two"     four lanes, the runner's convoy in lane 4; two bulldozers in
##             lanes 1 and 2 (shove "aside", side "out"): lane 1's cluster
##             goes off the left edge (no lane there), lane 2's aside into lane 3
##   "early"   as "", fired when the cluster is too close to stop: it runs into
##             the standing bulldozer during the warning (the validator refuses it)
##   "blocked" as "", with a van driving in lane 1 beside the cluster: the shove
##             aside would hit it (the validator refuses it)
## Written in the documents' units with the builder's words.
extends RefCounted

const PATH := "res://tests/level/hazards3/fixtures/dozer_road.gd"

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-dozer-road", "Dozer road").world(1, 1).idea("A bulldozer comes head-on down a lane and shoves the trucks aside")
	b.look("night_port").music("w1").random_seed(11)
	var lanes := 4 if variant == "two" else 3
	var mine := lanes
	b.road().lanes(lanes).straight(800)
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(560).kill_depth(4.0)

	b.section("start").at(40)
	b.flow("convoy").lane(mine).kinds(["van"]).speed(16).gaps([7]).front(175).count(10)
	b.start_on("convoy", 9)
	var dozer_lanes := [2]
	match variant:
		"off":
			dozer_lanes = [1]
		"two":
			dozer_lanes = [1, 2]
	var c := b.cluster("c").at(200).speed(16)
	for l: int in dozer_lanes:
		c.add("van", l).add("van", l, 12).add("flatbed", l, 26)
	if variant == "blocked":
		b.flow("beside").lane(1).kinds(["van"]).speed(16).front(172).count(1)
	var dz := b.hazard("dz", "bulldozer").at(400).lanes(dozer_lanes).warn(1.5).param("approach", 7.0).starts_off()
	dz.param("shove", "off" if variant == "off" else "aside")
	dz.param("side", "out" if variant == "two" else "left")
	b.event("e_dz").when_player_passes(250 if variant == "early" else 150).hazard("dz", "fire")

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
