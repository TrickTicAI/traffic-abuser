## Fixture for what stands beside a road, and the base of the contact lab:
## the real Game, a runner put in the air (a spawn, the one time a position is
## set) and driven from there by key and mouse events.
class_name RoadsideLab
extends EdgeLab

const NEAR := 0.12                # metres from a surface that counts as "at the face"
const START_CLEAR := 0.45         # metres between the capsule and the face at the spawn

static func start(p_tree: SceneTree, preset := "") -> RoadsideLab:
	var lab := RoadsideLab.new()
	lab.begin(p_tree, preset)
	return lab

func begin(p_tree: SceneTree, preset := "") -> void:
	tree = p_tree
	if FileAccess.file_exists(SETTINGS_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	GameSettings.path = SETTINGS_FILE
	Tuning.pin(Tuning.of(preset if preset != "" else Tuning.DEFAULT))
	game = load("res://main.tscn").instantiate()
	game.hosted = true
	p_tree.root.add_child(game)

## A new runner in the air: feet at `at`, moving at `velocity`, having left a
## surface that moved at `frame` (what his air steering is measured against).
func respawn(at: Vector3, velocity: Vector3, frame: Vector3, yaw: float) -> Player:
	release_keys()
	var old := game.player
	if old != null and is_instance_valid(old):
		old.queue_free()
	var p := Player.new()
	p.name = "Player"
	game.add_child(p, true)
	p.global_position = at                 # the spawn
	p.linear_velocity = velocity
	p._commanded = velocity                # he was already moving so: nothing "closes" on him at the spawn
	p.air_frame = Vector3(frame.x, 0.0, frame.z)
	p.reset_physics_interpolation()
	if spawned.is_valid():
		spawned.call(p)
	p.died.connect(game._on_died)
	game.abilities.bind(p, game)
	game.player = p
	game.player_s = game.road.track_s(at, game.player_s)
	p.kill_height = game.road.path.point(game.player_s).y - float(game.course.get("kill_depth"))
	game.camera.attach(p, yaw)
	game.state = Game.State.RUNNING
	game.outcome = ""
	jumps.clear()
	landings.clear()
	ledges = 0
	p.jumped.connect(func(how: String) -> void: jumps.append(how))
	p.landed.connect(func(fall: float, on: Object) -> void: landings.append([on, fall]))
	p.ledge_assisted.connect(func(_h: float) -> void: ledges += 1)
	return p

## Load a level of the level system (scenery and all) and start its world.
func load_level(path: String, difficulty := "standard") -> void:
	release_keys()
	game.load_level(path, difficulty)
	await start_world()

## Load the First Run or a fixture track and start its world.
func load_track(id: String) -> void:
	release_keys()
	game.load_track(id)
	await start_world()

func start_world() -> void:
	await ticks(2)
	key("slide", true)                # a first input that moves nothing: the world starts
	await ticks(3)
	key("slide", false)
	await ticks(10)

## Put the runner over a solid box of something that stands beside the road
## (`xf` its frame, `box` in that frame), `lateral` metres off the middle of
## its top across its short side and `up` metres above it, and play `mode`:
##   "drop"   no key
##   "run"    moving along the piece at `speed`, forward held
##   "slide"  the same with the slide key held
## Plays until the runner is dead or `seconds` pass. Returns end ("dead:
## road", "dead: fell", "alive"), ticks, stood (ticks on a surface), went
## (metres travelled while on one) and on (what he stood on last).
func beside(xf: Transform3D, box: AABB, lateral: float, mode: String, speed := 12.0, up := 0.3, seconds := 2.5) -> Dictionary:
	var long_z := box.size.z >= box.size.x
	var along_l := Vector3(0, 0, 1) if long_z else Vector3(1, 0, 0)
	var side_l := Vector3(1, 0, 0) if long_z else Vector3(0, 0, 1)
	var centre := box.get_center()
	var at := xf * (Vector3(centre.x, box.end.y + up, centre.z) + side_l * lateral)
	var along := (xf.basis * along_l).normalized()
	var v := along * speed if mode in ["run", "slide"] else Vector3.ZERO
	var p := respawn(at, v, Vector3.ZERO, atan2(-along.x, -along.z))
	if mode != "drop":
		key("forward", true)
	if mode == "slide":
		key("slide", true)
	var r := {"end": "alive", "ticks": 0, "stood": 0, "went": 0.0, "on": ""}
	var last := at
	for i in roundi(seconds * 120.0):
		await tree.physics_frame
		r.ticks = i + 1
		if not p.alive:
			r.end = "dead: " + p.death_reason
			break
		var now := p.global_position
		if p.on_ground:
			r.stood = int(r.stood) + 1
			r.went = float(r.went) + Vector2(now.x - last.x, now.z - last.z).length()
			var g: Object = p.ground
			r.on = String((g as Node).name) if g is Node else "?"
		last = now
	release_keys()
	return r

## Meet the long side of such a box in the air: `sign_` picks the side, the
## feet `below` its top, moving in at `closing` m/s. `mode` as in `meet`
## ("none", "forward", "kick"). Returns end, ticks, fired, ledges, stood, and
## kick {up, away} for the first wall kick.
func wall(xf: Transform3D, box: AABB, sign_: float, below: float, mode: String, closing := 5.0, seconds := 2.5) -> Dictionary:
	var long_z := box.size.z >= box.size.x
	var side_l := Vector3(1, 0, 0) if long_z else Vector3(0, 0, 1)
	var half := (box.size.x if long_z else box.size.z) * 0.5
	var centre := box.get_center()
	var out := (xf.basis * side_l).normalized() * sign_
	var at := xf * (Vector3(centre.x, box.end.y - below, centre.z) + side_l * sign_ * (half + Player.RADIUS + START_CLEAR))
	var p := respawn(at, -out * closing, Vector3.ZERO, atan2(out.x, out.z))
	if mode == "forward":
		key("forward", true)
	var r := {"end": "alive", "ticks": 0, "fired": [], "ledges": 0, "stood": 0, "kick": {}, "touched": false}
	var pressed := false
	for i in roundi(seconds * 120.0):
		await tree.physics_frame
		r.ticks = i + 1
		if not p.alive:
			r.end = "dead: " + p.death_reason
			break
		var gap := (p.global_position - xf * centre).dot(out) - half - Player.RADIUS
		if gap <= NEAR and not bool(r.touched):
			r.touched = true
			if mode == "kick":
				key("jump", true)
				pressed = true
		elif pressed and (r.kick as Dictionary).is_empty() and not jumps.is_empty():
			r.kick = {"up": p.linear_velocity.y, "away": p.linear_velocity.dot(out), "how": jumps[0]}
			key("jump", false)
		if p.on_ground:
			r.stood = int(r.stood) + 1
	r.fired = jumps.duplicate()
	r.ledges = ledges
	release_keys()
	return r
