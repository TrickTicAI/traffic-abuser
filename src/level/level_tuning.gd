## The movement preset a level is built and checked for.
##
## A level file is written in the design documents' units: metres and metres
## per second as they are at the BASE preset (a 10 m/s runner, traffic at the
## documents' speeds). The builder turns every number into real ones as the
## level file runs:
##
##   distances along the road, and speeds   x traffic   (so a beat that was
##       2 s away is still 2 s away when the traffic is faster)
##   gaps between vehicles                  x reach     (the flat single jump
##       at Flow 0, against the BASE preset's 7.76 m)
##   a leap from a standing thing to a place x leap     (the flight with the
##       double jump at Flow 0 from that thing's height down to the road,
##       against the BASE preset's: LevelBuilder.past())
##   times, heights, lanes, vehicle sizes   as written
##
## A hazard type's default for a setting that is a distance along the road or a
## speed of traffic (the catalog's `sight`, `approach`, `front_speed`, ...) is
## scaled the same way when the level file does not write it (along_defaults()).
##
## So another preset is a re-validation, not a rewrite: the same level file is
## built again and every rule is checked with the new numbers
## (tools/level/validate.gd, tools/level/evidence.sh). Star times are times, so
## they are not scaled; they are recorded again from finishes.
##
## The movement numbers are the player's own (Player.RUN_SPEED and the rest:
## whatever the game is running with) and the traffic scale is the same
## preset's (src/tuning.gd); Tuning calls LevelTuning.reset() whenever the
## numbers in use change, so the next level built has them. For a check of a preset
## the game does not run with yet, the environment variable TA_TUNING names
## the numbers: TA_TUNING="run=12.5,traffic=1.25" (keys: run, flow_step, jump,
## double, g_up, g_down, traffic).
class_name LevelTuning
extends RefCounted

const BASE := {"run": 10.0, "flow_step": 0.75, "jump": 9.2, "double": 8.5, "g_up": 22.0, "g_down": 30.0, "traffic": 1.0}

## Hazard parameters that are distances along the road.
const ALONG_PARAMS := ["sight", "ahead", "within", "stop", "from", "approach", "front_speed", "behind", "depth", "arm", "to", "restart_behind", "segment"]
## Settings of that name that are a size on one hazard type, not a distance
## along the road (a roadblock's depth is its own thickness; a fire front's
## depth is the stretch of road that burns): not scaled there.
const SIZE_PARAMS := {"roadblock": ["depth"], "rubble_wall": ["depth"]}

## Whether setting `name` of a hazard of type `type` is a distance along the road.
static func is_along(type: String, name: String) -> bool:
	return ALONG_PARAMS.has(name) and not (SIZE_PARAMS.get(type, []) as Array).has(name)

## A hazard type's own defaults that are distances along the road (or speeds
## of traffic), in real units. The builder gives every hazard these, so a
## setting the level file leaves alone is scaled like one it writes.
static func along_defaults(type: String) -> Dictionary:
	var out := {}
	var params: Dictionary = (LevelCatalog.HAZARDS.get(type, {}) as Dictionary).get("params", {})
	for name: String in params:
		if is_along(type, name):
			out[name] = along(float(params[name]))
	return out

static var _now := {}

## The numbers in force: {run, flow_step, jump, double, g_up, g_down, traffic}.
static func now() -> Dictionary:
	if _now.is_empty():
		_now = {
			"run": float(Player.RUN_SPEED), "flow_step": float(Player.FLOW_SPEED),
			"jump": float(Player.JUMP_SPEED), "double": float(Player.DOUBLE_JUMP_SPEED),
			"g_up": float(Player.GRAVITY_RISING), "g_down": float(Player.GRAVITY_FALLING),
			"traffic": Tuning.active().traffic_scale,
		}
		var env := OS.get_environment("TA_TUNING")
		if env != "":
			_now.merge(parse(env), true)
	return _now

