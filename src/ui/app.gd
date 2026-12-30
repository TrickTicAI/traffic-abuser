## The game's front end and its main scene (project.godot run/main_scene):
## main menu, world and level select, the run setup (difficulty, loadout and
## shop), settings, and around a run the pause menu, the results screen and the
## failure strip. A run is the core's Game scene (main.tscn), created when a
## level is started and freed on the way back.
##
## The flow: main menu -> level select -> run setup -> the level -> results ->
## next level, retry or the level select. Continue goes straight to the run
## setup of the level to play next. Practice plays the First Run track, which
## has no stars and saves nothing.
##
## Started as the main scene with any user argument after `--` except --menus
## and --first-run-demo (--track, --level, --bot, --preset, --sound-review,
## --shop, --look, ...), App puts Game in its place as the scene, so tests,
## bots, recordings and the build checks start a run exactly as when Game was
## the main scene.
##
## The first start of the game shows the first-run screen (FirstRunScreen:
## look speed, quality, difficulty) before the main menu, once (first_run_due).
## --first-run-demo plays the way in on fresh scratch files with a bot's hands
## on a device (FirstRunDemo): the first-run screen, the main menu, the run
## setup and level 1-1 with its teaching prompts, for a film.
##
## Levels and progress are the level system's (LevelList, Progress): one
## Progress for the menus, the shop and the run, saved to user://progress.json.
## The course of a level (LevelRun) records each finish and emits
## run_recorded(run, result), which the results screen shows.
class_name App
extends Node

const GAME_SCENE := "res://main.tscn"
const PRACTICE := "practice"           # level_id of the First Run practice track
const PRACTICE_TRACK := "run"
const PRACTICE_TIP := "Practice: nothing is saved. Jump again in the air for a double jump; at a truck's side, jump to wall kick."

## Tests point this at a scratch file before App is ready.
static var progress_path := ""
## "show" or "skip" the first-run screen whatever the settings say; "" decides
## by first_run_due() (tests that test the screen set "show").
static var first_run_mode := ""
## The settings file the first-run rule applies to (the player's own), and
## whether it may show without a window: tests point these at their scratch
## file to try the rule itself.
static var first_run_file := GameSettings.PATH
static var first_run_headless := false

var settings: GameSettings
var data: UiData
var game: Node = null
var screen := ""                       # "main", "levels", "setup", "settings", "run"
var level_id := ""
var difficulty := "standard"
var challenge := {}
var career: CareerScreen
var _toast: Label
var _popup: Tween
var _awards: Array = []
var main_menu: MainMenu
var first_run: FirstRunScreen
var demo: Node = null                  # FirstRunDemo with --first-run-demo
var _web_choice := ""                   # the web page's menu choice, taken after a first-run screen
var level_select: LevelSelect
var run_setup: RunSetup
var settings_screen: SettingsScreen
var pause_screen: PauseScreen
var results: ResultsScreen
var infinite_results: InfiniteResults
var death_strip: DeathStrip
var shop: ShopScreen = null            # the loadout screen of the run in play (LOADOUT in the pause menu)
var direct := false                    # started with run flags: Game replaces App
var overlay: RunOverlay                # pause menu and settings over a run
var loading_screen: LoadingScreen      # up while a level is built (LevelLoader)
var loader: LevelLoader
var mouse_captured: bool:              # what the menus asked of the mouse (headless runs have none)
	get:
		return Ui.mouse_captured

var broadcast: Broadcast
var _menu_audio: Audio
var _opened := {}

