## Draws a Dressing and builds its collision.
##
## Drawing: the placements are grouped by stretch of road (CHUNK metres) and
## by model, and each group is one MultiMesh of the model's merged mesh, so a
## thousand barrier tiles cost a handful of draw calls. A group is hidden
## beyond the quality's view distance (a visibility range on the group); what
## stands far from the road (the skyline, towers, ships) is one group that is
## always drawn. Nothing casts a shadow.
##
## Collision: every solid placement's hull shapes go on one static body on
## the static layer, marked as scenery (Layers.SCENERY): a side is a wall (it
## stops a truck and can be kicked off) and standing on any of it is death,
## like the road: "roofs only". The player's controller holds that from the
## contact itself. On each shape also lies a thin deadly cap, which kills on
## any touch of the middle of a top.
class_name DressingBuild
extends Node3D

const CHUNK := 240.0
const CAP_THICK := 0.08
const OVERHEAD := 4.0             # metres over its base: what a capless piece has above this is over the traffic, not beside the road
const FAR_RULES: Array[String] = ["far", "skyline", "ahead"]
const GROUND_STEP := 8.0
const GROUND_HALF := 240.0          # the ground beside the road reaches this far out
const FAR_UNDER := 6.0              # a far ground of a theme's own lies this far under the deepest theme ground
const GROUND_DEEP := -19.0          # a theme's ground lower than this is the far ground itself
const BASE_BELOW := 31.0            # the far ground lies this far under the road's lowest point

var dressing: Dressing
var solid: StaticBody3D
var tops: StaticBody3D
var overhead: StaticBody3D
## Counts for reports and tests.
var stats := {"placements": 0, "instances": 0, "multimeshes": 0, "surfaces": 0, "shapes": 0, "triangles": 0}

static var _box_shapes := {}

static func make(d: Dressing, far: float) -> DressingBuild:
	var b := DressingBuild.new()
	b.name = "Dressing"
	b.dressing = d
	b._draw(far)
	b._collide()
	b._ground()
	return b

func _draw(far: float) -> void:
	var road := dressing.run.road
	# Share draw calls along the road and keep distant landmarks visible
	# through turns. Physics always gets the complete set of placements.
	var web := OS.has_feature("web")
	var chunk_length := 96.0 if web else CHUNK
	var groups := {}                # "chunk|piece|model" -> [placements]
	var order: Array[String] = []
	for p: Dictionary in dressing.placements:
		var distant: bool = FAR_RULES.has(String(p.rule))
		var chunk := "far" if distant else str(int(floorf(float(p.s) / chunk_length)))
		var key := "%s|%s|%d" % [chunk, p.piece, int(p.lanes)]
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		(groups[key] as Array).append(p)
	stats.placements = dressing.placements.size()
	for key in order:
		var list: Array = groups[key]
		var first: Dictionary = list[0]
		var info := DressKit.piece(String(first.piece), int(first.lanes))
		var is_far := key.begins_with("far|")
		var centre := Vector3.ZERO
		if not is_far:
			var chunk := int(key.get_slice("|", 0))
			centre = road.path.point((float(chunk) + 0.5) * chunk_length)
		var mesh := DressKit.merged(info)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			var xf: Transform3D = list[i].xform
			xf.origin -= centre
			mm.set_instance_transform(i, xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = key.replace("|", "_")
		mmi.multimesh = mm
		mmi.position = centre
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not is_far:
			# World 1 bends can reveal a whole block during one jump. Keep
			# the fully visible distance and extend the fade out into the fog.
			var fade := 100.0 if dressing.run.def.data.world == 1 else 30.0
			if web:
				fade = 30.0
			var distance := far
			if web and first.piece in ["delineator", "mark_studs", "joint"]:
				distance = minf(distance, 130.0)
			mmi.visibility_range_end = distance * float((DressKit.PIECES[String(first.piece)] as Dictionary).get("see", 1.0)) + chunk_length + fade - 30.0
			mmi.visibility_range_end_margin = fade
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi)
		if web and not is_far and first.piece == "deck_edge":
			_distant_edges(mmi)
		stats.multimeshes += 1
		stats.surfaces += mesh.get_surface_count()
		stats.instances += list.size()
		stats.triangles += int(info.triangles) * list.size()

## At over 100 m the seams and bolts in a 12 m barrier are subpixel.
## Keep the concrete profile and its orange reflector along the whole road.
## The two representations share a centre and switch as a group.
static var _edge_mesh: Mesh

