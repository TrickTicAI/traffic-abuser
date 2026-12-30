## Shared by the crossing and tight-bend tests: the level
## tests' check script, played at the movement preset the game ships with
## (Tuning.DEFAULT), pinned so that a tuning saved on this machine cannot
## leak in. No test here may name the "first" preset.
extends "res://tests/level/check.gd"

## A member's initialiser: it runs after the base script's own pin and
## replaces it, also when a test defines its own _init().
var shipped_preset := _pin_shipped()

static func _pin_shipped() -> Tuning:
	OS.set_environment("TA_PRESET", Tuning.DEFAULT)
	return Tuning.pin(Tuning.of(Tuning.DEFAULT))