var _menu_layer: CanvasLayer
var _loading_layer: CanvasLayer
var _run_layer: CanvasLayer
var _settings_layer: CanvasLayer
var _settings_from := ""
var _setup_from := "levels"            # where the run setup's Back goes: "levels" or "main"
var _before := {}                      # this level's saved record when the attempt began
var _coins_before := 0
var _deaths_this_level := 0
## A test's bot for the levels the menus start (TA_MENU_BOT, or the browser
## test page's window.trafficTestBot): the menus stay the player's, the bot
## plays each attempt through the real input path and the run is labelled
## automated. Empty for every player.
var menu_bot := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if get_tree().current_scene == self and has_run_flags():
		direct = true
		screen = "run"
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	var began := Time.get_ticks_usec()
	if FirstRunDemo.asked():
		FirstRunDemo.fresh_files()           # before anything loads: a new player's files
	var answered_before := _settings_file_predates_first_run()
	settings = GameSettings.shared()
	if answered_before and not settings.first_run_done:
		settings.set_value("first_run_done", true)
	difficulty = settings.difficulty
	settings.apply_audio()
	settings.apply_display(get_tree())
	settings.changed.connect(_on_settings_changed)
	Controls.install()
	Bindings.setup(settings)
	Ui.install_menu_inputs()
	InputGlyphs.watch(get_tree())
	data = UiData.open(progress_path)
	menu_bot = OS.get_environment("TA_MENU_BOT")
	if OS.has_feature("web") and menu_bot == "":
		menu_bot = str(JavaScriptBridge.eval("String(window.trafficTestBot || '')", true))
	_build()
	get_viewport().gui_focus_changed.connect(_focus_sound)
	get_tree().node_added.connect(_wire_control)
	for control in find_children("*", "Control", true, false):
		_wire_control(control)
	if FirstRunDemo.asked():
		demo = FirstRunDemo.new()
		add_child(demo)
		demo.call("start", self)
	if first_run_due():
		show_first_run()
	else:
		show_main()
	if OS.has_feature("web") or OS.has_environment("TA_LOAD_TIMES"):
		_report_menu_drawn(began)
	if OS.has_feature("web"):
		# The page's own menu choice; a first-run screen comes first and the
		# choice is taken when it closes.
		_web_choice = str(JavaScriptBridge.eval("window.takeTrafficMenuChoice?.() || ''", true))
		if screen == "main":
			_take_web_choice()

func _take_web_choice() -> void:
	var choice := _web_choice
	_web_choice = ""
	if main_menu.buttons.has(choice) and main_menu.buttons[choice].visible:
		(main_menu.buttons[choice] as Button).pressed.emit()

## On the web or with TA_LOAD_TIMES set: when the main menu was first drawn, in milliseconds
## since the engine started, how long App took to make it, what its
## Continue button and star line say and the build list it read
## (UiData.BUILD_LIST; the release checks reads them).
func _report_menu_drawn(began: int) -> void:
	var built := Time.get_ticks_usec()
	await loader.drawn()
	print("TA_LOAD " + JSON.stringify({"what": "main_menu", "drawn_ms": Time.get_ticks_msec(), "app_ready_ms": snappedf(float(built - began) / 1000.0, 0.1),
		"app_ready_started_ms": snappedf(float(began) / 1000.0, 0.1),
		"continue": String(main_menu.buttons.continue.text) if main_menu.buttons.continue.visible else "", "stars": main_menu._stars.text,
		"build_list": Array(data.build_ids)}))
	# TA_LOAD_TIMES=quit: leave once the menu is drawn (a release build only
	# writes its output out at exit, so a check reads it after a clean quit).
	if OS.get_environment("TA_LOAD_TIMES") == "quit":
		get_tree().quit()

## Any user argument but --menus asks for a run on its own (and the
## arguments of --first-run-demo, which plays from the menus).
static func has_run_flags() -> bool:
	if FirstRunDemo.asked():
		return false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a != "--menus":
			return true
	return false

## Whether the first-run screen shows now: its settings flag is not set, on
## the player's own settings file, with a window (a headless start, a test on
## scratch files and every command-line run skip it). first_run_mode overrides.
func first_run_due() -> bool:
	if first_run_mode != "":
		return first_run_mode == "show"
	if demo != null:
		return true
	return not settings.first_run_done and GameSettings.path == first_run_file and (DisplayServer.get_name() != "headless" or first_run_headless)

## A settings file written before the first-run screen existed (it has no
## first_run_done): that player has set the game up already.
static func _settings_file_predates_first_run() -> bool:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(GameSettings.path) or cfg.load(GameSettings.path) != OK:
		return false
	return not cfg.has_section_key("game", "first_run_done")

