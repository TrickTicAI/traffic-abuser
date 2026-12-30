## A LevelList fixture: a script outside any w<world> folder is not a level.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("fx-ignored", "Ignored")
