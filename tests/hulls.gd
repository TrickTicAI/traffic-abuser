## Collision hulls against their models: every vehicle's assets/models/<kind>.hull.json
## (loaded by src/hull.gd) checked against the drawn <kind>.glb, plus the
## crate.glb cargo the flatbed carries. Rules from the design notes,
## "Player and vehicle physics".
##
## 1. Look, mesh to hull. Every triangle of the model is sampled (vertices and a
##    barycentric grid at most SAMPLE apart, so a 0.2 m feature always has
##    samples). Each sample must lie inside the hull or within TOL_TOP of it when
##    it sits on a walkable top (in a `tops` rectangle at or above its height),
##    TOL_SIDE otherwise. Exempt: the wheels listed in "axles" (no collision; the
##    vehicle rides on wheel rays), "road_parts" (looks entirely below the hull
##    bottom, like wheels) and "looks_only" regions, each with a reason and at
##    most LOOKS_MAX thick (thickness = the region's smallest extent).
## 2. Look, hull to mesh. Every exposed hull face is sampled at most SAMPLE apart
##    (faces buried in or flush against another shape are skipped); each sample needs
##    model surface within the same tolerance (TOL_TOP on a listed top), except
##    samples inside a listed "closures" region (with a reason).
##    Every listed exception must exempt something, so stale entries fail.
## 3. Tops. Every point of every `tops` rectangle is on the hull surface (on it,
##    open above, solid below), with model surface within TOL_TOP. Conversely,
##    every exposed upward hull face that a standing player fits on and that is
##    flat over at least 0.6 x 0.6 m is inside a listed top.
## 4. Never inside. Capsule placements (radius CAPSULE_R, both heights, always
##    upright) are scanned on a SCAN grid of columns through and 1 m around the
##    hull, exactly in height: in each column the hull dilated by the radius is a
##    set of intervals, so the free axis positions are exact gaps. A placement
##    that fits in a gap is ENCLOSED when
##      (a) the hull itself lies straight above it and straight below it (or it
##          stands on the road under the vehicle): a pocket inside or under the
##          vehicle, or
##      (b) it stands on hull or road with hull within SLOT_SHELL of the capsule
##          on both sides along x or along z, at its feet, middle and head: a
##          crevice narrower than 2 * (CAPSULE_R + SLOT_SHELL) = 1.18 m, too tight
##          to turn round or climb out of.
##    The old carrier bug was a hollow between its decks: a player standing on
##    the lower deck had the upper deck straight above the head and the lower
##    deck straight below the feet, which is (a). The test proves this bites by
##    removing the carrier's "between_decks" shape from a copy of the data and
##    requiring enclosed placements at both heights; a trench fixture proves (b).
##    Limit: a pocket whose free axis region is narrower than SCAN in x or z can
##    fall between grid columns.
## 5. Sanity. Shapes are valid convex shapes, the lowest hull face is at BOTTOM
##    (within BOTTOM_SLACK), wheels sit inside the footprint and match "axles",
##    no file is still marked provisional.
##
## Run with `-- --verbose` for clustered violation reports while authoring.
extends SceneTree

const KINDS := ["van", "carrier", "tanker", "flatbed", "sweeper"]
const TOL_TOP := 0.10
const TOL_SIDE := 0.15
const LOOKS_MAX := 0.25
const BOTTOM := 0.30
const BOTTOM_SLACK := 0.02
const SAMPLE := 0.08
const CAPSULE_R := 0.34
const CAPSULE_HEIGHTS := [1.8, 1.0]
const SCAN := 0.1
const SCAN_MARGIN := 1.0
const SLOT_SHELL := 0.25
const CELL := 0.25
const REACH := 0.3
const FLAT := 0.3            # half size of the flat area a walkable top needs
const NEGATIVE_FILL := "between_decks"

var verbose := false
var check: Check


