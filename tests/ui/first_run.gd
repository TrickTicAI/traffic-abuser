## The First Run build (main.tscn on its own, no App): RunOverlay.install gives
## it the pause menu and the settings screen. Esc pauses with the clock and the
## world stopped and the mouse given back, Settings opens over it, a field-of-
## view change applies and is saved at once, Esc goes back to the pause menu,
## and Esc resumes. The pause menu's FEEL row changes the preset by keys, pad
## and mouse; its Tuning button opens the page of sliders, where a change
## applies to the run at once, reads Custom, is saved, and can be copied as one
## line. Bots and runs App hosts get no overlay.
extends SceneTree

var check := Check.new("ui/first_run")
var lab := UiLab.new()
var game: Game
var overlay: RunOverlay

func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	root.size = Vector2i(1280, 720)
	GameSettings.path = UiLab.SETTINGS_FILE
	lab.tree = self
	game = (load("res://main.tscn") as PackedScene).instantiate() as Game
	root.add_child(game)
	await lab.frames(2)
	overlay = RunOverlay.install(game)
	await lab.frames(2)
	check.ok("install gives the First Run an overlay", overlay != null and overlay.is_inside_tree())
	check.ok("installing twice keeps one overlay", RunOverlay.install(game) == overlay)
	check.ok("its last button reads Quit game", overlay.pause_screen.buttons.menu.text == "QUIT GAME")
	await start_run()
	await pause_and_settings()
	await feel_preset()
	await tuning_page()
	await refusals()
	game.queue_free()
	GameSettings.drop_shared()
	await lab.frames(2)
	check.finish(self)

func start_run() -> void:
	await lab.key_down(KEY_W)
	await lab.physics(4)
	await lab.key_up(KEY_W)
	await lab.physics(20)
	check.ok("W starts the clock", game.state == Game.State.RUNNING and game.run_time > 0.0, "%.3f" % game.run_time)

func pause_and_settings() -> void:
	await lab.key(KEY_ESCAPE)
	check.ok("Esc opens the pause menu", overlay.pause_screen.is_visible_in_tree() and game.paused)
	check.ok("the mouse is given back", not Ui.mouse_captured)
	check.ok("Resume has the focus", lab.focused() == overlay.pause_screen.buttons.resume)
	var t := game.run_time
	var p := game.player.global_position
	await lab.physics(60)
	check.ok("the clock stops while paused", game.run_time == t)
	check.close("the player stays still (m)", game.player.global_position.distance_to(p), 0.0, 0.001)
	for i in 3:
		await lab.key(KEY_DOWN)
	check.ok("Down x3 focuses Settings", lab.focused() == overlay.pause_screen.buttons.settings)
	await lab.key(KEY_ENTER)
	var ss := overlay.settings_screen
	check.ok("Enter opens the settings screen over the run", ss.is_visible_in_tree() and not overlay.pause_screen.visible and game.paused)
	var bad := lab.outside_screen(ss)
	check.ok("the settings screen fits 1280x720", bad.is_empty(), str(bad))
	await lab.key(KEY_E)
	check.ok("E goes to the Camera page with field of view focused", ss.page == "camera" and lab.focused() == ss.controls.fov)
	var fov := ss.settings.fov
	await lab.key(KEY_RIGHT)
	check.ok("Right raises the field of view", ss.settings.fov > fov, "%.1f -> %.1f" % [fov, ss.settings.fov])
	var cfg := ConfigFile.new()
	cfg.load(UiLab.SETTINGS_FILE)
	check.close("the change is saved at once", float(cfg.get_value("camera", "fov", 0.0)), ss.settings.fov, 0.01)
	check.ok("the clock is still stopped", game.run_time == t)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc goes back to the pause menu", overlay.pause_screen.is_visible_in_tree() and not ss.visible and game.paused)
	check.ok("focus is back on Settings", lab.focused() == overlay.pause_screen.buttons.settings)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc resumes", not overlay.pause_screen.visible and not game.paused)
	check.ok("the mouse is captured again", Ui.mouse_captured)
	await lab.physics(20)
	check.ok("the clock runs again", game.run_time > t)

