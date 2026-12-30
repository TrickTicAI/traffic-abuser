## Measure the built port roads in world space. This includes the approach
## and departure beyond each playable section, where tangent extensions
## used to cross back through the main lanes on bends.
extends "res://tests/level/crossing/check.gd"

func _initialize() -> void:
	await process_frame
	for file: String in DirAccess.get_files_at("res://levels/w1"):
		if not file.ends_with(".gd"):
			continue
		var run := LevelRun.create("res://levels/w1/" + file)
		root.add_child(run)
		run._build_road()
		for spec: Dictionary in run.def.data.road.upper:
			_clearance(run, spec.id)
		for sign: Dictionary in run.def.data.props:
			if sign.type == "sign":
				var block := run.get_node_or_null("Statics/Block_%d" % roundi(sign.at)) as StaticBody3D
				if block == null:
					ok(false, "%s missing sign collision" % sign.id)
					continue
				var local := run.road.frame(sign.at).affine_inverse() * block.global_transform
				var shape := (block.get_child(0) as CollisionShape3D).shape as BoxShape3D
				ok(local.origin.y - shape.size.y * 0.5 >= 6.19, "%s keeps the overhead clearance" % sign.id)
		if not run.uppers.is_empty():
			_castings(run)
		run.free()
	done()

func _clearance(run: LevelRun, id: String) -> void:
	var geo: LevelUpper = run.uppers[id].geo
	var up: Road = run.uppers[id].road
	var main := run.road
	var worst := INF
	var at := 0.0
	var strip_gap := INF
	var strips := run.strips()
	var s := up.from_s
	while s <= up.to_s:
		var side := geo.side_sign
		var edge := up.left_edge(s) if side > 0 else up.right_edge(s)
		var p := up.frame(s, edge).origin
		var ms := main.track_s(p, geo.main_s(s))
		if ms >= main.from_s and ms <= main.to_s:
			var x := main.side_at(p, ms) * side
			var clearance := x - (main.right_edge(ms) if side > 0 else -main.left_edge(ms))
			if clearance < worst:
				worst = clearance
				at = ms
			for strip: Array in strips:
				if ms >= strip[0] and ms <= strip[1]:
					var centre := float((strip[2] as Callable).call(ms)) * side
					strip_gap = minf(strip_gap, x - centre - LevelRun.STRIP_WIDTH * 0.5)
		s += Road.STEP * 0.5
	ok(worst > 0.15, "%s stays outside the main deck (%.2f m at %.1f m)" % [id, worst, at])
	ok(strip_gap > 0.0, "%s clears entry and exit lanes by %.2f m" % [id, strip_gap])

func _castings(run: LevelRun) -> void:
	var d := Dressing.of(run, 1.0)
	var count := 0
	var overhang := -INF
	for p: Dictionary in d.placements:
		if p.road == "main" or p.piece not in ["span", "pier"]:
			continue
		var up: Road = run.uppers[p.road].road
		var geo: LevelUpper = run.uppers[p.road].geo
		var s := geo.upper_s(p.s)
		var local := up.frame(s).affine_inverse() * (p.xform as Transform3D)
		var bounds: AABB = local * (DressKit.piece(p.piece, p.lanes).bounds as AABB)
		overhang = maxf(overhang, maxf(up.left_edge(s) - bounds.position.x, bounds.end.x - up.right_edge(s)))
		count += 1
	ok(count > 0 and overhang < 0.01, "%s fits %d imported spans and piers under their decks (%.3f m overhang)" % [run.id, count, overhang])
