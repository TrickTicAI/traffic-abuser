## The runner's first-person hands: res://assets/models/hands.glb under the
## PlayerCamera (mounted as art/review/w1/hands.md says). It only listens: the
## player's state, stride clock and signals, the ability system's `used`,
## `pickup_taken` and coin sounds, and the game's `finished`. It changes
## nothing in the game.
##
## A stride blends idle/ride, jog and the five Flow runs on the footstep
## clock. Flight blends air punches, long reaches and a landing brace. Slide,
## case and death have their own states. See _state_parts and takes.gd.
## Events layer over these states. Landings add their displacement to the
## stride, and right-hand actions leave the left arm running. A new gesture
## fades out the last. The face catch pins its last pose until release, the
## ledge preview pins its first pose until the lift.
##
## On top of the clips, unless the "Hand sway" setting is off, a small layer:
## lag against mouse look, a lean against acceleration, a sway against the
## motion of the roof stood on, and the wind in each hand separately. There is
## no bob. Last of all, every frame, the screen guard moves an arm out and
## down just enough that no part of it is inside the HUD's crosshair box
## (HudLayout.CENTRE_*): the next roof and the landing marker are never
## covered. The guard also protects both wings of the jump cue.
##
## Rendering: the gloves use their own shader (hands.gdshader) with the
## imported colours. Their depth is drawn at half the true distance (same
## pixels, nearer depth), so they never sink into a truck or a wall in either
## renderer, and a little of the albedo and a faint rim stay lit at night.
## They cast no shadow.
class_name Hands
extends Node3D

const Takes := preload("res://src/hands/takes.gd")
const MODEL := "res://assets/models/hands.glb"
const RECORD := "res://assets/models/hands.json"
const CASE_MODEL := "res://assets/models/kill_switch.glb"
const SHADER := preload("res://src/hands/hands.gdshader")
## hands.position.y = -MOUNT_DROP * (tan(fov / 2) - 1): the guide's mount.
const MOUNT_DROP := 0.20

# --- States ------------------------------------------------------------------------
const LOCO := "loco"
const AIR := "air"
const SLIDE := "slide"
const CASE := "case"
const DEAD := "dead"
const STATES := [LOCO, AIR, SLIDE, CASE, DEAD]
## Seconds for a state to come fully in (the one it replaces goes out as fast).
const STATE_BLEND := {LOCO: 0.12, AIR: 0.14, SLIDE: 0.10, CASE: 0.20, DEAD: 0.10}
const STRIDES := ["jog", "run", "surge1", "surge2", "surge3", "sprint"]
const RUNS := ["run", "surge1", "surge2", "surge3", "sprint"]
const AIR_CLIPS := ["air", "reach", "fall"]
const AIR_AFTER := 0.06              # seconds off a surface, without a take-off, before the state is air
const JOG_SHARE := 0.4               # the jog is whole at this share of the tuning's run speed...
const RUN_SHARE := 0.95              # ...the run at this...
const GAIT_TIME := 0.10              # seconds the gait takes to follow the speed
const PHASE_CATCH := 0.6             # the arms catch up with a stride clock that jumped at most this much faster or slower
const BRACE_LOOK := 0.30             # seconds ahead along the leap that a landing is looked for: the fall begins to show...
const BRACE_FULL := 0.12             # ...and is whole this long before the touchdown
const PLUNGE_FROM := 16.0            # m/s downward with nothing in reach: a long drop shows the fall from here...
const PLUNGE_FULL := 26.0            # ...and wholly from here (a jump on the flat lands at about 11)
const REACH_FROM := 0.30             # seconds in the air: the reach begins to show...
const REACH_FULL := 0.65             # ...and is whole, at REACH_SPEED of the run speed or more
const REACH_SPEED := [0.5, 0.9]
const AIR_MIX_TIME := 0.07           # seconds the air mix takes to follow
const LEDGE_LOOK := 0.16             # seconds ahead along the run that a ledge to catch is looked for: the hands go to the catch...
const LEDGE_LOST := 0.10             # ...and give it up this long after no ledge is ahead any more
const LEDGE_MIN_SPEED := 3.0         # m/s over the surface: slower, nothing is reached for
const LEDGE_REACH_IN := 0.06         # the reach takes at least this long to come in

# --- Gestures ------------------------------------------------------------------------
const GESTURE_IN := 0.07             # into a one-shot, unless FADE_IN says otherwise
const FADE_IN := {"jump": 0.06, "double_jump": 0.06, "slide_in": 0.06, "wall_kick_r": 0.05, "wall_kick_l": 0.05, "wall_kick_f": 0.05,
	"ledge_assist": 0.05, "thrown": 0.05, "catch": 0.06, "pickup": 0.06}
const GESTURE_TAIL := 0.12           # a one-shot hands back over its last 0.12 s
const TAKEOVER_OUT := 0.07           # a one-shot another replaces goes out this fast at the slowest
const LAND_BLEND := 0.10             # a landing ends the air's one-shots this fast
const WALL_SIDE := 0.4               # the face is on a side when its normal is at least this much across the view
const LAND_MIN_SPEED := 2.0          # m/s, start scaling the load
const SOFT_BELOW := 6.0
const HARD_FROM := 15.0
const LAND_FULL_SPEED := 18.0        # the absorb at full size from here
const LAND_MIN_WEIGHT := 0.45
const COIN_STREAK := 3
const COIN_STREAK_WINDOW := 1.0      # seconds
const JUMP_CLIPS := {"jump": "jump", "coyote": "coyote", "slide": "slide_jump", "double": "double_jump"}
const ADDITIVE_CLIPS := ["land_soft", "land", "land_hard"]
const OVERLAY_CLIPS := ["pickup", "coin", "streak", "near_miss", "checkpoint",
	"slow_motion", "pulse_launcher", "truck_call", "shield", "coin_magnet", "freeze"]
const AIR_GESTURES := ["jump", "coyote", "slide_jump", "double_jump", "wall_kick_r", "wall_kick_l", "wall_kick_f",
	"air_dash", "jet_burst", "spring_heels", "grapple", "stomp", "nitro", "bounce"]

# --- The small layer ("Hand sway") ------------------------------------------------------
const LAG_GAIN := 0.45               # share of a look turn the hands trail behind
const LAG_MAX := 0.06                # radians
const LAG_RETURN := 14.0             # 1/s, critically damped
const ACCEL_PUSH := 0.0025           # metres back per m/s² of acceleration along the run...
const ACCEL_PUSH_MAX := 0.02         # ...up to this
const SUPPORT_GAIN := 0.004          # metres against each m/s² the surface stood on accelerates...
const SUPPORT_MAX := 0.02            # ...up to this
const SUPPORT_RATE := 6.0            # 1/s: how fast that sway follows
const WIND_MAX := 0.004              # metres each hand drifts in the wind at WIND_SPEED over the road
const WIND_SPEED := 30.0
const DEATH_DROP := 0.45             # metres the hands sink after a death
const DEATH_DROP_TIME := 0.9

# --- The middle of the view stays clear ---------------------------------------------
## The authored poses clear the crosshair box except for the story case.
## Guard a wider column extending to the hands line, so a hand always moves
## out or down continuously even when an overlay crosses a warning.
const GUARD_MARGIN := 0.014          # of the view's height kept clear around the box (the guard points are a hull, not every vertex)
const GUARD_DIRECTION := Vector2(0.8, 0.6)   # out, down: the way a guarded arm moves

