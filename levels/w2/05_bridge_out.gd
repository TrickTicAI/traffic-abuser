## Race falling spans and jump to the last standing arch.
extends RefCounted

const Merge = preload("res://src/level/rolling_merge.gd")

func define(b: LevelBuilder) -> void:
	b.level("w2-05-bridge-out", "Bridge Out").world(2, 5).rules("build3")
	b.idea("Race falling spans and jump to the last standing arch.")
	b.look("dry_run").music("w2").random_seed(205)
	b.dress("old_viaduct").dress("gorge", 130).dress("old_viaduct", 830)
	b.road().lanes(3).straight(958).arc(-34, 116).straight(470) \
		.kicker("broken_lip", 490, [1], 26, 2.8).gap("break", 490, 540, "none") \
		.upper("arch", "right", 1, 327, 748, [[327, 0.3], [430, 0.3], [493, 2.5], [570, 2.5], [650, 0.5], [748, 0.5]])
	b.stars(49, 54, 69).kill_depth(7)
	b.dare("no-checkpoint", "Finish without a restart")
	b.section("approach").at(40)
	var m := Merge.new(b, 16, 45)
	m.add("toll", "carrier", 2, 0).leaves("brake")
	b.start_on("toll", 0)
	b.extreme_beam(133, [2, 3], 2.9)
	m.add("first", "van", 3, 3.4, 5.4).leaves("tip")
	m.add("step", "carrier", 2, 6.8, 5.5).leaves("tip")
	b.coin_arc_on("arc_step", "step", 0, -10, -3, 3, 4.5, 0.5)
	m.add("joint", "van", 2, 10.2).leaves("brake")
	m.add("ruin", "carrier", 3, 13.6, 5.5).leaves("tip")
	m.add("crack", "van", 3, 17).leaves("tip")
	m.add("jump", "carrier", 4, 20.4, 5.4).leaves("brake")
	b.coin_arc_on("arc_jump", "jump", 0, -10, -3, 3, 4.5, 0.5)
	m.add("bolt", "van", 4, 23.8, 5.3).leaves("tip")
	m.add("spine", "carrier", 4, 26.3).leaves("tip")
	m.add("rim", "van", 4, 28.6).leaves("brake")
	m.add("pier", "carrier", 3, 32.3, 6.0).leaves("tip")
	b.coin_arc_on("arc_pier", "pier", 0, -10, -3, 3, 4.5, 0.5)
	m.add("box", "van", 2, 35.9).leaves("tip")
	m.add("loose", "carrier", 1, 39.4).leaves("brake")
	m.add("sand", "van", 2, 43.1).leaves("tip")
	m.add("freight", "carrier", 2, 46.8).leaves("tip")
	b.coin_arc_on("arc_freight", "freight", 0, -10, -3, 3, 4.5, 0.5)
	b.finish(m.at("freight", 1.2))

	b.board("start_wave", 110, "TRESTLE FAILING   /   RUN", "", [2, 3])
	b.hazard("trestle", "collapse_wave").at(160).all_lanes().warn(1.2).param("to", 440).param("segment", 40).param("delay", 5.0).param("front_speed", 19)
	b.event("start_fall").when_player_passes(134).hazard("trestle", "fire")
	# A span on the far bank tears away in front of the runner,
	# taking the maintenance van with it while the parcel van launches.
	b.hazard("far_span", "collapse_wave").at(543).all_lanes().warn(1.8).param("to", 613).param("segment", 35).param("delay", 2.0).param("front_speed", 23)
	b.event("far_drop").when_player_passes(369).hazard("far_span", "fire")
	b.vehicle("maintenance", "van", 2, 511, 3).leaves("tip")
	b.vehicle("parcel", "van", 1, 117, 19).leaves("road_end")
	b.hazard("box_split", "split_shell").at(490).lanes([1]).param("flow", "parcel")
	b.board("arch_call", 340, "ONLY THE ARCH STANDS", "", [3])
	b.board("return_call", 580, "LEFT TO PIER", "arch")
	b.line("required", "safe").step(40, 2, "Toll").step(267, 3, "Racing cracks").step(396, 4, "Surviving arch").step(705, 3, "Back down")
	b.line("coins", "fast").needs("Double jump").step(40, 2, "Toll").step(534, 4, "Reach the spine").step(792, 3, "Pier coins")
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Nitro on the crack truck: the leap ahead of the falling spans reaches the launch van sooner.
	b.pickup("p_nitro", "nitro", 439.0, 2.99, 3.5)
	# A Coin Magnet on the pier carrier: its coins and the freight carrier's come without the lane changes.
	b.pickup("p_magnet", "coin_magnet", 752.3, 2.74, 4.8)
	b.moment("signature", m.at("crack", 0.55), "signature", "Beat the falling spans to the arch as the parcel van flies off the lip")
	b.event("intro").at_start().narrate("w2.l5.intro.a")
	b.event("sprint").when_player_passes(m.at("freight") - 135).music("last_stretch")
	b.event("out").at_finish().narrate("w2.l5.finish.b")
	b.say("w2.l5.intro.a", "spectator", "The bridge is out. Nobody told the trucks.")
	b.say("w2.l5.finish.b", "spectator", "Did you see that box split open? I'm rewinding.")
	m.checkpoint("arch_stop", "bolt", -1.2)
