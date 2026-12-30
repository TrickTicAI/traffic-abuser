## The bot plays the real levels on the shipped preset, slot 3 of 8 (see bot_check.gd).
extends "res://tests/level/bot_check.gd"

func _initialize() -> void:
	await check_slot(3)
