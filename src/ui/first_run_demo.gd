## --first-run-demo: a new player's way into the game, played by a bot's
## hands on one device, for a film of the exported build (tools/record.sh;
## TA_RECORD_GAME for the export). On fresh scratch files (settings, progress,
## the movement numbers: nothing of a real player's is read or written) it
## starts at the first-run screen, moves through its rows to CONTINUE and
## presses it, presses CONTINUE on the main menu and START on the run setup,
## lets level 1-1's opening broadcast play, and then the level's bot plays 1-1
## through that device's events (BotInput) with the teaching prompts on, so
## the film shows the first-run screen and the prompts in that device's
## bindings. The run is labelled AUTOMATED RUN on the HUD and in the result.
## When the level is finished (or the bot stops, or LIMIT seconds pass) it
## prints `TA_RESULT {json}` and quits.
##
## Arguments (after --): --first-run-demo [--input=pad|kbm] [--pad-device=N]
## [--seed=N]; --quit-on-end and --seconds=N are accepted for tools/record.sh
## (the demo ends on its own).
class_name FirstRunDemo
extends Node

const SETTINGS_FILE := "user://first-run-demo-settings.cfg"
const PROGRESS_FILE := "user://first-run-demo-progress.json"
const TUNING_FILE := "user://first-run-demo-tuning.cfg"
const LIMIT := 150.0                  # game seconds from boot to the end of the level
const STEP := 0.4                     # seconds between two menu presses
const READ := 1.6                     # seconds a screen is shown before it is answered

var app: App
var input: BotInput
var bot: LevelBot = null
var steps: Array[String] = []         # the screens reached, in order
var _clock := 0.0
var _ending := false

static func asked() -> bool:
	return "--first-run-demo" in OS.get_cmdline_user_args()

## A new player's files: none of them exists yet.
static func fresh_files() -> void:
	for f: String in [SETTINGS_FILE, PROGRESS_FILE, TUNING_FILE]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	GameSettings.path = SETTINGS_FILE
	GameSettings.drop_shared()
	App.progress_path = PROGRESS_FILE
	Tuning.path = TUNING_FILE
	Tuning.drop_shared()

func _init() -> void:
	name = "FirstRunDemo"
	process_mode = Node.PROCESS_MODE_ALWAYS

func start(p_app: App) -> void:
	app = p_app
	var args := Game._args()
	input = BotInput.new(String(args.get("input", BotInput.PAD)), int(args.get("pad-device", "1")))
	_play.call_deferred(int(args.get("seed", "1")))

func _process(dt: float) -> void:
	_clock += dt
	if _clock > LIMIT and not _ending:
		_end("time limit of %d s reached on screen %s" % [int(LIMIT), app.screen])

func _play(seed_value: int) -> void:
	# The first-run screen.
	if not await _until(func() -> bool: return app.screen == "first_run"):
		return
	_step("first_run")
	await _wait(READ)
	for i in 12:
		if app.first_run.continue_button.has_focus():
			break
		await _press("ui_down")
	await _press("ui_accept")
	# The main menu: CONTINUE (1-1 on a new save).
	if not await _until(func() -> bool: return app.screen == "main"):
		return
	_step("main")
	await _wait(READ)
	await _press("ui_accept")
	# The run setup: START.
	if not await _until(func() -> bool: return app.screen == "setup"):
		return
	_step("setup:" + app.level_id)
	await _wait(READ)
	if input.mode == BotInput.PAD:
		await _button("pause")             # the gamepad's Start starts from the run setup
	else:
		await _press("ui_accept")          # START has the focus
	# The opening broadcast plays, the level loads.
	if not await _until(func() -> bool: return app.screen == "run" and app.game != null, LIMIT):
		return
	_step("run")
	var game := app.game as Game
	game.teach.forced = true
	game.teach.settings = app.settings     # the scratch settings: the prompts show once, as for a new player
	bot = LevelBotRun.make_bot(game, seed_value, LevelBot.FAST)
	bot.input = input
	await _until(func() -> bool: return game.state == Game.State.FINISHED or bot.stopped, LIMIT)
	_step("finished" if game.state == Game.State.FINISHED else "stopped")
	await _wait(3.0)                       # the results screen, for the film
	_end("")

func _step(what: String) -> void:
	steps.append(what)
	print("TA_DEMO %s at %.1f s" % [what, _clock])

## Press a menu action on the device (its first binding there), then let go.
func _press(action: String) -> void:
	var code := _menu_code(action)
	_send(code, true)
	await _wait(0.1)
	_send(code, false)
	await _wait(STEP)

## Press a game action's button (BotInput's binding on the device).
func _button(action: String) -> void:
	input.hold(action, true)
	await _wait(0.1)
	input.hold(action, false)
	await _wait(STEP)

func _menu_code(action: String) -> String:
	var keys := {"ui_down": KEY_DOWN, "ui_up": KEY_UP, "ui_accept": KEY_ENTER, "ui_cancel": KEY_ESCAPE}
	var pads := {"ui_down": JOY_BUTTON_DPAD_DOWN, "ui_up": JOY_BUTTON_DPAD_UP, "ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}
	return ("padb:%d" % pads[action]) if input.mode == BotInput.PAD else ("key:%d" % keys[action])

func _send(code: String, on: bool) -> void:
	var ev := Bindings.event_from(code)
	if ev is InputEventKey:
		(ev as InputEventKey).keycode = (ev as InputEventKey).physical_keycode
		(ev as InputEventKey).pressed = on
		input.sent.key += 1
	elif ev is InputEventJoypadButton:
		ev.device = input.device
		(ev as InputEventJoypadButton).pressed = on
		input.sent.pad_button += 1
	Input.parse_input_event(ev)

## Wait `seconds` of game time (frames' deltas: a film's fixed frames, or a test's).
func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()

## Wait until `cond` holds, `limit` game seconds at most; on a timeout the demo ends as failed.
func _until(cond: Callable, limit := 20.0) -> bool:
	var t := 0.0
	while not cond.call():
		if _ending:
			return false
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > limit:
			_end("waited %d s for the next screen on %s" % [int(limit), app.screen])
			return false
	return true

func result() -> Dictionary:
	var game := app.game as Game if app.game is Game else null
	return {"demo": "first_run", "automated": true, "input": input.mode, "device": input.device, "steps": steps,
		"finished": steps.has("finished"), "sent": input.sent,
		"first_run_done": app.settings.first_run_done, "difficulty": app.settings.difficulty, "quality": app.settings.look_quality,
		"teach": game.teach.log if game != null else [], "taught": app.settings.taught,
		"bot": bot.result() if bot != null and is_instance_valid(bot) and game != null and game.course is LevelRun else {}}

func _end(why: String) -> void:
	if _ending:
		return
	_ending = true
	var r := result()
	if why != "":
		r.failed = why
	print("TA_RESULT " + JSON.stringify(r))
	if bot != null and is_instance_valid(bot):
		bot.release_all()
	if why == "" and app.game is Game:
		(app.game as Game).call("_quit")      # lets the sound go before quitting (Game._quit)
	else:
		get_tree().quit(0 if why == "" else 1)