## The model's triangles in the vehicle frame, with a uniform grid for
## nearest-surface queries.
class Tris:
	var v := PackedVector3Array()
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var cells := {}

	func add(root: Node, offset: Vector3) -> void:
		_collect(root, Transform3D(Basis.IDENTITY, offset))

	func _collect(n: Node, xf: Transform3D) -> void:
		var t := xf
		if n is Node3D:
			t = xf * (n as Node3D).transform
		if n is MeshInstance3D:
			var m := (n as MeshInstance3D).mesh
			for si in m.get_surface_count():
				if m.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
					continue
				var arr := m.surface_get_arrays(si)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var idx = arr[Mesh.ARRAY_INDEX]
				if idx == null or (idx as PackedInt32Array).is_empty():
					for i in verts.size():
						v.append(t * verts[i])
				else:
					for i: int in idx:
						v.append(t * verts[i])
		for c in n.get_children():
			_collect(c, t)

	func build() -> void:
		var n := v.size() / 3
		lo.resize(n)
		hi.resize(n)
		for i in n:
			var a := v[i * 3]
			var b := v[i * 3 + 1]
			var c := v[i * 3 + 2]
			lo[i] = a.min(b).min(c)
			hi[i] = a.max(b).max(c)
			var c0 := Vector3i(((lo[i] - Vector3.ONE * REACH) / CELL).floor())
			var c1 := Vector3i(((hi[i] + Vector3.ONE * REACH) / CELL).floor())
			for x in range(c0.x, c1.x + 1):
				for y in range(c0.y, c1.y + 1):
					for z in range(c0.z, c1.z + 1):
						var key := Vector3i(x, y, z)
						if not cells.has(key):
							cells[key] = []
						(cells[key] as Array).append(i)

	func count() -> int:
		return v.size() / 3

	## Distance from p to the nearest triangle, capped at REACH.
	func distance(p: Vector3) -> float:
		var key := Vector3i((p / CELL).floor())
		if not cells.has(key):
			return REACH
		var best_sq := REACH * REACH
		var best := REACH
		for i: int in cells[key]:
			var l := lo[i]
			var h := hi[i]
			if p.x < l.x - best or p.x > h.x + best or p.y < l.y - best or p.y > h.y + best or p.z < l.z - best or p.z > h.z + best:
				continue
			var d := _tri_dist_sq(p, v[i * 3], v[i * 3 + 1], v[i * 3 + 2])
			if d < best_sq:
				best_sq = d
				best = sqrt(d)
				if best < 0.005:
					break
		return best

	## Squared distance from p to triangle abc (Ericson, Real-Time Collision Detection 5.1.5).
	static func _tri_dist_sq(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
		var ab := b - a
		var ac := c - a
		var ap := p - a
		var d1 := ab.dot(ap)
		var d2 := ac.dot(ap)
		if d1 <= 0.0 and d2 <= 0.0:
			return ap.length_squared()
		var bp := p - b
		var d3 := ab.dot(bp)
		var d4 := ac.dot(bp)
		if d3 >= 0.0 and d4 <= d3:
			return bp.length_squared()
		var vc := d1 * d4 - d3 * d2
		if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
			return (p - (a + ab * (d1 / (d1 - d3)))).length_squared()
		var cp := p - c
		var d5 := ab.dot(cp)
		var d6 := ac.dot(cp)
		if d6 >= 0.0 and d5 <= d6:
			return cp.length_squared()
		var vb := d5 * d2 - d1 * d6
		if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
			return (p - (a + ac * (d2 / (d2 - d6)))).length_squared()
		var va := d3 * d6 - d5 * d4
		if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
			return (p - (b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6))))).length_squared()
		var sum := va + vb + vc
		if absf(sum) < 1e-12:
			return minf(ap.length_squared(), minf(bp.length_squared(), cp.length_squared()))
		return (p - (a + ab * (vb / sum) + ac * (vc / sum))).length_squared()


func _initialize() -> void:
	verbose = "--verbose" in OS.get_cmdline_user_args()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	check = Check.new("hulls")
	var crate := _scene_tris("crate", Vector3.ZERO)
	for kind: String in KINDS:
		if only != "" and kind != only:
			continue
		_check_vehicle(kind, crate)
	if only == "" or only == "carrier":
		_negative_carrier()
	_negative_slot()
	check.finish(self)


func _scene_tris(model: String, offset: Vector3) -> Tris:
	var t := Tris.new()
	var root: Node = (load("res://assets/models/%s.glb" % model) as PackedScene).instantiate()
	t.add(root, offset)
	root.free()
	return t


## Everything the checks need about one vehicle: the loader's Hull, the raw
## data (for the exception lists), the composite shapes (hull plus strapped
## cargo) and each shape as a prism.
func _vehicle(kind: String, data: Dictionary, drop := "") -> Dictionary:
	var h := Hull.new()
	for s: Dictionary in data.shapes:
		if String(s.get("name", "")) != drop:
			h.shapes.append(Hull._make_shape(s))
	var body: Array = h.shapes.duplicate()
	var all: Array = h.shapes.duplicate()
	for c: Dictionary in data.get("cargo", []):
		all.append(Hull._make_shape({"name": "cargo", "type": "box", "center": c.center, "size": c.size}))
	var prisms: Array = []
	for s: Dictionary in all:
		prisms.append(_prism_of(s))
	return {"kind": kind, "data": data, "body": body, "all": all, "prisms": prisms}


