## First-person camera. Mouse look is applied in _input and the camera is
## placed in _process, so both happen on every drawn frame whatever the physics
## rate is; the position follows the player's interpolated transform.
##
## Effects, each with its own switch in GameSettings: the field of view that
## widens with Flow and with speed over the road and punches on a take-off and
## a landing (fov_kick), a small roll into a strafe, the landing dip and the
## take-off push (landing_dip), and the shake. `speed_effects` (0..2) scales
## the widening, the punch and the push. The shake only moves the eye a few
## centimetres and decays; it never turns the view. Head bob (head_bob, off
## by default): on a surface the eye dips at every footfall of the stride
## clock (src/stride.gd, the clock the footsteps and the hands keep) and sways
## a little to the side once a stride; it eases in as the feet start and out
## in the air or a slide, and moves the eye only. Nothing here ever turns the
## camera for the player.
class_name PlayerCamera
extends Camera3D

const BASE_FOV := 90.0                # the default; the setting (70 to 110) is what is used
const FLOW_FOV := 8.0                # extra degrees at full Flow
const SPEED_FOV := 9.0               # extra degrees at SPEED_FOV_FULL m/s over the road...
const SPEED_FOV_FROM := 18.0         # ...beginning at this speed (a ride on a slow truck is the resting view)
const SPEED_FOV_FULL := 55.0
const TAKEOFF_PUNCH := 2.0           # degrees the view opens for a moment at a take-off
const LANDING_PUNCH_MIN := 1.5       # ...and at a landing, by fall speed (the dip's range)
const LANDING_PUNCH_MAX := 5.0
const PUNCH_DECAY := 7.0             # 1/s
const PUSH_DEPTH := 0.045            # metres the eye drops as the legs push off
const PUSH_TIME := 0.14
const DASH_FOV := 6.0                # and more while a dash or a nitro burst is fresh (Player.boost_time)
const STRAFE_ROLL_DEG := 2.0
const DIP_MIN := 0.08                 # landing dip (m) at DIP_SPEED_MIN m/s of fall...
const DIP_MAX := 0.20                 # ...up to this at DIP_SPEED_MAX
const DIP_SPEED_MIN := 4.0
const DIP_SPEED_MAX := 25.0
const DIP_TIME := 0.22
const PITCH_LIMIT := deg_to_rad(89.0)
const MOUSE_RADIANS := 0.0022         # radians per mouse count at sensitivity 1
const STICK_RADIANS := 3.0            # radians per second at full stick deflection, sensitivity 1
const SHAKE_MAX_OFFSET := 0.07        # metres of eye movement at full shake
const SHAKE_DECAY := 1.8              # shake units lost per second
const STICK_DEADZONE := 0.15
const HEAD_BOB_DEPTH := 0.022         # metres the eye dips at each footfall (setting head_bob)
const HEAD_BOB_SIDE := 0.012          # metres it sways to the side, once a stride
const HEAD_BOB_EASE := 6.0            # 1/s: how fast the bob comes in and goes
const EYE_CLEARANCE := 0.15           # radius of the clear space around the eye under an obstacle
const NEAR_MAX := 0.05

var player: Player
## Read field by field every frame (mouse_sensitivity, stick_sensitivity,
## invert_y, fov, fov_kick, camera_roll, landing_dip, camera_shake, and
## speed_effects and head_bob where there are), so any object with those fields works.
## Defaults until Feel hands over the player's.
var settings: Object = GameSettings.new()
var look_enabled := true              # false while the pause overlay is open
var sensitivity: float:               # radians per mouse count (read only; set it in settings)
	get:
		return MOUSE_RADIANS * float(settings.mouse_sensitivity)
var yaw := 0.0
var pitch := 0.0
var dip := 0.0                        # current landing dip (m), for tests
var roll := 0.0                       # current roll (rad), for tests
var kick := 0.0                       # current field-of-view widening (degrees), for tests
var punch := 0.0                      # current take-off or landing punch (degrees), for tests
var push := 0.0                       # current take-off push (m the eye is lowered), for tests
var shake := 0.0                      # 0..1, decays
var shake_offset := Vector3.ZERO      # current shake displacement (m), for tests
var bob := Vector3.ZERO               # current head bob (m: x to the right of the view, y up), for tests
var _bob_weight := 0.0
var _eye := Player.EYE_HEIGHT
var _dip_size := 0.0
var _dip_age := INF
var _push_age := INF
var _shake_time := 0.0
var _probe := PhysicsShapeQueryParameters3D.new()

func _init() -> void:
	fov = GameSettings.DEFAULTS.fov
	near = NEAR_MAX
	far = 2000.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_mode = Node.PROCESS_MODE_ALWAYS
	doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	var ball := SphereShape3D.new()
	ball.radius = EYE_CLEARANCE
	_probe.shape = ball
	_probe.collision_mask = Layers.PLAYER_MASK

