## The test-only menu bot (App.menu_bot, TA_MENU_BOT) that the browser
## campaign check and the Windows run use: the menus are driven by keys, the
## runner bot plays 1-1 Clock In to the finish through the real input path,
## the run is labelled automated, a TA_RUN line names the finish and the
## results screen offers the next level. Without the setting no bot plays.
## AUTOMATED: the bot plays; every check counts frames or reads state.
extends SceneTree

const RUN_LIMIT := 60 * 240            # frames the bot may take to finish 1-1

var check := Check.new("ui/menu_bot")
var lab := UiLab.new()
var app: App

func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	OS.set_environment("TA_MENU_BOT", "runner")
	app = await lab.start(self)
	check.fact("automated", "runner bot through the menus")
	check.ok("the menu bot is read from TA_MENU_BOT", app.menu_bot == "runner")
	await lab.key(KEY_ENTER)
	check.ok("Enter on Continue opens the run setup", await lab.until(func() -> bool: return app.screen == "setup"))
	await lab.key(KEY_ENTER)
	await lab.until(func() -> bool: return app.broadcast.visible, 60)
	if app.broadcast.visible:
		await lab.pad(JOY_BUTTON_A)          # skip the opening card
	check.ok("the level starts", await lab.until(func() -> bool: return app.screen == "run" and app.game != null and not app.is_loading(), 6000))
	check.ok("the bot plays it", await lab.until(func() -> bool: return app.game.get("bot") != null, 120))
	check.ok("the run is labelled automated", bool(app.game.get("automated")))
	check.ok("it retries until the finish (no restart limit, a stall retries)", bool(app.game.get("bot").get("persist")))
	check.ok("the bot finishes 1-1 and the results show", await lab.until(func() -> bool: return app.results.is_visible_in_tree(), RUN_LIMIT))
	check.ok("the results offer the next level", app.results.buttons.next.visible)
	# A checkpoint retry must not replay the same death: each one varies.
	var bot: Node = app.game.get("bot")
	var seed_before := int(bot.get("_seed"))
	bot.set("_restarts", 1)
	bot.call("_vary")
	var safe_line := String(bot.get("profile")) == LevelBot.SAFE
	bot.set("_restarts", 2)
	bot.call("_vary")
	check.ok("each retry plays differently: a new seed, the safe line every other try",
		safe_line and String(bot.get("profile")) == LevelBot.FAST and int(bot.get("_seed")) != seed_before)
	await lab.stop()
	OS.set_environment("TA_MENU_BOT", "")
	check.finish(self)
