## The settings screen, opened from the main menu and from the pause menu.
## Five pages: Controls (sensitivity, hold or toggle for the slide and for
## letting go of a truck's side, the difficulty the menus start on, and
## rebinding every action for keyboard, mouse and gamepad), Camera (field of view and each camera effect on its
## own), Sound (volume per bus, subtitles, commentary, subtitle size), Video
## (window mode, resolution scale, vsync, ghost, scenery, the HUD's size, the
## trick call-outs, colour-blind signals and reduce flashing) and Tuning (the feel preset and a slider
## for each movement number of src/tuning.gd, the field of view and the
## strength of the speed effects, and the values as one line to copy). Every
## change applies at once and is saved at once (GameSettings and Tuning save
## themselves).
##
## Input: Q and E or LB and RB change page; arrows / D-pad move between rows;
## left and right change a slider or a choice; Enter / A toggles a switch or
## starts rebinding a slot; Delete / X / right click empties a binding slot;
## Esc / B goes back (or cancels a rebinding).
class_name SettingsScreen
extends Control

signal closed

const PAGES := [["controls", "CONTROLS"], ["camera", "CAMERA"], ["sound", "SOUND"], ["video", "VIDEO"], ["tuning", "TUNING"]]
const PERCENT := "percent"
const TUNING := "tuning:"            # the key of a Tuning page control: "tuning:run_speed", "tuning:fov", ...
const PRESET := "tuning:preset"

var settings: GameSettings
var tuning: Tuning                    # the movement numbers the Tuning page changes (the player's own)
var values_line: Label                # the Tuning page's numbers as one line
var copy_button: Button
var where_line: Label                 # the Tuning page's "The same line is kept in <file>"
## Tests set this to show another place for the values file (a long Windows path).
static var shown_values_file := ""
var page := "controls"
var tab_buttons := {}                 # page id -> Button
var controls := {}                    # setting key -> its control (HSlider, CheckButton or Button)
var bind_buttons := {}                # "action|device|slot" -> Button
var capture := {}                     # {action, device, slot} while waiting for an input
var note: Label                       # what the last rebinding did
var back_button: Button
var reset_button: Button
var _pages := {}                      # page id -> ScrollContainer
var _values := {}                     # setting key -> value Label
var _choices := {}                    # setting key -> [[value, label], ...]
var _formats := {}                    # setting key -> format
var _prompt: PanelContainer
var _prompt_text: Label
var _syncing := false
var _first := {}                      # page id -> first focusable control

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(Ui.NIGHT, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

## Build the pages for a settings object (the player's shared one) and the
## movement numbers (the player's own unless others are given).
func setup(p_settings: GameSettings, p_tuning: Tuning = null) -> void:
	settings = p_settings
	tuning = p_tuning if p_tuning != null else Tuning.shared()
	var m := Ui.margin(28)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 120)
	m.add_theme_constant_override("margin_right", 120)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	top.add_child(Ui.heading("SETTINGS", 38))
	top.add_child(Ui.spacer())
	for p: Array in PAGES:
		var b := Ui.action_button(String(p[1]), Ui.NEON, false, 16)
		b.custom_minimum_size = Vector2(120, 40)
		b.pressed.connect(show_page.bind(String(p[0]), true))
		top.add_child(b)
		tab_buttons[p[0]] = b
	var frame := Ui.panel(Vector2.ZERO, Color(0.04, 0.05, 0.1, 0.94), Color(1, 1, 1, 0.14), 10)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(frame)
	var stack := Control.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(stack)
	for p: Array in PAGES:
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.follow_focus = true
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		stack.add_child(scroll)
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 4)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		_pages[p[0]] = scroll
		call("_build_" + String(p[0]), list)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(foot)
	note = Ui.label("Changes apply and save at once.", 15, Ui.MUTED)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.clip_text = true
	foot.add_child(note)
	reset_button = Ui.action_button("PAGE DEFAULTS", Ui.NEON, false, 16)
	reset_button.custom_minimum_size = Vector2(0, 42)
	reset_button.pressed.connect(reset_page)
	foot.add_child(reset_button)
	back_button = Ui.action_button("BACK", Ui.AMBER, true, 16)
	back_button.custom_minimum_size = Vector2(130, 42)
	back_button.pressed.connect(close)
	foot.add_child(back_button)
	v.add_child(Ui.hints("Q E: page     Arrows: choose     Left Right: change     Enter: toggle, rebind or copy     Delete: clear key     Esc: back", "LB RB: page     D-pad: choose     Left Right: change     A: toggle, rebind or copy     X: clear button     B: back"))
	_build_prompt()
	settings.changed.connect(_sync)
	settings.changed.connect(_on_view_changed)
	tuning.changed.connect(_sync)
	show_page("controls", false)
	_sync()

