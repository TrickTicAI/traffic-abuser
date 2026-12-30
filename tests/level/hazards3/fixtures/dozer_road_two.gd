## The dozer fixture's "two" variant as a file of its own, for the game's
## level loader (a path, no variant): two bulldozers in lanes 1 and 2.
extends "res://tests/level/hazards3/fixtures/dozer_road.gd"

func _init() -> void:
	variant = "two"
