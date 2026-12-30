## The spillway leaf (hazard type `spillway_leaf`, level 2-8 Dam Run): the
## game's side of LevelLeaf. One hinged span of road across the hazard's
## lanes, hinged at `at`, over a gap in the road (LevelRun.build leaves it
## open: LevelLeaf.road_gaps). Its body is frozen and kinematic, turned every
## tick to the plan's angle on the hazards' clock, so a runner standing on it
## takes the deck point's own velocity from the physics like on any moving
## roof, and keeps it when the leaf stops dead at the top: that is the launch.
## Nothing in the player is special-cased. Trucks drive over it while it is
## down (the wheels rest on safe statics); the plan's stop line keeps them off
## it while it moves.
##
## The look: assets/models/w2_leaf.glb when it exists (origin on the hinge,
## deck 16 m toward -z with its top at y 0; the ROOT turns 0..30 degrees about
## x; `light_pad`, `light_edge`, `light_beacon_l/_r`), with the pier behind it
## (w2_pier, 60 m toward -z ending at the hinge: `light_stop_l/_r`,
## `light_go_l/_r`, `light_strip_l/_r`, `light_beacon_l/_r`). Without the
## files: an orange grating slab with a striped launch pad and red/green lamp
## posts. The pier is concrete road: the runner dies touching it as on any road.
##
## Lamps: green while the line is green; red with the bells, through the
## rise and until the leaf is down; the leaf's edge and beacons flash red from
## the bells until it is down. Sounds: the bells (hazard_warn), the rise
## (ramp_rumble) and the leaf landing back on its seat (gantry_hit).
extends Hazard

const THICK := 0.35
const GRATING := Color(0.93, 0.42, 0.08)
const PAD := Color(1.0, 0.78, 0.1)
const CONCRETE := Color(0.62, 0.6, 0.56)
const GREEN := Color(0.15, 1.0, 0.35)
const PIER_MODEL := 60.0            # the pier model's length (m)

var leaf: RigidBody3D
var leaf_look: Node3D
var pier: Node3D
var deg := 0.0
var turn_rate := 0.0
var _centre := 0.0
var _home := Transform3D.IDENTITY
const LIFT := 0.1
var _stop: Array[Node3D] = []        # lit while red
var _go: Array[Node3D] = []          # lit while green
var _flash: Array[Node3D] = []       # flash from the bells until the leaf is down
var _phase := ""

func _build() -> void:
	var span := lane_span()
	_centre = (span.x + span.y) * 0.5
	var length := LevelLeaf.length(data)
	var width := float(params.width)
	# The deck stands LIFT above the road: the road is built in 4 m slabs, and
	# the one across the hinge can reach under the flat deck (a runner on it
	# would touch the road and die).
	_home = transform.translated_local(Vector3(_centre, LIFT, 0.0))
	leaf = RigidBody3D.new()
	leaf.name = "Leaf"
	leaf.top_level = true
	leaf.freeze = true
	leaf.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	leaf.collision_layer = Layers.STATIC_SAFE
	leaf.collision_mask = 0
	leaf.can_sleep = false
	leaf.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	leaf.center_of_mass = Vector3.ZERO        # the hinge
	leaf.process_physics_priority = 10
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	leaf.physics_material_override = pm
	leaf.set_meta("surface", {"brake": 1.0})
	var cs := CollisionShape3D.new()
	cs.name = "Deck"
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, THICK, length)
	cs.shape = shape
	cs.position = Vector3(0.0, -THICK * 0.5, -length * 0.5)
	leaf.add_child(cs)
	add_child(leaf)
	leaf.global_transform = _home
	leaf_look = Hazard.model("w2_leaf")
	if leaf_look != null:
		leaf.add_child(leaf_look)
		_collect(leaf_look, ["light_edge", "light_beacon_l", "light_beacon_r"], _flash)
	else:
		leaf_look = _grey_leaf(width, length)
		leaf.add_child(leaf_look)
	_build_pier(width)

## The grey leaf: orange grating with the launch pad painted on its front half
## and red edge lamps along the free end.
func _grey_leaf(width: float, length: float) -> Node3D:
	var look := Node3D.new()
	look.name = "Look"
	box(look, Vector3(width, THICK, length), Vector3(0.0, -THICK * 0.5, -length * 0.5), flat_material(GRATING))
	for i in 5:
		var z := -length * 0.5 - (length * 0.5) * (float(i) + 0.5) / 5.0
		box(look, Vector3(width - 0.6, 0.02, length * 0.05), Vector3(0.0, 0.012, z), flat_material(PAD, 1.2)).name = "light_pad"
	for x: float in [-width * 0.5 + 0.15, width * 0.5 - 0.15]:
		box(look, Vector3(0.3, 0.5, length), Vector3(x, 0.25, -length * 0.5), stripe_material())
	var edge := light_bar(look, Vector3(0.0, 0.15, -length + 0.15), Vector3(width, 0.25, 0.25))
	edge.name = "light_edge"
	_lamps.erase(edge)
	_flash.append(edge)
	return look

