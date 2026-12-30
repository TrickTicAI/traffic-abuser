## A test fixture, not a shipped level: a row of vans close enough to hop, a
## coin over the first gap, a fixed coin after the checkpoint.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-play", "Play").world(1, 1).idea("One hop, two coins, one checkpoint")
	b.road().lanes(2).straight(600)
	b.stars(20.0, 30.0, 40.0).ranks(100, 200, 300, 400)
	b.finish(560)
	b.dare("no-slide", "Finish without sliding")
	b.section("start").at(40)
	b.flow("row").lane(1).kinds(["van"]).speed(20).gap(3).front(80).count(5)
	b.start_on("row", 4)
	b.coin_on("c-gap", "row", 4, 1.5, 4.4)
	b.event("hello").at_start().narrate("intro").show_text("b1", "GO")
	b.say("intro", "spectator", "One hop. Do not fall.")
	b.board("b1", 150, "")
	b.wait_zone("wait", 100, 140)
	b.section("cp").at(200).time(6.0)
	b.start_vehicle("van", 2, 20)
	b.coin("c-fixed", 230, 2, 4.2)