const SIDES := ["l", "r"]
const SUSTAINED := 0                 # the kinds layers() reports
const ONE_SHOT := 1
const OVERLAY := 2
const ADDITIVE := 3

var camera: Camera3D                 # the parent (a PlayerCamera in the game)
var player: Player = null            # followed from camera.player, or set
var abilities: Abilities = null
var model: Node3D
var skeleton: Skeleton3D
var gloves: MeshInstance3D
var anim_player: AnimationPlayer
var case_socket: BoneAttachment3D = null

# Read by tests and tools.
var state := LOCO                    # the state wanted now
var sustained := "idle"              # its heaviest clip
var gait := 0.0                      # 0 idle or ride, 1 jog, 2 full stride
var history: Array[Dictionary] = []  # {frame, clip, cause, weight}: every clip started, state changes, and skipped events (clip "")
var applied_fov := 0.0               # the field of view of the last apply()
var guard_shift := [Vector3.ZERO, Vector3.ZERO]   # camera-space move the guard gave each arm last apply()
var procedural := Vector3.ZERO       # camera-space offset of the lean, the sway and the sinking last apply()
var kill_switch_held := false
var enabled := true                  # the Hands setting as last read
var sway := true                     # the Hand sway setting as last read
var guard_enabled := true            # tests turn it off to compare the raw clips
const HISTORY_MAX := 2048

var _takes := Takes.new()
var _mix := []
var _ride := 0.0
var _score: LevelScore
var _clips := {}                     # name -> Animation
var _tracks := {}                    # name -> [PackedInt32Array position track per bone, rotation track per bone]
var _first := {}                     # additive clip -> [positions, rotations] of its first frame
var _rest_pos := PackedVector3Array()
var _rest_rot: Array[Quaternion] = []
var _parent := PackedInt32Array()
var _side := PackedInt32Array()      # per bone: 0 left arm, 1 right arm, -1 neither
var _arm := PackedInt32Array([-1, -1])
var _bind_bone := PackedInt32Array()
var _bind_pose: Array[Transform3D] = []
var _sentinels: Array = []           # per bind: PackedVector3Array of mesh-space points
var _model_rel := Transform3D()      # this node -> skeleton
static var _skin_cache: Array = []   # [bind bones, bind poses, sentinels]: read once per run of the program
var _bound_player: Player = null
var _bound_abilities: Abilities = null
var _bound_host: Node = null
const AirMoves := preload("res://src/hands/air_moves.gd")
var _moves: AirMoves
var _air_move := ""
var _move_start := 0.0
var _outgoing := ""
var _outgoing_start := 0.0
var _release := INF

func perform(move: String) -> void:
	_outgoing = _air_move
	_outgoing_start = _move_start
	_air_move = move
	_move_start = _clock
	_release = INF

func _release_move() -> void:
	_release = minf(_clock, _release)

var _clock := 0.0
var _coins: Array[float] = []

var _weights := {}                   # state -> 0..1, moving toward 1 for `state` and 0 for the rest
var _times := {}                     # clip -> seconds, for the loops played by time and the death
var _phase := 0.0                    # the arms' place in the stride, 0..1 (one loop: two footsteps)
var _stride_shown := 0.0             # how much of the picture the stride loops were last frame
var _speed := 0.0                    # the speed over the surface the gait follows
var _flow := 0.0
var _reach := 0.0                    # shares of the air mix
var _fall := 0.0
var _took_off := false               # a take-off this spell in the air: the state is air at once
var _impact := INF                   # seconds until the leap as it is going meets something (INF: nothing within BRACE_LOOK)
var _ledge_in := INF                 # seconds until the run as it is going meets a ledge to catch (INF: none within LEDGE_LOOK)
var _ledge_lost := 0.0               # seconds since a ledge was last ahead
var _ray := PhysicsRayQueryParameters3D.new()
var _gestures: Array[Gesture] = []   # in the order they started
var _preview := ""                   # a clip posed alone by preview(), until the next frame
var _preview_time := 0.0

var _last_yaw := NAN
var _last_pitch := NAN
var _lag := Vector2.ZERO
var _lag_v := Vector2.ZERO
var _push := 0.0
var _last_speed := 0.0
var _support := Vector3.ZERO         # camera-space sway against the surface's acceleration
var _support_a := Vector3.ZERO
var _last_ground: Object = null
var _last_ground_v := Vector3.ZERO
var _wind := 0.0                     # 0..1
var _dead := 0.0                     # 0..1 sunk
var _outline: Array[PackedVector2Array] = []
# Screen guard already projects the mesh. Remember the highest point
# before it pushes either arm down to reject HUD boxes above both hands.
var _top := -INF
var _outline_frame := -1             # the process frame _outline is of (-1: posed since)

## One one-shot in the mix.
class Gesture:
	var clip := ""                   # move family
	var take := ""                   # concrete animation name
	var pin_end := false
	var anim: Animation
	var kind := 1                     # ONE_SHOT, OVERLAY or ADDITIVE
	var time := 0.0
	var weight := 0.0                 # 0..1, eased when mixed
	var gain := 1.0                   # the most it weighs (the landing's size)
	var fade_in := 0.07
	var fade_out := 0.12
	var out := false                  # fading out
	var hold := false                 # held on its first frame: the reach for a ledge before the lift
	var cause := ""

## Put hands under the game's camera, listening to its player and abilities.
static func install(p_camera: Camera3D, p_abilities: Abilities = null) -> Hands:
	var h := Hands.new()
	h.name = "Hands"
	h.abilities = p_abilities
	p_camera.add_child(h)
	return h

func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model = (load(MODEL) as PackedScene).instantiate()
	model.name = "Model"
	add_child(model)
	skeleton = model.get_node("Runner/Skeleton3D") as Skeleton3D
	gloves = skeleton.get_node("Gloves") as MeshInstance3D
	anim_player = model.get_node("AnimationPlayer") as AnimationPlayer
	# The clips are sampled and mixed here (see _pose); the imported player
	# only holds them.
	anim_player.stop()
	anim_player.active = false
	_model_rel = _relative(self, skeleton)
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RECORD))
	for clip: String in record.animations:
		var a := anim_player.get_animation(clip)
		a.loop_mode = Animation.LOOP_LINEAR if clip in record.loops else Animation.LOOP_NONE
		_clips[clip] = a
		_times[clip] = 0.0
	_read_skeleton()
	for clip: String in _clips:
		_tracks[clip] = _track_table(_clips[clip])
	for clip: String in _clips:
		if family(clip) not in ADDITIVE_CLIPS:
			continue
		var pos := _rest_pos.duplicate()
		var rot: Array[Quaternion] = _rest_rot.duplicate()
		_blend(pos, rot, clip, 0.0, 1.0, false)
		_first[clip] = [pos, rot]
	# The fall's splayed fingers and the tight left and right grips from
	# finish1 and air_dash. Only digit rotations are sampled by AirMoves.
	var spread := _rest_rot.duplicate()
	var fists := _rest_rot.duplicate()
	_blend(_rest_pos.duplicate(), spread, "fall", 0.12, 1.0, false)
	_blend(_rest_pos.duplicate(), fists, "finish1", 0.30, 1.0, false)
	_blend(_rest_pos.duplicate(), fists, "air_dash", 0.13, 1.0, true)
	_moves = AirMoves.new(skeleton, spread, fists)
	_read_skin()
	_dress()
	_rest_state()

