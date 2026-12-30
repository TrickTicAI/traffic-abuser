## The player: a rigid-body capsule (Jolt) with a custom velocity integrator.
## Every tick this script reads the contacts the solver found, decides the
## velocity it wants for the next step and hands that to the physics engine,
## which resolves it against the world. No state sets the position or skips
## collision, and vehicles and hazards push and throw the body like any other.
##
## Nothing gets inside anything because the project's speculative contact
## distance is 0.5 m (project.godot): the solver sees every pair that could
## meet within a tick at up to 60 m/s closing speed, whichever of the two is
## moving, and stops them at the surface. So Jolt reports contacts that are
## still up to 0.5 m apart, and this script works out for each one whether it
## touches now, or will within the tick (see _integrate_forces).
##
## Faces (docs: "The hold"). A truck's side or back is something to use:
## coming down against one in the air the runner catches it, rides with the
## truck and slides down slowly while the grip lasts, and a jump from the hold
## is the climb over it or the kick away. Its front throws. A wall, and the
## side of scenery, give the wall kick and no more; the top of scenery
## (Layers.SCENERY) kills like the road, and neither is ever ground. The
## ledge assist takes a real, open top within its reach, once per air time
## for each body.
##
## The numbers of the movement table (the design notes) that
## define feel live in `tuning` (src/tuning.gd): presets and the Tuning page
## change them while the game runs, and tests/movement_table.gd asserts every
## row from the same object. What is constant below is the body and the rules.
class_name Player
extends RigidBody3D

signal jumped(how: String)                    # "jump", "coyote", "double", "wall", "slide"
signal landed(fall_speed: float, surface: Object)
signal hopped(from: Object, to: Object)       # landed on a vehicle other than the one left
signal slide_started(boost: float)
signal ledge_assisted(height: float)
signal face_caught(body: Object)              # the hands took hold of a truck's side or back (see "The hold")
signal face_released(why: String)             # "jump", "grip" (it ran out), "lost" (the face ended), "landed", "ledge", "thrown", "let go", "dead"
signal thrown(by: Object, speed: float)
signal died(reason: String)
signal saved(reason: String)                  # a free save was spent on what would have been this death
signal stomped(surface: Object, fall_speed: float)   # a dive (Stomp) landed and bounced
signal pull_ended(why: String)                # a grapple pull is over: "arrived", "let go", "timeout", "lost"

# --- Movement table: the body and the rules (the speeds are in `tuning`) ------
const RADIUS := 0.34
const HEIGHT := 1.8
const EYE_HEIGHT := 1.62
const SLIDE_HEIGHT := 1.0
const SLIDE_EYE_HEIGHT := 0.9
const TOUCHDOWN_STOP_DISTANCE := 0.8          # a landing with no key held stops within this distance
const ROOF_CATCH_TIME := 0.18                 # include key releases just after contact
const ROOF_STOP_DISTANCE := 0.14              # m stopping target after confirming release
const DOOR_SLIDE_SPEED := 0.55                # m/s down the cargo door
const FLOW_MAX := 4
const MAX_FALL_SPEED := 45.0
const SAVE_GRACE := 0.35                      # seconds after a save in which the same touch cannot kill
const JUMP_BUFFER := 0.15
const SLIDE_STEER := 0.25
const STABLE_LANDING_TIME := 0.2              # on a surface this long, not sliding, re-arms the slide bonus
const LEDGE_HEIGHT := 0.55
const LEDGE_TIME := 0.12
const LEDGE_CLEAR := 0.04
const KERB_HEIGHT := 0.2                      # an edge this low is stepped over by moving into it, no key needed
const THROWN_STEER := 0.4
const THROWN_TIME := 0.3
# --- The old names of the tunable numbers --------------------------------------
# Read-only: the value the game is running with now (Tuning.active(), the
# default preset until something chooses another), for code that plans on
# paper (the level system's reach and its bot). They are not constants any
# more: a `const` cannot be made from one. The controller itself reads
# `tuning`, the object it was made with.
static var RUN_SPEED: float:
	get: return Tuning.active().run_speed
static var GROUND_ACCEL: float:
	get: return Tuning.active().ground_accel()
static var STOP_DECEL: float:
	get: return Tuning.active().stop_decel()
static var FLOW_SPEED: float:
	get: return Tuning.active().flow_speed
static var OVERSPEED_BLEED: float:
	get: return Tuning.active().overspeed_bleed()
static var JUMP_SPEED: float:
	get: return Tuning.active().jump_speed
static var GRAVITY_RISING: float:
	get: return Tuning.active().gravity_up
static var GRAVITY_FALLING: float:
	get: return Tuning.active().gravity_down
static var COYOTE_TIME: float:
	get: return Tuning.active().coyote_time
static var SAVE_BOUNCE: float:
	get: return Tuning.active().save_bounce()
static var AIR_ACCEL: float:
	get: return Tuning.active().air_control
static var AIR_ACCEL_AGAINST: float:
	get: return Tuning.active().air_control_against()
static var DOUBLE_JUMP_SPEED: float:
	get: return Tuning.active().double_jump_speed()
static var DOUBLE_JUMP_MIN_SPEED: float:
	get: return Tuning.active().double_jump_min_speed()
static var SLIDE_MIN_SPEED: float:
	get: return Tuning.active().slide_min_speed()
static var SLIDE_FRICTION: float:
	get: return Tuning.active().slide_friction()
static var SLIDE_END_SPEED: float:
	get: return Tuning.active().slide_end_speed()
static var SLIDE_BONUS: float:
	get: return Tuning.active().slide_bonus()
static var SLIDE_BONUS_CEILING: float:
	get: return Tuning.active().slide_bonus_ceiling()
static var WALL_KICK_UP: float:
	get: return Tuning.active().wall_kick_up()
static var WALL_KICK_AWAY: float:
	get: return Tuning.active().wall_kick_away()
# --- Flow (docs: Scoring, stars and flow) -----------------------------------
const FLOW_DROP_TIME := 3.5                   # Flow drops a level after this long without a hop or trick
# --- Controller internals (not in the table) --------------------------------
const MASS := 80.0
const WALKABLE_NORMAL_Y := 0.7071             # cos 45°: a slope steeper than 45 degrees is not ground
const WALL_NORMAL_Y := 0.3                    # flatter than this counts as a face to kick off
const SNAP_SPEED := 6.0                       # m/s to close a gap under the feet
const SNAP_DISTANCE := 0.2                    # ground this close under the feet keeps you grounded
const CONTACT_SLOP := 0.03                    # a reported contact this close is a touch
const WALL_REACH := 0.08                      # a face this close counts as touched for the wall kick and ledge assist
const WALL_GRACE := 0.1                       # a face stays kickable this long after the touch
const JUMP_LOCK := 0.08                       # ground contacts are ignored this long after a take-off
const LIP_SPEED := 1.5                        # m/s outward over an edge: faster than this is leaving it, slower is standing on its lip
const LIP_FALL := 3.0                         # m/s down onto an edge not yet touched: faster than this is still falling, not standing on it
const FRONT_DEPTH := 1.2                      # m from the nose of a hull: a forward-looking face within this is the truck's front
const HOLD_CLEAR := 2.5                       # m under the feet: with something to stand on this near below, a face is not caught (it is a drop to a lower level)
const HOLD_TIME := 1.0                        # seconds the grip on a truck's side or back lasts
const HOLD_SLIDE_SPEED := 1.0                 # m/s down the face while it lasts
const HOLD_BRAKE := 60.0                      # m/s^2 that takes the fall, and the drift along the face, out at the catch
const HOLD_PRESS := 0.5                       # m/s into the face that keeps the body on it
const HOLD_LOST := 0.1                        # seconds without the face beside the body: it has ended, the hold is over
const AWAY_HOLD := 0.3                        # the share of the held direction that must point out of a truck's face for the jump off it to be the kick away
const CLIMB_CLEAR := 0.25                     # m over the top a climb off a truck's face is aimed
const CLIMB_REACH := 5.0                      # m above the feet that top is looked for
const CLIMB_IN := 3.0                         # m/s onto the top once the feet are over its edge
const CLIMB_TIME := 1.2                       # seconds a climb is given to get there
const CLIMB_HOLD := 0.5                       # the share of the held direction that must point into a face for a kick to be a climb
const LEDGE_CARRY_TIME := 0.2                 # after the lift of a ledge assist: at most this long level, until the feet are over the top
const LEDGE_CARRY_SPEED := 3.0                # m/s onto the top at least, during the lift and the carry
const THROW_MIN_SPEED := 4.0                  # a body hitting you at least this fast throws you
const CRUSH_DEPTH := 0.12                     # squeezed this far by two opposing solids...
const CRUSH_TICKS := 3
                        # ...for this many ticks is a crush
## What a surface does to grip. A body says so with metadata "surface", a
## dictionary with any of these keys (ice: {"brake": 0.15, "slide_friction": 0.2}).
## Only the sustained no-input brake and the slide's friction change; top
## speed, acceleration and the touchdown catch are the same everywhere.
const SURFACE_DEFAULT := {"brake": 1.0, "slide_friction": 1.0}
const CARRY_GAIN_MAX := 0.25                  # m/s per tick (30 m/s²): the most of a surface's acceleration that is anticipated

