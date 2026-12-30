## Screenshots of every menu screen at the window size Godot was started with
## (tests/ui/shots.sh runs it at 1280x720, 1920x1080 and 2560x1440). The levels
## are the real ones (LevelList); the saved progress is a fixed sample on a
## scratch file (World 1 partly played, some coins). The results screens come
## from the App's own path with sample runs over a live level, so every
## picture shows a realistic state.
##
##   godot --path . --resolution 1920x1080 --script res://tests/ui/shots.gd -- --out=/abs/dir
extends SceneTree

const SETTINGS_FILE := "user://shots-settings.cfg"
const PROGRESS_FILE := "user://shots-progress.json"

var out := ""
var app: App
var count := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if out == "":
		push_error("give --out=<folder>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	for f in [SETTINGS_FILE, PROGRESS_FILE]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	GameSettings.path = SETTINGS_FILE
	var s := GameSettings.shared()
	s.window_mode = "windowed"
	s.save()
	App.progress_path = PROGRESS_FILE
	var levels := LevelList.new().all()
	_seed_progress(levels)
	app = (load("res://src/ui/app.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await settle(6)
	await shot("01-main-menu")
	var third := String(levels[2].id)
	app.show_levels(third)
	await settle(4)
	await shot("02-level-select")
	app.level_select.set_difficulty("brutal")
	app.level_select.cards[1].grab_focus()
	await settle(3)
	await shot("03-level-select-road-rage")
	app.level_select.world_tabs[1].grab_focus()
	await settle(3)
	await shot("04-level-select-locked-world")
	app.level_select.set_difficulty("standard")
	app.show_setup(third, "standard")
	await settle(4)
	await shot("05-run-setup")
	app.run_setup.set_difficulty("easy")
	app.run_setup.loadout.buttons.spring_heels.grab_focus()
	app.run_setup.loadout.press("spring_heels")
	await settle(3)
	await shot("06-run-setup-bought")
	app.run_setup.loadout.buttons.grapple.grab_focus()
	app.run_setup.loadout.press("grapple")
	await settle(3)
	await shot("07-run-setup-locked-item")
	app.run_setup.set_difficulty("standard")
	app.show_main()
	app.open_settings("main")
	var n := 8
	for p: Array in SettingsScreen.PAGES:
		app.settings_screen.show_page(String(p[0]), true)
		await settle(3)
		await shot("%02d-settings-%s" % [n, p[0]])
		n += 1
	app.settings_screen.show_page("controls", false)
	app.settings_screen.bind_buttons["jump|kbm|0"].grab_focus()
	await settle(2)
	app.settings_screen.begin_capture("jump", "kbm", 0)
	await settle(2)
	await shot("%02d-settings-rebinding" % n)
	app.settings_screen.cancel_capture()
	app.close_settings()
	app.start_run(third, "standard")
	await settle(2)
	await shot("19-loading")
	while app.is_loading():
		await process_frame
	await settle(20)
	await shot("20-run-hud")
	app.pause()
	await settle(4)
	await shot("21-pause")
	app.shop._open_from_pause()
	await settle(4)
	await shot("22-loadout-over-run")
	app.shop.close()
	await settle(2)
	app.overlay.open_settings("tuning")
	await settle(4)
	await shot("23-pause-tuning")
	app.settings_screen.closed.emit()
	await settle(2)
	app.resume()
	await settle(2)
	app.death_strip.show_failure(0.62, {"stars": 3, "seconds": 0.42}, true, "R", "Backspace")
	await settle(4)
	await shot("24-failed-attempt")
	app.death_strip.visible = false
	var e: Dictionary = levels[2]
	app._before = {"finished": true, "best_time": 61.9, "best_score": 3100,
		"splits": [{"checkpoint": "cp_a", "t": 20.6}, {"checkpoint": "cp_b", "t": 41.3}]}
	app.show_results({"level": e.id, "time": 58.42, "stars": 2, "score": 3450, "rank": "",
		"coins": ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l"], "coins_in_level": 20,
		"splits": [{"checkpoint": "cp_a", "t": 19.95}, {"checkpoint": "cp_b", "t": 41.62}]},
		{"new_best_time": true, "new_best_score": true, "coins_gained": 175, "badges_gained": [], "world_opened": 0})
	await settle(40)
	await shot("25-results")
	var last: Dictionary = levels[-1]
	app.level_id = last.id
	app._before = {}
	app.show_results({"level": last.id, "time": 45.1, "stars": 3, "score": 8120, "rank": "",
		"coins": [], "coins_in_level": int(last.coins), "splits": [{"checkpoint": "cp_a", "t": 22.4}]},
		{"new_best_time": true, "coins_gained": 350, "badges_gained": ["no_deaths", "dare"], "world_opened": 2})
	await settle(40)
	await shot("26-results-world-opened")
	app.quit_to_levels()
	await settle(4)
	app.start_practice()
	while app.is_loading():
		await process_frame
	await settle(20)
	app._show_practice_results(71.3, INF)
	await settle(40)
	await shot("27-results-practice")
	print("SHOTS %d %s" % [count, out])
	quit(0)

## World 1 partly played on Rush Hour (and once on Sunday Driver), with coins.
func _seed_progress(levels: Array) -> void:
	var p := Progress.open(PROGRESS_FILE)
	var plan := [[0, 3, 20], [1, 2, 14], [2, 2, 9], [3, 1, 4]]
	for row: Array in plan:
		var e: Dictionary = levels[row[0]]
		var st: Dictionary = e.stars
		var t: float = [0.0, float(st.one_star) - 3.0, float(st.par) - 0.6, float(st.fast) - 0.4][row[1]]
		var coins: Array = []
		for i in int(row[2]):
			coins.append("shot-%d" % i)
		p.record_run({"level": e.id, "world": e.world, "index": e.index, "difficulty": "standard", "time": t,
			"score": 1800 + 600 * int(row[1]), "stars": row[1], "rank": "",
			"coins": coins, "badges": {"coins": row[2] == 20, "no_deaths": row[1] == 3, "dare": false},
			"splits": [{"checkpoint": "cp_a", "t": t * 0.35}]})
	p.record_attempt(String(levels[4].id), "standard", true)
	p.record_run({"level": levels[0].id, "world": 1, "index": 1, "difficulty": "easy", "time": 44.0, "score": 2100,
		"stars": 2, "rank": "", "badges": {}, "splits": []})
	p.save()

func settle(frames: int) -> void:
	for i in frames:
		await process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	count += 1
	print("SHOT %s %dx%d" % [path, img.get_width(), img.get_height()])
