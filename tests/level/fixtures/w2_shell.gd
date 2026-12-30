## A test fixture, not a shipped level: 2-5's split box van on its own. The
## broken bridge of w2_bridge.gd (the lip at 500 m, an 80 m gap 20 m down);
## three L2 vans at 25 m/s go over it, and the third carries the shell that
## splits open at the top of its flight (hazard `split_shell`).
extends RefCounted

const LIP := 500.0

func define(b: LevelBuilder) -> void:
	b.level("fixture-w2-shell", "Shell").world(2, 5).idea("A box van opens like a flower over the gorge")
	b.look("dry_run").music("w2").random_seed(5)
	b.road().lanes(3).straight(LIP).straight(80, -20.0).straight(300) \
		.kicker("deck_end", LIP, [1, 2, 3], 34.0, 4.0, 12.0).gap("gorge", LIP, LIP + 80.0)
	b.stars(40.0, 50.0, 60.0)
	b.finish(LIP + 110.0).finish_gate(-2.0, 30.0).kill_depth(12.0)
	b.section("start").at(20)
	b.start_vehicle("van", 1, 0.0)
	b.flow("vans").lane(2).kinds(["van"]).speed(25.0).gap(4.0).front(LIP - 200.0).count(3)
	b.hazard("shell", "split_shell").at(LIP).lanes([2]).param("flow", "vans").param("index", 2)
