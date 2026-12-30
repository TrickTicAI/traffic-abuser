## Presses random controls for random lengths of time and turns the view at
## random: the fuzzer of the never-inside stress test. It restarts after
## every death or finish, so a long run covers many attempts.
##
## With `powers` on it also presses the power, the tool, fire and the pickup
## key, and tilts the view up and down. Those come from dice of their own, so
## the rest of what it does is the same run with or without them.
class_name RandomBot
extends Node

var game: Game
var rng := RandomNumberGenerator.new()
var _tick := 0
var _next := 0
var _held := {}                   # action -> tick to release it
var _turn := 0.0                  # mouse counts per tick
var _turn_until := 0
var _end_wait := 0
var powers := false
var _power_rng: RandomNumberGenerator = null
var _power_next := 0
var _tilt := 0.0                  # mouse counts per tick, up and down
var _tilt_until := 0

func _physics_process(_dt: float) -> void:
	_tick += 1
	if game.state == Game.State.DEAD or game.state == Game.State.FINISHED:
		_end_wait += 1
		if _end_wait > 30:
			_end_wait = 0
			Bots.release_all()
			_held.clear()
			game.restart()
		return
	if game.state == Game.State.READY:
		Input.action_press("move_forward")
	for action: String in _held.keys():
		if _tick >= int(_held[action]):
			Bots.release(action)
			_held.erase(action)
	if powers:
		_press_powers()
	var tilt := _tilt if _tick < _tilt_until else 0.0
	if (_tick < _turn_until and _turn != 0.0) or tilt != 0.0:
		var ev := InputEventMouseMotion.new()
		ev.relative = Vector2(_turn if _tick < _turn_until else 0.0, tilt)
		ev.screen_relative = ev.relative
		Input.parse_input_event(ev)
	if _tick < _next:
		return
	_next = _tick + rng.randi_range(8, 60)
	var r := rng.randf()
	if r < 0.36:
		_hold("jump", rng.randi_range(1, 12))
	elif r < 0.56:
		_hold(["move_left", "move_right"][rng.randi_range(0, 1)], rng.randi_range(10, 90))
	elif r < 0.68:
		_turn = rng.randf_range(-14.0, 14.0)
		_turn_until = _tick + rng.randi_range(10, 60)
	elif r < 0.78:
		if rng.randf() < 0.85:
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
	elif r < 0.84:
		_hold("move_back", rng.randi_range(5, 40))
	else:
		_hold("slide", rng.randi_range(20, 90))

func _press_powers() -> void:
	if _power_rng == null:
		_power_rng = RandomNumberGenerator.new()
		_power_rng.seed = rng.seed + 7919
	if _tick < _power_next:
		return
	_power_next = _tick + _power_rng.randi_range(15, 120)
	var r := _power_rng.randf()
	if r < 0.4:
		_tap("ability")
	elif r < 0.65:
		_tap("tool")
	elif r < 0.78:
		_tap("fire")
	elif r < 0.9:
		_tap("use_pickup")
	else:
		_tilt = _power_rng.randf_range(-6.0, 6.0)
		_tilt_until = _tick + _power_rng.randi_range(5, 30)

func _tap(action: String) -> void:
	Bots.press(action)
	_held[action] = _tick + 2

func _hold(action: String, ticks: int) -> void:
	if action == "jump":
		Bots.press(action)            # the game hears jump as an event, not as a held key
	else:
		Input.action_press(action)
	_held[action] = _tick + ticks
