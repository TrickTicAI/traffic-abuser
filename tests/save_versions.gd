## The files the game keeps for a player carry a version and old ones still
## load: settings.cfg (GameSettings.VERSION) and tuning.cfg (Tuning.VERSION),
## each from a hand-written file in the format of the builds before the
## version number (no [meta] section), from a file of this version, and from a
## file of a newer version; a save writes this version. Saved progress
## (progress.json, its own `format` number) is tested in level/test_progress.
## Scratch files only; nothing waits on a clock.
extends SceneTree

var check := Check.new("save_versions")

## settings.cfg as a build before files had versions wrote it (GameSettings.save_to
## at 47bb9042): no version, every key in its section, the bindings section.
const OLD_SETTINGS := """[camera]

fov=104.0
fov_kick=false
camera_roll=true
landing_dip=true
camera_shake=false
motion_blur=false
head_bob=true
speed_lines=true
roadside=true
speed_effects=1.5
hands=true
hand_sway=false

[look]

mouse_sensitivity=1.7
stick_sensitivity=0.6
invert_y=true

[audio]

wind=false
master_volume=0.5
music_volume=0.8
effects_volume=0.4
voice_volume=1.0
subtitles=true
commentary="less"

[game]

ghost=false
trick_callouts=true

[display]

hud_scale=1.2
window_mode="windowed"
resolution_scale=0.75
vsync=true
look_quality="high"

[bindings]

jump={
"kbm": [70],
"pad": []
}
"""

## An older file still: before the speed effects, the hands, the HUD scale and
## the look quality existed (and with a value of the wrong type).
const OLDER_SETTINGS := """[camera]

fov=80
landing_dip=false

[look]

invert_y=true
mouse_sensitivity="fast"

[audio]

master_volume=0.3
"""

## tuning.cfg before the version number (Tuning.save_to at 47bb9042).
const OLD_TUNING := """[tuning]

preset="first"
run_speed=10.0
flow_speed=0.75
jump_speed=9.6
gravity_up=22.0
gravity_down=30.0
air_control=35.0
traffic_scale=1.0
coyote_time=0.12
"""

## An older tuning file with only some numbers.
const PARTIAL_TUNING := """[tuning]

preset="fastest"
run_speed=16.0
"""

func _initialize() -> void:
	await process_frame
	_settings()
	_tuning()
	check.finish(self)

func _write(file: String, text: String) -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _remove(file: String) -> void:
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func _version_in(file: String) -> Variant:
	var cfg := ConfigFile.new()
	cfg.load(file)
	return cfg.get_value("meta", "version", null)

func _settings() -> void:
	var file := "user://save-versions-settings.cfg"
	check.ok("settings: this build writes version 2", GameSettings.VERSION == 2)
	_write(file, OLD_SETTINGS)
	var s := GameSettings.new()
	check.ok("settings: a file without a version (the builds before) loads", s.load_from(file) == OK and s.loaded_version == 1, "version %d" % s.loaded_version)
	var want := {"fov": 104.0, "fov_kick": false, "camera_shake": false, "motion_blur": false, "head_bob": true, "speed_effects": 1.5,
		"hand_sway": false, "mouse_sensitivity": 1.7, "stick_sensitivity": 0.6, "invert_y": true, "wind": false, "master_volume": 0.5,
		"effects_volume": 0.4, "commentary": "less", "ghost": false, "hud_scale": 1.2, "window_mode": "windowed",
		"resolution_scale": 0.75, "look_quality": "high"}
	var wrong: Array[String] = []
	for key: String in want:
		if s.get_value(key) != want[key]:
			wrong.append("%s %s (want %s)" % [key, s.get_value(key), want[key]])
	check.ok("settings: every value of the old file is read, the camera effects, look, sound, game and display", wrong.is_empty(), ", ".join(wrong))
	check.ok("settings: the old file's key bindings are read", s.bindings.has("jump") and (s.bindings.jump as Dictionary).get("kbm") == [70], str(s.bindings))
	check.ok("settings: saving writes the version", s.save_to(file) == OK and _version_in(file) == GameSettings.VERSION, str(_version_in(file)))
	var again := GameSettings.new()
	check.ok("settings: the saved file loads as version 2 with the same values", again.load_from(file) == OK and again.loaded_version == GameSettings.VERSION
		and GameSettings.DEFAULTS.keys().all(func(k: String) -> bool: return again.get_value(k) == s.get_value(k)) and again.bindings == s.bindings)
	_write(file, OLDER_SETTINGS)
	var older := GameSettings.new()
	older.load_from(file)
	check.ok("settings: an older file with fewer settings loads what it has; the rest (and a malformed value) keep the defaults",
		older.loaded_version == 1 and older.fov == 80.0 and not older.landing_dip and older.invert_y and older.master_volume == 0.3
		and older.mouse_sensitivity == 1.0 and older.speed_effects == 1.0 and older.hands and older.hud_scale == 1.0 and older.motion_blur and not older.head_bob,
		"fov %s, sensitivity %s" % [older.fov, older.mouse_sensitivity])
	_write(file, "[meta]\n\nversion=9\n\n[camera]\n\nfov=95.0\nsome_new_setting=true\n")
	var newer := GameSettings.new()
	check.ok("settings: a file from a newer build loads every setting this build knows", newer.load_from(file) == OK and newer.loaded_version == 9 and newer.fov == 95.0)
	_remove(file)

func _tuning() -> void:
	var file := "user://save-versions-tuning.cfg"
	check.ok("tuning: this build writes version 2", Tuning.VERSION == 2)
	_write(file, OLD_TUNING)
	var t := Tuning.new()
	check.ok("tuning: a file without a version (the builds before) loads", t.load_from(file) == OK and t.loaded_version == 1, "version %d" % t.loaded_version)
	check.ok("tuning: its preset and its numbers are read (a changed number reads Custom, as it did)",
		t.preset == "first" and is_equal_approx(t.jump_speed, 9.6) and is_equal_approx(t.run_speed, 10.0) and t.label() == Tuning.CUSTOM, t.line())
	check.ok("tuning: saving writes the version", t.save_to(file) == OK and _version_in(file) == Tuning.VERSION, str(_version_in(file)))
	var again := Tuning.new()
	check.ok("tuning: the saved file loads as version 2 with the same numbers", again.load_from(file) == OK and again.loaded_version == Tuning.VERSION and again.values() == t.values() and again.preset == "first")
	_write(file, PARTIAL_TUNING)
	var partial := Tuning.new()
	partial.load_from(file)
	check.ok("tuning: an old file with only some numbers keeps its preset's for the rest",
		partial.loaded_version == 1 and partial.preset == "fastest" and is_equal_approx(partial.run_speed, 16.0)
		and is_equal_approx(partial.jump_speed, float(Tuning.PRESETS.fastest.jump_speed)), partial.line())
	_write(file, "[meta]\n\nversion=7\n\n[tuning]\n\npreset=\"loose\"\nnew_number=3.0\n")
	var newer := Tuning.new()
	check.ok("tuning: a file from a newer build loads what this build knows", newer.load_from(file) == OK and newer.loaded_version == 7 and newer.label() == "loose")
	_remove(file)
