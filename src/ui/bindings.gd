## Key, mouse and gamepad bindings for every game action, kept in the
## InputMap (what the game reads) and in GameSettings.bindings (what is saved).
##
## Controls.install() (core) creates the actions with their default events.
## Bindings.setup(settings) runs after it: it remembers those defaults once,
## creates the design's actions core has not made yet (tool, fire), and puts
## the player's saved bindings into the InputMap.
##
## Each action has two keyboard/mouse slots ("kbm") and two gamepad slots
## ("pad"). A binding is stored as a short code:
##   key:<physical keycode>   mouse:<button>   padb:<button>   pada:<axis>:<-1|1>
## Binding a code that another action already uses on that device swaps the
## two: the other action gets the slot's old code (or loses it when the slot
## was empty), and set_binding() says which action that was.
class_name Bindings
extends RefCounted

const SLOTS := 2
const DEVICES := ["kbm", "pad"]

## Every action a player can rebind, in the order the settings screen lists
## them, with its label.
const ACTIONS := [
	["move_forward", "Run forward"],
	["move_back", "Run back"],
	["move_left", "Strafe left"],
	["move_right", "Strafe right"],
	["jump", "Jump"],
	["slide", "Slide"],
	["ability", "Movement ability"],
	["tool", "Tool"],
	["fire", "Fire"],
	["use_pickup", "Use pickup"],
	["restart", "Restart from checkpoint"],
	["restart_level", "Restart level"],
	["pause", "Pause"],
	["punch", "Air punch"], ["spin", "Air spin"], ["tuck", "Air tuck"], ["wave", "Air wave"],
]

## Defaults for actions the design lists that Controls does not create yet.
const EXTRA_DEFAULTS := {
	"tool": ["mouse:2", "pada:4:1"],          # right mouse, left trigger
	"fire": ["mouse:1", "pada:5:1"],          # left mouse, right trigger
}

## Codes a player cannot bind: Esc always cancels a capture and opens the
## pause menu, so it can never be lost.
const RESERVED := ["key:%d" % KEY_ESCAPE]

const PAD_BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L-stick press", JOY_BUTTON_RIGHT_STICK: "R-stick press",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
const PAD_AXES := {
	"0:-1": "L-stick left", "0:1": "L-stick right", "1:-1": "L-stick up", "1:1": "L-stick down",
	"2:-1": "R-stick left", "2:1": "R-stick right", "3:-1": "R-stick up", "3:1": "R-stick down",
	"4:1": "LT", "5:1": "RT",
}
const MOUSE_NAMES := {
	MOUSE_BUTTON_LEFT: "Left mouse", MOUSE_BUTTON_RIGHT: "Right mouse", MOUSE_BUTTON_MIDDLE: "Middle mouse",
	MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down",
	MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5",
}

static var _defaults := {}                     # action -> {"kbm": [codes], "pad": [codes]}

## After Controls.install(): remember the defaults (once), add missing
## actions and apply the saved bindings.
static func setup(settings: GameSettings) -> void:
	for action: String in EXTRA_DEFAULTS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
			for code: String in EXTRA_DEFAULTS[action]:
				InputMap.action_add_event(action, event_from(code))
	if _defaults.is_empty():
		for a: Array in ACTIONS:
			_defaults[a[0]] = _from_input_map(a[0])
		_pad_pause_default()
	restore(settings)

## A gamepad must be able to pause. Until Controls gives pause a pad button
## (asked in design notes), Start pauses, Back restarts from the
## checkpoint, and Restart level is in the pause menu. Does nothing once
## Controls binds pause on the pad itself.
static func _pad_pause_default() -> void:
	var start := "padb:%d" % JOY_BUTTON_START
	var back := "padb:%d" % JOY_BUTTON_BACK
	if not (_defaults.pause.pad as Array).is_empty():
		return
	for action: String in _defaults:
		(_defaults[action].pad as Array).erase(start)
	_defaults.pause.pad = [start]
	if (_defaults.restart.pad as Array).is_empty():
		(_defaults.restart_level.pad as Array).erase(back)
		_defaults.restart.pad = [back]

## Write every action's events into the InputMap again: the saved bindings
## where the player changed an action, the defaults elsewhere. Call it after
## anything else touched the InputMap (Controls.install() run again by Game).
static func restore(settings: GameSettings) -> void:
	for a: Array in ACTIONS:
		var action: String = a[0]
		if not InputMap.has_action(action):
			continue
		_write_input_map(action, settings.bindings[action] if settings.bindings.has(action) else _defaults.get(action, _from_input_map(action)))

## The codes of one action on one device, SLOTS long ("" for an empty slot).
static func codes(settings: GameSettings, action: String, device: String) -> Array:
	var src: Dictionary = settings.bindings[action] if settings.bindings.has(action) else _defaults.get(action, _from_input_map(action))
	var out: Array = (src.get(device, []) as Array).duplicate()
	while out.size() < SLOTS:
		out.append("")
	return out.slice(0, SLOTS)

static func default_codes(action: String, device: String) -> Array:
	var out: Array = (_defaults.get(action, {}).get(device, []) as Array).duplicate()
	while out.size() < SLOTS:
		out.append("")
	return out.slice(0, SLOTS)

