## Build-2 Clock In. Test fixture for the old filled lanes, crash, coin line
## and checkpoint. The original design notes follow.
## World 1, level 1: Clock In, the first minute of the game. Built from the
## build sheet in the level design notes ("Level
## 1-1"): one hop down onto an empty deck, one sideways hop onto the deck in
## the next lane, then the same sideways hop again and again up two lanes of
## empty decks; an optional jump to the faster lane, one low beam, one
## signalled crash after the checkpoint.
##
## The beginner's line is the two deck lanes: a flatbed's own cab and headboard
## stand between its deck and the flatbed ahead, so the way forward from a deck
## is the deck beside it, never the one in front. Both deck lanes run at the
## same speed, half a truck apart, so that hop is always there.
## The core's hand-built First Run uses the same sheet: a number changed here
## changes there.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("w1-01-clock-in", "Clock In").world(1, 1)
	b.idea("One hop down, one sideways hop, then the same hop up two lanes of decks")
	b.look("night_port").music("w1").random_seed(101)
	# The freeway comes into the port over the edge of the city, then runs through the
	# container terminal to the shift-change gate.
	b.dress("port_approach").dress("container_yard", 470)
	b.road().lanes(3).straight(360).arc(12, 600).straight(634.3)
	b.stars(35.0, 45.0, 54.0)
	b.finish(1100).kill_depth(4)
	b.dare("never-touch", "Finish without touching a flatbed", "flatbed")

	# ---- S1 "First Steps" -----------------------------------------------------------
	b.section("s1").at(40)
	# The start van, and 3 m ahead of it a long, low, empty flatbed: the first hop is a step down.
	b.vehicle("v0", "van", 2, 40, 20)
	b.start_on("v0", 0)
	# L2, 20 m/s: empty decks 3 m apart from the one ahead of the start van to past the gate.
	b.flow("l2_decks").lane(2).kinds(["flatbed"]).speed(20).gap(3).fill_ahead_of("v0", 1213)
	# L3, 20 m/s: the same, half a truck further on. The deck beside the front half of your deck
	# is the next step: the sideways hop.
	b.flow("l3_decks").lane(3).kinds(["flatbed"]).speed(20).gap(3).fill_ahead_of("v0", 1221.5, -1.5)
	# L1, 3 m/s faster: vans 3 m apart (4 m on Brutal). One of them is the crash van.
	b.flow("l1_vans").lane(1).kinds(["van"]).speed(23).gap(3).fill(20, 520).on("brutal", {"gaps": [4]})

	# One low beam over every lane: a deck passes under it standing, a van roof needs a slide.
	b.hazard("g1", "low_gantry").at(520).all_lanes().param("clearance", 4.4).param("sight", 160).warn(2.5).on("easy", {"warn": 3.5})
	# Brutal only: a second beam 45 m on.
	b.hazard("g1b", "low_gantry").at(565).all_lanes().param("clearance", 4.4).warn(2.0).starts_off().on("brutal", {"starts_on": true})

	b.board("b_open", 250, "")
	b.event("e_intro").at_start().narrate("w1.l1.intro.a").show_text("b_open", "NIGHT FREIGHT: LANES 1-3 OPEN")
	# The signalled crash: an L1 van at least 60 m ahead flashes its hazard lights for 2 s
	# and wrecks; the L1 vans behind it stop.
	b.event("e_crash").when_player_passes(720).wreck_ahead("l1_vans", 60, 2.0)
	b.event("e_last").when_player_passes(960).music("last_stretch")
	b.event("e_finish").at_finish().narrate("w1.l1.finish.a")
	b.say("w1.l1.intro.a", "spectator", "Clock in, Twelve. Roofs only. The road is death.")
	b.say("w1.l1.finish.a", "spectator", "Clocked in. One run on the board.")

	# ---- S2 "Crash": the Standard checkpoint, 40 m before the crash trigger ------------
	b.section("cp_crash").at(680).time(19.7).note("on an empty L2 deck, 40 m before the crash")
	b.start_vehicle("flatbed", 2, 20)

	# Coins, all on the fast line (20). Over the first L1 gaps beside the start, on L1 roofs:
	b.coin_on("c1", "l1_vans", b.near("l1_vans", 46.5), 1.5, 4.6)
	b.coin_on("c2", "l1_vans", b.near("l1_vans", 56.5), 1.5, 4.6)
	b.coin_on("c3", "l1_vans", b.near("l1_vans", 66.5), 1.5, 4.6)
	b.coin_on("c4", "l1_vans", b.near("l1_vans", 76.5), 1.5, 4.6)
	b.coin_on("c5", "l1_vans", b.near("l1_vans", 116.5), -4.0, 4.2)
	b.coin_on("c6", "l1_vans", b.near("l1_vans", 156.5), -4.0, 4.2)
	b.coin_on("c7", "l1_vans", b.near("l1_vans", 196.5), -4.0, 4.2)
	b.coin_on("c8", "l1_vans", b.near("l1_vans", 236.5), -4.0, 4.2)
	# Under the beam at the height of a slide on a van roof, over L1:
	b.coin("c9", 518, 1, 4.0)
	b.coin("c10", 520, 1, 4.0)
	b.coin("c11", 522, 1, 4.0)
	# Over the hop out of L1 before the crash, and an arc over a hop between the deck lanes at the gate:
	b.coin("c12", 770, 1.5, 4.6)
	b.coin("c13", 785, 1.5, 4.6)
	b.coin("c14", 800, 1.5, 4.6)
	b.coin_arc("c15", 1060, 1085, 2.5, 6, 3.0, 1.2)

	b.line("safe", "safe").single_jumps().step(40, 2, "start van").step(60, 2, "First Hop: down onto the deck ahead") \
		.step(75, 3, "Sideways Hop: onto the deck beside the front of yours").step(90, 2, "and back, one deck further on") \
		.step(520, 3, "stand on a deck under the beam").step(1000, 2, "deck to deck to the gate")
	b.line("fast", "fast").needs("Flow 4, one slide").step(40, 2, "start van").step(70, 1, "Fast Lane: forward-left onto an L1 van") \
		.step(520, 1, "Low Bridge: slide under the beam").step(780, 2, "leave L1 before the crash").step(1050, 3, "decks to the gate")
	b.moment("m_first", 60, "teach", "First Hop: straight down onto a deck you cannot miss")
	b.moment("m_side", 75, "teach", "Sideways Hop: the deck beside you is the way on, the cab ahead is not")
	b.moment("m_fast", 70, "jump", "Fast Lane (optional): a miss lands on the deck ahead")
	b.moment("m_low", 520, "timing", "Low Bridge: stand on a deck, or the one marked slide")
	b.moment("m_crash", 760, "timing", "The Crash: hazard lights, then L1 stops")
	b.moment("m_gate", 1060, "payoff", "Shift Start: the last hops through the gate")
