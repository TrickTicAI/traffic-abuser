## Guards the real levels: every level script under res://levels/ is
## validated on all four difficulties, and the test fails when any hard
## rule fails. Each failure is printed with its difficulty, rule and message,
## the same text the validator command prints.
##
## Validate with the same movement preset the game and its bot use by
## default. Unit fixtures in check.gd use the original authoring speeds.
## Set TA_LEVELS_PRESET to check a different preset by hand.
##
## Validating a level takes one to two minutes on a slow runner, so the work
## is spread over SLOTS suite lines (level/test_levels_0 .. _7): a level's
## slot is its place in the sorted list of level scripts, modulo SLOTS. A new
## level needs no new line. Slot 0 fails when a slot would hold more than
## PER_SLOT levels: then add slots (a file and a suite line each).
extends "res://tests/level/check.gd"

const SLOTS := 8
const PER_SLOT := 2
## A world whose levels each have a suite line of their own is left out here:
## World 2's are proven one by one in tests/level/w2.
const OWN_LINES := ["w2"]

func check_slot(slot: int) -> void:
	var preset := OS.get_environment("TA_LEVELS_PRESET")
	if preset.is_empty():
		preset = Tuning.DEFAULT
	if not Tuning.PRESETS.has(preset):
		ok(false, "unknown TA_LEVELS_PRESET '%s'; choose one of %s" % [preset, Tuning.ORDER])
		done()
		return
	OS.set_environment("TA_PRESET", preset)
	pinned_preset = Tuning.pin(Tuning.of(preset))
	var paths: Array[String] = []
	_scripts("res://levels", paths)
	paths.sort()        # paths are unique, so the order is fixed
	var mine: Array[String] = []
	for i in paths.size():
		if i % SLOTS == slot:
			mine.append(paths[i])
	print("levels found: %d; slot %d of %d checks %s at the '%s' movement preset%s" % [paths.size(), slot, SLOTS,
		mine.map(func(p: String) -> String: return p.get_file()), preset, " (the shipped default)" if preset == Tuning.DEFAULT else " (NOT the shipped default)"])
	if slot == 0:
		ok(not paths.is_empty(), "there are levels under res://levels (%d)" % paths.size())
		ok(paths.size() <= SLOTS * PER_SLOT, "no slot holds more than %d levels (%d levels over %d slots); add slots when this fails" % [PER_SLOT, paths.size(), SLOTS])
	if mine.is_empty():
		ok(true, "no level falls in slot %d yet" % slot)
	for path in mine:
		var report := LevelValidator.validate(LevelBuilder.from_script(path))
		if not bool(report.ok):
			print(LevelValidator.summary(report))
		ok(bool(report.ok), "%s (%s) passes every hard rule on all four difficulties at the '%s' preset" % [report.level, path.trim_prefix("res://"), preset])
	done()

func _scripts(folder: String, into: Array[String]) -> void:
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() == "gd":
			into.append(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		if not OWN_LINES.has(d):
			_scripts(folder.path_join(d), into)
