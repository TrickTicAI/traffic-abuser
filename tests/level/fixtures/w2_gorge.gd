## Frozen launch lab for measuring wind reach and the lower road independently of the campaign.
## World 2, level 6: Devil's Draft. Built from the level design notes, 
## w2-dry-run.md ("2-6 Devil's Draft"): wind. Dust devils off the left of the
## road throw bands of sand across it (wind_gust, LevelWind): inside a band
## that blows, a runner in the air drifts right (4.5 m over a standing jump),
## a runner on a roof does not. Lean into it or ride it across two lanes.
##
## G1 (d 400-415): a kicker over L1-L2 launches the trucks over a level 15 m gap;
## L3 has no kicker and its trucks drive off the edge (the start flatbed among
## them). Beyond G1, L3 has trucks of its own from d 430 on.
## The end: L1 runs to a kicker of its own (d 1,150-1,180) and its trucks
## fly off into the gorge (a gap under L1 only, d 1,180-1,330: LevelGorge);
## L2 and L3 drive on over the causeway beside it. A tailwind band blows along
## L1 over the gorge (d 1,185-1,215), and 8 m down lies the ledge (an old road
## deck, the fixture "ledge", d 1,250-1,320). The Leap: off an L1 truck at the
## lip, the wind carries you onto the ledge and through the gate at d 1,280.
## Places of traffic are fronts at the start (t = 0).
extends RefCounted

const LIP_G1 := 400.0
const G1_WIDE := 15.0           # the design's 23.5 m with a far side 3 m lower: on the default preset the trucks of the game fell short of it and wrecked; level 15 m gives L2 2.7 m to spare
const GORGE := 1180.0
const GORGE_END := 1330.0
const LEDGE_AFTER := 70.0          # the ledge starts 70 m past the gorge's lip (the "first" preset)
const LEDGE_LENGTH := 70.0

## Where the ledge starts past the gorge's lip, in metres of the game: 70 m on
## the "first" preset (Easy 65, Brutal 75), further on a faster one. Not the
## traffic factor: the Leap carries x(reach ^ 1.2) further (measured on "first"
## and "faster": a faster van flies higher off the kicker, the wind adds less).
static func ledge_after(extra := 0.0) -> float:
	return (LEDGE_AFTER + extra) * pow(LevelTuning.reach(), 1.2)

## The ledge's front in the documents' units (the builder scales it by the traffic factor).
static func _ledge_front(extra := 0.0) -> float:
	return GORGE + (ledge_after(extra) + LEDGE_LENGTH) / LevelTuning.traffic()

