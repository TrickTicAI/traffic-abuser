## One road: a RoadPath centre line with lanes, built as a single static body
## on the deadly layer (touching the road ends the attempt; wheels and wrecks
## rest on it). Lanes are numbered from the left, 3.6 m apart. Gaps are
## stretches with no surface at all: vehicles fly or fall there.
class_name Road
extends Node3D

const LANE_WIDTH := 3.6
const STEP := 4.0                 # metres between cross sections of the built surface
const SHOULDER := 1.2             # paved width outside the outer lanes

var path: RoadPath
var lanes := 3
var gaps: Array = []              # [[s0, s1], ...]
var from_s := -80.0               # the surface starts before the path's origin, for traffic spawned behind
var to_s := 0.0
var median := 0.0                 # extra paved width on the left of lane 0 (a median strip), metres
var body: StaticBody3D
var _shared_edges := {}          # side -> [start, end, shoulder width]

func setup(p_path: RoadPath, p_lanes: int, p_gaps: Array = [], p_from_s := -80.0, p_to_s := NAN, p_median := 0.0) -> void:
	path = p_path
	lanes = p_lanes
	gaps = p_gaps
	median = p_median
	from_s = p_from_s
	to_s = path.length + 120.0 if is_nan(p_to_s) else p_to_s
	_build()

## Metres to the right of the centre line of a lane's middle.
func lane_offset(lane: int) -> float:
	return (float(lane) - float(lanes - 1) * 0.5) * LANE_WIDTH

## The lane whose middle is nearest to a sideways offset.
func lane_at(side: float) -> int:
	return clampi(roundi(side / LANE_WIDTH + float(lanes - 1) * 0.5), 0, lanes - 1)

func half_width() -> float:
	return float(lanes) * LANE_WIDTH * 0.5 + SHOULDER

## Called before setup for adjacent decks. The gap is measured between
## lane lines, so the two shoulders must share it. Leave daylight between
## kerbs, including the error from the two roads' independent chord grids.
func share_edge(side: float, start: float, end: float, gap: float) -> void:
	_shared_edges[side] = Vector3(start, end, clampf((gap - 0.3) * 0.5, 0.0, SHOULDER))

func shoulder_at(s: float, side: float) -> float:
	if not _shared_edges.has(side) or is_nan(s):
		return SHOULDER
	var edge: Vector3 = _shared_edges[side]
	var away := maxf(edge.x - s, s - edge.y)
	return lerpf(edge.z, SHOULDER, smoothstep(12.0, 48.0, away))

## The paved edges, metres right of the centre line (the left one is negative).
func left_edge(s := NAN) -> float:
	return -float(lanes) * LANE_WIDTH * 0.5 - shoulder_at(s, -1.0) - median

func right_edge(s := NAN) -> float:
	return float(lanes) * LANE_WIDTH * 0.5 + shoulder_at(s, 1.0)

func has_surface(s: float) -> bool:
	if s < from_s or s > to_s:
		return false
	for g: Array in gaps:
		if s > float(g[0]) and s < float(g[1]):
			return false
	return true

## Distance along the road of the point nearest to `world`, refined from a
## previous value (cheap enough to call every tick for every vehicle).
func track_s(world: Vector3, guess: float) -> float:
	var s := guess
	for i in 3:
		var previous := s
		s += path.displacement(world, s, false)
		if s == previous:
			break
	return s

## How far `world` is to the right of the centre line at s.
func side_at(world: Vector3, s: float) -> float:
	return path.displacement(world, s, true)

## A frame on the road surface at s, `side` metres right of the centre line:
## origin on the surface, -Z along the road, +Y up from it.
func frame(s: float, side := 0.0) -> Transform3D:
	return path.frame(s, side)

