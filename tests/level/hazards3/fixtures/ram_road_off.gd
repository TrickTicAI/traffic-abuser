## The ram fixture's "off" variant as a file of its own, for the game's level
## loader (a path, no variant): the cluster in lane 1 pushed off the left edge.
extends "res://tests/level/hazards3/fixtures/ram_road.gd"

func _init() -> void:
	variant = "off"
