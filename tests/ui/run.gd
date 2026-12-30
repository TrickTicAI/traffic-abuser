## A run through the menus' input path, on the real levels and a scratch
## Progress: Continue and START into level 1-1, the first input starts the clock, Esc (and the gamepad's Start) pause it with the
## clock and the world stopped and the mouse given back, resume, restart from
## the pause menu, the failure strip with an instant retry, the results screen
## with the distance to the next star, retry, next level, and back to the level
## select; the pause menu's Tuning page and Loadout inside a level started
## from the menus; the First Run practice from the main menu. Shortcut: the
## finish and the fall are reached by moving the player (labelled "teleport"
## in the facts: UI coverage, not proof that a level is playable); every screen
## and key is real.
extends SceneTree

var check := Check.new("ui/run")
var lab := UiLab.new()
var app: App

func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	app = await lab.start(self)
	check.fact("shortcuts", ["teleport"])
	await start_by_continue()
	await pause_and_resume()
	await pause_menu_restart()
	await failure_strip()
	await finish_and_results()
	await results_next_and_back()
	await pause_settings_and_quit()
	await tuning_and_loadout_in_a_level()
	await practice()
	await lab.stop()
	check.finish(self)

func game() -> Game:
	return app.game as Game

func start_by_continue() -> void:
	await lab.key(KEY_ENTER)
	check.ok("Enter on Continue opens the run setup of level 1-1", await lab.until(func() -> bool: return app.screen == "setup") and app.run_setup.level_id == String(app.data.levels[0].id))
	await lab.frames(2)
	await lab.key(KEY_ENTER)
	check.ok("Night Shift opens with a broadcast", app.broadcast.visible)
	await lab.key(KEY_ESCAPE)
	check.ok("Enter on START starts level 1-1", await lab.until(func() -> bool: return app.screen == "run" and app.game != null))
	check.ok("the run belongs to the first level on Rush Hour", app.level_id == String(app.data.levels[0].id) and app.difficulty == "standard", app.level_id)
	check.ok("the course is the level system's LevelRun, on the menus' Progress", app.game.get("course") is LevelRun and (app.game.get("course") as LevelRun).progress == app.data.progress)
	check.ok("the menus are hidden during the run", not app.main_menu.is_visible_in_tree() and not app.level_select.is_visible_in_tree())
	check.ok("the mouse is captured for the run", app.mouse_captured)
	await lab.physics(3)
	check.ok("the world waits for the first input", game().state == Game.State.READY)
	await _run_for(40)
	check.ok("W starts the clock", game().state == Game.State.RUNNING and game().run_time > 0.0, "%.3f" % game().run_time)

func pause_and_resume() -> void:
	await lab.key(KEY_ESCAPE)
	check.ok("Esc opens the pause menu", app.pause_screen.is_visible_in_tree())
	check.ok("the run is paused", game().paused)
	check.ok("the mouse is given back", not app.mouse_captured)
	check.ok("Resume has the focus", lab.focused() == app.pause_screen.buttons.resume)
	_fits("pause menu", app.pause_screen)
	var t := game().run_time
	var p := game().player.global_position
	var v: Vehicle = game().traffic.vehicles[0]
	var vp := v.global_position
	await lab.physics(120)
	check.ok("the clock stops while paused", game().run_time == t, "%.4f -> %.4f" % [t, game().run_time])
	check.close("the player stays still while paused (m)", game().player.global_position.distance_to(p), 0.0, 0.001)
	check.close("traffic stays still while paused (m)", v.global_position.distance_to(vp), 0.0, 0.001)
	await lab.key_down(KEY_R)
	await lab.physics(2)
	await lab.key_up(KEY_R)
	check.ok("R does not restart the frozen run behind the menu", game().state == Game.State.RUNNING and game().run_time == t)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc again resumes", not app.pause_screen.is_visible_in_tree() and not game().paused)
	check.ok("the mouse is captured again", app.mouse_captured)
	await lab.physics(30)
	check.ok("the clock runs again", game().run_time > t)
	await lab.pad(JOY_BUTTON_START)
	check.ok("the gamepad's Start pauses", app.pause_screen.is_visible_in_tree() and game().paused)
	await lab.pad(JOY_BUTTON_B)
	check.ok("the gamepad's B resumes", not app.pause_screen.is_visible_in_tree() and not game().paused)