static func _sdf(shapes: Array, p: Vector3) -> float:
	var best := INF
	for s: Dictionary in shapes:
		best = minf(best, Hull.shape_sdf(s, p))
	return best


## Any hull shape as a prism (a box turns only about x, so it is a prism along x).
static func _prism_of(s: Dictionary) -> Dictionary:
	if s.type == "prism":
		return {"axis": s.axis, "centre": float(s.centre), "hd": float(s.half_depth), "outline": s.outline}
	var xf: Transform3D = s.xform
	var half: Vector3 = s.half
	var pts: Array[Vector2] = []
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var w: Vector3 = xf * Vector3(0.0, sy * half.y, sz * half.z)
			pts.append(Vector2(w.z, w.y))
	var c := (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return (a - c).angle() < (b - c).angle())
	return {"axis": "x", "centre": xf.origin.x, "hd": half.x, "outline": pts}


static func _vec3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# ---------------------------------------------------------------- exceptions

## Index of the first region (looks_only or closures entry) that holds p, or -1.
static func _region_at(regions: Array, p: Vector3, n := Vector3.ZERO) -> int:
	for i in regions.size():
		var r: Dictionary = regions[i]
		var facing := String(r.get("facing", ""))
		if facing == "down" and n.y > -0.7:
			continue
		if facing == "up" and n.y < 0.7:
			continue
		if facing == "side" and absf(n.y) > 0.7:
			continue
		var lo := _vec3(r.min)
		var hi := _vec3(r.max)
		var q := p
		if _inside(q, lo, hi):
			return i
		if bool(r.get("mirror_x", false)):
			q.x = -q.x
			if _inside(q, lo, hi):
				return i
	return -1


static func _inside(p: Vector3, lo: Vector3, hi: Vector3) -> bool:
	return p.x >= lo.x and p.x <= hi.x and p.y >= lo.y and p.y <= hi.y and p.z >= lo.z and p.z <= hi.z


## True when p is part of a listed wheel (tyre, rim, hub and cap).
static func _on_wheel(axles: Array, p: Vector3) -> bool:
	for a: Dictionary in axles:
		var r := float(a.radius)
		var half_w := float(a.width) * 0.5 + 0.08
		if absf(absf(p.x) - float(a.half_track)) > half_w:
			continue
		if Vector2(p.y - r, p.z - float(a.z)).length() <= r + 0.03:
			return true
	return false


func _top_at(tops: Array, p: Vector3) -> float:
	var best := -INF
	for t: Dictionary in tops:
		if p.x >= float(t.x0) - 1e-4 and p.x <= float(t.x1) + 1e-4 and p.z >= float(t.z0) - 1e-4 and p.z <= float(t.z1) + 1e-4:
			var k := clampf((p.z - float(t.z0)) / maxf(float(t.z1) - float(t.z0), 0.001), 0.0, 1.0)
			best = maxf(best, lerpf(float(t.y0), float(t.y1), k))
	return best


# ---------------------------------------------------------------- one vehicle

func _check_vehicle(kind: String, crate: Tris) -> void:
	var path := "res://assets/models/%s.hull.json" % kind
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var hull := Hull._load(path)
	var v := _vehicle(kind, data)
	var tris := _scene_tris(kind, Vector3.ZERO)
	for c: Dictionary in data.get("cargo", []):
		var root: Node = (load("res://assets/models/%s.glb" % String(c.get("model", "crate"))) as PackedScene).instantiate()
		tris.add(root, _vec3(c.center))
		root.free()
	tris.build()
	var started := Time.get_ticks_msec()
	print("== %s: %d shapes, %d cargo boxes, %d triangles" % [kind, hull.shapes.size(), data.get("cargo", []).size(), tris.count()])
	check.ok("%s: not provisional" % kind, not data.has("provisional"))
	_check_sanity(v, hull)
	_check_mesh_to_hull(v, tris)
	_check_hull_to_mesh(v, tris)
	_check_tops(v, tris)
	var enclosed := _scan(v, kind)
	for i in CAPSULE_HEIGHTS.size():
		check.ok("%s: no enclosed capsule space (height %.1f m)" % [kind, CAPSULE_HEIGHTS[i]], enclosed[i] == 0, "%d enclosed placements" % enclosed[i])
	check.fact("%s_enclosed_placements" % kind, enclosed)
	if verbose:
		print("   (%s took %d ms)" % [kind, Time.get_ticks_msec() - started])