## The movement numbers in use. The game's own by default; a test may hand a
## player another object.
var tuning: Tuning = Tuning.active()
var yaw := 0.0                                # set by the camera every drawn frame (radians, 0 looks along -Z)
var pitch := 0.0                              # the camera's pitch (radians, up is positive); powers that aim read it
var mirrored := false
var air_gravity := 1.0
var flow := 0
var alive := true
var death_reason := ""
var controls_enabled := true
## Hold or toggle (GameSettings slide_mode and grab_mode; Game sets these for
## a person's run, a bot's run keeps the default hold). slide_toggle: one
## press of the slide key starts the slide, the next press or the slide's own
## end (too slow) stops it. grab_toggle: in the air, one press of the slide
## key lets go of a truck's side and passes faces until the next landing (or
## the next press), where holding it does that by default.
var slide_toggle := false
var grab_toggle := false
var on_ground := false
var ground: Object = null                     # the body stood on
var ground_normal := Vector3.UP
var ground_velocity := Vector3.ZERO           # world velocity of the surface point under the feet
var surface := SURFACE_DEFAULT                # the profile of what is underfoot (see surface_of)
var air_frame := Vector3.ZERO                 # horizontal world velocity of the surface last left
var air_time := 0.0
var sliding := false
var crouched := false
var thrown_time := 0.0
var surface_speed := 0.0                      # horizontal speed relative to the surface stood on or last left
var fall_speed := 0.0                         # last landing's vertical speed into the surface
var last_takeoff := ""
var kill_height := -30.0
## Seconds after an edge in which a press is still a full jump: the tuning's,
## until a difficulty sets its own (Easy: 0.18 s).
var coyote_time: float:
	get:
		return _coyote_own if _coyote_own >= 0.0 else tuning.coyote_time
	set(value):
		_coyote_own = value
var free_saves := 0                           # deadly touches that bounce instead of killing (Easy: one per section)
var immortal := false                         # the run is over (finish crossed): nothing kills any more
var stats := {"jumps": 0, "double_jumps": 0, "wall_kicks": 0, "slides": 0, "ledge_assists": 0, "hops": 0, "throws": 0}
# The hooks of the ability system (src/abilities): what it asks of the body is
# in `powers`, and powers.motion() below is the one place it joins the tick.
var powers := PowerMotion.new()
var stride := Stride.new()                    # the footstep clock the sound and the hands read (read only outside)
var deadly_guard := Callable()                # asked (reason) before a deadly touch kills: true and it bounces instead (shield, airbag)
var throw_guard := Callable()                 # asked (by) before a hazard's throw is taken: true and it is blocked (shield)

var _shape: CapsuleShape3D
var _shape_node: CollisionShape3D
var _jump_buffer := 0.0
var _coyote := 0.0
var _jump_lock := 0.0
var _double_used := false
var _save_time := 0.0
var _pending_save := false
var _slide_bonus_armed := true
var _slide_key_was := false                   # the slide key on the last tick (for the toggles' presses)
var _slide_latch := false                     # slide_toggle: the slide is wanted
var _pass_latch := false                      # grab_toggle: faces are let go and passed until the next landing
var _stable_time := 0.0
var _airborne_since_bonus := true
var _touchdown_decel := 0.0
var _rest_time := 0.0
var _first_steps := 0.0
var _strafe_time := 0.0
var _straighten_time := 0.0
var _cross_landing := false
var _was_neutral := false
var _kicked_faces := {}
var _ledged := {}                             # bodies whose ledge assist this air time has had (instance id -> true)
var face_hold := false                        # gripping a truck's side or back (read only outside: the hands, the tests)
var _hold_time := 0.0                         # seconds of that grip left
var _hold_body: Object = null
var _hold_key := ""
var _hold_normal := Vector3.ZERO              # the held face's outward normal in the truck's own frame: a side or the back, squarely
var _held_faces := {}                         # faces held this air time (face key -> true): one hold each
var _climb_time := 0.0                        # seconds left of a climb over a truck's face
var _climb_body: Object = null
var _door_vault := false
var _climb_way := Vector3.ZERO                # the way onto the top it goes for, in the truck's own frame
var _climb_top: Variant = null                # that top, a point in the truck's own frame (null: none was found, the climb is a plain jump up the face)
var _left_body: Object = null
var _air_ticks := 0
var _wall_time := INF
var _wall_normal := Vector3.ZERO
var _wall_velocity := Vector3.ZERO
var _wall_body: Object = null
var _wall_point := Vector3.ZERO
var _ledge_time := 0.0
var _ledge_rise := 0.0
var _ledge_velocity := Vector3.ZERO
var _ledge_body: Object = null
var _fast_ledge_top: Variant = null           # a fast transfer's lift target in the receiving vehicle's frame
var _commanded := Vector3.ZERO                # the velocity handed to the solver last tick
var _coyote_own := -1.0                       # coyote time set from outside (below zero: none, the tuning's applies)
var _on_lip := false                          # the floor is the edge of a top, under the round foot (see _integrate_forces)
var _lip_normal := Vector3.UP                 # the top's own normal just inside that edge
var _ledge_carry := 0.0                       # seconds left of a ledge assist's carry onto the top
var _carry_id := 0                            # the body under the feet last tick, and its velocity then
var _carry_linear := Vector3.ZERO
var _crush_ticks := 0
var _flow_idle := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _ledge_ray := PhysicsRayQueryParameters3D.new()   # also reports a start inside a solid (see _try_ledge)
var _stand_query := PhysicsShapeQueryParameters3D.new()
var _room_query := PhysicsShapeQueryParameters3D.new()   # the body as it is now, for "is there room to stand on that top"
var _room_shape := CapsuleShape3D.new()
var _pending_throw := Vector3.ZERO
var _updraft := 0.0

func _init() -> void:
	mass = MASS
	custom_integrator = true
	lock_rotation = true
	# No continuous collision here: Jolt's sweep stops this body against where
	# a fast vehicle will be at the end of the step, which leaves it behind
	# and inside. Speculative contacts (see the top of the file) cover both.
	continuous_cd = false
	can_sleep = false
	contact_monitor = true
	# Jolt also reports speculative pairs. A chevron against a curved
	# barrier can fill 24 slots before the actual road contact arrives.
	max_contacts_reported = 64
	collision_layer = Layers.PLAYER
	collision_mask = Layers.PLAYER_MASK
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = 0.0
	physics_material_override = pm
	_shape = CapsuleShape3D.new()
	_shape.radius = RADIUS
	_shape.height = HEIGHT
	_shape_node = CollisionShape3D.new()
	_shape_node.name = "Capsule"
	_shape_node.shape = _shape
	_shape_node.position.y = HEIGHT * 0.5
	add_child(_shape_node)
	add_to_group("player")
	_ray.collision_mask = Layers.PLAYER_MASK
	_ledge_ray.collision_mask = Layers.PLAYER_MASK
	_ledge_ray.hit_from_inside = true
	_stand_query.collision_mask = Layers.PLAYER_MASK
	var standing := CapsuleShape3D.new()
	standing.radius = RADIUS - 0.02
	standing.height = HEIGHT - 0.04
	_stand_query.shape = standing
	_room_query.collision_mask = Layers.PLAYER_MASK
	_room_shape.radius = RADIUS - 0.02
	_room_query.shape = _room_shape

func _ready() -> void:
	_ray.exclude = [get_rid()]
	_ledge_ray.exclude = [get_rid()]
	_room_query.exclude = [get_rid()]
	_stand_query.exclude = [get_rid()]

## Top speed on a surface right now (m/s relative to it).
func top_speed() -> float:
	return tuning.top_speed(flow)

func eye_height() -> float:
	return SLIDE_EYE_HEIGHT if crouched else EYE_HEIGHT

## Centre of the capsule in world space.
func capsule_centre() -> Vector3:
	return global_position + Vector3.UP * _shape.height * 0.5

func capsule_height() -> float:
	return _shape.height

## True while the double jump has not been used in this air time.
func double_jump_available() -> bool:
	return not _double_used

## Press jump (the input path calls this; so may a start that begins on Space).
func press_jump() -> void:
	_jump_buffer = JUMP_BUFFER

## A hazard throws the player: add this velocity change.
func throw(velocity_change: Vector3, by: Object = null) -> void:
	if throw_guard.is_valid() and bool(throw_guard.call(by)):
		return
	_pending_throw += velocity_change
	_note_throw(by, velocity_change.length())