func _build() -> void:
	_run_layer = _layer(15, "RunUi")
	_menu_layer = _layer(20, "Menus")
	_settings_layer = _layer(30, "Settings")
	_loading_layer = _layer(40, "Loading")
	loading_screen = LoadingScreen.new()
	_loading_layer.add_child(loading_screen)
	broadcast = Broadcast.new()
	_loading_layer.add_child(broadcast)
	loader = LevelLoader.new(get_tree(), loading_screen)
	_toast = Ui.label("", 18, Ui.GOLD, true)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 98
	_toast.add_theme_stylebox_override("normal", Ui.box(Ui.NIGHT, Ui.GOLD, 1))
	_toast.hide()
	_layer(18, "Awards").add_child(_toast)
	data.progress.career_news.connect(_show_titles)
	career = CareerScreen.new()
	career.back.connect(show_main)
	_menu_layer.add_child(career)
	first_run = FirstRunScreen.new()
	first_run.visible = false
	first_run.setup(settings)
	first_run.done.connect(_first_run_done)
	_menu_layer.add_child(first_run)
	main_menu = MainMenu.new()
	main_menu.dispatch.daily.connect(_daily)
	main_menu.dispatch.career.connect(_career)
	main_menu.continue_run.connect(func(id: String) -> void: show_setup(id, difficulty, "main"))
	main_menu.levels.connect(show_levels)
	main_menu.practice.connect(start_practice)
	main_menu.infinite.connect(start_infinite)
	main_menu.settings.connect(open_settings.bind("main"))
	main_menu.quit.connect(func() -> void: get_tree().quit())
	_menu_layer.add_child(main_menu)
	level_select = LevelSelect.new()
	level_select.picked.connect(func(id: String, d: String) -> void: show_setup(id, d, "levels"))
	level_select.back.connect(show_main)
	_menu_layer.add_child(level_select)
	run_setup = RunSetup.new()
	run_setup.visible = false
	run_setup.start.connect(func(id: String, d: String) -> void:
		var mode := run_setup.mode
		start_run(id, d, {} if mode == "" else {"mode": mode}))
	run_setup.back.connect(_setup_back)
	_menu_layer.add_child(run_setup)
	settings_screen = SettingsScreen.new()
	_settings_layer.add_child(settings_screen)
	settings_screen.setup(settings)
	settings_screen.closed.connect(close_settings)
	death_strip = DeathStrip.new()
	_run_layer.add_child(death_strip)
	results = ResultsScreen.new()
	results.retry.connect(retry)
	results.shop.connect(func() -> void:
		results.hide()
		shop.open())
	results.next_level.connect(next_level)
	results.menu.connect(quit_to_levels)
	_run_layer.add_child(results)
	infinite_results = InfiniteResults.new()
	infinite_results.retry.connect(retry)
	infinite_results.menu.connect(quit_to_levels)
	_run_layer.add_child(infinite_results)
	pause_screen = PauseScreen.new()
	pause_screen.visible = false
	_run_layer.add_child(pause_screen)
	overlay = RunOverlay.new()
	overlay.name = "RunOverlay"
	add_child(overlay)
	overlay.setup(settings, pause_screen, settings_screen, false)
	overlay.settings_requested.connect(open_settings.bind("pause"))
	overlay.quit_requested.connect(quit_to_levels)
	if OS.has_feature("web"):
		SlowNotice.attach(self, _run_layer)

func _layer(n: int, layer_name: String) -> CanvasLayer:
	var l := CanvasLayer.new()
	l.layer = n
	l.name = layer_name
	add_child(l)
	return l

# --- Menus ------------------------------------------------------------------------

# The menu has its own short-lived mixer. Remove it before Game creates
# its own, since ducking, filtering and Audio.shared() are global.
func _menu_sound() -> void:
	if _menu_audio != null:
		return
	_menu_audio = Audio.new()
	add_child(_menu_audio)
	_menu_audio.narrator.settings = settings
	_menu_audio.music.calm()
	_menu_audio.hold("port", "amb_w1_port", {"fade_in": 0.6})

func _wire_control(n: Node) -> void:
	if not (n is BaseButton or n is Slider) or not is_ancestor_of(n):
		return
	if n is BaseButton and not n.button_down.is_connected(_button_sound):
		n.button_down.connect(_button_sound.bind(n))
	elif n is Slider and not n.value_changed.is_connected(_slider_sound):
		n.value_changed.connect(_slider_sound.bind(n))

func _button_sound(button: BaseButton) -> void:
	var a := Audio.shared()
	if a == null:
		return
	var title := (button as Button).text.to_upper() if button is Button else ""
	var cue := "ui_toggle" if button.toggle_mode else "ui_select"
	if title.contains("BACK") or title.contains("QUIT"):
		cue = "ui_back"
	elif title.begins_with("BUY"):
		cue = "ui_purchase"
	elif title.begins_with("EQUIP"):
		cue = "ui_equip"
	a.play(cue)

