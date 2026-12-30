## A test fixture, not a shipped level: two kickers across all three lanes.
## Gap A (at 150) is small and level: every truck makes it. Gap B (at 400) is
## 50 m with its far side 4 m lower, off a long steep kicker (lip 3.5 m): a fast
## van makes it, slower vans, flatbeds and carriers fall short. The flows
## wait for an event the runner never sets off: the test spawns trucks itself.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-w2-flight", "Flight").world(2, 1).idea("Trucks fly road gaps off kickers")
	b.look("dry_run").music("w2").random_seed(3)
	b.road().lanes(3).straight(400).straight(50, -4.0).straight(400) \
		.kicker("ka", 150, [1, 2, 3], 20.0, 1.2).gap("ga", 150, 160) \
		.kicker("kb", 400, [1, 2, 3], 30.0, 3.5).gap("gb", 400, 450)
	b.stars(30.0, 40.0, 60.0)
	b.finish(800).kill_depth(30.0)
	b.section("start").at(20)
	b.start_vehicle("van", 2, 0.0)
	b.flow("fast").lane(1).kinds(["van"]).speed(27.0).front(300).count(1).on_event()
	b.flow("slow").lane(2).kinds(["van"]).speed(20.0).front(300).count(1).on_event()
	b.flow("long").lane(3).kinds(["flatbed", "carrier"]).speed(17.0).gap(8.0).front(300).count(2).on_event()
	b.event("never").when_player_passes(790).spawn("fast").spawn("slow").spawn("long")
