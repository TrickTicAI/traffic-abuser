## External harness for export_records.sh. The game scripts come from the
## release pack, not the checkout. Each phase is a fresh process.
extends Node

func _ready() -> void:
	var phase := OS.get_environment("TA_RECORDS_PHASE")
	if not OS.has_feature("template") or phase not in ["buy", "read"]:
		get_tree().quit(1)
		return
	while not get_tree().current_scene is App:
		await get_tree().process_frame
	var app := get_tree().current_scene as App
	var save: Progress = app.data.progress
	var old := save.level("w1-01-clock-in", "standard")
	var id := "w1-02-fast-lane"
	var run := save.level(id, "standard")
	var wallet := save.coins()
	if not save.data.get("bot_save", false) or not old.finished or old.rank != "S" or old.best_score != 12000 or not old.badges.dare:
		printerr("Build 3 record missing")
		get_tree().quit(1)
		return
	if not run.finished or run.rank == "" or run.stars < 1 or run.best_splits.is_empty() or save.ghost(id, "standard").is_empty():
		printerr("Exported run missing")
		get_tree().quit(1)
		return
	if phase == "buy":
		app.show_setup(id, "standard")
		app.run_setup.loadout.press("spring_heels")
	if not save.owned().has("spring_heels") or save.loadout().ability != "spring_heels" or (phase == "buy" and wallet - save.coins() != 900):
		printerr("Purchase or equip failed")
		get_tree().quit(1)
		return
	print("TA_RECORDS " + JSON.stringify([old, run, save.coins_found(id), save.coins(), save.owned(), save.loadout()]))
	get_tree().quit()
