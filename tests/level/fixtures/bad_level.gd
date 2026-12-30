## A test fixture: every line here is a mistake the builder must name.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-bad", "Bad")
	b.road().lanes(3).straight(500)
	b.stars(50.0, 40.0, 30.0)
	b.finish(450)
	b.section("start").at(20)
	b.flow("dup").lane(1).kinds(["vann"]).speed(20).gap(5).front(100).count(4).every(2)
	b.flow("dup").lane(2).kinds(["van"]).speed(20).gap(8).front(100).count(2)
	b.flow("wide").lane(5).kinds(["carrier"]).speed(20).gap(1).front(100).count(2)
	b.flow("ahead").lane(1).kinds(["van"]).speed(20).ahead_of_player(60).enter_by("nowhere")
	b.coin_on("c1", "ghost", 0, 2.0, 5.0)
	b.hazard("g1", "low_gantree").at(200).all_lanes()
	b.hazard("a1", "barrier_arm").at(900).all_lanes().cycle(2.0, 3.0).warn(0.3)
	b.event("e1").when_player_passes(100).wreck("ghost")