## End the attempt. A deadly touch (the road, a hazard) spends a free save
## instead when there is one: the player is bounced up at SAVE_BOUNCE with the
## double jump back. `hard` deaths cannot be saved: a fall out of the world, a
## crush, anything the course itself decides.
func die(reason: String, hard := false) -> void:
	if not alive or immortal:
		return
	if not hard and _save_time > 0.0:
		return
	var guarded := not hard and deadly_guard.is_valid() and bool(deadly_guard.call(reason))
	if guarded or (not hard and free_saves > 0):
		if not guarded:
			free_saves -= 1
		_save_time = SAVE_GRACE
		_pending_save = true
		_double_used = false
		saved.emit(reason)
		return
	alive = false
	death_reason = reason
	flow = 0
	_end_hold("dead")
	_climb_time = 0.0
	died.emit(reason)

func _unhandled_input(event: InputEvent) -> void:
	if controls_enabled and event.is_action_pressed("jump") and not event.is_echo():
		press_jump()

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	_read_slide_key()
	var v := state.linear_velocity + _pending_throw
	_pending_throw = Vector3.ZERO
	var feet := state.transform.origin

	# --- What the solver found last step -----------------------------------
	var floor_found := false
	var floor_n := Vector3.UP
	var floor_v := Vector3.ZERO
	var floor_body: Object = null
	var floor_gap := 0.0
	var lying := false                         # something walkable is under the body, footing or not (for a dead body)
	var lying_v := Vector3.ZERO
	var wall_found := false
	var side := Vector3.ZERO                   # outward direction of a face or edge beside us (for the ledge assist)
	var side_body: Object = null               # ...and whose it is
	var side_v := Vector3.ZERO                 # ...and how that body moves there
	var side_point := Vector3.ZERO             # ...and where on it
	var blocks: Array[Vector3] = []            # the same for every face we touch or are about to: no pushing into those
	var squeeze: Array = []                    # [normal, depth, body id, speed toward us] of every touching solid
	var props: Array = []                      # [normal, body, its velocity] of every edge or steep slope the foot rests on
	for i in state.get_contact_count():
		var body := state.get_contact_collider_object(i)
		if body == null:
			continue
		var n := state.get_contact_local_normal(i)
		var body_v := state.get_contact_collider_velocity_at_position(i)
		# The reported points are where the two surfaces were when the last
		# step began. `met`: the solver had to act on this pair in that step.
		# `gap`: how far apart they are now. `meeting`: they touch now or will
		# within the coming step.
		var gap_then := (state.get_contact_local_position(i) - state.get_contact_collider_position(i)).dot(n)
		var closing_then := (body_v - _commanded).dot(n)
		var met := gap_then - closing_then * dt <= CONTACT_SLOP
		var gap := gap_then - (body_v - state.linear_velocity).dot(n) * dt
		var touching := gap <= CONTACT_SLOP
		var meeting := touching or (body_v - v).dot(n) * dt >= gap - CONTACT_SLOP
		var layer: int = (body as CollisionObject3D).collision_layer
		if touching and (layer & Layers.DEADLY):
			die("road")
		# Scenery is a wall from the side; to stand on any of it is to touch the road.
		if touching and (layer & Layers.SCENERY) and n.y >= WALKABLE_NORMAL_Y:
			die("road")
		if touching:
			squeeze.append([n, -gap, body.get_instance_id(), body_v.dot(n)])
		if n.y >= WALKABLE_NORMAL_Y:
			if meeting:
				lying = true
				lying_v = body_v
			# The road, and the top of scenery, are never ground: the feet do
			# not land on them, stand on them or jump off them. Before, the
			# road counted as a floor on the one tick between "about to meet"
			# and the touch that kills, and a jump press buffered in the
			# 0.15 s before hitting the road was a full jump off it, with the
			# double jump given back: mashing jump crossed the road alive.
			# (After the finish nothing kills, and the road is ground.)
			var footing := immortal or not (layer & Layers.NO_FOOTING)
			if footing and meeting and (not floor_found or n.y > floor_n.y):
				floor_found = true
				floor_n = n
				floor_v = body_v
				floor_body = body
				floor_gap = maxf(gap, 0.0)
		elif n.y > -0.2 and (meeting or gap <= WALL_REACH):
			# A face beside us, or an edge the rounded foot ran into.
			if touching and n.y >= WALL_NORMAL_Y:
				props.append([n, body, body_v])
			var flat := Vector3(n.x, 0.0, n.z)
			if flat.length_squared() > 0.04:
				side = flat.normalized()
				side_body = body
				side_v = body_v
				side_point = state.get_contact_collider_position(i)
				if meeting:
					blocks.append(side)
			if absf(n.y) < WALL_NORMAL_Y:
				wall_found = true
				_wall_time = 0.0
				_wall_normal = side
				_wall_velocity = body_v
				_wall_body = body
				_wall_point = state.get_contact_collider_position(i)
		# Thrown: the other body's surface is coming at us in the world, and
		# faster than we were moving out of its way. It is the body's own
		# motion that must be doing the closing: a runner who moves with a
		# truck and comes sideways into a corner of it that looks forward (a
		# jack, a headboard, the cheek of a cab) is not hit by the truck, and
		# before this he was "thrown" off the very side he should catch.
		var toward := body_v.dot(n)
		if met and toward >= THROW_MIN_SPEED and closing_then >= THROW_MIN_SPEED and n.y < WALKABLE_NORMAL_Y \
				and (body_v - _commanded).dot(body_v.normalized()) >= THROW_MIN_SPEED:
			_note_throw(body, closing_then)
	# Wedged: the round foot rests on an edge (or a slope too steep to stand
	# on) and cannot slip off it, because a face on the other side is in the
	# way: the slot between a cab and its trailer is narrower than the body.
	# Nothing is ground there by its own normal, so the runner hung in it,
	# in the air, with no jump to get out. What holds him up is where he
	# stands: the edge is ground, as the lip of its top. (On scenery that is
	# standing on scenery.)
	if not floor_found:
		for prop: Array in props:
			var prop_n: Vector3 = prop[0]
			var slip := Vector3(prop_n.x, 0.0, prop_n.z).normalized()
			var stopped := false
			for other: Array in squeeze:
				var other_n: Vector3 = other[0]
				if other_n.y < WALL_NORMAL_Y and Vector3(other_n.x, 0.0, other_n.z).dot(slip) < -0.5:
					stopped = true
					break
			if not stopped:
				continue
			if not immortal and ((prop[1] as CollisionObject3D).collision_layer & Layers.NO_FOOTING):
				die("road")
				break
			floor_found = true
			floor_n = prop_n
			floor_v = prop[2]
			floor_body = prop[1]
			floor_gap = 0.0
			break
	if feet.y < kill_height:
		die("fell", true)
	_check_crush(squeeze)
	_save_time = maxf(_save_time - dt, 0.0)
	if _pending_save:
		# A free save: up and away from what would have killed, in the air from this tick.
		_pending_save = false
		v.y = tuning.save_bounce()
		floor_found = false
		powers.diving = false

	if not alive:
		_dead_motion(state, v, lying, lying_v, dt)
		return

	# An edge under the round foot is not a slope. The solver reports the edge
	# of a roof as a floor that tilts further the further the foot's middle is
	# past it; following that "slope" dragged the runner down over the edge at
	# up to 10 m/s and took 4 m/s of run speed with it, on about every second
	# crossing (whichever part of a tick the edge fell in). With nothing under
	# the middle of the foot the floor is an edge: moving out over it is
	# leaving the top, at full speed and level; anything slower stands on the
	# lip as on the top itself: the run follows the surface a foot's radius
	# in from the edge (flat for a roof, the slope along the side of a ramp).
	_on_lip = false
	if floor_found and _probe_down(state, feet).is_empty():
		var rel := v - floor_v
		var outward := Vector3(floor_n.x, 0.0, floor_n.z)
		var leaving := rel.dot(outward.normalized()) if outward.length() > 0.02 else Vector2(rel.x, rel.z).length()
		if leaving > LIP_SPEED:
			floor_found = false
		elif not on_ground and floor_gap > CONTACT_SLOP and _commanded.y - floor_v.y < -LIP_FALL:
			# Coming down beside an edge the round foot has not touched: the
			# solver only expects to meet it (a corner within a tick's fall,
			# measured along the line between the two, though the fall goes
			# straight down past it). Not a landing: the fall goes on as it
			# was commanded, without the push that expectation gave it. If
			# the corner really is in the way the foot touches it next tick
			# and that is the landing.
			floor_found = false
			v = Vector3(_commanded.x, minf(v.y, _commanded.y), _commanded.z)
		else:
			_on_lip = true
			_lip_normal = Vector3.UP
			if outward.length() > 0.02:
				var inside := _probe_down(state, feet - outward.normalized() * RADIUS)
				if not inside.is_empty():
					_lip_normal = inside.normal

	_jump_buffer = maxf(_jump_buffer - dt, 0.0)
	_jump_lock = maxf(_jump_lock - dt, 0.0)
	_wall_time += dt
	thrown_time = maxf(thrown_time - dt, 0.0)
	_update_flow(dt)
	v = powers.motion(self, v, dt)

	if _updraft > 0.0:
		lift_off()
		_jump_buffer = 0.0
		last_takeoff = "updraft"
		v.y = maxf(v.y, _updraft)
		_updraft = 0.0

	# --- Ground: a walkable contact we are not leaving, or ground just under the feet
	var grounded := false
	var gap := 0.0
	var can_land := _jump_lock <= 0.0 and thrown_time <= 0.0
	if can_land:
		if floor_found and (v - floor_v).dot(floor_n) <= 1.0:
			grounded = true
			gap = floor_gap
		elif on_ground:
			var probe := _probe_down(state, feet)
			if not probe.is_empty():
				floor_n = probe.normal
				floor_body = probe.collider
				floor_v = velocity_of(floor_body, probe.position)
				gap = probe.gap
				grounded = (v - floor_v).dot(floor_n) <= 1.0
				if grounded and not immortal and ((floor_body as CollisionObject3D).collision_layer & Layers.NO_FOOTING):
					grounded = false          # never snap down onto the road, or onto scenery

	var wish := _wish_direction()
	var top := top_speed()
	# The carry of a ledge assist ends when the middle of the feet is over the top.
	if _ledge_carry > 0.0:
		_ledge_carry = maxf(_ledge_carry - dt, 0.0)
		var roof := _probe_down(state, feet)
		if not roof.is_empty():
			_ledge_carry = 0.0
			# Close the lift clearance while there is still roof below the feet.
			# Only a floor contact on the next step can give a jump back.
			if can_land and not grounded and _fast_ledge_top != null and roof.collider == _ledge_body:
				var settle := velocity_of(_ledge_body, feet).y - minf(roof.gap / dt, SNAP_SPEED)
				v.y = minf(v.y, settle)
	if _ledge_time <= 0.0 and _ledge_carry <= 0.0 and side != Vector3.ZERO and not _throwing_front(side_body, side, side_v, side_point):
		_try_ledge(state, feet, wish, side)
	# The legs cannot push into a wall, or up a slope too steep to stand on
	# (the solver would turn that push into a climb): steer along it instead.
	var push := wish
	for face in blocks:
		var into := push.dot(face)
		if into < 0.0:
			push -= face * into

	# The hold: what ends it, and what begins it (see _can_hold).
	if face_hold:
		var why := _hold_over(grounded)
		if why != "":
			_end_hold(why)
	elif wall_found and not grounded and _ledge_time <= 0.0 and _ledge_carry <= 0.0 and _can_hold(state, feet, v):
		_start_hold()

	if _ledge_time > 0.0 or _ledge_carry > 0.0:
		v = _ledge_motion(feet, dt)
	elif face_hold:
		v = _hold_motion(state, v, wish, dt)
	elif grounded:
		var close_at := SNAP_SPEED
		if not on_ground:
			_land(v, floor_v, floor_n, floor_body)
			close_at = maxf(close_at, fall_speed)
		on_ground = true
		if floor_body != ground:
			surface = surface_of(floor_body)
		ground = floor_body
		ground_normal = floor_n
		ground_velocity = _carry_velocity(floor_body, feet, floor_v, dt)
		air_time = 0.0
		_air_ticks = 0
		_coyote = coyote_time
		if powers.diving and not ((floor_body as CollisionObject3D).collision_layer & Layers.NO_FOOTING):
			v = _take_off(v, "stomp", dt)          # the dive's landing: straight back up
		else:
			powers.diving = false                 # (the road is no landing: it kills on the touch, as ever)
			v = _ground_motion(v, push, top, minf(gap / dt, close_at), dt)
			if _jump_buffer > 0.0:
				v = _take_off(v, "slide" if sliding else "jump", dt)
	else:
		if on_ground:
			_leave_ground()
		on_ground = false
		ground = null
		_carry_id = 0
		v = _air_motion(state, v, wish, push, top, dt)
		if _climb_time > 0.0:
			v = _climb_motion(state, v, feet, dt)

	_update_crouch(state)
	var frame := ground_velocity if on_ground else air_frame
	surface_speed = Vector2(v.x - frame.x, v.z - frame.z).length()
	stride.advance(on_ground, sliding, surface_speed, dt)
	_commanded = v
	state.linear_velocity = v
	state.angular_velocity = Vector3.ZERO

