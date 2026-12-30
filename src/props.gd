## Static grey-box props of a track: blocks (roadblocks, walls, platforms),
## ramps, roadside posts that make speed readable, and the finish line.
##   {"kind": "block", "s": 620.0, "side": 0.0, "size": Vector3(14, 3, 1.2), "safe": true}
##   {"kind": "ramp", "s": 400.0, "side": 0.0, "width": 7.2, "length": 14.0, "height": 2.2}
##   {"kind": "gantry", "s": 520.0, "clear": 4.4, "thick": 0.6, "depth": 0.6}
##   {"kind": "barrier", "from": -40.0, "to": 1500.0, "height": 1.1}
##   {"kind": "board", "s": 250.0, "text": "NIGHT FREIGHT: LANES 1-3 OPEN"}
## A gantry is a beam across the road with its underside "clear" metres up, on
## the hazards layer: solid, it knocks a standing runner back, it never kills.
## Its metadata "beam" ({s, bottom, depth}) tells a bot where to duck.
## A block or ramp is on the static-safe layer when "safe" is true, otherwise
## deadly like the road. Sizes are width (across the road), height, length.
## A safe prop carries its walkable top as metadata "tops", in the same form
## as a hull's tops (its own frame; y0 at z0, y1 at z1): bots read it.
class_name Props

static func build(parent: Node3D, road: Road, track: Dictionary) -> void:
	for p: Dictionary in track.get("props", []):
		match String(p.kind):
			"block": _block(parent, road, p)
			"ramp": _ramp(parent, road, p)
			"gantry": _gantry(parent, road, p)
			"barrier": _barrier(parent, road, p)
			"board": _board(parent, road, p)
	_posts(parent, road)
	Roadside.build(parent, road, track)      # lamp posts, reflector posts, lane dashes, sign frames: looks only (a setting hides them)
	_finish_line(parent, road, float(track.finish_s))

static func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m

static func _body(parent: Node3D, safe: bool, p_name: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = p_name
	b.collision_layer = Layers.STATIC_SAFE if safe else Layers.DEADLY
	b.collision_mask = 0
	parent.add_child(b)
	return b

static func _block(parent: Node3D, road: Road, p: Dictionary) -> void:
	var size: Vector3 = p.size
	var safe := bool(p.get("safe", true))
	var b := _body(parent, safe, "Block_%d" % roundi(float(p.s)))
	b.transform = road.frame(float(p.s), float(p.get("side", 0.0))) * Transform3D(Basis(), Vector3(0.0, float(p.get("y", 0.0)) + size.y * 0.5, 0.0))
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	b.add_child(cs)
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(Color(0.85, 0.55, 0.15) if safe else Color(0.7, 0.2, 0.2))
	b.add_child(mi)
	if safe:
		b.set_meta("tops", [{"name": "top", "x0": -size.x * 0.5, "x1": size.x * 0.5, "z0": -size.z * 0.5, "z1": size.z * 0.5, "y0": size.y * 0.5, "y1": size.y * 0.5}])

## A wedge rising along the road: low edge at s, top edge at s + length.
static func _ramp(parent: Node3D, road: Road, p: Dictionary) -> void:
	var width := float(p.width)
	var length := float(p.length)
	var height := float(p.height)
	var safe := bool(p.get("safe", false))
	var b := _body(parent, safe, "Ramp_%d" % roundi(float(p.s)))
	b.transform = road.frame(float(p.s), float(p.get("side", 0.0)))
	var points := PackedVector3Array()
	for x in [-width * 0.5, width * 0.5]:
		points.append(Vector3(x, 0.0, 0.0))
		points.append(Vector3(x, 0.0, -length))
		points.append(Vector3(x, height, -length))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var cs := CollisionShape3D.new()
	cs.shape = shape
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = shape.get_debug_mesh()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var quads := [
		[Vector3(-hw, 0, 0), Vector3(-hw, height, -length), Vector3(hw, height, -length), Vector3(hw, 0, 0)],          # slope
		[Vector3(-hw, height, -length), Vector3(-hw, 0, -length), Vector3(hw, 0, -length), Vector3(hw, height, -length)],  # back
	]
	for q: Array in quads:
		for i in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[i])
	for x in [-hw, hw]:
		var tri := [Vector3(x, 0, 0), Vector3(x, 0, -length), Vector3(x, height, -length)]
		if x > 0.0:
			tri.reverse()
		for v: Vector3 in tri:
			st.add_vertex(v)
	st.generate_normals()
	mi.mesh = st.commit()
	mi.material_override = _material(Color(0.85, 0.75, 0.2) if safe else Color(0.45, 0.45, 0.5))
	b.add_child(mi)
	if safe:
		b.set_meta("tops", [{"name": "slope", "x0": -hw, "x1": hw, "z0": -length, "z1": 0.0, "y0": height, "y1": 0.0}])

