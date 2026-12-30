## A test fixture, not a shipped level: a straight three-lane road of 520 m
## under the hold (b.rules("build3"), LevelHold). The runner starts on a van
## in the right lane (L3) at 40 m; a convoy of ten vans 7 m apart drives in
## the middle lane (L2) beside and ahead of it, and leaves to the left (L1 is
## empty), so its way off the road is always clear. Hop forward along the
## convoy and a van carries you over the finish at 330 m; stand still and
## the start van signals at the hold and leaves.
##
## make(mode) gives the start van that leave: "" is the default (swerve off
## to the outer edge, the right), else "brake", "tip", "exit" (exit 'ex' on
## the right at 200 m; the van starts at 110 m, inside its approach, and takes
## it in the plan too), "road_end" (a gap across the road from 170 to 200 m, and no convoy) or
## "swerve_off". A van follows the start van in L3 ("brake" and "tip": the
## driver behind must stop). Variant "nohold" is the default level without
## the rule; "cross" sends the convoy off to the right, across L3, which the
## validator must refuse.
##
## Written in the documents' units with the builder's words: places and
## speeds are scaled with the preset's traffic (x1.25 at the default preset).
extends RefCounted

const PATH := "res://tests/level/hold/fixtures/hold_road.gd"

var variant := ""

func define(b: LevelBuilder) -> void:
	b.level("fixture-hold-road", "Hold road").world(1, 1).idea("Nothing lasts: a roof carries you a few seconds, then leaves")
	b.look("night_port").music("w1").random_seed(5)
	if variant != "nohold":
		b.rules(LevelHold.RULE)
	var road := b.road().lanes(3)
	if variant == "road_end":
		road.straight(170).gap("end", 170, 200).straight(320)
	else:
		road.straight(520)
	if variant == "exit":
		road.exit("ex", 200, "right")
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(330).kill_depth(4.0)

	b.section("start").at(110 if variant == "exit" else 40)
	var start := b.start_vehicle("van", 3, 14.0)
	match variant:
		"brake", "tip", "road_end", "swerve_off":
			start.leaves(variant)
		"exit":
			start.leaves("exit", {"exit": "ex"}).take_exit("ex")
	if ["brake", "tip"].has(variant):
		b.flow("follow").lane(3).kinds(["van"]).speed(14).front(22).count(1)
	if variant == "road_end":
		return
	var convoy := b.flow("convoy").lane(2).kinds(["van"]).speed(14).gaps([7]).front(150).count(10)
	convoy.leaves("swerve_off", {"side": "right" if variant == "cross" else "left"})

static func make(p_variant := "") -> LevelDef:
	var b := LevelBuilder.new()
	b.source = PATH
	var f: Object = (load(PATH) as GDScript).new()
	f.set("variant", p_variant)
	f.call("define", b)
	return b.build()
