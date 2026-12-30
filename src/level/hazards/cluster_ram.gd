## The cluster ram in the game: posed on the plan clock from
## LevelRam (hazards/ram_plan.gd). Fired, it is there beside the cluster with
## its face strip and beacons flashing and its horn sounding once, keeping
## pace; then it pushes. The cluster's bodies are held on the plan's path
## from the fire (frozen kinematic, moved every physics tick, so a rider is
## carried by the body's own velocity and nothing depends on a free collision).
## An aside push lets them go in the new lane at the plan's speed, back to the
## traffic; an off push lets them go past the paved edge to fall (LevelRun's
## "swerve_off" mark keeps them falling). Touching the ram while it pushes
## kills ("crushed"); while it keeps pace a close pass is a near miss.
##
## The look (contract w1/hazard-models-road): node "Ram" has its origin on the
## road under the middle of the face that pushes, +Z the way it pushes (across
## the road), +X along the road, Y up. Tile six-metre modules to fit.
extends Hazard

const R := preload("res://src/level/hazards/ram_plan.gd")
const MODULE := 6.0

var ram: Node3D
var _guard: StaticBody3D
var _look: Node3D
var _horned := NAN
var _held := {}

func _build() -> void:
	ram = Node3D.new()
	ram.name = "Ram"
	add_child(ram)
	_look = Node3D.new()
	_look.name = "Model"
	ram.add_child(_look)
	_guard = passive_body(ram, BoxShape3D.new(), Vector3(0.0, R.HEIGHT * 0.5, -R.DEPTH * 0.5))
	_fit_modules(MODULE)
	glow(ram, Vector3(0.0, R.HEIGHT + 1.0, -R.DEPTH * 0.5), LAMP_AMBER, 16.0)
	_pose()

func _fit_modules(length: float) -> void:
	var count := maxi(1, roundi(length / MODULE))
	if _look.get_child_count() == count:
		return
	_lamp_state = -1
	_lamps.clear()
	for child in _look.get_children():
		child.free()
	for i in count:
		var art := model("hz_ram")
		_look.add_child(art)
		art.position.x = (float(i) + 0.5) / count - 0.5
		art.scale.x = 1.0 / (MODULE * count)
		for part: String in ["light_face_strip", "light_beacon_l", "light_beacon_r"]:
			var mi := art.find_child(part, true, false) as MeshInstance3D
			mi.set_meta("color", LAMP_AMBER)
			mi.material_override = lamp_material(LAMP_AMBER, false)
			_lamps.append(mi)

func _reset() -> void:
	_horned = NAN
	_held.clear()

func _state() -> Dictionary:
	if run == null or run.sim == null:
		return {}
	var st: Dictionary = run.sim.hazard_switch(id).get(R.STATE, {})
	return {} if st.has("none") else st

func _pose() -> void:
	if ram == null:
		return
	var st := _state()
	var ht := run.hazard_clock if run != null else 0.0
	var shown := not st.is_empty() and ht <= float(st.t_end) + R.LEAVE
	ram.visible = shown
	_guard.collision_layer = Layers.RUNNER_ONLY if shown and state == "warn" else 0
	if not shown or not ram.is_inside_tree():
		return
	var r := R.ram_at(data, st, ht)
	var dir := float(st.dir)
	var face := run.road.frame(float(r.s) + float(r.len) * 0.5, float(r.side) + dir * R.DEPTH * 0.5)
	var y := face.basis.y
	var z := face.basis.x * dir                 # it pushes across the road
	var x := y.cross(z)
	face.basis = Basis(x, y, z)
	ram.global_transform = face
	_fit_modules(float(r.len))
	_look.scale = Vector3(float(r.len), 1.0, 1.0)
	var shape := (_guard.get_child(0) as CollisionShape3D).shape as BoxShape3D
	if not is_equal_approx(shape.size.x, float(r.len)):
		shape.size = Vector3(float(r.len), R.HEIGHT, R.DEPTH)

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	var st := _state()
	if not st.is_empty() and _horned != float(st.tf):
		_horned = float(st.tf)
		var audio := Audio.shared()
		if audio != null:
			audio.play("horn", {"follow": ram, "owner": self})
	_hold(st)

func _warning(_player: Player) -> bool:
	return (state == "warn" or state == "active") and ram != null and ram.visible

func volumes() -> Array:
	if ram == null or not ram.visible or (state != "warn" and state != "active"):
		return []
	var st := _state()
	var length := float(st.get("len", 1.0))
	var effect := "kill" if state == "active" else "near"
	return [{"xform": ram.global_transform, "box": AABB(Vector3(-length * 0.5, 0.0, -R.DEPTH), Vector3(length, R.HEIGHT, R.DEPTH)),
		"effect": effect, "reason": "crushed", "key": "ram"}]

