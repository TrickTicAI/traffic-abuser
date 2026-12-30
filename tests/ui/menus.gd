## Menus through the real input path, on the real levels (LevelList) and a
## scratch Progress: the main menu and the level select with keyboard, gamepad
## and mouse; difficulty and world changes; the run setup (difficulty, loadout
## and shop: buy and equip with each input); settings changed
## by keys and still applied after a restart of the game; a key rebound (with a
## conflict swap and a reset) and then used to start a run; every screen fits
## the 1280x720 canvas (the project stretches it to 1080p and 1440p).
extends SceneTree

var check := Check.new("ui/menus")
var lab := UiLab.new()

func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	var save := Progress.open(UiLab.PROGRESS_FILE)
	save.data.coins = 2450                        # enough for Spring Heels (900) and Airbag (1500)
	save.save()
	var app: App = await lab.start(self)
	await main_menu(app)
	await level_select(app)
	await run_setup(app)
	await settings_by_keys(app)
	await tuning_copy_long_path(app)
	await rebinding(app)
	next_skips_locked(app)
	await lab.stop()
	await after_restart()
	check.finish(self)

func main_menu(app: App) -> void:
	check.ok("starts on the main menu", app.screen == "main" and app.main_menu.is_visible_in_tree())
	check.ok("main menu: Continue has the focus", lab.focused() == app.main_menu.buttons.continue, str(lab.focused()))
	check.ok("main menu: Continue names the first level", "1-1" in app.main_menu.buttons.continue.text and String(app.data.levels[0].name).to_upper() in app.main_menu.buttons.continue.text, app.main_menu.buttons.continue.text)
	check.ok("main menu: the coins of the save are shown", "2,450 coins" in app.main_menu._stars.text, app.main_menu._stars.text)
	_fits("main menu", app.main_menu)
	await lab.key(KEY_DOWN)
	check.ok("keyboard: Down moves the focus to Levels", lab.focused() == app.main_menu.buttons.levels)
	await lab.key(KEY_DOWN)
	check.ok("keyboard: Down again to Practice (the First Run)", lab.focused() == app.main_menu.buttons.practice)
	await lab.key(KEY_DOWN)
	check.ok("keyboard: Down again to Settings", lab.focused() == app.main_menu.buttons.settings)
	await lab.pad(JOY_BUTTON_DPAD_UP)
	await lab.pad(JOY_BUTTON_DPAD_UP)
	check.ok("gamepad: D-pad up twice back to Levels", lab.focused() == app.main_menu.buttons.levels)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc on the main menu focuses Quit (a second Esc quits)", lab.focused() == app.main_menu.buttons.quit)
	await lab.click(app.main_menu.buttons.levels)
	check.ok("mouse: clicking Levels opens the level select", await lab.until(func() -> bool: return app.screen == "levels" and app.level_select.is_visible_in_tree()))