func _ready() -> void:
	camera = get_parent() as Camera3D
	_follow()
	if camera != null:
		apply(camera.fov)

# --- Public ------------------------------------------------------------------------

## The story's ending carries the case: the right hand on its handle until
## released. Nothing else plays meanwhile.
func set_kill_switch_held(on: bool) -> void:
	if on == kill_switch_held:
		return
	kill_switch_held = on
	if on:
		_release_move()
		for g in _gestures:
			_fade_out(g, float(STATE_BLEND[CASE]))
		if case_socket == null:
			case_socket = BoneAttachment3D.new()
			case_socket.name = "Case"
			skeleton.add_child(case_socket)
			case_socket.bone_name = &"attach_r"
			var case_model := (load(CASE_MODEL) as PackedScene).instantiate() as Node3D
			case_socket.add_child(case_model)
			case_model.transform = Transform3D(
				Basis(Vector3(-0.818558, 0.546342, 0.177404),
					Vector3(0.274621, 0.100948, 0.956239),
					Vector3(0.504525, 0.831456, -0.232669)),
				Vector3(-0.097257, 0.001528, -0.205435))
			for m: MeshInstance3D in case_model.find_children("*", "MeshInstance3D", true, false):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		case_socket.visible = true
		_note("kill_switch_hold", "kill_switch")
	elif case_socket != null:
		case_socket.visible = false
		_note(_clip_of(_state_target()), "kill_switch_released")

static func family(clip: String) -> String:
	return clip.trim_suffix("_b").trim_suffix("_c")

## The clip that shows most right now: a one-shot still playing, else the
## state's heaviest clip.
func current_clip() -> String:
	for i in range(_gestures.size() - 1, -1, -1):
		var g := _gestures[i]
		if not g.out and g.weight > 0.0:
			return g.clip
	return sustained

## The newest one-shot still playing, "" when none.
func gesture() -> String:
	for i in range(_gestures.size() - 1, -1, -1):
		if not _gestures[i].out:
			return _gestures[i].clip
	return ""

## The arms' place in the stride, 0..1: 0 as the left foot lands (the right
## hand at the front of its swing), 0.5 as the right foot lands.
func stride_phase() -> float:
	return _phase

## [clip, time, weight, rate, kind] of everything in the mix (for tests and
## tools): the state's clips first (kind SUSTAINED, their weights adding up to
## one), then the one-shots in the order they started.
func layers() -> Array:
	var out := []
	for e: Array in _mix:
		out.append([e[0], e[1], e[2], _rate_of(family(e[0])), SUSTAINED])
	for g in _gestures:
		out.append([g.take, g.time, _ease(g.weight) * g.gain, 1.0, g.kind])
	return out

## Pose one clip alone at `time` (a right-arm clip over the first frame of
## idle, as it plays; the landing as it adds to that frame) and apply it at
## `fov`: for tests and stills. The next frame goes on from the game's state.
func preview(clip: String, time: float, fov: float) -> void:
	_preview = clip
	_preview_time = time
	apply(fov)

func above_hands(bottom: float) -> bool:
	# Leave room for rounding differences against the final bone poses.
	return bottom + 0.002 < _top

## Where the hands are on the screen as last posed: per skinned bone, the
## convex hull of its sentinel points (the mesh's extreme points), in units of
## the view's height: x across from the centre line, y down from the top. The
## HUD reads it so a block a hand rises into yields (HudLayout.hands_over);
## tools/capture/hands_extent.gd measures with it. Empty while the hands are
## hidden. `cam` defaults to the camera they hang from.
func screen_outline(cam: Camera3D = null) -> Array[PackedVector2Array]:
	var c := cam if cam != null else camera
	if c == null or skeleton == null or not is_visible_in_tree():
		return [] as Array[PackedVector2Array]
	var now := Engine.get_process_frames()
	if cam == null and _outline_frame == now:
		return _outline
	var out: Array[PackedVector2Array] = []
	var t := tan(deg_to_rad((applied_fov if applied_fov > 0.0 else c.fov) * 0.5))
	var skel := c.global_transform.affine_inverse() * skeleton.global_transform
	for i in _bind_bone.size():
		var bone: int = _bind_bone[i]
		if bone < 0 or _side[bone] < 0:
			continue
		var m: Transform3D = skel * skeleton.get_bone_global_pose(bone) * _bind_pose[i]
		var pts := PackedVector2Array()
		for v: Vector3 in _sentinels[i]:
			var p := m * v
			if -p.z < 0.01:
				continue
			pts.append(Vector2(p.x / (-p.z * t) * 0.5, (1.0 - p.y / (-p.z * t)) * 0.5))
		if pts.size() >= 3:
			out.append(Geometry2D.convex_hull(pts))
	if cam == null:
		_outline = out
		_outline_frame = now
	return out

## Where the guide mounts the hands at a vertical field of view.
static func mount_offset(fov: float) -> Vector3:
	return Vector3(0.0, -MOUNT_DROP * (tan(deg_to_rad(fov * 0.5)) - 1.0), 0.0)

# --- Every frame --------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_follow()
	_clock += dt
	if _air_move != "" and (_clock - _move_start >= AirMoves.END / AirMoves.FPS or _clock - _release >= LAND_BLEND):
		_air_move = ""
	_look_ahead()

## Where the leap is heading: one ray along the next BRACE_LOOK seconds of
## the arc, in the frame of the surface last left (the traffic around moves
## much as it does). Reads the world, changes nothing.
func _look_ahead() -> void:
	_impact = INF
	_ledge_in = INF
	if not _live() or not enabled or not player.alive or not player.is_inside_tree():
		return
	if player.on_ground:
		_look_for_ledge()
		return
	if player.face_hold:
		return                        # the face signals own the catch
	var v := player.linear_velocity
	var g := float(player.tuning.gravity_down if v.y <= 0.0 else player.tuning.gravity_up)
	var from := player.global_position + Vector3.UP * 0.1
	var to := from + Vector3(v.x - player.air_frame.x, v.y, v.z - player.air_frame.z) * BRACE_LOOK + Vector3.DOWN * 0.5 * g * BRACE_LOOK * BRACE_LOOK
	_ray.from = from
	_ray.to = to
	_ray.collision_mask = player.collision_mask
	_ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty():
		_impact = BRACE_LOOK * from.distance_to(hit.position) / maxf(from.distance_to(to), 0.001)

## A ledge the run as it goes will be lifted onto (the player's own test,
## asked ahead of time): a steep face above kerb height within LEDGE_LOOK
## seconds, with a walkable top no higher than the assist lifts. Reads the
## world, changes nothing.
func _look_for_ledge() -> void:
	if player.sliding:
		return
	var v := player.linear_velocity - player.ground_velocity
	v.y = 0.0
	var speed := v.length()
	if speed < LEDGE_MIN_SPEED:
		return
	var along := v / speed
	var feet := player.global_position
	var space := player.get_world_3d().direct_space_state
	_ray.collision_mask = player.collision_mask
	_ray.exclude = [player.get_rid()]
	_ray.from = feet + Vector3.UP * (Player.KERB_HEIGHT + 0.02)
	_ray.to = _ray.from + along * (Player.RADIUS + speed * LEDGE_LOOK)
	var face := space.intersect_ray(_ray)
	if face.is_empty() or absf((face.normal as Vector3).y) > 0.3:
		return
	var over := (face.position as Vector3) + along * 0.15
	_ray.from = Vector3(over.x, feet.y + Player.LEDGE_HEIGHT + 0.05, over.z)
	_ray.to = Vector3(over.x, feet.y + Player.KERB_HEIGHT, over.z)
	var top := space.intersect_ray(_ray)
	if top.is_empty() or (top.normal as Vector3).y < Player.WALKABLE_NORMAL_Y:
		return
	if (top.collider as CollisionObject3D).collision_layer & Layers.DEADLY:
		return
	_ledge_in = maxf(Vector2(face.position.x - feet.x, face.position.z - feet.z).length() - Player.RADIUS, 0.0) / speed