# --- Pages ----------------------------------------------------------------------

func _build_controls(list: VBoxContainer) -> void:
	_slider(list, "controls", "mouse_sensitivity", "Mouse sensitivity", GameSettings.SENSITIVITY_MIN, GameSettings.SENSITIVITY_MAX, 0.05, "%.2f")
	_slider(list, "controls", "stick_sensitivity", "Gamepad look sensitivity", GameSettings.SENSITIVITY_MIN, GameSettings.SENSITIVITY_MAX, 0.05, "%.2f")
	_toggle(list, "controls", "invert_y", "Invert look up and down")
	_choice(list, "controls", "slide_mode", "Slide", [["hold", "Hold the key"], ["toggle", "Press to start and stop"]])
	_choice(list, "controls", "grab_mode", "Let go of a truck's side", [["hold", "Hold the slide key"], ["toggle", "Press the slide key"]])
	var diffs: Array = []
	for d: String in UiData.DIFFICULTY_IDS:
		diffs.append([d, UiData.difficulty_title(d)])
	_choice(list, "controls", "difficulty", "Difficulty the menus start on", diffs)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	list.add_child(gap)
	var hl := Ui.heading("KEYS AND BUTTONS", 17, Ui.AMBER, 2)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	var kh := Ui.label("KEYBOARD AND MOUSE", 13, Ui.MUTED, true)
	kh.custom_minimum_size = Vector2(2 * 136 + 6, 0)
	kh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(kh)
	var ph := Ui.label("GAMEPAD", 13, Ui.MUTED, true)
	ph.custom_minimum_size = Vector2(2 * 136 + 6, 0)
	ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(ph)
	var hm := Ui.margin(0)
	hm.add_theme_constant_override("margin_left", 12)
	hm.add_theme_constant_override("margin_right", 12)
	hm.add_child(head)
	list.add_child(hm)
	for a: Array in Bindings.ACTIONS:
		var row := _row(list, String(a[1]))
		for device: String in Bindings.DEVICES:
			for slot in Bindings.SLOTS:
				var b := Ui.button("", Ui.NEON, false, 15)
				b.custom_minimum_size = Vector2(136, 32)
				b.clip_text = true
				b.pressed.connect(begin_capture.bind(String(a[0]), device, slot))
				b.gui_input.connect(_on_bind_gui_input.bind(String(a[0]), device, slot))
				_watch_focus(b, row)
				row.get_child(0).add_child(b)
				bind_buttons["%s|%s|%d" % [a[0], device, slot]] = b
	var keys := Ui.action_button("RESET KEYS AND BUTTONS", Ui.NEON, false, 15)
	keys.size_flags_horizontal = Control.SIZE_SHRINK_END
	keys.custom_minimum_size = Vector2(0, 38)
	keys.pressed.connect(reset_bindings)
	controls["reset_bindings"] = keys
	var km := Ui.margin(6)
	km.add_child(keys)
	list.add_child(km)

func _build_camera(list: VBoxContainer) -> void:
	_slider(list, "camera", "fov", "Field of view", GameSettings.FOV_MIN, GameSettings.FOV_MAX, 1.0, "%d°")
	_toggle(list, "camera", "fov_kick", "View widens with speed and Flow")
	_toggle(list, "camera", "camera_roll", "Camera roll into a strafe")
	_toggle(list, "camera", "landing_dip", "Landing dip and take-off push")
	_toggle(list, "camera", "camera_shake", "Camera shake")
	_toggle(list, "camera", "motion_blur", "Motion blur at speed (screen edges)")
	_toggle(list, "camera", "head_bob", "Head bob with each step")
	_toggle(list, "camera", "speed_lines", "Speed streaks at the screen's edge")
	_slider(list, "camera", "speed_effects", "Speed effects strength", 0.0, GameSettings.EFFECTS_MAX, 0.05, PERCENT)
	_toggle(list, "camera", "hands", "Hands")
	_toggle(list, "camera", "hand_sway", "Hand sway")

