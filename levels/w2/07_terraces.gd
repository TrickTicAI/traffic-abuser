## Drop from the high road to the middle shelf and then the canyon floor.
extends RefCounted

const Merge = preload("res://src/level/rolling_merge.gd")

func define(b: LevelBuilder) -> void:
	b.level("w2-07-terraces", "Terraces").world(2, 7).rules("build3")
	b.idea("Drop from the high road to the middle shelf and then the canyon floor.")
	b.look("dry_run").music("w2").random_seed(207)
	b.dress("terraces").dress("canyon_right", 925)
	b.road().lanes(3).straight(880).arc(-35, 115).straight(440) \
		.terrace("middle", "left", 1, 5.5, 0, 920).terrace_end("middle", 790) \
		.terrace("summit", "left", 1, 11, 0, 565).terrace_end("summit", 417) \
		.gap("sinkhole", 375, 434, "none")
	b.stars(48, 50, 67).kill_depth(12)
	b.dare("no-checkpoint", "Finish without a restart")
	b.section("approach").at(40)
	var m := Merge.new(b, 16, 45)
	m.add("high", "carrier", -1, 0).leaves("brake")
	b.start_on("high", 0)
	b.extreme_beam(172, [-1], 4.0, 3.95, "summit")
	m.add("stone", "van", -1, 3.4).leaves("tip")
	m.add("edge", "carrier", -1, 6.8).leaves("tip")
	b.coin_arc_on("arc_edge", "edge", 0, -10, -3, 3, 4.5, 0.5)
	m.add("rim", "van", -1, 10.2).leaves("brake")
	m.add("last_top", "carrier", -1, 13.6).leaves("tip")
	m.add("plunge", "van", 0, 17, 7.6).leaves("tip")
	m.add("ramp", "carrier", 0, 20.4).leaves("brake")
	b.coin_arc_on("arc_ramp", "ramp", 0, -10, -3, 3, 4.5, 0.5)
	m.add("shelf", "van", 0, 23.8).leaves("tip")
	m.add("road", "carrier", 0, 26.3).leaves("tip")
	m.add("lookout", "van", 0, 28.6).leaves("brake")
	m.add("fall", "carrier", 1, 32.3, 8.3).leaves("tip")
	b.coin_arc_on("arc_fall", "fall", 0, -10, -3, 3, 4.5, 0.5)
	m.add("floor", "van", 1, 35.9).swerve(746, 2, -1, 1.5).leaves("tip")
	m.add("dust", "carrier", 3, 39.4, 5.2).leaves("brake")
	m.add("trail", "van", 2, 43.1).swerve(986, 1, -1, 1.5).leaves("tip")
	m.add("pit", "carrier", 1, 46.8).leaves("tip")
	b.coin_arc_on("arc_pit", "pit", 0, -10, -3, 3, 4.5, 0.5)
	b.vehicle("tumbling", "van", -1, 348, 6).leaves("road_end")
	b.vehicle("second_fall", "van", 0, 642, 6).leaves("road_end")
	b.finish(m.at("pit", 1.2))

	b.board("shelf_call", 197, "DROP RIGHT TO MIDDLE", "summit")
	b.board("bottom_call", 500, "DROP RIGHT TO LOW ROAD", "middle")
	b.hazard("slide", "rock_pile").at(637).lanes([2, 3]).param("height", 13).param("depth", 64)
	b.line("required", "safe").step(40, -1, "High road").step(348, 0, "First drop").step(671, 1, "Second drop")
	b.line("coins", "fast").needs("Double jump").step(40, -1, "High road").step(371, 0, "Shelf coins").step(689, 1, "Floor coins")
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Coin Magnet on the high road: the shelf coins below come up to a runner who stays high.
	b.pickup("p_magnet", "coin_magnet", 314.5, -1.0, 15.8)
	# A Nitro on the lookout: the fall past the broken shelf reaches the truck underneath further on.
	b.pickup("p_nitro", "nitro", 634.0, 0.0, 9.0)
	b.moment("signature", m.at("lookout", 0.6), "signature", "Fall past the broken middle shelf to the truck underneath")
	b.event("intro").at_start().narrate("w2.l7.intro.a")
	b.event("sprint").when_player_passes(m.at("pit") - 135).music("last_stretch")
	b.event("out").at_finish().narrate("w2.l7.finish.a")
	b.say("w2.l7.intro.a", "spectator", "Road doubles back below you. The quick way is down.")
	b.say("w2.l7.finish.a", "spectator", "Three roads down in one breath. My stomach's still up top.")
	m.checkpoint("middle_stop", "shelf", -1.2)