# --- Ground ---------------------------------------------------------------

func _ground_motion(v: Vector3, wish: Vector3, top: float, close_speed: float, dt: float) -> Vector3:
	# On the lip of an edge the run follows the top beside it, not the tilted
	# contact; only the press that keeps the foot on it follows the contact.
	var n := _lip_normal if _on_lip else ground_normal
	var accel := tuning.ground_accel()
	var rel := v - ground_velocity
	var along := rel - n * rel.dot(n)             # motion in the surface's plane
	var wish_t := wish - n * wish.dot(n)
	if wish_t.length_squared() > 0.0001:
		wish_t = wish_t.normalized() * wish.length()
	var speed := along.length()
	var slide_held := slide_wanted()

	if sliding and (not slide_held or speed < tuning.slide_end_speed()):
		sliding = false
	if not sliding and slide_held and speed >= tuning.slide_min_speed():
		sliding = true
		stats.slides += 1
		var boost := _take_slide_bonus(speed, top)
		along += along.normalized() * boost
		speed += boost
		slide_started.emit(boost)
	if slide_toggle and not sliding:
		_slide_latch = false                       # the toggled slide ended, or found too little speed to begin

	if sliding:
		# Friction, and steering that turns the slide without adding speed.
		var dir := along / maxf(speed, 0.001)
		if wish_t != Vector3.ZERO:
			var turned := (along + wish_t * accel * SLIDE_STEER * dt)
			turned -= n * turned.dot(n)
			if turned.length_squared() > 0.0001:
				dir = turned.normalized()
		along = dir * maxf(speed - tuning.slide_friction() * float(surface.slide_friction) * dt, 0.0)
	elif wish_t == Vector3.ZERO:
		# An angled transfer brings the old truck's sideways speed along.
		# Measure the stop against the new roof at release, even when a key
		# was still down on the exact landing tick.
		# Allow a single neutral tick between direction changes.
		if _was_neutral and _cross_landing and ground is Vehicle and _stable_time < ROOF_CATCH_TIME and float(surface.brake) >= 1.0:
			_touchdown_decel = maxf(_touchdown_decel, speed * speed / (2.0 * ROOF_STOP_DISTANCE))
			along = along.move_toward(Vector3.ZERO, maxf(tuning.stop_decel(), _touchdown_decel) * dt)
		else:
			along = along.move_toward(Vector3.ZERO, tuning.ground_braking(float(surface.brake), _touchdown_decel) * dt)
		if along == Vector3.ZERO:
			_touchdown_decel = 0.0
			_rest_time += dt
			_first_steps = 0.0
	else:
		_touchdown_decel = 0.0
		# A brief stop to correct a landing is still part of the run.
		# Keep the quick sidestep across a narrow roof even from rest.
		var across := ground is Vehicle and absf(wish_t.dot((ground as Vehicle).global_basis.x)) > 0.8
		# Keep the first three ticks of push for a standing jump.
		# A chain of transfers (Flow) retains normal acceleration.
		if flow == 0 and not across and speed < tuning.run_speed * 0.5 and _rest_time >= 0.2 and tuning.preset != "first":
			if _first_steps >= 0.025:
				accel *= 0.2
			_first_steps += dt
		else:
			_rest_time = 0.0
		var wish_dir := wish_t.normalized()
		var target := top * wish_t.length()
		var forward := along.dot(wish_dir)
		if forward > target:
			# Faster than top speed the way we are steering: bleed, do not brake.
			var lateral := (along - wish_dir * forward).move_toward(Vector3.ZERO, accel * dt)
			along = wish_dir * maxf(target, forward - tuning.overspeed_bleed() * dt) + lateral
		else:
			along = along.move_toward(wish_dir * target, accel * dt)

	_was_neutral = not sliding and wish_t == Vector3.ZERO

	# The slide bonus re-arms after a stable landing: back on a surface from
	# the air, standing or running on it for a moment.
	_stable_time = 0.0 if sliding else _stable_time + dt
	if _airborne_since_bonus and _stable_time >= STABLE_LANDING_TIME:
		_slide_bonus_armed = true

	# Stay on the surface: a tick of falling gravity into it, plus closing the
	# gap under the feet (the last of a landing, down a ramp, over a seam).
	var press := tuning.gravity_down * dt + close_speed
	return ground_velocity + along - ground_normal * press

func _land(v: Vector3, floor_v: Vector3, floor_n: Vector3, floor_body: Object) -> void:
	fall_speed = maxf(-(v - floor_v).dot(floor_n), -(_commanded - floor_v).dot(floor_n))
	_double_used = false
	_kicked_faces.clear()
	_ledged.clear()
	_held_faces.clear()
	_climb_time = 0.0
	_pass_latch = false
	sliding = false
	_stable_time = 0.0
	_rest_time = 0.0
	_first_steps = 0.0
	_was_neutral = false
	_strafe_time = 0.0
	_straighten_time = 0.0
	# A touchdown with no key held brakes hard enough to stop within
	# TOUCHDOWN_STOP_DISTANCE; holding a direction or slide keeps the run.
	var rel := v - floor_v
	var along := rel - floor_n * rel.dot(floor_n)
	_cross_landing = tuning.preset != "first" and floor_body is Vehicle and absf(along.dot((floor_body as Vehicle).global_basis.x)) > tuning.run_speed * 0.3
	_touchdown_decel = along.length_squared() / (2.0 * TOUCHDOWN_STOP_DISTANCE)
	landed.emit(fall_speed, floor_body)
	var left: Object = _left_body if is_instance_valid(_left_body) else null   # (freed if it left the map under the jump)
	if floor_body is Vehicle and left is Vehicle and floor_body != left:
		stats.hops += 1
		_flow_event()
		hopped.emit(left, floor_body)

