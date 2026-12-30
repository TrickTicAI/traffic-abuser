## The menus over a run: Esc (or the pause action) opens the pause menu, which
## stops the clock and the world through Game.set_paused, gives the mouse back
## and leads to the settings screen; resuming captures the mouse again.
##
## Two ways in:
## - App (the front end) makes one with its own pause and settings screens and
##   points it at each run's Game.
## - RunOverlay.install(game) gives a Game started on its own (the First Run
##   build, main.tscn as the main scene) the same pause menu and settings,
##   with "Quit game" in place of "Quit to menu". Core calls it from
##   Game._ready (design notes); it does nothing for bots and
##   recordings.
class_name RunOverlay
extends Node

signal quit_requested
signal settings_requested              # App shows its settings screen when it owns it

var game: Node = null
var settings: GameSettings
var pause_screen: PauseScreen
var settings_screen: SettingsScreen
var blocked := false                   # App sets this while its results screen shows
var title := ""                        # shown on the pause menu; "" reads it from the run
var difficulty_title := ""
var best := INF
var _own_settings := false
var _back_to := "settings"             # the pause button the settings screen was opened from

## Give a Game that runs on its own (no App) the pause menu and settings.
## Returns null for automated runs and for runs App hosts.
static func install(p_game: Node) -> RunOverlay:
	if p_game == null or p_game.get("automated") == true or p_game.get("hosted") == true:
		return null                       # bots, recordings, and runs App hosts
	if p_game.get_node_or_null("RunOverlay") != null:
		return p_game.get_node("RunOverlay")
	var o := RunOverlay.new()
	o.name = "RunOverlay"
	var s := GameSettings.shared()
	Controls.install()
	Bindings.setup(s)
	Ui.install_menu_inputs()
	var pause_layer := CanvasLayer.new()
	pause_layer.layer = 16
	o.add_child(pause_layer)
	var ps := PauseScreen.new()
	ps.visible = false
	ps.set_quit_label("QUIT GAME")
	pause_layer.add_child(ps)
	var settings_layer := CanvasLayer.new()
	settings_layer.layer = 30
	o.add_child(settings_layer)
	var ss := SettingsScreen.new()
	ss.visible = false
	settings_layer.add_child(ss)
	ss.setup(s)
	o.setup(s, ps, ss, true)
	o.quit_requested.connect(func() -> void: o.get_tree().quit())
	p_game.add_child(o)
	o.follow(p_game)
	o._take_over_pause.call_deferred()
	return o

## Use these screens. own_settings: this overlay opens and closes the settings
## screen itself (else it emits settings_requested and App does).
func setup(p_settings: GameSettings, p_pause: PauseScreen, p_settings_screen: SettingsScreen, own_settings: bool) -> void:
	settings = p_settings
	pause_screen = p_pause
	settings_screen = p_settings_screen
	_own_settings = own_settings
	process_mode = Node.PROCESS_MODE_ALWAYS
	pause_screen.resume.connect(resume)
	pause_screen.restart_checkpoint.connect(restart.bind(false))
	pause_screen.restart_level.connect(restart.bind(true))
	pause_screen.settings.connect(open_settings)
	pause_screen.tuning_page.connect(open_settings.bind("tuning"))
	pause_screen.quit_to_menu.connect(func() -> void: quit_requested.emit())
	if own_settings:
		settings_screen.closed.connect(settings_closed)
		settings.changed.connect(func() -> void:
			settings.apply_audio()
			settings.apply_display(get_tree()))

## Follow a (new) run.
func follow(p_game: Node) -> void:
	game = p_game
	if game != null and game.has_signal("attempt_ready") and not game.attempt_ready.is_connected(_on_attempt_ready):
		game.attempt_ready.connect(_on_attempt_ready)

func is_open() -> bool:
	return pause_screen.visible or (settings_screen.visible and game != null and bool(game.get("paused")))