func level_select(app: App) -> void:
	var ls := app.level_select
	await lab.frames(2)
	check.ok("level select: the first level's card has the focus", lab.focused() == ls.cards[0], str(lab.focused()))
	var w1 := app.data.world_levels(1)
	check.ok("level select: shows World 1's levels from the level system", ls.world == 1 and w1.size() >= 6 and ls.card_ids.filter(func(i: String) -> bool: return i != "").size() == w1.size() and ls.card_ids[0] == String(w1[0].id), str(ls.card_ids))
	var first_card := ls.cards[0].get_child(0)
	check.ok("a card shows the level's number, name, coins found and that it is not finished",
		(first_card.get_node("Num") as Label).text == "1-1" and (first_card.get_node("Title") as Label).text == String(w1[0].name).to_upper()
		and ("0/%d coins" % int(w1[0].coins)) in (first_card.get_node("Score") as Label).text and (first_card.get_node("Best") as Label).text == "NOT FINISHED",
		(first_card.get_node("Score") as Label).text)
	# (A level held back from the build, LevelBuilder.hold_back(), is the exception: it is locked.)
	check.ok("every World 1 level is open (a world opens as a whole) unless it is held back from the build; world 2 is locked with no finishes",
		w1.all(func(e: Dictionary) -> bool: return app.data.level_open(e) != (e.has("held_back") or e.index == LevelCatalog.AFTER_HOURS)) and not app.data.world_open(2) and not (first_card.get_node("Lock") as Control).visible)
	_fits("level select", ls)
	await lab.key(KEY_RIGHT)
	check.ok("keyboard: Right focuses the second card and shows it in the detail panel", lab.focused() == ls.cards[1] and ls.focused_id == ls.card_ids[1], ls.focused_id)
	await lab.pad(JOY_BUTTON_DPAD_DOWN)
	check.ok("gamepad: D-pad down focuses the card below", lab.focused() == ls.cards[5], str(lab.focused()))
	await lab.stick(JOY_AXIS_LEFT_Y, -1.0)
	check.ok("gamepad: left stick up moves back up", lab.focused() == ls.cards[1], str(lab.focused()))
	check.ok("difficulty starts on Rush Hour (standard)", ls.difficulty == "standard")
	await lab.key(KEY_F)
	check.ok("F changes difficulty to Road Rage (brutal)", ls.difficulty == "brutal")
	check.ok("the detail panel says what Road Rage changes", "No checkpoints".to_lower() in ls._d_words.text.to_lower(), ls._d_words.text)
	await lab.pad(JOY_BUTTON_X)
	check.ok("gamepad X changes difficulty to Sunday Driver (easy)", ls.difficulty == "easy")
	await lab.click(ls.diff_buttons.standard)
	check.ok("mouse: clicking Rush Hour picks it", ls.difficulty == "standard")
	await lab.key(KEY_E)
	check.ok("E shows world 2", ls.world == 2)
	await lab.frames(2)
	var w2 := app.data.world_levels(2)
	check.ok("world 2 shows the levels this build has, locked until World 1 is done: its cards, a lock on each, PLAY locked",
		w2.size() == 9 and w2.front().id == "w2-01-dust-off" and w2[7].id == "w2-08-dam-run" and w2.back().id == "w2-09-freefall" and ls.card_ids.filter(func(i: String) -> bool: return i != "").size() == w2.size()
		and (ls.cards[0].get_child(0).get_node("Lock") as Control).visible and ls.play_button.disabled, str(ls.card_ids))
	await lab.key(KEY_E)
	check.ok("E again shows world 3", ls.world == 3)
	await lab.frames(2)
	check.ok("world 3 has no levels in this build: no cards, the detail says so and is locked", ls.cards.all(func(c: Button) -> bool: return not c.visible)
		and "not in this build" in ls._d_idea.text and ls.play_button.disabled, ls._d_idea.text)
	check.ok("...and the focus moves to its world tab", lab.focused() == ls.world_tabs[2], str(lab.focused()))
	_fits("level select (a world not in this build)", ls)
	await lab.key(KEY_ENTER)
	check.ok("Enter there does not start anything", app.screen == "levels" and app.game == null)
	await lab.pad(JOY_BUTTON_LEFT_SHOULDER)
	await lab.pad(JOY_BUTTON_LEFT_SHOULDER)
	check.ok("LB twice goes back to world 1", ls.world == 1)
	await lab.pad(JOY_BUTTON_B)
	check.ok("gamepad B goes back to the main menu", app.screen == "main")
	await lab.pad(JOY_BUTTON_DPAD_DOWN)
	await lab.pad(JOY_BUTTON_A)
	check.ok("gamepad: D-pad down and A open the level select", await lab.until(func() -> bool: return app.screen == "levels"))
	await lab.frames(2)

