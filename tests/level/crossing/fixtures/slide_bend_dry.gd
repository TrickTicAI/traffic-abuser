## The slide fixture (slide_bend.gd) in World 2's look: dawn in the canyon
## (dry_run, canyon_floor: a road at grade between walls). Played by
## level/crossing/test_dressed.
extends RefCounted

const PATH := "res://tests/level/crossing/fixtures/slide_bend_dry.gd"
const BEND := preload("res://tests/level/crossing/fixtures/slide_bend.gd")

func define(b: LevelBuilder) -> void:
	BEND.new().define(b)
	b.level("fixture-slide-bend-dry", "Slide bend, dawn").world(2, 1)
	b.look("dry_run")