func _slider_sound(_value: float, slider: Slider) -> void:
	if slider.has_focus() and Audio.shared() != null:
		Audio.shared().play("ui_slider", {"pitch": 0.8 + slider.ratio * 0.4})

func _focus_sound(control: Control) -> void:
	if control is BaseButton and is_ancestor_of(control) and Audio.shared() != null:
		Audio.shared().play("ui_move")

func _show_only(c: Control) -> void:
	_menu_sound()
	_menu_layer.visible = true
	for m: Control in [first_run, main_menu, level_select, run_setup, career]:
		m.visible = m == c

func _show_titles(titles: Array) -> void:
	if _popup != null:
		_popup.kill()
	if not _toast.visible:
		_awards.clear()
	_awards.append_array(titles)
	_toast.text = "   CAREER   /   " + "   +   ".join(_awards).to_upper() + "   "
	_toast.modulate.a = 1.0
	_toast.show()
	_popup = create_tween()
	_popup.tween_interval(2.7)
	_popup.tween_property(_toast, "modulate:a", 0.0, 0.35)
	_popup.tween_callback(_toast.hide)

func _career() -> void:
	screen = "career"
	_show_only(career)
	career.open(data.progress)

func _daily() -> void:
	var spec := Challenge.daily(data.levels, Challenge.today())
	if not spec.is_empty():
		start_run(spec.level, "standard", spec)

## The first-run screen (once, before the main menu).
func show_first_run() -> void:
	screen = "first_run"
	_show_only(first_run)
	settings_screen.visible = false
	first_run.open()
	_mouse(false)

func _first_run_done() -> void:
	difficulty = settings.difficulty
	show_main()
	if _web_choice != "":
		_take_web_choice()

func show_main() -> void:
	screen = "main"
	_show_only(main_menu)
	settings_screen.visible = false
	main_menu.refresh(data)
	main_menu.focus_default()
	_mouse(false)

func show_levels(focus_id := "") -> void:
	screen = "levels"
	_show_only(level_select)
	var id := focus_id if focus_id != "" else level_id
	level_select.refresh(data, id if id != PRACTICE else "", difficulty)
	_mouse(false)

## The run setup of a level: difficulty, loadout and shop, START.
func show_setup(id: String, p_difficulty: String, from := "levels") -> void:
	var e := data.find(id)
	if not data.level_open(e) or not data.difficulty_open(p_difficulty):
		return
	level_id = id
	difficulty = p_difficulty
	_setup_from = from
	screen = "setup"
	_show_only(run_setup)
	run_setup.open(data, id, p_difficulty)
	_mouse(false)

func _setup_back() -> void:
	difficulty = run_setup.difficulty
	if _setup_from == "main":
		show_main()
	else:
		show_levels(run_setup.level_id)

func open_settings(from: String) -> void:
	_settings_from = from
	settings_screen.visible = true
	if from == "main":
		main_menu.visible = false
	else:
		pause_screen.visible = false
	screen = "settings"
	settings_screen.open_default()

func close_settings() -> void:
	settings_screen.visible = false
	if _settings_from == "pause" and game != null:
		screen = "run"
		overlay.settings_closed()
	else:
		show_main()
		Ui.focus_later(main_menu.buttons.settings)

func _on_settings_changed() -> void:
	settings.apply_audio()
	settings.apply_display(get_tree())

# --- Runs -------------------------------------------------------------------------

