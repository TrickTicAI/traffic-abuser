## Save compatibility, bonus slots and selection. No gameplay evidence
## comes from these synthetic records. See extreme.py for actual runs.
extends "res://tests/level/check.gd"

func _initialize() -> void:
	await process_frame
	var path := "user://extreme-%d.json" % OS.get_process_id()
	var data := UiData.open(path)
	var save := data.progress
	var first := data.world_levels(1)
	for world in range(1, Progress.WORLDS + 1):
		var entries := data.world_levels(world)
		if entries.is_empty():
			continue
		var bonuses := entries.filter(func(e: Dictionary) -> bool: return e.index == LevelCatalog.AFTER_HOURS)
		ok(bonuses.size() == 1 and not data.level_open(bonuses[0]), "one locked remix in world %d" % world)
	var select := LevelSelect.new()
	root.add_child(select)
	select.refresh(data)
	select.set_difficulty("extreme")
	ok(select.diff_buttons.extreme.disabled and select.difficulty != "extreme", "no unearned selection")
	var setup := RunSetup.new()
	root.add_child(setup)
	setup.open(data, first[0].id, "extreme")
	ok(setup.diff_buttons.extreme.disabled and setup.difficulty != "extreme", "no unearned start")
	for entry: Dictionary in first.slice(0, 8):
		var record := {"level": entry.id, "index": entry.index, "world": 1, "time": 50, "difficulty": "standard"}
		save.record_run(record)
		ok(not save.extreme_open(), "mixed clears never count")
		record.difficulty = "brutal"
		var result := save.record_run(record)
		ok(bool(result.get("extreme_opened", false)) == (entry.index == 8), "first unlock on eighth distinct clear")
		ok(not save.record_run(record).has("after_hours"), "no duplicate unlock")
	data = UiData.open(path)
	save = data.progress
	var bonus: Dictionary = first[8]
	ok(data.difficulty_open("extreme") and data.level_open(bonus) and not data.level_open(data.world_levels(2)[8]),
		"saved unlock applies globally to Extreme and locally to After Hours")
	select.refresh(data, bonus.id, "brutal")
	select.cycle_difficulty()
	setup.open(data, bonus.id, "extreme")
	ok(select.difficulty == "extreme" and not select.play_button.disabled and setup.difficulty == "extreme",
		"both menus play the earned remix on Extreme")
	save.record_run({"level": first[0].id, "world": 1, "index": 1, "time": 47, "difficulty": "extreme"})
	save.record_run({"level": bonus.id, "world": 1, "index": 9, "time": 45, "difficulty": "extreme"})
	save = Progress.open(path)
	var extreme := save.level(first[0].id, "extreme")
	ok(extreme.badges.extreme and not extreme.badges.brutal and extreme.best_time == 47 and
		save.level(first[0].id, "brutal").best_time == 50, "distinct badge and times")
	ok(save.levels_finished(1) == 8, "bonus finish never counts towards a campaign world")
	for entry: Dictionary in data.levels:
		var def := LevelBuilder.from_script(entry.path)
		var plan := LevelPlan.make(def, "extreme")
		ok(plan.checkpoints == [0] and not plan.rules.free_save and plan.rules.lives == 1, entry.id + " has one life")
		ok(LevelHold.hold_time(plan) / plan.pace < LevelCatalog.HOLD_TIME.brutal, entry.id + " shorter real hold")
		var beam := plan.hazards.filter(func(h: Dictionary) -> bool: return h.get("extreme_only", false))
		ok(beam.size() == 1 and is_equal_approx(beam[0].warn / plan.pace, LevelCatalog.WARN_FORCED_MOVE),
			entry.id + " gives one real second to react")
		ok(plan.hazards.size() == LevelPlan.make(def, "standard").hazards.size() + 1,
			entry.id + " has an additional hazard")
	select.queue_free()
	setup.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	done()
