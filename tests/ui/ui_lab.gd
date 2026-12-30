## Helpers for the menu tests: start the real App on scratch save files and
## send real input events (keys, gamepad buttons, mouse clicks) through
## Input.parse_input_event, so every press goes through the same path as a
## player's. Waits count frames until a condition holds; nothing waits on a
## clock.
class_name UiLab
extends RefCounted

const SETTINGS_FILE := "user://test-ui-settings.cfg"
const PROGRESS_FILE := "user://test-ui-progress.json"

var tree: SceneTree
var app: App

static func fresh_files() -> void:
	for f in [SETTINGS_FILE, PROGRESS_FILE]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))

## Start App as the game does (the main scene), on scratch files.
func start(p_tree: SceneTree) -> App:
	tree = p_tree
	tree.root.size = Vector2i(1280, 720)         # a headless window is 64x64 otherwise
	GameSettings.path = SETTINGS_FILE
	App.progress_path = PROGRESS_FILE
	app = (load("res://src/ui/app.tscn") as PackedScene).instantiate()
	tree.root.add_child(app)
	await frames(3)
	return app

## Free App and forget the loaded settings: the next start() reads the files
## again, as a new game process would.
func stop() -> void:
	app.queue_free()
	app = null
	GameSettings.drop_shared()
	await frames(2)

func frames(n: int) -> void:
	for i in n:
		await tree.process_frame

func physics(n: int) -> void:
	for i in n:
		await tree.physics_frame

## Wait (up to `limit` frames) until cond returns true. Returns whether it did.
func until(cond: Callable, limit := 240) -> bool:
	for i in limit:
		if cond.call():
			return true
		await tree.process_frame
	return bool(cond.call())

func key(k: Key, hold_frames := 1) -> void:
	await key_down(k)
	await frames(hold_frames)
	await key_up(k)

func key_down(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await frames(1)

func key_up(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = false
	Input.parse_input_event(e)
	await frames(1)

func pad(button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = button
	e.pressed = true
	e.pressure = 1.0
	Input.parse_input_event(e)
	await frames(1)
	var r := InputEventJoypadButton.new()
	r.device = 0
	r.button_index = button
	r.pressed = false
	Input.parse_input_event(r)
	await frames(1)

func stick(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	await frames(1)
	var r := InputEventJoypadMotion.new()
	r.device = 0
	r.axis = axis
	r.axis_value = 0.0
	Input.parse_input_event(r)
	await frames(1)

## A left click (or another button) at the middle of a control.
func click(c: Control, button := MOUSE_BUTTON_LEFT) -> void:
	var at := c.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	await frames(1)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = at
		e.global_position = at
		e.pressed = pressed
		if pressed:
			e.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		Input.parse_input_event(e)
		await frames(1)

func focused() -> Control:
	return tree.root.gui_get_focus_owner()

## Every visible control under `root` lies inside the screen (scroll pages may
## hold more than they show). Returns the names of those that do not.
func outside_screen(root: Control) -> Array:
	var screen := Rect2(Vector2.ZERO, root.get_viewport_rect().size).grow(0.5)
	var bad := []
	_walk(root, screen, bad)
	return bad

func _walk(c: Node, screen: Rect2, bad: Array) -> void:
	if c is ScrollContainer:
		var r := (c as Control).get_global_rect()
		if not screen.encloses(r):
			bad.append("%s %s" % [c.get_path(), r])
		return
	if c is Control:
		var ctl := c as Control
		if not ctl.visible:
			return
		var r := ctl.get_global_rect()
		if r.size.x > 0.0 and r.size.y > 0.0 and not screen.encloses(r):
			bad.append("%s %s" % [String(c.get_path()).get_file(), r])
	for k in c.get_children():
		_walk(k, screen, bad)

## Labels whose text does not fit their box (cut off or overflowing).
func clipped_labels(root: Node) -> Array:
	var bad := []
	_labels(root, bad)
	return bad

func _labels(c: Node, bad: Array) -> void:
	if c is CanvasItem and not (c as CanvasItem).visible:
		return
	if c is Label:
		var l := c as Label
		if l.text != "" and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var font := l.get_theme_font("font")
			var fs := l.get_theme_font_size("font_size")
			var widest := 0.0
			for line in l.text.split("\n"):
				widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			if widest > l.size.x + 1.0:
				bad.append("%s '%s' %.0f > %.0f" % [l.name, l.text.left(30), widest, l.size.x])
	if c is Button:
		var b := c as Button
		if b.text != "" and not b.clip_text:
			var font := b.get_theme_font("font")
			var fs := b.get_theme_font_size("font_size")
			var w := font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var sb := b.get_theme_stylebox("normal")
			if w + sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT) > b.size.x + 1.0:
				bad.append("button '%s'" % b.text.left(30))
	for k in c.get_children():
		_labels(k, bad)
