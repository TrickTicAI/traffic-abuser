## The numbers that define how the game feels, as data: one object the
## controller, the traffic, the bots and the tests all read. The maintainer chose
## Faster in the Build 4 playtest. Existing profiles keep their settings.
##
## Eight numbers are set directly (the sliders of the Tuning page). Every other
## speed of the movement table follows from them by a fixed ratio, so a preset
## or a slider cannot leave the table inconsistent: a faster run also slides,
## stops and wall-kicks proportionally faster, a stronger jump also has a
## proportionally stronger double jump.
##
##   Tuning.of("faster")     a fresh object holding a preset (tests, bots)
##   Tuning.active()         what the game is using now; Player reads it every tick
##                           (until something chooses: the default preset, or
##                           the one the environment variable TA_PRESET names)
##   Tuning.use(t)           make `t` the active one
##   Tuning.pin(t)           a test's choice: active and "the player's own", no file
##   Tuning.shared()         the player's own, loaded once from `path`; it saves
##                           itself after every change and writes the values
##                           line to `note_path()` (a text file beside it)
##   set_value(key, v)       one number, clamped to its slider's range; emits `changed`
##   apply_preset(name)      all eight numbers of a preset
##   label() / title()       the preset whose numbers these are, or "custom" / "Custom"
##   line()                  the numbers as one short text to read back
##
## The file (tuning.cfg) carries a version number, VERSION in [meta] version;
## a file without one is version 1, what every build wrote before the number.
## load_from() migrates an older file as it reads it (_migrate).
##
## The rule for automated runs is GameSettings': bots, recordings and tests
## never read the saved file. They use Tuning.of(...), by default the default
## preset, so a player's sliders cannot change what a bot does.
class_name Tuning
extends RefCounted

signal changed

const PATH := "user://tuning.cfg"
## The format of tuning.cfg this build writes. 1: no version number (every
## a build before files had versions). 2: [meta] version.
const VERSION := 2
const DEFAULT := "faster"
const CUSTOM := "custom"
const ORDER: Array[String] = ["first", "faster", "fastest", "loose"]
const TITLES := {"first": "First build", "faster": "Faster", "fastest": "Fastest", "loose": "Loose", "custom": "Custom"}

## The presets. "first" is the build the maintainer played first of the game,
## unchanged. The two faster ones keep the jump's height (the fleet's roofs and
## decks did not move) and shorten its time: gravity rises with the run speed,
## the jump speed with the square root of gravity.
const PRESETS := {
	"first": {"run_speed": 10.0, "flow_speed": 0.75, "jump_speed": 9.2, "gravity_up": 22.0, "gravity_down": 30.0,
		"air_control": 35.0, "traffic_scale": 1.0, "coyote_time": 0.12},
	"faster": {"run_speed": 12.5, "flow_speed": 1.0, "jump_speed": 10.5, "gravity_up": 28.0, "gravity_down": 38.0,
		"air_control": 48.0, "traffic_scale": 1.25, "coyote_time": 0.12},
	"fastest": {"run_speed": 15.0, "flow_speed": 1.25, "jump_speed": 11.6, "gravity_up": 34.0, "gravity_down": 46.0,
		"air_control": 60.0, "traffic_scale": 1.5, "coyote_time": 0.12},
	"loose": {"run_speed": 13.5, "flow_speed": 1.75, "jump_speed": 10.5, "gravity_up": 21.0, "gravity_down": 26.0,
		"air_control": 78.0, "traffic_scale": 1.25, "coyote_time": 0.12},
}

