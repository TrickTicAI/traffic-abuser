## World 1, level 4: Double Decker. Built from the level design notes, 
## w1-night-shift.md ("Level 1-4"): height. An express road runs beside the
## freeway on the left and climbs to 7.4 m above it, with faster traffic of
## its own. The only roofs high enough to board it while it is still low are
## the upper decks of the car carriers in L1, which are ramps you run up. The
## express leaves to the left before the gate, so the level ends with the long
## drop from an express roof back down to the freeway and through the gate.
##
## The safe line is L3: vans a single jump apart, with no beam over them.
extends RefCounted

const E2 := 0       # the express lane next to the freeway
const E1 := -1      # the outer express lane

func define(b: LevelBuilder) -> void:
	b.level("w1-04-double-decker", "Double Decker").world(1, 4)
	b.idea("Height: carriers are ramps up to an express road, and the long drop back down")
	b.look("night_port").music("w1").random_seed(104)
	# Two decks over the water: the express viaduct beside the freeway, and after it has
	# left, the climb toward the lift bridge.
	b.dress("port_approach").dress("viaduct_water", 240).dress("bridge_approach", 1190)
	# The express follows the freeway from 300 m to 1,340 m. Height above the freeway:
	# low where you board it, 7.4 m on the high road, a saddle at 3.0 m to board it again,
	# then 7.4 m for the drop.
	b.road().lanes(3).straight(360).arc(20, 700).straight(420).arc(-20, 700).straight(131.4) \
		.upper("express", "left", 2, 300, 1340, [[300, 0.6], [460, 2.6], [620, 7.4], [820, 7.4],
			[940, 3.0], [1060, 3.0], [1180, 7.4], [1340, 7.4]])
	b.stars(39.5, 57.0, 77.5)
	b.finish(1355).kill_depth(4)
	b.dare("no-slide", "Finish without sliding")

	# ---- S1 "Ramps" -------------------------------------------------------------------
	b.section("s1").at(40)
	b.vehicle("v0", "van", 2, 40, 19)
	b.start_on("v0", 0)
	# L1, 21 m/s: a car carrier, then two vans, 6 m apart. The carrier's ramp is the way up.
	b.flow("m1").lane(1).kinds(["carrier", "van", "van"]).speed(21).gap(6).fill(-300, 820)
	# L2, 19 m/s: vans and loaded flatbeds 5 m apart, around the start van.
	b.flow("m2").lane(2).kinds(["van", "flatbed_crates", "van"]).speed(19).gap(5).fill_ahead_of("v0", 860)
	b.flow("m2_back").lane(2).kinds(["van", "flatbed_crates", "van"]).speed(19).gap(5).fill(-160, 28)
	# L3, 17 m/s: the safe lane. Vans 4 m apart (roof gaps 5.9 m, inside a single jump); no beam is over it.
	b.flow("m3").lane(3).kinds(["van"]).speed(17).gap(4).fill(-80, 920)
	# The express. E2, 24 m/s, next to the freeway; E1, 27 m/s, outside it. Both leave with their road.
	b.flow("e2").lane(E2).kinds(["van", "flatbed_crates", "van", "van"]).speed(24).gap(8).fill(-320, 760)
	b.flow("e1").lane(E1).kinds(["van"]).speed(27).gap(7).fill(-460, 660)

	# Low beams over L1 and L2: a carrier deck or a van roof needs a slide, the safe lane does not.
	b.hazard("gm1", "low_gantry").at(560).lanes([1, 2]).param("clearance", 4.4).warn(2.0)
	b.hazard("gm2", "low_gantry").at(1000).lanes([1, 2]).param("clearance", 4.4).warn(2.0)
	# One over the express, 4.4 m above its own deck.
	b.hazard("ge1", "low_gantry").at(760).lanes([E1, E2]).param("clearance", 4.4).warn(2.0)

	# Two loads shed onto the road (the kit's load_spill): a loaded flatbed ahead flashes for
	# 2.5 s, drops its crates into its lane and drives on empty. On the freeway a driver behind
	# moves over to L3 when it has room and stops short of the load when it has none (L3 is
	# the packed safe lane, so most stop: L2 behind the load is a standing queue). On the
	# express nobody changes lane: E2 behind the load stops and stays. Either way: change lane.
	# The window (30 to 78 m ahead) is longer than the flows' spacing, so one is always in it.
	b.hazard("spill_m", "load_spill").at(260).lanes([2]).param("ahead", 30).param("within", 78).param("swerve_to", 3).warn(2.5)
	b.event("e_spill").when_player_passes(260).hazard("spill_m", "fire")
	b.hazard("spill_e", "load_spill").at(1120).lanes([E2]).param("ahead", 30).param("within", 78).warn(2.5)
	b.event("e_spill_e").when_player_passes(1120).hazard("spill_e", "fire")

	b.board("b_express", 200, "")
	b.board("b_closed", 1180, "")
	b.event("e_intro").at_start().narrate("w1.l4.intro.a").show_text("b_express", "EXPRESS: AUTHORISED FREIGHT ONLY")
	b.event("e_close").when_player_passes(1180).show_text("b_closed", "EXPRESS ENDS: ALL TRAFFIC LEFT").music("last_stretch")
	b.event("e_finish").at_finish().narrate("w1.l4.finish.a")
	b.say("w1.l4.intro.a", "spectator", "See the road above you? Carriers go up. So do you.")
	b.say("w1.l4.finish.a", "spectator", "Top deck, long jump. That one I felt in my knees.")

	# ---- S2 "The Saddle": the checkpoint, on the freeway before the express dips ------
	b.section("cp_saddle").at(860).time(24.5).note("on an L2 van; the express is boarded again from a carrier where it dips")
	b.start_vehicle("van", 2, 19)

	# Coins on the fast line: up a carrier's ramp, along the express roofs, down the drop.
	b.coin_on("c1", "m1", b.near("m1", 150), -7.5, 2.9)
	b.coin_on("c2", "m1", b.near("m1", 150), -4.5, 4.2)
	b.coin_on("c3", "m1", b.near("m1", 150), 2.0, 4.8)
	b.coin_line("c4", 640, 700, E2, 4, 11.8)
	b.coin_line("c8", 1200, 1260, E1, 4, 11.8)
	b.coin_arc("c15", 1320, 1350, 0.6, 6, 6.0, 4.0)
	# Pickups on the high road, over the express's roofs: a Coin Magnet before
	# the last coins, and a Nitro at the edge for a longer leap off the end.
	b.pickup("p_magnet", "coin_magnet", 1180, E1, 11.8)
	b.pickup("p_nitro", "nitro", 1300, E2, 11.8)

	b.line("safe", "safe").single_jumps().step(40, 2, "the start van").step(70, 3, "one lane right, onto the L3 vans") \
		.step(700, 3, "hop forward along L3").step(1300, 3, "L3 to the gate")
	b.line("fast", "fast").needs("Flow 3; the slide under the express beam") \
		.step(40, 2, "the start van").step(150, 1, "Ramp Catch: onto a carrier and up its ramp") \
		.step(420, E2, "The Climb: from the carrier's upper deck onto the express").step(700, E1, "High Road") \
		.step(1250, E2, "back to the inner lane for the drop").step(1340, 1, "Big Drop: down to the freeway and the gate")
	b.moment("m_ramp", 150, "jump", "Ramp Catch: a carrier's ramp foot, then run up it")
	b.moment("m_climb", 420, "timing", "The Climb: the express is still low enough for one jump")
	b.moment("m_beam", 760, "timing", "Slide under the express beam")
	b.moment("m_saddle", 1000, "jump", "The Saddle: board the express again from a carrier deck")
	b.moment("m_drop", 1320, "payoff", "Big Drop: off an express roof, through the gate")