## The reach before a ledge: its catch pose comes in, held on its first
## frame, while the lip is still in view; the lift (ledge_assisted) lets it
## run. A ledge that is not taken after all lets the hands go back.
func _update_ledge(dt: float) -> void:
	var held: Gesture = null
	for g in _gestures:
		if g.hold and not g.out:
			held = g
	if _ledge_in == INF:
		_ledge_lost += dt
		if held != null and _ledge_lost > LEDGE_LOST:
			held.hold = false
			_fade_out(held, GESTURE_TAIL)
		return
	_ledge_lost = 0.0
	if held != null or kill_switch_held or not enabled:
		return
	if gesture() != "":
		return
	var g := Gesture.new()
	g.clip = "ledge_assist"
	g.take = _takes.pick(g.clip)
	g.anim = _clips[g.take]
	g.kind = ONE_SHOT
	g.hold = true
	g.cause = "ledge_ahead"
	g.fade_in = clampf(_ledge_in, LEDGE_REACH_IN, LEDGE_LOOK)
	g.fade_out = minf(GESTURE_TAIL, g.anim.length * 0.5)
	_gestures.append(g)
	_note("", "ledge_ahead", 0.0, "reach")

func _process(dt: float) -> void:
	_follow()
	var active := _setting("hands", true)
	if active and not enabled:
		_rest_state()
	enabled = active
	visible = enabled
	if not enabled or camera == null:
		return
	sway = _setting("hand_sway", true)
	_preview = ""
	if _live() and player.face_hold and not kill_switch_held and not _gestures.any(func(g: Gesture) -> bool: return g.pin_end and not g.out):
		_on_caught(null)
	# A stalled render must not skip an entire punch or cut to the end
	# of a fade. The stride already catches up to the live footstep clock.
	dt = minf(dt, 1.0 / 30.0)
	_update_state(dt)
	_update_ledge(dt)
	_advance(dt)
	_update_life(dt)
	apply(camera.fov)

## Pose the hands for this frame at a field of view: the mount, the small
## layer, the mixed clips and the screen guard. Reads the state the frame
## advanced to and changes none of it, so a test may pose the same moment at
## other fields of view.
func apply(fov: float) -> void:
	applied_fov = fov
	_outline_frame = -1
	var t := tan(deg_to_rad(fov * 0.5))
	var live := sway and _preview == ""
	var rot := Basis.from_euler(Vector3(_lag.y, _lag.x, _lag.x * 0.5)) if live else Basis()
	procedural = (_life_offset() if live else Vector3.ZERO) + Vector3.DOWN * DEATH_DROP * _ease(_dead)
	transform = Transform3D(rot, mount_offset(fov) + procedural)
	var pose := _pose()
	var pos: PackedVector3Array = pose[0]
	var quat: Array[Quaternion] = pose[1]
	var skel := transform * _model_rel                       # skeleton -> camera
	if _air_move != "" and _preview == "":
		var fade := 1.0 - smoothstep(0, LAND_BLEND, _clock - _release)
		# Blend the first three frames from the previous gesture so a
		# chained input never flashes back to the underlying movement.
		if _outgoing != "" and _clock - _move_start < 0.1:
			_moves.pose(skeleton, _outgoing, _clock - _outgoing_start, fade, t, pos, quat)
		_moves.pose(skeleton, _air_move, _clock - _move_start, fade, t, pos, quat)
	var globals := _globals(pos, quat)
	var aspect := _aspect()
	_top = INF if guard_enabled else -INF
	for s in 2:
		var carry := _wind_offset(s) if live else Vector3.ZERO
		var shift := carry + (_guard(s, skel, globals, carry, t, aspect) if guard_enabled else Vector3.ZERO)
		guard_shift[s] = shift - carry
		if shift != Vector3.ZERO:
			var arm := _arm[s]
			var parent_basis := globals[_parent[arm]].basis if _parent[arm] >= 0 else Basis()
			pos[arm] += (skel.basis * parent_basis).inverse() * shift
	for i in pos.size():
		skeleton.set_bone_pose_position(i, pos[i])
		skeleton.set_bone_pose_rotation(i, quat[i])

# --- Following the game ----------------------------------------------------------------

func _follow() -> void:
	if camera == null:
		camera = get_parent() as Camera3D
	var p: Variant = camera.get("player") if camera != null and "player" in camera else player
	if p is Player and is_instance_valid(p) and p != _bound_player:
		_bind(p as Player)
	if abilities != _bound_abilities:
		_bind_abilities()
	var host := camera.get_parent() if camera != null else null
	if host != _bound_host:
		_bound_host = host
		# A Game says when a new attempt's player is there, before its first
		# tick, and when the run is finished.
		if host != null and host.has_signal("attempt_ready"):
			host.connect("attempt_ready", _follow)
		if host != null and host.has_signal("finished"):
			host.connect("finished", _on_finished)
		if host != null and host.has_signal("checkpoint_reached"):
			host.connect("checkpoint_reached", _on_checkpoint)
	var level := (host as Game).course as LevelRun if host is Game else null
	var score := level.score if level != null else null
	if score != _score:
		if _score != null:
			_score.trick.disconnect(_on_trick)
		_score = score
		if _score != null:
			_score.trick.connect(_on_trick)

func _bind(p: Player) -> void:
	player = p
	_bound_player = p
	p.jumped.connect(_on_jumped)
	p.landed.connect(_on_landed)
	p.slide_started.connect(_on_slide_started)
	p.ledge_assisted.connect(_on_ledge)
	p.face_caught.connect(_on_caught)
	p.face_released.connect(_on_released)
	p.stomped.connect(_on_bounce)
	p.thrown.connect(_on_thrown)
	p.saved.connect(_on_saved)
	p.died.connect(_on_died)
	_rest_state()

## A new attempt: from rest, no gesture, nothing sunk.
func _rest_state() -> void:
	_gestures.clear()
	_air_move = ""
	_took_off = false
	state = LOCO
	state = _state_target()
	for s: String in STATES:
		_weights[s] = 1.0 if s == state else 0.0
	_speed = player.surface_speed if _live() else 0.0
	_flow = float(player.flow) if _live() else 0.0
	gait = _gait_for(_speed)
	_reach = 0.0
	_fall = 0.0
	_stride_shown = 0.0
	_times["death"] = 0.0
	sustained = _clip_of(state)
	_dead = 0.0
	_lag = Vector2.ZERO
	_lag_v = Vector2.ZERO
	_last_yaw = NAN
	_push = 0.0
	_last_speed = _speed
	_support = Vector3.ZERO
	_support_a = Vector3.ZERO
	_last_ground = null
	_coins.clear()
	_ride = float(_riding())
	_takes.reset_loops()
	_mix = _takes.mix(_state_parts(), _clips, 0.0)