func pause() -> void:
	if game == null or pause_screen.visible or blocked:
		return
	game.call("set_paused", true)
	_look(false)
	Ui.set_mouse(false)
	if game is Game:
		var g := game as Game
		for key: String in ["level", "preset", "tuning"]:
			pause_screen.buttons[key].visible = not g.course is InfiniteRun
		var can_retry := g.checkpoint > 0 and g.state != Game.State.FINISHED
		pause_screen.buttons.checkpoint.text = "RESTART FROM CHECKPOINT" if can_retry else "RETRY FROM START"
	pause_screen.open(_title(), difficulty_title, float(game.get("run_time")), _best())

func resume() -> void:
	if game == null:
		return
	pause_screen.visible = false
	if _own_settings:
		settings_screen.visible = false
	game.call("set_paused", false)
	_look(true)
	Ui.set_mouse(true)

## From the checkpoint (whole_level false) or the start of the level.
func restart(whole_level: bool) -> void:
	if game == null:
		return
	pause_screen.visible = false
	game.call("set_paused", false)
	if whole_level and game.has_method("restart_level"):
		game.call("restart_level")
	else:
		game.call("restart")
	_look(true)
	Ui.set_mouse(true)

## Open the settings screen from the pause menu, on `page` when one is named
## ("tuning": the pause menu's Tuning button).
func open_settings(page := "") -> void:
	_back_to = "tuning" if page == "tuning" else "settings"
	if page != "":
		settings_screen.page = page
	elif settings_screen.page == "tuning":
		settings_screen.page = "controls"
	pause_screen.visible = false
	if _own_settings:
		settings_screen.visible = true
		settings_screen.open_default()
	else:
		settings_requested.emit()

## The settings screen closed: back to the pause menu.
func settings_closed() -> void:
	if _own_settings:
		settings_screen.visible = false
	if game == null:
		return
	pause_screen.visible = true
	Ui.focus_later(pause_screen.buttons[_back_to])

func _on_attempt_ready() -> void:
	pause_screen.visible = false
	if _own_settings:
		settings_screen.visible = false
	_look(true)

func _title() -> String:
	if title != "":
		return title
	var course: Variant = game.get("course")
	if course is Object and "title" in course:
		return String(course.get("title"))
	var track: Variant = game.get("track")
	if track is Dictionary:
		return String((track as Dictionary).get("title", ""))
	return ""

func _best() -> float:
	if best < INF:
		return best
	var bests: Variant = game.get("best_times")
	var course: Variant = game.get("course")
	var id := ""
	if course is Object and "id" in course:
		id = String(course.get("id"))
	elif game.get("track") is Dictionary:
		id = String((game.get("track") as Dictionary).get("id", ""))
	if bests is Dictionary and id != "":
		return float((bests as Dictionary).get(id, INF))
	return INF

func _look(on: bool) -> void:
	var cam: Variant = game.get("camera") if game != null else null
	if not cam is Node:
		return
	if "look_enabled" in cam:
		cam.set("look_enabled", on)
	else:
		(cam as Node).set_process_input(on)

## Core's First Run pause overlay steps aside for this one (design notes
## ta/settings-camera: Feel.pause_menu_enabled).
func _take_over_pause() -> void:
	if game == null:
		return
	var feel := game.get_node_or_null("Feel")
	if feel == null or not "pause_menu_enabled" in feel:
		return
	feel.set("pause_menu_enabled", false)
	var pm: Variant = feel.get("pause_menu")
	if pm is Node:
		(pm as Node).queue_free()
		feel.set("pause_menu", null)

func _input(event: InputEvent) -> void:
	if game == null or blocked or event.is_echo():
		return
	if settings_screen.visible:
		return                            # the settings screen handles its own keys
	var esc: bool = event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE
	if pause_screen.visible:
		if esc or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			resume()
		elif (event is InputEventKey or event is InputEventJoypadButton) and not _is_menu_input(event):
			# Keys that are not menu navigation must not reach the frozen run.
			get_viewport().set_input_as_handled()
	elif esc or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		pause()

static func _is_menu_input(event: InputEvent) -> bool:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept", "ui_select", "ui_focus_next", "ui_focus_prev"]:
		if event.is_action(a):
			return true
	return false
