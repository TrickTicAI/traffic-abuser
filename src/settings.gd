## The player's settings: look, camera effects, sound, commentary, display and
## key bindings. Core wrote the first version for the First Run (
## design notes); the menus extended it.
##
## Public surface:
##   Fields (read them directly; the camera reads them every frame):
##     mouse_sensitivity  0.2..3.0, default 1.0 (multiplies PlayerCamera.MOUSE_RADIANS)
##     stick_sensitivity  0.2..3.0, default 1.0 (multiplies PlayerCamera.STICK_RADIANS)
##     invert_y           default false
##     fov                70..110 degrees, default 90
##     fov_kick, camera_roll, landing_dip, camera_shake   default true each
##     motion_blur        a blur toward the screen's edges at speed (src/feel/motion_blur.gd),
##                        scaled by speed_effects, default true
##     head_bob           the eye bobs on the stride clock (PlayerCamera.HEAD_BOB_*), default false
##     speed_lines        streaks at the screen's edge at speed, default true
##     roadside           lamp posts, lane dashes and signs by the road, default true
##     wind               wind noise that rises with speed, default true
##     speed_effects      0..2, default 1: how strong the speed effects are (the
##                        widening view, the streaks, the wind, the landing and
##                        take-off response); 0 turns them all off
##     hands              the first-person hands, default true
##     hand_sway          their sway, bob and push (src/hands/hands.gd), default true
##     master_volume, music_volume, effects_volume, voice_volume   0..1
##     subtitles          default true
##     commentary         "full" | "less" | "story" | "off" (COMMENTARY), default "full"
##     ghost              show the ghost of your best run, default true
##     hud_scale          0.8..1.3, default 1.0: the size of the in-run HUD (src/hud_layout.gd)
##     trick_callouts     the trick names and points beside the crosshair, default true
##     colour_mode        "normal" | "red_green" | "blue_yellow" (SignalPalette.MODES): the
##                        palette of lamps, lasers, outlines and the HUD's good and bad
##                        (src/look/signal_palette.gd), default "normal"
##     reduce_flashing    strobes, beacons and warning lamps hold steady or swell gently
##                        (at most 1.5 times a second), explosions peak lower; default false
##     subtitle_size      0.8..1.6, default 1.0: the subtitle's type (src/audio/subtitle_plate.gd)
##     window_mode        "windowed" | "fullscreen" | "exclusive" (WINDOW_MODES)
##     resolution_scale   0.5..1.0 of the window's pixels for the 3D view
##     look_quality       "low" | "medium" | "high" (LOOK_QUALITIES): lights, rain, glow and
##                        how much scenery (src/look/world_look.gd), default "medium"
##     vsync              default true
##     slide_mode         "hold" | "toggle" (INPUT_MODES), default "hold": hold the slide
##                        key to slide, or press it once to start and again to stop
##     grab_mode          "hold" | "toggle", default "hold": at a truck's side the
##                        slide key lets go and passes while held, or after one
##                        press until the next landing (Player.grab_toggle)
##     difficulty         the difficulty the level select and the run setup
##                        start on (UiData's ids), default "standard"; the
##                        first-run screen sets it
##     first_run_done     the first-run screen has been answered (src/ui/first_run_screen.gd)
##     taught             the moves the teaching prompts no longer show (src/teach.gd):
##                        each one the player has done
##     bindings           action -> {"kbm": [event codes], "pad": [event codes]} for the
##                        actions the player changed (Bindings owns the codes)
##   shared()            the player's settings, loaded once from `path`; it saves
##                       itself after every change
##   set_value(key, v)   set one field by name, clamped to its range; emits `changed`
##   get_value(key), reset(), save(), save_to(file), load_from(file)
##   apply_audio()       push the volumes to the buses that exist
##   apply_display()     window mode, vsync and resolution scale (not in headless runs)
##   apply_bindings()    the saved key bindings into the InputMap (after Controls.install())
##   changed             emitted after any change
##
## The file is a ConfigFile with a version number (VERSION, in [meta] version).
## A file without one is version 1, the format every build wrote before the
## number existed. load_from() migrates an older file as it reads it (see
## _migrate) and the next save writes it in this version; a file from a newer
## build loads every setting this build knows. Other packages add a setting by
## adding its key to DEFAULTS, a field, and _section and _clamp where the
## defaults do not fit; a new key needs no migration (a file without it keeps
## the default). Renaming, moving or re-meaning a key does: raise VERSION and
## add a step to _migrate.
##
## The rule for automated runs: bots, recordings and tests never read the saved
## file. They use GameSettings.new() (the defaults), so a player's local
## sensitivity or inverted look cannot change what a bot does.
class_name GameSettings
extends RefCounted

