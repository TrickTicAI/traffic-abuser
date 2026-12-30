## Use the built mesh and Jolt, not the ideal centre line, to check the port
## roads. Rays from outside must hit both sides of a deck. Gaps start and end
## at their authored banks even when neither is on the four-metre slab grid.
extends "res://tests/level/crossing/check.gd"

func _initialize() -> void:
	await process_frame
	for file: String in DirAccess.get_files_at("res://levels/w1"):
		if not file.ends_with(".gd"):
			continue
		var run := LevelRun.create("res://levels/w1/" + file)
		root.add_child(run)
		run._build_road()
		await physics_frame
		var road := run.road
		_deck(run.id, road, 50.0)
		for u: Dictionary in run.uppers.values():
			_deck(u.geo.id, u.road, (u.geo.s_from + u.geo.s_to) * 0.5)
		for g: Array in road.gaps:
			for end in 2:
				var s := float(g[end])
				var dir := 1.0 if end == 0 else -1.0
				var bank := road.path.point(s - dir * 0.05)
				var air := road.path.point(s + dir * 0.05)
				ok(_floor(road, bank) and not _floor(road, air), "%s gap ends exactly at %.3f" % [run.id, s])
		_strips(run)
		_seams(run)
		for c: Dictionary in LevelCrossing.list(run.def):
			_cross(run, c)
		run.free()
	done()

func _ray(road: Road, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, Layers.DEADLY)
	q.hit_back_faces = false
	return road.get_world_3d().direct_space_state.intersect_ray(q)

func _floor(road: Road, p: Vector3) -> bool:
	return _ray(road, p + Vector3.UP, p + Vector3.DOWN).get("collider") == road.body

func _deck(label: String, road: Road, s: float) -> void:
	var p := road.path.point(s)
	ok(_floor(road, p), "%s has a driving surface" % label)
	var hit := _ray(road, p + Vector3.DOWN * 2, p + Vector3.UP)
	ok(hit.get("collider") == road.body and hit.position.y < p.y - 0.2, "%s closed below" % label)
	var faces: PackedVector3Array = (road.get_node("RoadMesh") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var shape := (road.body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D
	ok(faces == shape.get_faces(), "%s collision and pavement triangles match" % label)

func _strips(run: LevelRun) -> void:
	var road := run.road
	var seen := {}
	var duplicates := 0
	var missing := 0
	for strip: Array in run.strips():
		var s := ceilf(strip[0]) + 1.0
		while s < float(strip[1]) - 1.0:
			var side := float((strip[2] as Callable).call(s))
			var h := float((strip[3] as Callable).call(s))
			var key := Vector2(s, side)
			if seen.has(key) and absf(float(seen[key]) - h) < Dressing.CLEAR:
				duplicates += 1
			seen[key] = h
			var p := road.frame(s, side).origin + Vector3.UP * h
			var hit := _ray(road, p + Vector3.DOWN * 1.5, p + Vector3.UP)
			if hit.is_empty() or hit.position.y >= p.y - 0.2:
				missing += 1
				print("Missing underside at ", s, " side ", side, " height ", h, " hit ", hit)
			s += 1.0
	ok(duplicates == 0 and missing == 0, "%s: %d stacked side lanes, %d open undersides in %d samples" % [run.id, duplicates, missing, seen.size()])

## At every flush join, one asphalt face on each side must share the
## exact same two vertices. Coplanar overlap and a partial chord both fail.
func _seams(run: LevelRun) -> void:
	var road := run.road
	var faces: PackedVector3Array = (road.get_node("RoadMesh") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var edges := {}
	for i in range(0, faces.size(), 3):
		var n := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i])
		if n.y <= 0.0:
			continue
		for j in 3:
			var a := faces[i + j]
			var b := faces[i + (j + 1) % 3]
			edges[[a, b]] = true
	var count := 0
	var misses := 0
	for lane: Array in run.strips():
		for i in range(1, road.sections.size()):
			var a := road.sections[i - 1]
			var b := road.sections[i]
			if a < float(lane[0]) or b > float(lane[1]) or b - a < 0.001 or not road.has_surface((a + b) * 0.5):
				continue
			var side := float((lane[2] as Callable).call(a))
			if absf(side) - road.side_half > road.half_width() or float((lane[3] as Callable).call(b)) < 0:
				continue
			var x := road.left_edge(a) if side < 0 else road.right_edge(a)
			var y := road.left_edge(b) if side < 0 else road.right_edge(b)
			var p := road.frame(a).origin + road.frame(a).basis.x * x
			var q := road.frame(b).origin + road.frame(b).basis.x * y
			count += 1
			if not edges.has([p, q]) or not edges.has([q, p]):
				misses += 1
	ok((count > 0 or run.strips().is_empty()) and misses == 0, "%s: %d unmatched edges at %d flush joins" % [run.id, misses, count])

func _cross(run: LevelRun, c: Dictionary) -> void:
	var road := run.road
	var frame := road.frame(float(c.at))
	var half := LevelCrossing.main_half(run.def)
	var errors := 0
	for sigma: float in [-1.0, 1.0]:
		for dx: float in [-0.04, 0.04, 1.0]:
			var p := frame * Vector3(sigma * (half + dx), 0, 0)
			var top := _ray(road, p + Vector3.UP, p + Vector3.DOWN)
			var bottom := _ray(road, p + Vector3.DOWN * 2, p + Vector3.UP)
			if top.is_empty() or bottom.is_empty() or top.position.y - bottom.position.y < 0.2:
				errors += 1
		var edge := frame * Vector3(sigma * (half + 2.0), -0.15, LevelCrossing.cross_half(c))
		if _ray(road, edge + frame.basis.z, edge - frame.basis.z).is_empty():
			errors += 1
		for u: Dictionary in run.uppers.values():
			var up: Road = u.road
			var s := up.from_s
			while s <= up.to_s:
				var local := frame.affine_inverse() * up.path.point(s)
				if absf(local.z) < LevelCrossing.cross_half(c) + up.half_width() and absf(local.y) < Dressing.CLEAR \
						and local.x * sigma > half and local.x * sigma < half + LevelCrossRun._reach(c, 1, sigma) + up.half_width():
					errors += 1
				s += 1.0
	ok(errors == 0, "%s: %d open seams or obstructions at %s" % [run.id, errors, c.id])