func _build_sound(list: VBoxContainer) -> void:
	_slider(list, "sound", "master_volume", "Master volume", 0.0, 1.0, 0.05, PERCENT)
	_slider(list, "sound", "music_volume", "Music volume", 0.0, 1.0, 0.05, PERCENT)
	_slider(list, "sound", "effects_volume", "Effects volume", 0.0, 1.0, 0.05, PERCENT)
	_slider(list, "sound", "voice_volume", "Voice volume", 0.0, 1.0, 0.05, PERCENT)
	_toggle(list, "sound", "subtitles", "Subtitles")
	_choice(list, "sound", "commentary", "Commentary", [["full", "Full"], ["less", "Less"], ["story", "Story only"], ["off", "Off"]])
	_slider(list, "sound", "subtitle_size", "Subtitle size", GameSettings.SUBTITLE_SIZE_MIN, GameSettings.SUBTITLE_SIZE_MAX, 0.1, PERCENT)
	_toggle(list, "sound", "wind", "Wind noise that rises with speed")

func _build_video(list: VBoxContainer) -> void:
	if not OS.has_feature("web"):
		_choice(list, "video", "window_mode", "Window mode", [["windowed", "Window"], ["fullscreen", "Fullscreen"], ["exclusive", "Exclusive fullscreen"]])
	_slider(list, "video", "resolution_scale", "Resolution scale", GameSettings.SCALE_MIN, GameSettings.SCALE_MAX, 0.05, PERCENT)
	if not OS.has_feature("web"):
		_toggle(list, "video", "vsync", "Vertical sync")
	_toggle(list, "video", "ghost", "Ghost of your best run")
	_toggle(list, "video", "roadside", "Roadside lamp posts, lane dashes and signs")
	_choice(list, "video", "look_quality", "Scenery and lights", [["low", "Low"], ["medium", "Medium"], ["high", "High"]])
	_slider(list, "video", "hud_scale", "HUD size", GameSettings.HUD_SCALE_MIN, GameSettings.HUD_SCALE_MAX, 0.05, PERCENT)
	_toggle(list, "video", "trick_callouts", "Trick call-outs beside the crosshair")
	_choice(list, "video", "colour_mode", "Colour-blind signals", [["normal", "Off"], ["red_green", "Red-green"], ["blue_yellow", "Blue-yellow"]])
	_toggle(list, "video", "reduce_flashing", "Reduce flashing")

## The feel of the game as numbers. A preset sets the eight movement numbers
## together; a slider changes one, and the preset then reads Custom.
func _build_tuning(list: VBoxContainer) -> void:
	_choice(list, "tuning", PRESET, "Preset", [])
	for spec: Array in Tuning.SLIDERS:
		_slider(list, "tuning", TUNING + String(spec[0]), String(spec[1]), float(spec[2]), float(spec[3]), float(spec[4]), String(spec[5]))
	_slider(list, "tuning", TUNING + "fov", "Field of view", GameSettings.FOV_MIN, GameSettings.FOV_MAX, 1.0, "%d°")
	_slider(list, "tuning", TUNING + "speed_effects", "Speed effects strength", 0.0, GameSettings.EFFECTS_MAX, 0.05, PERCENT)
	var row := _row(list, "Copy values")
	copy_button = Ui.action_button("COPY", Ui.AMBER, false, 16)
	copy_button.custom_minimum_size = Vector2(280, 34)
	copy_button.pressed.connect(copy_values)
	_watch_focus(copy_button, row)
	row.get_child(0).add_child(copy_button)
	controls[TUNING + "copy"] = copy_button
	values_line = Ui.label("", 14, Ui.AMBER)
	values_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	values_line.custom_minimum_size = Vector2(600, 0)
	var lm := Ui.margin(6)
	lm.add_theme_constant_override("margin_left", 12)
	lm.add_theme_constant_override("margin_right", 12)
	lm.add_child(values_line)
	list.add_child(lm)
	var where := Ui.label("The same line is kept in %s" % values_file(), 13, Ui.MUTED)
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	where_line = where
	where.custom_minimum_size = Vector2(600, 0)
	var wm := Ui.margin(0)
	wm.add_theme_constant_override("margin_left", 12)
	wm.add_theme_constant_override("margin_right", 12)
	wm.add_child(where)
	list.add_child(wm)
	var how := Ui.label("A change takes effect at once. The spacing of the traffic (in a level, its speed too) follows at the next restart from the start.", 13, Ui.MUTED)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size = Vector2(600, 0)
	var hm := Ui.margin(0)
	hm.add_theme_constant_override("margin_left", 12)
	hm.add_theme_constant_override("margin_right", 12)
	hm.add_child(how)
	list.add_child(hm)