# ---- the cluster it pushes ----------------------------------------------------------------------

func _hold(st: Dictionary) -> void:
	if run.sim == null or st.is_empty():
		return
	var ht := run.hazard_clock
	var tick := Engine.time_scale / float(Engine.physics_ticks_per_second)
	var live := {}
	for v: Dictionary in run.sim.vehicles:
		if not v.has(R.KEY) or String(v[R.KEY].hz) != id:
			continue
		var vid := String(v.id)
		var lk: Dictionary = v[R.KEY]
		var body := run.body_of(vid)
		if body == null:
			continue
		if lk.has("done"):
			if _held.has(vid):
				_release(body, float(st.u), int(st.to_lane))
				_held.erase(vid)
			continue
		live[vid] = true
		if not _held.has(vid):
			_take(body, lk)
			_held[vid] = body
		var s := float(lk.s0) + float(st.u) * (ht - float(st.ht0))
		var side := float(lk.side0) + float(st.dir) * R.pushed(data, st, ht)
		var xf := run.road.frame(s, side)
		body.linear_velocity = (xf.origin - body.global_position) / tick
		body.angular_velocity = Vector3.ZERO
		body.global_transform = xf
		body.s = s
		body.side = side
		body.speed = float(st.u)
	for vid: String in _held.keys():
		if live.has(vid):
			continue
		var b: Variant = _held[vid]
		_held.erase(vid)
		if is_instance_valid(b) and (b as Vehicle).freeze:
			_drop(b as Vehicle, float(st.dir))

func _take(body: Vehicle, lk: Dictionary) -> void:
	body.set_meta("ram_rails", body.on_rails)
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	body.sliding = true
	body.hazard = true
	body.leader = null
	body.on_rails = false
	if String(lk.mode) == "off":
		body.set_meta("hold_move", "swerve_off")
		LevelHold._through_dressing(run, body)
	if not body.has_node("HazardLights"):
		run._hazard_lights(body, INF)

## Aside: back to the traffic in its new lane, at the ram's pace.
func _release(body: Vehicle, u: float, lane: int) -> void:
	body.change_lane(lane - 1)
	body.lane_offset = body.lane_target           # its driver's line is the new lane already: no drift back across
	body.freeze = false
	body.sliding = false
	body.hazard = false
	body.on_rails = bool(body.get_meta("ram_rails", body.on_rails))
	body.linear_velocity = run.road.path.forward(body.s) * u
	body.angular_velocity = Vector3.ZERO

func _drop(body: Vehicle, dir: float) -> void:
	body.freeze = false
	body.wreck("cluster ram")
	body.linear_velocity = run.road.path.right(body.s) * dir * R.push_rate(data) + run.road.path.forward(body.s) * body.speed + Vector3.DOWN
	body.angular_velocity = run.road.path.forward(body.s) * dir * 0.8

# ---- the bot ------------------------------------------------------------------------------------

func bot_cars(world: BotWorld) -> Array:
	var out: Array = []
	if ram == null or not ram.visible:
		return out
	var st := _state()
	var r := R.ram_at(data, st, run.hazard_clock)
	var vel := Vector2(float(r.vs), float(st.dir) * (R.push_rate(data) if state == "active" and R.pushed(data, st, run.hazard_clock) < float(st.total) else 0.0))
	var half := float(r.len) * 0.5
	var s := float(r.s) + half
	var top := world.road.path.point(s).y + R.HEIGHT
	var cid := "hz:%s" % id
	var spot := {"id": cid, "i": 0, "name": "body", "a0": float(r.s), "a1": float(r.s) + float(r.len), "b0": float(r.side) - R.DEPTH * 0.5, "b1": float(r.side) + R.DEPTH * 0.5,
		"sc": s, "yc": top, "slope": 0.0, "vy": 0.0, "vel": vel, "top": top}
	out.append({"id": cid, "body": null, "kind": "ram", "static": true, "ground": self,
		"shapes": {"spots": [], "reach": [[0]]}, "s": s, "d": float(r.side), "vel": vel, "vy": 0.0, "half": half,
		"wreck": true, "leaving": true, "exit_at": INF, "doom_in": 0.0, "caution": true, "flying": false, "changing": false,
		"short_at": INF, "spots": [spot], "fixture": true, "go_in": INF, "go_accel": 3.0})
	return out