## The sliders, in display order: key, label, lowest, highest, step, format.
const SLIDERS := [
	["run_speed", "Run speed (m/s)", 6.0, 22.0, 0.25, "%.2f"],
	["flow_speed", "Flow speed per level (m/s)", 0.0, 3.0, 0.05, "%.2f"],
	["jump_speed", "Jump speed (m/s)", 6.0, 16.0, 0.1, "%.1f"],
	["gravity_up", "Gravity going up (m/s²)", 12.0, 60.0, 0.5, "%.1f"],
	["gravity_down", "Gravity coming down (m/s²)", 16.0, 80.0, 0.5, "%.1f"],
	["air_control", "Air control (m/s²)", 10.0, 120.0, 1.0, "%.0f"],
	["traffic_scale", "Traffic speed (x)", 0.5, 2.0, 0.05, "%.2f"],
	["coyote_time", "Coyote time (s)", 0.0, 0.3, 0.01, "%.2f"],
]

# --- the eight numbers ----------------------------------------------------------
var run_speed := 12.5                 # top speed on foot, relative to the surface (m/s)
var flow_speed := 1.0                 # top speed added per Flow level
var jump_speed := 10.5                # m/s up at take-off
var gravity_up := 28.0                # m/s² while rising
var gravity_down := 38.0              # m/s² while falling
var air_control := 48.0               # m/s² of steering in the air
var traffic_scale := 1.25             # every authored vehicle speed is multiplied by this
var coyote_time := 0.12               # seconds after an edge in which a press is still a full jump

## The preset last chosen (label() says whether the numbers still are that preset's).
var preset := DEFAULT
## Where this object saves itself after each change ("" for none). Only the
## shared one has a file.
var autosave_path := ""
## The version of the file last loaded (0 before any): VERSION, or an older one load_from() migrated.
var loaded_version := 0

static var path := PATH               # tests point this at a scratch file before anything loads
static var _shared: Tuning = null
static var _active: Tuning = null
static var _default: Tuning = null

func _init(p_preset := DEFAULT) -> void:
	_set_preset(p_preset)

## A fresh object holding one preset.
static func of(p_preset: String) -> Tuning:
	return Tuning.new(p_preset if PRESETS.has(p_preset) else DEFAULT)

## What the game uses now. Until something calls use(), the default preset.
static func active() -> Tuning:
	if _active == null:
		# For a tool or a test run on a preset the game does not default to:
		# TA_PRESET=first|faster|fastest|loose.
		var named := OS.get_environment("TA_PRESET")
		_active = Tuning.new(named if PRESETS.has(named) else DEFAULT)
		_tell_the_rest()
	return _active

## `null` goes back to the default preset.
static func use(t: Tuning) -> void:
	_active = t
	if t == null:
		active()
	else:
		_tell_the_rest()

## What else is built from the numbers in use: the powers' speeds scale with
## the run speed (AbilityData.run_scale), and the level system reads the
## movement numbers and the traffic scale again for the next level it builds
## (LevelTuning; a level already built keeps its layout until it is rebuilt).
static func _tell_the_rest() -> void:
	if _active == null:
		return
	AbilityData.run_scale = _active.run_speed / float(PRESETS.first.run_speed)
	LevelTuning.reset()

## The default preset as an object nobody changes.
static func default_preset() -> Tuning:
	if _default == null:
		_default = Tuning.new()
	return _default

## The player's own tuning, loaded from disk the first time it is asked for.
static func shared() -> Tuning:
	if _shared == null:
		_shared = Tuning.new()
		_shared.load_from(path)
		_shared.autosave_path = path
	return _shared

## Forget the shared and the active one (a test's stand-in for a new process).
static func drop_shared() -> void:
	if _active == _shared:
		_active = null
	_shared = null
	AbilityData.run_scale = float(PRESETS[DEFAULT].run_speed) / float(PRESETS.first.run_speed)
	LevelTuning.reset()

## A test's choice: `t` is the active one and the "player's own" too, with no
## file, so nothing a Game or a menu does can swap it for something saved.
static func pin(t: Tuning) -> Tuning:
	t.autosave_path = ""
	_shared = t
	_active = t
	_tell_the_rest()
	return t

# --- changing it ------------------------------------------------------------------

