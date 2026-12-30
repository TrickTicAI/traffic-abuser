## Rides without touching the movement keys: it starts the attempt (as a
## first input must) with a slide key tap, which does nothing at rest.
class_name IdleBot
extends Node

var game: Game
var _tick := 0

func _physics_process(_dt: float) -> void:
	_tick += 1
	if game.state == Game.State.READY:
		Input.action_press("slide")
	else:
		Input.action_release("slide")
