## Validator fixture: breaks rule 4 (fair restart): a low gantry just past the checkpoint sweeps a runner standing on the restart van.
extends RefCounted

const Base := preload("res://tests/level/fixtures/val_base.gd")

func define(b: LevelBuilder) -> void:
	Base.define_level(b, {"id": "fixture-val-restart", "restart_gantry": 12.0})
