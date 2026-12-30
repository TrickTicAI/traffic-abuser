## The main menu: the night port backdrop, the logo, and Continue (the run
## setup of the next level to play), Levels, Practice, Settings and Quit,
## alongside the two infinite modes. Mouse, keyboard
## (arrows, Enter, Esc) and gamepad (D-pad or stick, A, B) all work; the
## focused button is the one lit amber slab (Ui.menu_button).
class_name MainMenu
extends Control

signal continue_run(level_id: String)
signal levels
signal practice
signal infinite(mode: String)
signal settings
signal quit

var dispatch := DispatchPanel.new()
var data: UiData
var buttons := {}                     # "continue", "levels", "practice", "settings", "quit" -> Button
var _continue_id := ""
var _bests := {}
var logo: TextureRect
var _stars: Label
var _sub: Label

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Ui.backdrop(self, 0.5)
	var shade := TextureRect.new()       # darker on the left, where the menu sits
	var grad := Gradient.new()
	grad.set_color(0, Color(Ui.NIGHT, 0.85))
	grad.set_color(1, Color(Ui.NIGHT, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_to = Vector2(1, 0)
	shade.texture = gt
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 760
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var m := Ui.margin(56)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(col)
	logo = Ui.logo(520.0)
	col.add_child(logo)
	_sub = Ui.label("RUN THE ROOFS.  THE ROAD KILLS.", 18, Ui.MUTED)
	col.add_child(_sub)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.custom_minimum_size = Vector2(400, 0)
	list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 26)
	col.add_child(modes)
	modes.add_child(list)
	for spec: Array in [["continue", "CONTINUE", true], ["levels", "LEVELS", false],
			["practice", "PRACTICE   FIRST RUN", false], ["settings", "SETTINGS", false], ["quit", "QUIT", false]]:
		var b := Ui.menu_button(spec[1], spec[2])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(400, 50)
		b.pressed.connect(_press.bind(String(spec[0])))
		list.add_child(b)
		buttons[spec[0]] = b
	var panel := Ui.panel(Vector2(268, 0), Ui.PANEL, Ui.EDGE, 16)
	modes.add_child(panel)
	var runs := VBoxContainer.new()
	runs.add_theme_constant_override("separation", 10)
	panel.add_child(runs)
	runs.add_child(Ui.label("ONE LIFE  /  NO CHECKPOINTS", 14, Ui.MUTED, true))
	for mode: String in InfinitePlan.MODES:
		var fast := mode == "redline"
		var accent := Ui.BAD if fast else Ui.NEON
		var b := Ui.menu_button(mode.to_upper(), false, 24)
		b.custom_minimum_size.y = 50
		b.pressed.connect(infinite.emit.bind(mode))
		runs.add_child(b)
		buttons[mode] = b
		runs.add_child(Ui.label("Faster every 250 m" if fast else "Beat your distance", 15))
		_bests[mode] = Ui.label("", 14, accent)
		runs.add_child(_bests[mode])
		if not fast:
			runs.add_child(Ui.rule())
	buttons.endless.focus_neighbor_bottom = buttons.endless.get_path_to(buttons.redline)
	buttons.redline.focus_neighbor_top = buttons.redline.get_path_to(buttons.endless)
	for key: String in ["continue", "levels", "practice", "settings", "quit"]:
		var dest: Button = buttons.endless if key in ["continue", "levels"] else buttons.redline
		buttons[key].focus_neighbor_right = buttons[key].get_path_to(dest)
	_stars = Ui.label("", 18, Ui.GOLD, true)
	col.add_child(_stars)
	var hints := Ui.hints("Arrows: choose     Enter: select     Esc: quit", "D-pad: choose     A: select     B: quit")
	if OS.has_feature("web"):
		buttons.quit.hide()
		(hints as InputGlyphs.Hint).set_lines("WASD   Run      Space   Jump      C   Slide      Shift   Ability      P   Pause      Click to capture mouse",
			"D-pad: choose     A: select")
	hints.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hints.offset_top = -40
	hints.offset_bottom = -16
	hints.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(hints)
	add_child(dispatch)

## Fill in Continue and the star count from saved progress, and focus.
func refresh(p_data: UiData) -> void:
	data = p_data
	dispatch.refresh(data)
	var next := data.suggested()
	_continue_id = String(next.get("id", ""))
	var b: Button = buttons.continue
	b.visible = _continue_id != ""
	b.text = "CONTINUE   %d-%d  %s" % [int(next.get("world", 1)), int(next.get("index", 1)), String(next.get("name", "")).to_upper()]
	for mode: String in InfinitePlan.MODES:
		var best := InfiniteRecords.best(data.progress, mode)
		_bests[mode].text = "BEST  %s m  /  %s pts" % [Ui.thousands(best.distance), Ui.thousands(best.score)]
	_stars.text = "%d of %d stars     %s coins" % [data.total_stars(), data.levels.size() * 3, Ui.thousands(data.coins())]
	if is_visible_in_tree():
		Ui.focus_later(b if b.visible else buttons.levels)

func focus_default() -> void:
	Ui.focus_later(buttons.continue if buttons.continue.visible else buttons.levels)

func _press(what: String) -> void:
	match what:
		"continue": continue_run.emit(_continue_id)
		"levels": levels.emit()
		"practice": practice.emit()
		"settings": settings.emit()
		"quit": quit.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not OS.has_feature("web") and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		var q: Button = buttons.quit
		if q.has_focus():
			quit.emit()
		else:
			q.grab_focus()
