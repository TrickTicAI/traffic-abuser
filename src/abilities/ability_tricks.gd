## The scoring hook of the ability system: the tricks only a power can make,
## paid under the rules of every trick in the design ("Scoring, stars and
## flow"): once per distinct encounter, only for going forward, and a landing
## trick only on a completed landing.
##
##   power_hop   a hop (a landing on a vehicle other than the one left, not
##               carried by a throw) in an air time in which the power fired
##               (or half a second before its take-off: a dash into a jump),
##               not behind the take-off point on the roof that was left, onto
##               a vehicle that has not paid it in the last 10 s
##   stomp       a Stomp landing on a vehicle, under the same two rules
##   pulse_hit   a Pulse shot that knocks or sets off something, once per
##               target in 10 s, and only while the runner is moving up the road
##
## It reads the player and is told by Abilities what fired; it never changes
## the player. `trick` carries the points before the Flow multiplier (the
## level system's score multiplies and adds them); `points` is this hook's own
## running total with the multiplier 1 + Flow, kept so the fixture tracks and
## the tests have a number to read.
class_name AbilityTricks
extends RefCounted

signal trick(name: String, points: int, what: String, title: String)

var player: Player = null
var ahead := Vector3.FORWARD        # the way to the finish where the runner is (Abilities sets it from the road)
var paid: Array = []                # [{name, points, what, title, multiplier}] in the order they paid
var points := 0

var _clock := 0.0
var _recent := {}                   # "name|what" -> clock when it last paid
var _air := false
var _from: Object = null            # the body last stood on
var _from_at := Vector3.ZERO        # where, at the last tick on it
var _frame := Vector3.ZERO          # its horizontal velocity at the take-off
var _drift := Vector3.ZERO          # how far it has travelled since
var _power := ""                    # the power that fired in this air time, or just before its take-off
var _power_at := 0.0
var _thrown := false

func reset() -> void:
	paid.clear()
	points = 0
	_clock = 0.0
	restarted()

## A checkpoint restart: the chain starts again; what was paid stays paid.
func restarted() -> void:
	_recent.clear()
	_air = false
	_from = null
	_power = ""
	_thrown = false

func attach(p: Player) -> void:
	player = p
	_air = false
	_from = null
	_power = ""
	_thrown = false

## One physics tick, before the body moves.
func watch(dt: float) -> void:
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	_clock += dt
	if player.on_ground:
		_air = false
		if _clock - _power_at > AbilityData.TAKE_OFF_GRACE:
			_power = ""
		_thrown = false
		_from = player.ground
		_from_at = player.global_position
		return
	if not _air:
		_air = true
		_frame = player.air_frame
		_drift = Vector3.ZERO
	_drift += _frame * dt
	if player.thrown_time > 0.0:
		_thrown = true

## Abilities: a power fired. Fired on a surface it belongs to the jump that
## leaves within TAKE_OFF_GRACE seconds (a dash at the take-off).
func power_fired(id: String) -> void:
	_power = id
	_power_at = _clock

## Player.landed. Pays the power hop when this landing completes one.
func landed(surface: Object) -> void:
	var power := _power
	_power = ""
	if power == "" or _thrown or not _forward() or not surface is Vehicle or not is_instance_valid(_from) or not _from is Vehicle or surface == _from:
		return
	if _fresh("power_hop", _id(surface)):
		_pay("power_hop", _id(surface), String(AbilityData.POWER_HOP_TITLES.get(power, "POWER HOP")))

## Player.stomped: the dive landed on `surface`.
func stomped(surface: Object) -> void:
	if not surface is Vehicle or not _forward():
		return
	if _fresh("stomp", _id(surface)):
		_pay("stomp", _id(surface), "STOMP")

## Abilities: a Pulse shot knocked or set off `target`.
func pulse_hit(target: Object) -> void:
	if player == null or not is_instance_valid(player) or player.linear_velocity.dot(ahead) <= 0.0:
		return
	if _fresh("pulse_hit", _id(target)):
		_pay("pulse_hit", _id(target), "PULSE HIT")

## The landing point is not behind the take-off point, on the roof that was left.
func _forward() -> bool:
	if not _air:
		return true
	var moved := player.global_position - _from_at - _drift
	return Vector3(moved.x, 0.0, moved.z).dot(ahead) >= -AbilityData.BACKWARD

func _fresh(name: String, what: String) -> bool:
	var key := name + "|" + what
	if _recent.has(key) and _clock - float(_recent[key]) < AbilityData.SAME_AGAIN:
		return false
	_recent[key] = _clock
	return true

func _pay(name: String, what: String, title: String) -> void:
	var base := int(AbilityData.TRICKS[name].points)
	var multiplier := 1 + (player.flow if player != null and is_instance_valid(player) else 0)
	points += base * multiplier
	paid.append({"name": name, "points": base, "what": what, "title": title, "multiplier": multiplier})
	trick.emit(name, base, what, title)

static func _id(what: Object) -> String:
	if what == null or not is_instance_valid(what):
		return ""
	if what is Node:
		return String((what as Node).get_meta("plan_id", str(what.get_instance_id())))
	return str(what.get_instance_id())
