## A clean start at 1-8's last checkpoint has no accumulated flow.
## Play the actual shipping formation all the way to the far bank.
extends "res://tests/level/bot_check.gd"

const LEVEL := "res://levels/w1/08_last_exit.gd"

func _initialize() -> void:
	var run := await play(LEVEL, "standard", 1, LevelBot.FAST, "quay", true, 0)
	not_stalled(run, "Last Exit from the quay")
	ok(bool(run.finished) and int(run.deaths) == 0,
		"cross the lift in one attempt from the quay: %s" % JSON.stringify(_brief(run)))
	done()