func _leave_ground() -> void:
	air_frame = Vector3(ground_velocity.x, 0.0, ground_velocity.z)
	_left_body = ground
	_airborne_since_bonus = true

## The one slide bonus: up to SLIDE_BONUS, never past top speed + the ceiling.
func _take_slide_bonus(speed: float, top: float) -> float:
	if not _slide_bonus_armed:
		return 0.0
	_slide_bonus_armed = false
	_airborne_since_bonus = false
	return clampf(top + tuning.slide_bonus_ceiling() - speed, 0.0, tuning.slide_bonus())

func _take_off(v: Vector3, how: String, dt: float) -> Vector3:
	var rel := v - ground_velocity
	var h := Vector3(rel.x, 0.0, rel.z)
	if how == "slide":
		var speed := h.length()
		var boost := _take_slide_bonus(speed, top_speed())
		if speed > 0.01:
			h += h / speed * boost
		_flow_event()
	# The climb of a slope you are running up is yours to keep.
	var climb := maxf(rel.y + tuning.gravity_down * dt, 0.0) if on_ground else 0.0
	_jump_buffer = 0.0
	_coyote = 0.0
	_jump_lock = JUMP_LOCK
	_leave_ground()
	on_ground = false
	ground = null
	sliding = false
	_air_ticks = 1
	last_takeoff = how
	var jump_speed := tuning.jump_speed
	if how == "stomp":
		powers.diving = false
		jump_speed = powers.dive_bounce
		stomped.emit(_left_body if is_instance_valid(_left_body) else null, fall_speed)
	else:
		stats.jumps += 1
		jumped.emit(how)
	# Half a tick of gravity now, a whole one every tick after: the arc then
	# matches the table's numbers exactly at 120 Hz.
	var up := jump_speed + climb - tuning.gravity_up * dt * 0.5
	return Vector3(ground_velocity.x + h.x, ground_velocity.y + up, ground_velocity.z + h.z)

# --- Air ------------------------------------------------------------------

func _air_motion(state: PhysicsDirectBodyState3D, v: Vector3, wish: Vector3, push: Vector3, top: float, dt: float) -> Vector3:
	air_time += dt
	_coyote = maxf(_coyote - dt, 0.0)
	if powers.pulling:
		# On the line: no steering and no gravity; a jump press lets go, and
		# that is all that press does.
		if _jump_buffer > 0.0:
			_jump_buffer = 0.0
			powers.end_pull(self, "let go")
		_air_ticks += 1
		return v
	var launched := false
	if _jump_buffer > 0.0:
		if _coyote > 0.0:
			# Just walked off an edge: a normal jump from the surface we left.
			_jump_buffer = 0.0
			_coyote = 0.0
			v.y = tuning.jump_speed
			last_takeoff = "coyote"
			stats.jumps += 1
			jumped.emit("coyote")
			launched = true
		elif _can_wall_kick():
			v = _wall_kick(state, v, wish)
			launched = true
		elif not _double_used and not (_jump_buffer > dt and _landing_soon(state, v)):
			# (A press just before a landing waits for it: the landing jump
			# is preferred, and the double jump stays in hand.)
			_double_used = true
			_jump_buffer = 0.0
			# With a direction held, the run part of the horizontal speed (up
			# to top speed, at least 6 m/s) turns that way; anything above
			# top speed keeps going where it was going.
			var h := Vector3(v.x - air_frame.x, 0.0, v.z - air_frame.z)
			if wish != Vector3.ZERO:
				var size := h.length()
				var excess := h * (maxf(size - top, 0.0) / size) if size > 0.001 else Vector3.ZERO
				h = wish.normalized() * maxf(minf(size, top), tuning.double_jump_min_speed()) + excess
			v = Vector3(air_frame.x + h.x, tuning.double_jump_speed(), air_frame.z + h.z)
			last_takeoff = "double"
			stats.double_jumps += 1
			jumped.emit("double")
			launched = true

	# Steering: toward the input; it cannot lift speed past top speed (relative
	# to the surface we left) and it takes no speed away unless steered against.
	# A held strafe turns the jump. Small taps still trim the trajectory.
	var side := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var strafe := push.dot(side)
	# Releasing A/D while continuing to press forward should straighten the
	# jump as promptly as it turned. Letting go of all keys still coasts.
	if absf(strafe) < 0.1 and push.dot(Vector3.FORWARD.rotated(Vector3.UP, yaw)) > 0.9:
		_straighten_time = 0.12 if absf(_strafe_time) >= 0.1 else maxf(0.0, _straighten_time - dt)
	else:
		_straighten_time = 0.0
	if strafe * _strafe_time < 0.0:
		_strafe_time = 0.0
	_strafe_time = _strafe_time + signf(strafe) * dt if absf(strafe) > 0.5 else 0.0
	if push.length_squared() > 0.0001:
		var h := Vector3(v.x - air_frame.x, 0.0, v.z - air_frame.z)
		var before := h.length()
		var accel := tuning.air_control_against() if h.dot(push) < 0.0 else tuning.air_control
		var at_speed := absf(before - top) < 0.001 and h.dot(push) >= 0.0
		if at_speed and (absf(_strafe_time) >= 0.033 or _straighten_time > 0.0) and not launched and thrown_time <= 0.0 and tuning.preset != "first":
			# At speed the forward part of W+D used to eat most of the turn
			# when the sum was capped. Spend steering on heading instead.
			var turn := h.signed_angle_to(push, Vector3.UP)
			var step := 2.0 * accel * push.length() * dt / before
			h = h.rotated(Vector3.UP, clampf(turn, -step, step))
		else:
			h += push * accel * (THROWN_STEER if thrown_time > 0.0 else 1.0) * dt
		var cap := maxf(before, top)
		if h.length() > cap:
			h = h.normalized() * cap
		v.x = air_frame.x + h.x
		v.z = air_frame.z + h.z

	var gravity := (tuning.gravity_up if v.y > 0.0 else tuning.gravity_down) * air_gravity
	var first := launched or _air_ticks == 0
	if powers.lift_time > 0.0 and not launched:
		v.y = powers.lifted(v.y, tuning.gravity_up, dt)       # thrust instead of gravity (Jet Burst)
	else:
		v.y = maxf(v.y - gravity * dt * (0.5 if first else 1.0), -MAX_FALL_SPEED)
	_air_ticks += 1
	return v

## The vent supplies only upward speed. Keep the air frame of the roof,
## horizontal momentum, steering and any unspent double jump.
func updraft(speed: float) -> void:
	_updraft = speed

## Leave whatever is underfoot on this tick, as a take-off does (a power that
## lifts the body off a surface asks for it).
func lift_off() -> void:
	_jump_lock = JUMP_LOCK
	_coyote = 0.0

## True when the feet will reach a surface to stand on before the buffered
## jump press runs out, judged along the current path in the frame of the
## surface last left.
func _landing_soon(state: PhysicsDirectBodyState3D, v: Vector3) -> bool:
	if v.y >= 0.0:
		return false
	var t := _jump_buffer
	var feet := state.transform.origin
	var move := Vector3(v.x - air_frame.x, v.y, v.z - air_frame.z) * t + Vector3.DOWN * (0.5 * tuning.gravity_down * t * t)
	_ray.from = feet + Vector3.UP * 0.05
	_ray.to = feet + move
	var hit := state.get_space_state().intersect_ray(_ray)
	if hit.is_empty() or (hit.normal as Vector3).y < WALKABLE_NORMAL_Y:
		return false
	return ((hit.collider as CollisionObject3D).collision_layer & Layers.NO_FOOTING) == 0

## The outward normal of the face last touched beside the runner (the one a
## wall kick pushes off); zero before any. Read only: the hands pick a side.
func wall_normal() -> Vector3:
	return _wall_normal

func _can_wall_kick() -> bool:
	if _wall_time > WALL_GRACE or _wall_body == null or not is_instance_valid(_wall_body):
		return false
	# Sides and backs only: the front of a vehicle is not a kick surface.
	if _is_front(_wall_body, _wall_normal):
		return false
	return not _kicked_faces.has(_face_key())

## True when `normal` (world, pointing out of the body) is a vehicle's front.
static func _is_front(body: Object, normal: Vector3) -> bool:
	return body is Vehicle and ((body as Vehicle).global_transform.basis.inverse() * normal).z < -0.7