## A pavement has a single source of triangles for drawing and physics.
## The asphalt closes over the flange of the port's imported span. Only the
## painted lines are a second, non-colliding surface of the same mesh.
class Deck:
	const THICKNESS := 0.4
	const ASPHALT := Color(0.16, 0.17, 0.19)
	const PAINT := Color(0.75, 0.75, 0.7)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var stripes := PackedVector3Array()
	var stripe_normals := PackedVector3Array()

	func quad(q: Array, n: Vector3, c: Color) -> void:
		for i in [0, 1, 2, 0, 2, 3]:
			vertices.append(q[i])
			normals.append(n)
			colors.append(c)

	func paint(q: Array, n: Vector3) -> void:
		for i in [0, 1, 2, 0, 2, 3]:
			stripes.append(q[i])
			stripe_normals.append(n)

	## Edges follow the top face clockwise. Reverse them on the wall so
	## Jolt and backface culling agree which side is outside.
	func wall(a: Vector3, b: Vector3, depth := THICKNESS) -> void:
		var drop := Vector3.DOWN * depth
		quad([b, a, a + drop, b + drop], (b - a).cross(Vector3.DOWN).normalized(), ASPHALT * 0.7)

	func slab(q: Array, n: Vector3, tone: Color) -> void:
		quad(q, n, tone)
		var drop := Vector3.DOWN * THICKNESS
		quad([q[0] + drop, q[3] + drop, q[2] + drop, q[1] + drop], -n, ASPHALT * 0.6)

	func build(parent: Node3D, body_name: String) -> StaticBody3D:
		var body := StaticBody3D.new()
		body.name = body_name
		body.collision_layer = Layers.DEADLY
		body.collision_mask = 0
		parent.add_child(body)
		if vertices.is_empty():
			return body
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(vertices)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.9
		var mesh := ArrayMesh.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, mat)
		if not stripes.is_empty():
			var white := PackedColorArray()
			white.resize(stripes.size())
			white.fill(PAINT)
			arrays[Mesh.ARRAY_VERTEX] = stripes
			arrays[Mesh.ARRAY_NORMAL] = stripe_normals
			arrays[Mesh.ARRAY_COLOR] = white
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(1, mat)
		var mi := MeshInstance3D.new()
		mi.name = "RoadMesh"
		mi.mesh = mesh
		parent.add_child(mi)
		return body

## Supplied before setup. Side lanes use the same section planes as the main
## road, including their exact ends, grade breaks, junctions and gap banks.
var side_lanes: Array = []
var side_half := 0.0
var side_shoulder := 0.0
var junctions: Array[Vector2] = []
var sections: Array[float] = []

func in_junction(start: float, end: float) -> bool:
	for span in junctions:
		if start < span.y and end > span.x:
			return true
	return false

func _sections() -> Array[float]:
	var cuts: Array[float] = [from_s, to_s]
	var s := from_s + STEP
	while s < to_s:
		cuts.append(s)
		s += STEP
	for gap: Array in gaps:
		cuts.append(gap[0])
		cuts.append(gap[1])
	for span in junctions:
		cuts.append(span.x)
		cuts.append(span.y)
	for lane: Array in side_lanes:
		cuts.append(lane[0])
		cuts.append(lane[1])
		cuts.append(lane[4])
		var nose := float(lane.back())
		if lane.size() > 5:
			cuts.append(nose)
		# Where the approaching lane first meets the shoulder.
		var side: Callable = lane[2]
		var begin := absf(float(side.call(lane[0]))) - side_half
		var end := absf(float(side.call(nose))) - side_half
		if begin > half_width() and end < half_width():
			cuts.append(lerpf(lane[0], nose, inverse_lerp(begin, end, half_width())))
	cuts.sort()
	return cuts

