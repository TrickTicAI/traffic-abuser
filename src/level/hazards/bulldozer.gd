## Bulldozer in the game: one bulldozer per lane of the hazard,
## posed on the plan clock from LevelBulldozer (hazards/bulldozer_plan.gd), the
## plan side. Fired, it stands blade first at `at` for the warning: headlights
## on, the amber beacon and the lit blade flashing, a chevron mark lit on the
## road ahead of it in its lane, its horn sounding once. Then it drives head-on
## down its lane. Touching it while it drives kills ("crushed"); during the
## warning a close pass is a near miss.
##
## The vehicles it shoves are held on the plan's path (LevelBulldozer.pose):
## this node freezes each one's body (kinematic) when its shove starts and
## moves it every physics tick, so its rider is carried by the body's own
## velocity and nothing depends on a free collision. An aside shove ends as a
## wreck standing in the next lane (still frozen); an off shove is let go past
## the paved edge and falls (LevelRun keeps it falling: the hold's
## "swerve_off" mark, LevelHold.run_keeps_going). A rider on a vehicle that
## rammed the blade is thrown.
##
## The look is hz_bulldozer.glb (design notes; contract
## w1/hazard-models-road): node "Dozer_<lane>" has its origin at the middle of
## the blade's face on the road, -Z up the road into the bulldozer, +Z toward
## the traffic it meets, +X to the right. Its "Model" child holds the model,
## shifted back by its blade face (LevelBulldozer.MODEL_FRONT); the model's
## light_blade_strip and light_beacon flash as the warning, light_head_l/r
## stay lit. Without the model, stand-in boxes of the same size and names.
## "Lamps" holds the beam and glow; "Mark" the road chevrons.
extends Hazard

const D := preload("res://src/level/hazards/bulldozer_plan.gd")
const PAINT := Color(0.95, 0.66, 0.06)
const DARK := Color(0.12, 0.12, 0.13)
const STEEL := Color(0.38, 0.39, 0.42)
const HEAD := Color(1.0, 1.0, 0.92)
const MARK_LEN := 36.0
const MARK_EVERY := 6.0
## Rider of a body that rammed the blade: the throw (m/s up the road, up).
const THROW_ALONG := 5.0
const THROW_UP := 7.0

## {lane, side, node (Dozer_<lane>)}
var dozers: Array = []
var _horned := NAN
## Bodies this hazard holds on a shove's path, by plan id.
var _held := {}

func _build() -> void:
	for l: Variant in data.lanes:
		var lane := int(l)
		var node := _make_dozer("Dozer_%d" % lane)
		var guards: Array[StaticBody3D] = []
		for bounds in _boxes():
			var shape := BoxShape3D.new()
			shape.size = bounds.size
			guards.append(passive_body(node, shape, bounds.get_center()))
		dozers.append({"lane": lane, "side": run.def.lane_offset(float(lane)), "node": node, "guards": guards})
	_pose()