## A low beam across the road on two posts. The beam's lower lip is striped,
## so its height reads from a distance.
static func _gantry(parent: Node3D, road: Road, p: Dictionary) -> void:
	var x0 := road.left_edge() - 0.5
	var x1 := road.right_edge() + 0.5
	var width := x1 - x0
	var mid := (x0 + x1) * 0.5
	var clear := float(p.clear)
	var thick := float(p.get("thick", 0.6))
	var depth := float(p.get("depth", 0.6))
	var b := StaticBody3D.new()
	b.name = "Gantry_%d" % roundi(float(p.s))
	b.collision_layer = Layers.HAZARDS
	b.collision_mask = 0
	parent.add_child(b)
	b.transform = road.frame(float(p.s))
	b.set_meta("beam", {"s": float(p.s), "bottom": clear, "depth": depth})
	var steel := _material(Color(0.32, 0.34, 0.38))
	var parts := [[Vector3(width, thick, depth), Vector3(mid, clear + thick * 0.5, 0.0)]]
	for x in [x0 - 0.3, x1 + 0.3]:
		parts.append([Vector3(0.6, clear + thick, depth), Vector3(x, (clear + thick) * 0.5, 0.0)])
	for part: Array in parts:
		var shape := BoxShape3D.new()
		shape.size = part[0]
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = part[1]
		b.add_child(cs)
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = part[1]
		mi.material_override = steel
		b.add_child(mi)
	# The lip: yellow and black, lit, on both faces.
	var count := int(width / 1.2)
	for i in count:
		var stripe := StandardMaterial3D.new()
		stripe.albedo_color = Color(1.0, 0.82, 0.1) if i % 2 == 0 else Color(0.06, 0.06, 0.06)
		if i % 2 == 0:
			stripe.emission_enabled = true
			stripe.emission = Color(1.0, 0.75, 0.1)
			stripe.emission_energy_multiplier = 0.9
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width / float(count), 0.3, depth + 0.06)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = stripe
		mi.position = Vector3(x0 + (float(i) + 0.5) * width / float(count), clear + 0.15, 0.0)
		b.add_child(mi)

## A low wall along the road (a median barrier), in straight pieces that
## follow the line. Scenery: its side is a wall to kick off, its top kills
## like the road (nothing beside the road is a place to stand).
static func _barrier(parent: Node3D, road: Road, p: Dictionary) -> void:
	var holder := Node3D.new()
	holder.name = "Barrier"
	parent.add_child(holder)
	var height := float(p.get("height", 1.1))
	var mat := _material(Color(0.62, 0.62, 0.6))
	var piece := 12.0
	var side := float(p.get("side", road.left_edge() + 0.3))      # default: the left edge of the paving (the median)
	var s := float(p.from)
	while s < float(p.to):
		var b := StaticBody3D.new()
		b.collision_layer = Layers.STATIC_SAFE | Layers.SCENERY
		b.collision_mask = 0
		holder.add_child(b)
		b.transform = road.frame(s + piece * 0.5, side) * Transform3D(Basis(), Vector3(0.0, height * 0.5, 0.0))
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.6, height, piece + 0.3)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		b.add_child(cs)
		var mesh := BoxMesh.new()
		mesh.size = shape.size
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		b.add_child(mi)
		s += piece

