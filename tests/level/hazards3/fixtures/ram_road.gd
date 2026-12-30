## A test fixture, not a shipped level: a straight four-lane
## road with a cluster ram. The runner starts on the last van of a convoy of
## ten vans 7 m apart in lane 4 (hop along it to the finish at 560 m). A
## cluster of three vehicles drives up lane 2 ahead of the runner. When the
## runner passes 150 m the ram comes up beside the cluster in lane 3, keeps
## pace, lit, for its warning, then pushes the whole cluster to the left.
##
## make(variant):
##   ""          it pushes the cluster aside into lane 1, where it drives on
##   "off"       the cluster in lane 1, the ram in lane 2: off the left edge
##   "blocked"   as "", with a van in lane 1 beside the cluster: the push
##               would put the cluster into it (the validator refuses it)
##   "alongside" as "", with a van in lane 3 beside the cluster: the ram
##               would come up where it drives (the validator refuses it)
## Written in the documents' units with the builder's words.
extends RefCounted

const PATH := "res://tests/level/hazards3/fixtures/ram_road.gd"

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-ram-road", "Ram road").world(1, 1).idea("A ram pushes a whole cluster of trucks sideways")
	b.look("night_port").music("w1").random_seed(17)
	var theirs := 1 if variant == "off" else 2
	b.road().lanes(4).straight(800)
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(560).kill_depth(4.0)

	b.section("start").at(40)
	b.flow("convoy").lane(4).kinds(["van"]).speed(16).gaps([7]).front(175).count(10)
	b.start_on("convoy", 9)
	b.cluster("c").at(200).speed(16).add("van", theirs).add("van", theirs, 12).add("flatbed", theirs, 26)
	match variant:
		"blocked":
			b.flow("beside").lane(1).kinds(["van"]).speed(16).front(190).count(1)
		"alongside":
			b.flow("beside").lane(3).kinds(["van"]).speed(16).front(190).count(1)
	b.hazard("ram", "cluster_ram").at(300).lanes([theirs]).warn(1.5).param("cluster", "c").param("side", "left") \
		.param("shove", "off" if variant == "off" else "aside").starts_off()
	b.event("e_ram").when_player_passes(150).hazard("ram", "fire")

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
