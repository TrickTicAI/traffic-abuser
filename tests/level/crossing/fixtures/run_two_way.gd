## A test fixture, not a shipped level: a straight three-lane road with a
## two-lane crossing at 460 m (documents' metres). Cross lane 1 brings a
## flatbed and a van from the left, cross lane 2 a van from the right, both
## groups again every 40 s. The runner rides a van in L2 and reaches the
## crossing between the groups. A checkpoint at 300 m restarts at plan time
## 10 s, with the first left group in the junction and the first right one on
## its approach.
extends RefCounted

const PATH := "res://tests/level/crossing/fixtures/run_two_way.gd"

func define(b: LevelBuilder) -> void:
	b.level("fixture-cross-run", "Crossing run").world(1, 1).idea("A two-way crossing to ride past")
	b.road().lanes(3).straight(1400)
	b.stars(60.0, 70.0, 80.0).ranks(100, 200, 300, 400)
	b.finish(1300)
	b.section("start").at(40)
	b.start_vehicle("van", 2, 20)
	b.section("cp").at(300).time(10.0)
	b.start_vehicle("van", 2, 20)
	b.crossing("x1").at(460).lanes(2).warn(2.5).ride_out(18) \
		.traffic("xa").lane(1).from("left").kinds(["flatbed", "van"]).speed(14).gaps([9]).count(2).first(9.0).every(40.0) \
		.traffic("xb").lane(2).from("right").kinds(["van"]).speed(12).gaps([8]).count(1).first(12.0).every(40.0)

static func make() -> LevelDef:
	return LevelBuilder.from_script(PATH)