## True when the face beside the runner is the front of a vehicle that is
## driving at him: that face throws, and a face that throws does not also lift
## (no ledge assist), as it is not kicked off. The front is the nose of the
## hull (FRONT_DEPTH of it): a step further back that happens to look forward
## (a van's box over its cab, a bus's battery box) is a step like any other.
## The vehicle he rides, or last stood on, is left out too.
func _throwing_front(body: Object, normal: Vector3, body_v: Vector3, point: Vector3) -> bool:
	if body == null or body == ground or body == _left_body:
		return false
	if not _is_front(body, normal) or body_v.dot(normal) < THROW_MIN_SPEED:
		return false
	var v := body as Vehicle
	return (v.global_transform.affine_inverse() * point).z <= v.hull.aabb.position.z + FRONT_DEPTH

## One key per face of a body for "once per face per air time". A vehicle has
## four (its sides, back and front, by the larger part of the normal in its
## own frame), so the round foot against a corner does not find a new "face"
## at every angle; anything else has eight directions.
func _face_key() -> String:
	var n := _wall_normal
	if _wall_body is Node3D:
		n = (_wall_body as Node3D).global_transform.basis.inverse() * n
	if _wall_body is Vehicle:
		n = Vector3(signf(n.x), 0.0, 0.0) if absf(n.x) >= absf(n.z) else Vector3(0.0, 0.0, signf(n.z))
	return "%d:%d:%d" % [_wall_body.get_instance_id(), roundi(n.x * 2.0), roundi(n.z * 2.0)]

## The jump off a face. With no direction held, or one held away from the
## face, it is the wall kick: up, and away from the face. Otherwise it is a
## climb: straight up the face with no push away.
##   - A wall: a climb takes the direction held into the face (CLIMB_HOLD),
##     and goes up at the kick's speed; the ledge assist takes the top when
##     that gets within its reach.
##   - A truck's side or back: any direction that does not point away from
##     it (AWAY_HOLD) climbs, forward along the truck included, and the climb
##     is up and over: as high as the top of that face needs (never less than
##     the kick's speed), and onto the top once the feet are over its edge.
func _wall_kick(state: PhysicsDirectBodyState3D, v: Vector3, wish: Vector3) -> Vector3:
	_kicked_faces[_face_key()] = true
	_jump_buffer = 0.0
	var face_v := _wall_velocity
	var rel := v - face_v
	var h := Vector3(rel.x, 0.0, rel.z)
	var along := h - _wall_normal * h.dot(_wall_normal)
	var truck := _wall_body is Vehicle
	var climb := wish.dot(_wall_normal) <= -CLIMB_HOLD
	var up := tuning.wall_kick_up()
	if truck:
		# Space alone on a rear door means up and forward. Pull away
		# deliberately to kick back. Neutral side kicks remain available.
		_door_vault = ((_wall_body as Vehicle).global_basis.inverse() * _wall_normal).z > 0.7
		climb = _door_vault if wish == Vector3.ZERO else wish.normalized().dot(_wall_normal) < AWAY_HOLD
		if climb:
			var feet := state.transform.origin
			var way := -_wall_normal
			var top: Variant = _top_above(state, feet, way)
			var frame := (_wall_body as Vehicle).global_transform
			_climb_top = null
			if top != null:
				up = sqrt(2.0 * tuning.gravity_up * maxf((top as Vector3).y - feet.y + CLIMB_CLEAR, 0.0))
				way = Vector3((top as Vector3).x - feet.x, 0.0, (top as Vector3).z - feet.z).normalized()
				_climb_top = frame.affine_inverse() * (top as Vector3)
			_climb_time = CLIMB_TIME
			_climb_body = _wall_body
			_climb_way = frame.basis.inverse() * way
			along = Vector3.ZERO
	air_frame = Vector3(face_v.x, 0.0, face_v.z)
	_left_body = _wall_body
	last_takeoff = "climb" if climb else "wall"
	stats.wall_kicks += 1
	_flow_event()
	jumped.emit("wall")
	return face_v + along + _wall_normal * (0.0 if climb else tuning.wall_kick_away()) + Vector3.UP * up

# --- The hold: a truck's side or back, caught in the air ---------------------
#
# A truck's side or back is something to use, not something to slide past
# (docs: "The hold"). Falling against one, the runner catches it: the fall
# and the drift along the face are braked, he rides with the truck and slides
# down it slowly, and for as long as the grip lasts (HOLD_TIME) a jump press
# is a jump off it: the kick away with the direction held away from the
# face, the climb up and over it otherwise (_wall_kick). Each face holds once
# in an air time, and a face already kicked off does not hold: one truck is
# not a ladder. Another truck's face is another face. The front of a truck
# does not hold: it throws.

## True when the face beside the runner (the wall of this tick) is one to
## catch now: a truck's side or back, not yet held or kicked off in this air
## time, with the runner coming down it, free of a throw, a dive, a line or a
## thrust, and not holding the slide key (which lets go, and passes). Not a
## face that is itself coming at him (a truck sliding side-on: that is a hit),
## and not with something to stand on just below (stepping down from a cab to
## a deck beside the headboard is a drop, not a fall to be saved from).
func _can_hold(state: PhysicsDirectBodyState3D, feet: Vector3, v: Vector3) -> bool:
	if not (_wall_body is Vehicle) or not is_instance_valid(_wall_body) or _is_front(_wall_body, _wall_normal):
		return false
	if _wall_velocity.dot(_square(_wall_body as Vehicle, _wall_normal)) >= THROW_MIN_SPEED:
		return false
	if thrown_time > 0.0 or _jump_lock > 0.0 or powers.diving or powers.pulling or powers.lift_time > 0.0:
		return false
	if v.y - _wall_velocity.y > 0.0:
		return false
	if let_go_wanted():
		return false
	var key := _face_key()
	if _held_faces.has(key) or _kicked_faces.has(key):
		return false
	_ray.from = feet + Vector3.UP * RADIUS
	_ray.to = feet - Vector3.UP * HOLD_CLEAR
	var under := state.get_space_state().intersect_ray(_ray)
	return under.is_empty() or (under.normal as Vector3).y < WALKABLE_NORMAL_Y or ((under.collider as CollisionObject3D).collision_layer & Layers.NO_FOOTING) != 0

## Squarely the side, the back or the front of a truck that a normal belongs
## to (world, as the normal is), whatever corner of it the round body met.
static func _square(truck: Vehicle, normal: Vector3) -> Vector3:
	var n := truck.global_transform.basis.inverse() * normal
	n = Vector3(signf(n.x), 0.0, 0.0) if absf(n.x) >= absf(n.z) else Vector3(0.0, 0.0, signf(n.z))
	return (truck.global_transform.basis * n).normalized()

func _start_hold() -> void:
	face_hold = true
	_hold_time = HOLD_TIME
	_hold_body = _wall_body
	_hold_key = _face_key()
	_hold_normal = (_wall_body as Vehicle).global_transform.basis.inverse() * _square(_wall_body as Vehicle, _wall_normal)
	_held_faces[_hold_key] = true
	_climb_time = 0.0
	sliding = false
	if on_ground:
		_leave_ground()
	on_ground = false
	ground = null
	_carry_id = 0
	face_caught.emit(_hold_body)

func _end_hold(why: String) -> void:
	if not face_hold:
		return
	face_hold = false
	_hold_time = 0.0
	_hold_body = null
	if why == "lost":
		# The face ended under the hands (drifting past the back of a cab,
		# say) with the truck still there: what comes next on that side, lower
		# down, is the same slide and may be caught.
		_held_faces.erase(_hold_key)
	face_released.emit(why)

## Why the hold is over on this tick, or "".
func _hold_over(grounded: bool) -> String:
	if _hold_body == null or not is_instance_valid(_hold_body):
		return "lost"
	if grounded:
		return "landed"
	if _ledge_time > 0.0 or _ledge_carry > 0.0:
		return "ledge"
	if thrown_time > 0.0:
		return "thrown"
	if _wall_time > HOLD_LOST or _wall_body != _hold_body:
		return "lost"
	if let_go_wanted():
		return "let go"
	if _hold_time <= 0.0:
		return "grip"
	return ""

func _hold_motion(state: PhysicsDirectBodyState3D, v: Vector3, wish: Vector3, dt: float) -> Vector3:
	air_time += dt
	_coyote = 0.0
	_air_ticks += 1
	on_ground = false
	ground = null
	var body_v := velocity_of(_hold_body, global_position)
	air_frame = Vector3(body_v.x, 0.0, body_v.z)
	var n := ((_hold_body as Node3D).global_transform.basis * _hold_normal).normalized()
	if _jump_buffer > 0.0:
		# Always a jump from the hold: the face's one kick is the hold's, and
		# it goes squarely off the face that is held.
		_wall_normal = n
		_wall_velocity = body_v
		_end_hold("jump")
		return _wall_kick(state, v, wish)
	_hold_time -= dt
	var rel := v - body_v
	var along := Vector3(rel.x, 0.0, rel.z)
	along = (along - n * along.dot(n)).move_toward(Vector3.ZERO, HOLD_BRAKE * dt)
	var down := rel.y - tuning.gravity_up * dt if rel.y > 0.0 else move_toward(rel.y, -HOLD_SLIDE_SPEED, HOLD_BRAKE * dt)
	if _hold_normal.z > 0.7:
		# Catch the fall immediately. Braking a fast drop over several
		# ticks could spend the entire door height before the slow slide.
		down = maxf(down, -DOOR_SLIDE_SPEED)
	return body_v + along - n * HOLD_PRESS + Vector3.UP * down

