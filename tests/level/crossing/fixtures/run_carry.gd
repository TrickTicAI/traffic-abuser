## A test fixture, not a shipped level: a straight three-lane road with a
## two-lane crossing at 300 m (documents' metres), close enough to the start
## that its traffic is on the cross road from the first tick. One flatbed comes
## from the left in cross lane 1 and one van from the right in cross lane 2,
## both reaching the main road 6 s in: the runner is put on one of them and
## carried across. The main road's start van is 260 m back then.
extends RefCounted

const PATH := "res://tests/level/crossing/fixtures/run_carry.gd"

func define(b: LevelBuilder) -> void:
	b.level("fixture-cross-carry", "Crossing carry").world(1, 1).idea("Ride a cross truck off the map")
	b.road().lanes(3).straight(1000)
	b.stars(40.0, 50.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(900)
	b.section("start").at(40)
	b.start_vehicle("van", 2, 20)
	b.crossing("x1").at(300).lanes(2).warn(2.0).ride_out(18) \
		.traffic("xa").lane(1).from("left").kinds(["flatbed"]).speed(12).gaps([9]).count(1).first(6.0) \
		.traffic("xb").lane(2).from("right").kinds(["van"]).speed(12).gaps([9]).count(1).first(6.0)

static func make() -> LevelDef:
	return LevelBuilder.from_script(PATH)
