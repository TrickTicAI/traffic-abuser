## The level catalog's standing surfaces against the hulls that collide
## (assets/models/<model>.hull.json): the plan's reach must be worked out from
## the same roof tops a runner really lands on. Cargo (the flatbed's crates)
## is not part of a vehicle's tops: it can spill.
extends "res://tests/level/check.gd"

func _initialize() -> void:
	var checked := 0
	for kind: String in LevelCatalog.VEHICLES:
		var spec: Dictionary = LevelCatalog.VEHICLES[kind]
		if not bool(spec.built) or bool(spec.get("fixture", false)):
			continue          # a fixed structure has no model: its slab is built from the catalog's own tops
		var path := "res://assets/models/%s.hull.json" % String(spec.get("model", kind))
		ok(FileAccess.file_exists(path), "%s: a built kind has a hull file (%s)" % [kind, path])
		if not FileAccess.file_exists(path):
			continue
		var hull: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		checked += 1
		var tops: Array = spec.tops
		# Every hull top is in the catalog: same stretch, same height, no wider.
		var loaded := bool(spec.get("cargo", false))
		for t: Dictionary in hull.tops:
			var is_cargo := String(t.name).begins_with("crate") or bool(t.get("cargo", false))
			if is_cargo != loaded and (is_cargo or String(t.name) == "deck"):
				continue          # an empty kind has no cargo tops; a loaded one's deck is mostly under its cargo
			var from := -float(t.z1)
			var to := -float(t.z0)
			var sloped := absf(float(t.y1) - float(t.y0)) > 0.05
			var worst := 0.0
			var covered := true
			var too_wide := false
			for i in 9:
				var a := lerpf(from + 0.06, to - 0.06, float(i) / 8.0)
				# The hull gives y0 at z0 (the front end of the stretch) and y1 at z1 (its rear end).
				var y := lerpf(float(t.y1), float(t.y0), (a - from) / (to - from))
				var found := false
				for c: Array in tops:
					# At one station a crane has a cab beside its boom, and a
					# bus has two strips of roof beside its raised fittings.
					var x := (float(t.x0) + float(t.x1)) * 0.5
					if absf(x - LevelCatalog.top_side(c)) > float(c[3]) * 0.5 + 0.001:
						continue
					if a >= float(c[0]) - 0.001 and a <= float(c[1]) + 0.001:
						found = true
						worst = maxf(worst, absf(float(c[2]) - y))
						too_wide = too_wide or (not sloped and float(c[3]) > _span(hull.tops, a, y) + 0.011)
				covered = covered and found
			ok(covered, "%s: the hull's '%s' (%.2f to %.2f m ahead of the middle) is a catalog top" % [kind, t.name, from, to])
			ok(worst <= (0.7 if sloped else 0.02), "%s: '%s' is at the hull's height (off by %.2f m%s)" % [kind, t.name, worst, "; a slope, written as steps" if sloped else ""])
			ok(not too_wide, "%s: '%s' is no wider than the hull's top" % [kind, t.name])
		# Nothing in the catalog that the hull does not have.
		for c: Array in tops:
			var mid := (float(c[0]) + float(c[1])) * 0.5
			var real := false
			for t: Dictionary in hull.tops:
				real = real or (mid >= -float(t.z1) - 0.001 and mid <= -float(t.z0) + 0.001 and (loaded or not String(t.name).begins_with("crate")))
			ok(real, "%s: the catalog top %.2f to %.2f m is a hull top" % [kind, float(c[0]), float(c[1])])
	ok(checked >= 13, "checked %d built kinds against their hulls" % checked)
	done()

## The width the hull's tops span at `ahead` and height y (a roof may be written as strips side by side).
func _span(hull_tops: Array, ahead: float, y: float) -> float:
	var x0 := INF
	var x1 := -INF
	for t: Dictionary in hull_tops:
		if ahead >= -float(t.z1) and ahead <= -float(t.z0) and absf(float(t.y0) - y) < 0.05 and absf(float(t.y1) - y) < 0.05:
			x0 = minf(x0, float(t.x0))
			x1 = maxf(x1, float(t.x1))
	return x1 - x0