func _build() -> void:
	var deck := Deck.new()
	sections = _sections()
	for i in range(1, sections.size()):
		var s := sections[i - 1]
		var s2 := sections[i]
		if s2 - s < 0.001:
			continue
		var mid := (s + s2) * 0.5
		var paved := has_surface(mid)
		var at_cross := in_junction(s, s2)
		var a := path.frame(s)
		var b := path.frame(s2)
		var slab := int(floorf(s / STEP))
		var tone := 1.0 if slab % 2 == 0 else 1.18
		var joined_left := at_cross
		var joined_right := at_cross
		for lane: Array in side_lanes:
			if mid < float(lane[0]) or mid > float(lane[1]):
				continue
			if _side_slab(deck, lane, a, b, s, s2, paved, tone):
				if float((lane[2] as Callable).call(mid)) > 0.0:
					joined_right = true
				else:
					joined_left = true
		if not paved:
			continue
		var q := [a * Vector3(left_edge(s), 0, 0), b * Vector3(left_edge(s2), 0, 0),
			b * Vector3(right_edge(s2), 0, 0), a * Vector3(right_edge(s), 0, 0)]
		if not joined_left:
			deck.wall(q[0], q[1])
		if not joined_right:
			deck.wall(q[2], q[3])
		if s == from_s:
			deck.wall(q[3], q[0])
		elif not has_surface(s - 0.001):
			deck.wall(q[3], q[0], 8.0)
		if s2 == to_s:
			deck.wall(q[1], q[2])
		elif not has_surface(s2 + 0.001):
			deck.wall(q[1], q[2], 8.0)
		if median > 0.0:
			var m0 := a * Vector3(left_edge(s) + median, 0, 0)
			var m1 := b * Vector3(left_edge(s2) + median, 0, 0)
			deck.slab([q[0], q[1], m1, m0], a.basis.y, Color(0.3, 0.3, 0.31) * (1.0 if slab % 2 == 0 else 1.1))
			q[0] = m0
			q[1] = m1
		deck.slab(q, a.basis.y, Deck.ASPHALT * tone)
		if at_cross:
			continue
		for k in lanes + 1:
			if k != 0 and k != lanes and slab % 3 != 0:
				continue
			var x := (float(k) - float(lanes) * 0.5) * LANE_WIDTH
			deck.paint([a * Vector3(x - 0.08, 0.012, 0), b * Vector3(x - 0.08, 0.012, 0),
				b * Vector3(x + 0.08, 0.012, 0), a * Vector3(x + 0.08, 0.012, 0)], a.basis.y)
	body = deck.build(self, "RoadBody")

## Trim the inner shoulder at the main edge instead of laying two coplanar
## strips over each other. No wall inside a flush join. An exit that drops
## away gets its own inner wall and a small reveal below the shoulder.
func _side_slab(deck: Deck, lane: Array, a: Transform3D, b: Transform3D, s: float, s2: float, paved: bool, tone: float) -> bool:
	var side: Callable = lane[2]
	var height: Callable = lane[3]
	var x0 := float(side.call(s))
	var x1 := float(side.call(s2))
	var h0 := float(height.call(s))
	var h1 := float(height.call(s2))
	var left := x0 < 0.0
	var edge0 := -left_edge(s) if left else right_edge(s)
	var edge1 := -left_edge(s2) if left else right_edge(s2)
	var inner0 := maxf(absf(x0) - side_half, edge0 + minf(-h0, 0.1))
	var inner1 := maxf(absf(x1) - side_half, edge1 + minf(-h1, 0.1))
	var join := paved and h0 == 0.0 and h1 == 0.0 and is_equal_approx(inner0, edge0) and is_equal_approx(inner1, edge1)
	# Height is vertical in the plan. Pitching a deep exit's offset
	# with the main road would slide its end metres along a steep grade.
	var outside := side_half + side_shoulder
	var q := [a * Vector3(x0 - outside if left else inner0, 0, 0) + Vector3.UP * h0,
		b * Vector3(x1 - outside if left else inner1, 0, 0) + Vector3.UP * h1,
		b * Vector3(-inner1 if left else x1 + outside, 0, 0) + Vector3.UP * h1,
		a * Vector3(-inner0 if left else x0 + outside, 0, 0) + Vector3.UP * h0]
	deck.slab(q, a.basis.y, Color(0.2, 0.21, 0.24) * tone)
	# Carry a continuous edge line round the outside of the branch.
	# Follow the falling slab, not the height of the main carriageway.
	var dir := -1.0 if left else 1.0
	var edge_a: Vector3 = q[0 if left else 3] + Vector3.UP * 0.012
	var edge_b: Vector3 = q[1 if left else 2] + Vector3.UP * 0.012
	edge_a -= a.basis.x * dir * side_shoulder
	edge_b -= b.basis.x * dir * side_shoulder
	deck.paint([edge_a - a.basis.x * 0.08, edge_b - b.basis.x * 0.08,
		edge_b + b.basis.x * 0.08, edge_a + a.basis.x * 0.08], a.basis.y)
	if left or not join:
		deck.wall(q[0], q[1])
	if not left or not join:
		deck.wall(q[2], q[3])
	if s == float(lane[0]):
		deck.wall(q[3], q[0])
	if s2 == float(lane[1]):
		deck.wall(q[1], q[2])
	return join