func define(b: LevelBuilder) -> void:
	b.level("w2-06-devils-draft", "Devil's Draft").world(2, 6)
	b.idea("Wind: bands of sand push you in the air, and a tailwind carries you over the gorge")
	b.look("dry_run").music("w2").random_seed(206)
	# The road (1,340 m; the finish at 1,280 m). G1's far side is level with its lip (a
	# lower far side wrecks the trucks that land: see the document). The two arcs come
	# before the pulsed bands; the gorge is on the last straight, so a truck flying off
	# the gorge kicker stays over L1 and does not drift onto the causeway.
	b.road().lanes(3).straight(LIP_G1).straight(23.5).straight(156.5).arc(-10, 800).arc(8, 900).straight(494.7) \
		.kicker("k_g1", LIP_G1, [1, 2], 20, 1.2, 6).gap("g1", LIP_G1, LIP_G1 + G1_WIDE) \
		.kicker("k_gorge", GORGE, [1], 30, 3.0).gap("gorge", GORGE, GORGE_END, "none", [1])
	b.dress("desert_flats").dress("gorge", GORGE)
	b.stars(36.0, 55.0, 64.0)     # three stars: the bot along L2 (no Leap) finishes 36.6-37.1 s on the default preset; the plan with the Leap 33.4 s
	b.finish(1280).finish_gate(-8.6, 30.0).kill_depth(12)
	# The dare "take the Leap": finish having landed on the ledge.
	b.dare("touch", "Take the Leap: land on the old road", "ledge")

	# ---- S1 -------------------------------------------------------------------------------
	b.section("s1").at(20)
	# L3, 18 m/s: flatbeds with crates and vans, 6 m apart. No kicker: they drive off G1's edge.
	b.flow("l3").lane(3).kinds(["flatbed_crates", "van"]).speed(18).gap(6).fill(-60, 392)
	b.start_on("l3", b.near("l3", 20))
	# L3 beyond G1: the same mix from 430 m on (the design's on-ramp at 460 m: its trucks
	# wrecked merging in the game, so the lane is simply filled beyond the gap).
	b.flow("l3r").lane(3).kinds(["flatbed_crates", "van"]).speed(18).gap(6).fill(430, 1330)
	# L2, 22 m/s: vans and flatbeds 5 m apart, endless; over G1 on the kicker, on over the causeway.
	b.flow("l2").lane(2).kinds(["van", "flatbed", "van"]).speed(22).gap(5).front(1300).continuous()
	# L1, 26 m/s: vans 5.5 m apart from 3 km back to 1,170 m (an endless stream would also
	# stand on the gorge and beyond it at the start); over G1, then off the gorge kicker.
	b.flow("l1").lane(1).kinds(["van"]).speed(26).gap(5.5).fill(-3000, 1170)

	# The ledge on the gorge wall, 8 m under L1, 70 m past the lip (Easy: 5 m nearer; Brutal: 5 m further).
	b.fixture("ledge", "ledge", 1, _ledge_front()) \
		.on("easy", {"front": _ledge_front(-5.0)}) \
		.on("brutal", {"front": _ledge_front(5.0)})

	# ---- the wind -------------------------------------------------------------------------
	# W1, the teach: always on over L1-L2, the lanes below dense enough that a drift lands on a roof.
	b.hazard("w1", "wind_gust").at(150).lanes([1, 2]).param("to", 190.0)
	# W2 over G1's far half: always on. A lip jump drifts right while the trucks fly.
	b.hazard("w2", "wind_gust").at(407.5).lanes([1, 2, 3]).param("to", 418.0)
	# W3-W5: blow 2.0 s, calm 2.0 s, the sand curtain 1.0 s before each blow.
	var i := 3
	for at: float in [760.0, 840.0, 920.0]:
		b.hazard("w%d" % i, "wind_gust").at(at).lanes([1, 2, 3]).param("to", at + 30.0).cycle(4.0, 2.0, 0.0).warn(1.0) \
			.on("easy", {"period": 5.0}) \
			.on("brutal", {"period": 4.0, "active": 2.5})
		i += 1
	# The tailwind over the gorge: along L1, always on; windsocks on the rim.
	b.hazard("tail", "wind_gust").at(1185).lanes([1]).param("to", 1215.0).param("dir", "forward")
	# The dust pockets.
	b.hazard("dust1", "dust_pocket").at(560).all_lanes().param("to", 680.0)
	b.hazard("dust2", "dust_pocket").at(1000).all_lanes().param("to", 1080.0)

	# ---- boards and events ----------------------------------------------------------------
	b.board("b_wind", 60, "")
	b.board("b_gap", 250, "")
	b.board("b_gorge", 900, "")
	b.board("b_lane1", 1030, "")
	b.event("e_intro").at_start().narrate("w2.l6.intro.a").show_text("b_wind", "WIND ADVISORY") \
		.show_text("b_gap", "LANE 3 NO RAMP: OFF BEFORE THE GAP")
	b.event("e_gusts").when_player_passes(760).narrate("w2.l6.gusts.a")
	b.event("e_gorge").when_player_passes(900).show_text("b_gorge", "LANE 1 ENDS: GORGE - LANES 2-3 KEEP RIGHT") \
		.show_text("b_lane1", "LANE 1: LEAP TO LEDGE - LANES 2-3: CAUSEWAY")
	b.event("e_tail").when_player_passes(1000).narrate("w2.l6.tail.a").music("last_stretch")
	b.event("e_finish").at_finish().narrate("w2.l6.finish.a")
	b.say("w2.l6.intro.a", "spectator", "Dust devils. They push you in the air. Jump short.")
	b.say("w2.l6.gusts.a", "spectator", "Wind's blowing right. Lean into it, or ride it.")
	b.say("w2.l6.tail.a", "spectator", "Wind's behind you at the gorge. Jump into it.")
	b.say("w2.l6.finish.a", "spectator", "Over the gorge on a gust. Somebody write that down.")

	# ---- S2: the checkpoint, on an L3 van ---------------------------------------------------
	b.section("cp").at(700).note("on an L3 van at 18 m/s, before the pulsed bands")
	b.start_vehicle("van", 3, 18)

	# ---- coins (20) and the pickup --------------------------------------------------------
	# G1 lip jump: 3 on the drift arc of a jump off an L2 van at the lip (22 m/s, W2 pushing right).
	_arc(b, "c1", 3, LIP_G1 + 2.0, 2.0, 22.0, 4.4, 0.3, 0.7)
	# Gust hops: 6 on the arcs of hops from L1 to L3 while W3-W5 blow (20 m/s roofs).
	_arc(b, "c4", 3, 765.0, 1.0, 22.0, 3.2, 0.25, 0.75)
	_arc(b, "c7", 3, 925.0, 1.0, 22.0, 3.2, 0.25, 0.75)
	# Two over L1 in the second dust pocket, four over L1 before the gorge kicker.
	b.coin("c10", 1030, 1.0, 6.0)
	b.coin("c11", 1060, 1.0, 6.0)
	for k in 4:
		b.coin("c%d" % (12 + k), 1090 + 18 * k, 1.0, 6.0)
	# The Leap: 5 over the gorge, along L1 on the way down to the ledge.
	for k in 5:
		b.coin("c%d" % (16 + k), 1192 + 11 * k, 1.0, 8.0 - 3.5 * float(k))
	b.pickup("p_magnet", "coin_magnet", 740, 2, 6.0)

	# ---- lines and moments ----------------------------------------------------------------
	b.line("safe", "safe").single_jumps().step(20, 3, "the start flatbed") \
		.step(150, 2, "Crosswind: one lane left onto L2, leaning into W1") \
		.step(400, 2, "over G1 on an L2 truck") \
		.step(1280, 2, "the bands short and the pockets by the lamps; over the causeway to the gate")
	b.line("fast", "fast").needs("a run along L1 and the Leap with the tailwind") \
		.step(20, 3, "the start flatbed").step(100, 2, "across").step(150, 1, "across into L1") \
		.step(1180, 1, "L1 to the gorge kicker").step(1280, 1, "The Leap onto the ledge and through the gate")
	b.moment("m_cross", 150, "teach", "Crosswind: a jump in the band drifts a lane right; hold left to cancel")
	b.moment("m_g1", 400, "jump", "G1: off L3 before the edge, over on the kicker lanes")
	b.moment("m_hop", 800, "timing", "Gust Hop: jump right as a band blows and cross two lanes")
	b.moment("m_blind", 1020, "jump", "Blind Hop: roofs by their lamps in the dust")
	b.moment("m_leap", 1180, "payoff", "The Leap: off the gorge kicker, the tailwind carries you onto the ledge")

