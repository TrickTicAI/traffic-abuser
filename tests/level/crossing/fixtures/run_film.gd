## A fixture for looking at a crossing, not a shipped level: a straight
## three-lane road, the runner on a van in L2 at traffic speed, and a two-lane
## crossing 420 m on (documents' metres) that the runner reaches about 19 s
## in. Three vehicles come from the left at 9 s, an 18 m carrier first, at
## 20 m/s (the fastest the dressing's clear space is measured for), two vans
## from the right at 13.5 s; both groups are clear before the runner arrives.
## tests/level/crossing/film.sh films it; level/crossing/test_dressed plays it
## in the real game with each world's look (run_film_dry.gd is World 2's).
## No look is named: the game's default (World 1, night_port).
extends RefCounted

const PATH := "res://tests/level/crossing/fixtures/run_film.gd"

func define(b: LevelBuilder) -> void:
	b.level("fixture-cross-film", "Crossing film").world(1, 1).idea("Cross traffic ahead, the signal working")
	b.road().lanes(3).straight(900)
	b.stars(40.0, 50.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(800)
	b.section("start").at(40)
	b.start_vehicle("van", 2, 20)
	b.crossing("x1").at(420).lanes(2).warn(2.5).ride_out(18) \
		.traffic("xa").lane(1).from("left").kinds(["carrier", "van", "flatbed"]).speed(16).gaps([9]).count(3).first(9.0) \
		.traffic("xb").lane(2).from("right").kinds(["van", "van"]).speed(15).gaps([10]).count(2).first(13.5)

static func make() -> LevelDef:
	return LevelBuilder.from_script(PATH)
