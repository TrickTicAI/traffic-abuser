## The whole loop through simulated input, on the real levels and a scratch
## Progress: main menu -> Levels -> level 1-1 -> run setup -> START -> the run
## -> the finish -> results (time, stars, score, coins) -> Next -> level 1-2
## running; then the level select shows 1-1 finished and a new start of the
## game reads the same save.
##
## FORCED FINISH: the runner is moved over the finish line (fact "shortcuts":
## "teleport"). This is UI coverage of the menus and the results only, not
## proof that a level is playable (the level bot, tests/level/test_bot, is).
## Every key press and screen is real. Nothing waits on a clock.
extends SceneTree

var check := Check.new("ui/loop")
var lab := UiLab.new()
var app: App

func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	app = await lab.start(self)
	check.fact("shortcuts", ["teleport: a forced finish, UI coverage only"])
	var first: Dictionary = app.data.levels[0]
	var second: Dictionary = app.data.levels[1]
	# Main menu: Down to Levels, Enter.
	check.ok("the game starts on the main menu", app.screen == "main" and lab.focused() == app.main_menu.buttons.continue)
	await lab.key(KEY_DOWN)
	await lab.key(KEY_ENTER)
	check.ok("Levels opens the level select", await lab.until(func() -> bool: return app.screen == "levels"))
	await lab.frames(2)
	check.ok("1-1 is focused on World 1", lab.focused() == app.level_select.cards[0] and app.level_select.card_ids[0] == String(first.id), str(lab.focused()))
	# Pick 1-1: its run setup.
	await lab.key(KEY_ENTER)
	check.ok("Enter on 1-1 opens its run setup", await lab.until(func() -> bool: return app.screen == "setup") and app.run_setup.level_id == String(first.id))
	await lab.frames(2)
	check.ok("START has the focus", lab.focused() == app.run_setup.start_button)
	await lab.key(KEY_ENTER)
	check.ok("Night Shift opens with a broadcast", app.broadcast.visible)
	await lab.key(KEY_ESCAPE)
	check.ok("START plays 1-1 on Rush Hour", await lab.until(func() -> bool: return app.screen == "run" and app.game != null) and app.level_id == String(first.id) and app.difficulty == "standard")
	var g: Game = app.game
	check.ok("the level is the level system's, built from its script", g.course is LevelRun and String((g.course as LevelRun).id) == String(first.id))
	await lab.physics(3)
	check.ok("the world waits for the first input", g.state == Game.State.READY)
	await lab.key_down(KEY_W)
	await lab.physics(3)
	await lab.key_up(KEY_W)
	await lab.physics(60)
	check.ok("W starts the clock", g.state == Game.State.RUNNING and g.run_time > 0.0)
	# Forced finish (UI coverage only).
	var fs := float(g.course.get("finish_s"))
	g.player.global_position = g.road.frame(fs + 2.0).origin + Vector3.UP * 4.0
	g.player_s = fs - 0.5
	check.ok("the finish ends the attempt", await lab.until(func() -> bool: return g.state == Game.State.FINISHED, 30))
	var r := app.results
	check.ok("the results show", await lab.until(func() -> bool: return r.is_visible_in_tree(), 30))
	await lab.frames(2)
	var text := r.text()
	check.fact("results", text)
	check.ok("results: the level, the time, at least one star", String(first.name).to_upper() in text and Ui.time_text(g.run_time) in text and r.stars.any(func(s: UiIcon) -> bool: return s.lit), text)
	check.ok("results: the score and the coins line", "pts" in text and ("COINS 0 / %d" % int(first.coins)) in text, text)
	check.ok("results: Next names 1-2", not r.buttons.next.disabled and String(second.name).to_upper() in r.buttons.next.text, r.buttons.next.text)
	var rec := app.data.record(String(first.id), "standard")
	check.ok("the finish is in the save: finished, stars, best time, coins for the first star", bool(rec.finished) and int(rec.stars) >= 1 and float(rec.best_time) > 0.0 and app.data.coins() >= 50, "%s coins %d" % [str(rec), app.data.coins()])
	# Next.
	await lab.key(KEY_N)
	check.ok("N plays 1-2", await lab.until(func() -> bool: return app.level_id == String(second.id) and app.game != null and app.screen == "run" and app.game.course is LevelRun))
	await lab.physics(3)
	check.ok("1-2 waits for its first input", (app.game as Game).state == Game.State.READY)
	# Back to the levels: 1-1 shows its result.
	await lab.key(KEY_ESCAPE)
	app.pause_screen.buttons.menu.grab_focus()
	await lab.frames(1)
	await lab.key(KEY_ENTER)
	check.ok("Quit to menu shows the level select", await lab.until(func() -> bool: return app.screen == "levels" and app.game == null))
	await lab.frames(2)
	var best := app.level_select.cards[0].get_child(0).get_node("Best") as Label
	check.ok("1-1's card shows its best time", best.text.begins_with("BEST"), best.text)
	await lab.stop()
	# A new start of the game reads the same save.
	app = await lab.start(self)
	check.ok("after a restart of the game: 1-1 is finished and Continue names 1-2", app.data.stars(String(first.id)) >= 1 and String(second.name).to_upper() in app.main_menu.buttons.continue.text, app.main_menu.buttons.continue.text)
	check.ok("menu has music and port ambience", Audio.shared().music.state == "calm" and Audio.shared().is_held("port"))
	# Force Last Exit's results to cover the card, not its playability.
	var last: Dictionary = app.data.find("w1-08-last-exit")
	await app.start_run(String(last.id), "standard")
	g = app.game
	await lab.key_down(KEY_W)
	await lab.physics(3)
	await lab.key_up(KEY_W)
	fs = float(g.course.get("finish_s"))
	g.player.global_position = g.road.frame(fs + 2.0).origin + Vector3.UP * 8.0
	g.player_s = fs - 0.5
	check.ok("forced Last Exit finish opens its card ahead of results",
		await lab.until(func() -> bool: return app.broadcast.visible, 30) and not app.results.visible)
	var narrator := g.feel.audio.narrator
	narrator.manual = true
	for i in 80:
		narrator.advance(0.1)
		if String(narrator.current.get("id", "")) == Broadcast.CLOSE:
			break
	check.ok("closing card narrates on the Voice channel", String(narrator.current.get("id", "")) == Broadcast.CLOSE)
	narrator.advance(31.0)
	check.ok("the end of the broadcast reveals results", not app.broadcast.visible and app.results.visible)
	await lab.stop()
	check.finish(self)
