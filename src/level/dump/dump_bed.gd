## A dump truck's bed in the running game: its own body (frozen, kinematic),
## hinged at the truck's rear and turned every physics tick to the angle the
## plan's bed program gives on the plan clock (LevelDump.angle). Because it is
## a body that moves, a runner standing on it takes the surface point's own
## velocity (the truck's, plus the bed's turn) from the physics like any other
## roof, and keeps it when the bed stops dead under them: that is the kick.
## Nothing in the player is special-cased.
##
## It is a Vehicle so that the game treats landing on it as landing on a
## vehicle (hops, Flow, sounds); `truck` is the vehicle it belongs to. It has
## no driver and no wheels and never wrecks by itself.
##
## The look: assets/models/dump.glb when it has the moving `bed` node (team
## note w2-pieces r2: pivot (0, 1.7, +4.5), turning about +x 0..35 degrees,
## `light_pad` under it, `light_strobe` on the cab); its `bed` node is turned
## with this body. Without it, a grey box of the agreed footprint, the amber
## strobe on the cab roof (`light_strobe`) and the painted pad (the bed's
## front 2 m). Either way the collision is this body's floor box, never the
## model's: the truck's hull (dump_truck.hull.json) has no bed shapes.
##
## Sound hook: `raise_warned` fires when the strobe starts (a hydraulic whine
## belongs there), `raised` when a raise begins.
class_name DumpBed
extends Vehicle

signal raise_warned(vehicle_id: String, kind: String, seconds: float)
signal raised(vehicle_id: String, kind: String)

const THICK := 0.2
const WALL := 0.25
const STROBE_HZ := 6.0
const MODEL := "res://assets/models/dump.glb"
const MUSTARD := Color(0.86, 0.66, 0.14)
const CHARCOAL := Color(0.16, 0.17, 0.19)
const PAD_ORANGE := Color(1.0, 0.45, 0.05)

var truck: Vehicle
var run: LevelRun = null
## Without a run (a test fixture): the bed's program and its own clock.
var program := {}
var clock := 0.0
## The angle now (degrees) and how fast it turns (degrees per second).
var deg := 0.0
var turn_rate := 0.0
var strobe: Node3D
var _hinge := Vector3.ZERO           # in the truck's frame
var _warned_seg := -1
var _raised_seg := -1
var _model_bed: Node3D = null

## Before a dump truck is spawned: the look Vehicle.create() loads for it.
## The art's dump model (assets/models/dump.glb) when it has its moving `bed`
## node (pivot at the hinge, turning about +x); the grey box when it does not.
static func prepare(kind: String) -> void:
	if not LevelDump.has_bed(kind) or Vehicle._scenes.has(kind):
		return
	var model := _art_model()
	if model != null:
		Vehicle._scenes[kind] = model
		return
	var packed := PackedScene.new()
	var grey := _grey_truck()
	packed.pack(grey)
	grey.free()
	Vehicle._scenes[kind] = packed

static func _art_model() -> PackedScene:
	if not ResourceLoader.exists(MODEL):
		return null
	var packed := load(MODEL) as PackedScene
	if packed == null:
		return null
	var probe := packed.instantiate()
	var ok := probe.find_child("bed", true, false) != null
	probe.free()
	return packed if ok else null

## A spawned dump truck gets its bed (and a run to read the plan from; null in a fixture).
static func fit(p_truck: Vehicle, p_run: LevelRun = null) -> DumpBed:
	var bed := DumpBed.new()
	bed.truck = p_truck
	bed.run = p_run
	bed.name = "Bed"
	bed.kind = "dump_bed"
	bed.hull = p_truck.hull
	p_truck.add_child(bed)
	bed._build()
	p_truck.set_meta("bed", bed)
	return bed

## Where a runner starting on `truck` stands (its own frame), for
## LevelRun.start_local: at the foot of its bed when the bed is up at the
## start, so the first thing ahead is the ramp; Vector3.INF otherwise (the
## vehicle's usual stand point).
static func start_local(truck: Vehicle, sim: LevelSim, id: String) -> Vector3:
	var pv := sim.find(id) if sim != null else {}
	if truck == null or pv.is_empty() or not LevelDump.has_bed(String(pv.get("kind", ""))):
		return Vector3.INF
	LevelDump.prime(sim, pv)
	var deg := LevelDump.angle(pv.get("bed", {}), sim.time)
	if deg < 1.0:
		return Vector3.INF
	var p := LevelDump.floor_point(1.2, deg)          # ahead of the middle, height
	return Vector3(0.0, p.y + 0.02, -p.x)