## Level select -> run setup: the difficulty, the loadout and the shop by
## keyboard, gamepad and mouse; Back.
func run_setup(app: App) -> void:
	var ls := app.level_select
	var rs := app.run_setup
	ls.cards[1].grab_focus()
	await lab.frames(1)
	await lab.key(KEY_ENTER)
	check.ok("Enter on a level card opens its run setup (not the run)", await lab.until(func() -> bool: return app.screen == "setup" and rs.is_visible_in_tree()) and app.game == null and rs.level_id == ls.card_ids[1])
	await lab.frames(2)
	check.ok("run setup: START has the focus and names the difficulty", lab.focused() == rs.start_button and "RUSH HOUR" in rs.start_button.text, str(lab.focused()))
	check.ok("run setup: the level's name, idea and star times", rs._title.text == String(app.data.find(rs.level_id).name).to_upper() and rs._idea.text != "" and "Three stars" in rs._stars.text)
	_fits("run setup", rs)
	await lab.key(KEY_F)
	check.ok("F changes the difficulty to Road Rage", rs.difficulty == "brutal" and "ROAD RAGE" in rs.start_button.text)
	await lab.pad(JOY_BUTTON_X)
	check.ok("gamepad X changes it to Sunday Driver", rs.difficulty == "easy")
	await lab.click(rs.diff_buttons.standard)
	check.ok("mouse: clicking Rush Hour picks it", rs.difficulty == "standard")
	var lp := rs.loadout
	check.ok("the loadout: Air Dash and Slow Motion equipped, Spring Heels 900, Grapple on sale with World 4, the coins",
		lp.state_text("air_dash") == "EQUIPPED" and lp.state_text("slow_motion") == "EQUIPPED" and lp.state_text("spring_heels") == "900" and lp.state_text("grapple") == "WORLD 4" and lp.coins_label.text == "2,450 COINS",
		"%s %s %s" % [lp.state_text("air_dash"), lp.state_text("spring_heels"), lp.coins_label.text])
	# Keyboard: up from START into the loadout, to Spring Heels, Enter buys it.
	rs.start_button.grab_focus()
	await lab.frames(1)
	var walked := false
	for i in 8:
		await lab.key(KEY_UP)
		if lab.focused() == lp.buttons.spring_heels:
			walked = true
			break
		if lp.buttons.values().has(lab.focused()) and lab.focused() != lp.buttons.spring_heels:
			var id: String = lp.buttons.find_key(lab.focused())
			if AbilityData.slot_of(id) == "tool":
				await lab.key(KEY_LEFT)
	check.ok("keyboard: Up (and Left) from START reach Spring Heels", walked and lab.focused() == lp.buttons.spring_heels, str(lab.focused()))
	lp.buttons.spring_heels.grab_focus()
	await lab.key(KEY_ENTER)
	check.ok("keyboard: Enter buys and equips Spring Heels (2450 - 900)", app.data.coins() == 1550 and lp.state_text("spring_heels") == "EQUIPPED" and lp.state_text("air_dash") == "OWNED" and lp.message == "Spring Heels bought and equipped.", lp.message)
	await lab.key(KEY_RIGHT)
	check.ok("keyboard: Right moves to the tools", AbilityData.slot_of(String(lp.buttons.find_key(lab.focused()))) == "tool", str(lab.focused()))
	lp.buttons.airbag.grab_focus()
	await lab.pad(JOY_BUTTON_A)
	check.ok("gamepad: A on Airbag buys and equips it (1550 - 1500)", app.data.coins() == 50 and lp.state_text("airbag") == "EQUIPPED")
	await lab.click(lp.buttons.stomp)
	check.ok("mouse: a click on a locked tool says when it goes on sale and takes nothing", lp.message == "On sale when World 2 opens." and app.data.coins() == 50, lp.message)
	await lab.click(lp.buttons.air_dash)
	check.ok("mouse: a click on an owned power equips it", AbilityShop.loadout(app.data.progress) == {"ability": "air_dash", "tool": "airbag"})
	check.ok("the purchases are in the save file", Progress.open(UiLab.PROGRESS_FILE).owned().has("airbag") and Progress.open(UiLab.PROGRESS_FILE).coins() == 50)
	_fits("run setup after buying", rs)
	await lab.pad(JOY_BUTTON_B)
	check.ok("gamepad B goes back to the level select, on the same level", await lab.until(func() -> bool: return app.screen == "levels") and ls.focused_id == rs.level_id)
	await lab.frames(2)

