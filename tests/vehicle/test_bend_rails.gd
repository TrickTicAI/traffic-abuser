## Tight bends on rails: tests/vehicle/test_bend.gd with every vehicle on
## rails (the far-from-the-runner mode): each road's Traffic is told the runner
## is far behind and that everything beyond 0 m rides on rails, so its own
## leader pass keeps them there. The same checks; "four wheels" is trivially
## true on rails.
extends "res://tests/vehicle/test_bend.gd"

func test_name() -> String:
	return "vehicle/test_bend_rails"

func _init() -> void:
	rails = true
