## Where a runner can stand on each kind of vehicle, worked out from the
## vehicle's own hull data (Vehicle.tops() and the strapped cargo), so the bot
## knows the same surfaces the physics has.
##
## A vehicle's tops become "spots": rectangles in the vehicle's frame
## (x across, z along with the front toward -z, y up) with a height at each
## end. A top covered by cargo the capsule cannot pass is cut where the cargo
## stands (the flatbed's deck keeps only the strip behind its crates), and tops
## that touch at the same height are joined (the row of crate tops is one
## spot). `reach[i]` lists the spots a runner on spot i can get to on foot:
## along joined surfaces, down any step, up a step the ledge assist takes.
class_name BotShapes
extends RefCounted

const CAPSULE := Player.RADIUS + 0.04     # clearance kept from cargo walls
const STEP_UP := 0.45                     # a walk climbs at most this (the ledge assist takes 0.55)
const TOUCH := 0.45                       # spots this close along the vehicle are joined
const MIN_OVERLAP := 0.6                  # and must overlap this much across it
const FREE_STRIP := 0.9                   # a strip beside cargo narrower than this is not a path

static var _cache := {}

## {spots: [{name, x0, x1, z0, z1, y0, y1}], reach: [[spot index, ...], ...]}
static func of(vehicle: Vehicle) -> Dictionary:
	var strapped := not vehicle.cargo_shapes.is_empty()
	var key := "%s|%s" % [vehicle.kind, strapped]
	if not _cache.has(key):
		_cache[key] = _build(vehicle.tops(), vehicle.hull.cargo if strapped else [])
	return _cache[key]

static func _build(tops: Array, cargo: Array) -> Dictionary:
	var raw: Array[Dictionary] = []
	for t: Dictionary in tops:
		var spot := {"name": String(t.get("name", "top")), "x0": float(t.x0), "x1": float(t.x1),
			"z0": float(t.z0), "z1": float(t.z1), "y0": float(t.y0), "y1": float(t.y1)}
		for piece: Dictionary in _cut_by_cargo(spot, cargo):
			raw.append(piece)
	var spots := _join(raw)
	var reach: Array = []
	for i in spots.size():
		reach.append(_walkable_from(spots, i))
	return {"spots": spots, "reach": reach}

## The parts of a flat top not covered by cargo that blocks a capsule.
static func _cut_by_cargo(spot: Dictionary, cargo: Array) -> Array[Dictionary]:
	if cargo.is_empty() or float(spot.y0) != float(spot.y1):
		return [spot]
	var y := float(spot.y0)
	var blocked: Array = []
	for c: Dictionary in cargo:
		var centre: Vector3 = c.center
		var half: Vector3 = (c.size as Vector3) * 0.5
		if centre.y - half.y > y + Player.HEIGHT or centre.y + half.y < y + 0.05:
			continue
		var left := (centre.x - half.x) - float(spot.x0)
		var right := float(spot.x1) - (centre.x + half.x)
		if left >= FREE_STRIP or right >= FREE_STRIP:
			continue
		blocked.append([centre.z - half.z - CAPSULE, centre.z + half.z + CAPSULE])
	if blocked.is_empty():
		return [spot]
	blocked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array[Dictionary] = []
	var from := float(spot.z0)
	for b: Array in blocked:
		if float(b[0]) - from >= 0.3:
			var piece := spot.duplicate()
			piece.z0 = from
			piece.z1 = minf(float(b[0]), float(spot.z1))
			if float(piece.z1) - float(piece.z0) >= 0.3:
				out.append(piece)
		from = maxf(from, float(b[1]))
	if float(spot.z1) - from >= 0.3:
		var piece := spot.duplicate()
		piece.z0 = from
		out.append(piece)
	return out

## Join flat spots that touch end to end at the same height and width.
static func _join(raw: Array[Dictionary]) -> Array[Dictionary]:
	var list := raw.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.z0) < float(b.z0))
	var out: Array[Dictionary] = []
	for s: Dictionary in list:
		var merged := false
		for o: Dictionary in out:
			var flat: bool = float(o.y0) == float(o.y1) and float(s.y0) == float(s.y1) and absf(float(o.y0) - float(s.y0)) < 0.01
			if flat and absf(float(o.x0) - float(s.x0)) < 0.05 and absf(float(o.x1) - float(s.x1)) < 0.05 \
					and float(s.z0) - float(o.z1) <= 0.15 and float(s.z0) >= float(o.z0):
				o.z1 = maxf(float(o.z1), float(s.z1))
				o.name = String(o.name) if String(o.name).ends_with("+") else String(o.name) + "+"
				merged = true
				break
		if not merged:
			out.append(s.duplicate())
	return out

## Height of a spot at z (its frame), the ends extended flat.
static func height_at(spot: Dictionary, z: float) -> float:
	var len := float(spot.z1) - float(spot.z0)
	if len <= 0.001:
		return float(spot.y0)
	return lerpf(float(spot.y0), float(spot.y1), clampf((z - float(spot.z0)) / len, 0.0, 1.0))

static func _walkable_from(spots: Array[Dictionary], start: int) -> Array:
	var seen := {start: true}
	var todo: Array = [start]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		var a: Dictionary = spots[i]
		for j in spots.size():
			if seen.has(j):
				continue
			var b: Dictionary = spots[j]
			var overlap := minf(float(a.x1), float(b.x1)) - maxf(float(a.x0), float(b.x0))
			if overlap < MIN_OVERLAP:
				continue
			var ok := false
			if absf(float(b.z1) - float(a.z0)) <= TOUCH or (float(b.z1) >= float(a.z0) and float(b.z0) < float(a.z0)):
				# b is ahead of a (toward -z): compare the heights where they meet.
				ok = height_at(b, float(b.z1)) <= height_at(a, float(a.z0)) + STEP_UP
			if not ok and (absf(float(b.z0) - float(a.z1)) <= TOUCH or (float(b.z0) <= float(a.z1) and float(b.z1) > float(a.z1))):
				ok = height_at(b, float(b.z0)) <= height_at(a, float(a.z1)) + STEP_UP
			if ok:
				seen[j] = true
				todo.append(j)
	var out: Array = seen.keys()
	out.sort()
	return out

## The spot under a point in the vehicle's frame (the highest one within 0.35 m
## of the feet), or -1.
static func spot_under(shapes: Dictionary, local: Vector3) -> int:
	var best := -1
	var best_err := INF
	var spots: Array = shapes.spots
	for i in spots.size():
		var s: Dictionary = spots[i]
		var dx := maxf(maxf(float(s.x0) - local.x, local.x - float(s.x1)), 0.0)
		var dz := maxf(maxf(float(s.z0) - local.z, local.z - float(s.z1)), 0.0)
		var dy := absf(height_at(s, local.z) - local.y)
		if dy > 0.35:
			continue
		var err := dx + dz + dy * 0.5
		if err < best_err:
			best_err = err
			best = i
	return best if best_err < 0.6 else -1
