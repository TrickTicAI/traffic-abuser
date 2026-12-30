## Oncoming traffic in the game: the bodies of a plan's oncoming vehicles
## (LevelOncoming), and the crashes they cause.
##
## A vehicle keeps to its road's direction: one that faces more than 60
## degrees away from it is a wreck (Vehicle._check_wreck), and a driver only
## sees leaders in its own traffic. So oncoming bodies drive on a road of
## their own: the level's driving line laid end to start, with the same lanes
## and no surface (their wheels rest on the level's road), and a traffic of
## their own. The plan's ruler stays the main road's:
##
##   distance along the main road = length - distance along the reversed one
##   metres right of the main line = -(metres right of the reversed one)
##   main lane L (1 at the left)   = reversed lane (lanes - L), 0 at its left
##
## LevelRun asks this node for everything about a body marked "oncoming":
## materialise, read (place and speed back into the plan), drive (the plan's
## orders), remove, place_of. It also plays the crashes: the truck that
## misses its cones flashes its headlights and sounds its horn, swings into
## your lane, and meets what the plan says it meets; the broadside truck is
## taken off its wheels at the place it turns and moved on the plan's authored
## slide until it stands across the road.
class_name LevelOncomingRun
extends Node3D

const FLASH_HZ := 5.0
const NEAR_MISS_SIDE := 3.2        # metres to the side of a passing oncoming vehicle that still counts
const NEAR_MISS_ALONG := 1.5
const CRUNCH_KEEP := 0.25          # how much of its speed a body keeps into a head-on the plan has called
const CRUNCH_SPIN := 0.5

var run: LevelRun
var road: Road
var traffic: Traffic
var length := 0.0
## The broadside truck while (and after) it slides: moved by this node, not by its driver.
var _slider: Vehicle = null
var _slider_id := ""
var _lamps := {}                   # plan vehicle id -> the flashing headlights node
var _done := {}                    # "what|id" -> true: things done once per attempt

## True when a plan has anything that drives the other way.
static func wanted(plan: LevelPlan) -> bool:
	for f: Dictionary in plan.flows:
		if LevelOncoming.is_flow(f):
			return true
	for h: Dictionary in plan.hazards:
		if String(h.type) == "broadside":
			return true
	return false

static func make(p_run: LevelRun) -> LevelOncomingRun:
	if not wanted(p_run.plan):
		return null
	var o := LevelOncomingRun.new()
	o.name = "Oncoming"
	o.run = p_run
	p_run.add_child(o)
	o._build_road()
	return o

## The main line laid end to start: the same pieces in reverse, each turning and climbing the other way.
func _build_road() -> void:
	var main := run.road.path
	length = main.length
	var spec: Array = []
	var pieces: Array = run.def.data.road.pieces
	for i in range(pieces.size() - 1, -1, -1):
		var p: Dictionary = (pieces[i] as Dictionary).duplicate()
		if p.has("arc"):
			p.arc = -float(p.arc)
		if p.has("rise"):
			p.rise = -float(p.rise)
		spec.append(p)
	var path := RoadPath.new(main.point(length), rad_to_deg(main.heading(length)) + 180.0, spec, "oncoming")
	road = Road.new()
	road.name = "Road_oncoming"
	add_child(road)
	# No surface of its own (setup() would lay one): only the line and the lanes.
	road.path = path
	road.lanes = run.road.lanes
	road.gaps = []
	road.from_s = length - run.road.to_s
	road.to_s = length - run.road.from_s

## A new attempt: a new traffic, nothing sliding, nothing flashing.
func place(at: float) -> void:
	if traffic != null:
		traffic.clear()
		traffic.queue_free()
	traffic = Traffic.new()
	traffic.name = "Traffic_oncoming"
	add_child(traffic)
	traffic.setup(road)
	traffic.rails_beyond = LevelRun.RAILS_BEYOND
	traffic.focus_s = length - at
	_slider = null
	_slider_id = ""
	_lamps.clear()
	_done.clear()

func focus(player_s: float) -> void:
	if traffic != null:
		traffic.focus_s = length - player_s

func lane_of(main_lane: int) -> int:
	return clampi(road.lanes - main_lane, 0, road.lanes - 1)

# ---- what LevelRun asks ----------------------------------------------------------------------

