## Validator fixture: breaks the traffic rule: a flow of the second section is written where the first section's flow already is.
extends RefCounted

const Base := preload("res://tests/level/fixtures/val_base.gd")

func define(b: LevelBuilder) -> void:
	Base.define_level(b, {"id": "fixture-val-traffic", "overlap": true})
