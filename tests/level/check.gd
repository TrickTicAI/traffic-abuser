## Shared by the level tests: counts checks, prints one PASS or FAIL line
## each, and ends the run with the `TA_RESULT {json}` line that both
## tests/run-headless.sh (the game's suite) and tests/level/run.sh read.
extends SceneTree

var failures := 0
var passes := 0

## The level tests are written in the documents' units: the "first" movement
## preset (a 10 m/s runner, traffic at the written speeds), whatever the
## game's default preset is. test_tuning checks the other presets.
## A member's initialiser, not _init(): several tests define their own _init()
## and it replaces this script's. The tools a test runs as commands
## (tools/level/validate.gd, map.gd) read the preset from TA_PRESET.
var pinned_preset := _pin_first()

static func _pin_first() -> Tuning:
	OS.set_environment("TA_PRESET", "first")
	return Tuning.pin(Tuning.of("first"))

func ok(condition: bool, what: String) -> void:
	if condition:
		passes += 1
		print("PASS ", what)
	else:
		failures += 1
		print("FAIL ", what)

func near(value: float, expected: float, tolerance: float, what: String) -> void:
	ok(absf(value - expected) <= tolerance, "%s: %.3f (expected %.3f +/- %.3f)" % [what, value, expected, tolerance])

func has_text(list: Array, part: String, what: String) -> void:
	for m: Variant in list:
		if String(m).contains(part):
			ok(true, what)
			return
	ok(false, "%s: no message containing '%s' in %s" % [what, part, list])

func done() -> void:
	var test := String((get_script() as Script).resource_path).get_file().get_basename()
	# As in tests/check.gd: a test that had the game's sound in the tree ran with
	# the mixer handshake (src/audio/mix_guard.gd). Silent when it holds.
	if Audio.was_in_tree and not (MixGuard.installed(self) and MixGuard.enabled and MixGuard.handshakes > 0):
		ok(false, "mix guard: the sound ran with the per-frame mixer handshake (%d handshakes)" % MixGuard.handshakes)
	print("TA_RESULT " + JSON.stringify({"test": test, "failures": failures, "passes": passes}))
	quit(1 if failures > 0 else 0)

func sample() -> LevelDef:
	return LevelBuilder.from_script("res://tests/level/fixtures/sample_level.gd")