func _check_sanity(v: Dictionary, hull: Hull) -> void:
	var kind: String = v.kind
	var data: Dictionary = v.data
	var bad := []
	for s: Dictionary in data.shapes:
		if s.type == "box":
			var size := _vec3(s.size)
			if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
				bad.append(s.name)
		elif s.type == "prism":
			var o: Array = s.outline
			if o.size() < 3 or float(s.depth) <= 0.0 or not (String(s.axis) in ["x", "z"]):
				bad.append(s.name)
				continue
			var sign := 0.0
			var area := 0.0
			for i in o.size():
				var a := Vector2(o[i][0], o[i][1])
				var b := Vector2(o[(i + 1) % o.size()][0], o[(i + 1) % o.size()][1])
				var c := Vector2(o[(i + 2) % o.size()][0], o[(i + 2) % o.size()][1])
				var cross := (b - a).cross(c - b)
				area += a.cross(b)
				if absf(cross) < 1e-6 or (sign != 0.0 and signf(cross) != sign):
					bad.append(s.name)
					break
				sign = signf(cross)
			if absf(area) < 0.02:
				bad.append(s.name)
		else:
			bad.append(s.name)
	check.ok("%s: every shape is a valid convex box or prism" % kind, bad.is_empty(), "invalid: %s" % [bad])
	check.at_most("%s: at most 12 shapes" % kind, data.shapes.size(), 12)
	check.close("%s: lowest hull face (m)" % kind, hull.aabb.position.y, BOTTOM, BOTTOM_SLACK)
	# Wheels: inside the footprint, and the middle of the listed axle groups.
	var inside := true
	for z in [hull.front_z, hull.rear_z]:
		for x in [-hull.half_track, hull.half_track]:
			var hit := false
			for p: Dictionary in v.prisms:
				var iv := _column(p, x, z, 0.0)
				if iv.x <= iv.y:
					hit = true
			inside = inside and hit
	check.ok("%s: wheel positions inside the hull footprint" % kind, inside and hull.front_z < hull.rear_z)
	var axles: Array = data.get("axles", [])
	var groups := {"front": [], "rear": []}
	var tracks := []
	for a: Dictionary in axles:
		groups[String(a.group)].append(float(a.z))
		tracks.append(float(a.half_track))
	var ok: bool = not (groups.front as Array).is_empty() and not (groups.rear as Array).is_empty()
	if ok:
		var f := 0.0
		for z: float in groups.front:
			f += z
		var r := 0.0
		for z: float in groups.rear:
			r += z
		f /= groups.front.size()
		r /= groups.rear.size()
		ok = absf(f - hull.front_z) < 0.01 and absf(r - hull.rear_z) < 0.01
		ok = ok and hull.half_track >= tracks.min() - 0.005 and hull.half_track <= tracks.max() + 0.005
	check.ok("%s: wheels are the middle of the model's axle groups" % kind, ok, "front_z %.2f rear_z %.2f half_track %.2f" % [hull.front_z, hull.rear_z, hull.half_track])


## Model samples: rows parallel to each triangle's longest edge, at most SAMPLE
## apart along and across the rows (so every vertex and edge is included),
## deduplicated.
static func _mesh_samples(tris: Tris) -> PackedVector3Array:
	var out := PackedVector3Array()
	var seen := {}
	for i in tris.count():
		var t := [tris.v[i * 3], tris.v[i * 3 + 1], tris.v[i * 3 + 2]]
		var longest := 0
		for k in 3:
			if (t[(k + 1) % 3] - t[k]).length() > (t[(longest + 1) % 3] - t[longest]).length():
				longest = k
		var p0: Vector3 = t[longest]
		var p1: Vector3 = t[(longest + 1) % 3]
		var q: Vector3 = t[(longest + 2) % 3]
		var e := p1 - p0
		var height := 0.0
		if e.length() > 1e-9:
			height = (q - p0).cross(e).length() / e.length()
		var rows := maxi(1, ceili(height / SAMPLE))
		for r in rows + 1:
			var f := float(r) / rows
			var a := p0.lerp(q, f)
			var b := p1.lerp(q, f)
			var steps := maxi(1, ceili((b - a).length() / SAMPLE))
			for k in steps + 1:
				var p := a.lerp(b, float(k) / steps)
				var key := Vector3i((p * 500.0).round())
				if not seen.has(key):
					seen[key] = true
					out.append(p)
	return out


