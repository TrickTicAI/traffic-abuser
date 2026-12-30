## The barrels fixture's "boom" variant as a file of its own, for the game's
## level loader (a path, no variant): one explosive drum in lane 1 of four.
extends "res://tests/level/hazards3/fixtures/barrels_road.gd"

func _init() -> void:
	variant = "boom"
