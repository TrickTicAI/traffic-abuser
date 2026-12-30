extends "res://tests/level/w2/level_proof.gd"

func _initialize() -> void:
	await process_frame
	await prove("res://levels/w2/05_bridge_out.gd", "jump")
	done()
