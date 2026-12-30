## A test fixture, not a shipped level: a drum on a roof (the
## barrels hazard's `roof` option, LevelRoofDrum). The runner starts on the
## last van of a convoy of ten vans 7 m apart in the right lane (hop along it
## to the finish at 560 m). Beside it, a little ahead in lane 2, cluster c: a
## tanker (vehicle 1) and a van behind it (vehicle 2). A drum rides strapped
## on the tanker's roof; when the runner passes 120 m its strap snaps, it
## rocks lit for the warning, then rolls across the tanker's roof to the left
## and falls off into the empty lane 1.
##
## make(variant):
##   ""        the drum on c's tanker rolls across, to the left
##   "along"   the drum on c's van (vehicle 2) rolls along its roof, off the rear
##   "ride"    the runner starts on the tanker and the drum is fired at once
##             (passing 90 m): the rider must leave in the warning
## Written in the documents' units with the builder's words.
extends RefCounted

const PATH := "res://tests/level/hazards3/fixtures/roof_drum.gd"

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-roof-drum", "Roof drum").world(1, 1).idea("A drum rolls across the roof ahead")
	b.look("night_port").music("w1").random_seed(13)
	b.road().lanes(3).straight(800)
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(560).kill_depth(4.0)

	b.section("start").at(40)
	b.flow("convoy").lane(3).kinds(["van"]).speed(16).gaps([7]).front(175).count(10)
	if variant == "ride":
		b.start_on("c", 1)
	else:
		b.start_on("convoy", 9)
	b.cluster("c").at(85).speed(16).add("tanker", 2).add("van", 2, 17)
	var rd := b.hazard("rd", "barrels").at(160).lanes([2]).warn(1.5).param("roof", "c").starts_off()
	if variant == "along":
		rd.param("vehicle", 2).param("roll", "along")
	else:
		rd.param("vehicle", 1).param("side", "left")
	b.event("e_rd").when_player_passes(90 if variant == "ride" else 120).hazard("rd", "fire")

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