signal changed

const PATH := "user://settings.cfg"
## The format of the settings file this build writes. 1: no version number
## (every build before files had versions). 2: [meta] version.
const VERSION := 2
const FOV_MIN := 70.0
const FOV_MAX := 110.0
const SENSITIVITY_MIN := 0.2
const SENSITIVITY_MAX := 3.0
const SCALE_MIN := 0.5
const SCALE_MAX := 1.0
const EFFECTS_MAX := 2.0
const HUD_SCALE_MIN := 0.8
const HUD_SCALE_MAX := 1.3
const COMMENTARY := ["full", "less", "story", "off"]
const WINDOW_MODES := ["windowed", "fullscreen", "exclusive"]
const LOOK_QUALITIES := ["low", "medium", "high"]
const COLOUR_MODES := ["normal", "red_green", "blue_yellow"]
const SUBTITLE_SIZE_MIN := 0.8
const SUBTITLE_SIZE_MAX := 1.6
const INPUT_MODES := ["hold", "toggle"]
const DIFFICULTIES := ["easy", "standard", "brutal"]
## Not preferences but what the player has done: reset() keeps them.
const KEPT_ON_RESET := ["first_run_done", "taught"]

## Every setting with its default, in display order.
const DEFAULTS := {
	"mouse_sensitivity": 1.0,
	"stick_sensitivity": 1.0,
	"invert_y": false,
	"fov": 90.0,
	"fov_kick": true,
	"camera_roll": true,
	"landing_dip": true,
	"camera_shake": true,
	"motion_blur": true,
	"head_bob": false,
	"speed_lines": true,
	"roadside": true,
	"speed_effects": 1.0,
	"wind": true,
	"hands": true,
	"hand_sway": true,
	"master_volume": 0.8,
	"music_volume": 0.8,
	"effects_volume": 1.0,
	"voice_volume": 1.0,
	"subtitles": true,
	"commentary": "full",
	"ghost": true,
	"hud_scale": 1.0,
	"trick_callouts": true,
	"window_mode": "fullscreen",
	"resolution_scale": 1.0,
	"vsync": true,
	"look_quality": "medium",
	"colour_mode": "normal",
	"reduce_flashing": false,
	"subtitle_size": 1.0,
	"slide_mode": "hold",
	"grab_mode": "hold",
	"difficulty": "standard",
	"first_run_done": false,
	"taught": [],
}

var mouse_sensitivity := 1.0
var stick_sensitivity := 1.0
var invert_y := false
var fov := 90.0
var fov_kick := true
var camera_roll := true
var landing_dip := true
var camera_shake := true
var motion_blur := true
var head_bob := false
var speed_lines := true
var roadside := true
var speed_effects := 1.0
var wind := true
var hands := true
var hand_sway := true
var master_volume := 0.8
var music_volume := 0.8
var effects_volume := 1.0
var voice_volume := 1.0
var subtitles := true
var commentary := "full"
var ghost := true
var hud_scale := 1.0
var trick_callouts := true
var window_mode := "fullscreen"
var resolution_scale := 1.0
var look_quality := "medium"
var vsync := true
var colour_mode := "normal"
var reduce_flashing := false
var subtitle_size := 1.0
var slide_mode := "hold"
var grab_mode := "hold"
var difficulty := "standard"
var first_run_done := false
var taught: Array = []
var bindings := {}

