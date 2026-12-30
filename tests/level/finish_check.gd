## The finish is a line, not an object (level rule 8, the design notes):
## crossing the finish plane at any height finishes, and nothing at the
## finish is solid or deadly. The maintainer reached the end of 1-1 in build 2 and
## "died because the top of it blocked me instead of just letting me pass
## through".
##
## For a course (a level of the level system or a practice track), in the
## real game (main.tscn, scenery on) on the shipped movement preset:
##  - the sweep: the runner's capsule is laid at every place of a grid over
##    the finish plane and a few metres either side of it, across all the
##    lanes and from just above the ground to HIGH metres up, and must touch
##    nothing that stops or kills: no static piece, no deadly piece, no solid
##    hazard part, no trigger volume. Traffic is left out: a truck may drive
##    through the plane, and carry the runner through it;
##  - the flights: the runner is thrown through the plane, in the air, at
##    each of FLIGHT_HEIGHTS above the ground, at places across the full width
##    of the lanes that change from one height to the next. Every flight must
##    end the attempt as a finish, alive, having lost none of its speed along
##    the road (nothing stood in the way), with nothing having killed it.
##    The traffic is taken out of a flight's way (the runner passes through
##    vehicles, wrecks and loose cargo): a truck in the plane is the level's
##    traffic, not its finish;
##  - the look: the finish is a "FinishLine" of meshes with no part higher
##    than a light at its end, and no gate stands anywhere in the course.
## The ground is the road, or a platform lying on it through the finish (the
## practice track "b" ends on one); the ground may not step up within the
## slab, which would be a wall. The heights include those where the old gate
## had its beam (8 m to 11 m up, and 11.1 m on a practice track).
##
## The course files are spread over the suite lines level/test_finish_0 .. _3
## as the levels guard's are: a new level needs no new line.
extends "res://tests/level/bot_check.gd"

const FINISH_SLOTS := 4
## Feet above the ground at the plane, metres: just over the road (the road
## itself kills), a roof's height, a jump off a roof, the old gate's opening,
## its beam (levels: 8 m to 10.9 m; tracks: 10.8 m to 11.4 m), and far over it.
const FLIGHT_HEIGHTS := [0.5, 3.2, 6.0, 7.5, 8.5, 9.5, 10.5, 11.2, 14.0, 22.0, 40.0]
## The sweep's top, and its steps up, across and along.
const HIGH := 45.0
const STEP_UP := 0.6
const STEP_ACROSS := 0.6
const ALONG := [-3.0, -1.5, -0.5, 0.0, 0.5, 1.5, 3.0]
## A flight starts this far before the plane (a low one nearer, so that it
## need not start high), at this speed along the road, and falls all the way.
const FLIGHT_FROM := 7.0
const FLIGHT_FROM_LOW := 2.5
const LOW := 2.0
const FLIGHT_SPEED := 24.0
## The ground is looked for from this far above the road.
const GROUND_FROM := 2.5

## Every course: the level scripts (World 2's too, which the other sweeps leave
## to their own lines) and the practice tracks, in a fixed order.
static func courses() -> Array[String]:
	var out: Array[String] = []
	_levels("res://levels", out)
	out.sort()
	for id: String in Tracks.ALL:
		out.append("track:" + id)
	return out

