## Validator fixture: breaks rule 2 (reachable): nothing but the start van, which never reaches the finish before the plan ends.
extends RefCounted

const Base := preload("res://tests/level/fixtures/val_base.gd")

func define(b: LevelBuilder) -> void:
	Base.define_level(b, {"id": "fixture-val-reach", "traffic": false, "checkpoint": false, "stars": [10.0, 15.0, 20.0]})