func _bind_abilities() -> void:
	if _bound_abilities != null and is_instance_valid(_bound_abilities):
		_bound_abilities.used.disconnect(_on_used)
		_bound_abilities.pickup_taken.disconnect(_on_pickup)
		_bound_abilities.sound.disconnect(_on_ability_sound)
	_bound_abilities = abilities
	if abilities != null:
		abilities.used.connect(_on_used)
		abilities.pickup_taken.connect(_on_pickup)
		abilities.sound.connect(_on_ability_sound)

func _live() -> bool:
	return player != null and is_instance_valid(player)

# --- The state ---------------------------------------------------------------------------

func _state_target() -> String:
	if kill_switch_held:
		return CASE
	if not _live():
		return LOCO
	if not player.alive:
		return DEAD
	if player.sliding:
		return SLIDE
	if player.on_ground:
		return LOCO
	return AIR if _took_off or player.air_time >= AIR_AFTER or state == AIR else LOCO

func _riding() -> bool:
	return _live() and player.on_ground and (player.ground is Vehicle or player.ground_velocity.length() > Stride.MIN_SPEED)

## Speed sets the stride weight. Flow sets the shape of that stride.
func _gait_for(speed: float) -> float:
	var top := float(player.tuning.run_speed) if _live() else Player.RUN_SPEED
	var jog := JOG_SHARE * top
	if speed < jog:
		return clampf(inverse_lerp(Stride.MIN_SPEED, jog, speed), 0.0, 1.0)
	return 1.0 + clampf(inverse_lerp(jog, RUN_SHARE * top, speed), 0.0, 1.0)

func _update_state(dt: float) -> void:
	if _live() and player.on_ground:
		_took_off = false
	var want := _state_target()
	if want != state:
		if _weights[want] <= 0.0:
			_enter(want)
		state = want
		_note(_clip_of(want), "state")
	var rate := dt / maxf(float(STATE_BLEND[state]), 0.001)
	for s: String in STATES:
		_weights[s] = move_toward(float(_weights[s]), 1.0 if s == state else 0.0, rate)
	if not _live():
		gait = move_toward(gait, 0.0, dt / GAIT_TIME)
		sustained = _clip_of(state)
		return
	var follow := 1.0 - exp(-dt / GAIT_TIME)
	# The gait follows the speed on a surface; in the air it keeps the one it left with.
	if player.on_ground and player.alive:
		_speed = lerpf(_speed, player.surface_speed, follow)
	_ride = move_toward(_ride, float(_riding()), dt / STATE_BLEND[LOCO])
	_flow = move_toward(_flow, float(player.flow), dt * 6.0)
	gait = _gait_for(_speed)
	# The arms' place in the stride: the clock's while it runs. When the clock
	# jumps (a landing is a footfall; setting off starts half a step in) and
	# the stride shows, the arms catch up instead of jumping with it.
	var stride := player.stride
	var target := fposmod(stride.phase * 0.5, 1.0)
	if _stride_shown <= 0.001:
		_phase = target
	else:
		var turning := stride.rate * 0.5 if stride.striding and player.alive else 0.0
		_phase += dt * turning
		var gap := wrapf(target - _phase, -0.5, 0.5)
		var room := dt * maxf(turning, 0.8) * PHASE_CATCH
		_phase = fposmod(_phase + clampf(gap, -room, room), 1.0)
	# The air mix.
	var fall := _fall_now()
	var fast := smoothstep(float(REACH_SPEED[0]), float(REACH_SPEED[1]), player.surface_speed / maxf(float(player.tuning.run_speed), 0.1))
	var reach := (1.0 - fall) * smoothstep(REACH_FROM, REACH_FULL, player.air_time) * fast
	var mix := 1.0 - exp(-dt / AIR_MIX_TIME)
	_fall = lerpf(_fall, fall, mix)
	_reach = lerpf(_reach, reach, mix)
	sustained = _clip_of(state)

## How much of the air is the fall, the brace: a landing in reach, or a long drop.
func _fall_now() -> float:
	var brace := 1.0 - smoothstep(BRACE_FULL, BRACE_LOOK, _impact) if _impact < INF else 0.0
	return maxf(brace, smoothstep(PLUNGE_FROM, PLUNGE_FULL, -player.linear_velocity.y))

## A state coming in from nothing starts where it should, unseen.
func _enter(s: String) -> void:
	match s:
		AIR:
			_fall = _fall_now() if _live() else 0.0
			_reach = 0.0
		DEAD:
			_times["death"] = 0.0
		SLIDE:
			_times["slide"] = 0.0

## The heaviest clip of a state as things are.
func _clip_of(s: String) -> String:
	match s:
		CASE:
			return "kill_switch_hold"
		DEAD:
			return "death"
		SLIDE:
			return "slide"
		AIR:
			if _fall >= 0.5:
				return "fall"
			return "reach" if _reach * (1.0 - _fall) > 0.5 else "air"
	if gait < 0.5:
		return "ride" if _ride >= 0.5 else "idle"
	return "jog" if gait < 1.5 else String(RUNS[roundi(_flow)])

## What a clip of the state's mix advances by, per second of its own time.
func _rate_of(clip: String) -> float:
	if clip in STRIDES:
		var stride_rate := player.stride.rate if _live() and player.stride.striding else 0.0
		return stride_rate * 0.5 * (_clips[clip] as Animation).length
	return 1.0

## [clip, time, weight] of the state's clips; the weights add up to one.
func _state_parts() -> Array:
	var out := []
	var total := 0.0
	var eased := {}
	for s: String in STATES:
		eased[s] = _ease(float(_weights[s]))
		total += float(eased[s])
	if total <= 0.0:
		return [["idle", float(_times["idle"]), 1.0]]
	for s: String in STATES:
		var w := float(eased[s]) / total
		if w <= 0.0:
			continue
		match s:
			LOCO:
				var rest := maxf(0.0, 1.0 - gait)
				if rest > 0.0:
					if _ride < 1.0:
						out.append(["idle", _times.idle, w * rest * (1.0 - _ride)])
					if _ride > 0.0:
						out.append(["ride", _times.ride, w * rest * _ride])
				if gait > 0.0 and gait < 2.0:
					out.append(["jog", _phase * (_clips.jog as Animation).length, w * (1.0 - absf(gait - 1.0))])
				if gait > 1.0:
					for k in RUNS.size():
						var part := 1.0 - absf(_flow - k)
						if part > 0.0:
							var clip: String = RUNS[k]
							out.append([clip, _phase * (_clips[clip] as Animation).length, w * (gait - 1.0) * part])
			AIR:
				var parts := [(1.0 - _fall) * (1.0 - _reach), (1.0 - _fall) * _reach, _fall]
				for k in 3:
					if float(parts[k]) > 0.0:
						out.append([AIR_CLIPS[k], float(_times[AIR_CLIPS[k]]), w * float(parts[k])])
			SLIDE:
				out.append(["slide", float(_times["slide"]), w])
			CASE:
				out.append(["kill_switch_hold", float(_times["kill_switch_hold"]), w])
			DEAD:
				out.append(["death", float(_times["death"]), w])
	return out

# --- Events ------------------------------------------------------------------------------

