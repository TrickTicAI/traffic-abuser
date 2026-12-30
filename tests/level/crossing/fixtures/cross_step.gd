## A test fixture, not a shipped level: a crossing whose cross trucks are the
## only way over it. The main road's traffic is held by a traffic stop short
## of the crossing; past it a parked van waits, released by an event. From
## the held start van the parked one is out of reach; a cross van coming
## across in lane 2 is the stepping stone.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fixture-cross-step", "Cross step").world(1, 1).idea("A cross truck is the stepping stone over a crossing")
	b.look("night_port").music("w1").random_seed(3)
	b.road().lanes(2).straight(900)
	b.stars(40.0, 55.0, 75.0)
	b.finish(800).kill_depth(4.0)

	b.section("start").at(300)
	b.start_vehicle("van", 1, 14.0)
	b.hazard("hold", "traffic_stop").at(395).lanes([1, 2])
	b.flow("beyond").lane(1).kinds(["van"]).speed(14).gap(6).front(415).count(1).parked()
	b.event("e_go").at_time(16.0).release("beyond")

	b.section("on").at(600).time(26.0)
	b.start_on("beyond", 0)

	b.crossing("x1").at(400).lanes(2).warn(2.0).ride_out(18) \
		.traffic("x1_a").lane(2).from("left").kinds(["van"]).speed(6).gaps([6]).count(2).first(10.0).every(9.0)