func _set_preset(p_preset: String) -> void:
	preset = p_preset
	var values: Dictionary = PRESETS[p_preset]
	for key: String in values:
		set(key, float(values[key]))

func apply_preset(p_preset: String) -> void:
	if not PRESETS.has(p_preset):
		return
	_set_preset(p_preset)
	_changed()

## The next preset in ORDER (`step` 1 or -1); from Custom it goes to the one last chosen.
func step_preset(step: int) -> void:
	var now := label()
	if now == CUSTOM:
		apply_preset(preset if PRESETS.has(preset) else DEFAULT)
	else:
		apply_preset(ORDER[posmod(ORDER.find(now) + step, ORDER.size())])

func set_value(key: String, value: float) -> void:
	var spec := slider(key)
	assert(not spec.is_empty(), "unknown tuning value " + key)
	set(key, clampf(snappedf(value, float(spec[4])), float(spec[2]), float(spec[3])))
	_changed()

func get_value(key: String) -> float:
	return float(get(key))

static func slider(key: String) -> Array:
	for spec: Array in SLIDERS:
		if spec[0] == key:
			return spec
	return []

func values() -> Dictionary:
	var out := {}
	for spec: Array in SLIDERS:
		out[spec[0]] = float(get(spec[0]))
	return out

## The name of the preset matching all eight numbers, or "custom".
func label() -> String:
	for name: String in ORDER:
		var same := true
		for key: String in PRESETS[name]:
			same = same and absf(float(get(key)) - float(PRESETS[name][key])) < 0.0005
		if same:
			return name
	return CUSTOM

func title() -> String:
	return String(TITLES[label()])

## The numbers as one short line a person can read back. `view` adds what is
## not part of a preset: the field of view and the strength of the speed effects.
func line(view: Object = null) -> String:
	var text := "%s: run %s, flow %s, jump %s, gravity %s/%s, air %s, traffic x%s, coyote %s" % [
		title(), _n(run_speed), _n(flow_speed), _n(jump_speed), _n(gravity_up), _n(gravity_down), _n(air_control), _n(traffic_scale), _n(coyote_time)]
	if view != null and "fov" in view:
		text += ", fov %d" % roundi(float(view.get("fov")))
	if view != null and "speed_effects" in view:
		text += ", effects %d%%" % roundi(float(view.get("speed_effects")) * 100.0)
	return text

static func _n(v: float) -> String:
	var text := "%.2f" % v
	while text.ends_with("0"):
		text = text.left(-1)
	return text.trim_suffix(".")

# --- what follows from the eight ---------------------------------------------------

func top_speed(flow: int) -> float:
	return run_speed + flow_speed * float(flow)

## Ratios of the first build's movement table: 80, 60 and 6 m/s² at 10 m/s.
func ground_accel() -> float:
	return run_speed * 8.0

func stop_decel() -> float:
	return run_speed * 6.0

## A neutral Loose touchdown coasts for 0.4 s from base run speed.
## A held direction still takes over immediately. Ordinary ground stops use
## the surface brake. Custom slider settings keep the original catch.
func ground_braking(surface_brake: float, touchdown: float) -> float:
	if touchdown > 0.0 and label() == "loose":
		return run_speed / 0.4
	return maxf(stop_decel() * surface_brake, touchdown)

func overspeed_bleed() -> float:
	return run_speed * 0.6

func air_control_against() -> float:
	return air_control * (50.0 / 35.0)

func double_jump_speed() -> float:
	return jump_speed * (8.5 / 9.2)

func double_jump_min_speed() -> float:
	return run_speed * 0.6

func wall_kick_up() -> float:
	return jump_speed * (8.5 / 9.2)

func wall_kick_away() -> float:
	return run_speed * 0.7

func slide_min_speed() -> float:
	return run_speed * 0.6

func slide_friction() -> float:
	return run_speed * 0.2

func slide_end_speed() -> float:
	return run_speed * 0.3

func slide_bonus() -> float:
	return run_speed * 0.2