## The top a climb off a face goes for: the nearest place to stand behind
## it, looking from just behind the face to a stride in (a round tank's top
## begins well inside its side), straight in first and then to either side
## along the face (beside a windscreen, or a headboard, the roof begins a step
## along). Null: none within CLIMB_REACH above the feet.
func _top_above(state: PhysicsDirectBodyState3D, feet: Vector3, toward: Vector3) -> Variant:
	var space := state.get_space_state()
	var beside := Vector3(-toward.z, 0.0, toward.x)
	for step: float in [0.0, 0.45, -0.45, 0.9, -0.9]:
		for reach: float in [RADIUS + 0.12, RADIUS + 0.27, RADIUS + 0.5, RADIUS + 0.8]:
			var over := feet + toward * reach + beside * step
			_ledge_ray.from = over + Vector3.UP * CLIMB_REACH
			_ledge_ray.to = over + Vector3.UP * 0.03
			var hit := space.intersect_ray(_ledge_ray)
			if hit.is_empty() or (hit.normal as Vector3).y < WALKABLE_NORMAL_Y:
				continue
			if ((hit.collider as CollisionObject3D).collision_layer & Layers.NO_FOOTING) or not _room_on(state, hit.position, hit.normal):
				continue
			return hit.position
	return null

## A climb, after its take-off. It goes for the top that was found: up the
## face as a jump of just that height goes (the speed the height still to go
## asks for, so a lip of the hull that knocks the head on the way takes
## nothing from it), with the truck; then, the feet over the level of the top,
## level and onto it until something to stand on is under their middle. With
## no top found it is a jump up the face at the kick's speed, pressed to it.
func _climb_motion(state: PhysicsDirectBodyState3D, v: Vector3, feet: Vector3, dt: float) -> Vector3:
	_climb_time -= dt
	if _climb_body == null or not is_instance_valid(_climb_body) or thrown_time > 0.0:
		_climb_time = 0.0
		return v
	var frame := (_climb_body as Node3D).global_transform
	var body_v := velocity_of(_climb_body, global_position)
	var rel := v - body_v
	var way := (frame.basis * _climb_way).normalized()
	if _climb_top == null:
		if rel.y < -2.0 or not _probe_down(state, feet).is_empty():
			_climb_time = 0.0
			return v
		return v + way * (CLIMB_IN - rel.dot(way)) - Vector3(-way.z, 0.0, way.x) * rel.dot(Vector3(-way.z, 0.0, way.x))
	var top_y := (frame * (_climb_top as Vector3)).y
	if feet.y < top_y + 0.02:
		return body_v + Vector3.UP * sqrt(2.0 * tuning.gravity_up * (top_y + CLIMB_CLEAR - feet.y))
	if not _probe_down(state, feet).is_empty():
		_climb_time = 0.0
		return v
	# Only push forward once clear of the door. The body still sweeps
	# against the roof and can be steered as soon as the feet are over it.
	var speed := tuning.run_speed * 0.8 if _door_vault else CLIMB_IN
	return Vector3(body_v.x, maxf(v.y, body_v.y + (top_y + 0.03 - feet.y) / dt), body_v.z) + way * speed

# --- Ledge assist ---------------------------------------------------------

func _try_ledge(state: PhysicsDirectBodyState3D, feet: Vector3, wish: Vector3, face: Vector3) -> void:
	# Look for a walkable top just behind the face, at most LEDGE_HEIGHT above
	# the feet. (Two distances: the face may still be a tick's travel away.)
	# The look comes down from above the top, and it must begin in the open: a
	# ray that starts inside a solid went on through it and found the seam
	# where two shapes of one hull meet (a carrier's lower deck under the block
	# between its decks, a bus's floor under its saloon) as a "top", 1.2 m up
	# the flat side or back of a truck. The assist then lifted the runner
	# 0.14 m against the face, dropped him and took him again, for as long as
	# the key was held: he hung on the truck and rode along with it. The query
	# reports a start inside a solid (a hit with no normal), and that is no top.
	var toward := -face
	var hit := {}
	var rise := 0.0
	for reach: float in [RADIUS + 0.12, RADIUS + 0.27]:
		var over := feet + toward * reach
		_ledge_ray.from = over + Vector3.UP * (LEDGE_HEIGHT + 0.05)
		_ledge_ray.to = over + Vector3.UP * 0.03
		hit = state.get_space_state().intersect_ray(_ledge_ray)
		if hit.is_empty():
			continue
		rise = (hit.position as Vector3).y - feet.y
		if (hit.normal as Vector3).y >= WALKABLE_NORMAL_Y and rise >= 0.03 and rise <= LEDGE_HEIGHT and _room_on(state, hit.position, hit.normal):
			break
		hit = {}
	if hit.is_empty():
		return
	# Not onto the road, and not onto scenery: its top kills.
	if (hit.collider as CollisionObject3D).collision_layer & Layers.NO_FOOTING:
		return
	# Once per air time for each body: an assist that did not end on the top
	# is not tried again on the way down.
	var top_id := (hit.collider as Object).get_instance_id()
	if _ledged.has(top_id):
		return
	# Horizontal speed to keep: what we were doing before the face stopped us.
	var body_v := velocity_of(hit.collider, hit.position)
	var keep := Vector3(_commanded.x - body_v.x, 0.0, _commanded.z - body_v.z)
	# A ledge is taken by holding toward it; a kerb just by moving into it.
	var holding := wish.dot(toward) >= 0.5 and not sliding
	var kerb := rise <= KERB_HEIGHT and keep.dot(toward) >= 1.0
	if not holding and not kerb:
		return
	# ...and not while moving away from it (a kick off this face, steered back).
	if keep.dot(toward) < -LIP_SPEED:
		return
	if keep.dot(toward) < LEDGE_CARRY_SPEED:
		keep = toward * LEDGE_CARRY_SPEED + (keep - toward * keep.dot(toward))
	# The lift and the carry go the way the runner was going, and that way
	# must pass over the top. Met at a corner, a face points one way and the
	# runner moves another: the assist lifted him for a top behind the corner
	# (the roof of a cab, from beside its windscreen; a headboard, from beside
	# the cab) and carried him past it, with nothing under him at that height.
	# A runner holding toward the top is taken straight to it instead; one who
	# is only passing is not taken at all.
	var top_y := feet.y + rise
	if not _ledge_reaches(state, feet, keep, top_y):
		keep = toward * maxf(keep.dot(toward), LEDGE_CARRY_SPEED)
		if not holding or not _ledge_reaches(state, feet, keep, top_y):
			return
	_ledged[top_id] = true
	_ledge_body = hit.collider
	_ledge_time = LEDGE_TIME
	_ledge_rise = rise + LEDGE_CLEAR
	# Keep the ordinary lift over narrow obstacles such as a headboard.
	# A dash can cross the roof during that lift. Measure speed relative
	# to the receiving truck, independent of the camera kick's duration.
	_fast_ledge_top = null
	if _ledge_body is Vehicle and keep.length() > tuning.top_speed(FLOW_MAX):
		_fast_ledge_top = (_ledge_body as Vehicle).to_local(hit.position)
	_ledge_velocity = keep
	stats.ledge_assists += 1
	ledge_assisted.emit(rise)

## True when the body, as tall as it is now, fits standing on a top at
## `point`. A strip of a hull under an overhang (a tanker's frame under the
## round of its tank) is a top a ray finds and nobody can stand on.
func _room_on(state: PhysicsDirectBodyState3D, point: Vector3, normal: Vector3) -> bool:
	_room_shape.height = _shape.height - 0.04
	# Just clear of the top: on a slope the round foot stands higher over the point under its middle.
	var lift := (RADIUS - 0.02) / maxf(normal.y, WALKABLE_NORMAL_Y) - (RADIUS - 0.02) + 0.04
	_room_query.transform = Transform3D(Basis(), point + Vector3.UP * (lift + _room_shape.height * 0.5))
	return state.get_space_state().intersect_shape(_room_query, 1).is_empty()

## True when the lift and the carry of an assist, moving at `velocity` over
## the body it is for, pass over a top to stand on at about `top_y`.
func _ledge_reaches(state: PhysicsDirectBodyState3D, feet: Vector3, velocity: Vector3, top_y: float) -> bool:
	var speed := velocity.length()
	var far := speed * (LEDGE_TIME + minf(LEDGE_CARRY_TIME, (RADIUS + 0.3) / maxf(speed, LEDGE_CARRY_SPEED)))
	var along := velocity / maxf(speed, 0.001)
	var space := state.get_space_state()
	var d := RADIUS
	while d <= far + 0.001:
		var over := Vector3(feet.x, top_y, feet.z) + along * d
		_ledge_ray.from = over + Vector3.UP * 0.3
		_ledge_ray.to = over - Vector3.UP * 0.3
		var hit := space.intersect_ray(_ledge_ray)
		if not hit.is_empty() and (hit.normal as Vector3).y >= WALKABLE_NORMAL_Y and not ((hit.collider as CollisionObject3D).collision_layer & Layers.NO_FOOTING):
			return true
		d += 0.12
	return false

