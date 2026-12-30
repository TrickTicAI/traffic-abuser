## A vehicle's collision hull: a small set of convex shapes authored beside its
## model in assets/models/<kind>.hull.json. The same data builds the physics
## shapes and answers "is this point inside the vehicle" for the tests, so the
## never-inside check and the simulation cannot drift apart.
##
## File format (metres, vehicle frame: x right, y up, front toward -z, origin
## on the road under the vehicle's centre):
##   {
##     "kind": "van",
##     "mass_kg": 5000,
##     "center_of_mass": [0, 0.9, 0.2],
##     "wheels": {"half_track": 1.12, "front_z": -2.6, "rear_z": 2.4},
##     "shapes": [
##       {"name": "cargo", "type": "box", "center": [0, 1.75, 0.95], "size": [2.5, 2.9, 5.1], "rot_x_deg": 0},
##       {"name": "cab", "type": "prism", "axis": "x", "center": 0.0, "depth": 2.4,
##        "outline": [[-3.5, 0.3], [-1.6, 0.3], [-1.6, 2.5], [-3.2, 2.5]]}
##     ],
##     "tops": [{"name": "roof", "x0": -1.25, "x1": 1.25, "z0": -1.6, "z1": 3.5, "y0": 3.2, "y1": 3.2}],
##     "cargo": [{"model": "crate", "center": [0, 2.05, 4.9], "size": [1.3, 1.3, 1.3]}]
##   }
## A prism is a convex 2D outline extruded along an axis. Axis "x": the outline
## is [z, y] pairs (a side profile) extruded across the width, centred on
## x = center. Axis "z": the outline is [x, y] pairs (a cross section) extruded
## along the length, centred on z = center. "tops" are the walkable surfaces
## (y0 at z0, y1 at z1, so a ramp is one entry); bots and tests read them. A
## top with "cargo": true is the top of strapped cargo and goes with a spill.
## "cargo" boxes ride as part of the hull until the vehicle spills them.
## Other keys (axles, looks_only, road_parts, closures) document the hull for
## tests/hulls.gd and are not read here.
class_name Hull
extends RefCounted

var kind := ""
var mass := 5000.0
var center_of_mass := Vector3(0, 0.9, 0)
var half_track := 1.1
var front_z := -2.5
var rear_z := 2.5
var shapes: Array[Dictionary] = []      # {name, type, shape: Shape3D, xform: Transform3D, + sdf data}
var tops: Array[Dictionary] = []
var cargo: Array[Dictionary] = []
var aabb := AABB()

static var _cache := {}

static func of(p_kind: String) -> Hull:
	if not _cache.has(p_kind):
		_cache[p_kind] = _load("res://assets/models/%s.hull.json" % p_kind)
	return _cache[p_kind]

static func _vec3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

static func _load(path: String) -> Hull:
	var text := FileAccess.get_file_as_string(path)
	assert(not text.is_empty(), "missing hull file " + path)
	var data: Dictionary = JSON.parse_string(text)
	var h := Hull.new()
	h.kind = data.kind
	h.mass = float(data.mass_kg)
	h.center_of_mass = _vec3(data.center_of_mass)
	h.half_track = float(data.wheels.half_track)
	h.front_z = float(data.wheels.front_z)
	h.rear_z = float(data.wheels.rear_z)
	for s: Dictionary in data.shapes:
		h.shapes.append(_make_shape(s))
	for c: Dictionary in data.get("cargo", []):
		h.cargo.append({"model": String(c.get("model", "crate")), "center": _vec3(c.center), "size": _vec3(c.size)})
	for t: Dictionary in data.get("tops", []):
		h.tops.append(t)
	var first := true
	for s in h.shapes:
		for p: Vector3 in s.corners:
			if first:
				h.aabb = AABB(p, Vector3.ZERO)
				first = false
			else:
				h.aabb = h.aabb.expand(p)
	return h