## Leave the menus and play a level on a difficulty. The loading screen is up
## at once; the level is built behind it over the next frames (LevelLoader) and
## `screen` reads "run" once it is shown.
func start_run(id: String, p_difficulty: String, spec := {}) -> void:
	var e := data.find(id)
	if e.is_empty() or e.has("problems") or not data.difficulty_open(p_difficulty):
		return
	if spec.has("day"):
		if spec != Challenge.daily(data.levels, spec.day) or id != spec.level or p_difficulty != "standard":
			return
	elif not data.level_open(e) or (not spec.is_empty() and not Challenge.unlocked(data.progress)):
		return
	challenge = spec
	difficulty = p_difficulty
	var code := "%d-%d" % [int(e.world), int(e.index)]
	var hint := Challenge.directions(e.get("idea", ""), challenge.get("mode", ""))
	var token := _begin_loading(id, code, String(e.name), hint)
	var desert := int(e.world) == 2
	if desert and OS.has_feature("web_road"):
		JavaScriptBridge.eval("window.requestTrafficPack('desert')", true)
	if code in ["1-1", "2-1"] and not _opened.has(code):
		_opened[code] = true
		_menu_sound()
		if OS.has_feature("web_road") and id == LevelLoader.START_LEVEL:
			loader.prepare_start.call_deferred(token, broadcast)
		await broadcast.present(_menu_audio, Broadcast.DRY_OPEN if code == "2-1" else Broadcast.OPEN, settings)
		if not loader.live(token):
			return
	if not await loader.await_road(token, desert, id, difficulty):
		return
	await loader.drawn()
	if not loader.live(token):
		return
	loader.timed("game", _begin_game.bind(id))
	overlay.title = "%s  %s" % [code, String(e.name)]
	overlay.difficulty_title = UiData.difficulty_title(difficulty) if challenge.is_empty() else Challenge.title(challenge)
	if not await loader.build(token, game.level_steps(String(e.path), difficulty)):
		return
	var course: Object = game.get("course")
	course.connect("run_recorded", _on_run_recorded)
	# One Progress for the menus, the shop and the run, so none reads a stale
	# copy (LevelRun reads its `progress` when it records).
	course.set("progress", data.progress)
	await _show_level(token)

## The First Run track, for practice: no stars, no coins, nothing saved.
func start_practice() -> void:
	challenge = {}
	difficulty = "standard"
	var token := _begin_loading(PRACTICE, "PRACTICE", "First Run", PRACTICE_TIP)
	if not await loader.await_road(token):
		return
	await loader.drawn()
	if not loader.live(token):
		return
	loader.timed("game", _begin_game.bind(PRACTICE))
	overlay.title = "PRACTICE  First Run"
	overlay.difficulty_title = ""
	if not await loader.build(token, game.track_steps(PRACTICE_TRACK)):
		return
	await _show_level(token)

func start_infinite(mode: String) -> void:
	challenge = {}
	var token := _begin_loading(mode, "ONE LIFE", mode.capitalize(), "Avoid the red circle. Jump before your truck leaves the road.")
	var kits := InfinitePlan.unlocked(data)
	if not await loader.await_road(token, 2 in kits):
		return
	await loader.drawn()
	if not loader.live(token):
		return
	loader.timed("game", _begin_game.bind(mode))
	overlay.title = mode.capitalize()
	overlay.difficulty_title = "One life"
	var run := InfiniteRun.new(mode, randi(), kits)
	if not await loader.build(token, game.course_steps(run)):
		return
	await _show_level(token)

func is_practice() -> bool:
	return level_id == PRACTICE

## True from START until the level is on screen.
func is_loading() -> bool:
	return screen == "loading"

func _input(event: InputEvent) -> void:
	if not OS.has_feature("web") or not is_loading() or broadcast.visible:
		return
	if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		quit_to_levels()
		print("TA_LOAD " + JSON.stringify({"what": "cancelled", "screen": screen, "completed": loader.stages.keys()}))

## The loading screen goes up now, over everything, and the old run (if any) goes.
func _begin_loading(id: String, code: String, title: String, line: String) -> int:
	if game != null:
		_free_game()
	level_id = id
	_menu_layer.visible = false
	settings_screen.visible = false
	_hide_run_ui()
	screen = "loading"
	_mouse(false)
	var token := loader.begin(code, title, line)
	if OS.has_feature("web"):
		loading_screen.status.text = "BUILDING THE LEVEL     ·     ESC  BACK"
	return token

## Show the built level a few materials at a time behind the screen, then take
## the screen away: from here the first input starts the run.
func _show_level(token: int) -> void:
	if not await loader.warm(token, game):
		return
	if not loader.live(token) or game == null:
		return
	loader.finish()
	screen = "run"
	overlay.blocked = false
	game.finish_loading()

## The movement numbers changed since the level was built: build it again
## behind the loading screen (Game.rebuild).
func _rebuild_level(_path: String, _difficulty: String) -> void:
	if not is_practice():
		start_run.call_deferred(level_id, difficulty, challenge)       # after the pause menu has finished its restart

