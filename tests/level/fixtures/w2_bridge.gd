## A test fixture, not a shipped level: the broken bridge of 2-5 Bridge Out on
## its own. A kicker across all three lanes (the buckled deck end: 34 m to a
## lip 4.0 m high, 12 degrees at the lip), the 80 m gap whose far side is 20 m
## lower, and the landing apron. L1 carriers at 30 m/s make it; L2 vans at 25
## and L3 trucks at 21 fall short. The flows wait for an event the runner never
## sets off: the tests spawn trucks themselves.
extends RefCounted

const LIP := 500.0

func define(b: LevelBuilder) -> void:
	b.level("fixture-w2-bridge", "Bridge").world(2, 5).idea("The convoy flies the broken bridge")
	b.look("dry_run").music("w2").random_seed(5)
	b.road().lanes(3).straight(LIP).straight(80, -20.0).straight(300) \
		.kicker("deck_end", LIP, [1, 2, 3], 34.0, 4.0, 12.0).gap("gorge", LIP, LIP + 80.0)
	b.stars(40.0, 50.0, 60.0)
	b.finish(LIP + 110.0).finish_gate(-2.0, 30.0).kill_depth(12.0)
	b.section("start").at(20)
	b.start_vehicle("van", 2, 0.0)
	b.flow("runners").lane(1).kinds(["carrier"]).speed(30.0).front(LIP - 100.0).count(1).on_event()
	b.flow("vans").lane(2).kinds(["van"]).speed(25.0).front(LIP - 110.0).count(1).on_event()
	b.flow("slow").lane(3).kinds(["flatbed", "carrier"]).speed(21.0).gap(6.0).front(LIP - 100.0).count(2).on_event()
	b.event("never").when_player_passes(LIP + 300.0).spawn("runners").spawn("vans").spawn("slow")
