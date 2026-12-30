## Validator fixture: breaks rule 3 (actionable warning): a low gantry seen from only 5 m.
extends RefCounted

const Base := preload("res://tests/level/fixtures/val_base.gd")

func define(b: LevelBuilder) -> void:
	Base.define_level(b, {"id": "fixture-val-warning", "gantry_sight": 5.0})
