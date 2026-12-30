## World 1, level 6: Contraflow. Built from the level design notes, 
## w1-night-shift.md ("Level 1-6"): traffic comes the other way. Roadworks
## have put oncoming traffic on your side of the road: lane 1 drives at you
## from the first metre, and from 700 m lane 3 does too. Twice an oncoming
## truck misses the cone line at a crossover and swings into lane 2, and at
## the end one slides to a stop square across the whole road.
##
## The safe line rides the lane 3 vans as they are merged right into lane 4,
## hops lane 4 past the noise wall, and runs the roofs that stop behind the
## last truck up onto its deck and through the gate in the air. The fast line
## leaves lane 3 at its front for the lane 2 flatbeds just as the second truck
## swings in behind them, and crosses lane 3 low, between two oncoming trucks.
extends RefCounted

const X1 := 340.0          # the first crossover
const X2 := 510.0          # the second
const MERGE := 520.0       # where lane 3 is merged right
const PILE := 860.0        # the wrecks of an earlier crash in lane 2
const WALL_FROM := 900.0
const WALL_TO := 1060.0
const BROADSIDE := 1285.0  # the near face of the truck across the road
## The truck lying across the road is 2.6 m deep and its deck 3.85 m up (the catalog's
## broadside_deck). The gate is one leap past its far edge: 12.4 m at the base preset, which
## puts it at 1,300 m there; b.past() keeps it the same jump at every preset.
const DECK_DEPTH := 2.6
const DECK_TOP := 3.85
const GATE_LEAP := 12.4

