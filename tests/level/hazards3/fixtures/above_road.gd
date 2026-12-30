## A test fixture, not a shipped level (hazards from above): a
## straight three-lane road of 560 m. The runner starts on a van in the middle
## lane (L2) at 40 m; a cluster of three vans drives beside and ahead of it
## (L1, L3 and L2 ahead), all at the start van's speed, so it is a ride to the
## finish at 360 m. One hazard stands across all three lanes at 200 m, its
## cycle set so the start van meets it while it is on (AT, PHASE):
##   "sweep"  (default) a sweeping laser, beam 4.0-4.4 m: a van rider hops it
##   "pulse"  the same beam standing across, on and off in its rhythm
##   "cut"    a pulse laser at 2.6-3.0 m: it cuts every van it meets (their
##            roofs are 3.2 m), the start van too
##   "high"   a pulse laser at 5.2-5.6 m: over a van rider's head
##   "drop"   a crane drops a container on L2 at 200 m, fired by an event at
##            a time so it lands on the start van
##   "girder" the same with a girder across L1-L3 from a crane over the road
##   "ball"   a wrecking ball swinging across the three lanes; it meets the
##            start van and the vans beside it
## Without "build3": no hold, so standing still is only the hazards' problem.
## Written in the documents' units with the builder's words: places and
## speeds are scaled with the preset's traffic (x1.25 at the default preset).
extends RefCounted

const PATH := "res://tests/level/hazards3/fixtures/above_road.gd"
## The hazard's place (documents' metres) and the plan time the start van's front meets it.
const AT := 200.0
const SPEED := 14.0

var variant := "sweep"

func define(b: LevelBuilder) -> void:
	b.level("fixture-above-road", "Above road").world(1, 1).idea("Lasers, drops and a wrecking ball over a cluster")
	b.look("night_port").music("w1").random_seed(7)
	b.road().lanes(3).straight(560)
	b.stars(24.0, 30.0, 50.0).ranks(100, 200, 300, 400)
	b.finish(360).kill_depth(4.0)
	b.section("start").at(40)
	b.start_vehicle("van", 2, SPEED)
	b.cluster("c1").at(70).speed(SPEED).add("van", 1, 10.0).add("van", 3, 10.0).add("van", 2)
	# The start van's front reaches AT after (AT - 40) / SPEED seconds (scaling leaves times alone).
	var meet := (AT - 40.0) / SPEED
	if ["drop", "girder", "ball"].has(variant):
		# The way out: a van in L3 just behind the start van (and one more far back). The drop and the
		# girder miss L3; the ball, swinging from the right, has gone on over L2 (knocking the start
		# van into L1) by the time that van reaches it.
		b.cluster("c0").at(40).speed(SPEED).add("van", 3, 6.0).add("van", 3, 20.0)
	match variant:
		"sweep":
			b.hazard("l1", "laser").at(AT).all_lanes().cycle(3.0, 1.4, meet - 0.9).param("mode", "sweep").param("side", "right")
		"pulse":
			b.hazard("l1", "laser").at(AT).all_lanes().cycle(3.0, 1.2, meet - 0.6)
		"cut":
			b.hazard("l1", "laser").at(AT).all_lanes().cycle(3.0, 1.2, meet - 0.6).param("height", 2.6)
		"high":
			b.hazard("l1", "laser").at(AT).all_lanes().cycle(3.0, 1.2, meet - 0.6).param("height", 5.2)
		"drop", "girder":
			var h := b.hazard("d1", "drop").at(AT).warn(1.5)
			if variant == "girder":
				h.lanes([1, 2]).param("object", "girder").param("crane", "over")
			else:
				h.lanes([2])
			b.event("drop").at_time(meet + 0.2 - 1.5).hazard("d1", "fire")       # it lands 0.2 s after the van's front passes under
		"ball":
			b.hazard("w1", "wrecking_ball").at(AT).all_lanes().cycle(4.0, 1.6, meet - 0.55).param("side", "right")       # over L2 as the van is under it

static func make(p_variant := "sweep") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
