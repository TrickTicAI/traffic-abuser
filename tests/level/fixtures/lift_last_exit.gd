## World 1, level 8: Last Exit, the finale. Built from the level design notes, 
## w1-night-shift.md ("Level 1-8"): the road moves, and Dispatch moves traffic
## against you for the first time. A harbour run under falling containers and
## the port gate's arms; then every board goes dark and the traffic speeds up.
## At the lift bridge the leaf starts to rise and the trucks ahead are driven
## through the bridge gates and parked up the leaf to block the exit. That
## blockade is the staircase: run up their roofs and jump off the top one
## through the "LAST EXIT" gate before the towers' lamps run out.
##
## The safe line is L3: vans a single jump apart, with no arm, beam or
## container over them.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-lift-last-exit", "Last Exit").world(1, 8)
	b.idea("The road moves: a lift bridge rises and the traffic parked up it is the staircase out")
	b.look("night_port", "", "", "rain").music("w1").random_seed(108)
	# The quay, a left curve, the long straight to the bridge approach (which climbs 6 m in
	# its curve), and the bridge: its leaf is hinged at 1,600 m and 40 m long.
	# The leaf rises 1.5 degrees a second from 1.0 s after the runner passes 1,480 m; when it
	# reaches 40 degrees (27.7 s) the last tower lamp goes out and the attempt fails. The L2
	# and L3 vehicles 20 to 160 m ahead at that moment are driven through the booms and parked
	# nose to tail up the leaf and on the deck before it; L1 stops at its boom.
	b.road().lanes(3).straight(380).arc(-25, 600).straight(420).arc(20, 700, 6).straight(393.9) \
		.gap("lift", 1600, 1640).lift("lift", 1600, 40, {"rate": 1.5, "max": 45, "delay": 1.0, "deadline_angle": 40, "lamps": 5,
			"fail": "Missed the last exit", "booms": 1560, "lanes": [2, 3], "from": 20, "to": 160, "reroute_delay": 0.5, "speed": 26,
			"water_from": 1560, "water": 20, "easy": {"rate": 1.2}, "brutal": {"rate": 2.0}})
	# Places: the container yard to 600 m, the port approach to 1,420 m, the bridge approach to the hinge
	# at 1,600 m, then water: the leaf (built by LiftBridge) and the viaduct beyond the gate.
	b.dress("container_yard").dress("port_approach", 600).dress("bridge_approach", 1420).dress("viaduct_water", 1600)
	# The bridge is LiftBridge's own nodes for now (src/level/lift_bridge.gd), grey boxes or the existing
	# hz_bridge_leaf and finish_gate models stretched to size. The art team's lift bridge models (not
	# in this repository, and nothing here needs them) would
	# replace, by node under "LiftBridge":
	#   "Leaf" (the moving body; its picture is hz_bridge_leaf's leaf, stretched to 40 m)
	#       <- w1_lift_leaf, its node "leaf" turning 0 to 45 degrees about the hinge at s 1,600. Same place, same turn.
	#   "Pier" (hz_bridge_leaf's piers, beacons and pinion, at the hinge)      <- w1_lift_hinge, one on either side
	#   "Towers": finish_gate stretched to 40 m as "FinishGateArt" (or grey posts and a beam), ten boxes
	#       with meta "lamp" 0 to 4, and the Label3D "LastExit"
	#       <- two w1_lift_tower (light_count_0 to 4 with fx_count_0 to 4) and w1_lift_gate (the words go on
	#       light_board). Two differences: here they stand at s 1,640, in the gate plane the runner must cross
	#       (b.finish(1640), the leaf's tip), and the models are planned at s 1,645; and here lamp 4 is the
	#       highest and goes out first, where the model's light_count_0 is the highest (model i = 4 - lamp).
	#   "Boom1" to "Boom3" at s 1,560, each a post on the lane's negative-x side and a striped "Arm" (up at 80 degrees,
	#       down in 0.6 s, its underside 1.0 m up); a broken boom hides its arm and throws two "BoomPiece" boxes
	#       <- w1_lift_boom (node "boom", 0 to 85 degrees) and w1_lift_boom_broken at the same place
	#   Nothing here yet                                                        <- w1_lift_span, the fixed span
	#       beyond the gate: it would start at s 1,640 here (the model's notes say s 1,645).
	# Stars: the plan's best route at Flow 4 is 44.8 s; its single-jump line in L2 and L3 is 71.2 s; the bot's
	# runs through the game (fast profile, Standard) are in the level's section of the document.
	b.stars(52.5, 75.0, 100.0)
	# The gate stands where the leaf's tip rests when it is down: a jump from the top of the
	# leaf has to come over the far road's edge there.
	b.finish(1640).kill_depth(4)
	b.dare("no-slide", "Finish without sliding")

	# ---- S1 "Crane Alley" ---------------------------------------------------------------
	b.section("s1").at(40)
	b.vehicle("v0", "van", 2, 40, 20)
	b.start_on("v0", 0)
	# L1, 22 m/s: a car carrier, then two vans, 6 m apart.
	b.flow("l1").lane(1).kinds(["carrier", "van", "van"]).speed(22).gap(6).fill(-320, 760)
	# L2, 20 m/s: vans 4 m apart, around the start van.
	b.flow("l2").lane(2).kinds(["van"]).speed(20).gap(4).fill_ahead_of("v0", 1000)
	b.flow("l2_back").lane(2).kinds(["van"]).speed(20).gap(4).fill(-200, 29)
	# L3, 18 m/s: the safe lane. Vans 4 m apart the whole way (roof gaps 5.9 m, inside a
	# single jump); the port gate has no arm over it and nothing falls on it.
	b.flow("l3").lane(3).kinds(["van"]).speed(18).gap(4).fill(-120, 1040)

	# Crane Alley: a container comes down on L1, then one on L2, each 2.0 s after the
	# runner passes its trigger. They stay where they land and the lane behind them is shut.
	b.hazard("fc1", "falling_container").at(260).lanes([1]).warn(2.0).param("stays", 1) \
		.on("easy", {"warn": 3.0}).on("brutal", {"warn": 1.5})
	b.hazard("fc2", "falling_container").at(380).lanes([2]).warn(2.0).param("stays", 1) \
		.on("easy", {"warn": 3.0}).on("brutal", {"warn": 1.5})
	# The port gate: arms over L1 and L2, the L2 arm 0.4 s after the L1 arm. Down 1.1 s,
	# up 0.9 s (1.2 s on Easy, 0.7 s on Brutal). The truck lane L3 has none.
	b.hazard("arm_1", "barrier_arm").at(520).lanes([1]).param("clearance", 4.4).cycle(2.0, 1.1, 0.0).warn(1.0) \
		.on("easy", {"period": 2.3, "active": 1.1, "phase": 0.0}).on("brutal", {"period": 1.8, "active": 1.1, "phase": 0.0})
	b.hazard("arm_2", "barrier_arm").at(520).lanes([2]).param("clearance", 4.4).cycle(2.0, 1.1, 0.4).warn(1.0) \
		.on("easy", {"period": 2.3, "active": 1.1, "phase": 0.4}).on("brutal", {"period": 1.8, "active": 1.1, "phase": 0.4})

	b.board("b_lift", 150, "")
	b.event("e_intro").at_start().narrate("w1.l8.intro.a").show_text("b_lift", "BRIDGE LIFT 02:00")
	b.event("e_fc1").when_player_passes(180).hazard("fc1", "fire")
	b.event("e_fc2").when_player_passes(300).hazard("fc2", "fire")
	b.event("e_finish").at_finish().narrate("w1.l8.finish.a")
	b.say("w1.l8.intro.a", "spectator", "Last exit before the desert. Something's stacking up ahead.")
	b.say("w1.l8.finish.a", "spectator", "It closed that exit for you. It's never done that.")

	# ---- S2 "Blackout": every board goes dark and every lane drives 4 m/s faster ---------
	b.section("cp_black").at(700).time(21.5).note("on an L3 van; the boards are dark and the traffic is speeding up")
	b.start_vehicle("van", 3, 18)
	b.board("b_dark", 720, "")
	b.event("e_black").when_player_passes(680).surge(4, 3.0).show_text("b_lift", "").music("blackout")
	# The signalled crash: the first L2 van with its rear 60 m or more ahead brakes and wrecks.
	b.event("e_crash").when_player_passes(900).wreck_ahead("l2", 60, 2.0)
	# A low gantry under the dark boards, over L1 and L2.
	b.hazard("g1", "low_gantry").at(1050).lanes([1, 2]).param("clearance", 4.4).warn(2.0)

	b.section("cp_easy").at(1000).time(30.5).easy_only().note("Easy only: on an L3 van before the gantry")
	b.start_vehicle("van", 3, 18)

	# ---- S3 "Lift" -----------------------------------------------------------------------
	b.section("cp_lift").at(1420).time(43.0).note("on an L3 van, 60 m before the bridge's trigger")
	b.start_vehicle("van", 3, 18)
	b.event("e_lift").when_player_passes(1480).raise("lift").music("last_stretch")
	b.event("e_reroute").when_player_passes(1540).narrate("story.w1.l8.reroute")
	b.say("story.w1.l8.reroute", "spectator", "It's moving traffic to block you. It never does that.")

	# Coins on the fast line.
	b.coin("c1", 246, 2.0, 4.2)
	b.coin("c2", 274, 1.5, 5.0)
	b.coin("c3", 366, 1.0, 4.2)
	b.coin_line("c4", 516, 524, 2.0, 2, 3.7)
	b.coin_line("c6", 940, 1000, 1.0, 2, 4.2)
	b.coin_line("c8", 1046, 1054, 2.0, 2, 3.7)
	# The reroute: over the roofs of the trucks driven at the bridge, on the deck before the hinge.
	b.coin_line("c10", 1500, 1540, 3.0, 2, 4.2)
	b.coin_line("c12", 1574, 1592, 2.0, 2, 4.2)
	# The leap: the arc of a jump off the lead van's roof while the leaf is near 10 degrees,
	# hung over the leaf's tip before the gate. A later, steeper leaf has swallowed them.
	b.coin("c14", 1633, 2.0, 11.6)
	b.coin("c15", 1634, 2.0, 12.4)
	b.coin("c16", 1635, 2.0, 12.9)
	b.coin("c17", 1636, 2.0, 13.2)
	b.coin("c18", 1637, 2.0, 13.3)
	b.coin("c19", 1638, 2.0, 13.1)
	b.coin("c20", 1639, 2.0, 12.6)

	b.line("safe", "safe").single_jumps().step(40, 2, "the start van").step(70, 3, "one lane right, onto the L3 vans") \
		.step(700, 3, "hop forward along L3").step(1420, 3, "L3 to the bridge: run the parked roofs, up the leaf, and jump through the gate")
	b.line("fast", "fast").needs("Flow 3; the slide under an arm and the gantry") \
		.step(40, 2, "the start van").step(150, 1, "Crane Alley: L1 until the first container's footprint lights") \
		.step(250, 2, "past the first container").step(350, 1, "past the second") \
		.step(520, 2, "Port Gate: slide under the L2 arm").step(900, 1, "Blackout: out of L2 before the crash") \
		.step(1050, 2, "slide under the gantry").step(1440, 3, "Reroute: forward onto the trucks as they are driven at the bridge")
	b.moment("m_crane", 260, "forced_move", "Crane Alley: two containers land, on L1 then on L2")
	b.moment("m_gate", 520, "timing", "Port Gate: slide under an arm, or take L3")
	b.moment("m_black", 700, "pressure", "Blackout: every lane 4 m/s faster, and a crash in L2")
	b.moment("m_gantry", 1050, "timing", "A low gantry under the dark boards")
	b.moment("m_reroute", 1540, "pressure", "Reroute: the trucks ahead are driven through the booms and parked up the rising leaf")
	b.moment("m_stairs", 1605, "route", "The staircase: roof to roof up the tilting leaf")
	b.moment("m_leap", 1632, "payoff", "Last Exit: off the top roof and through the gate before the lamps run out")