func _begin_game(id: String) -> void:
	if _menu_audio != null:
		_menu_audio.stop_all()
		remove_child(_menu_audio)
		_menu_audio.queue_free()
		_menu_audio = null
	if game != null:
		_free_game()
	level_id = id
	_deaths_this_level = 0
	_menu_layer.visible = false
	_hide_run_ui()
	game = (load(GAME_SCENE) as PackedScene).instantiate()
	game.set("hosted", true)
	game.set("challenge", challenge)
	game.set("loading", true)                 # held still until the loading screen goes (LevelLoader)
	game.set("rebuild", _rebuild_level)
	game.set("progress", data.progress)       # the loadout a run plays with, and the shop's save
	game.attempt_ready.connect(_on_attempt_ready)
	game.attempt_ended.connect(_on_attempt_ended)
	game.finished.connect(_on_finished)
	add_child(game)
	move_child(game, 0)
	overlay.follow(game)
	overlay._take_over_pause()
	overlay.best = INF
	overlay.blocked = true                    # no pause menu over the loading screen
	Bindings.restore(settings)
	shop = ShopScreen.install(game, data.progress, overlay)
	shop.closed.connect(_on_shop_closed)

func _on_shop_closed() -> void:
	if game != null and int(game.get("state")) == Game.State.FINISHED:
		overlay.blocked = true
		_look(false)
		_mouse(false)
		results.return_from_shop(data.coins())
		return
	if game != null and int(game.get("state")) == Game.State.READY:
		game.call("apply_loadout")            # before the first input the new loadout is in effect at once

func retry() -> void:
	_restart(true)

func next_level() -> void:
	var n := _next()
	if is_practice() and not n.is_empty():
		_free_game()
		show_setup(String(n.id), difficulty, "main")
	elif not n.is_empty() and data.level_open(n):
		start_run(String(n.id), difficulty)

## The level the results screen's Next leads to: the next one, or after
## practice the level Continue would play.
func _next() -> Dictionary:
	if not challenge.is_empty():
		return {}
	return data.suggested() if is_practice() else data.next_of(level_id)

func quit_to_levels() -> void:
	var id := level_id
	var to_main := is_practice() or level_id in InfinitePlan.MODES
	loader.cancel()
	_free_game()
	if to_main or challenge.has("day"):
		show_main()
	else:
		show_levels(id)

func _free_game() -> void:
	if game != null:
		game.queue_free()
		remove_child(game)
		game = null
	shop = null
	_toast.hide()
	overlay.follow(null)
	overlay.blocked = false
	PhysicsServer3D.set_active(true)
	_hide_run_ui()

func _hide_run_ui() -> void:
	if results == null:
		return
	results.visible = false
	infinite_results.visible = false
	pause_screen.visible = false
	death_strip.visible = false

func _restart(whole_level: bool) -> void:
	overlay.restart(whole_level)

func pause() -> void:
	overlay.pause()

func resume() -> void:
	overlay.resume()

func is_paused() -> bool:
	return game != null and bool(game.get("paused"))

func _on_attempt_ready() -> void:
	_hide_run_ui()
	if level_id in InfinitePlan.MODES:
		game.hud.visible = true
	if not is_practice() and level_id not in InfinitePlan.MODES:
		_before = data.record(level_id, difficulty).duplicate(true)
		if not challenge.is_empty():
			_before = Challenge.record(data.progress, challenge, level_id, difficulty).duplicate(true)
		overlay.best = float(_before.best_time) if bool(_before.get("finished", false)) else INF
	_coins_before = data.coins()
	overlay.blocked = false
	_look(true)
	_mouse(true)
	if menu_bot != "" and game.get("bot") == null:
		game.call("set_bot", menu_bot)
		var bot: Variant = game.get("bot")
		if bot != null and "persist" in bot:
			bot.set("persist", true)       # retry until the finish (LevelBot.persist)

