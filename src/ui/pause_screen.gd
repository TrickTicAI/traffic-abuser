## The pause menu: Resume, Restart from checkpoint, Restart level, Settings, the
## feel preset (left and right or Enter change it: First build, Faster,
## Fastest, Loose), Tuning (the settings screen's page of sliders) and Quit to menu
## over the frozen run. App opens it on the pause action or Esc;
## Game.set_paused stops the clock and the world, and App gives the mouse back
## while it shows and captures it again on resume.
class_name PauseScreen
extends Control

signal resume
signal restart_checkpoint
signal restart_level
signal settings
signal tuning_page                    # open the settings screen on its Tuning page
signal quit_to_menu

var buttons := {}                     # "resume", "checkpoint", "level", "settings", "preset", "tuning", "menu" -> Button
var tuning: Tuning = null             # the numbers the preset button changes (the player's own unless set)
var _title: Label
var _sub: Label
var _hints: InputGlyphs.Hint

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(Ui.NIGHT, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var p := Ui.panel(Vector2(440, 0), Color(0.04, 0.05, 0.1, 0.95), Color(1, 1, 1, 0.16), 26)
	centre.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	v.add_child(Ui.heading("PAUSED", 42))
	_title = Ui.label("", 16, Ui.AMBER, true)
	v.add_child(_title)
	_sub = Ui.label("", 15, Ui.MUTED)
	v.add_child(_sub)
	v.add_child(Ui.rule())
	for spec: Array in [["resume", "RESUME", true], ["checkpoint", "RESTART FROM CHECKPOINT", false],
			["level", "RESTART LEVEL", false], ["settings", "SETTINGS", false], ["preset", "FEEL", false], ["tuning", "TUNING", false],
			["menu", "QUIT TO MENU", false]]:
		var b := Ui.menu_button(spec[1], spec[2], 21)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 44)
		b.pressed.connect(_press.bind(String(spec[0])))
		v.add_child(b)
		buttons[spec[0]] = b
	(buttons.preset as Button).gui_input.connect(_on_preset_input)
	_hints = Ui.hints("") as InputGlyphs.Hint
	v.add_child(_hints)

## "QUIT TO MENU" under App; "QUIT GAME" over the First Run.
func set_quit_label(text: String) -> void:
	buttons.menu.text = text

## Fill in the level, difficulty and clock, and focus Resume.
func open(level_title: String, difficulty_title: String, seconds: float, best: float) -> void:
	_title.text = ("%s  ·  %s" % [level_title, difficulty_title] if difficulty_title != "" else level_title).to_upper()
	_title.visible = _title.text != ""
	_sub.text = "Time %s%s" % [Ui.time_text(seconds), ("     Best %s" % Ui.time_text(best)) if best < INF else ""]
	if buttons.preset.visible:
		_hints.set_lines("Esc: resume     Left Right on FEEL: change the preset", "Start / B: resume     D-pad left right on FEEL: change the preset")
	else:
		_hints.set_lines("Esc: resume", "Start / B: resume")
	_follow_tuning()
	visible = true
	Ui.focus_later(buttons.resume)

func _press(what: String) -> void:
	match what:
		"resume": resume.emit()
		"checkpoint": restart_checkpoint.emit()
		"level": restart_level.emit()
		"settings": settings.emit()
		"preset": step_preset(1)
		"tuning": tuning_page.emit()
		"menu": quit_to_menu.emit()

## The next (1) or the one before (-1) of the presets. It takes effect at once;
## the traffic's spacing follows at the next restart.
func step_preset(step: int) -> void:
	_follow_tuning()
	tuning.step_preset(step)

func _follow_tuning() -> void:
	if tuning == null:
		tuning = Tuning.shared()
	if not tuning.changed.is_connected(_show_preset):
		tuning.changed.connect(_show_preset)
	_show_preset()

func _show_preset() -> void:
	(buttons.preset as Button).text = "‹   FEEL: %s   ›" % tuning.title().to_upper()

func _on_preset_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		step_preset(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		step_preset(1)
		accept_event()