func _distant_edges(nearby: MultiMeshInstance3D) -> void:
	if _edge_mesh == null:
		var concrete := BoxMesh.new()
		concrete.size = Vector3(1.1, 2.9, 12.0)
		concrete.material = DressKit.plain(Color(0.38, 0.39, 0.44), 0.0)
		var strip := BoxMesh.new()
		strip.size = Vector3(0.04, 0.12, 12.0)
		strip.material = DressKit.plain(Color(1.0, 0.45, 0.08), 1.25)
		_edge_mesh = DressKit.merged({"model": "edge", "parts": [
			{"mesh": concrete, "xform": Transform3D(Basis(), Vector3(-0.05, -0.35, 0.0))},
			{"mesh": strip, "xform": Transform3D(Basis(), Vector3(-0.62, 0.92, 0.0))},
		]})
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _edge_mesh
	batch.instance_count = nearby.multimesh.instance_count
	for i in batch.instance_count:
		batch.set_instance_transform(i, nearby.multimesh.get_instance_transform(i))
	batch.custom_aabb = nearby.multimesh.get_aabb()
	var distant := MultiMeshInstance3D.new()
	distant.position = nearby.position
	distant.multimesh = batch
	distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	distant.visibility_range_begin = 180.0
	add_child(distant)
	stats.multimeshes += 1
	stats.surfaces += _edge_mesh.get_surface_count()
	nearby.visibility_range_end = distant.visibility_range_begin
	nearby.visibility_range_end_margin = 0.0

func _collide() -> void:
	solid = StaticBody3D.new()
	solid.name = "DressingSolid"
	# Solid for trucks and wheels as before, and marked as scenery: the runner's
	# controller kills on standing on any of it, whatever the caps below cover
	# (they are inset from every top's rim, and a sloped top has none).
	solid.collision_layer = Layers.STATIC_SAFE | Layers.SCENERY
	solid.collision_mask = 0
	add_child(solid)
	tops = StaticBody3D.new()
	tops.name = "DressingTops"
	tops.collision_layer = Layers.DEADLY
	tops.collision_mask = 0
	add_child(tops)
	# What a piece without a cap carries over the traffic (the beam of a sign
	# gantry, which may stand over a level's board: safe to stand on) is not
	# beside the road, and stays plain solid. Its feet are scenery like the rest.
	overhead = StaticBody3D.new()
	overhead.name = "DressingOverhead"
	overhead.collision_layer = Layers.STATIC_SAFE
	overhead.collision_mask = 0
	add_child(overhead)
	for p: Dictionary in dressing.placements:
		if p.piece in ["span", "pier"]:
			# These sit under the asphalt. They use their authored shapes
			# directly, without the cap used for roadside furniture.
			stats.shapes += support(tops, p.model, p.xform)
			continue
		if not bool(p.solid):
			continue
		var info := DressKit.piece(String(p.piece), int(p.lanes))
		var xf: Transform3D = p.xform
		var hull: Hull = info.hull
		if info.has("mesh_shape"):
			_shape(solid, info.mesh_shape, xf)
			continue
		if hull != null:
			for s: Dictionary in hull.shapes:
				var up: bool = not bool(info.cap) and _lowest(s.shape, s.xform) >= OVERHEAD
				_shape(overhead if up else solid, s.shape, xf * (s.xform as Transform3D))
		var boxes: Array = info.boxes
		for box: AABB in boxes:
			if hull == null:
				_shape(overhead if not bool(info.cap) and box.position.y >= OVERHEAD else solid, _box_shape(box.size), xf * Transform3D(Basis(), box.get_center()))
			if not bool(info.cap):
				continue
			# The cap: a little smaller than the shape's top, a little proud of it.
			var inset := Vector3(minf(0.15, box.size.x * 0.25), 0.0, minf(0.15, box.size.z * 0.25))
			var size := Vector3(box.size.x, CAP_THICK, box.size.z) - inset * 2.0
			_shape(tops, _box_shape(size), xf * Transform3D(Basis(), Vector3(box.get_center().x, box.end.y - CAP_THICK * 0.5 + 0.03, box.get_center().z)))

## The same kit holds up both the main road and cross traffic.
static func support(body: StaticBody3D, model: String, xf: Transform3D) -> int:
	var hull := Hull.of(model)
	for part in hull.shapes:
		var owner_id := body.create_shape_owner(body)
		body.shape_owner_set_transform(owner_id, xf * (part.xform as Transform3D))
		body.shape_owner_add_shape(owner_id, part.shape)
	return hull.shapes.size()

## The height of a hull shape's lowest point, in its piece's frame.
static func _lowest(shape: Shape3D, xf: Transform3D) -> float:
	var low := INF
	if shape is ConvexPolygonShape3D:
		for point: Vector3 in (shape as ConvexPolygonShape3D).points:
			low = minf(low, (xf * point).y)
	elif shape is BoxShape3D:
		var half: Vector3 = (shape as BoxShape3D).size * 0.5
		for i in 8:
			low = minf(low, (xf * Vector3(half.x * (1.0 if i & 1 else -1.0), half.y * (1.0 if i & 2 else -1.0), half.z * (1.0 if i & 4 else -1.0))).y)
	return low if low != INF else 0.0

func _shape(body: StaticBody3D, shape: Shape3D, xf: Transform3D) -> void:
	# All the shapes here are fixed in the body's frame. Register them
	# directly so the scene tree needn't visit thousands of static nodes.
	var owner_id := body.create_shape_owner(body)
	body.shape_owner_set_transform(owner_id, xf)
	body.shape_owner_add_shape(owner_id, shape)
	stats.shapes += 1

