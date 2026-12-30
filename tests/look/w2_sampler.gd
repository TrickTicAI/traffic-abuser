## A road through every World 2 dressing theme in turn, for the look's tests
## and captures (tests/look, tools/look/capture.sh): not a level of the game,
## and not in the catalog. Three lanes, 2,900 m, a theme every 260 m in the
## order of DressKit.W2_THEMES, with decks to ride, one low beam (so the sight
## and keep-clear rules have a hazard to guard) and one board.
extends RefCounted

const EVERY := 260.0

func define(b: LevelBuilder) -> void:
	b.level("w2-look-sampler", "Dry Run sampler").world(2, 1)
	b.idea("Every World 2 scenery theme in turn; a fixture, not a level")
	b.look("dry_run").music("w1").random_seed(207)
	var at := 0.0
	for id: String in DressKit.W2_THEMES:
		b.dress(id, at)
		at += EVERY
	b.road().lanes(3).straight(500).arc(14, 700).straight(520).arc(-22, 800).straight(700).arc(10, 900).straight(560)
	b.stars(70.0, 90.0, 110.0)
	b.finish(2860).kill_depth(4)

	b.section("s1").at(40)
	b.vehicle("v0", "van", 2, 40, 20)
	b.start_on("v0", 0)
	b.flow("l2_decks").lane(2).kinds(["flatbed"]).speed(20).gap(3).fill_ahead_of("v0", 2960)
	b.flow("l3_decks").lane(3).kinds(["flatbed"]).speed(20).gap(3).fill_ahead_of("v0", 2968.5, -1.5)
	b.flow("l1_vans").lane(1).kinds(["van"]).speed(23).gap(6).fill(20, 900)
	b.hazard("g1", "low_gantry").at(700).all_lanes().param("clearance", 4.4).param("sight", 160).warn(2.5)
	b.board("b_open", 250, "")
	b.event("e_intro").at_start().show_text("b_open", "DRY RUN: SAMPLER")
	b.section("cp_mid").at(1500).time(70.0).note("on an L2 deck")
	b.start_vehicle("flatbed", 2, 20)
