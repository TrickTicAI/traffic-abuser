## Registers the input actions in code, so the bindings live in one readable
## place and a settings screen can rebind them through InputMap.
##
## install() adds each action that does not exist yet with its default events
## and never touches an action that is already there, so a rebound action
## survives a second call. defaults() gives the default events of every action.
class_name Controls

## Keys per action. Mouse buttons and gamepad inputs are in defaults().
const KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A],
	"move_right": [KEY_D],
	"jump": [KEY_SPACE],
	"punch": [KEY_E], "spin": [KEY_F], "tuck": [KEY_X], "wave": [KEY_V],
	"slide": [KEY_CTRL, KEY_C],
	"ability": [KEY_SHIFT],             # reserved: movement abilities arrive with a later card
	"tool": [],                         # reserved: right mouse, left trigger
	"fire": [],                         # reserved: left mouse, right trigger
	"use_pickup": [KEY_Q],              # reserved
	"restart": [KEY_R],                 # retry from the last checkpoint (the start when none was reached)
	"restart_level": [KEY_BACKSPACE],   # restart the whole run
	"pause": [KEY_ESCAPE],
	"track_0": [KEY_0],                 # developer keys (with --dev): the First Run and the fixture tracks
	"track_1": [KEY_1],
	"track_2": [KEY_2],
	"track_3": [KEY_3],
	"fullscreen": [KEY_F11],
}

## Gamepad: left stick moves, right stick looks (the look_* actions, read in
## PlayerCamera), A jumps, B slides, X ability, Y pickup, triggers tool and
## fire, Start pauses, Back retries from the checkpoint. Restarting the whole
## run is in the pause menu. Every gamepad event is for ALL_DEVICES (-1), so
## any connected controller plays, not only the first one.
const PAD_BUTTONS := {
	"jump": [JOY_BUTTON_A],
	"punch": [JOY_BUTTON_DPAD_UP], "spin": [JOY_BUTTON_DPAD_RIGHT],
	"tuck": [JOY_BUTTON_DPAD_DOWN], "wave": [JOY_BUTTON_DPAD_LEFT],
	"slide": [JOY_BUTTON_B],
	"ability": [JOY_BUTTON_X],
	"use_pickup": [JOY_BUTTON_Y],
	"pause": [JOY_BUTTON_START],
	"restart": [JOY_BUTTON_BACK],
}
const PAD_AXES := {
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"tool": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"fire": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0],
	"look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0],
	"look_down": [JOY_AXIS_RIGHT_Y, 1.0],
}
## The right stick's look actions: not rebindable (Bindings leaves them alone),
## read raw by PlayerCamera, which applies its own dead zone.
const LOOK_ACTIONS := ["look_left", "look_right", "look_up", "look_down"]
## Every gamepad event reaches every action from any controller.
const ALL_DEVICES := -1
const MOUSE_BUTTONS := {
	"tool": [MOUSE_BUTTON_RIGHT],
	"fire": [MOUSE_BUTTON_LEFT],
}

## The default events of every action: action name -> Array[InputEvent].
static func defaults() -> Dictionary:
	var out := {}
	for action: String in KEYS.keys() + LOOK_ACTIONS:
		var events: Array[InputEvent] = []
		# Ctrl+W closes the tab. Escape can be consumed by pointer lock.
		var keys: Array = KEYS.get(action, [])
		if OS.has_feature("web"):
			if action == "slide":
				keys = [KEY_C]
			elif action == "pause":
				keys = [KEY_ESCAPE, KEY_P]
		for key: Key in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			events.append(ev)
		for button: MouseButton in MOUSE_BUTTONS.get(action, []):
			var ev := InputEventMouseButton.new()
			ev.button_index = button
			events.append(ev)
		for button: JoyButton in PAD_BUTTONS.get(action, []):
			var ev := InputEventJoypadButton.new()
			ev.device = ALL_DEVICES
			ev.button_index = button
			events.append(ev)
		if PAD_AXES.has(action):
			var ev := InputEventJoypadMotion.new()
			ev.device = ALL_DEVICES
			ev.axis = PAD_AXES[action][0]
			ev.axis_value = PAD_AXES[action][1]
			events.append(ev)
		out[action] = events
	return out

static func install() -> void:
	var all := defaults()
	for action: String in all:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.0 if action in LOOK_ACTIONS else 0.2)
		for ev: InputEvent in all[action]:
			InputMap.action_add_event(action, ev)
