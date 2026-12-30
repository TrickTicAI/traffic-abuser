## World 1, level 5: Toll. Built from the level design notes, 
## w1-night-shift.md ("Level 1-5"): the traffic stops. Three lanes queue at a
## toll plaza. The middle booth is closed and its queue never moves; the left
## and right booths let their queues go in turns, a few trucks on each green.
## Past the booths the fault has the road crawling at walking pace.
##
## So the roofs stand still: run them. The safe line is the closed queue in
## L2, up onto the canopy roof from its front van, and down onto a truck as
## it leaves on its green. The fast line stays on L1, under its booth arm.
extends RefCounted

const LINE := 586.0        # the stop line
const GATE := 600.0        # the canopy's far edge, where the booms are

func define(b: LevelBuilder) -> void:
	b.level("w1-05-toll", "Toll").world(1, 5)
	b.idea("Traffic that stops: run standing roofs, read which queue leaves next, cross on the canopy")
	b.look("night_port", "", "", "wet").music("w1").random_seed(105)
	b.road().lanes(3).straight(450).straight(200, -3).straight(130)
	# Places (for the look pass): 0-300 "port approach"; 300-780 "toll plaza"
	# (the plaza's boards start at 300, its queues at 470, the booths stand at 586 to 600 and are
	# built by the level's own hazard and fixture; its exit gantry is the finish at 760)
	b.dress("port_approach").dress("toll_plaza", 300)
	b.stars(37.5, 52.0, 70.0)
	b.finish(760).kill_depth(4)
	b.dare("no-checkpoint", "Finish without restarting at the canopy")

	# ---- S1 "Approach" ----------------------------------------------------------------
	b.section("s1").at(40)
	b.vehicle("v0", "van", 2, 40, 18).queue(LINE)
	b.start_on("v0", 0)
	# The canopy over the booths: a roof to stand on at 4.9 m, solid below.
	b.fixture("canopy", "toll_canopy", 2, GATE)
	# The lamps: L1 and L3 go green in turns, 4 s each in every 10.
	b.hazard("lamps", "booth_lamps").at(LINE).lanes([1, 3]).cycle(10.0, 4.0, 0.0).warn(1.0) \
		.on("easy", {"period": 12.0, "active": 5.0}).on("brutal", {"period": 8.0, "active": 3.0})

	# L2: the closed booth. Its queue stands from the line back to 470 m, and what arrives joins it.
	b.flow("q2").lane(2).kinds(["van", "flatbed_crates", "van"]).speed(0).gap(2).fill(470, LINE)
	b.flow("a2").lane(2).kinds(["van", "flatbed_crates", "van"]).speed(18).gap(4).fill_ahead_of("v0", 150).queue(LINE)
	# L1, 20 m/s: the fast lane. A queue is already at its booth; the convoy around you joins it.
	b.flow("q1").lane(1).kinds(["van", "van", "tanker"]).speed(0).gap(2).fill(520, LINE).queue(LINE, "lamps")
	b.flow("a1").lane(1).kinds(["van", "van", "tanker"]).speed(20).gap(4).fill(20, 200).queue(LINE, "lamps")
	b.flow("a1_more").lane(1).kinds(["van"]).speed(20).gap(110).fill(-800, -60).queue(LINE, "lamps")
	# L3, 16 m/s: vans 4 m apart, the lane a beginner hops along.
	b.flow("q3").lane(3).kinds(["van"]).speed(0).gap(2).fill(530, LINE).queue(LINE, "lamps")
	b.flow("a3").lane(3).kinds(["van"]).speed(16).gap(4).fill(20, 200).queue(LINE, "lamps")
	b.flow("a3_more").lane(3).kinds(["van"]).speed(16).gap(110).fill(-640, -40).queue(LINE, "lamps")
	# Past the booths: the fault has both open lanes crawling. What a booth lets go joins the crawl.
	b.flow("x1").lane(1).kinds(["van", "van", "flatbed_crates"]).speed(3.5).gap(3).fill(615, 775)
	b.flow("x3").lane(3).kinds(["van"]).speed(3.5).gap(3).fill(615, 775)

	# The booth arms over L1 and L3, 12 m before the line: down 1.4 s, up 1.0 s, L3's 0.6 s after L1's.
	b.hazard("arm_1", "barrier_arm").at(574).lanes([1]).param("clearance", 4.4).cycle(2.4, 1.4, 0.0).warn(1.0) \
		.on("easy", {"period": 2.4, "active": 1.0}).on("brutal", {"period": 2.2, "active": 1.4})
	b.hazard("arm_3", "barrier_arm").at(574).lanes([3]).param("clearance", 4.4).cycle(2.4, 1.4, 0.6).warn(1.0) \
		.on("easy", {"period": 2.4, "active": 1.0}).on("brutal", {"period": 2.2, "active": 1.4, "phase": 0.4})

	b.board("b_toll", 300, "")
	b.board("b_fault", 520, "")
	b.event("e_intro").at_start().narrate("w1.l5.intro.a").show_text("b_toll", "TOLL 500 M")
	b.event("e_fault").at_start().show_text("b_fault", "TOLL SYSTEM FAULT: LANE 2 CLOSED")
	b.event("e_canopy").when_player_passes(590).narrate("w1.l5.mid.01").music("low")
	b.event("e_last").when_player_passes(680).music("last_stretch")
	b.event("e_finish").at_finish().narrate("w1.l5.finish.a")
	b.say("w1.l5.intro.a", "spectator", "Toll plaza. The arms swing low. Slide under.")
	b.say("w1.l5.mid.01", "spectator", "Green lamp. That queue's leaving. Go.")
	b.say("w1.l5.finish.a", "spectator", "Nothing paid at the toll. That's piracy. I approve.")
	b.wait_zone("wz_canopy", 586, 602)

	# ---- Easy only: a checkpoint where the roofs stop, in the safe lane ----------------------
	b.section("cp_easy").at(470).time(17.0).easy_only().note("on an L3 van as it slows into its queue; never better than arriving")
	b.start_vehicle("van", 3, 16).queue(LINE, "lamps")

	# ---- S2 "Canopy": the checkpoint, on the canopy roof ---------------------------------
	b.section("cp_canopy").at(594).time(26.0).note("on the canopy roof, not on a vehicle; the L3 lamp is green with 3 s left")
	b.start_on("canopy", 0)

	# Coins on the fast line: the L1 convoy's gaps, the standing roofs, a slide under the arm,
	# across the canopy, then the crawl's gaps and an arc through the gate.
	b.coin_on("c1", "a1", b.near("a1", 90), 1.5, 4.6)
	b.coin_on("c2", "a1", b.near("a1", 120), 1.5, 4.6)
	b.coin_on("c3", "a1", b.near("a1", 150), 1.5, 4.6)
	b.coin_on("c4", "a1", b.near("a1", 180), 1.5, 4.6)
	# Over the L1 queue, fixed in the world: whichever trucks stand there, a hop along them takes these.
	b.coin("c5", 540, 1, 4.6)
	b.coin("c6", 552, 1, 4.6)
	b.coin("c7", 566, 1, 4.6)
	b.coin("c8", 574, 1, 3.8)
	b.coin("c9", 590, 1.5, 5.9)
	b.coin("c10", 594, 1.25, 5.9)
	b.coin("c11", 598, 1, 5.9)
	b.coin_on("c12", "x1", b.near("x1", 640), 1.5, 4.6)
	b.coin_on("c13", "x1", b.near("x1", 660), 1.5, 4.6)
	b.coin_on("c14", "x1", b.near("x1", 680), 1.5, 4.6)
	b.coin_on("c15", "x1", b.near("x1", 700), 1.5, 4.6)
	b.coin_on("c16", "x1", b.near("x1", 720), 1.5, 4.6)
	b.coin("c17", 751, 1, 5.0)
	b.coin("c18", 754, 1, 5.6)
	b.coin("c19", 757, 1, 5.8)
	b.coin("c20", 760, 1, 5.6)
	# A Freeze over the L1 queue, just before the arm: it holds both arms for 3 s. The lamps
	# are traffic, not a hazard on the hazards' clock: a Freeze does not hold them.
	b.pickup("p_freeze", "freeze", 560, 1, 4.4)

	b.line("safe", "safe").single_jumps().step(40, 2, "the start van").step(300, 2, "ride into the closed queue") \
		.step(480, 2, "run the standing roofs").step(594, 2, "up onto the canopy from the front van") \
		.step(606, 3, "down onto a truck as it leaves on green").step(740, 3, "along the crawl to the gate")
	b.line("fast", "fast").needs("the slide under the L1 arm").step(40, 2, "the start van").step(120, 1, "onto the L1 convoy") \
		.step(574, 1, "under the arm").step(594, 2, "the canopy").step(606, 1, "down onto the L1 release").step(740, 1, "the gate")
	b.moment("m_stop", 470, "payoff", "The roofs stop moving: run")
	b.moment("m_arm", 574, "timing", "Booth arm: slide on amber")
	b.moment("m_canopy", 594, "jump", "Up onto the canopy, read the lamps")
	b.moment("m_drop", 602, "timing", "Drop onto the truck that breaks its boom")
