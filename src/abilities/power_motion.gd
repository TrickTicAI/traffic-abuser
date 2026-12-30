## What an ability may ask of the runner's body, and the part of each tick's
## velocity that answers it. Player holds one (`player.powers`) and calls
## motion() from inside its own integrator, before its ground, air and contact
## rules; Abilities makes the requests (the numbers are AbilityData's).
##
## Every request changes the one velocity the integrator commands on its next
## tick. The solver then moves the body against the world exactly as it does
## for a run or a jump: the same contacts, the same ground and wall rules, the
## same deaths. Nothing here writes a position, a transform or a collision
## setting (tests/abilities.gd reads this source for it, as
## tests/movement_table.gd reads player.gd's).
class_name PowerMotion
extends RefCounted

var diving := false                    # a dive is under way: the landing that ends it bounces
var pulling := false                   # a grapple is reeling the body in
var lift_time := 0.0                   # seconds of thrust left (Jet Burst)
var boost_time := 0.0                  # seconds the camera's dash kick still shows
var dive_bounce := 0.0                 # m/s up from the landing that ends the dive

var _push := Vector3.ZERO
var _launch := 0.0
var _dive := 0.0
var _lift_speed := 0.0
var _lift_accel := 0.0
var _pull_body: Node3D = null
var _pull_local := Vector3.ZERO
var _pull_far := 0.0
var _pull_near := 0.0
var _pull_ease := 0.0
var _pull_accel := 0.0
var _pull_arrive := 0.0
var _pull_time := 0.0

## Add a velocity once (Air Dash, Nitro). `kick` seconds of the camera's dash kick.
func push(velocity_change: Vector3, kick := 0.0) -> void:
	_push += velocity_change
	boost_time = maxf(boost_time, kick)

## Set the vertical speed to `up`: above the surface stood on, or in the world
## when in the air (never less than the rise already there). Spring Heels.
func launch(up: float) -> void:
	_launch = maxf(_launch, up)

## Thrust for `seconds`: in place of gravity the vertical speed is driven up to
## `speed` at `accel` and held there (Jet Burst). From a surface it lifts off.
func lift(speed: float, accel: float, seconds: float) -> void:
	_lift_speed = speed
	_lift_accel = accel
	lift_time = seconds

## Dive straight down at `speed`; the landing that ends the dive bounces
## `bounce` m/s up and the player emits `stomped`. Only in the air (false on a
## surface, or dead).
func dive(player: Player, speed: float, bounce: float) -> bool:
	if player.on_ground or not player.alive:
		return false
	_dive = speed
	dive_bounce = bounce
	return true

## Reel in toward a point of `body` (`local`, in its frame): the speed toward
## the point, relative to it, is `ease` x the distance, between `near` and
## `far` m/s, reached at `accel`; it ends within `arrive` metres, after
## `seconds`, or when jump is pressed (Grapple).
func pull(body: Node3D, local: Vector3, far: float, near: float, ease: float, accel: float, arrive: float, seconds: float) -> void:
	_pull_body = body
	_pull_local = local
	_pull_far = far
	_pull_near = near
	_pull_ease = ease
	_pull_accel = accel
	_pull_arrive = arrive
	_pull_time = seconds
	pulling = true

func end_pull(player: Player, why: String) -> void:
	if not pulling:
		return
	pulling = false
	_pull_body = null
	player.pull_ended.emit(why)

## One tick of the powers: the requests made since the last tick, then the
## line of a grapple. `v` is the velocity the integrator is about to command.
func motion(player: Player, v: Vector3, dt: float) -> Vector3:
	boost_time = maxf(boost_time - dt, 0.0)
	if _push != Vector3.ZERO:
		v += _push
		_push = Vector3.ZERO
	if _launch > 0.0:
		v.y = player.ground_velocity.y + _launch if player.on_ground else maxf(v.y, _launch)
		_launch = 0.0
		diving = false
		player.lift_off()
	if _dive > 0.0:
		if not player.on_ground:
			v.y = minf(v.y, -_dive)
			diving = true
			lift_time = 0.0
			end_pull(player, "let go")
		_dive = 0.0
	if lift_time > 0.0 and player.on_ground:
		v.y = maxf(v.y, player.ground_velocity.y + 2.0)
		player.lift_off()
	if pulling:
		v = _pull_motion(player, v, dt)
	return v

## The vertical speed of one tick of thrust (in place of gravity): up to the
## lift speed and held there. A faster rise (a jump just made) is left to
## `gravity` until it is down to it.
func lifted(vy: float, gravity: float, dt: float) -> float:
	lift_time = maxf(lift_time - dt, 0.0)
	return minf(vy + _lift_accel * dt, _lift_speed) if vy < _lift_speed else maxf(vy - gravity * dt, _lift_speed)

func _pull_motion(player: Player, v: Vector3, dt: float) -> Vector3:
	if _pull_body == null or not is_instance_valid(_pull_body) or not _pull_body.is_inside_tree():
		end_pull(player, "lost")
		return v
	_pull_time -= dt
	var point := _pull_body.global_transform * _pull_local
	var to := point - player.capsule_centre()
	var distance := to.length()
	if distance <= _pull_arrive or _pull_time <= 0.0:
		end_pull(player, "arrived" if distance <= _pull_arrive else "timeout")
		return v
	var anchor_v := Player.velocity_of(_pull_body, point)
	# The frame of the flight is the thing reeled to, so steering after the
	# line lets go is judged against that roof.
	player.air_frame = Vector3(anchor_v.x, 0.0, anchor_v.z)
	player.lift_off()
	return v.move_toward(anchor_v + to / distance * clampf(distance * _pull_ease, _pull_near, _pull_far), _pull_accel * dt)
