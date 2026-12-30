## The first-run screen: shown once, the first time the game starts (before
## the main menu), it offers the three things worth setting before the first
## level: how fast the view turns (mouse and gamepad stick), the quality of the
## world's look, and the difficulty the menus start on. Every change is saved
## at once (GameSettings); CONTINUE marks the screen answered
## (first_run_done) and it never shows again. Everything here is also in
## Settings, and the difficulty can be changed before every level.
##
## Mouse, keyboard (arrows, left and right on a slider, Enter) and gamepad
## (D-pad or stick, A) all work; Esc or B takes the focus to CONTINUE.
## App decides when it shows (App.first_run_due).
class_name FirstRunScreen
extends Control

signal done

const TITLE := "BEFORE YOUR FIRST SHIFT"
const SUBTITLE := "Three things to set. All of them are in Settings later."
const QUALITY := [
	["low", "LOW", "Fewer lights and less scenery, for older computers"],
	["medium", "MEDIUM", "The look as designed"],
	["high", "HIGH", "Every light, glow and all the scenery"],
]

var settings: GameSettings
var sliders := {}                     # setting key -> HSlider
var quality_buttons := {}             # quality id -> Button
var difficulty_buttons := {}          # difficulty id -> Button
var continue_button: Button
var _values := {}                     # setting key -> Label
var _quality_line: Label
var _difficulty_line: Label

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Ui.backdrop(self, 0.78)

func setup(p_settings: GameSettings) -> void:
	settings = p_settings
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var frame := Ui.panel(Vector2(760, 0), Color(0.04, 0.05, 0.1, 0.94), Color(1, 1, 1, 0.14), 28)
	centre.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(v)
	v.add_child(Ui.heading(TITLE, 46))
	var bar := ColorRect.new()
	bar.color = Ui.AMBER
	bar.custom_minimum_size = Vector2(120, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(bar)
	v.add_child(Ui.label(SUBTITLE, 16, Ui.MUTED))
	v.add_child(_gap(6))
	v.add_child(Ui.heading("LOOK SPEED", 17, Ui.AMBER, 2))
	_slider(v, "mouse_sensitivity", "Mouse")
	_slider(v, "stick_sensitivity", "Gamepad stick")
	v.add_child(_gap(4))
	v.add_child(Ui.heading("QUALITY", 17, Ui.AMBER, 2))
	var qrow := _row(v)
	for q: Array in QUALITY:
		var b := Ui.action_button(String(q[1]), Ui.NEON, false, 17)
		b.custom_minimum_size = Vector2(150, 42)
		b.pressed.connect(set_quality.bind(String(q[0])))
		qrow.add_child(b)
		quality_buttons[q[0]] = b
	_quality_line = Ui.label("", 14, Ui.MUTED)
	v.add_child(_quality_line)
	v.add_child(_gap(4))
	v.add_child(Ui.heading("DIFFICULTY", 17, Ui.AMBER, 2))
	var drow := _row(v)
	for d: String in UiData.DIFFICULTY_IDS:
		var b := Ui.action_button(UiData.difficulty_title(d).to_upper(), Ui.AMBER, false, 17)
		b.custom_minimum_size = Vector2(196, 42)
		b.pressed.connect(set_difficulty.bind(d))
		drow.add_child(b)
		difficulty_buttons[d] = b
	_difficulty_line = Ui.label("", 14, Ui.MUTED)
	v.add_child(_difficulty_line)
	v.add_child(_gap(10))
	continue_button = Ui.menu_button("CONTINUE", true, 26)
	continue_button.custom_minimum_size = Vector2(0, 52)
	continue_button.pressed.connect(finish)
	v.add_child(continue_button)
	var hints := Ui.hints("Arrows: choose     Left Right: change     Enter: select", "D-pad: choose     Left Right: change     A: select")
	hints.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hints.offset_top = -40
	hints.offset_bottom = -16
	hints.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(hints)
	_sync()

## Show it with the focus on the first row.
func open() -> void:
	visible = true
	_sync()
	Ui.focus_later(sliders.mouse_sensitivity)

func set_quality(id: String) -> void:
	settings.set_value("look_quality", id)
	_sync()

func set_difficulty(id: String) -> void:
	settings.set_value("difficulty", id)
	_sync()

## CONTINUE: the screen is answered for good.
func finish() -> void:
	settings.set_value("first_run_done", true)
	visible = false
	done.emit()

func _sync() -> void:
	if settings == null:
		return
	for key: String in sliders:
		(sliders[key] as HSlider).set_value_no_signal(float(settings.get_value(key)))
		(_values[key] as Label).text = "%.2f" % float(settings.get_value(key))
	for q: Array in QUALITY:
		var on := String(q[0]) == settings.look_quality
		Ui.style_button(quality_buttons[q[0]], Ui.NEON, on)
		if on:
			_quality_line.text = String(q[2])
	for d: String in difficulty_buttons:
		Ui.style_button(difficulty_buttons[d], Ui.AMBER, d == settings.difficulty)
	_difficulty_line.text = String(UiData.DIFFICULTY_LINES.get(settings.difficulty, ""))

func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		continue_button.grab_focus()

func _slider(parent: Control, key: String, text: String) -> void:
	var row := _row(parent)
	var l := Ui.label(text, 17, Ui.INK)
	l.custom_minimum_size = Vector2(180, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = GameSettings.SENSITIVITY_MIN
	s.max_value = GameSettings.SENSITIVITY_MAX
	s.step = 0.05
	s.custom_minimum_size = Vector2(380, 32)
	s.focus_mode = Control.FOCUS_ALL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value = float(settings.get_value(key))
	s.value_changed.connect(func(x: float) -> void:
		settings.set_value(key, x)
		_sync())
	row.add_child(s)
	sliders[key] = s
	var val := Ui.label("", 17, Ui.INK, true)
	val.custom_minimum_size = Vector2(70, 0)
	row.add_child(val)
	_values[key] = val

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	return row

func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
