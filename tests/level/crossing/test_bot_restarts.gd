## the level bot on the crossing-and-bend fixture
## (fixtures/cross_and_bend.gd), in the real dressed game at the shipped
## movement preset: Standard restarted at each checkpoint (cp, before the
## crossing; cp2, on the slider past it), and Easy and Brutal from the start,
## seed 1 each. Each run is judged as in test_bot.gd (bot_runs.gd); the run
## from cp2 starts past the crossing and has no cross van to ride.
extends "res://tests/level/crossing/bot_runs.gd"

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT and Tuning.active().preset != "first", "played at the shipped preset (%s)" % Tuning.active().preset)
	judge(await play("standard", 1, "cp"), "standard seed 1 from the checkpoint cp")
	judge(await play("standard", 1, "cp2"), "standard seed 1 from the checkpoint cp2", false)
	judge(await play("easy", 1), "easy seed 1")
	judge(await play("brutal", 1), "brutal seed 1")
	done()
