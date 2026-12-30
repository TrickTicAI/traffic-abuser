## Collects a test's checks and prints one line per check plus a final
## `TA_RESULT {json}` line that tests/run-headless.sh reads.
class_name Check
extends RefCounted

var test := ""
var failures := 0
var passes := 0
var facts := {}
var prefix := ""                 # put before every check's name (a test that runs its checks once per preset)

## True when the long form of the tests is asked for (TA_LONG=1, or
## TA_STRESS=full): every movement preset where the short form, which CI runs,
## covers the default one. The short form is what gates a merge; run the long
## one after changing the tuning, the First Run's traffic or the level builder.
static func long_form() -> bool:
	return OS.get_environment("TA_LONG") == "1" or OS.get_environment("TA_STRESS") == "full"

func _init(p_test: String) -> void:
	test = p_test
	# No test reads the tuning a person saved on this machine: the "player's
	# own" numbers come from a scratch file that starts absent (the default
	# preset). A test that needs a preset pins it (Tuning.pin).
	Tuning.path = "user://test-tuning-%s.cfg" % p_test.validate_filename()
	for f: String in [Tuning.path, Tuning.note_path()]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	Tuning.drop_shared()

func ok(name: String, condition: bool, detail := "") -> bool:
	name = prefix + name
	if condition:
		passes += 1
		print("PASS %s%s" % [name, ("  " + detail) if detail != "" else ""])
	else:
		failures += 1
		print("FAIL %s%s" % [name, ("  " + detail) if detail != "" else ""])
	return condition

## `value` within `tolerance` (a fraction, 3 % by default) of `expected`.
func near(name: String, value: float, expected: float, tolerance := 0.03) -> bool:
	var slack := absf(expected) * tolerance
	return ok(name, absf(value - expected) <= slack, "%.4f (expected %.4f within %.1f %%)" % [value, expected, tolerance * 100.0])

## `value` within an absolute distance of `expected`.
func close(name: String, value: float, expected: float, slack: float) -> bool:
	return ok(name, absf(value - expected) <= slack, "%.4f (expected %.4f within %.4f)" % [value, expected, slack])

func at_most(name: String, value: float, limit: float) -> bool:
	return ok(name, value <= limit, "%.4f (at most %.4f)" % [value, limit])

func at_least(name: String, value: float, limit: float) -> bool:
	return ok(name, value >= limit, "%.4f (at least %.4f)" % [value, limit])

func fact(name: String, value: Variant) -> void:
	facts[name] = value

func finish(tree: SceneTree) -> void:
	# Every test that had the game's sound in the tree must have run with the
	# mixer handshake (src/audio/mix_guard.gd): without it the engine can crash
	# on the audio thread, which no check of the test would see. Silent when it
	# holds, so the tests' check counts stay what they were.
	if Audio.was_in_tree and not (MixGuard.installed(tree) and MixGuard.enabled and MixGuard.handshakes > 0):
		ok("mix guard: the sound ran with the per-frame mixer handshake", false, "%d handshakes" % MixGuard.handshakes)
	print("TA_RESULT " + JSON.stringify({"test": test, "failures": failures, "passes": passes, "facts": facts}))
	tree.quit(1 if failures > 0 else 0)