func materialise(v: Dictionary) -> Vehicle:
	var kind := String(v.kind)
	var model := String(LevelCatalog.VEHICLES[kind].get("model", kind))
	var lane := lane_of(run.def.lane_at(float(v.side)))
	var body := traffic.spawn(model, lane, length - float(v.s), absf(float(v.v)))
	body.set_meta("oncoming", true)
	if absf(-float(v.side) - road.lane_offset(lane)) > 0.05:
		# Between lanes (it is crossing): still part of the spawn.
		body.lane_offset = -float(v.side)
		body.lane_target = -float(v.side)
		body.side = -float(v.side)
		body.global_transform = road.frame(length - float(v.s), -float(v.side))
		body.linear_velocity = -body.global_transform.basis.z * absf(float(v.v))
		body.reset_physics_interpolation()
	return body

## A held body's place and speed, in the plan's terms.
func read(v: Dictionary, body: Vehicle) -> void:
	if body == _slider:
		return                  # the plan moves it
	v.s = length - body.s
	v.side = -body.side
	v.v = -body.speed

## The plan's orders for one oncoming body, once a plan step.
func drive(v: Dictionary, body: Vehicle) -> void:
	var vid := String(v.id)
	if v.has("slide") and (v.slide as Dictionary).has("t0"):
		_take_slider(v, body)
		return
	body.cruise_speed = absf(float(v.cruise))
	# A truck that will leave its lane, or has: its headlights flash and its horn
	# sounds for the warning, and it stays on its wheels.
	if v.has("horn_from") and run.plan_time >= float(v.horn_from) - 0.001:
		body.hazard = true
		if _once("horn", vid):
			_headlights(vid, body)
			_sound("horn", body)
			body.set_meta("doomed", float(v.horn_until) + 1.0)     # for the bot: nothing to stand on
	if v.has("crossed"):
		var c: Dictionary = v.cross
		if _once("cross", vid):
			body.lane = lane_of(int(c.to))
			body.pull_over(-run.plan.lane_offset(float(int(c.to))), float(c.rate))
			_sound("tyre_squeal", body)
	if bool(v.wreck) and not body.is_wreck:
		body.wreck("event")

func remove(body: Vehicle) -> void:
	if body == _slider:
		_slider = null
		if is_instance_valid(body):
			body.queue_free()
		return
	traffic.remove(body)

func place_of(body: Vehicle) -> Vector2:
	if body == _slider:
		var s := run.road.track_s(body.global_position, run.finish_s)
		return Vector2(s, run.road.side_at(body.global_position, s))
	return Vector2(length - body.s, -body.side)

# ---- once a plan step, after the bodies have their orders -----------------------------------------

## The plan has called a head-on: both bodies are wrecks, and meet at a
## fraction of their speed (the plan stops them where they stand; two rigid
## bodies meeting at 35 m/s would be thrown across every lane).
func after_step() -> void:
	for v: Dictionary in run.sim.vehicles:
		if not v.has("hit_t") or not _once("crunch", String(v.id)):
			continue
		var body := run.body_of(String(v.id))
		if body == null:
			continue
		if not body.is_wreck:
			body.wreck("crash")
		body.linear_velocity = body.linear_velocity * CRUNCH_KEEP
		body.angular_velocity = Vector3(0.0, CRUNCH_SPIN * (1.0 if v.has("on") else -1.0), 0.0)
		body.linear_damp = 1.2
		body.angular_damp = 2.0
		if _lamps.has(String(v.id)) and is_instance_valid(_lamps[String(v.id)]):
			(_lamps[String(v.id)] as Node3D).queue_free()
			_lamps.erase(String(v.id))
		if not body.has_node("HazardLights"):
			run._hazard_lights(body, INF)      # both wrecks flash from the crash on: seen from well back

# ---- every tick ---------------------------------------------------------------------------------

func advance(player: Player, _dt: float) -> void:
	var on := SignalPalette.blink(run.clock, FLASH_HZ)
	for vid: String in _lamps.keys():
		var lamp: Variant = _lamps[vid]
		if not is_instance_valid(lamp):
			_lamps.erase(vid)
		else:
			(lamp as Node3D).visible = on
	_slide()
	_near_miss(player)