## Bind `code` to a slot. Returns {"swapped": other action or "", "gave": the
## code the other action got ("" when it lost the binding)}, or
## {"refused": reason} for a code that cannot be bound there.
static func set_binding(settings: GameSettings, action: String, device: String, slot: int, code: String) -> Dictionary:
	if code in RESERVED:
		return {"refused": "Esc is kept for pause and back"}
	if device_of(code) != device:
		return {"refused": "That is not a %s input" % ("keyboard or mouse" if device == "kbm" else "gamepad")}
	var all := _all(settings)
	var mine: Array = all[action][device]
	var old: String = mine[slot]
	if old == code:
		return {"swapped": "", "gave": ""}
	var result := {"swapped": "", "gave": ""}
	var same := mine.find(code)
	if same >= 0:
		mine[same] = old                     # moved between this action's own slots
	else:
		for a: Array in ACTIONS:
			var other: String = a[0]
			if other == action:
				continue
			var theirs: Array = all[other][device]
			var i := theirs.find(code)
			if i >= 0:
				theirs[i] = old if not (old in theirs) else ""
				result = {"swapped": other, "gave": theirs[i]}
	mine[slot] = code
	_store(settings, all)
	return result

## Empty one slot.
static func clear(settings: GameSettings, action: String, device: String, slot: int) -> void:
	var all := _all(settings)
	all[action][device][slot] = ""
	_store(settings, all)

## Every action back to its default events.
static func reset_all(settings: GameSettings) -> void:
	for action: String in _defaults:
		_write_input_map(action, _defaults[action])
	settings.set_bindings({})

static func label(action: String) -> String:
	for a: Array in ACTIONS:
		if a[0] == action:
			return a[1]
	return action

# --- Codes and events ---------------------------------------------------------

static func device_of(code: String) -> String:
	return "pad" if code.begins_with("pad") else ("kbm" if code != "" else "")

## The code for an input event a player pressed, or "" when it cannot be bound
## (a release, a small stick movement, mouse motion).
static func code_of(event: InputEvent) -> String:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return ""
		var key := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return "key:%d" % key if key != KEY_NONE else ""
	if event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		return "mouse:%d" % m.button_index if m.pressed else ""
	if event is InputEventJoypadButton:
		var b := event as InputEventJoypadButton
		return "padb:%d" % b.button_index if b.pressed else ""
	if event is InputEventJoypadMotion:
		var j := event as InputEventJoypadMotion
		if absf(j.axis_value) < 0.6:
			return ""
		if j.axis >= JOY_AXIS_TRIGGER_LEFT:
			return "pada:%d:1" % j.axis
		return "pada:%d:%d" % [j.axis, 1 if j.axis_value > 0.0 else -1]
	return ""

static func event_from(code: String) -> InputEvent:
	var p := code.split(":")
	match p[0]:
		"key":
			var k := InputEventKey.new()
			k.physical_keycode = int(p[1]) as Key
			return k
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = int(p[1]) as MouseButton
			return m
		"padb":
			var b := InputEventJoypadButton.new()
			b.device = -1
			b.button_index = int(p[1]) as JoyButton
			return b
		"pada":
			var j := InputEventJoypadMotion.new()
			j.device = -1
			j.axis = int(p[1]) as JoyAxis
			j.axis_value = float(p[2])
			return j
	return null

## A short name a player reads: "Space", "Right mouse", "A", "L-stick up".
static func name_of(code: String) -> String:
	if code == "":
		return "—"
	var p := code.split(":")
	match p[0]:
		"key":
			var physical := int(p[1]) as Key
			var shown := KEY_NONE
			if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
				shown = DisplayServer.keyboard_get_keycode_from_physical(physical)
			if shown == KEY_NONE:
				shown = physical
			var s := OS.get_keycode_string(shown)
			return {"Escape": "Esc", "BackSpace": "Backspace", "Up": "Up arrow", "Down": "Down arrow",
				"Left": "Left arrow", "Right": "Right arrow", "Ctrl": "Ctrl", "Space": "Space"}.get(s, s)
		"mouse":
			return MOUSE_NAMES.get(int(p[1]), "Mouse %s" % p[1])
		"padb":
			return PAD_BUTTONS.get(int(p[1]), "Button %s" % p[1])
		"pada":
			return PAD_AXES.get("%s:%s" % [p[1], p[2]], "Axis %s" % p[1])
	return code

# --- Internals ----------------------------------------------------------------

static func _code_list(events: Array) -> Dictionary:
	var out := {"kbm": [], "pad": []}
	for ev: InputEvent in events:
		var code := _code_of_map_event(ev)
		if code == "":
			continue
		var list: Array = out[device_of(code)]
		if not code in list:
			list.append(code)
	return out

static func _from_input_map(action: String) -> Dictionary:
	if not InputMap.has_action(action):
		return {"kbm": [], "pad": []}
	return _code_list(InputMap.action_get_events(action))

## InputMap events are not "pressed", so they need their own reading.
static func _code_of_map_event(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var key := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return "key:%d" % key
	if ev is InputEventMouseButton:
		return "mouse:%d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventJoypadButton:
		return "padb:%d" % (ev as InputEventJoypadButton).button_index
	if ev is InputEventJoypadMotion:
		var j := ev as InputEventJoypadMotion
		return "pada:%d:%d" % [j.axis, 1 if j.axis_value >= 0.0 else -1]
	return ""

static func _write_input_map(action: String, codes_by_device: Dictionary) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	InputMap.action_erase_events(action)
	for device: String in DEVICES:
		for code: String in codes_by_device.get(device, []):
			if code != "":
				InputMap.action_add_event(action, event_from(code))

static func _all(settings: GameSettings) -> Dictionary:
	var all := {}
	for a: Array in ACTIONS:
		all[a[0]] = {"kbm": codes(settings, a[0], "kbm"), "pad": codes(settings, a[0], "pad")}
	return all

## Save the actions that differ from their defaults and update the InputMap.
static func _store(settings: GameSettings, all: Dictionary) -> void:
	var changed := {}
	for action: String in all:
		var entry: Dictionary = all[action]
		var differs := false
		for device: String in DEVICES:
			if entry[device] != default_codes(action, device):
				differs = true
		if differs:
			changed[action] = entry
		_write_input_map(action, entry)
	settings.set_bindings(changed)