func _check_mesh_to_hull(v: Dictionary, tris: Tris) -> void:
	var kind: String = v.kind
	var data: Dictionary = v.data
	var looks: Array = data.get("looks_only", [])
	var road: Array = data.get("road_parts", [])
	var axles: Array = data.get("axles", [])
	var tops: Array = data.get("tops", [])
	var used_looks := {}
	var used_road := {}
	var worst_top := 0.0
	var worst_side := 0.0
	var wheel_out := 0.0
	var where := {}
	var bad := []
	var samples := _mesh_samples(tris)
	for p in samples:
		var d := _sdf(v.all, p)
		var top_y := _top_at(tops, p)
		var on_top := top_y > -INF and p.y >= top_y - 0.05
		var tol := TOL_TOP if on_top else TOL_SIDE
		if _on_wheel(axles, p):
			if p.y >= BOTTOM:
				wheel_out = maxf(wheel_out, d)
			continue
		if d <= tol:
			if on_top and d > worst_top:
				worst_top = d
				where.top = p
			elif not on_top and d > worst_side:
				worst_side = d
				where.side = p
			continue
		var ri := _region_at(road, p)
		if ri >= 0:
			used_road[ri] = true
			continue
		var li := _region_at(looks, p)
		if li >= 0:
			used_looks[li] = true
			continue
		bad.append([p, d, tol])
	check.ok("%s: model within the hull's look tolerance (%d samples)" % [kind, samples.size()], bad.is_empty(), "%d samples outside" % bad.size())
	_report(kind + " model outside hull", bad)
	if verbose:
		print("   mesh to hull worst: ", where)
	check.fact("%s_mesh_to_hull_worst_top_m" % kind, snappedf(worst_top, 0.001))
	check.fact("%s_mesh_to_hull_worst_side_m" % kind, snappedf(worst_side, 0.001))
	check.fact("%s_wheels_out_of_hull_above_bottom_m" % kind, snappedf(wheel_out, 0.001))
	_check_listed(kind, "looks_only", looks, used_looks)
	_check_listed(kind, "road_parts", road, used_road)
	var thick := true
	for r: Dictionary in looks:
		var size := _vec3(r.max) - _vec3(r.min)
		thick = thick and minf(size.x, minf(size.y, size.z)) <= LOOKS_MAX + 1e-6 and String(r.get("reason", "")) != ""
	check.ok("%s: looks-only parts have a reason and are at most %.2f m thick" % [kind, LOOKS_MAX], thick)
	var below := true
	for r: Dictionary in road:
		below = below and _vec3(r.max).y <= BOTTOM + 1e-6 and String(r.get("reason", "")) != ""
	check.ok("%s: road parts have a reason and stay below the hull bottom" % kind, below)


func _check_listed(kind: String, what: String, list: Array, used: Dictionary) -> void:
	var stale := []
	for i in list.size():
		if not used.has(i):
			stale.append(String(list[i].get("name", str(i))))
	check.ok("%s: every %s entry is needed" % [kind, what], stale.is_empty(), "unused: %s" % [stale])


## Exposed hull surface samples: [point, outward normal].
static func _hull_samples(v: Dictionary) -> Array:
	var out := []
	for p: Dictionary in v.prisms:
		var o: Array[Vector2] = p.outline
		var hd: float = p.hd
		var nd := maxi(1, ceili(2.0 * hd / SAMPLE))
		for i in o.size():
			var a := o[i]
			var e := o[(i + 1) % o.size()] - a
			var n2 := Vector2(e.y, -e.x).normalized()
			var nu := maxi(1, ceili(e.length() / SAMPLE))
			for j in nu + 1:
				var uv := a + e * (float(j) / nu)
				for k in nd + 1:
					var w := -hd + 2.0 * hd * k / nd
					out.append(_place(p, uv, w, Vector3(n2.x, n2.y, 0.0)))
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for q in o:
			lo = lo.min(q)
			hi = hi.max(q)
		for side in [-1.0, 1.0]:
			var u := lo.x + SAMPLE * 0.5
			while u < hi.x:
				var y := lo.y + SAMPLE * 0.5
				while y < hi.y:
					if Hull._polygon_sdf(o, Vector2(u, y)) < -0.001:
						out.append(_place(p, Vector2(u, y), side * hd, Vector3(0.0, 0.0, side)))
					y += SAMPLE
				u += SAMPLE
	# A face is exposed where the point just outside it is outside the whole
	# hull (this drops faces buried in, or flush against, another shape).
	var exposed := []
	for s: Array in out:
		if _sdf(v.all, s[0]) > -0.003 and _sdf(v.all, s[0] + (s[1] as Vector3) * 0.01) > 0.0:
			exposed.append(s)
	return exposed


