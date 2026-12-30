## World 1, level 3: Spill. Built from the level design notes, 
## w1-night-shift.md ("Level 1-3"): a crash that makes the route. Loaded
## flatbeds in L2 shed their crates and the traffic behind swerves round the
## load through L3 and back; the road is shut by a wall of containers at
## 720 m, so L1 and L2 brake to a standing queue; a carrier in L3 does not
## brake and rams the short queue there; and the only way on is over the wall,
## down onto the vehicles standing beyond it, which drive off as you land.
##
## Everything before the wall runs on the plan clock. Beyond it the parked
## convoy in L1 leaves when the runner is on the wall; the crash site in L2
## (it never moves) and the on-ramp's slow line of traffic into L3 are there
## whenever anybody arrives.
extends RefCounted

const WALL := 720.0

func define(b: LevelBuilder) -> void:
	b.level("w1-03-spill", "Spill").world(1, 3)
	b.idea("A crash that makes the route: shed loads, a brake wave, a runaway, and over the wall")
	b.look("night_port").music("w1").random_seed(103)
	b.road().lanes(3).straight(400).arc(-15, 500).straight(500).arc(10, 600).straight(254.4) \
		.entry("on_760", 760, "right", 60)
	# Places (for the look pass): 0-560 "port approach"; 560-800 "container yard" (the wall
	# of containers and the crash site beyond it); 800-1390 "port approach"
	b.dress("port_approach").dress("container_yard", 560).dress("port_approach", 800)
	# Three stars: the bot's recorded finishes on Standard (47.8 to 48.3 s, both profiles,
	# seeds 1 to 3) plus about 2 s. Two stars: the plan's single-jump line (65.1 s) plus 5 s.
	b.stars(50.0, 70.0, 95.0)
	b.finish(1375).kill_depth(4)
	b.dare("no-slide", "Finish without sliding")

	# ---- S1 "Spill" -------------------------------------------------------------------
	b.section("s1").at(40)
	b.vehicle("v0", "van", 2, 40, 20)
	b.start_on("v0", 0)
	# L1, 22 m/s: a steady line of vans 4 m apart (roof gaps 5.9 m). No load is shed here.
	b.flow("l1").lane(1).kinds(["van"]).speed(22).gap(4).fill(-200, 250)
	# L2, 20 m/s: vans and loaded flatbeds 5 m apart, around the start van. Its front van
	# reaches the wall at about 22 s: only a runner at full speed is on it when it stops.
	b.flow("l2").lane(2).kinds(["van", "flatbed_crates", "van", "van"]).speed(20).gap(5).fill_ahead_of("v0", 300)
	b.flow("l2_back").lane(2).kinds(["van", "flatbed_crates", "van", "van"]).speed(20).gap(5).fill(-160, 28)
	# L3 is kept clear: it is where L2 goes round a shed load. Far ahead in it, a short
	# pack that queues at the wall, and 115 m behind the pack the carrier that will not brake.
	b.vehicle("runaway", "carrier", 3, 306, 20)
	b.flow("l3").lane(3).kinds(["van", "flatbed_crates", "van"]).speed(20).gap(5).fill_from(421, 460)
	# The van parked at the wall from the start: L3's queue forms behind it.
	b.flow("step").lane(3).kinds(["van"]).speed(0).front(WALL - 0.3).count(1).parked()

	# Three loads go, each from the nearest loaded L2 flatbed ahead of the runner; the
	# drivers behind go round through L3 and come back.
	for spill: Array in [["spill_t", 110], ["spill_a", 260], ["spill_b", 420]]:
		b.hazard(String(spill[0]), "load_spill").at(float(spill[1])).lanes([2]).param("ahead", 25).param("within", 82) \
			.param("swerve_to", 3).warn(2.5).on("easy", {"warn": 3.0}).on("brutal", {"warn": 2.0})
	# The wall: two containers high, right across the road. Its top is safe.
	b.hazard("rb1", "roadblock").at(WALL).all_lanes().param("height", 5.0).param("depth", 2.4).param("sight", 220)
	# The traffic stops for it: the first driver of each lane 1.5 m short, the rest behind.
	b.hazard("bw1", "traffic_stop").at(WALL).all_lanes().param("gap", 1.5).param("brake", 7) \
		.on("brutal", {"params": {"gap": 1.5, "brake": 9}})
	# The carrier rams the last of L3's queue.
	b.hazard("pu1", "runaway").at(676).lanes([3]).param("flow", "runaway").param("reach", 2).param("throw", 8) \
		.warn(3.0).on("easy", {"warn": 4.5}).on("brutal", {"warn": 2.0})

	b.board("b_incident", 560, "")
	b.event("e_intro").at_start().narrate("w1.l3.intro.a")
	b.event("e_board").at_start().show_text("b_incident", "INCIDENT AHEAD: SLOW")
	b.event("e_spill_t").when_player_passes(110).hazard("spill_t", "fire")
	b.event("e_spill_a").when_player_passes(260).hazard("spill_a", "fire").narrate("w1.l3.intro.b")
	b.event("e_spill_b").when_player_passes(420).hazard("spill_b", "fire")
	b.event("e_runaway").when_vehicle_enters("runaway", 600, 640).narrate("w1.l3.intro.c")
	b.event("e_brake").when_player_passes(600).show_text("b_incident", "ROAD CLOSED")
	b.event("e_beyond").when_player_passes(WALL + 1).release("beyond_l1")
	b.event("e_last").when_player_passes(1280).music("last_stretch")
	b.event("e_finish").at_finish().narrate("w1.l3.finish.a")
	b.say("w1.l3.intro.a", "spectator", "Hear the straps? When a load goes, be on another roof.")
	b.say("w1.l3.intro.b", "spectator", "Crates are safe to stand on. Until they leave.")
	b.say("w1.l3.intro.c", "dispatch", "Runaway in lane three. It is not stopping.")
	b.say("w1.l3.finish.a", "spectator", "Road closed, they said. Not to you.")
	b.say("w1.l3.finish.b", "spectator", "Over the wall. I would have waited for the tow truck.")

	# ---- Beyond the wall ----------------------------------------------------------------
	# L1: a convoy standing behind the wall. It drives off when the runner is on the wall.
	b.flow("beyond_l1").lane(1).kinds(["van", "van", "flatbed_crates", "van"]).speed(24).gap(4).fill_from(WALL + 3.2, 880).parked()
	# L2: the crash site. These stand for the whole level, a way on for anyone who comes late.
	b.flow("site").lane(2).kinds(["van", "flatbed_crates", "van", "van", "flatbed_crates", "van"]).speed(0).gap(3) \
		.fill_from(WALL + 3.2, 794).parked()
	# The on-ramp at 760 m: its traffic crawls in past the crash site at 6 m/s and speeds up on the road (L3).
	b.flow("onramp_760").lane(3).kinds(["van", "flatbed_crates", "van"]).speed(24).gap(6).continuous().enter_by("on_760") \
		.speed_zone(-600, 760, 6)

	# Coins (20). On L2 roofs before the second load goes:
	b.coin_on("c1", "l2", b.near("l2", 80), 0.0, 4.6)
	b.coin_on("c2", "l2", b.near("l2", 110), 0.0, 4.6)
	b.coin_on("c3", "l2", b.near("l2", 150), 0.0, 5.4)
	b.coin_on("c4", "l2", b.near("l2", 190), 0.0, 4.6)
	# Swerve Hop: over L3, where the vans go round the load.
	b.coin_arc("c5", 330, 366, 3.0, 4, 4.6, 0.8)
	# Over the front of the queue:
	b.coin_line("c9", 684, 714, 1.5, 4, 4.8)
	# On the wall:
	b.coin("c13", WALL + 1.2, 1.5, 6.4)
	b.coin("c14", WALL + 1.2, 2.5, 6.4)
	# On the convoy that drives off:
	b.coin_on("c15", "beyond_l1", b.near("beyond_l1", 735), 0.0, 4.6)
	b.coin_on("c16", "beyond_l1", b.near("beyond_l1", 760), 0.0, 4.6)
	b.coin_on("c17", "beyond_l1", b.near("beyond_l1", 790), 0.0, 4.6)
	b.coin_on("c18", "beyond_l1", b.near("beyond_l1", 815), 0.0, 4.6)
	b.coin_on("c19", "beyond_l1", b.near("beyond_l1", 840), 0.0, 4.6)
	b.coin_on("c20", "beyond_l1", b.near("beyond_l1", 870), 0.0, 4.6)

	# Pickups, on the fast line: a shield over L2 before the second load, nitro over the convoy.
	b.pickup("p_shield", "shield", 300, 2, 4.4)
	b.pickup("p_nitro", "nitro", 940, 1, 4.4)

	b.line("safe", "safe").single_jumps().step(50, 2, "the start van").step(110, 1, "left onto the L1 vans: no load goes there") \
		.step(660, 1, "walk the standing roofs to the front").step(722, 2, "over the wall onto the crash site") \
			.step(775, 3, "onto the traffic leaving the on-ramp, and ride it to the gate")
	b.line("fast", "fast").needs("Flow 3 to be on the front van when it stops; the double jump on the coin route") \
		.step(50, 2, "the start van").step(150, 2, "forward along L2: off a flatbed before its load goes") \
		.step(600, 2, "the front of the queue as it stops").step(722, 1, "over the wall onto the convoy") \
			.step(900, 1, "forward along the convoy").step(1300, 1, "to the gate")
	b.moment("m_snap", 150, "timing", "Strap Snap: hazard lights, then the load goes; be off its crates")
	b.moment("m_swerve", 340, "jump", "Swerve Hop: the roofs go round the load through L3 and back")
	b.moment("m_runaway", 640, "timing", "Runaway: horn, then it rams the back of L3's queue")
	b.moment("m_wall", WALL, "jump", "Over the Wall: +1.8 m from a standing van roof")
	b.moment("m_merge", 760, "payoff", "Drop on the Merge: the convoy drives off under you")

	# ---- S2 "Pile-up": the checkpoint, before the traffic stops -------------------------
	b.section("cp_brake").at(560).time(16.8).note("on an L2 van; L1 and L2 still moving, the queue forming ahead")
	b.start_vehicle("van", 2, 20)
	# (No easy-only checkpoint beyond the wall: from there the level is a ride to the gate,
	# and a restart on it would be a passive win, hard rule 1.)