func _on_attempt_ended(outcome: String) -> void:
	if outcome == "finish":
		return
	_deaths_this_level += 1
	if menu_bot != "":
		_report_run(outcome, {"fraction": snappedf(_fraction(), 0.01)})
	if level_id in InfinitePlan.MODES:
		game.hud.visible = false
		overlay.blocked = true
		_look(false)
		_mouse(false)
		infinite_results.present(game.course, outcome, InputGlyphs.key("restart"))
		return
	# "" for the keys: the strip names the player's own bindings on the device in use.
	if is_practice():
		death_strip.show_failure(_fraction(), {}, false, "", "")
		death_strip.line.text = "%d%% of the way.   Practice: nothing is saved." % roundi(_fraction() * 100.0)
		return
	var course := game.get("course") as LevelRun
	var best := Progress.best_splits(_before, course.score.splits)
	var times := []
	for index in course.plan.checkpoints:
		if index > 0:
			times.append(best.get(course.plan.sections[index].id, INF))
	death_strip.show_failure(_fraction(), data.next_star(level_id, difficulty), bool(_before.get("finished", false)),
		"", "", times, overlay.best, course.plan.checkpoints.find(course.restart_section))
	if not challenge.is_empty():
		var target := "Beat " + Ui.time_text(overlay.best) if overlay.best < INF else "Reach the finish"
		death_strip.line.text = "%d%%   /   %s   /   %s" % [roundi(_fraction() * 100.0), Challenge.title(challenge), target]
		death_strip.relayout()

func _on_finished(seconds: float, best_before: float) -> void:
	_mouse(false)
	_look(false)
	if is_practice():
		_show_practice_results(seconds, best_before)
	# A level's results come from run_recorded, emitted just before this.

func _on_run_recorded(run: Dictionary, result: Dictionary) -> void:
	var e := data.find(level_id)
	if menu_bot != "":
		_report_run("finish", {"time": float(run.get("time", 0.0)), "stars": int(run.get("stars", 0)),
			"checkpoints": (run.get("splits", []) as Array).size(), "automated": bool(run.get("automated", false))})
	if int(e.world) in [1, 2] and int(e.index) == 8:
		overlay.blocked = true
		await broadcast.present(game.feel.audio, Broadcast.DRY_CLOSE if int(e.world) == 2 else Broadcast.CLOSE, settings)
	show_results(run, result)

## Build the results screen from a recorded run and what recording it did.
func show_results(run: Dictionary, result: Dictionary) -> void:
	var e := data.find(level_id)
	var st: Dictionary = e.get("stars", {})
	var next := data.next_of(level_id) if challenge.is_empty() else {}
	var next_title := ""
	var next_locked := 0
	if not next.is_empty() and data.level_open(next):
		next_title = "%d-%d %s" % [int(next.world), int(next.index), String(next.name)]
	elif not next.is_empty():
		next_locked = int(next.world)
	overlay.blocked = true
	var earned := awards(e, result)
	var air: Dictionary = run.get("freestyle", {})
	if int(air.get("points", 0)) > 0:
		var moves := []
		for move: String in air.moves:
			moves.append("%s ×%d" % [move.capitalize(), air.moves[move]])
		earned.push_front("Air tricks   +%s    /    %s" % [Ui.thousands(air.points), "    ".join(moves)])
	if challenge.has("day"):
		earned.push_front("Daily streak   /   %d" % Challenge.streak(data.progress, challenge.day))
	if not challenge.is_empty():
		earned.append("Separate record. Campaign times and rewards stay as they were.")
	# The five best after this run; a run that was not saved (a bot's) shows
	# where it would have gone.
	var top: Dictionary = {"times": result.top_times, "index": int(result.get("top_index", -1))} if result.has("top_times") \
		else Progress.place_time(_before.get("top_times", []), float(run.time))
	results.show_results({
		"challenge": challenge, "level_title": e.name, "level_code": "%d-%d" % [int(e.world), int(e.index)], "preset": Tuning.active().title(),
		"difficulty_title": UiData.difficulty_title(difficulty) if challenge.is_empty() else Challenge.title(challenge), "time": float(run.time),
		"best_before": float(_before.best_time) if bool(_before.get("finished", false)) else INF,
		"stars": int(run.get("stars", 1)), "max_stars": UiData.star_cap(difficulty),
		"star_times": {2: float(st.get("par", INF)), 3: float(st.get("fast", INF))},
		"score": int(run.get("score", 0)), "rank": String(run.get("rank", "")),
		"next_rank": next_rank(e, int(run.get("score", 0))),
		"new_best_time": bool(result.get("new_best_time", false)) and bool(_before.get("finished", false)),
		"new_best_score": bool(result.get("new_best_score", false)) and int(_before.get("best_score", 0)) > 0,
		"splits": run.get("splits", []), "best_splits": Progress.best_splits(_before),
		"top_times": top.times, "top_index": int(top.index),
		"badges": data.badges(level_id), "dare": UiData.dare_text(e),
		"coins_run": (run.get("coins", []) as Array).size(), "coins_in_level": int(run.get("coins_in_level", 0)),
		"coins_gained": int(result.get("coins_gained", 0)), "wallet": data.coins(),
		"automated": bool(run.get("automated", false)),
		"next_title": next_title, "next_locked": next_locked, "awards": earned,
		"news": earned + newly_affordable(_coins_before, data.coins()),
	})
	_mouse(false)

