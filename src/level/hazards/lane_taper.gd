## Lane taper: a lane of the road ends (LevelTaper has the rules). This draws
## it over the road: white chevron hatching that fills the lane along the
## taper and covers it while it is gone, orange cones along the taper's edge,
## and with mark "wall" a concrete barrier on the lane line where the lane is
## gone. The ground under the hatching is the road, which kills on touch, as
## everywhere. It also blinks the amber indicators of every vehicle that is
## signalling or moving into a slot (the plan's `mg` state).
extends Hazard

const STRIPE_EVERY := 3.0       # metres between hatch stripes
const STRIPE_WIDE := 0.35
const PAINT_UP := 0.03          # paint sits this far above the surface
const CONE_EVERY := 5.0
const CONE_TAIL := 60.0         # metres of cones along the lane line past the taper's end
const BARRIER := Vector3(0.6, 1.05, 4.0)   # width, height, length of one barrier block
const DRAWN_MAX := 900.0        # the longest stretch of closed lane drawn
const WHITE := Color(0.92, 0.92, 0.88)
const ORANGE := Color(1.0, 0.42, 0.05)
const CONCRETE := Color(0.62, 0.6, 0.56)
const BLINK := Vector3(0.35, 0.25, 0.2)

var closed_lane := 1
var open_dir := 1.0             # +1: the lane that stays is to the right of the closed one
var from_s := 0.0
var to_s := 0.0
var until_s := 0.0
var _inv := Transform3D.IDENTITY

func _build() -> void:
	closed_lane = int(data.lanes[0])
	var into := int(params.get("into", 0))
	if into > 0:
		open_dir = signf(float(into - closed_lane))
	else:
		open_dir = -1.0 if closed_lane == run.def.lanes() else 1.0
	from_s = float(data.at)
	to_s = float(params.to)
	var sp := LevelTaper.span(data)
	until_s = minf(minf(sp.y, run.road.to_s), to_s + DRAWN_MAX)
	_inv = transform.affine_inverse()
	var mark := String(params.get("mark", "hatch"))
	if mark != "none":
		_hatch()
	if mark == "hatch" or mark == "cones":
		_cones()
	if mark == "wall":
		_barrier()

## A point `side` metres right of the driving line at s, in this node's frame.
func _local(s: float, side: float, up := 0.0) -> Transform3D:
	return _inv * run.road.frame(s, side).translated_local(Vector3(0.0, up, 0.0))

func _centre() -> float:
	return run.def.lane_offset(float(closed_lane))

## Chevron stripes across the closed part of the lane.
func _hatch() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 0.02, STRIPE_WIDE)
	mm.mesh = mesh
	var xfs: Array[Transform3D] = []
	var outer := _centre() - open_dir * LevelCatalog.LANE_WIDTH * 0.5
	var s := from_s + STRIPE_EVERY * 0.5
	while s < until_s:
		var f := LevelTaper.narrowed(run.plan, closed_lane, s) if s < to_s else 1.0
		var wide := LevelCatalog.LANE_WIDTH * f - 0.3
		if wide > 0.2:
			var mid := outer + open_dir * (0.15 + wide * 0.5)
			var xf := _local(s, mid, PAINT_UP)
			# A chevron leg at 45 degrees, pointing the way traffic drives.
			xf.basis = xf.basis * Basis(Vector3.UP, -open_dir * PI * 0.25) * Basis.from_scale(Vector3(wide * 1.41, 1.0, 1.0))
			xfs.append(xf)
		s += STRIPE_EVERY
	# The edge line of what is left of the lane.
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Hatch"
	mmi.multimesh = mm
	mmi.material_override = flat_material(WHITE, 0.15)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_edge_line(outer)

## A solid white line along the taper's edge and then the lane line.
func _edge_line(outer: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.2, 0.02, 1.0)
	mm.mesh = mesh
	var xfs: Array[Transform3D] = []
	var step := 2.0
	var s := from_s
	while s < until_s:
		var s2 := minf(s + step, until_s)
		var x1 := outer + open_dir * LevelCatalog.LANE_WIDTH * (LevelTaper.narrowed(run.plan, closed_lane, s) if s < to_s else 1.0)
		var x2 := outer + open_dir * LevelCatalog.LANE_WIDTH * (LevelTaper.narrowed(run.plan, closed_lane, s2) if s2 < to_s else 1.0)
		var a := _local(s, x1, PAINT_UP).origin
		var b := _local(s2, x2, PAINT_UP).origin
		var xf := Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)
		xf.basis = xf.basis * Basis.from_scale(Vector3(1.0, 1.0, a.distance_to(b)))
		xfs.append(xf)
		s = s2
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "EdgeLine"
	mmi.multimesh = mm
	mmi.material_override = flat_material(WHITE, 0.3)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