func pause_menu_restart() -> void:
	await lab.pad(JOY_BUTTON_START)
	await lab.pad(JOY_BUTTON_DPAD_DOWN)
	check.ok("D-pad down focuses Restart from checkpoint", lab.focused() == app.pause_screen.buttons.checkpoint)
	var attempts := game().attempts
	await lab.pad(JOY_BUTTON_A)
	check.ok("A restarts the attempt", game().attempts == attempts + 1, "%d -> %d" % [attempts, game().attempts])
	check.ok("the pause menu closes on the restart", not app.pause_screen.is_visible_in_tree() and not game().paused)
	check.ok("the mouse is captured after the restart", app.mouse_captured)
	await lab.physics(2)
	check.ok("the restarted world waits for the first input", game().state == Game.State.READY)

func failure_strip() -> void:
	await _run_for(20)
	var g := game()
	g.player.global_position += Vector3(0.0, -200.0, 0.0)      # teleport below the kill height
	check.ok("falling ends the attempt", await lab.until(func() -> bool: return g.state == Game.State.DEAD, 30))
	await lab.frames(1)
	check.ok("the failure strip shows at once", app.death_strip.is_visible_in_tree())
	check.ok("it says how far the attempt got", "of the way" in app.death_strip.line.text, app.death_strip.line.text)
	check.ok("it lists the checkpoint even before a personal record", "Best CP 1" in app.death_strip.detail.text, app.death_strip.detail.text)
	check.ok("it names the retry key", "R" in app.death_strip.detail.text, app.death_strip.detail.text)
	_fits("failure strip", app.death_strip)
	var attempts := g.attempts
	await lab.key(KEY_R)
	check.ok("R retries on the next frame", g.attempts == attempts + 1 and g.state == Game.State.READY)
	check.ok("the strip is gone on retry", not app.death_strip.is_visible_in_tree())
	var rec := app.data.record(app.level_id, "standard")
	check.ok("the failed attempt is counted in progress", int(rec.deaths) >= 1, str(rec.deaths))

func finish_and_results() -> void:
	app.data.progress.data.coins = 550
	await _finish_after(200)
	var r := app.results
	check.ok("a finish shows the results", await lab.until(func() -> bool: return r.is_visible_in_tree(), 30))
	check.ok("the mouse is given back on the results", not app.mouse_captured)
	await lab.frames(2)
	check.ok("Retry has the focus", lab.focused() == r.buttons.retry, str(lab.focused()))
	check.ok("the headline is the distance to the next star", " from " in r.headline.text or "star" in r.headline.text.to_lower(), r.headline.text)
	check.ok("a first finish says so", "First finish" in r.text(), r.text())
	check.ok("the five best beside the splits: this finish, the only one, marked NEW", r._top.visible and r.top_text().begins_with("1 ") and r.top_text().ends_with(" NEW") and not " | " in r.top_text(), r.top_text())
	var lit := r.stars.filter(func(s: UiIcon) -> bool: return s.lit).size()
	check.ok("at least one star is lit", lit >= 1, str(lit))
	var second := String(app.data.levels[1].name).to_upper()
	check.ok("next level is offered", not r.buttons.next.disabled and second in r.buttons.next.text, r.buttons.next.text)
	_fits("results", r)
	check.fact("results_first", r.text())
	check.ok("all badges, dare and rank shown", r._badges.get_child_count() == 6 and "RANK" in r.text() and "Checkpoint 1" in r.text(), r.text())
	await lab.click(r.buttons.shop)
	check.ok("shop opens over results", app.shop.is_open and not r.visible)
	await lab.click(app.shop.buttons.spring_heels)
	await lab.key(KEY_ESCAPE)
	check.ok("buy with the finish payout and return to retry", app.data.progress.owned().has("spring_heels")
		and r.visible and not app.shop.is_open and app.overlay.blocked and not app.mouse_captured and lab.focused() == r.buttons.retry)

	await lab.frames(40)
	var attempts := game().attempts
	await lab.key(KEY_ENTER)
	check.ok("Enter retries from the results", game().attempts == attempts + 1 and not r.is_visible_in_tree())
	check.ok("a retry from the results restarts the whole level", game().state == Game.State.READY and game().run_time == 0.0)
	check.ok("the mouse is captured again", app.mouse_captured)
	check.ok("retry uses the purchase", game().abilities.ability == "spring_heels")
	# A faster second finish: new best and splits against the best.
	await _finish_after(120)
	await lab.until(func() -> bool: return r.is_visible_in_tree(), 30)
	await lab.frames(2)
	check.ok("a faster finish shows NEW BEST TIME", "NEW BEST TIME" in _tags(r), _tags(r))
	var rows := r.top_text().split(" | ")
	check.ok("...first of the five best, marked NEW, the first finish second", rows.size() == 2 and rows[0].ends_with(" NEW") and not rows[1].ends_with("NEW")
		and app.data.record(app.level_id, "standard").top_times.size() == 2, r.top_text())
	check.ok("the finish split compares with the best", "Finish" in r.text() and "-" in r.text(), r.text())
	check.fact("results_second", r.text())
	attempts = game().attempts
	await lab.key(KEY_R)
	check.ok("R retries from the results", game().attempts == attempts + 1 and not r.is_visible_in_tree())

