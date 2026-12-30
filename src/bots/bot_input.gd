## A bot's hands on a real device: turns the actions a bot holds and the view
## it wants into the input events a gamepad or a keyboard and mouse send, fed
## through Input.parse_input_event, so a bot plays through exactly the path a
## person's controller does (the InputMap with the player's bindings, the
## right stick's look in PlayerCamera, the device InputGlyphs shows).
##
##   "pad"  gamepad `device` (1 by default: not the first controller, so a run
##          proves any controller works): buttons for button bindings, a stick
##          or trigger axis for axis bindings (the movement is the left stick,
##          the look the right stick, as a person turns: a rate, not a jump)
##   "kbm"  keys and mouse buttons for the keyboard bindings, mouse motion for
##          the look
## Whatever is bound to an action on that device is what is pressed, so a
## rebound action is pressed on its new binding. `sent` counts the events by
## kind (tests read it).
class_name BotInput
extends RefCounted

const PAD := "pad"
const KBM := "kbm"
const MODES := [PAD, KBM]
const LOOK_GAIN := 0.7                 # of the turn still wanted, asked of the stick per frame

var mode := PAD
var device := 1
var sent := {"pad_button": 0, "pad_axis": 0, "key": 0, "mouse_button": 0, "mouse_motion": 0}
var _held := {}                        # action -> true while held
var _axes := {}                        # axis -> the value last sent
var _taps: Array[String] = []          # actions pressed last tick, let go on the next
var _axis_actions := {}                # action -> its axis binding, for every axis action ever held

func _init(p_mode := PAD, p_device := 1) -> void:
	mode = p_mode if p_mode in MODES else PAD
	device = p_device

## Call once a tick before pressing anything: lets go of last tick's taps.
func tick() -> void:
	var taps := _taps.duplicate()
	_taps.clear()
	for a: String in taps:
		hold(a, false)

func held(action: String) -> bool:
	return bool(_held.get(action, false))

## Hold or let go of an action on its binding on this device.
func hold(action: String, on: bool) -> void:
	if held(action) == on:
		return
	if on:
		_held[action] = true
	else:
		_held.erase(action)
	var code := binding(action)
	if code == "":
		return
	if code.begins_with("pada:"):
		_axis_actions[action] = code
		_send_axes()
	else:
		_send(code, on)

## Press for one tick (a restart key).
func tap(action: String) -> void:
	hold(action, true)
	_taps.append(action)

## Let go of everything.
func release_all() -> void:
	for a: String in _held.keys():
		hold(a, false)
	_taps.clear()
	if mode == PAD:
		_axis(JOY_AXIS_RIGHT_X, 0.0)
		_axis(JOY_AXIS_RIGHT_Y, 0.0)

## The first binding of `action` on this device ("" when it has none).
func binding(action: String) -> String:
	if not InputMap.has_action(action):
		return ""
	var list: Array = Bindings._from_input_map(action).get(mode, [])
	return String(list[0]) if not list.is_empty() else ""

## Pad: turn the view toward `yaw` with the right stick, as far as one frame
## of the stick's rate allows (PlayerCamera.STICK_RADIANS at the camera's
## sensitivity); under the stick's dead zone it rests.
func stick_look(cam: PlayerCamera, yaw: float) -> void:
	var err := wrapf(yaw - cam.yaw, -PI, PI)
	var dt := maxf(cam.get_process_delta_time(), 1.0 / 240.0)
	var per_frame := PlayerCamera.STICK_RADIANS * float(cam.settings.stick_sensitivity) * dt
	var x := clampf(-err * LOOK_GAIN / maxf(per_frame, 0.0001), -1.0, 1.0)
	var least := PlayerCamera.STICK_DEADZONE + 0.01
	if absf(x) < least:
		x = 0.0 if absf(err) < per_frame * least * 0.5 else signf(x) * least
	_axis(JOY_AXIS_RIGHT_X, x)

## Keyboard and mouse: one mouse movement of `counts` (screen pixels, as
## PlayerCamera reads them; `relative` as the viewport would scale them).
func mouse_look(counts: Vector2, stretch := 1.0) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = counts * stretch
	ev.screen_relative = counts
	Bots.send(ev)
	sent.mouse_motion += 1

# --- events ----------------------------------------------------------------------

func _send(code: String, on: bool) -> void:
	var ev := Bindings.event_from(code)
	if ev == null:
		return
	if ev is InputEventKey:
		var k := ev as InputEventKey
		k.keycode = k.physical_keycode
		k.pressed = on
		sent.key += 1
	elif ev is InputEventMouseButton:
		(ev as InputEventMouseButton).pressed = on
		sent.mouse_button += 1
	elif ev is InputEventJoypadButton:
		ev.device = device
		(ev as InputEventJoypadButton).pressed = on
		(ev as InputEventJoypadButton).pressure = 1.0 if on else 0.0
		sent.pad_button += 1
	Bots.send(ev)

## Every axis that a held action is bound to, as the sum of what is held on it
## (left and right held together cancel, as on a stick they cannot be).
func _send_axes() -> void:
	var want := {}
	for a: String in _axis_actions:
		var p := String(_axis_actions[a]).split(":")
		var axis := int(p[1])
		want[axis] = float(want.get(axis, 0.0)) + (float(p[2]) if held(a) else 0.0)
	for axis: int in want:
		_axis(axis, clampf(float(want[axis]), -1.0, 1.0))

func _axis(axis: int, value: float) -> void:
	if is_equal_approx(float(_axes.get(axis, 0.0)), value) and _axes.has(axis):
		return
	_axes[axis] = value
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = axis as JoyAxis
	ev.axis_value = value
	Bots.send(ev)
	sent.pad_axis += 1