## A point of a prism from outline coordinates and the position along its axis.
## n2 = (outline-u normal, y normal, axis normal).
static func _place(p: Dictionary, uv: Vector2, w: float, n2: Vector3) -> Array:
	if p.axis == "x":
		return [Vector3(float(p.centre) + w, uv.y, uv.x), Vector3(n2.z, n2.y, n2.x)]
	return [Vector3(uv.x, uv.y, float(p.centre) + w), Vector3(n2.x, n2.y, n2.z)]


func _check_hull_to_mesh(v: Dictionary, tris: Tris) -> void:
	var kind: String = v.kind
	var closures: Array = v.data.get("closures", [])
	var tops: Array = v.data.get("tops", [])
	var used := {}
	var worst_top := 0.0
	var worst_side := 0.0
	var where := {}
	var bad := []
	var samples := _hull_samples(v)
	var walkable_missing := []
	for s: Array in samples:
		var p: Vector3 = s[0]
		var n: Vector3 = s[1]
		var top_y := _top_at(tops, p)
		var on_top := n.y > 0.7 and top_y > -INF and absf(p.y - top_y) <= 0.03
		var tol := TOL_TOP if on_top else TOL_SIDE
		var d := tris.distance(p)
		if n.y > 0.7 and not on_top and _walkable(v, p, n):
			walkable_missing.append([p, 0.0, 0.0])
		if d <= tol:
			if on_top and d > worst_top:
				worst_top = d
				where.top = p
			elif not on_top and d > worst_side:
				worst_side = d
				where.side = p
			continue
		var ci := _region_at(closures, p, n)
		if ci >= 0:
			used[ci] = true
			continue
		bad.append([p, d, tol])
	check.ok("%s: hull faces within the look tolerance of the model (%d samples)" % [kind, samples.size()], bad.is_empty(), "%d samples away from the model" % bad.size())
	_report(kind + " hull away from model", bad)
	if verbose:
		print("   hull to mesh worst: ", where)
	check.fact("%s_hull_to_mesh_worst_top_m" % kind, snappedf(worst_top, 0.001))
	check.fact("%s_hull_to_mesh_worst_side_m" % kind, snappedf(worst_side, 0.001))
	_check_listed(kind, "closures", closures, used)
	var reasons := true
	for c: Dictionary in closures:
		reasons = reasons and String(c.get("reason", "")) != ""
	check.ok("%s: every closure has a reason" % kind, reasons)
	check.ok("%s: every walkable hull top is listed in tops" % kind, walkable_missing.is_empty(), "%d unlisted samples" % walkable_missing.size())
	_report(kind + " unlisted walkable top", walkable_missing)


## An upward hull face a standing player fits on, flat over FLAT around p.
func _walkable(v: Dictionary, p: Vector3, n: Vector3) -> bool:
	if _sdf(v.all, p + Vector3.UP * (CAPSULE_R + 0.01)) < CAPSULE_R - 0.005:
		return false
	for o in [Vector2(FLAT, 0), Vector2(-FLAT, 0), Vector2(0, FLAT), Vector2(0, -FLAT)]:
		var q := p + Vector3(o.x, -(n.x * o.x + n.z * o.y) / n.y, o.y)
		if absf(_sdf(v.all, q)) > 0.02:
			return false
	return true


func _check_tops(v: Dictionary, tris: Tris) -> void:
	var kind: String = v.kind
	var tops: Array = v.data.get("tops", [])
	check.ok("%s: has walkable tops" % kind, not tops.is_empty())
	var off := []
	var far := []
	var worst := 0.0
	for t: Dictionary in tops:
		var shapes: Array = v.all if bool(t.get("cargo", false)) else v.body
		var x0 := float(t.x0) + 0.005
		var x1 := float(t.x1) - 0.005
		var z0 := float(t.z0) + 0.005
		var z1 := float(t.z1) - 0.005
		var nx := maxi(1, ceili((x1 - x0) / 0.1))
		var nz := maxi(1, ceili((z1 - z0) / 0.1))
		for i in nx + 1:
			for j in nz + 1:
				var x := lerpf(x0, x1, float(i) / nx)
				var z := lerpf(z0, z1, float(j) / nz)
				var k := (z - float(t.z0)) / maxf(float(t.z1) - float(t.z0), 0.001)
				var p := Vector3(x, lerpf(float(t.y0), float(t.y1), k), z)
				var on := absf(_sdf(shapes, p)) <= 0.01 and _sdf(shapes, p + Vector3.UP * 0.03) > 0.0 and _sdf(shapes, p - Vector3.UP * 0.03) < 0.0
				if not on:
					off.append([p, _sdf(shapes, p), 0.0])
				var d := tris.distance(p)
				worst = maxf(worst, d)
				if d > TOL_TOP:
					far.append([p, d, TOL_TOP])
	check.ok("%s: every tops point lies on the hull surface" % kind, off.is_empty(), "%d points off" % off.size())
	_report(kind + " tops off hull", off)
	check.ok("%s: model's walkable surface within %.2f m of every tops point" % [kind, TOL_TOP], far.is_empty(), "%d points, worst %.3f m" % [far.size(), worst])
	_report(kind + " tops away from model", far)
	check.fact("%s_tops_to_mesh_worst_m" % kind, snappedf(worst, 0.001))