## Change some of the numbers (a preset of the game, or a check of one).
## Levels built before this call keep the numbers they were built with:
## build them again.
static func use(changes: Dictionary) -> void:
	var n := now().duplicate()
	for k: String in changes:
		if BASE.has(k):
			n[k] = float(changes[k])
	_now = n
	LevelReach.forget()

## Back to the player's own numbers (and TA_TUNING, when set).
static func reset() -> void:
	_now = {}
	LevelReach.forget()

## "run=12.5,traffic=1.25" as a dictionary; unknown keys are dropped.
static func parse(text: String) -> Dictionary:
	var out := {}
	for part: String in text.replace(" ", ",").split(",", false):
		var kv := part.split("=")
		if kv.size() == 2 and BASE.has(kv[0]) and kv[1].is_valid_float():
			out[kv[0]] = float(kv[1])
	return out

static func value(key: String) -> float:
	return float(now()[key])

## How much faster the traffic is than the documents' speeds.
static func traffic() -> float:
	return value("traffic")

## The flat single jump at Flow 0 (run speed x air time), in metres.
static func hop(n: Dictionary) -> float:
	var apex := float(n.jump) * float(n.jump) / (2.0 * float(n.g_up))
	return float(n.run) * (float(n.jump) / float(n.g_up) + sqrt(2.0 * apex / float(n.g_down)))

## The flat single jump now against the BASE preset's.
static func reach() -> float:
	return hop(now()) / hop(BASE)

## A distance along the road, or a speed of traffic, written in the documents' units.
static func along(x: float) -> float:
	return x * traffic()

## A gap between two vehicles written in the documents' units.
static func gap(x: float) -> float:
	return x * reach()

## The flight of a jump with the double jump at Flow 0 that starts `drop`
## metres above the road and ends on it (run speed x air time), in metres.
static func flight(n: Dictionary, drop: float) -> float:
	var apex := (float(n.jump) * float(n.jump) + float(n.double) * float(n.double)) / (2.0 * float(n.g_up))
	return float(n.run) * ((float(n.jump) + float(n.double)) / float(n.g_up) + sqrt(2.0 * (apex + maxf(drop, 0.0)) / float(n.g_down)))

## A stretch that is one leap from a top `drop` metres up, written in the
## documents' units: it changes with the jump, not with the traffic.
static func leap(x: float, drop: float) -> float:
	return x * flight(now(), drop) / flight(BASE, drop)

## A difficulty variant's changes ({"speed": 28}, {"gaps": [5, 8]}, {"at": 600},
## {"params": {"sight": 200}}) in real numbers; `type` is the hazard's type
## when the entry is a hazard.
static func variant(changes: Dictionary, type := "") -> Dictionary:
	var out := changes.duplicate(true)
	for key: String in out:
		match key:
			"speed", "front", "at":
				out[key] = along(float(out[key]))
			"gaps":
				out[key] = (out[key] as Array).map(func(x: Variant) -> float: return gap(float(x)))
			"params":
				for name: String in (out[key] as Dictionary):
					if is_along(type, name):
						out[key][name] = along(float(out[key][name]))
				# A variant's settings replace the hazard's: the ones it leaves alone keep their scale.
				(out[key] as Dictionary).merge(along_defaults(type), false)
	return out

## One line for a report: what the level was built and checked for.
static func describe() -> String:
	var n := now()
	return "runner %s m/s (+%s per Flow level), jump %s, double jump %s, gravity %s up and %s down, traffic x%s; a flat single jump is %.2f m (x%.2f of the base preset)" % [
		_n(n.run), _n(n.flow_step), _n(n.jump), _n(n.double), _n(n.g_up), _n(n.g_down), _n(n.traffic), hop(n), reach()]

static func is_base() -> bool:
	var n := now()
	for k: String in BASE:
		if not is_equal_approx(float(n[k]), float(BASE[k])):
			return false
	return true

static func _n(x: Variant) -> String:
	return String.num(float(x), 2)
