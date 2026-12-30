## Which device the player is using now, and the names of their own bindings
## on it, for everything that shows a key or a button: the HUD's hints, the
## ability tiles, the teaching prompts, the failure strip, the menus' footers.
##
## The device is "kbm" (keyboard and mouse) or "pad" (any gamepad), switched by
## the last real input: a key, a mouse button or a mouse movement of more than
## MOUSE_MIN pixels says kbm; a gamepad button, or a stick or trigger pushed
## past MOTION_MIN, says pad (a resting stick's drift does not). A Watcher
## node sees every event (watch() puts one on the tree's root); notifier's
## `changed` signal tells whoever redraws text that the device changed.
##
## Names come from the InputMap as it is now (Bindings writes the player's
## saved bindings there), so a rebound key shows its new name at once:
##   key("jump")        "Space" or "A" (the first binding on the device in use;
##                      the other device's when this one has none)
##   cap("ability")     the short upper-case form for a key cap: "SHIFT", "RMB", "X", "LT"
##   move(), look()     "WASD" / "L-stick", "Mouse" / "R-stick"
##   fill("{jump} jump")  every {action} (and {move}, {look}) replaced by its name
##   text(kbm, pad)     the line for the device in use (menu footers)
class_name InputGlyphs
extends RefCounted

const KBM := "kbm"
const PAD := "pad"
const MOTION_MIN := 0.5
const MOUSE_MIN := 6.0

## The device in use now.
static var device := KBM
## Emits changed(device) when the device in use changes.
static var notifier := Notifier.new()
static var _watcher: Watcher = null

class Notifier extends RefCounted:
	signal changed(device: String)

## Sees every input event and notes the device. It stays the root's last
## child, so it sees an event before any other node can mark it handled.
class Watcher extends Node:
	func _init() -> void:
		name = "InputGlyphs"
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _ready() -> void:
		get_parent().child_order_changed.connect(_keep_last)
	func _keep_last() -> void:
		var parent := get_parent()
		if parent != null and get_index() != parent.get_child_count() - 1:
			parent.move_child.call_deferred(self, -1)
	func _input(event: InputEvent) -> void:
		InputGlyphs.note(event)

## Put the watcher on the tree's root (once; safe to call from any _ready).
static func watch(tree: SceneTree) -> void:
	if tree == null or (_watcher != null and is_instance_valid(_watcher)):
		return
	_watcher = Watcher.new()
	tree.root.add_child.call_deferred(_watcher)

## Note one input event: a real press or push switches the device.
static func note(event: InputEvent) -> void:
	var to := device_of(event)
	if to != "":
		use(to)

## The device an event says the player is using, or "" for one that says nothing
## (a release, a stick's drift, a small mouse movement, an action event).
static func device_of(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		return PAD if (event as InputEventJoypadButton).pressed else ""
	if event is InputEventJoypadMotion:
		return PAD if absf((event as InputEventJoypadMotion).axis_value) >= MOTION_MIN else ""
	if event is InputEventKey:
		return KBM if (event as InputEventKey).pressed else ""
	if event is InputEventMouseButton:
		return KBM if (event as InputEventMouseButton).pressed else ""
	if event is InputEventMouseMotion:
		return KBM if (event as InputEventMouseMotion).screen_relative.length() >= MOUSE_MIN else ""
	return ""

## Switch to a device (tests, and note()).
static func use(to: String) -> void:
	if to == device or not to in [KBM, PAD]:
		return
	device = to
	notifier.changed.emit(device)

static func is_pad() -> bool:
	return device == PAD

## The line for the device in use.
static func text(kbm: String, pad: String) -> String:
	return pad if device == PAD else kbm

## The name of the first binding of `action` on the device in use (or on
## `on`), the other device's when this one has none, "—" when neither has one.
static func key(action: String, on := "") -> String:
	var code := _code(action, on if on != "" else device)
	return Bindings.name_of(code)

## Whether `action` has a binding on the device in use (or on `on`).
static func has(action: String, on := "") -> bool:
	return InputMap.has_action(action) and not (Bindings._from_input_map(action).get(on if on != "" else device, []) as Array).is_empty()

## The short upper-case name for a key cap.
static func cap(action: String, on := "") -> String:
	var n := key(action, on)
	return String(SHORT.get(n, n)).to_upper()

const SHORT := {
	"Left mouse": "LMB", "Right mouse": "RMB", "Middle mouse": "MMB", "Wheel up": "WHEEL UP", "Wheel down": "WHEEL DN",
	"L-stick press": "LS", "R-stick press": "RS", "D-pad up": "D-UP", "D-pad down": "D-DOWN",
	"D-pad left": "D-LEFT", "D-pad right": "D-RIGHT", "Up arrow": "UP", "Down arrow": "DOWN",
	"Left arrow": "LEFT", "Right arrow": "RIGHT", "Backspace": "BKSP",
}

## The four movement bindings as one name: "WASD", "Arrows" or "L-stick" when
## they are the usual set, else the four names.
static func move(on := "") -> String:
	var d := on if on != "" else device
	var names: Array[String] = []
	for a in ["move_forward", "move_left", "move_back", "move_right"]:
		names.append(key(a, d))
	var joined := "".join(names)
	if joined == "WASD":
		return "WASD"
	if joined == "Up arrowLeft arrowDown arrowRight arrow":
		return "Arrows"
	if names == ["L-stick up", "L-stick left", "L-stick down", "L-stick right"]:
		return "L-stick"
	return " ".join(names)

static func look(on := "") -> String:
	return "R-stick" if (on if on != "" else device) == PAD else "Mouse"

## `template` with every {action} replaced by its binding's name on the device
## in use: "{jump} jump" -> "Space jump" or "A jump". {move} and {look} are the
## movement set and the look. An unknown name stays as written.
static func fill(template: String, on := "") -> String:
	var out := template
	var from := 0
	while true:
		var open := out.find("{", from)
		if open < 0:
			break
		var close := out.find("}", open)
		if close < 0:
			break
		var what := out.substr(open + 1, close - open - 1)
		var name := ""
		if what == "move":
			name = move(on)
		elif what == "look":
			name = look(on)
		elif InputMap.has_action(what):
			name = key(what, on)
		else:
			from = close + 1
			continue
		out = out.substr(0, open) + name + out.substr(close + 1)
		from = open + name.length()
	return out

static func _code(action: String, on: String) -> String:
	if not InputMap.has_action(action):
		return ""
	var codes := Bindings._from_input_map(action)
	var mine: Array = codes.get(on, [])
	if not mine.is_empty():
		return String(mine[0])
	var other: Array = codes.get(PAD if on == KBM else KBM, [])
	return String(other[0]) if not other.is_empty() else ""

## A label whose text follows the device in use: `kbm` and `pad` are fill()
## templates (Ui.hints makes the menus' footers with it).
class Hint extends Label:
	var kbm := ""
	var pad := ""
	func _enter_tree() -> void:
		if not InputGlyphs.notifier.changed.is_connected(refresh):
			InputGlyphs.notifier.changed.connect(refresh)
		refresh()
	func _exit_tree() -> void:
		if InputGlyphs.notifier.changed.is_connected(refresh):
			InputGlyphs.notifier.changed.disconnect(refresh)
	func set_lines(p_kbm: String, p_pad: String) -> void:
		kbm = p_kbm
		pad = p_pad
		refresh()
	func refresh(_device := "") -> void:
		text = InputGlyphs.fill(InputGlyphs.text(kbm, pad))