## Where this instance saves itself after each change ("" for none). Only the
## shared instance has one.
var autosave_path := ""
## The version of the file last loaded (0 before any): VERSION, or an older
## one that load_from() migrated.
var loaded_version := 0

static var path := PATH               # tests point this at a scratch file before anything loads
static var _shared: GameSettings = null

static func default_value(key: String) -> Variant:
	return "low" if key == "look_quality" and OS.has_feature("web") else DEFAULTS[key]

## The player's settings, loaded from disk the first time they are asked for.
static func shared() -> GameSettings:
	if _shared == null:
		_shared = GameSettings.new()
		_shared.look_quality = default_value("look_quality")
		_shared.load_from(path)
		_shared.autosave_path = path
	return _shared

## Forget the shared instance, so the next shared() loads the file again (a
## test's stand-in for quitting and starting the game).
static func drop_shared() -> void:
	_shared = null

## Set one setting by name (clamped to its range) and announce the change.
func set_value(key: String, value: Variant) -> void:
	assert(DEFAULTS.has(key), "unknown setting " + key)
	set(key, _clamp(key, value))
	_changed()

func get_value(key: String) -> Variant:
	return get(key)

## Every setting back to its default. Key bindings are reset on their own
## (Bindings.reset_all), so a player resetting the look keeps their keys.
func reset() -> void:
	for key: String in DEFAULTS:
		if not key in KEPT_ON_RESET:
			set(key, _clamp(key, default_value(key)))
	_changed()

## Replace the stored bindings (Bindings calls this) and announce it.
func set_bindings(b: Dictionary) -> void:
	bindings = b.duplicate(true)
	_changed()

func save() -> Error:
	return save_to(autosave_path if autosave_path != "" else path)

func save_to(file := PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", VERSION)
	for key: String in DEFAULTS:
		cfg.set_value(_section(key), key, get(key))
	for action: String in bindings:
		cfg.set_value("bindings", action, bindings[action])
	return cfg.save(file)

## Load what the file has; anything missing or malformed keeps its default.
## An older file is migrated first (file_version() says which it was).
func load_from(file := PATH) -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(file)
	if err != OK:
		return err
	loaded_version = file_version(cfg)
	_migrate(cfg, loaded_version)
	for key: String in DEFAULTS:
		var v: Variant = cfg.get_value(_section(key), key, default_value(key))
		if typeof(v) != typeof(DEFAULTS[key]) and not (typeof(v) == TYPE_INT and typeof(DEFAULTS[key]) == TYPE_FLOAT):
			v = default_value(key)
		set(key, _clamp(key, v))
	bindings = {}
	if cfg.has_section("bindings"):
		for action in cfg.get_section_keys("bindings"):
			var b: Variant = cfg.get_value("bindings", action)
			if b is Dictionary:
				bindings[action] = b
	changed.emit()
	return OK

## Note a move the player has done (the teaching prompts never show it again).
## Returns true when it was new.
func mark_taught(move: String) -> bool:
	if taught.has(move):
		return false
	set_value("taught", taught + [move])
	return true

## Push the volumes to the audio buses that exist.
func apply_audio() -> void:
	_bus_volume("Master", master_volume)
	_bus_volume("Music", music_volume)
	_bus_volume("Effects", effects_volume)
	_bus_volume("Voice", voice_volume)

## Window mode, vsync and the 3D resolution scale. Does nothing without a
## window (headless tests), so a test cannot resize anyone's screen.
func apply_display(tree: SceneTree) -> void:
	if tree != null and tree.root != null:
		# Only the player's resolution slider scales the scene. The browser
		# uses the same native resolution on first play and after retries.
		if not is_equal_approx(tree.root.scaling_3d_scale, resolution_scale):
			tree.root.scaling_3d_scale = resolution_scale
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.trafficRenderScale = %s" % resolution_scale, true)
		return
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var want: DisplayServer.WindowMode = {
		"windowed": DisplayServer.WINDOW_MODE_WINDOWED,
		"fullscreen": DisplayServer.WINDOW_MODE_FULLSCREEN,
		"exclusive": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
	}[window_mode]
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)