static func _make_shape(s: Dictionary) -> Dictionary:
	var out := {"name": String(s.get("name", "")), "type": String(s.type)}
	if s.type == "box":
		var size := _vec3(s.size)
		var box := BoxShape3D.new()
		box.size = size
		var xf := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(float(s.get("rot_x_deg", 0.0)))), _vec3(s.center))
		out.shape = box
		out.xform = xf
		out.half = size * 0.5
		out.inverse = xf.affine_inverse()
		var corners: Array[Vector3] = []
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					corners.append(xf * (Vector3(sx, sy, sz) * size * 0.5))
		out.corners = corners
	elif s.type == "prism":
		var axis := String(s.axis)
		var centre := float(s.get("center", 0.0))
		var depth := float(s.depth)
		var outline: Array[Vector2] = []
		for p: Array in s.outline:
			outline.append(Vector2(float(p[0]), float(p[1])))
		# Counter-clockwise order, so each edge's outward normal is (dy, -dx).
		var area := 0.0
		for i in outline.size():
			var a := outline[i]
			var b := outline[(i + 1) % outline.size()]
			area += a.x * b.y - b.x * a.y
		if area < 0.0:
			outline.reverse()
		var points := PackedVector3Array()
		var corners: Array[Vector3] = []
		for p in outline:
			for side in [-0.5, 0.5]:
				var w: Vector3 = Vector3(centre + side * depth, p.y, p.x) if axis == "x" else Vector3(p.x, p.y, centre + side * depth)
				points.append(w)
				corners.append(w)
		var convex := ConvexPolygonShape3D.new()
		convex.points = points
		out.shape = convex
		out.xform = Transform3D.IDENTITY
		out.axis = axis
		out.centre = centre
		out.half_depth = depth * 0.5
		out.outline = outline
		out.corners = corners
	else:
		assert(false, "unknown hull shape type " + String(s.type))
	return out

## Add the hull's collision shapes to a physics body. Returns the shape nodes.
func attach(body: CollisionObject3D) -> Array[CollisionShape3D]:
	var nodes: Array[CollisionShape3D] = []
	for s in shapes:
		var cs := CollisionShape3D.new()
		cs.name = "Hull_" + String(s.name)
		cs.shape = s.shape
		cs.transform = s.xform
		body.add_child(cs)
		nodes.append(cs)
	return nodes

## Signed distance from a point in the vehicle's frame to the hull: negative
## inside, positive outside (exact for boxes and prisms).
func sdf(local: Vector3) -> float:
	var best := INF
	for s in shapes:
		best = minf(best, shape_sdf(s, local))
	return best

## Name of the hull shape a point is deepest inside ("" when outside all).
func shape_at(local: Vector3) -> String:
	var best := 0.0
	var name := ""
	for s in shapes:
		var d := shape_sdf(s, local)
		if d < best:
			best = d
			name = s.name
	return name

static func shape_sdf(s: Dictionary, local: Vector3) -> float:
	if s.type == "box":
		var q: Vector3 = s.inverse * local
		var d: Vector3 = q.abs() - s.half
		return Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0.0)
	var p2: Vector2
	var along: float
	if s.axis == "x":
		p2 = Vector2(local.z, local.y)
		along = local.x - s.centre
	else:
		p2 = Vector2(local.x, local.y)
		along = local.z - s.centre
	var d2 := _polygon_sdf(s.outline, p2)
	var d1 := absf(along) - float(s.half_depth)
	return Vector2(maxf(d2, 0.0), maxf(d1, 0.0)).length() + minf(maxf(d2, d1), 0.0)

## Signed distance to a convex counter-clockwise polygon.
static func _polygon_sdf(outline: Array[Vector2], p: Vector2) -> float:
	var inside := true
	var best_sq := INF
	var worst := -INF
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var e := b - a
		var w := p - a
		var plane := (e.y * w.x - e.x * w.y) / e.length()   # distance outside this edge
		worst = maxf(worst, plane)
		if plane > 0.0:
			inside = false
		var t := clampf(w.dot(e) / e.length_squared(), 0.0, 1.0)
		best_sq = minf(best_sq, (w - e * t).length_squared())
	return worst if inside else sqrt(best_sq)

## Height of the highest walkable top under (x, z) in the vehicle frame, or
## -INF when there is none. Tops marked "cargo" (the tops of strapped cargo)
## count only while `with_cargo` is true.
func top_height(x: float, z: float, with_cargo := true) -> float:
	var best := -INF
	for t in tops:
		if not with_cargo and bool(t.get("cargo", false)):
			continue
		if x >= float(t.x0) and x <= float(t.x1) and z >= float(t.z0) and z <= float(t.z1):
			var k := (z - float(t.z0)) / maxf(float(t.z1) - float(t.z0), 0.001)
			best = maxf(best, lerpf(float(t.y0), float(t.y1), k))
	return best
