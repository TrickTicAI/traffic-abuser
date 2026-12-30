extends SceneTree
var c := Check.new("drive-depth")
var lab := UiLab.new()
func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	var app := await lab.start(self)
	await lab.pad(JOY_BUTTON_DPAD_RIGHT)
	c.ok("trick hints follow controller", "D-UP" in app.main_menu.dispatch.moves.text)
	await lab.click(app.main_menu.dispatch.goals)
	await lab.frames(3)
	c.ok("Career opens", app.screen == "career")
	c.ok("Fits", lab.outside_screen(app.career).is_empty(),str(lab.outside_screen(app.career)))
	await lab.key(KEY_RIGHT)
	c.ok("Next goals", app.career.offset == 6)
	await lab.key(KEY_ESCAPE)
	await lab.frames(3)
	# Keep the date-driven test on a level without an opening broadcast.
	var all_levels := app.data.levels
	app.data.levels = [app.data.find("w1-04-double-decker")]
	app.main_menu.dispatch.refresh(app.data)
	await lab.click(app.main_menu.dispatch.play)
	c.ok("Daily opens", await lab.until(func() -> bool: return app.screen == "run"))
	var g: Game = app.game
	c.ok("Daily modifier", g.course.challenge.has("day"))
	app.data.levels = all_levels
	app.quit_to_levels()
	await lab.frames(3)
	c.ok("Daily exits to main", app.screen == "main")
	# A precision dash to the outside of the carrier. This checks the pickup
	# using the real collision hull and a second read of the scratch save.
	app.start_run("w1-04-double-decker", "standard")
	await lab.until(func() -> bool: return app.screen == "run")
	g = app.game
	var target: Vehicle = g.course.body_of("boarding_1#0")
	Input.action_press("move_forward")
	var took_off := false
	var released := false
	var repeated := false
	for i in 240:
		var rel := target.to_local(g.player.global_position)
		if not took_off and g.player.on_ground and rel.z < 29.8:
			g.player.press_jump()
			took_off = true
			Input.action_press("move_left")
		if took_off and not released and rel.x < 2.72:
			Input.action_release("move_left")
			released = true
		if took_off and g.player.air_time > 0.34 and g.player.double_jump_available():
			g.player.press_jump()
		if took_off and g.player.air_time > 0.17 and g.course.tricks._moves.is_empty() and not g.player.on_ground:
			_tap(KEY_E)
		if not repeated and g.player.air_time > 0.26:
			repeated = true
			for down in [true, false]:
				var ev := InputEventJoypadButton.new()
				ev.device = 2
				ev.button_index = JOY_BUTTON_DPAD_UP
				ev.pressed = down
				Input.parse_input_event(ev)
		if took_off and rel.y > 6.35 and g.abilities.uses.is_empty():
			_tap(KEY_SHIFT)
		if released and g.player.on_ground:
			await lab.physics(5)
			break
		await physics_frame
	Input.action_release("move_left")
	Input.action_release("move_forward")
	var saved := Progress.open(UiLab.PROGRESS_FILE)
	c.ok("keyboard then gamepad on a single jump", saved.data.career.punch == 2 and saved.data.career.chain == 1)
	c.ok("Landed punch callout", g.course.score.freestyle.points > 0 and g.course.hud.callouts.entries.any(func(row: Dictionary) -> bool: return row.name == "PUNCH ×2"), g.course.hud.trick_text)
	c.ok("Secret kept", Career.found(saved, "w1-04-double-decker"), str(target.to_local(g.player.global_position)))
	c.ok("Career pop-up at landing", app._toast.visible, app._toast.text)
	await lab.stop()
	c.finish(self)

func _tap(key: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		ev.pressed = down
		Input.parse_input_event(ev)