static func _levels(folder: String, into: Array[String]) -> void:
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() == "gd":
			into.append(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		_levels(folder.path_join(d), into)

func check_finish_slot(slot: int) -> void:
	await process_frame
	var all := courses()
	var mine: Array[String] = []
	for i in all.size():
		if i % FINISH_SLOTS == slot:
			mine.append(all[i])
	print("courses found: %d; slot %d of %d checks %s on the %s preset" % [all.size(), slot, FINISH_SLOTS, mine, shipped_preset.preset])
	if slot == 0:
		ok(all.size() >= Tracks.ALL.size() + 1, "there are courses to check (%d)" % all.size())
	if mine.is_empty():
		ok(true, "no course falls in slot %d yet" % slot)
	for course: String in mine:
		await check_course(course)
	done()

func check_course(course: String) -> void:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	if course.begins_with("track:"):
		game.load_track(course.trim_prefix("track:"))
	else:
		game.load_level(course, "standard")
	var label := course.trim_prefix("res://levels/")
	for i in 4:
		await physics_frame
	var road: Road = game.road
	var finish := float(game.course.get("finish_s"))
	var left := road.lane_offset(0) - Road.LANE_WIDTH * 0.5
	var right := road.lane_offset(road.lanes - 1) + Road.LANE_WIDTH * 0.5
	_sweep(game, road, finish, left, right, label)
	_look(game, label)
	# Across the full width: both edges of the lanes, every lane's middle, the lines between.
	var places: Array[float] = [left + Player.RADIUS + 0.05, right - Player.RADIUS - 0.05]
	for lane in road.lanes:
		places.append(road.lane_offset(lane))
		if lane > 0:
			places.append(road.lane_offset(lane) - Road.LANE_WIDTH * 0.5)
	var bad: Array = []
	for i in FLIGHT_HEIGHTS.size():
		var why := await _flight(game, road, finish, float(FLIGHT_HEIGHTS[i]), places[i % places.size()])
		if why != "":
			bad.append(why)
	ok(bad.is_empty(), "%s: thrown through the finish plane at %d heights from %.1f to %.0f m, across the lanes, the runner finishes every time: %s" \
		% [label, FLIGHT_HEIGHTS.size(), float(FLIGHT_HEIGHTS[0]), float(FLIGHT_HEIGHTS[-1]), bad])
	game.queue_free()
	await physics_frame
	await physics_frame

## The finish looks like a line: meshes on the road and a light at each end, nothing over the road, no gate.
func _look(game: Game, label: String) -> void:
	var lines := game.find_children("FinishLine*", "Node3D", true, false)
	var top := 0.0
	var solid: Array = []
	for line: Node in lines:
		for part: Node in line.find_children("*", "", true, false):
			if part is CollisionObject3D or part is CollisionShape3D:
				solid.append(String(part.name))
			elif part is MeshInstance3D:
				var box := (part as MeshInstance3D).get_aabb()
				top = maxf(top, ((part as Node3D).transform * box).end.y)
	ok(not lines.is_empty() and solid.is_empty() and top <= Props.FINISH_LIGHT_HIGH + 0.01 and game.find_children("FinishGate*", "", true, false).is_empty(),
		"%s: the finish is a line on the road (%d band%s, its highest part %.1f m up, nothing solid in it: %s) and no gate stands in the course" \
		% [label, lines.size(), "" if lines.size() == 1 else "s", top, solid])

## How high the ground is over the road's own surface at a place: a platform lying on the road, else 0.
func _ground(road: Road, s: float, side: float) -> float:
	var base := road.frame(s, side).origin
	var ray := PhysicsRayQueryParameters3D.create(base + Vector3.UP * GROUND_FROM, base + Vector3.UP * 0.02, Layers.STATIC_SAFE | Layers.DEADLY)
	var hit := root.get_world_3d().direct_space_state.intersect_ray(ray)
	return 0.0 if hit.is_empty() else maxf(0.0, (hit.position as Vector3).y - base.y)

## Nothing that stops or kills in a slab around the plane.
func _sweep(game: Game, road: Road, finish: float, left: float, right: float, label: String) -> void:
	var space := root.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = Player.RADIUS
	shape.height = Player.HEIGHT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Layers.STATIC_SAFE | Layers.DEADLY | Layers.HAZARDS | Layers.TRIGGERS
	q.collide_with_areas = true
	if is_instance_valid(game.player):
		q.exclude = [game.player.get_rid()]
	var found := {}
	var places := 0
	var steps: Array = []
	var side := left + Player.RADIUS
	while side <= right - Player.RADIUS + 0.001:
		var before := -1.0
		for along: float in ALONG:
			var ground := _ground(road, finish + along, side)
			if before >= 0.0 and ground > before + 0.05 and steps.size() < 4:
				steps.append("%.2f m up at %+.1f m along, %.1f m from the middle" % [ground - before, along, side])
			before = ground
			var feet := ground + 0.3
			while feet <= HIGH:
				q.transform = road.frame(finish + along, side) * Transform3D(Basis(), Vector3(0.0, feet + Player.HEIGHT * 0.5, 0.0))
				places += 1
				for hit: Dictionary in space.intersect_shape(q, 8):
					var c := hit.collider as Node
					var key := "%s (%s)" % [game.get_path_to(c), _layer_names((c as CollisionObject3D).collision_layer)]
					if not found.has(key):
						found[key] = "first at %.1f m up, %.1f m from the middle, %+.1f m along" % [feet, side, along]
				feet += STEP_UP
		side += STEP_ACROSS
	ok(found.is_empty() and steps.is_empty(), "%s: nothing solid or deadly stands in the finish plane or within 3 m of it, over the lanes, from 0.3 m over the ground to %.0f m up (%d places), and the ground does not step up there: %s %s" \
		% [label, HIGH, places, found, steps])

static func _layer_names(layer: int) -> String:
	var names: Array = []
	for pair: Array in [[Layers.STATIC_SAFE, "solid"], [Layers.DEADLY, "deadly"], [Layers.HAZARDS, "hazard"], [Layers.TRIGGERS, "trigger"]]:
		if layer & int(pair[0]):
			names.append(pair[1])
	return "/".join(names)

## One flight. "" when it finished as it should, else what went wrong.
func _flight(game: Game, road: Road, finish: float, feet: float, side: float) -> String:
	game.restart_level()
	for i in 2:
		await physics_frame
	game.call("_begin")
	await physics_frame
	var player: Player = game.player
	var what := "%.1f m over the ground, %+.1f m across" % [feet, side]
	var deaths: Array = []
	player.died.connect(func(reason: String) -> void: deaths.append(reason))
	# Feet `feet` over the ground at the plane, falling all the way from a level start.
	var run_up := FLIGHT_FROM_LOW if feet < LOW else FLIGHT_FROM
	var from := finish - run_up
	var seconds := run_up / FLIGHT_SPEED
	var high := _ground(road, finish, side) + feet + 0.5 * float(Player.GRAVITY_FALLING) * seconds * seconds
	var start := road.frame(from, side).origin + Vector3.UP * (road.frame(finish, side).origin.y - road.frame(from, side).origin.y + high)
	var velocity := road.path.forward(from) * FLIGHT_SPEED
	# Traffic is not the finish: whatever truck, wreck or loose box is about cannot stop this runner.
	for body in game.find_children("*", "PhysicsBody3D", true, false):
		_ignore_traffic(body, player)
	# Traffic near the stripe streams in after the throw starts. Apply the
	# same exception once each new body's collision layers have been set.
	var on_spawn := func(node: Node) -> void:
		if node is PhysicsBody3D:
			node.ready.connect(_ignore_traffic.bind(node, player), CONNECT_ONE_SHOT)
	node_added.connect(on_spawn)
	# The game tracks the scene node before the next solver step. Move the node
	# as well as its physics body so the first speed sample uses the finish road.
	player.global_position = start
	player.linear_velocity = velocity
	game.player_s = from
	var slowest := INF
	var ticks := 0
	while game.state == Game.State.RUNNING and ticks < int(seconds * 120.0) + 90:
		await physics_frame
		ticks += 1
		# The physics body has moved before the course updates its cached player_s.
		# Measure this velocity in the road frame at the same physics position.
		var sample_s := road.track_s(player.global_position, from)
		if sample_s < finish:
			slowest = minf(slowest, player.linear_velocity.dot(road.path.forward(sample_s)))
	node_added.disconnect(on_spawn)
	if game.state != Game.State.FINISHED:
		return "%s: not a finish (%s%s; the runner got to %.1f m of %.1f m)" % [what, "dead: " + game.outcome if game.state == Game.State.DEAD else "still running",
			"" if deaths.is_empty() else ", " + str(deaths), game.player_s, finish]
	if not deaths.is_empty() or not player.alive:
		return "%s: finished, but something killed the runner (%s)" % [what, deaths]
	if slowest == INF:
		return "%s: no approach speed was measured before the plane" % what
	if slowest < FLIGHT_SPEED * 0.9:
		return "%s: finished, but something slowed the runner to %.1f m/s before the plane (thrown at %.0f)" % [what, slowest, FLIGHT_SPEED]
	return ""

## The thrown runner collides with no vehicle, wreck or loose cargo.
func _ignore_traffic(body: PhysicsBody3D, player: Player) -> void:
	if body != player and (body.collision_layer & Layers.VEHICLE_BODIES) != 0:
		player.add_collision_exception_with(body)