## Follow a (new) player, looking along `p_yaw`. Every effect starts from rest.
func attach(p_player: Player, p_yaw: float) -> void:
	player = p_player
	yaw = p_yaw
	pitch = 0.0
	_eye = player.eye_height()
	reset_effects()
	player.yaw = yaw
	player.landed.connect(_on_landed)
	player.jumped.connect(_on_jumped)
	_place(0.0)

func reset_effects() -> void:
	_dip_age = INF
	_dip_size = 0.0
	dip = 0.0
	roll = 0.0
	kick = 0.0
	punch = 0.0
	push = 0.0
	_push_age = INF
	shake = 0.0
	shake_offset = Vector3.ZERO
	bob = Vector3.ZERO
	_bob_weight = 0.0
	fov = base_fov()

func base_fov() -> float:
	return float(settings.fov)

## How strong the speed effects are (the settings' `speed_effects`, 1 where
## the settings object has none).
func strength() -> float:
	var v: Variant = settings.get("speed_effects")
	return clampf(float(v), 0.0, 2.0) if v != null else 1.0

## The widening the view is heading for: Flow, and speed over the road.
func kick_target() -> float:
	if not settings.fov_kick or player == null or not is_instance_valid(player):
		return 0.0
	var over_road := Vector2(player.linear_velocity.x, player.linear_velocity.z).length()
	var fast := clampf((over_road - SPEED_FOV_FROM) / (SPEED_FOV_FULL - SPEED_FOV_FROM), 0.0, 1.0)
	var boost := DASH_FOV if player.powers.boost_time > 0.0 else 0.0
	return (FLOW_FOV * float(player.flow) / float(Player.FLOW_MAX) + SPEED_FOV * fast + boost) * strength()

## Add shake (0..1). Ignored while the shake switch is off.
func add_shake(amount: float) -> void:
	if settings.camera_shake:
		shake = clampf(shake + amount, 0.0, 1.0)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and look_enabled:
		# Counts as the mouse reports them: `relative` is scaled with the
		# window's stretch, which would change the sensitivity with its size.
		var motion := (event as InputEventMouseMotion).screen_relative
		# In the browser the pointer is free until the player clicks the play
		# field; a bot's look (Bots.send) counts without the click.
		if OS.has_feature("web") and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Bots.sending:
			return
		var k := MOUSE_RADIANS * float(settings.mouse_sensitivity)
		yaw = wrapf(yaw - motion.x * k * (-1.0 if is_instance_valid(player) and player.mirrored else 1.0), -PI, PI)
		pitch = clampf(pitch - motion.y * k * (-1.0 if settings.invert_y else 1.0), -PITCH_LIMIT, PITCH_LIMIT)
		if player != null and is_instance_valid(player):
			player.yaw = yaw

## Where the eye is from the player's feet (height, dip, shake). The camera
## itself sits at the feet as drawn (interpolated between two physics ticks);
## a test that compares the eye with bodies at a tick adds this to the
## player's position at that tick.
var eye_offset := Vector3.UP * Player.EYE_HEIGHT

func _process(dt: float) -> void:
	var stick := look_stick()
	if look_enabled and stick.length() > STICK_DEADZONE:
		var k := STICK_RADIANS * float(settings.stick_sensitivity) * dt
		yaw = wrapf(yaw - stick.x * k * (-1.0 if is_instance_valid(player) and player.mirrored else 1.0), -PI, PI)
		pitch = clampf(pitch - stick.y * k * (-1.0 if settings.invert_y else 1.0), -PITCH_LIMIT, PITCH_LIMIT)
	_place(dt)

## The right stick of whichever controller is moved (Controls' look_*
## actions are for every device), raw: the dead zone is STICK_DEADZONE here.
static func look_stick() -> Vector2:
	if not InputMap.has_action("look_right"):
		return Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	return Vector2(Input.get_action_raw_strength("look_right") - Input.get_action_raw_strength("look_left"),
		Input.get_action_raw_strength("look_down") - Input.get_action_raw_strength("look_up"))

