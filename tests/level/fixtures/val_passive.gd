## Validator fixture: breaks rule 1 (no passive win): par is looser than riding the quick lane.
extends RefCounted

const Base := preload("res://tests/level/fixtures/val_base.gd")

func define(b: LevelBuilder) -> void:
	Base.define_level(b, {"id": "fixture-val-passive", "stars": [28.0, 40.0, 55.0]})