## `n` coins on the path of a standing jump off a roof `top` metres up, moving
## at `speed` m/s in lane `lane` from road distance `at`, drifting right as a
## blowing band carries it (0.5 x 15.5 x t²), at fractions f0..f1 of the jump.
static func _arc(b: LevelBuilder, first: String, n: int, at: float, lane: float, speed: float, top: float, f0: float, f1: float) -> void:
	var air := LevelReach.air_time(0.0)
	var start := int(first.substr(1))
	for k in n:
		var f := lerpf(f0, f1, float(k) / float(maxi(n - 1, 1)))
		var t := f * air
		var up := Player.JUMP_SPEED * t - 0.5 * (Player.GRAVITY_RISING if t < Player.JUMP_SPEED / Player.GRAVITY_RISING else Player.GRAVITY_FALLING) * t * t
		if t >= Player.JUMP_SPEED / Player.GRAVITY_RISING:
			var tp := Player.JUMP_SPEED / Player.GRAVITY_RISING
			up = Player.JUMP_SPEED * Player.JUMP_SPEED / (2.0 * Player.GRAVITY_RISING) - 0.5 * Player.GRAVITY_FALLING * (t - tp) * (t - tp)
		var drift := 0.5 * LevelWind.PUSH * t * t
		b.coin("c%d" % (start + k), at + speed * t, lane + drift / LevelCatalog.LANE_WIDTH, top + 1.0 + up)