## Traffic cones along the taper's edge and a stretch of the lane line after it.
func _cones() -> void:
	var outer := _centre() - open_dir * LevelCatalog.LANE_WIDTH * 0.5
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.22
	mesh.height = 0.75
	mm.mesh = mesh
	var xfs: Array[Transform3D] = []
	var s := from_s
	var last := minf(to_s + CONE_TAIL, until_s)
	while s <= last:
		var f := LevelTaper.narrowed(run.plan, closed_lane, s) if s < to_s else 1.0
		var x := outer + open_dir * (LevelCatalog.LANE_WIDTH * f - 0.3 * f)
		xfs.append(_local(s, x, 0.375))
		s += CONE_EVERY if s < to_s else CONE_EVERY * 2.0
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Cones"
	mmi.multimesh = mm
	mmi.material_override = flat_material(ORANGE, 0.4)
	add_child(mmi)

## A concrete barrier on the lane line from the taper's end: solid, and
## scenery like every roadside barrier (Hazard.SCENERY_SOLID): its side stops
## a runner and is a wall to kick off, its top kills like the road.
func _barrier() -> void:
	var line := _centre() + open_dir * (LevelCatalog.LANE_WIDTH * 0.5 - BARRIER.x * 0.5 - 0.05)
	var body := StaticBody3D.new()
	body.name = "Barrier"
	body.collision_layer = SCENERY_SOLID
	body.collision_mask = 0
	add_child(body)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := BoxMesh.new()
	mesh.size = BARRIER
	mm.mesh = mesh
	var xfs: Array[Transform3D] = []
	var shape := BoxShape3D.new()
	shape.size = BARRIER
	var s := to_s + BARRIER.z * 0.5
	while s + BARRIER.z * 0.5 <= until_s:
		var xf := _local(s, line, BARRIER.y * 0.5)
		xfs.append(xf)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = xf
		body.add_child(cs)
		s += BARRIER.z
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BarrierLook"
	mmi.multimesh = mm
	mmi.material_override = flat_material(CONCRETE)
	add_child(mmi)

# ---- indicators ----------------------------------------------------------------------

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	if run.sim == null:
		return
	var lit := SignalPalette.blink(run.clock, 1.5)
	for pv: Dictionary in run.sim.vehicles:
		var st := String(pv.get("mg", ""))
		if st == "":
			continue
		var body := run.body_of(String(pv.id))
		if body == null or not is_instance_valid(body):
			continue
		var blink := body.get_node_or_null("Indicators") as Node3D
		var on := st == "signal" or st == "move"
		if blink == null:
			if not on:
				continue
			blink = _indicators(body, signf(run.plan.lane_offset(float(int(LevelTaper._param(_taper_of(pv), "into")))) - float(pv.side)))
		blink.visible = on and lit

func _taper_of(pv: Dictionary) -> Dictionary:
	var f: Dictionary = run.def.find("flows", String(pv.flow))
	for b: Dictionary in f.get("behaviours", []):
		if String(b.type) == "merge":
			var h := LevelTaper.taper(run.plan, String(b.taper))
			if not h.is_empty():
				return h
	return data

## Amber lamps at the front and rear corners on the side it moves to.
func _indicators(body: Vehicle, side: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Indicators"
	var hull := body.hull.aabb
	var x := hull.get_center().x + (side if side != 0.0 else 1.0) * (hull.size.x * 0.5 + 0.05)
	for z: float in [hull.position.z + 0.3, hull.end.z - 0.3]:
		var lamp_box := box(n, BLINK, Vector3(x, hull.position.y + 1.1, z), lamp_material(LAMP_AMBER, true))
		lamp_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(n)
	return n

func _warning(_player: Player) -> bool:
	return false