func results_next_and_back() -> void:
	await _finish_after(150)
	var r := app.results
	await lab.until(func() -> bool: return r.is_visible_in_tree(), 30)
	var second := String(app.data.levels[1].id)
	await lab.pad(JOY_BUTTON_Y)
	check.ok("Y goes to the next level", await lab.until(func() -> bool: return app.level_id == second and app.game != null and app.screen == "run"))
	await lab.physics(2)
	await _finish_after(150)
	await lab.until(func() -> bool: return r.is_visible_in_tree(), 30)
	await lab.click(r.buttons.menu)
	check.ok("clicking Levels goes to the level select", await lab.until(func() -> bool: return app.screen == "levels" and app.game == null))
	await lab.frames(2)
	check.ok("the level select has 1-2 focused", lab.focused() == app.level_select.cards[1], str(lab.focused()))
	var best := app.level_select.cards[1].get_child(0).get_node("Best") as Label
	check.ok("1-2's card shows its best time", best.text.begins_with("BEST"), best.text)
	await lab.key(KEY_LEFT)
	await lab.key(KEY_ENTER)
	await lab.until(func() -> bool: return app.screen == "setup")
	await lab.frames(2)
	await lab.pad(JOY_BUTTON_START)
	var first := String(app.data.levels[0].id)
	check.ok("Enter on the first level and the gamepad's Start in the run setup play it again", await lab.until(func() -> bool: return app.level_id == first and app.screen == "run"))

func pause_settings_and_quit() -> void:
	await lab.physics(2)
	await lab.key(KEY_ESCAPE)
	for i in 3:
		await lab.key(KEY_DOWN)
	check.ok("Down x3 reaches Settings in the pause menu", lab.focused() == app.pause_screen.buttons.settings)
	await lab.key(KEY_ENTER)
	check.ok("Settings opens over the paused run", app.settings_screen.is_visible_in_tree() and game().paused)
	await lab.key(KEY_RIGHT)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc returns to the pause menu, still paused", app.pause_screen.is_visible_in_tree() and not app.settings_screen.is_visible_in_tree() and game().paused)
	check.ok("focus is back on Settings", await lab.until(func() -> bool: return lab.focused() == app.pause_screen.buttons.settings))
	await lab.click(app.pause_screen.buttons.menu)
	check.ok("Quit to menu goes to the level select and ends the run", await lab.until(func() -> bool: return app.screen == "levels" and app.game == null))