## The values as one line (what the Copy button copies and the text file holds).
func values_text() -> String:
	return tuning.line(settings)

## Where the values line is kept as a text file, as a path a person can open.
static func values_file() -> String:
	return shown_values_file if shown_values_file != "" else ProjectSettings.globalize_path(Tuning.note_path())

## Put the values line on the clipboard (where there is one) and in the file.
## The one-line note shortens the path in the middle to fit; the page shows it
## whole (wrapped), and so does the note's tooltip.
func copy_values() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(values_text())
	tuning.write_note(settings)
	var path := values_file()
	note.text = fit_middle("Copied. Also in ", path, note)
	note.tooltip_text = path
	where_line.text = "The same line is kept in %s" % path

## `prefix` + `path`, with as much of the path's middle left out (as "...") as
## it takes to fit `label` on one line. The end of the path (the file and its
## folders) is kept before its start.
static func fit_middle(prefix: String, path: String, label: Label) -> String:
	var whole := prefix + path
	var width := label.size.x
	var font := label.get_theme_font("font")
	var fs := label.get_theme_font_size("font_size")
	if width <= 0.0 or font == null or font.get_string_size(whole, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return whole
	var n := path.length()
	for keep in range(n - 1, 0, -1):
		var tail := ceili(keep * 0.6)
		var text := prefix + path.left(keep - tail) + "..." + path.right(tail)
		if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
			return text
	return prefix + "..." + path.get_file()

func _on_view_changed() -> void:
	tuning.write_note(settings)           # the field of view and the effects strength are part of the line

# --- Rows -----------------------------------------------------------------------

## One row: the label at the start, the control (and its value) at the end of
## the same line; the row lights up while its control has focus.
func _row(list: VBoxContainer, text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _row_box(false))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var l := Ui.label(text, 17, Ui.INK)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return p

func _row_box(lit: bool) -> StyleBoxFlat:
	var s := Ui.box(Color(Ui.NEON, 0.08) if lit else Color(0, 0, 0, 0), Color(Ui.NEON, 0.5) if lit else Color(0, 0, 0, 0), 1, 6)
	s.shadow_size = 0
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s

func _watch_focus(c: Control, row: PanelContainer) -> void:
	c.focus_entered.connect(func() -> void: row.add_theme_stylebox_override("panel", _row_box(true)))
	c.focus_exited.connect(func() -> void: row.add_theme_stylebox_override("panel", _row_box(false)))
	c.mouse_entered.connect(func() -> void:
		if c.is_visible_in_tree() and capture.is_empty():
			c.grab_focus())

func _first_of(p: String, c: Control) -> void:
	if not _first.has(p):
		_first[p] = c

func _slider(list: VBoxContainer, p: String, key: String, text: String, lo: float, hi: float, step: float, fmt: String) -> void:
	var row := _row(list, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(280, 32)
	s.focus_mode = Control.FOCUS_ALL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Ui.style_slider(s)
	s.value_changed.connect(_on_slider.bind(key))
	_watch_focus(s, row)
	row.get_child(0).add_child(s)
	var val := Ui.label("", 17, Ui.INK, true)
	val.custom_minimum_size = Vector2(64, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.get_child(0).add_child(val)
	controls[key] = s
	_values[key] = val
	_formats[key] = fmt
	_first_of(p, s)

func _toggle(list: VBoxContainer, p: String, key: String, text: String) -> void:
	var row := _row(list, text)
	var t := CheckButton.new()
	t.focus_mode = Control.FOCUS_ALL
	t.custom_minimum_size = Vector2(120, 32)
	t.add_theme_font_size_override("font_size", 16)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.add_theme_color_override(c, Ui.INK)
	var focus := Ui.box(Color(Ui.NEON, 0.12), Ui.NEON, 2, 6)
	focus.shadow_size = 0
	t.add_theme_stylebox_override("focus", focus)
	Ui.style_switch(t)
	t.toggled.connect(_on_toggle.bind(key))
	_watch_focus(t, row)
	row.get_child(0).add_child(t)
	controls[key] = t
	_first_of(p, t)

func _choice(list: VBoxContainer, p: String, key: String, text: String, options: Array) -> void:
	var row := _row(list, text)
	var b := Ui.button("", Ui.NEON, false, 16)
	b.custom_minimum_size = Vector2(280, 34)
	b.pressed.connect(step_choice.bind(key, 1))
	b.gui_input.connect(_on_choice_gui_input.bind(key))
	_watch_focus(b, row)
	row.get_child(0).add_child(b)
	controls[key] = b
	_choices[key] = options
	_first_of(p, b)

# --- Pages and values ------------------------------------------------------------

func show_page(p: String, focus := true) -> void:
	page = p
	for id: String in _pages:
		(_pages[id] as Control).visible = id == p
		Ui.style_button(tab_buttons[id], Ui.NEON, id == p)
	if focus:
		Ui.focus_later(_first.get(p, back_button))

func open_default() -> void:
	show_page(page, true)

func step_page(d: int) -> void:
	var ids := PAGES.map(func(x: Array) -> String: return x[0])
	show_page(ids[posmod(ids.find(page) + d, ids.size())], true)

func step_choice(key: String, d: int) -> void:
	if key == PRESET:
		tuning.step_preset(d)
		note.text = "Preset: %s." % tuning.title()
		return
	var options: Array = _choices[key]
	var i := options.map(func(o: Array) -> String: return o[0]).find(String(settings.get_value(key)))
	settings.set_value(key, options[posmod(i + d, options.size())][0])

## Every setting on this page back to its default (keys have their own reset).
## On the Tuning page: the default preset, field of view and effects strength.
func reset_page() -> void:
	if page == "tuning":
		tuning.apply_preset(Tuning.DEFAULT)
		settings.set("speed_effects", GameSettings.DEFAULTS.speed_effects)
		settings.set_value("fov", GameSettings.DEFAULTS.fov)
		note.text = "Tuning back to the default preset (%s)." % tuning.title()
		return
	for key: String in controls:
		if key in GameSettings.DEFAULTS and _page_of(key) == page:
			settings.set(key, GameSettings.default_value(key))
	settings.set_value("fov", settings.fov)        # one change signal and save for the lot
	if page == "controls":
		reset_bindings()
	note.text = "%s page back to defaults." % page.capitalize()

func reset_bindings() -> void:
	Bindings.reset_all(settings)
	note.text = "Every key and button is back to its default."

func _page_of(key: String) -> String:
	for id: String in _pages:
		if _is_under(controls[key], _pages[id]):
			return id
	return ""

static func _is_under(c: Node, parent: Node) -> bool:
	var n := c
	while n != null:
		if n == parent:
			return true
		n = n.get_parent()
	return false

func _sync() -> void:
	_syncing = true
	for key: String in controls:
		var c: Control = controls[key]
		if key == PRESET:
			(c as Button).text = "‹    %s    ›" % tuning.title()
			continue
		if key.begins_with(TUNING) and c is HSlider:
			var value := _tuning_value(key)
			(c as HSlider).set_value_no_signal(value)
			(_values[key] as Label).text = _format(key, value)
			continue
		if not key in GameSettings.DEFAULTS:
			continue
		var v: Variant = settings.get_value(key)
		if c is HSlider:
			(c as HSlider).set_value_no_signal(float(v))
			(_values[key] as Label).text = _format(key, float(v))
		elif c is CheckButton:
			(c as CheckButton).set_pressed_no_signal(bool(v))
			(c as CheckButton).text = "ON" if bool(v) else "OFF"
		elif _choices.has(key):
			var label := String(v)
			for o: Array in _choices[key]:
				if o[0] == v:
					label = o[1]
			(c as Button).text = "‹    %s    ›" % label
	for k: String in bind_buttons:
		var p := k.split("|")
		var code: String = Bindings.codes(settings, p[0], p[1])[int(p[2])]
		var b: Button = bind_buttons[k]
		b.text = Bindings.name_of(code)
		b.tooltip_text = "%s: %s" % [Bindings.label(p[0]), b.text]
	if values_line != null:
		values_line.text = values_text()
	_syncing = false

## A Tuning page slider's value: a movement number, or one of the two view
## settings shown there too.
func _tuning_value(key: String) -> float:
	var name := key.trim_prefix(TUNING)
	return float(settings.get_value(name)) if name in GameSettings.DEFAULTS else tuning.get_value(name)

func _format(key: String, v: float) -> String:
	var fmt: String = _formats[key]
	if fmt == PERCENT:
		return "%d%%" % roundi(v * 100.0)
	if fmt == "%d°":
		return "%d°" % roundi(v)
	return fmt % v

func _on_slider(value: float, key: String) -> void:
	if _syncing:
		return
	if key.begins_with(TUNING):
		var name := key.trim_prefix(TUNING)
		if name in GameSettings.DEFAULTS:
			settings.set_value(name, value)
		else:
			tuning.set_value(name, value)
	else:
		settings.set_value(key, value)

func _on_toggle(on: bool, key: String) -> void:
	if not _syncing:
		settings.set_value(key, on)

func _on_choice_gui_input(event: InputEvent, key: String) -> void:
	if event.is_action_pressed("ui_left", true):
		step_choice(key, -1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		step_choice(key, 1)
		accept_event()

# --- Rebinding --------------------------------------------------------------------

func begin_capture(action: String, device: String, slot: int) -> void:
	capture = {"action": action, "device": device, "slot": slot}
	_prompt_text.text = "Press a %s for %s\n\nEsc: cancel" % [
		"key or mouse button" if device == "kbm" else "gamepad button, trigger or stick direction",
		Bindings.label(action).to_upper()]
	_prompt.visible = true

func cancel_capture() -> void:
	capture = {}
	_prompt.visible = false

## Bind a code to the slot being captured (the input path calls this; tests may too).
func finish_capture(code: String) -> void:
	if capture.is_empty():
		return
	var c := capture
	var b: Button = bind_buttons["%s|%s|%d" % [c.action, c.device, c.slot]]
	var r := Bindings.set_binding(settings, c.action, c.device, c.slot, code)
	if r.has("refused"):
		note.text = String(r.refused) + "."
		return                            # keep listening
	cancel_capture()
	if String(r.swapped) != "":
		if String(r.gave) != "":
			note.text = "%s is now %s.  %s moved to %s." % [Bindings.label(c.action), Bindings.name_of(code), Bindings.label(r.swapped), Bindings.name_of(r.gave)]
		else:
			note.text = "%s is now %s.  %s lost it and has no %s binding there." % [Bindings.label(c.action), Bindings.name_of(code), Bindings.label(r.swapped), "key" if c.device == "kbm" else "button"]
	else:
		note.text = "%s is now %s." % [Bindings.label(c.action), Bindings.name_of(code)]
	Ui.focus_later(b)

func _on_bind_gui_input(event: InputEvent, action: String, device: String, slot: int) -> void:
	if not capture.is_empty():
		return
	var clear := false
	if event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_DELETE:
		clear = true
	elif event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_X:
		clear = true
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		clear = true
	if clear:
		Bindings.clear(settings, action, device, slot)
		note.text = "%s: slot emptied." % Bindings.label(action)
		accept_event()

func _build_prompt() -> void:
	_prompt = Ui.panel(Vector2(520, 0), Color(0.03, 0.04, 0.09, 0.98), Ui.AMBER, 26)
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BOTH
	_prompt.visible = false
	_prompt.mouse_filter = Control.MOUSE_FILTER_STOP
	_prompt_text = Ui.label("", 20, Ui.INK, true)
	_prompt_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_child(_prompt_text)
	add_child(_prompt)

func close() -> void:
	cancel_capture()
	closed.emit()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or capture.is_empty():
		return
	# While capturing, every input goes to the binding and nothing else.
	if event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		if event.pressed:
			cancel_capture()
			note.text = "Nothing changed."
		return
	var code := Bindings.code_of(event)
	if code == "":
		return
	if Bindings.device_of(code) != capture.device:
		if capture.device == "pad" and event is InputEventMouseButton:
			cancel_capture()
			note.text = "Nothing changed."
		return
	finish_capture(code)

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		close()
	elif LevelSelect._pressed(event, KEY_Q, JOY_BUTTON_LEFT_SHOULDER):
		step_page(-1)
	elif LevelSelect._pressed(event, KEY_E, JOY_BUTTON_RIGHT_SHOULDER):
		step_page(1)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
