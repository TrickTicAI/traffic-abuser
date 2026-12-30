extends SceneTree

var check := Check.new("infinite/menu")
var lab := UiLab.new()
var app: App

func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	app = await lab.start(self)
	for mode: String in InfinitePlan.MODES:
		var button: Button = app.main_menu.buttons[mode]
		check.ok(mode + " clear of Daily and Career", not button.get_global_rect().intersects(app.main_menu.dispatch.get_global_rect()))
		await play(mode)
	if app._menu_audio != null:
		app._menu_audio.stop_all()
	await lab.stop()
	check.finish(self)

func play(mode: String) -> void:
	check.prefix = mode + " "
	InfiniteRecords.record(app.data.progress, mode, 5, 5)
	await lab.key(KEY_RIGHT)
	if mode == "redline":
		await lab.key(KEY_DOWN)
	if not check.ok("reachable from Continue", lab.focused() == app.main_menu.buttons[mode], (lab.focused() as Button).text):
		return
	await lab.key(KEY_ENTER)
	if not check.ok("loads", await lab.until(func() -> bool: return app.screen == "run", 600)):
		return
	var game := app.game as Game
	var run := game.course as InfiniteRun
	check.ok("right course", run.id == mode and game.state == Game.State.READY)
	await lab.key(KEY_ESCAPE)
	check.ok("one restart option", app.pause_screen.visible and not app.pause_screen.buttons.level.visible)
	await lab.key(KEY_ESCAPE)
	await lab.key_down(KEY_A)
	check.ok("old best crossed", await lab.until(func() -> bool: return run.record_until > game.run_time, 200))
	if not check.ok("real fall ends run", await lab.until(func() -> bool: return game.state == Game.State.DEAD, 700)):
		return
	await lab.key_up(KEY_A)
	var rows := InfiniteRecords.table(Progress.open(UiLab.PROGRESS_FILE), mode)
	check.ok("one death, one saved result", game.deaths == 1 and rows.size() == 2 and rows[0].distance == run.distance and rows[0].score == run.points() and run.distance > 0)
	check.ok("result focused", lab.focused() == app.infinite_results.again and app.infinite_results.visible)
	var began := Time.get_ticks_usec()
	await lab.key_down(KEY_R)
	check.fact(mode + "_retry_us", Time.get_ticks_usec() - began)
	check.ok("fresh same-tick retry", game.attempts == 2 and game.restart_ticks == 0 and game.checkpoint == 0 and run.distance == 0 and run.points() == 0 and game.state == Game.State.READY and not app.infinite_results.visible)
	await lab.key_up(KEY_R)
	check.ok("new target on retry", run.previous.distance == rows[0].distance)
	await lab.key(KEY_C)
	check.ok("departure lights with a clear view", game.start_vehicle.hazard and not game.start_vehicle.has_meta("doomed") and not game.start_vehicle.has_node("HazardBeacon"))
	check.ok("riding falls too", await lab.until(func() -> bool: return game.state == Game.State.DEAD, 800))
	game.feel.audio.stop_all()
	await lab.key(KEY_ESCAPE)
	check.ok("back at menu", app.screen == "main")