## The pause menu's Tuning page and its Loadout button, in a level started
## from the menus.
func tuning_and_loadout_in_a_level() -> void:
	await lab.key(KEY_ENTER)                     # the focused card: its run setup
	await lab.until(func() -> bool: return app.screen == "setup")
	await lab.frames(2)
	await lab.key(KEY_ENTER)                     # START
	await lab.until(func() -> bool: return app.screen == "run" and app.game != null)
	await _run_for(10)
	await lab.key(KEY_ESCAPE)
	var ps := app.pause_screen
	check.ok("the pause menu has a LOADOUT button after Settings", app.shop != null and app.shop.pause_button != null and app.shop.pause_button.get_index() == (ps.buttons.settings as Button).get_index() + 1)
	_fits("pause menu with Loadout", ps)
	ps.buttons.tuning.grab_focus()
	await lab.frames(1)
	await lab.key(KEY_ENTER)
	var ss := app.settings_screen
	check.ok("Tuning opens the settings screen on its Tuning page over the paused level", ss.is_visible_in_tree() and ss.page == "tuning" and game().paused, ss.page)
	var slider: HSlider = ss.controls[SettingsScreen.TUNING + "run_speed"]
	slider.grab_focus()
	await lab.frames(2)
	var before := Tuning.shared().run_speed
	await lab.key(KEY_RIGHT)
	check.ok("Right on run speed changes the level's runner at once", Tuning.shared().run_speed > before and is_equal_approx(game().player.tuning.top_speed(0), Tuning.shared().run_speed), "%.2f -> %.2f" % [before, Tuning.shared().run_speed])
	await lab.key(KEY_ESCAPE)
	check.ok("Esc goes back to the pause menu, focus on Tuning", ps.is_visible_in_tree() and await lab.until(func() -> bool: return lab.focused() == ps.buttons.tuning))
	Tuning.shared().apply_preset(Tuning.DEFAULT)
	app.shop.pause_button.grab_focus()
	await lab.frames(1)
	await lab.key(KEY_ENTER)
	await lab.frames(3)
	check.ok("Loadout opens the loadout screen over the paused level", app.shop.is_open and game().paused and not ps.is_visible_in_tree())
	_fits("loadout over a level", app.shop._root)
	await lab.key(KEY_ESCAPE)
	await lab.frames(2)
	check.ok("Esc closes it back to the pause menu", not app.shop.is_open and ps.is_visible_in_tree())
	await lab.click(ps.buttons.menu)
	check.ok("Quit to menu ends the run, and its Loadout button goes with it", await lab.until(func() -> bool: return app.game == null and app.screen == "levels")
		and await lab.until(func() -> bool: return ps.find_children("*", "Button", true, false).all(func(b: Button) -> bool: return b.text != "LOADOUT"), 10))

## The First Run practice from the main menu: nothing is saved.
func practice() -> void:
	app.show_main()
	await lab.frames(2)
	await lab.click(app.main_menu.buttons.practice)
	check.ok("Practice starts the First Run track", await lab.until(func() -> bool: return app.screen == "run" and app.game != null and app.is_practice()) and String(game().course.get("id")) == "run")
	var saved := FileAccess.get_file_as_string(UiLab.PROGRESS_FILE)
	await _finish_after(60)
	var r := app.results
	check.ok("a practice finish shows the practice results: time only, no stars", await lab.until(func() -> bool: return r.is_visible_in_tree(), 30) and "Practice" in r.headline.text and r.stars.all(func(s: UiIcon) -> bool: return not s.visible), r.headline.text)
	check.ok("...and the save is not touched", FileAccess.get_file_as_string(UiLab.PROGRESS_FILE) == saved)
	_fits("practice results", r)
	await lab.key(KEY_ESCAPE)
	check.ok("Esc goes back to the main menu", await lab.until(func() -> bool: return app.screen == "main" and app.game == null))

# --- Helpers ----------------------------------------------------------------------

## Tap W (starts the clock when the run waits), then ride the start vehicle
## for `ticks` physics ticks without touching anything.
func _run_for(ticks: int) -> void:
	await lab.key_down(KEY_W)
	await lab.physics(3)
	await lab.key_up(KEY_W)
	await lab.physics(ticks)

## Run for `ticks`, then move the player over the finish line.
func _finish_after(ticks: int) -> void:
	await _run_for(ticks)
	var g := game()
	var course: Variant = g.get("course")
	var fs := float(course.finish_s) if course is Object else float(g.track.finish_s)
	g.player.global_position = g.road.frame(fs + 2.0).origin + Vector3.UP * 4.0
	g.player_s = fs - 0.5
	await lab.until(func() -> bool: return g.state == Game.State.FINISHED, 30)

func _tags(r: ResultsScreen) -> String:
	return " ".join(r._tags.get_children().map(func(t: Node) -> String: return (t.get_child(0) as Label).text))

func _fits(what: String, c: Control) -> void:
	var out := lab.outside_screen(c)
	check.ok("%s fits 1280x720" % what, out.is_empty(), ", ".join(out.slice(0, 4)))
	var cut := lab.clipped_labels(c)
	check.ok("%s: no text cut off" % what, cut.is_empty(), ", ".join(cut.slice(0, 4)))