func settings_by_keys(app: App) -> void:
	await lab.key(KEY_ESCAPE)
	await lab.key(KEY_DOWN)
	await lab.key(KEY_DOWN)
	await lab.key(KEY_DOWN)
	check.ok("main menu: Settings focused by keys", lab.focused() == app.main_menu.buttons.settings)
	await lab.key(KEY_ENTER)
	var ss := app.settings_screen
	check.ok("Enter opens the settings", await lab.until(func() -> bool: return ss.is_visible_in_tree()))
	await lab.frames(2)
	check.ok("settings: the first control on Controls has the focus", lab.focused() == ss.controls.mouse_sensitivity, str(lab.focused()))
	_fits("settings (controls page)", ss)
	await lab.key(KEY_E)
	check.ok("E goes to the Camera page with field of view focused", ss.page == "camera" and lab.focused() == ss.controls.fov, str(lab.focused()))
	_fits("settings (camera page)", ss)
	for i in 5:
		await lab.key(KEY_RIGHT)
	check.close("Right x5 raises the field of view to 95", app.settings.fov, 95.0, 0.01)
	await lab.key(KEY_DOWN)
	check.ok("Down focuses the field-of-view kick switch", lab.focused() == ss.controls.fov_kick)
	await lab.key(KEY_ENTER)
	check.ok("Enter turns the kick off", not app.settings.fov_kick)
	for i in 3:
		await lab.key(KEY_DOWN)
	check.ok("Down x3 reaches camera shake", lab.focused() == ss.controls.camera_shake)
	await lab.pad(JOY_BUTTON_A)
	check.ok("gamepad A turns the shake off", not app.settings.camera_shake)
	await lab.pad(JOY_BUTTON_RIGHT_SHOULDER)
	check.ok("RB goes to the Sound page", ss.page == "sound" and lab.focused() == ss.controls.master_volume)
	_fits("settings (sound page)", ss)
	await lab.key(KEY_LEFT)
	await lab.key(KEY_LEFT)
	check.close("Left x2 lowers the master volume to 70 %", app.settings.master_volume, 0.7, 0.001)
	for i in 5:
		await lab.key(KEY_DOWN)
	check.ok("Down x5 reaches Commentary", lab.focused() == ss.controls.commentary, str(lab.focused()))
	await lab.key(KEY_RIGHT)
	check.ok("Right changes Commentary to Less", app.settings.commentary == "less")
	await lab.click(ss.controls.commentary)
	check.ok("mouse: a click steps Commentary to Story only", app.settings.commentary == "story")
	await lab.key(KEY_E)
	check.ok("E goes to the Video page", ss.page == "video")
	_fits("settings (video page)", ss)
	await lab.key(KEY_DOWN)
	for i in 4:
		await lab.key(KEY_LEFT)
	check.close("resolution scale lowered to 80 %", app.settings.resolution_scale, 0.8, 0.001)
	check.close("resolution scale applied to the 3D view at once", root.scaling_3d_scale, 0.8, 0.001)
	for i in 5:
		await lab.key(KEY_DOWN)
	check.ok("Down x5 reaches HUD size", lab.focused() == ss.controls.hud_scale, str(lab.focused()))
	await lab.key(KEY_LEFT)
	await lab.key(KEY_LEFT)
	check.close("Left x2 makes the HUD 90 %", app.settings.hud_scale, 0.9, 0.001)
	check.close("the HUD layout reads the new size", HudLayout.scale_for(ss), 0.9, 0.001)
	for i in 6:
		await lab.key(KEY_LEFT)
	check.close("the HUD size stops at 80 %", app.settings.hud_scale, GameSettings.HUD_SCALE_MIN, 0.001)
	await lab.pad(JOY_BUTTON_DPAD_RIGHT)
	await lab.pad(JOY_BUTTON_DPAD_RIGHT)
	check.close("D-pad right x2 makes it 90 % again", app.settings.hud_scale, 0.9, 0.001)
	await lab.key(KEY_DOWN)
	check.ok("Down reaches Trick call-outs", lab.focused() == ss.controls.trick_callouts, str(lab.focused()))
	await lab.pad(JOY_BUTTON_A)
	check.ok("gamepad A turns the call-outs off", not app.settings.trick_callouts)
	await lab.click(ss.controls.trick_callouts)
	check.ok("mouse: a click turns them on", app.settings.trick_callouts)
	await lab.key(KEY_ENTER)
	check.ok("Enter turns them off again", not app.settings.trick_callouts)
	_fits("settings (video page, HUD rows)", ss)
	var cfg := ConfigFile.new()
	check.ok("settings file written", cfg.load(UiLab.SETTINGS_FILE) == OK)
	check.close("saved field of view is 95", float(cfg.get_value("camera", "fov", 0.0)), 95.0, 0.01)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc closes the settings back to the main menu", app.screen == "main" and not ss.is_visible_in_tree())
	check.ok("focus returns to Settings", await lab.until(func() -> bool: return lab.focused() == app.main_menu.buttons.settings))

