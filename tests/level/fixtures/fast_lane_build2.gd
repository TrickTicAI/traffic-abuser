## World 1, level 2: Fast Lane. Built from the level design notes, 
## w1-night-shift.md ("Level 1-2", the revision after the outside review):
## lanes run at different speeds and the fastest lane leaves. Every vehicle in
## L1 takes the next left exit, so the fast line steps out before each one and
## back in after it; L3 is a steady line of vans to fall back on, with no exit
## and no beam over it.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("w1-02-fast-lane", "Fast Lane").world(1, 2)
	b.idea("Lanes at different speeds; the fast lane leaves at every exit")
	b.look("night_port").music("w1").random_seed(102)
	# The interchange: in over the city, across the harbour basin where the exits peel off,
	# and down into the terminal for the last exit and the gate.
	b.dress("port_approach").dress("viaduct_water", 300).dress("container_yard", 830)
	b.road().lanes(4).straight(260).arc(-10, 800).straight(300).arc(14, 700, 4).straight(329.4, -4) \
		.exit("exit_a", 340, "left", 42, 6).exit("exit_b", 680, "left", 42, 6).exit("exit_c", 1020, "left", 42, 6) \
		.entry("on_b", 430, "left", 60).entry("on_c", 770, "left", 60)
	b.stars(36.5, 46.0, 60.0)
	b.finish(1185).kill_depth(4)
	b.dare("no-slide", "Finish without sliding")

	# ---- S1 ---------------------------------------------------------------------------------
	b.section("s1").at(50)
	# L3, 19 m/s: the safe lane. Vans exactly 4 m apart (roof gaps 5.9 m, inside a base jump).
	# The runner starts on one of them.
	b.flow("l3_safe").lane(3).kinds(["van"]).speed(19).gap(4).fill(-67, 402)
	b.start_on("l3_safe", b.near("l3_safe", 46.5))
	# L2, 22 m/s: vans 4 to 6 m apart (5 to 8 m on Brutal).
	b.flow("l2").lane(2).kinds(["van"]).speed(22).gaps([4, 6, 5, 4, 5, 6, 4, 5]).fill(-40, 600) \
		.on("brutal", {"gaps": [5, 8, 6, 7, 5, 8, 6, 7]})
	# L1, 25 m/s: seven vans that come past the start from behind. They take exit A.
	b.flow("l1_a").lane(1).kinds(["van"]).speed(25).gaps([5, 6, 5, 7, 6, 8]).front(60).count(7).take_exit("exit_a", 200)
	# L1 after exit A: a convoy comes in by the on-ramp at 430 m and merges 30 to 60 m ahead
	# of a runner in the 22 m/s lane. It takes exit B.
	b.flow("l1_b").lane(1).kinds(["van", "van", "carrier"]).speed(25).gap(6).count(8) \
		.on_event().enter_by("on_b").ahead_of_player(38).take_exit("exit_b", 200)
	# L1 after exit B: six vans by the on-ramp at 770 m, and behind them the express: a
	# car carrier at 30 m/s with a van 12 m ahead of it. Its ramp foot is level with a runner
	# of the 22 m/s lane as they pass 780 m. All of them take exit C.
	b.flow("l1_c").lane(1).kinds(["van"]).speed(25).gap(6).count(6) \
		.on_event().enter_by("on_c").ahead_of_player(150).take_exit("exit_c", 200)
	b.flow("express").lane(1).kinds(["van", "carrier"]).speed(30).gap(12).count(2) \
		.on_event().enter_by("on_c").ahead_of_player(-14).take_exit("exit_c", 200) \
		.on("easy", {"speed": 28}).on("brutal", {"speed": 32})
	# L4, 16 m/s: empty decks and sweepers, the slow lane.
	b.flow("l4").lane(4).kinds(["flatbed", "sweeper", "flatbed"]).speed(16).gap(8).fill(-40, 700)

	# Low beams over L1 and L2 only: the safe lane never slides. On Brutal the second one
	# reaches over L3 too, and the safe line drops to an L4 deck or sweeper for it.
	b.hazard("g1", "low_gantry").at(560).lanes([1, 2]).param("clearance", 4.4).warn(2.0)
	b.hazard("g2", "low_gantry").at(900).lanes([1, 2]).param("clearance", 4.4).warn(2.0) \
		.on("brutal", {"lanes": [1, 2, 3]})

	b.board("b_exit", 150, "")
	b.board("b_express", 740, "")
	b.event("e_intro").at_start().narrate("w1.l2.intro.a").show_text("b_exit", "LANE 1 EXIT ONLY")
	b.event("e_spawn_b").when_player_passes(300).spawn("l1_b")
	b.event("e_spawn_c").when_player_passes(640).spawn("l1_c").spawn("express").show_text("b_express", "MERGING")
	b.event("e_express").when_vehicle_enters("express", 760, 780).narrate("w1.l2.mid.01")
	b.event("e_last").when_player_passes(1080).music("last_stretch")
	b.event("e_finish").at_finish().narrate("w1.l2.finish.a")
	b.say("w1.l2.intro.a", "spectator", "Left lanes run fast. Let the roofs come to you.")
	b.say("w1.l2.mid.01", "spectator", "Express on your left. Thirty a second.")
	b.say("w1.l2.finish.a", "spectator", "Good lane sense. You'd have made a fine driver.")

	# Coins, all on the fast line (20). Over the first convoy's gaps:
	b.coin_on("c1", "l1_a", 5, 2.5, 4.6)
	b.coin_on("c2", "l1_a", 4, 3.5, 4.6)
	b.coin_on("c3", "l1_a", 3, 2.5, 4.6)
	b.coin_on("c4", "l1_a", 2, 3.0, 4.6)
	# Past each gore, for the late leave back to the road:
	b.coin("c5", 356, 0.4, 4.4)
	b.coin("c6", 364, 0.5, 4.8)
	b.coin("c11", 698, 0.4, 4.6)
	# On the merging convoy: van roofs, and the carrier deck before the first beam.
	b.coin_on("c7", "l1_b", 0, -4.0, 4.2)
	b.coin_on("c8", "l1_b", 1, -4.0, 4.2)
	b.coin_on("c9", "l1_b", 2, -6.0, 4.8)
	b.coin_on("c10", "l1_b", 3, -4.0, 4.2)
	# On the express's deck and over the double jump off its nose to the van ahead of it:
	b.coin_on("c12", "express", 1, -9.0, 4.8)
	b.coin_on("c13", "express", 1, -4.0, 4.8)
	b.coin_arc_on("c14", "express", 1, 2.0, 10.0, 3, 5.0, 1.2)
	# Over the divider after gore C, for the double jump back to the road:
	b.coin_arc("c17", 1040, 1052, 0.5, 4, 4.6, 1.0)
	# Pickups on the fast lane: a Shield before the first low beam (one mistake
	# under it forgiven), a Coin Magnet where the express and its coins come by.
	b.pickup("p_shield", "shield", 500, 1, 4.4)
	b.pickup("p_magnet", "coin_magnet", 760, 2, 4.4)

	b.line("safe", "safe").single_jumps().step(50, 3, "the start van").step(500, 3, "hop forward along L3").step(1100, 3, "L3 to the gate")
	b.line("fast", "fast").needs("Flow 3; the double jump on the coin route") \
		.step(50, 3, "the start van").step(70, 2, "Lane Climb: one lane left").step(120, 1, "and again, onto the L1 vans") \
		.step(320, 2, "leave before exit A").step(480, 1, "Merge Ride").step(660, 2, "leave before exit B") \
		.step(800, 1, "the express").step(1000, 2, "leave before exit C").step(1150, 2, "L2 to the gate")
	b.moment("m_climb", 80, "jump", "Lane Climb: onto a roof 3 m/s faster")
	b.moment("m_exit", 340, "timing", "Leave before the gore, three times")
	b.moment("m_g1", 560, "timing", "Off the carrier before the beam, then slide")
	b.moment("m_express", 790, "jump", "Express catch: 8 m/s faster, optional; a miss lands on L2")
	b.moment("m_gate", 1150, "payoff", "Exit C and the gate")

	# ---- Easy only: a checkpoint before exit B, in the safe lane ----------------------------
	b.section("cp_easy_b").at(640).time(18.6).easy_only().note("on an L3 van; never better than arriving")
	b.start_vehicle("van", 3, 19)