## The pause menu's FEEL row: the preset, changed by keys, gamepad and mouse.
func feel_preset() -> void:
	var tuning := Tuning.shared()
	var ps := overlay.pause_screen
	check.ok("a person's run uses their own tuning, the default preset to begin with", game.player.tuning == tuning and tuning.label() == Tuning.DEFAULT and tuning.label() == "faster", tuning.label())
	check.ok("the HUD names the preset", game.hud.preset_text == "Faster", game.hud.preset_text)
	await lab.key(KEY_ESCAPE)
	for i in 4:
		await lab.key(KEY_DOWN)
	var b: Button = ps.buttons.preset
	check.ok("Down x4 focuses the FEEL row, which names the preset", lab.focused() == b and "FASTER" in b.text and not "FASTEST" in b.text, b.text)
	var van_speed: float = game.start_vehicle.cruise_speed
	await lab.key(KEY_RIGHT)
	check.ok("keyboard: Right makes it Fastest", tuning.label() == "fastest" and "FASTEST" in b.text, b.text)
	check.close("...and the runner has the new run speed at once (m/s)", game.player.tuning.top_speed(0), 15.0, 0.001)
	check.close("...and the traffic its new speed (x1.5 from x1.25)", game.start_vehicle.cruise_speed / van_speed, 1.5 / 1.25, 0.001)
	await lab.key(KEY_LEFT)
	await lab.key(KEY_LEFT)
	check.ok("keyboard: Left twice makes it First build", tuning.label() == "first" and "FIRST BUILD" in b.text, b.text)
	await lab.pad(JOY_BUTTON_DPAD_RIGHT)
	check.ok("gamepad: D-pad right makes it Faster", tuning.label() == "faster", tuning.label())
	await lab.pad(JOY_BUTTON_A)
	check.ok("gamepad: A steps it on to Fastest", tuning.label() == "fastest", tuning.label())
	await lab.click(b)
	check.ok("mouse: a click selects Loose on the FEEL row", tuning.label() == "loose" and "LOOSE" in b.text and game.player.tuning == tuning, b.text)
	await lab.click(b)
	check.ok("mouse: a click steps it round to First build", tuning.label() == "first", tuning.label())
	await lab.click(b)
	check.ok("mouse: and again to Faster", tuning.label() == "faster" and lab.focused() == b, tuning.label())
	var cfg := ConfigFile.new()
	cfg.load(Tuning.path)
	check.ok("the preset is saved at once", String(cfg.get_value("tuning", "preset", "")) == "faster" and is_equal_approx(float(cfg.get_value("tuning", "run_speed", 0.0)), 12.5))
	var bad := lab.outside_screen(ps)
	check.ok("the pause menu with its two new rows fits 1280x720", bad.is_empty(), str(bad))
	check.ok("...and no label is cut off", lab.clipped_labels(ps).is_empty(), str(lab.clipped_labels(ps)))