## The Tuning page's COPY note with a long Windows path, at 1280x720 and the
## largest HUD size (1.3): the one-line note shortens the path in the middle,
## the page shows it whole (wrapped), and nothing is cut off.
func tuning_copy_long_path(app: App) -> void:
	const LONG := "C:\\Users\\a-long-user-name\\AppData\\Roaming\\Godot\\app_userdata\\Traffic Abuser\\tuning.txt"
	var ss := app.settings_screen
	var hud_before := app.settings.hud_scale
	app.settings.set_value("hud_scale", GameSettings.HUD_SCALE_MAX)
	SettingsScreen.shown_values_file = LONG
	await lab.key(KEY_ENTER)
	check.ok("Enter on Settings opens the settings again", await lab.until(func() -> bool: return ss.is_visible_in_tree()))
	ss.show_page("tuning", false)
	ss.copy_button.grab_focus()
	await lab.frames(2)
	await lab.key(KEY_ENTER)
	await lab.frames(1)
	check.ok("COPY says where the file is", ss.note.text.begins_with("Copied. Also in C:\\Users") and ss.note.text.ends_with("tuning.txt"), ss.note.text)
	check.ok("...shortened in the middle to fit one line", "..." in ss.note.text and ss.note.tooltip_text == LONG, ss.note.text)
	check.ok("the page shows the whole path", ss.where_line.text.ends_with(LONG))
	check.close("at the largest HUD size", app.settings.hud_scale, 1.3, 0.001)
	_fits("settings (tuning page after COPY, long Windows path, HUD 130 percent)", ss)
	SettingsScreen.shown_values_file = ""
	app.settings.set_value("hud_scale", hud_before)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc closes the settings again", await lab.until(func() -> bool: return lab.focused() == app.main_menu.buttons.settings))

func rebinding(app: App) -> void:
	var ss := app.settings_screen
	await lab.key(KEY_ENTER)
	await lab.until(func() -> bool: return ss.is_visible_in_tree())
	await lab.frames(2)
	if ss.page != "controls":
		ss.show_page("controls", true)
		await lab.frames(2)
	var jump: Button = ss.bind_buttons["jump|kbm|0"]
	check.ok("jump's first key is Space", jump.text == "Space", jump.text)
	# Walk to it by keys: down past six settings rows (sensitivity, stick,
	# invert, slide, letting go, difficulty) and four actions (the focus stays
	# in jump's row), then left across the slots to the first.
	for i in 10:
		await lab.key(KEY_DOWN)
	var jump_row := ["jump|kbm|0", "jump|kbm|1", "jump|pad|0", "jump|pad|1"].map(func(k: String) -> Control: return ss.bind_buttons[k])
	check.ok("keyboard: Down x10 reaches jump's row", lab.focused() in jump_row, str(lab.focused()))
	for i in 3:
		await lab.key(KEY_LEFT)
	check.ok("keyboard reaches jump's first key slot", lab.focused() == jump, str(lab.focused()))
	await lab.key(KEY_ENTER)
	check.ok("Enter starts listening for a key", not ss.capture.is_empty())
	await lab.key(KEY_K)
	check.ok("K bound to jump", jump.text == "K" and ss.capture.is_empty(), jump.text)
	check.ok("the InputMap now has K for jump and not Space", _has_key("jump", KEY_K) and not _has_key("jump", KEY_SPACE))
	# A conflict: C is slide's second key. Bind it to jump's first slot.
	await lab.key(KEY_ENTER)
	await lab.key(KEY_C)
	check.ok("C moved to jump", jump.text == "C", jump.text)
	check.ok("slide got jump's old key (K) in C's place", _has_key("slide", KEY_K) and not _has_key("slide", KEY_C))
	check.ok("the note says what swapped", "Slide moved to K" in ss.note.text, ss.note.text)
	# Esc cancels a capture and is never bound.
	await lab.key(KEY_ENTER)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc cancels listening and leaves C", ss.capture.is_empty() and jump.text == "C" and ss.is_visible_in_tree())
	# A gamepad slot: jump's first pad slot, bound by pressing Y.
	var pad_jump: Button = ss.bind_buttons["jump|pad|0"]
	pad_jump.grab_focus()
	await lab.pad(JOY_BUTTON_A)
	check.ok("gamepad A on a pad slot starts listening", not ss.capture.is_empty())
	await lab.key(KEY_J)
	check.ok("a key does not bind to a gamepad slot", not ss.capture.is_empty())
	await lab.pad(JOY_BUTTON_Y)
	check.ok("Y bound to jump on the gamepad", pad_jump.text == "Y" and _has_pad("jump", JOY_BUTTON_Y), pad_jump.text)
	check.ok("use_pickup (was Y) got jump's old A", _has_pad("use_pickup", JOY_BUTTON_A) and not _has_pad("use_pickup", JOY_BUTTON_Y))
	# Reset, then bind K again for the restart test.
	ss.controls.reset_bindings.grab_focus()      # scrolls it into view
	await lab.frames(2)
	await lab.click(ss.controls.reset_bindings)
	check.ok("reset puts Space back on jump", jump.text == "Space" and _has_key("jump", KEY_SPACE) and _has_pad("jump", JOY_BUTTON_A))
	check.ok("reset clears the saved bindings", app.settings.bindings.is_empty())
	jump.grab_focus()
	await lab.key(KEY_ENTER)
	await lab.key(KEY_K)
	check.ok("K bound to jump again", jump.text == "K")
	check.ok("the bindings are saved", ConfigFile.new().load(UiLab.SETTINGS_FILE) == OK and app.settings.bindings.has("jump"))
	await lab.pad(JOY_BUTTON_B)
	check.ok("gamepad B closes the settings", not ss.is_visible_in_tree())