## The bed of a truck, or of the body underfoot when that is a bed (null when none).
static func of(body: Object) -> DumpBed:
	if body == null or not is_instance_valid(body):
		return null
	if body is DumpBed:
		return body as DumpBed
	if body is Node and is_instance_valid(body) and (body as Node).has_meta("bed"):
		return (body as Node).get_meta("bed") as DumpBed
	return null

func _build() -> void:
	var sp := LevelDump.spec()
	top_level = true
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	# Only the runner meets the bed: a kinematic body shoves whatever it is
	# moved into, and a bed whose truck crashes must not fling the traffic.
	collision_layer = Layers.RUNNER_ONLY
	collision_mask = 0
	add_collision_exception_with(truck)
	process_physics_priority = 10        # after the game has moved the plan clock on for this tick
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO        # the hinge
	_hinge = Vector3(0.0, float(sp.floor), -float(sp.hinge))
	var length := float(sp.length)
	var width := float(sp.width)
	var cs := CollisionShape3D.new()
	cs.name = "Floor"
	var box := BoxShape3D.new()
	box.size = Vector3(width, THICK, length)
	cs.shape = box
	cs.position = Vector3(0.0, -THICK * 0.5, -length * 0.5)
	add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	physics_material_override = pm
	if _model_has_bed():
		_place(LevelDump.angle(_program(), _now()), 0.0)
		return
	# The grey-box bed: floor, low side walls, the front lip, the painted pad.
	var look := Node3D.new()
	look.name = "Model"
	add_child(look)
	visual = look
	_box(look, Vector3(width, THICK, length), Vector3(0.0, -THICK * 0.5, -length * 0.5), MUSTARD)
	for side in [-1.0, 1.0]:
		_box(look, Vector3(0.12, WALL, length), Vector3(side * (width * 0.5 - 0.06), WALL * 0.5, -length * 0.5), MUSTARD.darkened(0.25))
	_box(look, Vector3(width, 0.3, 0.12), Vector3(0.0, 0.15, -length + 0.06), MUSTARD.darkened(0.35))
	var pad := float(sp.pad)
	var stripes := 5
	for i in stripes:
		var z := -length + pad * (float(i) + 0.5) / float(stripes)
		_box(look, Vector3(width - 0.3, 0.02, pad / float(stripes) * 0.5), Vector3(0.0, 0.01, z), PAD_ORANGE, 1.5)
	_place(LevelDump.angle(_program(), _now()), 0.0)

func _model_has_bed() -> bool:
	var model := truck.visual
	if model == null:
		return false
	var node := model.find_child("bed", true, false) as Node3D
	if node == null:
		return false
	_model_bed = node
	return true

## The program and clock this bed reads.
func _program() -> Dictionary:
	if run != null and run.sim != null:
		var pv := run.sim.find(String(truck.get_meta("plan_id", "")))
		if not pv.is_empty() and not pv.has("bed"):
			LevelDump.prime(run.sim, pv)    # before the plan's first step (the level waiting for its first input)
		return pv.get("bed", {})
	return program

func _now() -> float:
	return run.clock if run != null else clock

func _physics_process(dt: float) -> void:
	if truck == null or not is_instance_valid(truck):
		return
	if run == null:
		clock += dt
	var prog := _program()
	var t := _now()
	deg = LevelDump.angle(prog, t)
	turn_rate = LevelDump.rate(prog, t)
	_place(deg, dt)
	_announce(prog, t)
	if strobe != null:
		strobe.visible = LevelDump.strobing(prog, t) and SignalPalette.blink(t, STROBE_HZ)

## Turn to `angle` on the hinge of where the truck will be at the end of this tick.
func _place(angle_deg: float, dt: float) -> void:
	var xf := truck.global_transform
	if dt > 0.0:
		xf.origin += truck.linear_velocity * dt
		var w := truck.angular_velocity
		if w.length() > 0.000001:
			xf.basis = Basis(w.normalized(), w.length() * dt) * xf.basis
	var to := xf * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(angle_deg)), _hinge)
	if dt <= 0.0:
		global_transform = to
		reset_physics_interpolation()
	else:
		global_transform = to
	if _model_bed != null:
		_model_bed.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(angle_deg)), _model_bed.transform.origin)

