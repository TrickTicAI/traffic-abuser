## Optional calibration runs on the shipped preset. The standard suite's
## bot slots cover fast and coin-seeking runs separately.
extends "res://tests/level/bot_check.gd"

func _initialize() -> void:
	await process_frame
	for e in LevelList.new().all():
		if e.world != 1:
			continue
		var r := await play(e.path, "standard", 1, LevelBot.FAST, "", true, 5, true)
		ok(r.finished and r.loadout == ["air_dash", "slow_motion"], "Starter loadout finishes " + e.name)
		if e.index <= 3:
			var safe := await play(e.path, "standard", 1, LevelBot.SAFE, "", true, 5, true)
			ok(safe.finished, "Safe profile finishes " + e.name)
	done()