func define(b: LevelBuilder) -> void:
	b.level("w1-06-contraflow", "Contraflow").world(1, 6)
	b.idea("Traffic comes the other way: oncoming lanes on your side, head-on crashes at the crossovers, a truck broadside across the finish")
	b.look("night_port", "", "", "wet").music("w1").random_seed(106)
	b.road().lanes(4).straight(300).arc(-18, 650).straight(380).arc(18, 650).straight(231.6)
	# Places (for the look pass): 0-300 "port approach" (the contraflow's cone line between lanes 1
	# and 2 starts here); 300-600 "container yard" (the two crossovers in the cone line are at 340
	# and 510); 600-900 "viaduct over water" (lane 3 is closed to you from 600: a red X over it);
	# 900-1060 "viaduct over water" with the level's own noise wall on the right edge;
	# 1060-1320 "bridge approach" (the broadside truck comes to rest at 1285, the gate is at 1300)
	b.dress("port_approach").dress("container_yard", 300).dress("viaduct_water", 600).dress("bridge_approach", 1060)
	# Recorded finishes (level bot in the real game, Standard, fast profile, seeds 1 to 4, no deaths),
	# 2026-12-07: at the default ("faster") preset 49.5, 49.5, 49.6 and 52.0 s, the plan's best 46.2 s;
	# at the base ("first") preset 54.3, 53.6, 53.2 and 52.9 s, the plan's best 42.4 s; at "fastest"
	# 51.0, 50.3, 50.1 and 51.0 s, the plan's best 46.5 s.
	b.stars(47.5, 60.0, 75.5)
	b.finish(b.past(BROADSIDE, DECK_DEPTH, DECK_TOP, GATE_LEAP)).kill_depth(4)
	b.dare("no-checkpoint", "Finish without restarting at the split")

	# ---- S1 "Wrong Way" ----------------------------------------------------------------
	b.section("s1").at(40)
	# L3, 18 m/s: the convoy you start in. At 520 every van is merged right into L4 and slows to its pace.
	b.vehicle("v0", "van", 3, 40, 18).swerve(MERGE, 4).speed_zone(MERGE, 1600, 16)
	b.start_on("v0", 0)
	b.flow("l3").lane(3).kinds(["van"]).speed(18).gap(4).fill_ahead_of("v0", 205.5).swerve(MERGE, 4).speed_zone(MERGE, 1600, 16)
	b.flow("l3_tail").lane(3).kinds(["van"]).speed(18).gap(4).count(2).behind_of("v0", 4).swerve(MERGE, 4).speed_zone(MERGE, 1600, 16)

	# L1: oncoming from the first metre, a stream that never ends.
	b.flow("on1").lane(1).kinds(["van", "sweeper", "van", "carrier"]).speed(-18).gap(28.3).front(424.4).continuous()
	# L3 from 700 on, once your convoy has left it: oncoming too.
	b.flow("on3").lane(3).kinds(["carrier", "van", "van"]).speed(-18).gap(38).front(1132).count(15) \
		.on("easy", {"gaps": [50]}).on("brutal", {"gaps": [34]})

	# Every space a runner jumps is written as a gap from the vehicle before it, not as two places
	# along the road: places grow with the traffic's speed and vehicles do not, so two flows placed
	# by their far ends drift apart at a faster preset (the hole below was 90 m wide at traffic x1.25).

	# L2, 16 m/s beside the cones: vans, and one gap ahead of them empty flatbeds (8 at the base preset).
	b.flow("l2").lane(2).kinds(["van"]).speed(16).gap(4).fill(-120, 174)
	b.flow("l2f").lane(2).kinds(["flatbed"]).speed(16).gap(5).fill_ahead_of("l2", 326)

	# L4, 16 m/s: vans. The long space in it is where the L3 convoy is merged in: it closes to a
	# van's gap at both ends of the convoy (the space is 62 to 245 m at the base preset).
	b.flow("l4a").lane(4).kinds(["van"]).speed(16).gaps([4, 4, 5.5]).fill(-140, b.meets("l3_tail", "rear", MERGE, 16, 5.17))
	b.flow("l4b").lane(4).kinds(["van"]).speed(16).gaps([4, 4, 5.5]).fill_from(b.meets("l3", "front", MERGE, 16, 4.61), 440)
	# The hole in L4 that comes past the noise wall, with the sweeper in its middle: 10 m before
	# it and 5.5 m after it (Easy 8 and 3.5, Brutal 11 and 6.5).
	b.vehicle("catch", "sweeper", 4, 450.5, 16).ahead_of("l4b", 10.0).on("easy", {"shift": -2.0}).on("brutal", {"shift": 1.0})
	b.flow("l4c").lane(4).kinds(["van"]).speed(16).gaps([4, 4, 5.5]).fill_ahead_of("catch", 864.5, 0.0, 5.5) \
		.on("easy", {"shift": -4.0}).on("brutal", {"shift": 2.0})

	# The two head-ons. The first is far ahead and only to be watched; the second swings in beside you.
	b.hazard("ho_1", "head_on").at(X1).lanes([1]).param("to_lane", 2).warn(2.0)
	b.hazard("ho_2", "head_on").at(X2).lanes([1]).param("to_lane", 2).warn(2.0) \
		.on("easy", {"warn": 3.0}).on("brutal", {"warn": 1.5})
	# An earlier crash: three wrecks in L2. The flatbeds stop behind them.
	b.hazard("ho_pile", "wreck_pile").at(PILE).lanes([2]).param("count", 3)
	# The last truck: across the road, 15 m before the gate.
	b.hazard("broadside", "broadside").at(BROADSIDE).lanes([2, 3, 4]).param("from", 1330).param("slide", 2.5).warn(2.5)

	b.board("b_contra", 150, "")
	b.board("b_flip", 600, "")
	b.event("e_intro").at_start().narrate("w1.l6.intro.a").show_text("b_contra", "CONTRAFLOW IN OPERATION")
	b.event("e_ho_1").when_player_passes(220).hazard("ho_1", "fire").narrate("w1.l6.intro.b")
	b.event("e_ho_2").when_player_passes(460).hazard("ho_2", "fire")
	b.event("e_flip").when_player_passes(MERGE).show_text("b_flip", "LANE 3 CLOSED").narrate("w1.l6.intro.c")
	b.event("e_broad").when_player_passes(1150).hazard("broadside", "fire").music("last_stretch")
	b.event("e_finish").at_finish().narrate("w1.l6.finish.a")
	b.say("w1.l6.intro.a", "spectator", "Contraflow. Lane one is coming at you. Stay out of it.")
	b.say("w1.l6.intro.b", "spectator", "He's missed the cones. Watch.")
	b.say("w1.l6.intro.c", "spectator", "Lane three closes. Go right with the vans.")
	b.say("w1.l6.finish.a", "spectator", "Through the gate over a parked truck. Tidy.")
	b.say("w1.l6.finish.b", "spectator", "Wrong way, right result.")

	# ---- S2 "Split": the checkpoint, on an L4 van at the lane flip ------------------------
	b.section("cp_split").at(640).time(21.0).note("on an L4 van; lane 3 beside it is about to carry oncoming traffic")
	b.start_vehicle("van", 4, 16)

	# The noise wall along the right edge, 900 to 1,060 m: a face to kick off, its top out of reach.
	for i in 8:
		b.prop("wall_%d" % i, "platform", WALL_FROM + 10.0 + 20.0 * float(i), 7.85, 0.0, Vector3(0.5, 8.0, 20.2))

	# Coins on the fast line. c1 to c3 ride over the gaps of the L3 convoy.
	b.coin_on("c1", "l3", b.near("l3", 84), 2.0, 4.6)
	b.coin_on("c2", "l3", b.near("l3", 117), 2.0, 4.6)
	b.coin_on("c3", "l3", b.near("l3", 150), 2.0, 4.6)
	# Over crossover 2 in L2, at deck height: whoever rides a flatbed through it takes these.
	b.coin("c4", 500, 2, 2.7)
	b.coin("c5", 506, 2, 2.7)
	b.coin("c6", 512, 2, 2.7)
	b.coin("c7", 518, 2, 2.7)
	# The low crossing: from the front of the stopped flatbeds over L3 to L4.
	b.coin("c8", 826, 2.5, 3.2)
	b.coin("c9", 828, 3.0, 4.0)
	b.coin("c10", 830, 3.5, 4.4)
	b.coin("c11", 832, 4.0, 4.6)
	# Along the noise wall, a jump above the L4 roofs: the kick line.
	b.coin("c12", 960, 4.3, 5.6)
	b.coin("c13", 972, 4.3, 5.6)
	b.coin("c14", 984, 4.3, 5.6)
	b.coin("c15", 996, 4.3, 5.6)
	# Over the truck and through the gate.
	b.coin("c16", 1279, 4, 5.0)
	b.coin("c17", 1284, 4, 6.0)
	b.coin("c18", b.past(BROADSIDE, DECK_DEPTH, DECK_TOP, 1.4), 4, 6.4)
	b.coin("c19", b.past(BROADSIDE, DECK_DEPTH, DECK_TOP, 6.4), 4, 6.0)
	b.coin("c20", b.past(BROADSIDE, DECK_DEPTH, DECK_TOP, 11.4), 4, 5.2)
	# A shield over the L2 decks, before the crossing where an oncoming truck may take you.
	b.pickup("p_shield", "shield", 720, 2, 2.9)

	b.line("safe", "safe").step(40, 3, "the start van").step(300, 3, "hop the L3 vans").step(MERGE, 4, "stay on your van as it is merged right") \
		.step(700, 4, "hop the L4 vans").step(980, 4, "over the sweeper in the hole").step(1270, 4, "run the roofs that stop behind the truck") \
		.step(1286, 4, "up onto its deck and through the gate in the air")
	b.line("fast", "fast").needs("a hop to L2 as the second truck swings in, and a low crossing of L3 between two oncoming trucks") \
		.step(40, 3, "the start van").step(430, 3, "the L3 vans to their front").step(500, 2, "onto the flatbed that clears the crossover") \
		.step(700, 2, "the L2 decks").step(820, 4, "low across L3 to L4").step(980, 4, "the hole by the wall").step(1286, 4, "over the truck")
	b.moment("m_wrong", 150, "payoff", "Lane 1 is coming at you")
	b.moment("m_ho1", X1, "payoff", "First head-on: watch it")
	b.moment("m_ho2", X2, "timing", "Second head-on: be past the crossover, or out of L2")
	b.moment("m_flip", 600, "payoff", "Lane 3 closes and turns oncoming")
	b.moment("m_cross", 820, "timing", "Low crossing between two oncoming trucks")
	b.moment("m_wall", 980, "jump", "The hole by the noise wall")
	b.moment("m_broad", BROADSIDE, "jump", "Up onto the truck and through the gate")