## A sign board over the right shoulder. Looks only.
static func _board(parent: Node3D, road: Road, p: Dictionary) -> void:
	var holder := Node3D.new()
	holder.name = "Board_%d" % roundi(float(p.s))
	holder.transform = road.frame(float(p.s), road.right_edge() + 2.5)
	parent.add_child(holder)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(9.0, 2.2, 0.2)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(Color(0.05, 0.22, 0.14))
	mi.position = Vector3(0.0, 6.0, 0.0)
	holder.add_child(mi)
	var post := BoxMesh.new()
	post.size = Vector3(0.3, 5.0, 0.3)
	var pm := MeshInstance3D.new()
	pm.mesh = post
	pm.material_override = _material(Color(0.32, 0.34, 0.38))
	pm.position = Vector3(0.0, 2.5, 0.0)
	holder.add_child(pm)
	var label := Label3D.new()
	label.text = String(p.text)
	label.font_size = 96
	label.pixel_size = 0.0075
	label.modulate = Color(1.0, 0.95, 0.75)
	label.position = Vector3(0.0, 6.0, 0.12)
	label.width = 1100.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	holder.add_child(label)

## Thin posts beside the road every 40 m and a taller marker every 200 m:
## looks only, they give the eye something to measure speed against.
static func _posts(parent: Node3D, road: Road) -> void:
	var holder := Node3D.new()
	holder.name = "Posts"
	parent.add_child(holder)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.25, 1.0, 0.25)
	var mat := _material(Color(0.9, 0.9, 0.85))
	var s := 0.0
	while s <= road.path.length:
		var tall := int(roundf(s)) % 200 == 0
		for side in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			var h := 9.0 if tall else 2.5
			var edge := road.left_edge() - 1.5 if side < 0.0 else road.right_edge() + 1.5
			mi.transform = road.frame(s, edge) * Transform3D(Basis().scaled(Vector3(1.0, h, 1.0)), Vector3(0.0, h * 0.5 - 0.6, 0.0))
			holder.add_child(mi)
		s += 40.0

## The finish is a line, not a gate (level rule 8): a lit chequered band on the
## road across everything paved, with a low light at each end of it outside the
## paving. Nothing stands over the road and nothing here is solid: meshes only.
static func _finish_line(parent: Node3D, road: Road, s: float) -> void:
	var holder := Node3D.new()
	holder.name = "FinishLine"
	holder.transform = road.frame(s)
	parent.add_child(holder)
	finish_band(holder, road.left_edge(), road.right_edge())
	finish_lights(holder, road.left_edge(), road.right_edge())

const FINISH_GREEN := Color(0.2, 1.0, 0.5)
const FINISH_BAND_DEPTH := 3.2      # metres along the road: two lit edges and two rows of squares
const FINISH_SQUARE := 1.0
const FINISH_LIGHT_HIGH := 2.6      # a light at an end of the line; nothing of the finish is higher

## The band, lying on the surface from x0 to x1 (metres right of the holder's
## origin), its middle on the holder's own line across the road.
static func finish_band(holder: Node3D, x0: float, x1: float) -> void:
	var green := _glow(FINISH_GREEN, 1.8)
	var white := _glow(Color(0.95, 0.97, 1.0), 0.9)
	var dark := _material(Color(0.03, 0.03, 0.04))
	var mid := (x0 + x1) * 0.5
	var edge := (FINISH_BAND_DEPTH - 2.0 * FINISH_SQUARE) * 0.5
	_slab(holder, "Band", Vector3(x1 - x0, 0.03, 2.0 * FINISH_SQUARE), Vector3(mid, 0.025, 0.0), white)
	for z: float in [-FINISH_SQUARE - edge * 0.5, FINISH_SQUARE + edge * 0.5]:
		_slab(holder, "Edge", Vector3(x1 - x0, 0.04, edge), Vector3(mid, 0.03, z), green)
	var n := int(ceil((x1 - x0) / FINISH_SQUARE))
	var w := (x1 - x0) / float(n)
	for i in n:
		var z := -FINISH_SQUARE * 0.5 if i % 2 == 0 else FINISH_SQUARE * 0.5
		_slab(holder, "Square", Vector3(w, 0.03, FINISH_SQUARE), Vector3(x0 + (float(i) + 0.5) * w, 0.03, z), dark)

## The two lights at the ends of the line, a metre outside x0 and x1.
static func finish_lights(holder: Node3D, x0: float, x1: float) -> void:
	var green := _glow(FINISH_GREEN, 1.8)
	for x: float in [x0 - 1.0, x1 + 1.0]:
		_slab(holder, "Light", Vector3(0.35, FINISH_LIGHT_HIGH, 0.35), Vector3(x, FINISH_LIGHT_HIGH * 0.5 - 0.3, 0.0), green)

static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

static func _slab(holder: Node3D, name: String, size: Vector3, at: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	holder.add_child(mi, true)