## The broadside truck is taken off its wheels where it turns.
func _take_slider(v: Dictionary, body: Vehicle) -> void:
	if _slider == body:
		if v.has("settled") and _once("settled", String(v.id)):
			_pose_slider(1.0)
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			if not body.is_wreck:
				body.wreck("event")
			# From here the plan's slabs are what is stood on (LevelFixture): one body
			# under the runner's feet, lined up with the road, for the game and the bot.
			body.collision_layer = 0
			body.collision_mask = 0
		return
	_slider = body
	_slider_id = String(v.id)
	traffic.vehicles.erase(body)          # no driver any more; it stays this traffic's child
	body.leader = null
	body.on_rails = false
	body.hazard = true
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	if not body.has_node("HazardLights"):
		run._hazard_lights(body, INF)      # its side lit as it comes across
	_sound("tyre_squeal", body)

func _slide() -> void:
	if _slider == null or not is_instance_valid(_slider) or run.sim == null:
		return
	var v := run.sim.find(_slider_id)
	if v.is_empty() or v.has("settled"):
		return
	var sl: Dictionary = v.slide
	_pose_slider(clampf((run.clock - float(sl.t0)) / maxf(float(sl.time), 0.1), 0.0, 1.0))

## Put the sliding truck where the plan's slide has it `u` of the way through:
## facing down the road at 0, square across it with its cab to the right at 1.
func _pose_slider(u: float) -> void:
	var v := run.sim.find(_slider_id)
	if v.is_empty():
		return
	var pose := LevelOncoming.slide_pose(v.slide, u)
	var xf := run.road.frame(pose.x, pose.y)
	xf.basis = xf.basis * Basis(Vector3.UP, PI + pose.z * PI * 0.5)
	# What stands on it or is hit by it reads its speed from the body.
	_slider.linear_velocity = (xf.origin - _slider.global_position) / (Engine.time_scale / float(Engine.physics_ticks_per_second)) if u < 1.0 else Vector3.ZERO
	_slider.global_transform = xf

## An oncoming vehicle passing close beside the runner pays a near miss, once each.
func _near_miss(player: Player) -> void:
	if player == null or not is_instance_valid(player) or not player.alive or run.score == null:
		return
	var at := Vector2(run.player_s, run.road.side_at(player.global_position, run.player_s))
	for vid: String in run.bodies.keys():
		var body := run.body_of(vid)
		if body == null or not body.has_meta("oncoming") or body.is_wreck or body == player.ground or _done.has("miss|" + vid):
			continue
		var p := place_of(body)
		if absf(p.x - at.x) <= body.half_length + NEAR_MISS_ALONG and absf(p.y - at.y) <= NEAR_MISS_SIDE:
			_done["miss|" + vid] = true
			run.score.near_miss("oncoming:" + vid)

# ---- looks and sound ----------------------------------------------------------------------------

func _once(what: String, vid: String) -> bool:
	if _done.has(what + "|" + vid):
		return false
	_done[what + "|" + vid] = true
	return true

## Full-beam headlights that flash: two white lamps on the nose and a light thrown down the road.
func _headlights(vid: String, body: Vehicle) -> void:
	var node := Node3D.new()
	node.name = "Headlights"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 1.0, 0.9)
	mat.emission_energy_multiplier = 12.0
	var box := body.hull.aabb
	for x: float in [-1.0, 1.0]:
		var lamp := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.7, 0.45, 0.2)
		lamp.mesh = mesh
		lamp.material_override = mat
		lamp.position = Vector3(box.get_center().x + x * (box.size.x * 0.5 - 0.45), box.position.y + 1.1, box.position.z - 0.1)
		node.add_child(lamp)
	var beam := SpotLight3D.new()
	beam.light_color = Color(1.0, 1.0, 0.9)
	beam.light_energy = 12.0
	beam.spot_range = 70.0
	beam.spot_angle = 28.0
	beam.position = Vector3(0.0, box.position.y + 1.4, box.position.z - 0.3)
	node.add_child(beam)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 1.0, 0.9)
	glow.omni_range = 16.0
	glow.light_energy = 4.0
	glow.position = Vector3(0.0, box.position.y + 2.0, box.position.z - 1.5)
	node.add_child(glow)
	body.add_child(node)
	_lamps[vid] = node

func _sound(id: String, body: Vehicle) -> void:
	var game: Variant = run.get("_game")
	if not game is Object or not is_instance_valid(game):
		return
	var feel: Variant = (game as Object).get("feel")
	if not feel is Object:
		return
	var audio: Variant = (feel as Object).get("audio")
	if audio is Object and (audio as Object).has_method("play"):
		(audio as Object).call("play", id, {"follow": body, "owner": body})
