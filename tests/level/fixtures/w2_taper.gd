## A test fixture, not a shipped level: lane 3 of three ends at a taper from
## 200 to 240 m and its vans merge into slots lane 2 leaves for them.
## `no_slots` (set before define) leaves lane 2 closed up and endless: the
## mergers wait.
extends RefCounted

var no_slots := false

func define(b: LevelBuilder) -> void:
	b.level("fixture-w2-taper", "Taper").world(2, 4).idea("Three lanes to two: lane 3 merges into slots")
	b.look("night_port").random_seed(3)
	b.road().lanes(3).straight(700)
	b.stars(40.0, 50.0, 70.0).ranks(2000, 4000, 7000, 10000)
	b.finish(600)
	b.section("start").at(40)
	b.flow("l3").lane(3).kinds(["van"]).speed(20.0).gap(26.0).front(47).count(3).merge("t3")
	b.start_on("l3", 0)
	var l2 := b.flow("l2").lane(2).kinds(["van", "flatbed"]).speed(20.0).gap(6.0).front(150).count(14)
	if not no_slots:
		l2.leave_slots(0, 16.0, 260).every(2, 1)
	else:
		l2.continuous()          # closed up with no end: no gap, not even behind the last one
	b.flow("l1").lane(1).kinds(["van"]).speed(18.0).gap(10.0).front(160).count(8)
	b.taper("t3", 3, 200, 240, 2)
	b.line("safe", "safe").step(40, 3, "ride the merging van").step(240, 2, "it is in lane 2")