func _on_jumped(how: String) -> void:
	var clip := String(JUMP_CLIPS.get(how, "jump"))
	if how == "wall" and _live() and player.last_takeoff == "climb":
		_took_off = _gesture("climb", "jumped:climb")
		return
	if how == "wall" and _live() and camera != null:
		# Where the face is: its outward normal against the view's right.
		var across := player.wall_normal().dot(camera.global_transform.basis.x)
		clip = "wall_kick_r" if across <= -WALL_SIDE else ("wall_kick_l" if across >= WALL_SIDE else "wall_kick_f")
	if _gesture(clip, "jumped:" + how):
		_took_off = true

func _on_landed(fall_speed: float, _surface: Object) -> void:
	_release_move()
	# Whatever belonged to the air ends with it.
	for g in _gestures:
		if g.clip in AIR_GESTURES:
			_fade_out(g, LAND_BLEND)
	if fall_speed < LAND_MIN_SPEED and state != AIR and not _took_off:
		_skip("landed", "settling")
		return
	var clip := "land_soft" if fall_speed < SOFT_BELOW else ("land_hard" if fall_speed >= HARD_FROM else "land")
	var w := lerpf(LAND_MIN_WEIGHT, 1.0, clampf((fall_speed - LAND_MIN_SPEED) / (LAND_FULL_SPEED - LAND_MIN_SPEED), 0.0, 1.0))
	_gesture(clip, "landed", w)

func _on_caught(_body: Object) -> void:
	_release_move()
	_gesture("catch", "face_caught")

func _on_released(_why: String) -> void:
	for g in _gestures:
		if g.clip == "catch":
			_fade_out(g, LAND_BLEND)

func _on_bounce(_body: Object, _speed: float) -> void:
	_took_off = _gesture("bounce", "stomped")

func _on_slide_started(_boost: float) -> void:
	_gesture("slide_in", "slide_started")

func _on_ledge(height: float) -> void:
	# A kerb is stepped up without the hands.
	if height <= Player.KERB_HEIGHT:
		_skip("ledge_assisted", "kerb")
		return
	_release_move()
	# The reach is already on the lip: the lift lets it run.
	for g in _gestures:
		if g.hold and not g.out and enabled and not kill_switch_held:
			g.hold = false
			g.cause = "ledge_assisted"
			g.fade_in = minf(g.fade_in, float(FADE_IN["ledge_assist"]))
			_note(g.clip, g.cause, g.gain)
			return
	_gesture("ledge_assist", "ledge_assisted")

func _on_thrown(_by: Object, _speed: float) -> void:
	_release_move()
	_gesture("thrown", "thrown")

func _on_saved(_reason: String) -> void:
	_release_move()
	# Airbag emits used immediately before the player announces the save.
	if gesture() != "airbag":
		_gesture("save", "saved")

func _on_died(_reason: String) -> void:
	_release_move()
	if not enabled:
		_skip("died", "off")
		return
	for g in _gestures:
		_fade_out(g, float(STATE_BLEND[DEAD]))
	_note("death", "died")

func _on_finished(_seconds: float = 0.0, _best: float = 0.0) -> void:
	_release_move()
	# The level's clock and difficulty cap decide the same stars as the results screen.
	var stars := _score.stars_for(_score.time) if _score != null else 1
	_gesture("finish%d" % stars, "finished")

func _on_checkpoint(_index: int, _seconds: float) -> void:
	_gesture("checkpoint", "checkpoint_reached")

func _on_trick(trick_name: String, _points: int, _multiplier: int) -> void:
	if trick_name == "near_miss":
		_gesture("near_miss", "near_miss")

func _on_used(slot: String, id: String) -> void:
	_gesture(id, "used:%s:%s" % [slot, id])

func _on_pickup(kind: String) -> void:
	_gesture("pickup", "pickup_taken:" + kind)

func _on_ability_sound(event: String) -> void:
	if event != "coin.take":
		return
	_coins.append(_clock)
	while not _coins.is_empty() and _clock - _coins[0] > COIN_STREAK_WINDOW:
		_coins.pop_front()
	if _coins.size() >= COIN_STREAK:
		_coins.clear()
		_gesture("streak", "coin_streak")
	else:
		_gesture("coin", "coin")

## Start a one-shot by the rules at the top. True when it started.
func _gesture(clip: String, cause: String, gain := 1.0) -> bool:
	if not enabled:
		_skip(cause, "off")
		return false
	if kill_switch_held:
		_skip(cause, "kill_switch")
		return false
	if _live() and not player.alive:
		_skip(cause, "dead")
		return false
	if not _clips.has(clip):
		_skip(cause, "unknown")
		return false
	var g := Gesture.new()
	g.clip = clip
	g.take = _takes.pick(clip)
	g.anim = _clips[g.take]
	g.pin_end = clip == "catch"
	g.gain = gain
	g.cause = cause
	g.fade_in = 0.15 if clip.begins_with("finish") else float(FADE_IN.get(clip, GESTURE_IN))
	g.fade_out = minf(GESTURE_TAIL, g.anim.length * 0.5)
	if clip in ADDITIVE_CLIPS:
		g.kind = ADDITIVE
		g.fade_out = 0.0                  # and it ends on that frame by itself
		g.weight = 1.0                    # nothing to fade: its first frame adds nothing
		for o in _gestures:
			if o.kind == ADDITIVE:
				_fade_out(o, TAKEOVER_OUT)
	elif clip in OVERLAY_CLIPS:
		g.kind = OVERLAY
		for o in _gestures:
			if o.kind == OVERLAY:
				_fade_out(o, g.fade_in)
	else:
		g.kind = ONE_SHOT
		# It takes over: what was playing goes out as it comes in.
		for o in _gestures:
			_fade_out(o, maxf(g.fade_in, TAKEOVER_OUT))
	_gestures.append(g)
	_note(clip, cause, gain)
	return true

func _fade_out(g: Gesture, seconds: float) -> void:
	if g.out:
		g.fade_out = minf(g.fade_out, seconds)
		return
	g.out = true
	g.fade_out = seconds

func _skip(cause: String, why: String) -> void:
	_note("", cause, 0.0, why)

func _note(clip: String, cause: String, weight := 1.0, skipped := "") -> void:
	var e := {"frame": Engine.get_physics_frames(), "clip": clip, "cause": cause, "weight": weight}
	if skipped != "":
		e["skipped"] = skipped
	history.append(e)
	if history.size() > HISTORY_MAX:
		history = history.slice(history.size() - HISTORY_MAX)

func _advance(dt: float) -> void:
	for clip: String in ["idle", "ride", "air", "reach", "fall", "slide", "kill_switch_hold"]:
		_times[clip] = fposmod(float(_times[clip]) + dt, (_clips[clip] as Animation).length)
	if float(_weights[DEAD]) > 0.0:
		_times["death"] = minf(float(_times["death"]) + dt, (_clips["death"] as Animation).length)
	var keep: Array[Gesture] = []
	for g in _gestures:
		var length := g.anim.length
		if not g.hold:
			g.time = minf(length, g.time + dt)
		if not g.out and not g.pin_end and g.time >= length - g.fade_out:
			g.out = true                  # the tail: out by its last frame
		if g.out:
			g.weight = maxf(g.weight - dt / maxf(g.fade_out, 0.001), 0.0)
		elif g.weight < 1.0:
			g.weight = minf(g.weight + dt / maxf(g.fade_in, 0.001), 1.0)
		if not (g.out and g.weight <= 0.0):
			keep.append(g)
	_gestures = keep
	var shown := 0.0
	var parts := _state_parts()
	_mix = _takes.mix(parts, _clips, dt)
	for e: Array in parts:
		if String(e[0]) in STRIDES:
			shown += float(e[2])
	_stride_shown = shown