func _announce(prog: Dictionary, t: float) -> void:
	var segs: Array = prog.get("segs", [])
	var vid := String(truck.get_meta("plan_id", ""))
	for i in segs.size():
		var seg: Dictionary = segs[i]
		if i > _warned_seg and t >= float(seg.up) - float(seg.strobe) and t < float(seg.up) + float(seg.raise):
			_warned_seg = i
			raise_warned.emit(vid, String(seg.kind), float(seg.strobe))
		if i > _raised_seg and t >= float(seg.up) and t < float(seg.up) + float(seg.raise):
			_raised_seg = i
			raised.emit(vid, String(seg.kind))

## The world velocity of the bed's surface at a point: the truck's own motion
## there and the bed's turn about its hinge.
func velocity_at(world: Vector3) -> Vector3:
	var hinge := global_transform.origin
	var w := truck.global_transform.basis.x * deg_to_rad(turn_rate)
	return truck.velocity_at(world) + w.cross(world - hinge)

func _integrate_forces(_state: PhysicsDirectBodyState3D) -> void:
	pass                     # no driver, no wheels: it goes where _place puts it

## The bed's floor point `r` metres from the hinge, in the world.
func floor_point(r: float) -> Vector3:
	return global_transform * Vector3(0.0, 0.0, -r)

# ---- the grey-box truck ------------------------------------------------------------------

## Cab, chassis, wheels and the amber strobe of the agreed footprint (design notes
## w2-pieces; the hull is assets/models/dump_truck.hull.json). Owned for packing.
static func _grey_truck() -> Node3D:
	var root := Node3D.new()
	root.name = "dump_truck"
	var cab := _box(root, Vector3(2.4, 2.7, 3.0), Vector3(0.0, 1.75, -3.0), CHARCOAL)
	cab.name = "body_cab"
	_box(root, Vector3(2.3, 0.9, 0.06), Vector3(0.0, 2.25, -4.52), Color(0.05, 0.08, 0.1)).name = "body_glass"
	_box(root, Vector3(1.6, 0.08, 0.08), Vector3(0.0, 3.06, -4.45), Color(0.2, 0.9, 1.0), 3.0).name = "light_sensor"
	_box(root, Vector3(2.2, 1.05, 6.0), Vector3(0.0, 0.925, 1.5), Color(0.22, 0.22, 0.24)).name = "body_chassis"
	_box(root, Vector3(2.26, 0.38, 0.18), Vector3(0.0, 0.5, 4.5), Color(0.95, 0.8, 0.1)).name = "body_guard"
	for z: float in [-3.4, 2.4, 3.6]:
		for x: float in [-1.12, 1.12]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.54
			cyl.bottom_radius = 0.54
			cyl.height = 0.34
			wheel.mesh = cyl
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			wheel.position = Vector3(x, 0.54, z)
			wheel.material_override = _mat(Color(0.07, 0.07, 0.08))
			root.add_child(wheel)
	for x: float in [-1.0, 1.0]:
		_box(root, Vector3(0.4, 0.14, 0.05), Vector3(x * 0.75, 0.85, -4.52), Color(1, 1, 0.9), 4.0).name = "light_head"
		_box(root, Vector3(0.14, 0.4, 0.05), Vector3(x * 1.0, 0.85, 4.52), Color(1, 0.1, 0.05), 3.0).name = "light_tail"
	var lamp := _box(root, Vector3(1.4, 0.22, 0.32), Vector3(0.0, 3.22, -2.2), Color(1.0, 0.6, 0.05), 8.0)
	lamp.name = "light_strobe"
	var glow := OmniLight3D.new()
	glow.name = "glow"
	glow.light_color = Color(1.0, 0.6, 0.1)
	glow.omni_range = 16.0
	glow.light_energy = 4.0
	glow.position = Vector3(0.0, 0.6, 0.0)
	lamp.add_child(glow)
	lamp.visible = false
	_own(root, root)
	return root

static func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)

static func _box(parent: Node, size: Vector3, at: Vector3, colour: Color, glow := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	m.position = at
	m.material_override = _mat(colour, glow)
	parent.add_child(m)
	return m

static func _mat(colour: Color, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.7
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = colour
		mat.emission_energy_multiplier = glow
	return mat

func _ready() -> void:
	# The strobe lives on the truck's cab (the grey box's, or the model's).
	if truck != null and truck.visual != null:
		strobe = truck.visual.find_child("light_strobe", true, false) as Node3D