## The lift (LEDGE_TIME), then the carry: level at the top's height, moving
## onto it, until the middle of the feet is over it. Without the carry a lift
## that began against the face ended with the round foot on the corner and
## nothing under the feet: the assist was counted and the runner fell.
func _ledge_motion(feet: Vector3, dt: float) -> Vector3:
	var body_v := Vector3.ZERO
	var cleared := false
	if _ledge_body != null and is_instance_valid(_ledge_body):
		body_v = velocity_of(_ledge_body, feet)
		if _fast_ledge_top != null and _ledge_time > 0.0:
			# At dash speed the solver can push the feet over the lip before
			# the lift runs out. Continuing to lift floats across short roofs.
			var top := (_ledge_body as Vehicle).to_global(_fast_ledge_top)
			cleared = feet.y >= top.y + LEDGE_CLEAR
	on_ground = false
	ground = null
	air_frame = Vector3(body_v.x, 0.0, body_v.z)
	_air_ticks = 0
	if _ledge_time <= 0.0:
		return body_v + _ledge_velocity
	var rate := _ledge_rise / maxf(_ledge_time, dt)
	_ledge_rise = maxf(_ledge_rise - rate * dt, 0.0)
	_ledge_time -= dt
	if cleared or _ledge_time <= 0.0:
		_ledge_time = 0.0
		# Long enough to bring the feet over the edge, and no longer: a top
		# narrower than the foot (a headboard) is not floated over.
		_ledge_carry = minf(LEDGE_CARRY_TIME, (RADIUS + 0.3) / maxf(_ledge_velocity.length(), LEDGE_CARRY_SPEED))
		return body_v + _ledge_velocity
	return body_v + _ledge_velocity + Vector3.UP * rate

# --- Helpers --------------------------------------------------------------

## The slide key as the slide reads it: held (the default), or the toggle's
## latch (slide_toggle).
func slide_wanted() -> bool:
	if not controls_enabled:
		return false
	return _slide_latch if slide_toggle else Input.is_action_pressed("slide")

## The slide key as a truck's face reads it (let go, pass): held (the
## default), or one press in the air until the next landing (grab_toggle).
func let_go_wanted() -> bool:
	if not controls_enabled:
		return false
	return _pass_latch if grab_toggle else Input.is_action_pressed("slide")

## Once a tick: the presses that flip the toggles' latches.
func _read_slide_key() -> void:
	var down := controls_enabled and Input.is_action_pressed("slide")
	var pressed := down and not _slide_key_was
	_slide_key_was = down
	if not pressed:
		return
	if slide_toggle:
		_slide_latch = not _slide_latch
	if grab_toggle and not on_ground:
		_pass_latch = not _pass_latch

func _wish_direction() -> Vector3:
	if not controls_enabled:
		return Vector3.ZERO
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if mirrored:
		input.x = -input.x
	if input == Vector2.ZERO:
		return Vector3.ZERO
	return Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)

func _probe_down(state: PhysicsDirectBodyState3D, feet: Vector3) -> Dictionary:
	_ray.from = feet + Vector3.UP * RADIUS
	_ray.to = feet - Vector3.UP * SNAP_DISTANCE
	var hit := state.get_space_state().intersect_ray(_ray)
	if hit.is_empty() or (hit.normal as Vector3).y < WALKABLE_NORMAL_Y:
		return {}
	hit.gap = maxf(feet.y - (hit.position as Vector3).y, 0.0)
	return hit

## The velocity that keeps a point riding on `body` through the coming step:
## where the body's own motion takes that point, divided by the step. Two
## things the plain point velocity misses, each of which would let the feet
## creep a little every tick on a roof that turns, brakes or pulls away:
##  - the turn: the point moves along a chord, not along its tangent;
##  - the body's own acceleration in the coming step, which the solver applies
##    after this velocity is handed over. What the body gained in the last
##    step it most likely gains again (an engine, brakes, a curve); a collision
##    is not repeated, so the gain is limited to CARRY_GAIN_MAX.
func _carry_velocity(body: Object, at: Vector3, fallback: Vector3, dt: float) -> Vector3:
	var st: PhysicsDirectBodyState3D = null
	if body is PhysicsBody3D and not body is StaticBody3D:
		st = PhysicsServer3D.body_get_direct_state((body as PhysicsBody3D).get_rid())
	if st == null:
		_carry_id = 0
		return fallback
	var linear := st.linear_velocity
	var gain := Vector3.ZERO
	if body.get_instance_id() == _carry_id:
		gain = (linear - _carry_linear).limit_length(CARRY_GAIN_MAX)
	_carry_id = body.get_instance_id()
	_carry_linear = linear
	var w := st.angular_velocity
	var turn := w.length() * dt
	if turn < 0.000001:
		return fallback + gain
	var arm := at - (st.transform.origin + st.center_of_mass)
	return linear + (arm.rotated(w.normalized(), turn) - arm) / dt + gain

## The surface profile of a body: SURFACE_DEFAULT overlaid with its metadata
## "surface", when it has one.
static func surface_of(body: Object) -> Dictionary:
	if body == null or not is_instance_valid(body) or not body.has_meta("surface"):
		return SURFACE_DEFAULT
	var out := SURFACE_DEFAULT.duplicate()
	out.merge(body.get_meta("surface") as Dictionary, true)
	return out

## World velocity of `body`'s own motion at a point.
static func velocity_of(body: Object, at: Vector3) -> Vector3:
	if body is Vehicle:
		return (body as Vehicle).velocity_at(at)
	if body is PhysicsBody3D and not body is StaticBody3D:
		# Rigid and moved (animatable) bodies: what the physics engine holds.
		var st := PhysicsServer3D.body_get_direct_state((body as PhysicsBody3D).get_rid())
		if st != null:
			return st.get_velocity_at_local_position(at - st.transform.origin)
	return Vector3.ZERO

func _note_throw(by: Object, speed: float) -> void:
	if thrown_time <= 0.0:
		stats.throws += 1
		thrown.emit(by, speed)
	thrown_time = THROWN_TIME

func _check_crush(squeeze: Array) -> void:
	var crushed := false
	for i in squeeze.size():
		for j in range(i + 1, squeeze.size()):
			var a: Array = squeeze[i]
			var b: Array = squeeze[j]
			# Two different bodies, on opposite sides, closing on each other,
			# and no room left between them. (Two roofs under the feet are on
			# the same side: a seam never crushes.)
			if a[2] != b[2] and (a[0] as Vector3).dot(b[0]) < -0.7 and float(a[3]) + float(b[3]) > 0.1 and float(a[1]) + float(b[1]) > CRUSH_DEPTH:
				crushed = true
	_crush_ticks = _crush_ticks + 1 if crushed else 0
	if _crush_ticks >= CRUSH_TICKS:
		die("crushed", true)

func _update_crouch(state: PhysicsDirectBodyState3D) -> void:
	var want := sliding or (not on_ground and crouched and slide_wanted())
	if want == crouched:
		return
	if not want:
		# Stand up only where the full capsule fits.
		_stand_query.transform = Transform3D(Basis(), state.transform.origin + Vector3.UP * (HEIGHT * 0.5 + 0.02))
		if not state.get_space_state().intersect_shape(_stand_query, 1).is_empty():
			return
	crouched = want
	_shape.height = SLIDE_HEIGHT if crouched else HEIGHT
	_shape_node.position.y = _shape.height * 0.5

## A hop or trick: Flow goes up one level (the first of a chain makes it 1).
func _flow_event() -> void:
	flow = mini(flow + 1, FLOW_MAX)
	_flow_idle = 0.0

func _update_flow(dt: float) -> void:
	_flow_idle += dt
	if flow > 0 and _flow_idle >= FLOW_DROP_TIME:
		flow -= 1
		_flow_idle = 0.0

func _dead_motion(state: PhysicsDirectBodyState3D, v: Vector3, floor_found: bool, floor_v: Vector3, dt: float) -> void:
	# Let the body settle on a solid, but end its fall at the level's
	# lower limit. Otherwise it carries the camera through the world
	# while the player reads the death cue or waits to retry.
	on_ground = false
	sliding = false
	if state.transform.origin.y < kill_height:
		v = Vector3.ZERO
	else:
		v.y = maxf(v.y - tuning.gravity_down * dt, -MAX_FALL_SPEED)
	if floor_found:
		var rel := v - floor_v
		rel = rel.move_toward(Vector3(0.0, rel.y, 0.0), 12.0 * dt)
		v = floor_v + rel
	_commanded = v
	state.linear_velocity = v
	state.angular_velocity = Vector3.ZERO
