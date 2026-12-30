## Watches the player and tells the score what happened: what each landing
## completed (hop, long jump, big air, drop, slide jump, wall kick, wreck
## surf), near misses with vehicle fronts, and the things a dare forbids.
## It reads the player's state and signals; it never changes the player.
class_name LevelTricks
extends Node

const NEAR := 1.0                 # metres from a vehicle's front that count as a near miss
const CLOSING := 8.0              # m/s the front must be closing at
const NEAR_CONFIRM := 0.5         # seconds the runner must survive, unthrown, for it to pay
const SURF_TIME := 1.0            # leave a tumbling wreck this soon after landing on it
const TUMBLING := 0.6             # rad/s, or 2 m/s of slide, that makes a wreck "tumbling"

var run: Node3D
var score: LevelScore
var player: Player

signal performed(move: String)

# Buffer one early tap so a quick double press produces two distinct
# gestures without building up a backlog of moves.
const BEAT := 0.35
var _moves: Array[String] = []
var _queued := ""
var _next_move := 0.0
var _air := false
var _air_time := 0.0
var _from: Object = null
var _from_pos := Vector3.ZERO
var _drift := Vector3.ZERO       # how far the roof left has travelled since the take-off
var _apex := 0.0
var _took_off := ""
var _wall := ""
var _surf: Object = null
var _surf_t := -INF
var _clock := 0.0
var _spawned := false
var _near := {}                  # vehicle id -> clock when it came close

func _init(p_run: Node3D, p_score: LevelScore) -> void:
	run = p_run
	score = p_score

## Follow a new player body (the game makes one for every start and restart).
var _thrown := false

func attach(p: Player) -> void:
	player = p
	_clear_moves()
	_thrown = false
	_air = false
	_took_off = ""
	_wall = ""
	_surf = null
	_near.clear()
	_spawned = true
	if not p.jumped.is_connected(_on_jumped):       # the same runner may be kept across a restart
		p.jumped.connect(_on_jumped)
		p.landed.connect(_on_landed)
		p.slide_started.connect(_on_slide)
		p.died.connect(_on_died)
		p.saved.connect(_cancel_move)
		p.thrown.connect(func(_by: Object, _speed: float) -> void: _cancel_move("throw"))

func _clear_moves() -> void:
	_moves.clear()
	_queued = ""
	_next_move = 0.0

func _cancel_move(_reason: String) -> void:
	_clear_moves()
	_thrown = true

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(player) or not player.controls_enabled or player.on_ground:
		return
	if not run.accepting_tricks():
		return
	for move: String in LevelScore.MOVES:
		if InputMap.has_action(move) and event.is_action_pressed(move):
			attempt(move)

func attempt(move: String) -> bool:
	if not _air or _thrown or _queued != "" or not player.alive or player.on_ground or not LevelScore.MOVES.has(move):
		return false
	if move == "wave" and (run.progress == null or not Career.wave_open(run.progress)):
		return false
	if _air_time < _next_move:
		_queued = move
	else:
		_perform(move)
	return true

func _perform(move: String) -> void:
	_moves.append(move)
	_next_move = _air_time + BEAT
	performed.emit(move)

func _on_slide(_boost: float) -> void:
	score.used_slide()

func _on_died(_reason: String) -> void:
	_clear_moves()
	score.died()

func watch(dt: float) -> void:
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	_clock += dt
	if player.on_ground:
		_clear_moves()
		_air = false
		_thrown = false
		_from = player.ground
		_from_pos = player.global_position
	else:
		if not _air:
			_air = true
			_air_time = 0.0
			_drift = Vector3.ZERO
			_apex = player.global_position.y
		_air_time += dt
		if player.thrown_time > 0.0:
			_thrown = true            # carried by a throw: whatever it lands on, it is not a hop
		if _queued != "" and not _thrown and player.alive and _air_time >= _next_move:
			_perform(_queued)
			_queued = ""
		_drift += player.air_frame * dt
		_apex = maxf(_apex, player.global_position.y)
	_near_misses()

