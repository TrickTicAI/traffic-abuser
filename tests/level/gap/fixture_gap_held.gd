## A test fixture, not a shipped level: a two-lane road with a
## gap across it (no kicker, no ramp) from GAP_FROM to GAP_TO m. The runner
## stands on a parked van in lane 1, STAND_BACK m before the gap: 30 m (""),
## so the vans "near" and "far" in lane 2 reach the gap on their wheels near
## the runner, or 150 m ("rails"), so they reach it as bodies on rails, more
## than LevelRun.RAILS_BEYOND ahead, or 228 m ("release"), so they fall into
## it as bodies just inside LevelRun.FAR_AHEAD and are let go (released to the
## plan) while they fall: the Clock In case, where the plan, given back a van
## already past the gap's edge, drove it on beyond the gap. Each is a body
## (held) when it reaches the gap and must fall: the plan drops it ("fell into
## gap"), its roof gone.
extends RefCounted

const PATH := "res://tests/level/gap/fixture_gap_held.gd"
const GAP_FROM := 360.0
const GAP_TO := 420.0

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-gap-held", "Gap held").world(1, 1).idea("Trucks reaching a gap in the road fall into it")
	b.look("night_port").music("w1").random_seed(4)
	b.road().lanes(2).straight(1200).gap("hole", GAP_FROM, GAP_TO)
	b.stars(50.0, 60.0, 70.0).ranks(100, 200, 300, 400)
	b.finish(1100.0).kill_depth(4.0)
	var back := {"rails": 150.0, "release": 228.0}.get(variant, 30.0) as float
	b.section("start").at(GAP_FROM - back - 10.0)
	b.start_on("stand", 0)
	b.vehicle("stand", "van", 1, GAP_FROM - back, 0).parked()
	b.vehicle("near", "van", 2, GAP_FROM - back - 40.0, 16)
	b.vehicle("far", "flatbed", 2, GAP_FROM - back + 20.0, 16)

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
