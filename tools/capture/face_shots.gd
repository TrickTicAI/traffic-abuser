## Screenshots of the game's face as the game draws it: the first-run screen,
## the main menu (on a fresh save and with progress, the focus on Continue and
## on Levels) and the run setup it opens, the level select, the settings, the pause menu and the loading sign the boot scene shows while the menus load,
## at the window's size. Run it under a display (tools/capture/face.sh does,
## under Xvfb, at each size):
##
##   godot --path . --resolution 1920x1080 --script res://tools/capture/face_shots.gd -- --out=/tmp/face
##
## Writes <out>/<name>_<W>x<H>.png and prints a FACE_SHOT line for each. Uses
## scratch save files (UiLab's), never the player's.
extends SceneTree

var out := ""
var lab := UiLab.new()

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else ""
	out = String(args.get("out", "/tmp/face-shots"))
	DirAccess.make_dir_recursive_absolute(out)
	lab.tree = self
	await process_frame
	await boot_sign()
	UiLab.fresh_files()
	await first_run()
	UiLab.fresh_files()
	await main_menu("menu_fresh")
	# Progress: 1-1 and 1-2 finished, so Continue names 1-3.
	var p := Progress.open(UiLab.PROGRESS_FILE)
	for i in 2:
		var id: String = ["w1-01-clock-in", "w1-02-fast-lane"][i]
		p.record_run({"level": id, "difficulty": "standard", "time": 50.0, "world": 1, "index": i + 1, "stars": 2})
	p.save()
	await main_menu("menu")
	await pause_menu()
	quit(0)

func shot(name: String) -> void:
	await lab.frames(4)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "%s/%s_%dx%d.png" % [out, name, image.get_width(), image.get_height()]
	image.save_png(path)
	print("FACE_SHOT ", path)

func boot_sign() -> void:
	var sign_screen := LoadingScreen.new()
	root.add_child(sign_screen)
	sign_screen.open_game("LOADING")
	await shot("boot_sign")
	sign_screen.queue_free()
	await lab.frames(2)

func main_menu(name: String) -> void:
	App.first_run_mode = "skip"
	GameSettings.path = UiLab.SETTINGS_FILE
	App.progress_path = UiLab.PROGRESS_FILE
	lab.app = (load("res://src/ui/app.tscn") as PackedScene).instantiate()
	root.add_child(lab.app)
	await lab.until(func() -> bool: return lab.app.screen == "main", 600)
	await shot(name)
	await lab.key(KEY_DOWN)
	await shot(name + "_levels_focus")
	await lab.key(KEY_UP)
	await lab.key(KEY_ENTER)
	if await lab.until(func() -> bool: return lab.app.screen == "setup", 120):
		await shot(name + "_setup")
	lab.app.show_levels()
	if await lab.until(func() -> bool: return lab.app.screen == "levels", 120):
		await shot(name + "_levels")
	lab.app.open_settings("main")
	if await lab.until(func() -> bool: return lab.app.screen == "settings", 120):
		await shot(name + "_settings")
	await lab.stop()

func first_run() -> void:
	App.first_run_mode = "show"
	GameSettings.path = UiLab.SETTINGS_FILE
	App.progress_path = UiLab.PROGRESS_FILE
	lab.app = (load("res://src/ui/app.tscn") as PackedScene).instantiate()
	root.add_child(lab.app)
	if await lab.until(func() -> bool: return lab.app.screen == "first_run", 600):
		await shot("first_run")
	await lab.stop()

func pause_menu() -> void:
	var back := Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	Ui.backdrop(back, 0.6)
	var pause := PauseScreen.new()
	back.add_child(pause)
	pause.open("1-3  SPILL", "Rush Hour", 37.4, 52.1)
	Ui.focus_later(pause.buttons.resume)
	await shot("pause")
	back.queue_free()