## What a finish opened or earned, one line each: a world, the items it puts
## on sale, badges, and items the coins now buy.
func awards(e: Dictionary, result: Dictionary) -> Array:
	var out: Array = []
	if result.get("extreme_opened", false):
		out.append("Extreme difficulty unlocked!")
	if result.has("after_hours"):
		out.append("World %d After Hours unlocked!" % result.after_hours)
	if result.has("shift_bonus"):
		out.append("Three Night Shift levels cleared!  +%d coins" % int(result.shift_bonus))
	var opened := int(result.get("world_opened", 0))
	if opened > 0:
		var w: Dictionary = Ui.WORLDS[opened - 1]
		out.append("World %d, %s, is open.%s" % [int(w.n), w.title, "" if not data.world_levels(opened).is_empty() else "  Its levels come in a later build."])
		var sale: Array = []
		for id: String in AbilityData.items():
			if AbilityShop.world(id) == opened:
				sale.append(AbilityData.title(id))
		if not sale.is_empty():
			out.append("On sale now: %s." % ", ".join(sale))
	for b: String in result.get("badges_gained", []):
		out.append({"coins": "Badge: every coin.", "no_deaths": "Badge: no deaths.", "dare": "Badge: %s." % UiData.dare_text(e), "brutal": "Badge: Road Rage clear.", "extreme": "Badge: Extreme clear."}.get(b, "Badge: %s." % b))
	return out

func newly_affordable(coins_before: int, coins_after: int) -> Array:
	var out := []
	for id: String in AbilityData.items():
		var price := AbilityShop.price(id)
		if AbilityShop.state(data.progress, id) == "for_sale" and price > coins_before and price <= coins_after:
			out.append("You can buy %s now (%s coins)." % [AbilityData.title(id), Ui.thousands(price)])
	return out

func _show_practice_results(seconds: float, best_before: float) -> void:
	var n := data.suggested()
	overlay.blocked = true
	results.show_results({
		"practice": true, "level_title": "First Run", "level_code": "PRACTICE", "preset": Tuning.active().title(),
		"difficulty_title": "", "time": seconds, "best_before": best_before,
		"stars": 0, "max_stars": 0, "score": 0, "rank": "", "next_rank": {},
		"new_best_time": best_before < INF and seconds < best_before, "new_best_score": false,
		"splits": [], "best_splits": {},
		"next_title": ("%d-%d %s" % [int(n.world), int(n.index), String(n.name)]) if not n.is_empty() else "",
		"news": [],
	})

## The next score rank above `score` and the points it needs, or {} when the
## level has no rank thresholds yet (0 means not set) or S is reached.
static func next_rank(e: Dictionary, score: int) -> Dictionary:
	var ranks: Dictionary = e.get("ranks", {})
	for r: String in ["c", "b", "a", "s"]:
		var need := int(ranks.get(r, 0))
		if need > 0 and score < need:
			return {"rank": r.to_upper(), "points": need - score}
	return {}

## How far along the route the player got (0..1).
func _fraction() -> float:
	if game == null:
		return 0.0
	var finish := 0.0
	var course: Variant = game.get("course")
	if course is Object and "finish_s" in course:
		finish = float(course.finish_s)
	return clampf(float(game.get("player_s")) / finish, 0.0, 1.0) if finish > 0.0 else 0.0

func _look(on: bool) -> void:
	var cam: Variant = game.get("camera") if game != null else null
	if not cam is Node:
		return
	if "look_enabled" in cam:
		cam.set("look_enabled", on)
	else:
		(cam as Node).set_process_input(on)

func _mouse(captured: bool) -> void:
	Ui.set_mouse(captured)

## A test's bot run (menu_bot): one TA_RUN line per finish or failed attempt,
## for the browser campaign check (the browser build) and the desktop runs.
func _report_run(outcome: String, extra: Dictionary) -> void:
	var line := {"what": outcome, "level": level_id, "difficulty": difficulty, "deaths": _deaths_this_level}
	line.merge(extra)
	print("TA_RUN " + JSON.stringify(line))