## The Tuning page: sliders that change the run under it.
func tuning_page() -> void:
	var tuning := Tuning.shared()
	var ps := overlay.pause_screen
	var ss := overlay.settings_screen
	await lab.key(KEY_DOWN)
	check.ok("Down focuses Tuning", lab.focused() == ps.buttons.tuning)
	await lab.key(KEY_ENTER)
	check.ok("Enter opens the settings screen on its Tuning page, the preset row focused", ss.is_visible_in_tree() and ss.page == "tuning" and lab.focused() == ss.controls[SettingsScreen.PRESET] and game.paused, "%s %s" % [ss.page, lab.focused()])
	var bad := lab.outside_screen(ss)
	check.ok("the Tuning page fits 1280x720", bad.is_empty(), str(bad))
	var keys := []
	for spec: Array in Tuning.SLIDERS:
		keys.append(String(spec[0]))
	var all := true
	for want: String in ["run_speed", "flow_speed", "jump_speed", "gravity_up", "gravity_down", "air_control", "traffic_scale", "coyote_time", "fov", "speed_effects"]:
		all = all and ss.controls.get(SettingsScreen.TUNING + want) is HSlider
	check.ok("a slider each for run speed, Flow speed, jump speed, gravity up and down, air control, traffic speed, coyote time, field of view and effects strength", all and keys.size() == 8)
	check.ok("every slider shows its preset's number", is_equal_approx((ss.controls[SettingsScreen.TUNING + "run_speed"] as HSlider).value, 12.5) and is_equal_approx((ss.controls[SettingsScreen.TUNING + "gravity_down"] as HSlider).value, 38.0)
		and is_equal_approx((ss.controls[SettingsScreen.TUNING + "traffic_scale"] as HSlider).value, 1.25))
	await lab.key(KEY_RIGHT)
	check.ok("keyboard: Right on the preset row steps the preset", tuning.label() == "fastest", tuning.label())
	await lab.key(KEY_LEFT)
	# Keyboard: the run speed.
	await lab.key(KEY_DOWN)
	check.ok("Down focuses the run speed slider", lab.focused() == ss.controls[SettingsScreen.TUNING + "run_speed"], str(lab.focused()))
	await lab.key(KEY_RIGHT)
	check.close("keyboard: Right raises the run speed by a step (m/s)", tuning.run_speed, 12.75, 0.0001)
	check.close("...for the runner at once", game.player.tuning.top_speed(0), 12.75, 0.0001)
	check.ok("...and the preset now reads Custom, on the page too", tuning.label() == Tuning.CUSTOM and "Custom" in (ss.controls[SettingsScreen.PRESET] as Button).text, (ss.controls[SettingsScreen.PRESET] as Button).text)
	var cfg := ConfigFile.new()
	cfg.load(Tuning.path)
	check.close("...and it is saved at once", float(cfg.get_value("tuning", "run_speed", 0.0)), 12.75, 0.0001)
	# Gamepad: the Flow speed.
	await lab.pad(JOY_BUTTON_DPAD_DOWN)
	check.ok("gamepad: D-pad down focuses the Flow speed slider", lab.focused() == ss.controls[SettingsScreen.TUNING + "flow_speed"], str(lab.focused()))
	await lab.pad(JOY_BUTTON_DPAD_LEFT)
	check.close("gamepad: D-pad left lowers it by a step (m/s per level)", tuning.flow_speed, 0.95, 0.0001)
	# Mouse: a click in the middle of the coyote slider.
	var coyote: HSlider = ss.controls[SettingsScreen.TUNING + "coyote_time"]
	coyote.grab_focus()
	await lab.frames(3)                       # the page scrolls to it
	await lab.click(coyote)
	check.close("mouse: a click in the middle of the coyote slider sets it to the middle of its range (s)", tuning.coyote_time, 0.15, 0.011)
	check.close("...which is the runner's coyote time at once (s)", game.player.coyote_time, tuning.coyote_time, 0.0001)
	# The traffic.
	var van_speed: float = game.start_vehicle.cruise_speed
	(ss.controls[SettingsScreen.TUNING + "traffic_scale"] as HSlider).grab_focus()
	await lab.frames(2)
	await lab.key(KEY_RIGHT)
	check.close("the traffic slider speeds the vehicles on the road up at once (x1.30 from x1.25)", game.start_vehicle.cruise_speed / van_speed, 1.3 / 1.25, 0.001)
	# Field of view and effects strength live in the settings and do not make a preset Custom.
	tuning.apply_preset("faster")
	var fov := ss.settings.fov
	(ss.controls[SettingsScreen.TUNING + "fov"] as HSlider).grab_focus()
	await lab.frames(2)
	await lab.key(KEY_RIGHT)
	await lab.key(KEY_DOWN)
	check.ok("Down from the field of view focuses the effects strength", lab.focused() == ss.controls[SettingsScreen.TUNING + "speed_effects"], str(lab.focused()))
	await lab.key(KEY_LEFT)
	check.ok("the field of view and the effects strength change the settings, shown on the Camera page too, and the preset keeps its name",
		ss.settings.fov == fov + 1.0 and is_equal_approx(ss.settings.speed_effects, 0.95) and tuning.label() == "faster"
		and is_equal_approx((ss.controls.speed_effects as HSlider).value, 0.95) and is_equal_approx((ss.controls.fov as HSlider).value, fov + 1.0),
		"fov %.1f, effects %.2f, %s" % [ss.settings.fov, ss.settings.speed_effects, tuning.label()])
	# Copy values.
	await lab.key(KEY_DOWN)
	check.ok("Down focuses Copy", lab.focused() == ss.copy_button, str(lab.focused()))
	var want := "Faster: run 12.5, flow 1, jump 10.5, gravity 28/38, air 48, traffic x1.25, coyote 0.12, fov %d, effects 95%%" % roundi(fov + 1.0)
	check.ok("the values line reads the numbers as one short text", ss.values_line.text == want and ss.values_text() == want, ss.values_line.text)
	await lab.key(KEY_ENTER)
	var f := FileAccess.open(Tuning.note_path(), FileAccess.READ)
	var first_line := f.get_line() if f != null else ""
	check.ok("Enter on Copy: the line is in the text file beside the save file, and the page says where", first_line == want and "Copied" in ss.note.text
		and ss.note.tooltip_text == SettingsScreen.values_file() and SettingsScreen.values_file() in ss.where_line.text
		and Tuning.note_path().get_base_dir() == Tuning.path.get_base_dir() and Tuning.note_path().get_extension() == "txt", "%s | %s" % [first_line, ss.note.text])
	check.ok("...and on the clipboard where there is one", not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) or DisplayServer.clipboard_get() == want)
	# Page defaults.
	tuning.set_value("jump_speed", 13.0)
	await lab.click(ss.reset_button)
	check.ok("Page defaults: the default preset, field of view and effects strength", tuning.label() == Tuning.DEFAULT and is_equal_approx(tuning.jump_speed, 10.5) and ss.settings.fov == 90.0 and ss.settings.speed_effects == 1.0,
		"%s, fov %.1f, effects %.2f" % [tuning.label(), ss.settings.fov, ss.settings.speed_effects])
	# Q and E reach the page from its neighbours.
	await lab.key(KEY_Q)
	check.ok("Q goes to the Video page", ss.page == "video")
	await lab.key(KEY_E)
	check.ok("E comes back to Tuning", ss.page == "tuning" and lab.focused() == ss.controls[SettingsScreen.PRESET])
	tuning.set_value("run_speed", 13.0)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc goes back to the pause menu, focus on Tuning, FEEL reading Custom", ps.is_visible_in_tree() and not ss.visible and lab.focused() == ps.buttons.tuning and "CUSTOM" in (ps.buttons.preset as Button).text, (ps.buttons.preset as Button).text)
	await lab.key(KEY_UP)
	await lab.key(KEY_ENTER)
	check.ok("Enter on FEEL from Custom returns to the preset last chosen", tuning.label() == "faster", tuning.label())
	tuning.set_value("run_speed", 13.0)
	await lab.key(KEY_UP)
	await lab.key(KEY_ENTER)
	check.ok("Settings from the pause menu opens its first page, not Tuning", ss.is_visible_in_tree() and ss.page == "controls", ss.page)
	await lab.key(KEY_ESCAPE)
	await lab.key(KEY_ESCAPE)
	await lab.physics(20)
	check.ok("back in the run, the HUD reads Custom", not game.paused and game.hud.preset_text == "Custom", game.hud.preset_text)
	# A new process: the saved numbers come back.
	Tuning.drop_shared()
	var again := Tuning.shared()
	check.ok("after a restart of the game the saved numbers are back", again != tuning and again.label() == Tuning.CUSTOM and is_equal_approx(again.run_speed, 13.0) and again.preset == "faster", again.line())

func refusals() -> void:
	var bot := (load("res://main.tscn") as PackedScene).instantiate()
	bot.set("automated", true)
	check.ok("an automated run gets no overlay", RunOverlay.install(bot) == null)
	bot.free()
	var hosted := (load("res://main.tscn") as PackedScene).instantiate()
	if "hosted" in hosted:
		hosted.set("hosted", true)
		check.ok("a run App hosts gets no overlay", RunOverlay.install(hosted) == null)
	hosted.free()
