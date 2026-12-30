## The pause overlay: opens on the pause action (Esc, or the gamepad's
## right-stick click), pauses the run through Game.set_paused and shows the
## settings. Every control works with the mouse and with a gamepad (D-pad or
## left stick to move, left/right to change a slider, A to toggle, B or the
## pause button to resume). Changes apply at once and are saved on resume.
## It never opens while a bot plays.
class_name PauseMenu
extends CanvasLayer

signal closed

const PAD_BUTTON := JOY_BUTTON_RIGHT_STICK

## [key, label, min, max, step, format] for sliders; [key, label] for switches.
const SLIDERS := [
	["mouse_sensitivity", "Mouse sensitivity", GameSettings.SENSITIVITY_MIN, GameSettings.SENSITIVITY_MAX, 0.05, "%.2f"],
	["stick_sensitivity", "Gamepad look sensitivity", GameSettings.SENSITIVITY_MIN, GameSettings.SENSITIVITY_MAX, 0.05, "%.2f"],
	["fov", "Field of view", GameSettings.FOV_MIN, GameSettings.FOV_MAX, 1.0, "%d°"],
	["master_volume", "Master volume", 0.0, 1.0, 0.05, "%d %%"],
	["effects_volume", "Effects volume", 0.0, 1.0, 0.05, "%d %%"],
]
const SWITCHES := [
	["invert_y", "Invert look up/down"],
	["fov_kick", "Field-of-view kick"],
	["camera_roll", "Camera roll"],
	["landing_dip", "Landing dip"],
	["camera_shake", "Camera shake"],
	["hands", "Hands"],
	["hand_sway", "Hand sway"],
]

var game: Game
var settings: GameSettings
var is_open := false
var _root: Control
var _sliders := {}                    # key -> HSlider
var _values := {}                     # key -> value Label
var _switches := {}                   # key -> CheckButton
var _resume: Button
var _syncing := false

func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

## Add the gamepad button to the pause action (once).
static func install_pad_button() -> void:
	if not InputMap.has_action("pause"):
		InputMap.add_action("pause")
	for ev in InputMap.action_get_events("pause"):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == PAD_BUTTON:
			return
	var pad := InputEventJoypadButton.new()
	pad.device = -1                   # any controller
	pad.button_index = PAD_BUTTON
	InputMap.action_add_event("pause", pad)

func setup(p_game: Game, p_settings: GameSettings) -> void:
	game = p_game
	settings = p_settings
	_build()

func _input(event: InputEvent) -> void:
	if game == null or event.is_echo():
		return
	if event.is_action_pressed("pause"):
		if is_open:
			close()
			get_viewport().set_input_as_handled()
		elif open():
			get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

## Open the overlay and pause the run. Returns false when it may not open.
func open() -> bool:
	if is_open or game == null or game.automated:
		return false
	is_open = true
	visible = true
	_sync()
	game.set_paused(true)
	if game.camera != null:
		game.camera.look_enabled = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume.grab_focus()
	return true

## Close the overlay, save the settings and resume.
func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	settings.save_to(GameSettings.path)
	if game != null:
		if game.camera != null:
			game.camera.look_enabled = true
		game.set_paused(false)
		if DisplayServer.get_name() != "headless" and not game.automated:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

## The run restarted or the game unpaused by itself: follow it.
func follow_game() -> void:
	if is_open and game != null and not game.paused:
		close()

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	centre.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	margin.add_child(list)
	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(title)
	for s: Array in SLIDERS:
		var row := _row(list, String(s[1]))
		var slider := HSlider.new()
		slider.min_value = float(s[2])
		slider.max_value = float(s[3])
		slider.step = float(s[4])
		slider.custom_minimum_size = Vector2(200, 24)
		slider.focus_mode = Control.FOCUS_ALL
		slider.value_changed.connect(_on_slider.bind(String(s[0])))
		row.add_child(slider)
		var value := Label.new()
		value.custom_minimum_size = Vector2(64, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		_sliders[s[0]] = slider
		_values[s[0]] = value
	for s: Array in SWITCHES:
		var row := _row(list, String(s[1]))
		var toggle := CheckButton.new()
		toggle.focus_mode = Control.FOCUS_ALL
		toggle.toggled.connect(_on_switch.bind(String(s[0])))
		row.add_child(toggle)
		_switches[s[0]] = toggle
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	list.add_child(buttons)
	_resume = Button.new()
	_resume.text = "Resume"
	_resume.custom_minimum_size = Vector2(160, 40)
	_resume.pressed.connect(close)
	buttons.add_child(_resume)
	var defaults := Button.new()
	defaults.text = "Defaults"
	defaults.custom_minimum_size = Vector2(160, 40)
	defaults.pressed.connect(func() -> void:
		settings.reset()
		_sync())
	buttons.add_child(defaults)
	var again := Button.new()
	again.text = "Restart run"
	again.custom_minimum_size = Vector2(160, 40)
	again.pressed.connect(func() -> void:
		close()
		game.restart_level())
	buttons.add_child(again)
	var hint := InputGlyphs.Hint.new()
	hint.set_lines("Esc: resume", "Start / B: resume")
	hint.add_theme_font_size_override("font_size", 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(1, 1, 1, 0.7)
	list.add_child(hint)

## One row: the label at the start, the control (and value) at the end.
func _row(list: VBoxContainer, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	list.add_child(row)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row

func _sync() -> void:
	_syncing = true
	for key: String in _sliders:
		(_sliders[key] as HSlider).value = float(settings.get_value(key))
		_show_value(key)
	for key: String in _switches:
		(_switches[key] as CheckButton).button_pressed = bool(settings.get_value(key))
	_syncing = false

func _show_value(key: String) -> void:
	var v := float(settings.get_value(key))
	for s: Array in SLIDERS:
		if s[0] == key:
			(_values[key] as Label).text = String(s[5]) % (roundi(v * 100.0) if key.ends_with("_volume") else (roundi(v) if key == "fov" else v))

func _on_slider(value: float, key: String) -> void:
	if _syncing:
		return
	settings.set_value(key, value)
	_show_value(key)

func _on_switch(on: bool, key: String) -> void:
	if _syncing:
		return
	settings.set_value(key, on)

## Test helpers: drive the controls the way a click or a pad press does.
func slider(key: String) -> HSlider:
	return _sliders[key]

func switch(key: String) -> CheckButton:
	return _switches[key]