## The pier behind the hinge and its stop lamps.
func _build_pier(width: float) -> void:
	var behind := float(params.behind)
	if behind <= 0.0:
		return
	pier = Node3D.new()
	pier.name = "Pier"
	pier.top_level = true
	add_child(pier)
	pier.global_transform = _home.translated_local(Vector3(0.0, -LIFT, 0.0))
	var art := Hazard.model("w2_pier")
	if art != null:
		# The model runs 60 m toward -z from its origin: put its far end on the hinge.
		art.scale = Vector3(1.0, 1.0, behind / PIER_MODEL)
		art.position = Vector3(0.0, -0.03, behind)
		pier.add_child(art)
		_collect(art, ["light_stop_l", "light_stop_r", "light_strip_l", "light_strip_r"], _stop)
		_collect(art, ["light_go_l", "light_go_r"], _go)
		_collect(art, ["light_beacon_l", "light_beacon_r"], _flash)
	else:
		for side: float in [-1.0, 1.0]:
			var x := side * (width * 0.5 + 0.9)
			box(pier, Vector3(0.25, 4.0, 0.25), Vector3(x, 2.0, 3.0), flat_material(GREY))
			var red := lamp(pier, Vector3(x, 4.3, 3.0), 0.6, LAMP_RED)
			red.name = "light_stop"
			_lamps.erase(red)
			_stop.append(red)
			var green := lamp(pier, Vector3(x, 3.6, 3.0), 0.6, GREEN)
			green.name = "light_go"
			_lamps.erase(green)
			_go.append(green)
	# The stop line painted across the leaf's lanes, 2 m before the hinge.
	box(pier, Vector3(width - 0.4, 0.02, 0.5), Vector3(0.0, 0.015, 2.0), flat_material(Color(0.95, 0.95, 0.9), 0.4))

func _collect(root: Node, names: Array, into: Array[Node3D]) -> void:
	for n: String in names:
		var node := root.find_child(n, true, false) as Node3D
		if node != null:
			into.append(node)

func _reset() -> void:
	_phase = ""
	_pose()
	leaf.reset_physics_interpolation()

func _pose() -> void:
	if run.sim == null or leaf == null:
		return
	var t := run.hazard_clock
	deg = LevelLeaf.angle(data, t)
	turn_rate = LevelLeaf.rate(data, t)
	leaf.global_transform = _home * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(deg)), Vector3.ZERO)
	var green := LevelLeaf.lamp(data, t) == "green"
	var alarm := not green and (LevelLeaf.bells(data, t) or LevelLeaf.moving(data, t))
	var blink := flash_on(3.0)
	for n in _stop:
		_light(n, not green)
	for n in _go:
		_light(n, green)
	for n in _flash:
		_light(n, alarm and blink)
	var phase := "green" if green else ("bells" if LevelLeaf.bells(data, t) else ("rise" if turn_rate > 0.0 else ("up" if turn_rate == 0.0 and deg > 0.0 else "lower")))
	if phase != _phase:
		_sound(phase)
		_phase = phase

func _light(n: Node3D, on: bool) -> void:
	if n is MeshInstance3D and n.has_meta("color"):
		(n as MeshInstance3D).material_override = lamp_material(n.get_meta("color"), on)
	else:
		n.visible = on

func _sound(phase: String) -> void:
	if _phase == "":
		return
	var a := Audio.shared()
	if a == null:
		return
	var at := global_transform.origin
	match phase:
		"bells":
			a.play("hazard_warn", {"at": at})
		"rise":
			a.play("ramp_rumble", {"at": at})
		"green":
			a.play("gantry_hit", {"at": at})

func _warning(_player: Player) -> bool:
	return state == "warn" or state == "active"

func _danger_key() -> String:
	return "leaf"

## The deck's world velocity at a world point (its turn about the hinge).
func velocity_at(world: Vector3) -> Vector3:
	var w := _home.basis.x * deg_to_rad(turn_rate)
	return w.cross(world - leaf.global_transform.origin)

## A point of the deck `r` metres from the hinge, in the world (for tests).
func deck_point(r: float, side := 0.0) -> Vector3:
	return leaf.global_transform * Vector3(side, 0.0, -r)
