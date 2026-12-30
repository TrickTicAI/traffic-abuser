## The menus' shared look, carried over from the first version's reviewed menu
## style: a night port in
## sodium orange and sensor cyan on deep blue-black. Every screen builds its
## controls from here so focus, panels and buttons read the same everywhere.
##
## Sizes are for the 1280x720 base canvas; the project stretches the canvas
## (canvas_items), so 1080p draws everything 1.5 times larger and 1440p twice.
class_name Ui

const NEON := Color(0.25, 0.95, 1.0)          # the sensor-bar cyan of every driverless cab
const AMBER := Color(1.0, 0.58, 0.22)         # sodium lamps
const INK := Color(0.93, 0.94, 0.98)
const MUTED := Color(0.66, 0.69, 0.8)
const GOOD := Color(0.45, 1.0, 0.6)
const BAD := Color(1.0, 0.42, 0.38)
const GOLD := Color(1.0, 0.8, 0.25)
const NIGHT := Color(0.02, 0.02, 0.06)
const PANEL := Color(0.05, 0.06, 0.12, 0.92)
const EDGE := Color(1, 1, 1, 0.12)
const LOGO := "res://assets/ui/face/logo.png"
const FACE_FONT := "res://assets/ui/fonts/Anton-Regular.ttf"
const MENU_LEAN := 0.21                         # the logo's forward lean (12 degrees) on menu buttons

const WORLDS := [
	{"n": 1, "title": "Night Shift", "place": "The port freeway at night"},
	{"n": 2, "title": "Dry Run", "place": "A desert canyon highway at dawn"},
	{"n": 3, "title": "Cold Chain", "place": "A mountain pass in a blizzard"},
	{"n": 4, "title": "Meltdown", "place": "The refinery"},
	{"n": 5, "title": "Dispatch", "place": "The freight AI's sky terminal"},
]

## What the menus last asked of the mouse: captured for play, visible for a
## menu. Headless runs have no mouse, so tests read this instead.
static var mouse_captured := false

static func set_mouse(captured: bool) -> void:
	mouse_captured = captured
	# A delayed capture after loading is outside the browser's user gesture.
	# Game handles a real click on the play field.
	if captured and OS.has_feature("web"):
		return
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE

## Godot's built-in menu actions have no gamepad buttons for accept and
## cancel: add A and B (once), so every menu works with a pad.
static func install_menu_inputs() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var has := false
		for e in InputMap.action_get_events(pair[0]):
			if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == pair[1]:
				has = true
		if not has:
			var ev := InputEventJoypadButton.new()
			ev.device = -1
			ev.button_index = pair[1]
			InputMap.action_add_event(pair[0], ev)

static func label(text: String, size: int, color := INK, bold := false) -> Label:
	return dress(Label.new(), text, size, color, bold)

