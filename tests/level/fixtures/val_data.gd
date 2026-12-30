## Validator fixture: breaks rule 0 (sound data): a hazard type that does not exist.
extends RefCounted

const Base := preload("res://tests/level/fixtures/val_base.gd")

func define(b: LevelBuilder) -> void:
	Base.define_level(b, {"id": "fixture-val-data", "bad_type": "laser_gat"})
