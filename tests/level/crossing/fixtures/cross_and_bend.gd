## A test fixture, not a shipped level (not in the campaign or the catalog):
## one crossing ridden on a cross van's roof, then a tight bend where the
## flatbed the runner rides slides wide off the road. The bot plays it in the
## dressed game (tests/level/crossing/test_bot.gd).
##
## Game metres and m/s below (the builder scales the written numbers by
## LevelTuning.traffic(), x1.25 at the shipped preset).
##
## The crossing (x1 at 300 m, two lanes wide, near edge 295.2 m). The start
## van in L1 brakes gently to a hold at 291.55 m: its front stops 5.4 m short
## of a cross van's roof (296.95-299.45 m along the road). Cross vans come from
## the left at 6 m/s, one every 4.5 s (Easy 5 m/s every 5 s, Brutal 6 m/s
## every 3.5 s): a runner gets on one in front of the held van with a double
## jump and rides it across the road toward L3, where the receiver, an empty
## flatbed, stands parked with its deck from 308.85 m. The step-off is 9.4 m
## on from the roof, open about 4 s while the van carries the runner toward
## it (4.3 s on Standard at the safe line); the deck is 17.3 m and two lanes
## from the held van, which neither the idle runner nor a Flow 1 runner
## reaches without the ride (a Flow 4 runner's running double jump does: see
## test_bot.gd). A van that is missed is followed by the next one.
##
## The receiver (outer#0, L3, 23 m/s), a van parked 23 m ahead of it in L3
## (lead#0, bumper to bumper; its front 30 m ahead), the escape (inner#0, L2,
## 21 m/s, parked 36 m on from the receiver) and a tanker and a van in L1
## ahead of the escape (side_t, side_v, 21 m/s) are let go at fixed times on
## the plan's clock (24 s; the escape and L1 1.07 s later), so the level plays
## the same for every runner and every restart: a runner who gets across
## early waits on the parked deck. Then a 180 m straight with checkpoint cp2
## on it (the restart is on the receiver), and a 60 m radius bend of 95
## degrees to the left taken at 23 m/s. lead#0 slides wide off its outside
## edge early in the bend (15 m into the arc, at 495 m: signal from 31.1 s,
## slide at 33.0 s); the receiver slides as late in the bend as its travel
## allows (43 m before the arc's end, at 536.3 m: signal from 34.2 s, slide at
## 36.1 s). So a runner on the receiver sees the van ahead flash, step out and
## go over the edge, and 1.2 s after that slide the deck under it lights up.
## A rider who stays goes off the road with it. The L1 traffic leans through
## the bend 20 to 50 m ahead of the escape, clear of both swept areas (they
## slide to the right). Checkpoint cp is 75 m before the crossing's near edge.
##
## The last stretch: a hold stops L1 and L2 short of the finish, and the
## runner leaves the stopped escape through the finish gate in the air, 120 m
## past the receiver's slide.
extends RefCounted

const PATH := "res://tests/level/crossing/fixtures/cross_and_bend.gd"
## Written numbers (the builder scales them).
## Where lead#0 slides (15 m into the arc) and where the receiver does (43 m,
## its travel, before the arc's end).
const LEAD_SLIDE_AT := 396.0
const SLIDE_AT := 429.0
const RELEASE_T := 24.0
const ESCAPE_LATE := 1.07
const CP2_TIME := 29.0
const LEAD_FRONT := 282.28

func define(b: LevelBuilder) -> void:
	var k := LevelTuning.traffic()
	b.level("fixture-cross-and-bend", "Cross and bend").world(1, 1).idea("Ride a cross van over a crossing, then leave a flatbed that slides wide")
	b.look("night_port").music("w1").random_seed(7)
	b.road().lanes(3).straight(384).arc(95, 48).straight(80)
	b.stars(45.0, 46.5, 72.0).ranks(100, 200, 300, 400)
	b.finish(525).kill_depth(4.0)

	b.section("start").at(40)
	b.start_vehicle("van", 1, 14.0)
	# The main road's traffic brakes to a stand short of the crossing and stays there.
	b.hazard("hold", "traffic_stop").at(233.24).lanes([1, 2, 3]).param("brake", 1.5)
	# Past the crossing: the receiver in L3 (it slides wide at the bend), the escape in L2.
	b.flow("outer").lane(3).kinds(["flatbed"]).speed(18.4).front(258.28).count(1).parked() \
		.slide_wide(SLIDE_AT, 2.0, 0).only([0])
	b.flow("inner").lane(2).kinds(["flatbed"]).speed(16.8).front(287.08).count(1).parked()
	# Ahead of the receiver in L3: a van that loses the bend about a second before it.
	b.flow("lead").lane(3).kinds(["van"]).speed(18.4).front(LEAD_FRONT).count(1).parked() \
		.slide_wide(LEAD_SLIDE_AT, 2.0, 0).only([0])
	# Lane 1 through the bend, ahead of the escape: ordinary traffic, leaning in the bend.
	b.flow("side_t").lane(1).kinds(["tanker"]).speed(16.8).front(315.08).count(1).parked()
	b.flow("side_v").lane(1).kinds(["van"]).speed(16.8).front(328.68).count(1).parked()
	b.event("e_go").at_time(RELEASE_T).release("outer")
	b.event("e_go_lead").at_time(RELEASE_T).release("lead")
	b.event("e_go2").at_time(RELEASE_T + ESCAPE_LATE).release("inner")
	b.event("e_go_t").at_time(RELEASE_T + ESCAPE_LATE).release("side_t")
	b.event("e_go_v").at_time(RELEASE_T + ESCAPE_LATE).release("side_v")
	# The end: L1 and L2 stop short of the finish; the gate is crossed in the air.
	b.hazard("end", "traffic_stop").at(520.2).lanes([1, 2]).param("brake", 4.0)

	b.section("cp").at(176).time(10.0)
	b.start_vehicle("van", 1, 14.0)
	b.section("cp2").at(296).time(CP2_TIME)
	b.start_on("outer", 0)

	b.crossing("x1").at(240).lanes(2).ride_out(24) \
		.traffic("x1_l").lane(1).from("left").kinds(["van"]).speed(6.0 / k).count(1) \
			.first(16.0).every(4.5) \
			.on("easy", {"speed": 5.0 / k, "every": 5.0}).on("brutal", {"speed": 6.0 / k, "every": 3.5})

static func make() -> LevelDef:
	return LevelBuilder.from_script(PATH)
