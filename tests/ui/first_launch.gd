## the first-run screen (FirstRunScreen, in App): the
## first start of the game shows it before the main menu; the look speed
## (mouse and stick), the quality and the difficulty are set on it with the
## keyboard, the gamepad and the mouse, each change saved at once; CONTINUE
## goes to the main menu, whose level select and run setup start on the chosen
## difficulty; it never shows again; a player whose settings file is older
## than the screen never sees it; a run started from the command line (and a
## test on scratch files) skips it. The real App on scratch files, real input
## events, frame counts only.
extends SceneTree

var check := Check.new("ui/first_launch")
var lab := UiLab.new()

func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	App.first_run_file = UiLab.SETTINGS_FILE      # the rule itself, on the scratch file, without a window
	App.first_run_headless = true
	var app := await lab.start(self)
	check.ok("the first start shows the first-run screen, not the main menu", app.screen == "first_run" and app.first_run.visible and not app.main_menu.visible, app.screen)
	check.ok("its text: %s / %s" % [FirstRunScreen.TITLE, FirstRunScreen.SUBTITLE], FirstRunScreen.TITLE != "" and app.first_run.continue_button.text == "CONTINUE")
	await lab.until(func() -> bool: return lab.focused() == app.first_run.sliders.mouse_sensitivity, 30)
	check.ok("the focus starts on the mouse's look speed", lab.focused() == app.first_run.sliders.mouse_sensitivity)
	# Keyboard: right on the slider.
	await lab.key(KEY_RIGHT)
	await lab.key(KEY_RIGHT)
	check.close("keyboard: right twice on the mouse slider, 1.00 -> 1.10, saved", app.settings.mouse_sensitivity, 1.10, 0.001)
	# Gamepad: down to the stick slider, left once.
	await lab.pad(JOY_BUTTON_DPAD_DOWN)
	check.ok("gamepad: D-pad down goes to the stick's look speed", lab.focused() == app.first_run.sliders.stick_sensitivity)
	await lab.pad(JOY_BUTTON_DPAD_LEFT)
	check.close("gamepad: D-pad left on the stick slider, 1.00 -> 0.95", app.settings.stick_sensitivity, 0.95, 0.001)
	# Gamepad: down to the quality row, to HIGH, A.
	await lab.pad(JOY_BUTTON_DPAD_DOWN)
	var q := lab.focused()
	check.ok("gamepad: down again reaches the quality row", q in app.first_run.quality_buttons.values(), str(q))
	for i in 3:
		if lab.focused() == app.first_run.quality_buttons.high:
			break
		await lab.pad(JOY_BUTTON_DPAD_RIGHT)
	await lab.pad(JOY_BUTTON_A)
	check.ok("gamepad: A on HIGH sets the quality to high", app.settings.look_quality == "high", app.settings.look_quality)
	# Mouse: click the easy difficulty.
	await lab.click(app.first_run.difficulty_buttons.easy)
	check.ok("mouse: a click on %s sets the difficulty to easy" % app.first_run.difficulty_buttons.easy.text, app.settings.difficulty == "easy")
	check.ok("the difficulty's line says what it changes: %s" % app.first_run._difficulty_line.text, app.first_run._difficulty_line.text == UiData.DIFFICULTY_LINES.easy)
	check.ok("nothing is answered yet", not app.settings.first_run_done)
	# Esc takes the focus to CONTINUE; Enter presses it.
	await lab.key(KEY_ESCAPE)
	check.ok("Esc takes the focus to CONTINUE", lab.focused() == app.first_run.continue_button)
	await lab.key(KEY_ENTER)
	await lab.frames(2)
	check.ok("CONTINUE opens the main menu", app.screen == "main" and app.main_menu.visible and not app.first_run.visible, app.screen)
	check.ok("and the screen is answered for good", app.settings.first_run_done)
	var saved := GameSettings.new()
	saved.load_from(UiLab.SETTINGS_FILE)
	check.ok("everything chosen is saved: mouse %.2f, stick %.2f, quality %s, difficulty %s, answered %s" % [saved.mouse_sensitivity, saved.stick_sensitivity, saved.look_quality, saved.difficulty, saved.first_run_done],
		is_equal_approx(saved.mouse_sensitivity, 1.1) and is_equal_approx(saved.stick_sensitivity, 0.95) and saved.look_quality == "high" and saved.difficulty == "easy" and saved.first_run_done)
	# The menus start on the chosen difficulty.
	app.main_menu.buttons.levels.pressed.emit()
	await lab.frames(2)
	check.ok("the level select starts on the chosen difficulty (easy)", app.screen == "levels" and app.level_select.difficulty == "easy", app.level_select.difficulty)
	await lab.key(KEY_ESCAPE)
	await lab.frames(2)
	app.main_menu.buttons.continue.pressed.emit()
	await lab.frames(2)
	check.ok("Continue's run setup starts on it too", app.screen == "setup" and app.run_setup.difficulty == "easy", app.run_setup.difficulty)
	await lab.stop()
	# Never again.
	app = await lab.start(self)
	check.ok("the next start goes straight to the main menu", app.screen == "main" and not app.first_run.visible, app.screen)
	await lab.stop()
	# A settings file from before the screen existed: that player has set up already.
	UiLab.fresh_files()
	var old := ConfigFile.new()
	old.set_value("look", "mouse_sensitivity", 1.4)
	old.save(UiLab.SETTINGS_FILE)
	app = await lab.start(self)
	check.ok("a settings file older than the screen: no first-run screen, and it is marked answered", app.screen == "main" and app.settings.first_run_done and is_equal_approx(app.settings.mouse_sensitivity, 1.4), app.screen)
	await lab.stop()
	# The rule's own guards: a test or run on another settings file, and the overrides.
	UiLab.fresh_files()
	App.first_run_file = GameSettings.PATH
	app = await lab.start(self)
	check.ok("on a settings file that is not the player's own (tests, scratch files) it does not show", app.screen == "main")
	await lab.stop()
	App.first_run_mode = "show"
	app = await lab.start(self)
	check.ok("first_run_mode show forces it", app.screen == "first_run")
	await lab.stop()
	App.first_run_mode = ""
	App.first_run_headless = false
	check.ok("--first-run-demo is not a run of its own (App.has_run_flags) unless asked", not FirstRunDemo.asked())
	UiLab.fresh_files()
	check.finish(self)