func _on_jumped(how: String) -> void:
	match how:
		"double":
			score.used_double_jump()
		"wall":
			_wall = _name(player.get("_left_body"))
			if _wall == "":
				_wall = "wall"
		_:
			_took_off = how

func _on_landed(_fall_speed: float, surface: Object) -> void:
	var moves := _moves.duplicate()
	_clear_moves()
	var took_off := _took_off
	var wall := _wall
	var thrown := _thrown
	_took_off = ""
	_wall = ""
	_thrown = false
	if _spawned:
		_spawned = false          # being put on the start vehicle is not a landing
		_air = false
		return
	if not _air:
		return
	_air = false
	if surface is CollisionObject3D and ((surface as CollisionObject3D).collision_layer & Layers.DEADLY) != 0:
		return                    # the road: not a landing that pays
	var moved := player.global_position - _from_pos - _drift
	var flat := Vector3(moved.x, 0.0, moved.z)
	var ahead: Vector3 = -run.road.frame(run.player_s).basis.z
	var to_vehicle := surface as Vehicle
	var from_vehicle := (_from as Vehicle) if is_instance_valid(_from) else null
	var info := {
		"moves": [] if thrown else moves, "forward": flat.dot(ahead), "distance": flat.length(), "air": _air_time,
		"fall": _apex - player.global_position.y,
		"from": _name(_from), "to": _name(surface),
		"to_kind": String(to_vehicle.get_meta("plan_kind", to_vehicle.kind)) if to_vehicle != null else "",
		"hop": to_vehicle != null and from_vehicle != null and to_vehicle != from_vehicle and not thrown,
		# Both off the ground (a kicker's flight): a change of trucks in flight (the "air-transfer" dare).
		"in_flight": to_vehicle != null and from_vehicle != null and to_vehicle.wheels_down == 0 and from_vehicle.wheels_down == 0,
		"took_off": took_off, "wall": wall,
		"surf": _surf != null and _from == _surf and _clock - _air_time - _surf_t <= SURF_TIME,
	}
	_surf = null
	if to_vehicle != null and to_vehicle.is_wreck \
			and (to_vehicle.angular_velocity.length() >= TUMBLING or to_vehicle.linear_velocity.length() >= 2.0):
		_surf = to_vehicle
		_surf_t = _clock
	score.landing(info)

## A vehicle's front passing within a metre while closing fast, survived.
func _near_misses() -> void:
	var centre := player.global_position + Vector3.UP * 0.9
	for id: String in run.bodies:
		var body: Vehicle = run.body_of(id)
		if body == null or body == player.ground or body.is_wreck:
			continue
		if run.cross != null and run.cross.near_pass(id, body, centre, player, _near, _clock): continue
		if absf(body.s - run.player_s) > 16.0:
			continue
		var local := body.global_transform.affine_inverse() * centre
		var box: AABB = body.hull.aabb
		var front := box.position.z            # the front bumper (forward is -z)
		var nearest := Vector3(clampf(local.x, box.position.x, box.end.x), clampf(local.y, box.position.y, box.end.y),
			clampf(local.z, box.position.z, box.end.z))
		var gap := local.distance_to(nearest) - Player.RADIUS
		var closing := (body.linear_velocity - player.linear_velocity).dot(-body.global_transform.basis.z)
		if local.z < front + 0.3 and gap <= NEAR and closing >= CLOSING and not _near.has(id):
			_near[id] = _clock
	for id: String in _near.keys():
		if _clock - float(_near[id]) < NEAR_CONFIRM:
			continue
		_near.erase(id)
		if player.thrown_time <= 0.0:
			score.near_miss("vehicle:" + id)

## (Untyped: what the runner took off from may have been freed while they
## were in the air, a vehicle that left the level, and a freed object cannot
## be passed as an Object.)
static func _name(what: Variant) -> String:
	if what == null or not is_instance_valid(what) or not what is Node:
		return ""
	return String((what as Node).get_meta("plan_id", (what as Node).name))
