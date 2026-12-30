## The roof drum fixture's "ride" variant as a file of its own, for the
## game's level loader (a path, no variant): the runner starts on the tanker
## that carries the drum, and the drum is fired at once.
extends "res://tests/level/hazards3/fixtures/roof_drum.gd"

func _init() -> void:
	variant = "ride"
