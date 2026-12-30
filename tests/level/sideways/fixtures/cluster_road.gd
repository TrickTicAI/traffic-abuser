## A test fixture, not a shipped level: a straight three-lane
## road with two small clusters and open road between them. Cluster c1 (four
## vehicles) carries the runner from the start; cluster c2 (three) is further
## up the road. make(variant) builds one of the variants the cluster and
## sideways tests need; "" is the plain clusters.
extends RefCounted

const PATH := "res://tests/level/sideways/fixtures/cluster_road.gd"

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-cluster-road", "Cluster road").world(1, 1).idea("Two small clusters of trucks with open road between")
	b.look("night_port").music("w1").random_seed(7)
	b.road().lanes(3).straight(1200)
	b.stars(40.0, 50.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(900.0).kill_depth(4.0)

	b.section("start").at(40)
	b.start_on("c1", 1)
	var c1 := b.cluster("c1").at(70).speed(18) \
		.add("flatbed", 2) \
		.add("van", 3, 4) \
		.add("flatbed", 2, 22) \
		.add("van", 1, 10)
	c1.on("easy", {"speed": 16})
	var c2 := b.cluster("c2").speed(18).add("flatbed", 1).add("van", 2, 9).add("flatbed", 3, 16).at(200)
	c2.on("brutal", {"shift": 6.0})
	match variant:
		"words":
			c1.wreck_at(600.0, 1.5)                   # vehicle 4, the last added
			c2.all_vehicles().wreck_at(700.0).only([1, 3])
			c2.slide_wide(500.0, 2.0, 1).every(2, 1)  # vehicle 2 only
		"one":
			b.cluster("solo").at(400).add("van", 2)
		"seven":
			var big := b.cluster("big").at(500).speed(18)
			for n in 7:
				big.add("van", 1 + n % 3, float(n / 3) * 12.0)
		"pile":
			b.cluster("pile").at(500).add("van", 2).add("van", 2, 5)

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