func slide_bonus_ceiling() -> float:
	return run_speed * 0.3

func save_bounce() -> float:
	return jump_speed * (11.0 / 9.2)

## The speed an ordinary jump lands at on the flat (m/s), and how that compares
## with the first build's (10.74 m/s). What counts as a soft or a hard landing
## (its sound, the camera's dip and shake) is measured against it: a preset
## with more gravity lands every jump faster and it is still an ordinary landing.
func landing_speed() -> float:
	return jump_speed * sqrt(gravity_down / gravity_up)

func fall_scale() -> float:
	return landing_speed() / (9.2 * sqrt(30.0 / 22.0))

## Height of a jump (m).
func apex() -> float:
	return jump_speed * jump_speed / (2.0 * gravity_up)

## Seconds in the air for a jump that lands `rise` metres above where it began (NAN when out of reach).
func air_time(rise := 0.0) -> float:
	var top := apex()
	if rise > top:
		return NAN
	return jump_speed / gravity_up + sqrt(2.0 * (top - rise) / gravity_down)

## Metres a running jump covers on the flat, relative to the roof left.
func reach(flow := 0) -> float:
	return top_speed(flow) * air_time()

## Metres the authored gaps between vehicles are longer than the first
## build's: what a base jump reaches beyond the first build's, so a jump lands
## on the next vehicle where it landed before.
func gap_extra() -> float:
	return clampf(reach() - Tuning.of("first").reach(), -1.5, 8.0)

# --- saving -------------------------------------------------------------------------

func save_to(file: String) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", VERSION)
	cfg.set_value("tuning", "preset", preset)
	for spec: Array in SLIDERS:
		cfg.set_value("tuning", String(spec[0]), float(get(spec[0])))
	return cfg.save(file)

## Load what the file has; anything missing or malformed keeps the default preset's number.
func load_from(file: String) -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(file)
	if err != OK:
		return err
	loaded_version = file_version(cfg)
	_migrate(cfg, loaded_version)
	var name := String(cfg.get_value("tuning", "preset", DEFAULT))
	_set_preset(name if PRESETS.has(name) else DEFAULT)
	for spec: Array in SLIDERS:
		var v: Variant = cfg.get_value("tuning", String(spec[0]), get(spec[0]))
		if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			set(spec[0], clampf(float(v), float(spec[2]), float(spec[3])))
	changed.emit()
	return OK

## The version a tuning file was written in: [meta] version, 1 when it has none.
static func file_version(cfg: ConfigFile) -> int:
	var v: Variant = cfg.get_value("meta", "version", 1)
	return int(v) if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT else 1

## Bring a file read from disk up to VERSION, in place, one step at a time.
## 1 -> 2: nothing to change. A version 1 file has the preset and the eight
## numbers under [tuning] exactly as now (the layout has not changed since the
## first Tuning page); a number it lacks keeps the saved preset's value and
## its numbers win over the preset's, so a player's profile reads as it did.
static func _migrate(cfg: ConfigFile, from: int) -> void:
	if from < 2:
		pass
	cfg.set_value("meta", "version", VERSION)

## The text file beside the save file that holds the values line: the same
## name with ".txt" (user://tuning.txt beside user://tuning.cfg).
static func note_path() -> String:
	return path.get_basename() + ".txt"

## Write the values line to the text file (the shared object does it after
## every change; the settings screen after a view setting changed).
func write_note(view: Object = null) -> void:
	if autosave_path == "":
		return
	var f := FileAccess.open(note_path(), FileAccess.WRITE)
	if f != null:
		f.store_line(line(view))
		f.store_line("")
		f.store_line("Traffic Abuser tuning values. Read the first line back to us, or send this file.")
		f.close()

func _changed() -> void:
	if autosave_path != "":
		save_to(autosave_path)
		write_note(GameSettings.shared())
	if self == _active:
		_tell_the_rest()
	changed.emit()