func _make_dozer(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	add_child(root)
	var look := Node3D.new()
	look.name = "Model"
	look.position.z = -D.MODEL_FRONT
	root.add_child(look)
	var art := model("hz_bulldozer")
	if art != null:
		look.add_child(art)
		for part: String in ["light_blade_strip", "light_beacon"]:
			var mi := art.find_child(part, true, false) as MeshInstance3D
			if mi != null:
				mi.set_meta("color", LAMP_AMBER)
				mi.material_override = lamp_material(LAMP_AMBER, false)
				_lamps.append(mi)
	else:
		_stand_in(look)
	var lamps := Node3D.new()
	lamps.name = "Lamps"
	root.add_child(lamps)
	var beam := SpotLight3D.new()
	beam.name = "Beam"
	beam.light_color = HEAD
	beam.light_energy = 10.0
	beam.spot_range = 60.0
	beam.spot_angle = 30.0
	beam.rotation.y = PI          # it shines along +Z, at the traffic
	beam.position = Vector3(0.0, 3.2, -D.MODEL_FRONT + 0.2)
	lamps.add_child(beam)
	glow(lamps, Vector3(0.0, D.HEIGHT + 1.0, -1.0), LAMP_AMBER, 18.0)
	var mark := Node3D.new()
	mark.name = "Mark"
	root.add_child(mark)
	var z := 3.0
	while z <= MARK_LEN:
		for sgn: float in [-1.0, 1.0]:
			var bar := light_bar(mark, Vector3(sgn * 0.75, 0.03, z), Vector3(1.6, 0.04, 0.35), LAMP_RED)
			bar.rotation.y = sgn * deg_to_rad(35.0)
		z += MARK_EVERY
	return root

## Plain boxes at the model's size and with its lamp names, in the model's
## frame (root on the road, blade face at +Z MODEL_FRONT).
func _stand_in(look: Node3D) -> void:
	var f := D.MODEL_FRONT
	var paint := flat_material(PAINT)
	var dark := flat_material(DARK)
	var steel := flat_material(STEEL)
	box(look, Vector3(D.WIDTH, D.BLADE_HEIGHT - 0.1, D.BLADE_DEPTH), Vector3(0.0, (D.BLADE_HEIGHT - 0.1) * 0.5, f - D.BLADE_DEPTH * 0.5), steel).name = "body_blade_steel"
	box(look, Vector3(3.0, 1.4, 4.5), Vector3(0.0, 0.7, -0.6), dark).name = "body_track_faces"
	box(look, Vector3(D.BODY_WIDTH, 2.1, D.LENGTH - D.BLADE_DEPTH - 0.2), Vector3(0.0, 2.5, f - D.LENGTH * 0.5 - 0.5), paint).name = "body_safety_enamel"
	box(look, Vector3(1.94, 0.8, 2.0), Vector3(0.0, 2.8, -1.37), flat_material(DARK, 0.0)).name = "body_harbour_glass"
	light_bar(look, Vector3(0.0, 1.95, f - 0.37), Vector3(3.3, 0.09, 0.13), LAMP_AMBER).name = "light_blade_strip"
	lamp(look, Vector3(-0.67, 3.67, -1.97), 0.25, LAMP_AMBER).name = "light_beacon"
	var head := flat_material(HEAD, 8.0)
	box(look, Vector3(0.42, 0.19, 0.06), Vector3(-0.79, 3.23, -0.34), head).name = "light_head_l"
	box(look, Vector3(0.42, 0.19, 0.06), Vector3(0.79, 3.23, -0.34), head).name = "light_head_r"

func _reset() -> void:
	_horned = NAN
	_held.clear()

func _tf() -> float:
	return LevelBulldozer.fired_at(run.sim, data) if run.sim != null else NAN

func _pose() -> void:
	if run == null:
		return
	var tf := _tf()
	var b := LevelBulldozer.blade_at(data, tf, run.hazard_clock)
	for d: Dictionary in dozers:
		var node: Node3D = d.node
		node.visible = not is_nan(b)
		for guard: StaticBody3D in d.guards:
			guard.collision_layer = Layers.RUNNER_ONLY if node.visible and state == "warn" else 0
		if not is_nan(b) and node.is_inside_tree():
			node.global_transform = run.road.frame(b, float(d.side))

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	var tf := _tf()
	if state == "warn" and not is_nan(tf) and _horned != tf:
		_horned = tf
		_sound("horn")
	_hold_shoved(player)

func _warning(_player: Player) -> bool:
	return state == "warn" or state == "active"

static func _boxes() -> Array[AABB]:
	return [AABB(Vector3(-D.WIDTH * 0.5, 0.0, -D.BLADE_DEPTH), Vector3(D.WIDTH, D.BLADE_HEIGHT, D.BLADE_DEPTH)),
		AABB(Vector3(-D.BODY_WIDTH * 0.5, 0.0, -D.LENGTH), Vector3(D.BODY_WIDTH, D.BODY_HEIGHT, D.LENGTH - D.BLADE_DEPTH))]

## Kill (while it drives) or a close pass (while it stands lit): blade, body, cab.
func volumes() -> Array:
	if state != "warn" and state != "active":
		return []
	var effect := "kill" if state == "active" else "near"
	var out: Array = []
	for d: Dictionary in dozers:
		var node: Node3D = d.node
		if not node.visible:
			continue
		var xf := node.global_transform
		for bx in _boxes():
			out.append({"xform": xf, "box": bx, "effect": effect, "reason": "crushed", "key": "dz%d" % int(d.lane)})
	return out

## In road coordinates (side, height, distance along the road), from the plan.
func kill_boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	if state != "active":
		return out
	var b := LevelBulldozer.blade_at(data, _tf(), run.hazard_clock)
	if is_nan(b):
		return out
	for d: Dictionary in dozers:
		out.append(AABB(Vector3(float(d.side) - LevelBulldozer.WIDTH * 0.5, 0.0, b), Vector3(LevelBulldozer.WIDTH, LevelBulldozer.HEIGHT, LevelBulldozer.LENGTH)))
	return out

# ---- the vehicles it shoves ---------------------------------------------------------------------

func _hold_shoved(player: Player) -> void:
	if run.sim == null:
		return
	var live := {}
	var tick := Engine.time_scale / float(Engine.physics_ticks_per_second)
	for v: Dictionary in run.sim.vehicles:
		if not v.has(LevelBulldozer.KEY):
			continue
		var st: Dictionary = v[LevelBulldozer.KEY]
		if String(st.hz) != id:
			continue
		var vid := String(v.id)
		live[vid] = true
		var body := run.body_of(vid)
		if body == null:
			continue
		if not _held.has(vid):
			_take(body, st, player)
		_held[vid] = body
		if st.has("done"):
			if not body.is_wreck:
				body.wreck("bulldozer")
			body.linear_velocity = Vector3.ZERO
			continue
		var p := LevelBulldozer.pose(data, st, run.hazard_clock)
		var q := LevelBulldozer.pose(data, st, run.hazard_clock - tick)
		var xf := run.road.frame(p.x, p.y)
		xf.basis = xf.basis * Basis(Vector3.UP, -float(st.dir) * deg_to_rad(LevelBulldozer.TURN_DEG) * p.z)
		body.linear_velocity = (xf.origin - body.global_position) / tick
		body.angular_velocity = Vector3.ZERO
		body.global_transform = xf
		body.s = p.x
		body.side = p.y
		body.speed = (p.x - q.x) / tick
	# Shoved off: the plan let it go past the edge, so does the body.
	for vid: String in _held.keys():
		if live.has(vid):
			continue
		var body: Variant = _held[vid]
		_held.erase(vid)
		if is_instance_valid(body) and (body as Vehicle).freeze:
			_drop(body as Vehicle)

func _take(body: Vehicle, st: Dictionary, player: Player) -> void:
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	body.sliding = true           # leads nobody (Traffic), and is not judged a wreck while held
	body.hazard = true
	body.leader = null
	body.on_rails = false
	body.set_meta("plan_shove", id)
	if String(st.mode) == "off":
		body.set_meta("hold_move", "swerve_off")      # LevelRun lets it fall once the plan is done with it
		LevelHold._through_dressing(run, body)
	if not body.has_node("HazardLights"):
		run._hazard_lights(body, INF)
	var audio := Audio.shared()
	if audio != null:
		audio.play("crash_medium" if bool(st.rammed) else "tyre_squeal", {"follow": body, "owner": body})
	if bool(st.rammed) and player != null and is_instance_valid(player) and player.alive and player.on_ground and player.ground == body:
		player.throw(run.road.path.forward(body.s) * THROW_ALONG + Vector3.UP * THROW_UP, self)
		owner_hazards.struck.emit(id, "throw")

func _drop(body: Vehicle) -> void:
	var dir := signf(body.side)
	body.freeze = false
	body.wreck("bulldozer")
	body.linear_velocity = run.road.path.right(body.s) * dir * LevelBulldozer.SHOVE_RATE + Vector3.DOWN
	body.angular_velocity = run.road.path.forward(body.s) * dir * 0.8

func _sound(what: String) -> void:
	var audio := Audio.shared()
	if audio != null and not dozers.is_empty():
		audio.play(what, {"follow": dozers[0].node, "owner": self})

# ---- the bot ------------------------------------------------------------------------------------

## Each bulldozer on the road as an entry like BotWorld.cars that the bot flies
## round and never lands on (LevelRoadHazards.bot_cars).
func bot_cars(world: BotWorld) -> Array:
	var out: Array = []
	if state != "warn" and state != "active":
		return out
	var tf := _tf()
	var b := LevelBulldozer.blade_at(data, tf, run.hazard_clock)
	if is_nan(b):
		return out
	var vel := Vector2(LevelBulldozer.blade_speed(data, tf, run.hazard_clock), 0.0)
	var half := LevelBulldozer.LENGTH * 0.5
	for d: Dictionary in dozers:
		var s := b + half
		var top := world.road.path.point(s).y + LevelBulldozer.HEIGHT
		var cid := "hz:%s.%d" % [id, int(d.lane)]
		var lo := float(d.side) - LevelBulldozer.WIDTH * 0.5
		var hi := float(d.side) + LevelBulldozer.WIDTH * 0.5
		var spot := {"id": cid, "i": 0, "name": "body", "a0": b, "a1": b + LevelBulldozer.LENGTH, "b0": lo, "b1": hi,
			"sc": s, "yc": top, "slope": 0.0, "vy": 0.0, "vel": vel, "top": top}
		out.append({"id": cid, "body": null, "kind": "bulldozer", "static": true, "ground": self,
			"shapes": {"spots": [], "reach": [[0]]}, "s": s, "d": float(d.side), "vel": vel, "vy": 0.0, "half": half,
			"wreck": true, "leaving": true, "exit_at": INF, "doom_in": 0.0, "caution": true, "flying": false, "changing": false,
			"short_at": INF, "spots": [spot], "fixture": true, "go_in": INF, "go_accel": 3.0})
	return out