static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)

# --- Sampling and mixing ------------------------------------------------------------------

func _read_skeleton() -> void:
	var n := skeleton.get_bone_count()
	_rest_pos.resize(n)
	_rest_rot.resize(n)
	_parent.resize(n)
	_side.resize(n)
	for i in n:
		var rest := skeleton.get_bone_rest(i)
		_rest_pos[i] = rest.origin
		_rest_rot[i] = rest.basis.get_rotation_quaternion()
		_parent[i] = skeleton.get_bone_parent(i)
	for s in 2:
		_arm[s] = skeleton.find_bone("arm_" + SIDES[s])
	for i in n:
		_side[i] = -1
		var b := i
		while b >= 0:
			if b == _arm[0]:
				_side[i] = 0
			elif b == _arm[1]:
				_side[i] = 1
			b = _parent[b]

func _track_table(a: Animation) -> Array:
	var n := _rest_pos.size()
	var pos := PackedInt32Array()
	var rot := PackedInt32Array()
	pos.resize(n)
	rot.resize(n)
	pos.fill(-1)
	rot.fill(-1)
	for t in a.get_track_count():
		var bone := skeleton.find_bone(String(a.track_get_path(t).get_concatenated_subnames()))
		if bone < 0:
			continue
		match a.track_get_type(t):
			Animation.TYPE_POSITION_3D:
				pos[bone] = t
			Animation.TYPE_ROTATION_3D:
				rot[bone] = t
	return [pos, rot]

## Every bone's local pose: the state's clips, then the one-shots in the order
## they started, then what is added, then the right arm's own. A bone a clip
## does not key is at rest in that clip (as the AnimationPlayer has it).
func _pose() -> Array:
	var pos := _rest_pos.duplicate()
	var rot: Array[Quaternion] = _rest_rot.duplicate()
	if _preview != "":
		if family(_preview) in OVERLAY_CLIPS:
			_blend(pos, rot, "idle", 0.0, 1.0, false)
			_blend(pos, rot, _preview, _preview_time, 1.0, true)
		else:
			_blend(pos, rot, _preview, _preview_time, 1.0, false)
		return [pos, rot]
	var so_far := 0.0
	for e: Array in _mix:
		so_far += float(e[2])
		_blend(pos, rot, String(e[0]), float(e[1]), float(e[2]) / so_far, false)
	for kind: int in [ONE_SHOT, ADDITIVE, OVERLAY]:
		for g in _gestures:
			if g.kind != kind:
				continue
			var w := _ease(g.weight) * g.gain
			if w <= 0.0:
				continue
			if kind == ADDITIVE:
				_add(pos, rot, g.take, g.time, w)
			else:
				_blend(pos, rot, g.take, g.time, w, kind == OVERLAY)
	return [pos, rot]

## Move the pose toward a clip at a time by a weight (1: the clip itself).
func _blend(pos: PackedVector3Array, rot: Array[Quaternion], clip: String, time: float, weight: float, right_only: bool) -> void:
	var a: Animation = _clips[clip]
	var table: Array = _tracks[clip]
	var pt: PackedInt32Array = table[0]
	var rt: PackedInt32Array = table[1]
	var t := clampf(time, 0.0, a.length)
	for i in pos.size():
		if right_only and _side[i] != 1:
			continue
		var p := a.position_track_interpolate(pt[i], t) if pt[i] >= 0 else _rest_pos[i]
		var q := a.rotation_track_interpolate(rt[i], t) if rt[i] >= 0 else _rest_rot[i]
		if weight >= 1.0:
			pos[i] = p
			rot[i] = q
		else:
			pos[i] = pos[i].lerp(p, weight)
			rot[i] = rot[i].slerp(q, weight)

## Add a clip's difference from its own first frame, scaled.
func _add(pos: PackedVector3Array, rot: Array[Quaternion], clip: String, time: float, weight: float) -> void:
	var a: Animation = _clips[clip]
	var table: Array = _tracks[clip]
	var pt: PackedInt32Array = table[0]
	var rt: PackedInt32Array = table[1]
	var first_pos: PackedVector3Array = _first[clip][0]
	var first_rot: Array[Quaternion] = _first[clip][1]
	var t := clampf(time, 0.0, a.length)
	for i in pos.size():
		if pt[i] >= 0:
			pos[i] += (a.position_track_interpolate(pt[i], t) - first_pos[i]) * weight
		if rt[i] >= 0:
			var turn := first_rot[i].inverse() * a.rotation_track_interpolate(rt[i], t)
			rot[i] = rot[i] * Quaternion.IDENTITY.slerp(turn, weight)

func _globals(pos: PackedVector3Array, rot: Array[Quaternion]) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.resize(pos.size())
	for i in pos.size():
		var local := Transform3D(Basis(rot[i]), pos[i])
		out[i] = out[_parent[i]] * local if _parent[i] >= 0 else local
	return out

# --- The screen guard -------------------------------------------------------------------------

## For each skin bind, the mesh points it carries most that lie furthest out
## in 26 directions: a hull to test against the view (the skinned mesh is not
## read back every frame).
func _read_skin() -> void:
	if not _skin_cache.is_empty():
		_bind_bone = _skin_cache[0]
		_bind_pose = _skin_cache[1]
		_sentinels = _skin_cache[2]
		return
	var skin := gloves.skin
	var binds := skin.get_bind_count()
	_bind_bone.resize(binds)
	_bind_pose.resize(binds)
	_sentinels.resize(binds)
	for i in binds:
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(String(skin.get_bind_name(i)))
		_bind_bone[i] = bone
		_bind_pose[i] = skin.get_bind_pose(i)
	var dirs: Array[Vector3] = []
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if x != 0 or y != 0 or z != 0:
					dirs.append(Vector3(x, y, z).normalized())
	var best: Array = []
	for i in binds:
		var row := []
		row.resize(dirs.size())
		row.fill(null)
		best.append(row)
	for s in gloves.mesh.get_surface_count():
		var arrays := gloves.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := bones.size() / verts.size()
		for v in verts.size():
			var top := 0
			for k in range(1, stride):
				if weights[v * stride + k] > weights[v * stride + top]:
					top = k
			var b := bones[v * stride + top]
			var local := _bind_pose[b] * verts[v]           # in the bone's own frame
			var row: Array = best[b]
			for d in dirs.size():
				if row[d] == null or local.dot(dirs[d]) > (row[d][0] as Vector3).dot(dirs[d]):
					row[d] = [local, verts[v]]
	for i in binds:
		var pts := PackedVector3Array()
		for e: Variant in best[i]:
			if e != null and not pts.has(e[1]):
				pts.append(e[1])
		_sentinels[i] = pts
	_skin_cache = [_bind_bone, _bind_pose, _sentinels]