static func dress(l: Label, text: String, size: int, color := INK, bold := false) -> Label:
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_constant_override("outline_size", 1)
		l.add_theme_color_override("font_outline_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## A title or section heading in the logo's lettering (Anton capitals). Anton's
## line is 1.5 em tall (room for accents above the capitals); a heading of
## capitals trims it to about 1.15 em, so it takes the room a body label did.
static func heading(text: String, size: int, color := INK, spacing := 1) -> Label:
	var l := label(text, size, color)
	var f := face_font(spacing)
	f.spacing_top = -roundi(size * 0.22)
	f.spacing_bottom = -roundi(size * 0.13)
	l.add_theme_font_override("font", f)
	return l

static func set_color(l: Label, color: Color) -> void:
	l.add_theme_color_override("font_color", color)
	if l.has_theme_constant_override("outline_size"):
		l.add_theme_color_override("font_outline_color", color)

static func box(bg: Color, border: Color, width: int, radius := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	if border.a > 0.5 and width >= 2:
		s.shadow_color = Color(border, 0.35)
		s.shadow_size = 8
	return s

## The first version's night backdrop under a dark shade, filling root.
static func backdrop(root: Control, shade := 0.72, picture := "res://assets/ui/backdrop.webp") -> TextureRect:
	var back := TextureRect.new()
	back.texture = load(picture)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(back)
	var dark := ColorRect.new()
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.color = Color(NIGHT, shade)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dark)
	return back

static func panel(min_size := Vector2.ZERO, bg := PANEL, border := EDGE, padding := 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = min_size
	var s := box(bg, border, 1 if border.a < 0.5 else 2)
	s.set_content_margin_all(padding)
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

## A menu button: dark with a thin edge, lit in the accent colour on hover and
## focus (a thick bright edge, so keyboard and pad focus is always visible);
## primary buttons are filled with the accent.
static func button(text: String, accent := NEON, primary := false, size := 20) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", size)
	style_button(b, accent, primary)
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and b.is_visible_in_tree():
			b.grab_focus())
	return b

## An action or tab button in the logo's style (BACK, PLAY, a difficulty or
## a settings page): Anton capitals on a slab that leans like the main menu's.
## `primary` marks the chosen tab or the main action: accent text, accent bar
## and a tinted slab. Focus and hover are the menus' amber fill with dark text.
static func action_button(text: String, accent := NEON, primary := false, size := 18) -> Button:
	var b := button(text, accent, primary, size + 2)
	b.set_meta("face", true)
	b.add_theme_font_override("font", face_font(2))
	style_button(b, accent, primary)
	return b

static func style_button(b: Button, accent: Color, primary := false, radius := 3) -> void:
	if b.get_meta("face", false):
		_style_slab(b, accent, primary)
		return
	var pad := func(s: StyleBoxFlat) -> StyleBoxFlat:
		s.content_margin_top = 8
		s.content_margin_bottom = 8
		s.content_margin_left = 18
		s.content_margin_right = 18
		return s
	var bg := Color(accent, 0.22) if primary else Color(0.06, 0.07, 0.13, 0.92)
	var normal: StyleBoxFlat = pad.call(box(bg, Color(accent, 0.75) if primary else Color(1, 1, 1, 0.18), 2 if primary else 1, radius))
	normal.shadow_size = 0
	var hover: StyleBoxFlat = pad.call(box(Color(accent, 0.3) if primary else Color(accent, 0.12), Color(accent, 0.8), 2, radius))
	hover.shadow_size = 0
	var focus: StyleBoxFlat = pad.call(box(Color(accent, 0.36) if primary else Color(accent, 0.18), accent, 3, radius))
	var off: StyleBoxFlat = pad.call(box(Color(0.04, 0.04, 0.07, 0.9), Color(1, 1, 1, 0.08), 1, radius))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", focus)
	b.add_theme_stylebox_override("hover_pressed", focus)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", off)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, INK)
	b.add_theme_color_override("font_disabled_color", Color(MUTED, 0.6))

static func _style_slab(b: Button, accent: Color, primary: bool) -> void:
	var slab := func(bg: Color, bar: Color) -> StyleBoxFlat:
		var st := StyleBoxFlat.new()
		st.bg_color = bg
		st.skew = Vector2(MENU_LEAN, 0.0)
		st.border_width_left = 5
		st.border_color = bar
		st.content_margin_left = 22
		st.content_margin_right = 20
		st.content_margin_top = 6
		st.content_margin_bottom = 6
		st.anti_aliasing = true
		return st
	var normal: StyleBoxFlat = slab.call(Color(accent, 0.22) if primary else Color(NIGHT, 0.82), accent if primary else Color(accent, 0.4))
	var lit: StyleBoxFlat = slab.call(AMBER, Color(1.0, 0.85, 0.6))
	var pressed: StyleBoxFlat = slab.call(AMBER.darkened(0.15), Color(1.0, 0.85, 0.6))
	var off: StyleBoxFlat = slab.call(Color(NIGHT, 0.55), Color(1, 1, 1, 0.08))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_color_override("font_color", accent if primary else INK)
	for c in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, NIGHT)
	b.add_theme_color_override("font_disabled_color", Color(MUTED, 0.55))

## The game's logo (art/face, direction A chosen by the maintainer),
## `width` wide at the 1280 x 720 base.
static func logo(width := 560.0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(LOGO)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	t.custom_minimum_size = Vector2(width, width * 0.35)
	t.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

## The logo's lettering (Anton) at `spacing` extra pixels between letters.
static func face_font(spacing := 2) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load(FACE_FONT)
	f.spacing_glyph = spacing
	return f

## A main-menu button in the logo's style: Anton capitals on a dark slab that
## leans forward like the lettering, with a coloured bar on its left edge.
## Focus and hover fill it with the accent and turn the text dark (the
## keyboard and pad focus is the one bright slab in the list); a primary
## button (Continue) has an amber bar and amber text when not focused.
static func menu_button(text: String, primary := false, size := 26) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", face_font())
	b.add_theme_font_size_override("font_size", size)
	var slab := func(bg: Color, bar: Color, bar_width: int) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.skew = Vector2(MENU_LEAN, 0.0)
		s.border_width_left = bar_width
		s.border_color = bar
		s.content_margin_left = 30
		s.content_margin_right = 24
		s.content_margin_top = 6
		s.content_margin_bottom = 6
		s.anti_aliasing = true
		return s
	var accent := AMBER if primary else NEON
	var normal: StyleBoxFlat = slab.call(Color(NIGHT, 0.82), Color(accent, 0.9 if primary else 0.45), 6)
	var lit: StyleBoxFlat = slab.call(AMBER, Color(1.0, 0.85, 0.6), 6)
	var pressed: StyleBoxFlat = slab.call(AMBER.darkened(0.15), Color(1.0, 0.85, 0.6), 6)
	var off: StyleBoxFlat = slab.call(Color(NIGHT, 0.6), Color(1, 1, 1, 0.1), 6)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_color_override("font_color", AMBER if primary else INK)
	for c in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, NIGHT)
	b.add_theme_color_override("font_disabled_color", Color(MUTED, 0.6))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and b.is_visible_in_tree():
			b.grab_focus())
	return b

