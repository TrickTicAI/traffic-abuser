## Work cut into steps, so that a caller can spread it over several frames
## (the menus' loading screen, src/ui/level_loader.gd) while every other caller
## runs it at once with run_all(), in the same order and with the same result.
##
## A step is a Callable. When a step returns an Array of Callables, those run
## next, before the steps that were queued after it; any other return value is
## ignored. Nothing here reads a clock: how many steps run in a frame is the
## caller's choice.
class_name Steps
extends RefCounted

var _queue: Array = []
## Steps run so far.
var count := 0

func _init(steps: Array = []) -> void:
	_queue = steps.duplicate()

func is_done() -> bool:
	return _queue.is_empty()

## The name of the step that runs next ("" when none): its method's name.
func peek() -> String:
	if _queue.is_empty():
		return ""
	return (_queue[0] as Callable).get_method()

## Run the next step and queue what it returns.
func next() -> void:
	if _queue.is_empty():
		return
	var step: Callable = _queue.pop_front()
	var more: Variant = step.call()
	count += 1
	if more is Array and not (more as Array).is_empty():
		_queue = (more as Array) + _queue

## Run every step now.
static func run_all(steps: Array) -> void:
	var q := Steps.new(steps)
	while not q.is_done():
		q.next()