## A new App on the same files, as after quitting and starting the game again.
func after_restart() -> void:
	# The engine's InputMap would survive in this process; a new process starts
	# from the defaults, so put jump back to Space first.
	InputMap.action_erase_events("jump")
	var space := InputEventKey.new()
	space.physical_keycode = KEY_SPACE
	InputMap.action_add_event("jump", space)
	root.scaling_3d_scale = 1.0
	var app: App = await lab.start(self)
	check.close("after restart: field of view still 95", app.settings.fov, 95.0, 0.01)
	check.ok("after restart: kick and shake still off", not app.settings.fov_kick and not app.settings.camera_shake)
	check.ok("after restart: commentary still Story only", app.settings.commentary == "story")
	check.close("after restart: resolution scale applied again", root.scaling_3d_scale, 0.8, 0.001)
	check.ok("after restart: HUD size 90 % and call-outs off", is_equal_approx(app.settings.hud_scale, 0.9) and not app.settings.trick_callouts)
	check.ok("after restart: jump is K in the InputMap", _has_key("jump", KEY_K) and not _has_key("jump", KEY_SPACE))
	# Use the rebound key: start level 1-1 and press K.
	await lab.key(KEY_DOWN)
	await lab.key(KEY_ENTER)
	await lab.until(func() -> bool: return app.screen == "levels")
	await lab.frames(2)
	app.level_select.cards[0].grab_focus()
	await lab.frames(1)
	await lab.key(KEY_ENTER)
	await lab.until(func() -> bool: return app.screen == "setup")
	await lab.frames(2)
	await lab.key(KEY_ENTER)
	check.ok("Night Shift opens with a broadcast", app.broadcast.visible)
	await lab.key(KEY_ESCAPE)
	check.ok("Enter on 1-1 and Enter on START start a run", await lab.until(func() -> bool: return app.screen == "run" and app.game != null))
	check.ok("...that plays with the loadout chosen before (Air Dash, Airbag)", app.game.abilities.ability == "air_dash" and app.game.abilities.tool == "airbag", "%s %s" % [app.game.abilities.ability, app.game.abilities.tool])
	await lab.physics(4)
	check.ok("the run waits for the first input", app.game.state == Game.State.READY)
	await lab.key_down(KEY_SPACE)
	await lab.physics(3)
	check.ok("Space no longer starts the run", app.game.state == Game.State.READY)
	await lab.key_up(KEY_SPACE)
	await lab.key_down(KEY_K)
	check.ok("K is the jump action", Input.is_action_pressed("jump"))
	check.ok("K starts the run (jump is a start input)", await lab.until(func() -> bool: return app.game.state == Game.State.RUNNING, 30))
	await lab.key_up(KEY_K)
	check.close("the run's HUD is drawn at the saved size", HudLayout.scale_for(app.game.hud.clock), 0.9, 0.001)
	check.ok("the run's HUD has the call-outs off", not bool(HudLayout.setting(app.game.hud, "trick_callouts", true)))
	var camera_fov: Variant = app.game.camera.get("settings")
	if camera_fov is Object:
		check.close("the run's camera uses the saved field of view", float(app.game.camera.fov), 95.0, 9.0)
	await lab.stop()

