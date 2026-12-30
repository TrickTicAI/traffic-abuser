## A test fixture, not a shipped level: two ramps in lane 2, one ending at an
## 8 m gap and one at a 30 m gap, and flows that should fly them (fast) and
## one that should not (slow). The
## flows wait for an event the runner never sets off (it is past the
## finish): the test spawns their vehicles at their speeds and lets the
## physics fly them.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-ramp", "Ramp").world(1, 1).idea("Vans and carriers jump a gap")
	b.look("night_port").music("w1").random_seed(5)
	b.road().lanes(3).straight(700).ramp("r1", 300, 2, 8.0, 1.4).gap("gap1", 300, 308).ramp("r2", 500, 2, 8.0, 1.4).gap("gap2", 500, 530)
	b.stars(30.0, 40.0, 60.0)
	b.finish(650).kill_depth(4.0)

	b.section("start").at(40)
	b.start_vehicle("van", 1, 16.0)
	b.flow("fast_vans").lane(2).kinds(["van"]).speed(28.0).front(100).count(1).on_event().take_ramp("r1")
	b.flow("fast_carriers").lane(2).kinds(["carrier"]).speed(32.0).front(100).count(1).on_event().take_ramp("r1")
	b.flow("slow_vans").lane(2).kinds(["van"]).speed(16.0).front(100).count(1).on_event().take_ramp("r2")
	b.event("never").when_player_passes(690).spawn("fast_vans").spawn("fast_carriers").spawn("slow_vans")
