## Rules fixture: a build3 level that is a three-lane convoy ride on one straight road (fails R1, R4, R6).
extends RefCounted

const Base := preload("res://tests/level/fixtures/rules_base.gd")

func define(b: LevelBuilder) -> void:
	Base.define_level(b, {"id": "fixture-rules-convoy", "build3": true, "traffic": "convoy"})