## The camera-space move (out and down along GUARD_DIRECTION) that takes
## every guard point of arm `s` out of the crosshair box's column: zero when
## none is in it. Each point in the column needs the smaller of the move that
## takes it past the column's outer edge and the one that takes it under the
## box's bottom edge; the arm gets the largest need. (A second pass covers
## points at other depths, which the same move shifts less on the screen.)
func _guard(s: int, skel: Transform3D, globals: Array[Transform3D], carry: Vector3, t: float, _aspect_unused: float) -> Vector3:
	# The jump cue flanks the centre at the largest HUD scale too.
	var cue := (HudLayout.CUE_GAP + HudLayout.CUE.x) * HudLayout.SCALE_MAX / HudLayout.REF_HEIGHT
	# Fans of splayed fingers can extend beyond the per-bind hull during
	# a roll. Leave an extra 1.5% of screen height while tricking.
	var margin := GUARD_MARGIN + (0.015 if _air_move != "" and _preview == "" else 0.0)
	var half := HudLayout.CENTRE_HALF_WIDTH + cue + margin
	var bottom := HudLayout.HANDS_TOP + margin
	var out_sign := -1.0 if s == 0 else 1.0
	var d := 0.0
	for attempt in 2:
		var more := 0.0
		var moved := Vector3(out_sign * GUARD_DIRECTION.x * d, -GUARD_DIRECTION.y * d, 0.0) + carry
		for i in _bind_bone.size():
			var bone := _bind_bone[i]
			if bone < 0 or _side[bone] != s:
				continue
			var m := skel * globals[bone] * _bind_pose[i]
			for v: Vector3 in _sentinels[i]:
				var p := m * v + moved
				var depth := -p.z
				if depth < 0.01:
					continue
				var size := 2.0 * depth * t                  # metres per view height at this depth
				var x := p.x / size                          # across from the centre line
				var y := 0.5 - p.y / size                    # down from the top
				_top = minf(_top, y)
				if absf(x) >= half or y >= bottom:
					continue
				more = maxf(more, minf((half - out_sign * x) * size / GUARD_DIRECTION.x, (bottom - y) * size / GUARD_DIRECTION.y))
		if more <= 0.0:
			break
		d += more
	return Vector3(out_sign * GUARD_DIRECTION.x * d, -GUARD_DIRECTION.y * d, 0.0)

func _aspect() -> float:
	var vp := get_viewport()
	if vp == null:
		return 16.0 / 9.0
	var size := vp.get_visible_rect().size
	return size.x / size.y if size.y > 0.0 else 16.0 / 9.0

# --- The small layer ---------------------------------------------------------------------------

func _update_life(dt: float) -> void:
	if not _live() or dt <= 0.0:
		return
	# Death: under the clip, the hands sink out of the view.
	_dead = move_toward(_dead, 1.0 if not player.alive else 0.0, dt / DEATH_DROP_TIME)
	if not sway:
		_lag = Vector2.ZERO
		_lag_v = Vector2.ZERO
		_last_yaw = NAN
		_push = 0.0
		_support = Vector3.ZERO
		_support_a = Vector3.ZERO
		_last_ground = null
		_last_speed = player.surface_speed
		_wind = 0.0
		return
	# Lag against the look: the turn this frame is taken back, then springs home.
	var yaw: float = float(camera.get("yaw")) if "yaw" in camera else camera.rotation.y
	var pitch: float = float(camera.get("pitch")) if "pitch" in camera else camera.rotation.x
	if not is_nan(_last_yaw):
		_lag.x -= wrapf(yaw - _last_yaw, -PI, PI) * LAG_GAIN
		_lag.y -= (pitch - _last_pitch) * LAG_GAIN
	_last_yaw = yaw
	_last_pitch = pitch
	_lag = _lag.limit_length(LAG_MAX)
	# Exact critically damped spring. With an Euler step a slow frame
	# could amplify velocity instead of damping it, losing both hands.
	var decay := exp(-LAG_RETURN * dt)
	var slope := _lag_v + LAG_RETURN * _lag
	_lag = ((_lag + slope * dt) * decay).limit_length(LAG_MAX)
	_lag_v = (_lag_v - LAG_RETURN * slope * dt) * decay
	# The lean: the arms trail a little when the runner accelerates.
	var speed := player.surface_speed
	var accel := (speed - _last_speed) / dt
	_last_speed = speed
	_push = lerpf(_push, clampf(accel * ACCEL_PUSH, -ACCEL_PUSH_MAX, ACCEL_PUSH_MAX), clampf(dt * 10.0, 0.0, 1.0))
	# The roof: when the surface stood on speeds up, brakes or turns, the hands sway against it.
	var surface_a := Vector3.ZERO
	if player.on_ground and player.ground != null and player.ground == _last_ground:
		surface_a = camera.global_transform.basis.inverse() * ((player.ground_velocity - _last_ground_v) / dt)
	_last_ground = player.ground if player.on_ground else null
	_last_ground_v = player.ground_velocity
	_support_a = _support_a.lerp(surface_a, clampf(dt * 5.0, 0.0, 1.0))
	_support = _support.lerp((-_support_a * SUPPORT_GAIN).limit_length(SUPPORT_MAX), 1.0 - exp(-dt * SUPPORT_RATE))
	# The wind of the road.
	var over_road := Vector2(player.linear_velocity.x, player.linear_velocity.z).length()
	_wind = move_toward(_wind, clampf(over_road / WIND_SPEED, 0.0, 1.0), dt * 2.0)

## Camera-space offset of both hands: the lean and the sway.
func _life_offset() -> Vector3:
	return Vector3(0.0, -0.4, 1.0) * _push + _support

## Camera-space drift of one hand in the wind: each hand on its own, never
## the two together.
func _wind_offset(s: int) -> Vector3:
	if _wind <= 0.0:
		return Vector3.ZERO
	var t := _clock
	var k := 1.0 if s == 0 else 1.37
	var x := sin(t * 5.1 * k + 0.6 + 2.1 * s) + 0.5 * sin(t * 11.3 * k + 1.3 * s)
	var y := sin(t * 6.7 * k + 1.9 + 0.7 * s) + 0.5 * sin(t * 13.1 * k + 2.9 * s)
	return Vector3(x, y, 0.0) * (WIND_MAX / 1.5) * _wind

# --- Look --------------------------------------------------------------------------------------

## The gloves' own material: the imported colours and roughness, the
## near-depth trick and the night floor of light (hands.gdshader).
func _dress() -> void:
	gloves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gloves.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	gloves.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))   # never culled while posed
	for s in gloves.mesh.get_surface_count():
		var current := gloves.mesh.surface_get_material(s)
		if current is ShaderMaterial and (current as ShaderMaterial).shader == SHADER:
			continue                                     # dressed by an earlier Hands (the mesh is shared)
		var src := current as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = SHADER
		if src != null:
			m.set_shader_parameter("albedo", src.albedo_color)
			m.set_shader_parameter("roughness", src.roughness)
			m.set_shader_parameter("metallic", src.metallic)
		gloves.mesh.surface_set_material(s, m)        # (the imported mesh is the hands' alone)

func _setting(key: String, fallback: bool) -> bool:
	var s: Variant = camera.get("settings") if camera != null and "settings" in camera else null
	if s is Object and key in (s as Object):
		return bool((s as Object).get(key))
	return fallback

static func _relative(from: Node3D, to: Node3D) -> Transform3D:
	var chain := Transform3D()
	var n: Node = to
	while n != null and n != from:
		if n is Node3D:
			chain = (n as Node3D).transform * chain
		n = n.get_parent()
	return chain