# ---------------------------------------------------------------- never inside

## The y interval where a vertical line at (x, z) is within r of prism p
## (r = 0: inside it). Empty when x > y.
static func _column(p: Dictionary, x: float, z: float, r: float) -> Vector2:
	var along: float
	var u: float
	if p.axis == "x":
		along = absf(x - float(p.centre)) - float(p.hd)
		u = z
	else:
		along = absf(z - float(p.centre)) - float(p.hd)
		u = x
	if r <= 0.0:
		if along >= 0.0:
			return Vector2(INF, -INF)
		return _line_hits(p.outline, u, 0.0)
	along = maxf(along, 0.0)
	if along >= r:
		return Vector2(INF, -INF)
	return _line_hits(p.outline, u, sqrt(r * r - along * along))


## The y range where the vertical line at u meets a convex polygon dilated by
## rr: its boundary is the edges pushed out by rr plus arcs round the vertices.
static func _line_hits(o: Array[Vector2], u: float, rr: float) -> Vector2:
	var lo := INF
	var hi := -INF
	for i in o.size():
		var a := o[i]
		var e := o[(i + 1) % o.size()] - a
		var off := Vector2(e.y, -e.x).normalized() * rr
		var a2 := a + off
		var b2 := a + e + off
		if (a2.x - u) * (b2.x - u) <= 0.0:
			if absf(b2.x - a2.x) < 1e-9:
				lo = minf(lo, minf(a2.y, b2.y))
				hi = maxf(hi, maxf(a2.y, b2.y))
			else:
				var y := a2.y + (b2.y - a2.y) * (u - a2.x) / (b2.x - a2.x)
				lo = minf(lo, y)
				hi = maxf(hi, y)
		if rr > 0.0 and absf(u - a.x) < rr:
			var h := sqrt(rr * rr - (u - a.x) * (u - a.x))
			lo = minf(lo, a.y - h)
			hi = maxf(hi, a.y + h)
	return Vector2(lo, hi)


static func _merged(prisms: Array, x: float, z: float, r: float) -> Array:
	var ivs := []
	for p: Dictionary in prisms:
		var iv := _column(p, x, z, r)
		if iv.x <= iv.y:
			ivs.append(iv)
	ivs.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var out := []
	for iv: Vector2 in ivs:
		if not out.is_empty() and iv.x <= (out[-1] as Vector2).y:
			out[-1] = Vector2((out[-1] as Vector2).x, maxf((out[-1] as Vector2).y, iv.y))
		else:
			out.append(iv)
	return out


static func _contains(ivs: Array, y: float) -> bool:
	for iv: Vector2 in ivs:
		if y >= iv.x and y <= iv.y:
			return true
	return false