## Put the saved key bindings into the InputMap (Game calls this right after
## Controls.install(); see Bindings).
func apply_bindings() -> void:
	Bindings.setup(self)

## The version a settings file was written in: [meta] version, 1 when it has none.
static func file_version(cfg: ConfigFile) -> int:
	var v: Variant = cfg.get_value("meta", "version", 1)
	return int(v) if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT else 1

## Bring a file read from disk up to VERSION, in place, one step at a time
## (`from` is the file's version). Each step changes only what its version
## changed, so a file several versions old goes through every step in turn.
## 1 -> 2: nothing moved. Version 1 kept every setting where _section() puts
## it today (the sections have not changed since they were made), and
## motion_blur and head_bob keep the value they had: version 2 is the first
## where they do something, with the same defaults.
static func _migrate(cfg: ConfigFile, from: int) -> void:
	if from < 2:
		pass
	cfg.set_value("meta", "version", VERSION)

func _changed() -> void:
	if autosave_path != "":
		save_to(autosave_path)
	changed.emit()

static func _bus_volume(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(i, linear <= 0.001)

static func _section(key: String) -> String:
	if key.ends_with("_volume") or key in ["subtitles", "commentary", "wind"]:
		return "audio"
	if key in ["mouse_sensitivity", "stick_sensitivity", "invert_y"]:
		return "look"
	if key in ["window_mode", "resolution_scale", "vsync", "look_quality"]:
		return "display"
	if key in ["ghost", "trick_callouts"]:
		return "game"
	if key in ["hud_scale", "colour_mode", "reduce_flashing"]:
		return "display"
	if key == "subtitle_size":
		return "audio"
	if key in ["slide_mode", "grab_mode"]:
		return "look"
	if key in ["difficulty", "first_run_done", "taught"]:
		return "game"
	return "camera"

static func _clamp(key: String, value: Variant) -> Variant:
	match key:
		"fov":
			return clampf(float(value), FOV_MIN, FOV_MAX)
		"mouse_sensitivity", "stick_sensitivity":
			return clampf(float(value), SENSITIVITY_MIN, SENSITIVITY_MAX)
		"resolution_scale":
			return clampf(float(value), SCALE_MIN, SCALE_MAX)
		"speed_effects":
			return clampf(float(value), 0.0, EFFECTS_MAX)
		"hud_scale":
			return clampf(float(value), HUD_SCALE_MIN, HUD_SCALE_MAX)
		"commentary":
			return String(value) if String(value) in COMMENTARY else String(DEFAULTS.commentary)
		"window_mode":
			return String(value) if String(value) in WINDOW_MODES else String(DEFAULTS.window_mode)
		"look_quality":
			return String(value) if String(value) in LOOK_QUALITIES else String(DEFAULTS.look_quality)
		"colour_mode":
			return String(value) if String(value) in COLOUR_MODES else String(DEFAULTS.colour_mode)
		"subtitle_size":
			return clampf(float(value), SUBTITLE_SIZE_MIN, SUBTITLE_SIZE_MAX)
		"slide_mode", "grab_mode":
			return String(value) if String(value) in INPUT_MODES else "hold"
		"difficulty":
			return String(value) if String(value) in DIFFICULTIES else String(DEFAULTS.difficulty)
		"taught":
			var out: Array = []
			if value is Array:
				for m: Variant in value:
					if m is String and not out.has(m):
						out.append(m)
			return out
	if key.ends_with("_volume"):
		return clampf(float(value), 0.0, 1.0)
	return bool(value)
