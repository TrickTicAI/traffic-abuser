## The loadout screen over a run: the menus' LoadoutPanel (every power and
## tool with its key, what it does, its price, owned and equipped) in a panel,
## with Close. Keyboard and gamepad move the focus and accept; the mouse
## clicks; Esc, B or the pause button closes.
##
## Ways in: ShopScreen.install(game, progress[, overlay]) adds it to a run and,
## when the run has the menus' pause menu, a LOADOUT button there (App passes
## its own overlay for the runs it hosts); the run flag --shop opens it at the
## start. A loadout chosen before the run starts is in effect at once; chosen
## mid-run it applies from the next level restart, so a time is always set
## with one loadout. Before a level from the menus, the run setup screen
## (src/ui/run_setup.gd) shows the same panel.
class_name ShopScreen
extends CanvasLayer

signal closed
signal changed                        # something was bought or equipped

var progress: Object = null:
	set(v):
		progress = v
		if panel != null:
			panel.progress = v
var game: Node = null
var is_open := false
var panel: LoadoutPanel
var buttons: Dictionary:              # item id -> Button
	get:
		return panel.buttons
var message: String:                  # the last thing the screen told the player
	get:
		return panel.message
var close_button: Button
var pause_button: Button = null       # the LOADOUT button added to the pause menu, when there is one

var _root: Control
var _coins: Label
var _overlay: Node = null
var _from_pause := false
var _paused_here := false

static func install(p_game: Node, p_progress: Object, p_overlay: Node = null) -> ShopScreen:
	var existing := p_game.get_node_or_null("ShopScreen")
	if existing != null:
		(existing as ShopScreen).progress = p_progress
		return existing
	var s := ShopScreen.new()
	s.game = p_game
	s.progress = p_progress
	s._overlay = p_overlay
	p_game.add_child(s)
	s._hook_pause_menu.call_deferred()
	return s

func _init() -> void:
	name = "ShopScreen"
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(Ui.NIGHT, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)
	var box := Ui.panel(Vector2(900, 0), Color(0.04, 0.05, 0.1, 0.95), Color(1, 1, 1, 0.16), 22)
	centre.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(v)
	v.add_child(Ui.heading("LOADOUT AND SHOP", 38))
	v.add_child(Ui.rule())
	panel = LoadoutPanel.new()
	panel.progress = progress
	panel.title.visible = false
	panel.changed.connect(func() -> void: changed.emit())
	v.add_child(panel)
	_coins = panel.coins_label
	close_button = Ui.action_button("CLOSE", Ui.AMBER, true, 18)
	close_button.custom_minimum_size = Vector2(0, 46)
	close_button.pressed.connect(close)
	v.add_child(close_button)
	v.add_child(Ui.hints("Arrows: choose     Enter: buy or equip     Esc: close", "D-pad: choose     A: buy or equip     B: close"))

## Show the screen over the run. The world stands still meanwhile.
func open() -> void:
	if is_open or progress == null:
		return
	is_open = true
	_paused_here = false
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.set("blocked", true)          # the pause menu's keys wait while this is up
	if game != null and not bool(game.get("paused")):
		game.call("set_paused", true)
		_paused_here = true
	_look(false)
	Ui.install_menu_inputs()
	Ui.set_mouse(false)
	panel.clear_message()
	refresh()
	_root.visible = true
	var first := panel.first_focus()
	Ui.focus_later(first)
	panel.describe(String(buttons.find_key(first)))

func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.visible = false
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.set("blocked", false)
	if _from_pause and _overlay != null and is_instance_valid(_overlay):
		_from_pause = false
		var pause_screen := _overlay.get("pause_screen") as Control
		pause_screen.visible = true
		Ui.focus_later(pause_button)
	else:
		if _paused_here and game != null:
			game.call("set_paused", false)
		_look(true)
		Ui.set_mouse(true)
	closed.emit()

## Enter on an item: equip it when owned, buy and equip it when it is on sale
## and there are coins enough, else say why not.
func press(id: String) -> void:
	panel.press(id)

func refresh() -> void:
	panel.refresh()

func _look(on: bool) -> void:
	var cam: Variant = game.get("camera") if game != null else null
	if cam is Node and "look_enabled" in cam:
		cam.set("look_enabled", on)

## A LOADOUT button in the menus' pause menu, after Settings.
func _hook_pause_menu() -> void:
	if _overlay == null:
		_overlay = game.get_node_or_null("RunOverlay") if game != null else null
	if _overlay == null or not _overlay.get("pause_screen") is Control:
		return
	var screen_buttons: Variant = _overlay.get("pause_screen").get("buttons")
	if not screen_buttons is Dictionary or not (screen_buttons as Dictionary).get("settings") is Button:
		return
	var after := (screen_buttons as Dictionary).settings as Button
	pause_button = Ui.menu_button("LOADOUT", false, 21)
	pause_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pause_button.custom_minimum_size = Vector2(0, 44)
	pause_button.pressed.connect(_open_from_pause)
	after.add_sibling(pause_button)

## The pause menu outlives a run App hosts: take the button away with the run.
func _exit_tree() -> void:
	if pause_button != null and is_instance_valid(pause_button):
		pause_button.queue_free()
	pause_button = null

func _open_from_pause() -> void:
	if _overlay == null or is_open:
		return
	_from_pause = true
	(_overlay.get("pause_screen") as Control).visible = false
	open()

func _input(event: InputEvent) -> void:
	if not is_open or event.is_echo():
		return
	var esc: bool = event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE
	if esc or event.is_action_pressed("ui_cancel") or (InputMap.has_action("pause") and event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		close()
