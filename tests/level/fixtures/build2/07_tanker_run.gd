## World 1, level 7: Tanker Run. Built from the level design notes, 
## w1-night-shift.md ("Level 1-7"): danger from behind. A crash behind the
## runner starts a fire front that comes up the road faster than any lane
## drives; every fuel tanker it gets within 40 m of strobes for 2 s and blows.
##
## The safe line is L2: vans and boost trucks a single jump apart, no tankers,
## no beam, no container, and fast enough on foot to stay ahead of the fire.
## L1 is the risky lane: fuel tankers with 0.7 m walkways, a low beam, and a
## container that a crane drops into it.
##
## A blast wrecks every vehicle within 8 m, which from a lane reaches both
## lanes beside it. So the two blasts that are set pieces (the lesson and the
## last one) are tankers on on-ramps, still out to the side when they blow:
## they throw, they wreck nothing in the lanes. The chain's blasts all happen
## behind a runner who keeps ahead of the front.
##
## Places of traffic are fronts at the start (t = 0). The lanes run at 22, 20
## and 18 m/s, so a three-star run only gains about 340 m on L1 in the whole
## level: L1 is laid out by where the run meets it, not by where it stands.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("w1-07-tanker-run", "Tanker Run").world(1, 7)
	b.idea("Danger from behind: a fire front runs up the road and sets off every fuel tanker it reaches")
	b.look("night_port", "", "", "wet").music("w1").random_seed(107)
	# Two curves that rise and fall 3 m. The lesson's tanker comes up the right on-ramp,
	# the last one up the left on-ramp beside the gate.
	b.road().lanes(3).straight(420).arc(16, 700, 3).straight(360).arc(-16, 700, -3).straight(250) \
		.entry("on_t", 475, "right", 110).entry("on_last", 1414, "left", 110)
	# Places (for the look pass): 0-420 "port approach"; 420-1171 "container yard" (the overpass crane at 980); 1171-1421 "bridge approach"
	b.dress("port_approach").dress("container_yard", 420).dress("bridge_approach", 1171)
	# Two stars: the plan's beginner line (L2, single jumps, Flow 0) at the default movement, 52.1 s, plus
	# 5 s. It was 54.5 s; at the default movement the bot's own runs reach 54.8 s (seed 2), over that.
	b.stars(46.5, 57.0, 73.5)
	b.finish(1405).kill_depth(4)
	b.dare("no-double-jump", "Finish without the double jump")

	# ---- S1 "Hazmat" --------------------------------------------------------------------
	b.section("s1").at(40)
	b.vehicle("v0", "van", 2, 40, 20)
	b.start_on("v0", 0)
	# L2, 20 m/s: the safe lane. Vans and boost trucks exactly 4 m apart, no tankers.
	b.flow("l2").lane(2).kinds(["van", "van", "boost_truck", "van"]).speed(20).gap(4).fill_ahead_of("v0", 820)
	b.flow("l2_back").lane(2).kinds(["van", "van", "boost_truck", "van"]).speed(20).gap(4).fill(-300, 29)
	# L1, 22 m/s, from the back: tankers and vans, then five tankers nose to tail (the
	# Walkway Run), then 100 m of empty lane that the container falls into, then
	# tankers and vans again to the gate.
	b.flow("l1_walk").lane(1).kinds(["fuel_tanker"]).speed(22).gap(5).fill(112, 205)
	b.flow("l1").lane(1).kinds(["fuel_tanker", "van", "fuel_tanker"]).speed(22).gap(5).fill(-300, 115)
	b.flow("l1_last").lane(1).kinds(["fuel_tanker", "van"]).speed(22).gap(5).fill_from(305, 640)
	# L3, 18 m/s: loaded flatbeds, tankers and vans, 6 m apart.
	b.flow("l3").lane(3).kinds(["flatbed_crates", "fuel_tanker", "van"]).speed(18).gap(6).fill(-300, 900)
	# The lesson: one fuel tanker crawls up the right slip road and blows 70 m before it
	# joins, 12 m outside L3 and about 150 m ahead of a runner on the three-star line.
	b.flow("k_teach").lane(3).kinds(["fuel_tanker"]).speed(6).count(1).on_event().enter_by("on_t").ahead_of_player(233)
	# The last one, up the left slip road: it blows at 1,365 m, 11.5 m outside L1 (a throw
	# for a runner in L1 beside it, out of reach of L2, and it wrecks nothing in the lanes).
	b.flow("k_last").lane(1).kinds(["fuel_tanker"]).speed(6).count(1).on_event().enter_by("on_last").ahead_of_player(104)

	b.hazard("ex_t", "tanker_blast").at(420).lanes([3]).param("flow", "k_teach").warn(2.0)
	# The chain front: 60 m behind the runner at 24 m/s (Easy 90 m and 22, Brutal 25).
	b.hazard("fire", "fire_front").at(300).all_lanes().param("to", 1360) \
		.on("easy", {"params": {"to": 1360, "front_speed": 22, "behind": 90}}) \
		.on("brutal", {"params": {"to": 1360, "front_speed": 25}})
	# A low beam over L1 only: a walkway is too high to slide under it.
	b.hazard("g1", "low_gantry").at(800).lanes([1]).param("clearance", 4.4).warn(2.0)
	# The crane's container lands in L1 at 32.0 s and stays; L1 stops behind it.
	b.hazard("fc1", "falling_container").at(982).lanes([1]).param("length", 12.2).warn(2.0) \
		.on("easy", {"warn": 3.0}).on("brutal", {"warn": 1.5})
	b.hazard("ex_last", "tanker_blast").at(1365).lanes([1]).param("flow", "k_last").warn(2.0)

	b.board("b_hazmat", 150, "")
	b.board("b_incident", 320, "")
	b.event("e_intro").at_start().narrate("w1.l7.intro.a").show_text("b_hazmat", "HAZMAT CONVOY: KEEP CLEAR")
	b.event("e_teach").when_player_passes(150).spawn("k_teach")
	b.event("e_ex_t").when_player_passes(200).hazard("ex_t", "fire")
	b.event("e_fire").when_player_passes(300).hazard("fire", "fire").show_text("b_incident", "HAZMAT INCIDENT").music("high")
	b.event("e_last_tanker").when_player_passes(1235).spawn("k_last")
	b.event("e_ex_last").when_player_passes(1306).hazard("ex_last", "fire")
	b.event("e_last").when_player_passes(1300).music("last_stretch")
	b.event("e_finish").at_finish().narrate("w1.l7.finish.a")
	b.say("w1.l7.intro.a", "spectator", "Tankers. Round tank, thin walkway. Feet in the middle.")
	b.say("w1.l7.finish.a", "spectator", "Tanker run done and nothing caught fire. Much.")

	# ---- S2 "Fire": the checkpoint. The front stands 40 m behind it at a restart ----------
	b.section("cp_fire").at(720).time(23.5).note("on an L2 van at rest, the fire front 40 m behind")
	b.start_vehicle("van", 2, 20)
	# On the plan clock, so the lane it lands in is empty whoever is watching.
	b.event("e_fc1").at_time(6.5).hazard("fc1", "fire")

	# Coins (20), all on the risky lines. First Boost: over a boost pad and the jump off it.
	var pad := b.near("l2", 96)
	b.coin_on("c1", "l2", pad, -5.0, 4.8)
	b.coin_on("c2", "l2", pad, 1.0, 5.4)
	b.coin_on("c3", "l2", pad, 7.0, 5.0)
	# Walkway Run: one over the middle of each walkway.
	for i in 5:
		b.coin_on("c%d" % (i + 4), "l1_walk", 4 - i, -8.0, 4.7)
	# Get Low: in L2 beside the end of the L1 beam.
	b.coin("c9", 800, 2, 4.6)
	# Falling Container: in L2 along its footprint.
	for i in 4:
		b.coin("c%d" % (i + 10), 973 + 6 * i, 1.75, 4.5)
	# Blast Ride: the arc the last blast throws a runner along, from L1 across L2.
	for i in 7:
		b.coin("c%d" % (i + 14), 1352 + 7 * i, 1.3 + 0.2 * i, 5.0 + 3.0 * (float(i) / 6.0) * (1.0 - float(i) / 6.0) * 4.0 / 3.0)

	# Pickups, both on the fast line in L1 (4.7 m: over a tanker's walkway): a coin magnet as
	# the Walkway Run begins, nitro for the run to the gate past the container.
	b.pickup("p_magnet", "coin_magnet", 470, 1, 4.7)
	b.pickup("p_nitro", "nitro", 1120, 1, 4.7)

	b.line("safe", "safe").single_jumps().step(40, 2, "the start van").step(700, 2, "hop forward along L2, ahead of the fire") \
		.step(1380, 2, "L2 to the gate")
	b.line("fast", "fast").needs("Flow 3 on the walkways") \
		.step(40, 2, "the start van").step(200, 1, "onto the L1 tankers").step(480, 1, "Walkway Run") \
		.step(760, 2, "Get Low: off L1 before the beam").step(1110, 1, "back to L1 past the container").step(1380, 1, "Blast Ride")
	b.moment("m_boost", 100, "jump", "First Boost: land on a pad and jump straight off it")
	b.moment("m_walk", 480, "jump", "Walkway Run (coin line): 0.7 m wide landings, strobes behind")
	b.moment("m_low", 800, "timing", "Get Low: leave L1 before the beam")
	b.moment("m_container", 982, "timing", "Falling Container: read the footprint, pass in L2")
	b.moment("m_ahead", 1150, "timing", "Stay ahead: the front behind you the whole second half")
	b.moment("m_blast", 1365, "payoff", "Blast Ride (coin line): in L1 as the last tanker blows beside the gate")