## "The next level" (the results screen's Next and its N / Y key, through
## App._next and UiData.next_of; Continue reads UiData.suggested) skips a
## level that is locked inside an open world. The locked level is a script
## with problems, listed by the level system's own path (LevelList._entry on
## the bad_level fixture), put in after Toll; a closed world after it still
## gives that world's first level, locked, as at a world's end.
func next_skips_locked(app: App) -> void:
	var real := app.data.levels
	var toll := _by_code(real, 1, 5)
	# The real catalog: Toll's Next is 1-6 (Contraflow) when it is open, and
	# Tanker Run (1-7) while 1-6 is locked (held back from the build).
	var six := _by_code(real, 1, 6)
	var six_open := not six.is_empty() and app.data.level_open(six)
	var after := six if six_open else _by_code(real, 1, 7)
	var real_next := app.data.next_of(String(toll.id))
	check.ok("real catalog: Toll's Next is %s" % ("1-6 (open)" if six_open else "Tanker Run, past a locked 1-6" if not six.is_empty() else "Tanker Run"),
		not after.is_empty() and real_next.get("id", "") == after.id, str(real_next.get("id", "none")))
	var bad := LevelList._entry("res://tests/level/fixtures/bad_level.gd", 1)
	check.ok("fixture: a level script with problems is listed with them", bad.has("problems") and not (bad.problems as Array).is_empty())
	bad.index = int(toll.index) + 1
	bad.id = "fixture-locked"
	var tail := LevelList._entry("res://tests/level/fixtures/bad_level.gd", 1)
	tail.index = 98
	tail.id = "fixture-locked-last"
	var w2: Dictionary = (real[0] as Dictionary).duplicate(true)
	w2.world = 2
	w2.index = 1
	w2.id = "fixture-w2-first"
	var levels := real.duplicate()
	levels.append_array([bad, tail, w2])
	levels.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [int(a.world), int(a.index), String(a.id)] < [int(b.world), int(b.index), String(b.id)])
	app.data.levels = levels
	check.ok("fixture: the problem level sits right after Toll, locked", _after(levels, toll).id == "fixture-locked" and not app.data.level_open(bad))
	var n := app.data.next_of(String(toll.id))
	check.ok("Next after Toll skips the locked level", not n.is_empty() and n.id == after.id and app.data.level_open(n),
		"%s (expected %s)" % [n.get("id", "none"), after.get("id", "none")])
	var keep := app.level_id
	app.level_id = String(toll.id)
	check.ok("...the same for the results screen's Next and its key (App._next)", app._next().get("id", "") == after.id, str(app._next().get("id", "")))
	app.level_id = keep
	var last_open: Dictionary = levels.filter(func(e: Dictionary) -> bool: return int(e.world) == 1 and app.data.level_open(e))[-1]
	var past := app.data.next_of(String(last_open.id))
	check.ok("after the last open level of World 1 (a locked one follows): the closed World 2's first level, locked, as at a world's end",
		past.get("id", "") == "fixture-w2-first" and not app.data.level_open(past), str(past.get("id", "none")))
	check.ok("Continue never offers the locked level", app.data.suggested().get("id", "") not in ["fixture-locked", "fixture-locked-last"])
	app.data.levels = real

static func _by_code(levels: Array, world: int, index: int) -> Dictionary:
	for e: Dictionary in levels:
		if int(e.world) == world and int(e.index) == index:
			return e
	return {}

static func _after(levels: Array, e: Dictionary) -> Dictionary:
	var i := levels.find(e)
	return levels[i + 1] if i >= 0 and i + 1 < levels.size() else {}

func _fits(what: String, c: Control) -> void:
	var out := lab.outside_screen(c)
	check.ok("%s fits 1280x720" % what, out.is_empty(), ", ".join(out.slice(0, 4)))
	var cut := lab.clipped_labels(c)
	check.ok("%s: no text cut off" % what, cut.is_empty(), ", ".join(cut.slice(0, 4)))

static func _has_key(action: String, k: Key) -> bool:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and (e as InputEventKey).physical_keycode == k:
			return true
	return false

static func _has_pad(action: String, b: JoyButton) -> bool:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == b:
			return true
	return false
