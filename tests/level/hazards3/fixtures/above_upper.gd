## A test fixture, not a shipped level (hazards from above over
## an upper road): a straight three-lane road of 560 m with a one-lane upper
## road on its left, the "pier" (lane 0), DECK m up from 20 to 520 m. The
## runner starts on a van on the pier at 40 m; vans drive in L1 beside and
## behind it at its speed, a jump down from the pier van's roof: the way out.
## Finish at 360 m. One hazard at AT, its cycle set so the start van meets it
## while it is on:
##   "ball"       (default) a wrecking ball over the pier (.param("road",
##                "pier")), swinging from the right: it knocks the pier van
##                off the pier's outer edge and throws a rider who stays
##   "ball_in"    the same swinging from the left: a knock off the pier's
##                inner edge, down onto the main road (a validator failure)
##   "main_ball"  a wrecking ball over L1 of the main road whose arc reaches
##                the pier lane: it strikes the pier van there too
##   "laser"      a pulse laser over the pier at 4.0-4.4 m above its deck: a
##                rider on the pier van's roof hops it
##   "laser_cut"  the same at 2.6-3.0 m: it cuts the pier van
## No hold, so standing still is only the hazards' problem.
## Written in the documents' units with the builder's words.
extends RefCounted

const PATH := "res://tests/level/hazards3/fixtures/above_upper.gd"
const AT := 200.0
const SPEED := 14.0
## The pier's height above the main road (documents' metres; a size: not scaled).
const DECK := 2.0
## Sideways space between L1 and the pier lane.
const GAP := 0.6

var variant := "ball"

func define(b: LevelBuilder) -> void:
	b.level("fixture-above-upper", "Above upper").world(1, 1).idea("A wrecking ball and a laser over an upper road")
	b.look("night_port").music("w1").random_seed(7)
	b.road().lanes(3).straight(560).upper("pier", "left", 1, 20, 520, [[20, DECK], [520, DECK]], GAP)
	b.stars(24.0, 30.0, 50.0).ranks(100, 200, 300, 400)
	b.finish(360).kill_depth(4.0)
	b.section("start").at(40)
	b.start_vehicle("van", 0, SPEED)
	# The way out: vans in L1 beside the pier van and behind it, all at its speed.
	b.cluster("c1").at(46).speed(SPEED).add("van", 1).add("van", 1, 10.0).add("van", 1, 20.0)
	b.cluster("c2").at(90).speed(SPEED).add("van", 1).add("van", 2, 6.0).add("van", 3, 6.0)
	var meet := (AT - 40.0) / SPEED
	match variant:
		"ball":
			b.hazard("w1", "wrecking_ball").at(AT).lanes([0]).param("road", "pier").cycle(4.0, 1.6, meet - 0.65).param("side", "right")       # over the pier lane as the van's middle passes
		"ball_in":
			b.hazard("w1", "wrecking_ball").at(AT).lanes([0]).param("road", "pier").cycle(4.0, 1.6, meet - 0.65).param("side", "left")
		"main_ball":
			b.hazard("w1", "wrecking_ball").at(AT).lanes([1]).cycle(4.0, 1.6, meet - 1.4).param("side", "right")
		"laser":
			b.hazard("l1", "laser").at(AT).lanes([0]).param("road", "pier").cycle(3.0, 1.2, meet - 0.6).param("height", 4.0)
		"laser_cut":
			b.hazard("l1", "laser").at(AT).lanes([0]).param("road", "pier").cycle(3.0, 1.2, meet - 0.6).param("height", 2.6)

static func make(p_variant := "ball") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