func _place(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	player.yaw = yaw
	player.pitch = pitch
	_eye = lerpf(_eye, player.eye_height(), clampf(dt * 14.0, 0.0, 1.0))
	var feet := player.get_global_transform_interpolated().origin
	# Landing dip.
	_dip_age += dt
	dip = _dip_size * sin(PI * _dip_age / DIP_TIME) if _dip_age < DIP_TIME and settings.landing_dip else 0.0
	# Take-off push: the eye drops a little as the legs push, and comes back.
	_push_age += dt
	push = PUSH_DEPTH * strength() * sin(PI * _push_age / PUSH_TIME) if _push_age < PUSH_TIME and settings.landing_dip else 0.0
	# Roll into a strafe.
	var strafe := Input.get_axis("move_left", "move_right") if player.controls_enabled and look_enabled else 0.0
	var roll_target := -deg_to_rad(STRAFE_ROLL_DEG) * strafe if settings.camera_roll else 0.0
	roll = lerpf(roll, roll_target, clampf(dt * 10.0, 0.0, 1.0)) if settings.camera_roll else 0.0
	# Field of view: the setting, plus the widening with Flow and speed (and a
	# fresh dash or nitro burst) and the punch of a take-off or a landing. The
	# setting applies at once; only the widening eases in and out.
	kick = lerpf(kick, kick_target(), clampf(dt * 6.0, 0.0, 1.0)) if settings.fov_kick else 0.0
	punch = punch * exp(-PUNCH_DECAY * dt) if settings.fov_kick and punch > 0.01 else 0.0
	fov = base_fov() + kick + punch
	# A wide view (especially at full Flow) puts the corners much farther
	# away than the middle of the near plane. Fit the whole rectangle in
	# the space we keep clear, without changing the chosen field of view.
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var half_height := tan(deg_to_rad(fov) * 0.5)
	near = minf(NEAR_MAX, EYE_CLEARANCE / Vector3(aspect * half_height, half_height, 1.0).length())
	# Shake: a few centimetres of eye movement, never a rotation.
	_shake_time += dt
	if settings.camera_shake and shake > 0.0:
		var a := shake * shake * SHAKE_MAX_OFFSET
		var t := _shake_time
		shake_offset = Vector3(sin(t * 47.0) + 0.5 * sin(t * 83.0 + 1.3), sin(t * 59.0 + 0.7) + 0.5 * sin(t * 97.0 + 2.1), 0.0) * a / 1.5
		if player.crouched:
			shake_offset.y = -absf(shake_offset.y)        # low under something: the shake never lifts the eye
		shake = maxf(shake - SHAKE_DECAY * dt, 0.0)
	else:
		shake = 0.0
		shake_offset = Vector3.ZERO
	_head_bob(dt)
	var basis := Basis.from_euler(Vector3(pitch, yaw, roll), EULER_ORDER_YXZ)
	eye_offset = Vector3.UP * (_eye - dip - push + bob.y) + basis * shake_offset + Basis(Vector3.UP, yaw) * Vector3(bob.x, 0.0, 0.0)
	# The capsule changes height in one tick. The eye eases down AND up,
	# and its interpolated feet can still be under the beam on the tick
	# the body stands up. Probe the final offset including the shake.
	if player.crouched or _eye < Player.EYE_HEIGHT - 0.01:
		var base := Vector3.UP * (Player.SLIDE_HEIGHT - Player.RADIUS)
		if eye_offset.y > base.y:
			_probe.transform = Transform3D(Basis(), feet + base)
			_probe.motion = eye_offset - base
			_probe.exclude = [player.get_rid()]
			var safe: float = get_world_3d().direct_space_state.cast_motion(_probe)[0]
			if safe < 1.0:
				eye_offset = base + _probe.motion * safe
				_eye = minf(_eye, eye_offset.y + dip + push - bob.y)
	global_transform = Transform3D(basis, feet + eye_offset)

## Whether head bob is on (false for a settings object without the field).
func head_bob_on() -> bool:
	return "head_bob" in settings and bool(settings.get("head_bob"))

## The head bob on the stride clock: a dip at every footfall (phase a whole
## number), a sway to one side and then the other over a stride (two steps),
## eased in while the feet run and out when they stop. Off at once with its switch.
func _head_bob(dt: float) -> void:
	if not head_bob_on() or not player.alive:
		_bob_weight = 0.0
		bob = Vector3.ZERO
		return
	var stride: Stride = player.stride
	_bob_weight = move_toward(_bob_weight, 1.0 if stride.striding else 0.0, dt * HEAD_BOB_EASE)
	if _bob_weight <= 0.0:
		bob = Vector3.ZERO
		return
	# Between two ticks the clock goes on at its rate (frames are drawn between ticks).
	var phase := stride.phase + stride.rate * Engine.get_physics_interpolation_fraction() / float(Engine.physics_ticks_per_second)
	bob = Vector3(HEAD_BOB_SIDE * sin(PI * phase), -HEAD_BOB_DEPTH * (0.5 + 0.5 * cos(TAU * phase)), 0.0) * _bob_weight

func _on_landed(fall_speed: float, _surface: Object) -> void:
	fall_speed /= player.tuning.fall_scale()       # in the first build's terms (see Tuning.fall_scale)
	if fall_speed < DIP_SPEED_MIN:
		return
	var hard := clampf((fall_speed - DIP_SPEED_MIN) / (DIP_SPEED_MAX - DIP_SPEED_MIN), 0.0, 1.0)
	_dip_size = lerpf(DIP_MIN, DIP_MAX, hard)
	_dip_age = 0.0
	if settings.fov_kick:
		punch = maxf(punch, lerpf(LANDING_PUNCH_MIN, LANDING_PUNCH_MAX, hard) * strength())

func _on_jumped(_how: String) -> void:
	_push_age = 0.0
	if settings.fov_kick:
		punch = maxf(punch, TAKEOFF_PUNCH * strength())