## A focus ring drawn over a whole card (a Button used as a card).
static func card_styles(b: Button, accent := NEON) -> void:
	var normal := box(Color(0.05, 0.06, 0.12, 0.9), Color(accent, 0.28), 1)
	normal.border_width_left = 4
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", box(Color(0.07, 0.09, 0.16, 0.95), Color(accent, 0.7), 2))
	b.add_theme_stylebox_override("pressed", box(Color(0.07, 0.09, 0.16, 0.95), accent, 3))
	b.add_theme_stylebox_override("hover_pressed", box(Color(0.07, 0.09, 0.16, 0.95), accent, 3))
	var ring := box(Color(accent, 0.12), accent, 3)
	ring.border_width_left = 6
	ring.shadow_size = 0
	b.add_theme_stylebox_override("focus", ring)
	b.add_theme_stylebox_override("disabled", box(Color(0.04, 0.04, 0.07, 0.9), Color(1, 1, 1, 0.06), 1))

## A slider with a visible track, a bright grabber and a focus ring.
static func style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.16)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(AMBER, 0.9)
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var ring := box(Color(0, 0, 0, 0), NEON, 2, 6)
	ring.draw_center = false
	ring.shadow_size = 0
	ring.expand_margin_left = 6
	ring.expand_margin_right = 6
	ring.expand_margin_top = 4
	ring.expand_margin_bottom = 4
	s.add_theme_stylebox_override("focus", ring)
	s.add_theme_icon_override("grabber", _dot(18, INK))
	s.add_theme_icon_override("grabber_highlight", _dot(18, NEON))

## A switch (CheckButton) drawn as a pill: grey with the knob left when off,
## amber with the knob right when on, large enough to read at a glance.
static func style_switch(t: CheckButton) -> void:
	t.add_theme_icon_override("unchecked", _pill(false))
	t.add_theme_icon_override("checked", _pill(true))
	t.add_theme_icon_override("unchecked_mirrored", _pill(false))
	t.add_theme_icon_override("checked_mirrored", _pill(true))
	t.add_theme_icon_override("unchecked_disabled", _pill(false))
	t.add_theme_icon_override("checked_disabled", _pill(true))

static func _pill(on: bool) -> ImageTexture:
	var w := 52
	var h := 26
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var track := Color(AMBER, 0.95) if on else Color(0.32, 0.34, 0.42)
	var knob := INK
	var r := h * 0.5
	var kx := w - r if on else r
	for y in h:
		for x in w:
			var px := Vector2(x + 0.5, y + 0.5)
			var cx := clampf(px.x, r, w - r)
			var d := px.distance_to(Vector2(cx, r))
			var c := Color(track, clampf(r - d, 0.0, 1.0))
			var kd := px.distance_to(Vector2(kx, r))
			var ka := clampf(r - 3.0 - kd, 0.0, 1.0)
			if ka > 0.0:
				c = c.blend(Color(knob, ka))
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

static func _dot(size: int, color: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(color, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

## A small rounded tag ("NEW BEST", "RANK A").
static func tag(text: String, color: Color, size := 14) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(Color(color, 0.18), Color(color, 0.8), 1, 6)
	s.shadow_size = 0
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, size, color.lightened(0.25), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

static func spacer(horizontal := true) -> Control:
	var c := Control.new()
	if horizontal:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func rule(color := EDGE, height := 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## The bar of key hints at the foot of a screen.
## A footer of key hints that follows the device in use (InputGlyphs): `kbm`
## for keyboard and mouse, `pad` for a gamepad (the same when not given);
## {action} in either is the player's binding for it.
static func hints(kbm: String, pad := "") -> Label:
	var l := InputGlyphs.Hint.new()
	dress(l, "", 15, MUTED)
	l.set_lines(kbm, pad if pad != "" else kbm)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## A margin container with the same padding on every side.
static func margin(all: int) -> MarginContainer:
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, all)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m

## 1240 -> "1,240".
static func thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

## 41.237 -> "41.24 s"; 83.5 -> "1:23.50".
static func time_text(seconds: float) -> String:
	if seconds == INF or seconds < 0.0:
		return "—"
	if seconds < 60.0:
		return "%.2f s" % seconds
	return "%d:%05.2f" % [int(seconds) / 60, fmod(seconds, 60.0)]

## "+0.21" / "-0.35" for a split against a best.
static func delta_text(d: float) -> String:
	return ("+%.2f" if d >= 0.0 else "-%.2f") % absf(d)

static func star_words(n: int) -> String:
	return ["no stars", "one star", "two stars", "three stars"][clampi(n, 0, 3)]

## Grab focus on the next frame (after layout), if the control still shows.
static func focus_later(c: Control) -> void:
	if c == null:
		return
	(func() -> void:
		if is_instance_valid(c) and c.is_visible_in_tree():
			c.grab_focus()).call_deferred()