## Count enclosed capsule placements for each height in CAPSULE_HEIGHTS.
func _scan(v: Dictionary, label: String) -> Array:
	var prisms: Array = v.prisms
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for s: Dictionary in v.all:
		for c: Vector3 in s.corners:
			lo = lo.min(c)
			hi = hi.max(c)
	var nx := ceili((hi.x - lo.x + 2.0 * SCAN_MARGIN) / SCAN) + 1
	var nz := ceili((hi.z - lo.z + 2.0 * SCAN_MARGIN) / SCAN) + 1
	var x0 := lo.x - SCAN_MARGIN
	var z0 := lo.z - SCAN_MARGIN
	var raw := []
	var blocked := []
	for i in nx:
		for j in nz:
			raw.append(_merged(prisms, x0 + i * SCAN, z0 + j * SCAN, 0.0))
			blocked.append(_merged(prisms, x0 + i * SCAN, z0 + j * SCAN, CAPSULE_R))
	var shell := []
	for k in range(ceili(CAPSULE_R / SCAN), floori((CAPSULE_R + SLOT_SHELL) / SCAN) + 1):
		shell.append(k)
	var counts := []
	var examples := []
	for height: float in CAPSULE_HEIGHTS:
		var need := height - 2.0 * CAPSULE_R
		var n := 0
		for i in nx:
			for j in nz:
				var col := i * nz + j
				var gaps := []
				var start := CAPSULE_R
				for iv: Vector2 in blocked[col]:
					if iv.x > start:
						gaps.append(Vector2(start, iv.x))
					start = maxf(start, iv.y)
				gaps.append(Vector2(start, INF))
				for g: Vector2 in gaps:
					if g.y - g.x < need:
						continue
					var floor_ok := g.x <= CAPSULE_R + 1e-6
					var roof := false
					for r: Vector2 in raw[col]:
						if r.y <= g.x + 1e-6:
							floor_ok = true
						if r.x >= g.y - 1e-6:
							roof = true
					var pocket := roof and floor_ok
					var slot := false
					if floor_ok and not pocket:
						for axis in [Vector2i(1, 0), Vector2i(0, 1)]:
							var walls := true
							for y in [g.x, g.x + need * 0.5, g.x + need]:
								for sgn in [1, -1]:
									var hit := false
									for k: int in shell:
										var ii: int = i + axis.x * k * sgn
										var jj: int = j + axis.y * k * sgn
										if ii >= 0 and ii < nx and jj >= 0 and jj < nz and _contains(raw[ii * nz + jj], y):
											hit = true
									walls = walls and hit
							slot = slot or walls
					if pocket or slot:
						n += 1
						if examples.size() < 12:
							examples.append([Vector3(x0 + i * SCAN, g.x - CAPSULE_R, z0 + j * SCAN), height, "pocket" if pocket else "slot"])
		counts.append(n)
	if verbose and not examples.is_empty():
		print("   %s enclosed examples (feet position, height, kind):" % label)
		for e in examples:
			print("     ", e)
	return counts


func _negative_carrier() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/carrier.hull.json"))
	var names := []
	for s: Dictionary in data.shapes:
		names.append(String(s.get("name", "")))
	check.ok("carrier has a '%s' shape for the negative check" % NEGATIVE_FILL, NEGATIVE_FILL in names)
	var counts := _scan(_vehicle("carrier", data, NEGATIVE_FILL), "carrier without " + NEGATIVE_FILL)
	check.fact("carrier_without_%s_enclosed_placements" % NEGATIVE_FILL, counts)
	for i in CAPSULE_HEIGHTS.size():
		check.ok("negative: carrier without '%s' has enclosed space (height %.1f m)" % [NEGATIVE_FILL, CAPSULE_HEIGHTS[i]], counts[i] > 0, "%d enclosed placements" % counts[i])


## Proves rule (b) bites: a 1.0 m wide trench on a floor, walls 2.5 m high,
## open above, must count as a slot (it has no roof, so (a) cannot see it).
func _negative_slot() -> void:
	var shapes := [
		{"name": "floor", "type": "box", "center": [0, 0.65, 0], "size": [4.0, 0.7, 4.0]},
		{"name": "left", "type": "box", "center": [-0.65, 2.25, 0], "size": [0.3, 2.5, 4.0]},
		{"name": "right", "type": "box", "center": [0.65, 2.25, 0], "size": [0.3, 2.5, 4.0]},
	]
	var counts := _scan(_vehicle("trench", {"shapes": shapes}), "trench fixture")
	for i in CAPSULE_HEIGHTS.size():
		check.ok("negative: a 1.0 m trench fixture counts as enclosed (height %.1f m)" % CAPSULE_HEIGHTS[i], counts[i] > 0, "%d enclosed placements" % counts[i])


## Verbose only: violations grouped into 1 m cells with their extent and worst value.
func _report(label: String, bad: Array) -> void:
	if not verbose or bad.is_empty():
		return
	var groups := {}
	for b: Array in bad:
		var p: Vector3 = b[0]
		var key := Vector3i((p / 1.0).floor())
		if not groups.has(key):
			groups[key] = [p, p, 0, 0.0]
		var g: Array = groups[key]
		g[0] = (g[0] as Vector3).min(p)
		g[1] = (g[1] as Vector3).max(p)
		g[2] += 1
		g[3] = maxf(g[3], float(b[1]))
	print("   %s: %d samples in %d cells" % [label, bad.size(), groups.size()])
	var keys := groups.keys()
	keys.sort()
	for k in keys.slice(0, 40):
		var g: Array = groups[k]
		print("     n=%4d worst=%.3f  %s .. %s" % [g[2], g[3], (g[0] as Vector3).snappedf(0.01), (g[1] as Vector3).snappedf(0.01)])
