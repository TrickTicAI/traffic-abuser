## A map test fixture, not a shipped level: a long curved road with four
## sections, an easy-only checkpoint and many flows, to stress the map's
## layout (wrapping, labels, many vehicles, on-ramps, signs, riding coins).
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-map-long", "Harbour Loop").world(1, 6).idea("A long curving climb where four lanes run at different speeds and an on-ramp feeds trucks in")
	b.look("night_port").music("w1").random_seed(11)
	b.road().lanes(4).straight(220).arc(35, 300, 6.0).straight(260, 4.0).arc(-50, 280, -8.0).straight(300).arc(20, 400).straight(52.76) \
		.entry("ramp_in", 420, "right", 90).exit("off_l", 1180, "left", 40, 6).surface_zone("grate", 640, 760, "metal_grating")
	b.stars(55.0, 68.0, 95.0).ranks(3000, 6000, 9000, 13000)
	b.finish(1380)

	b.section("dock").at(30).note("a quiet start on the slow lane")
	b.start_vehicle("van", 4, 18.0)
	b.flow("l4_vans").lane(4).kinds(["van"]).speed(18.0).gaps([4.0, 5.0, 6.0]).front(160).count(8)
	b.flow("l3_decks").lane(3).kinds(["flatbed", "flatbed", "van"]).speed(20.0).gaps([4.0, 5.0, 6.0]).front(420).continuous()
	b.flow("l2_carriers").lane(2).kinds(["carrier"]).speed(22.0).gap(24.0).front(300).count(8).jitter(2.0, 0.5)
	b.flow("l1_express").lane(1).kinds(["van", "tanker", "van", "double_trailer"]).speed(26.0).gap(30.0).front(700).count(9)
	b.flow("ramp_trucks").lane(4).kinds(["flatbed", "van"]).speed(19.0).gap(10.0).front(400).count(4).enter_by("ramp_in")
	b.coin_arc_on("ride", "l2_carriers", 2, -6.0, 6.0, 5, 5.0, 1.0)
	b.coin_line("c-dock", 60, 100, 4, 5, 3.8)
	b.board("vms1", 160, "NIGHT FREIGHT: LANES 1-4 OPEN")
	b.event("hello").at_start().narrate("intro")
	b.event("merge").when_vehicle_enters("ramp_trucks", 380, 430).show_text("vms1", "MERGING TRAFFIC").narrate("merge")
	b.hazard("g1", "low_gantry").at(360).all_lanes().param("clearance", 4.4)
	b.line("safe", "safe").step(30, 4, "start van").step(150, 3, "down to the decks").step(520, 3).step(900, 2, "carrier ramp").step(1250, 3, "back to the decks")
	b.line("fast", "fast").needs("Flow 3").step(30, 4).step(120, 3, "deck stairs").step(260, 2, "up the carriers").step(700, 1, "express roofs").step(1200, 2, "last carrier")
	b.moment("m-gantry", 360, "teach", "first low gantry: slide or ride a deck")

	b.section("grate").at(400).easy_only().note("easy-only: before the merge")
	b.start_vehicle("flatbed", 3, 20.0)

	b.section("climb").at(560).time(21.5)
	b.start_vehicle("van", 3, 20.0)
	b.flow("climb_side").lane(4).kinds(["sweeper"]).speed(14.0).gap(18.0).front(620).count(3).restart_only()
	b.flow("weavers").lane(2).kinds(["van"]).speed(21.0).gap(16.0).ahead_of_player(-95).count(6).weave(2, 1, 6.0, 0.0, 0.6)
	b.event("weave").when_player_passes(560).spawn("weavers")
	b.hazard("spill", "crate_spill").at(720).lanes([3, 4]).param("length", 14.0)
	b.event("brakes").when_player_passes(700).wreck("weavers", 1)
	b.pickup("nitro1", "nitro", 760, 2, 4.0)
	b.wait_zone("w-spill", 690, 720)
	b.moment("m-spill", 720, "timing", "crates across L3 and L4")

	b.section("bend").at(900).time(36.0)
	b.start_vehicle("carrier", 2, 22.0)
	b.flow("brakers").lane(4).kinds(["van", "boost_truck"]).speed(20.0).gap(12.0).front(1000).count(6).brake_wave(4.0, 12.0, 3.0, 0.5)
	b.flow("surprise").lane(1).kinds(["fuel_tanker"]).speed(23.0).gap(20.0).ahead_of_player(90).count(1).wreck_at(1150, 1.5)
	b.event("send").when_player_passes(1000).spawn("surprise").narrate("tanker")
	b.prop("pad", "platform", 1100, -5.4, 5.0, Vector3(3.0, 0.5, 8.0))
	b.say("intro", "spectator", "Long one tonight. Pace yourself. Or don't.")
	b.say("merge", "spectator", "Trucks joining from the right. Make friends.")
	b.say("tanker", "spectator", "Fuel tanker in L1. Do not stand on that.")

	b.section("home").at(1220).time(49.0)
	b.start_vehicle("van", 2, 22.0)
	b.flow("last").lane(1).kinds(["van"]).speed(22.0).gap(9.0).ahead_of_player(50).count(3).take_exit("off_l", 120.0)
	b.event("exit").when_player_passes(1060).spawn("last")
	b.coin_line("c-home", 1300, 1360, 2, 4, 5.0)
	b.coin_on("c-last", "last", 2, 3.0, 4.2)
	b.event("done").at_finish().narrate("intro")
	b.moment("m-home", 1350, "payoff", "drop through the gate")