static func _box_shape(size: Vector3) -> BoxShape3D:
	var key := size.snapped(Vector3.ONE * 0.001)
	if not _box_shapes.has(key):
		var b := BoxShape3D.new()
		b.size = size
		_box_shapes[key] = b
	return _box_shapes[key]

## Every solid shape as a box in the world: [{xform, box (in that frame), piece, s}], for tests.
func solid_boxes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in dressing.placements:
		if not bool(p.solid):
			continue
		var info := DressKit.piece(String(p.piece), int(p.lanes))
		for box: AABB in info.boxes:
			out.append({"xform": p.xform, "box": box, "piece": String(p.piece), "s": float(p.s)})
	return out

## The ground: the far ground (water, the city floor) as one dark sheet under
## everything, and beside the road the raised ground of a theme that has one
## (a quay, the toll apron), following the road's own height.
func _ground() -> void:
	var road := dressing.run.road
	var path := road.path
	var low := INF
	var centre := Vector3.ZERO
	var n := 0
	var s := 0.0
	while s <= path.length:
		low = minf(low, path.point(s).y)
		centre += path.point(s)
		n += 1
		s += 50.0
	centre /= float(maxi(n, 1))
	var base := MeshInstance3D.new()
	base.name = "FarGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(12000.0, 12000.0)
	base.mesh = plane
	# World 1's far ground is dark water; a world whose first theme says so has its own (dry sand),
	# under the deepest of its themes' grounds (a gorge's bed is further down than the water was).
	var far_ground: Dictionary = DressKit.theme(String(dressing.stretches[0].theme)).get("far_ground", {})
	var below := BASE_BELOW
	if not far_ground.is_empty():
		for stretch: Dictionary in dressing.stretches:
			below = maxf(below, FAR_UNDER - float(DressKit.theme(String(stretch.theme)).ground.y))
	base.position = Vector3(centre.x, low - below, centre.z)
	var water := StandardMaterial3D.new()
	water.albedo_color = far_ground.get("colour", Color(0.015, 0.025, 0.045))
	water.roughness = float(far_ground.get("roughness", 0.22))
	water.metallic = 0.0
	water.metallic_specular = float(far_ground.get("specular", 0.6))
	base.material_override = water
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base)
	# Reuse the rendered triangles. Sand and the quay can be above the
	# level's fall limit, and the ground slopes between adjacent themes.
	_shape(tops, base.mesh.create_trimesh_shape(), base.transform)
	# Parallel offsets past the centre of a bend cross one another. Follow
	# the road only inside its tightest radius. Extend the outer edges
	# in one fixed direction, across the range of road headings, so the
	# extra width never folds back onto the playable strip.
	var width := GROUND_HALF
	var low_heading := path.heading(0.0)
	var high_heading := low_heading
	for piece: Dictionary in path.pieces:
		var k := float(piece.k)
		if k != 0.0:
			width = minf(width, 0.8 / absf(k))
		var heading := float(piece.h0) + k * float(piece.len)
		low_heading = minf(low_heading, heading)
		high_heading = maxf(high_heading, heading)
	var extension := Vector3.ZERO
	if high_heading - low_heading < PI:
		extension = Vector3.RIGHT.rotated(Vector3.UP, 0.5 * (low_heading + high_heading)) * (GROUND_HALF - width)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	s = floorf(dressing.from_s / GROUND_STEP) * GROUND_STEP
	while s < dressing.to_s:
		var s2 := s + GROUND_STEP
		var ga := dressing.ground_at(s)
		var gb := dressing.ground_at(s2)
		var theme := DressKit.theme(dressing.theme_at((s + s2) * 0.5))
		if maxf(ga, gb) > GROUND_DEEP or bool((theme.ground as Dictionary).get("draw", false)):
			var a := _ground_row(path, s, ga, width, extension)
			var b := _ground_row(path, s2, gb, width, extension)
			for j in a.size() - 1:
				for point: Vector3 in [a[j], b[j], b[j + 1], a[j], b[j + 1], a[j + 1]]:
					st.set_color(theme.ground.colour)
					st.set_normal(Vector3.UP)
					st.add_vertex(point)
			any = true
		s = s2
	if any:
		var near := MeshInstance3D.new()
		near.name = "NearGround"
		near.mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = float(far_ground.get("roughness", 0.7))
		mat.metallic_specular = float(far_ground.get("specular", 0.5))
		near.material_override = mat
		near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(near)
		_shape(tops, near.mesh.create_trimesh_shape(), near.transform)

static func _ground_row(path: RoadPath, s: float, height: float, width: float, extension: Vector3) -> Array[Vector3]:
	var centre := path.point(s) + Vector3.UP * height
	var side := path.right(s) * width
	if extension == Vector3.ZERO:
		return [centre - side, centre + side]
	return [centre - side - extension, centre - side, centre + side, centre + side + extension]
