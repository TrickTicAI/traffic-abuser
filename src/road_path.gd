## The driving line of one road: straight pieces and circular arcs chained from
## a start point and heading, each with its own rise or fall. Everything is
## worked out exactly from the distance along the line (no baking, no
## sampling), so a vehicle following it is in the same place every run.
##
## Heading 0 is -Z (north, the way On-Ramp's freeway runs); a positive heading
## turns left. "Right" is the driver's right.
##   RoadPath.new(Vector3(0, 0, 80), 0.0, [
##       {"straight": 200.0},
##       {"arc": -30.0, "radius": 160.0, "rise": 6.0},   # a right-hand curve, climbing 6 m
##   ])
class_name RoadPath
extends RefCounted

var name := ""
var pieces: Array = []          # {s0, len, k (1/radius, + is left), x0, z0, h0, y0, y1}
var length := 0.0
var _max_curve := 0.0
var _starts := PackedFloat64Array()

func _init(start: Vector3, heading_deg: float, spec: Array, p_name := "") -> void:
	name = p_name
	var x := start.x
	var z := start.z
	var y := start.y
	var h := deg_to_rad(heading_deg)
	for item: Dictionary in spec:
		var piece := {"s0": length, "x0": x, "z0": z, "h0": h, "y0": y, "k": 0.0}
		if item.has("arc"):
			var r := float(item.radius)
			var ang := deg_to_rad(float(item.arc))
			piece.len = absf(ang) * r
			piece.k = signf(ang) / r
		else:
			piece.len = float(item.straight)
		piece.y1 = y + float(item.get("rise", 0.0))
		_max_curve = maxf(_max_curve, absf(piece.k))
		_starts.append(length)
		pieces.append(piece)
		length += piece.len
		var end := _flat(piece, piece.len)
		x = end.x
		z = end.y
		h += piece.k * piece.len
		y = piece.y1

## Streaming roads can extend the path and retire old pieces. Refresh
## both lookup caches before projecting traffic or building a new deck.
func reindex() -> void:
	_starts.clear()
	_max_curve = 0.0
	for piece: Dictionary in pieces:
		_starts.append(piece.s0)
		_max_curve = maxf(_max_curve, absf(piece.k))

## Heading (radians) at distance s along the line.
func heading(s: float) -> float:
	var p: Dictionary = _piece(s)
	return p.h0 + p.k * clampf(s - p.s0, 0.0, p.len) if s <= length else _end_heading()

## Centre of the line at distance s. Beyond either end it carries on straight.
func point(s: float) -> Vector3:
	if s < 0.0:
		var p0: Dictionary = pieces[0]
		return Vector3(p0.x0, p0.y0, p0.z0) + forward(0.0) * s
	if s > length:
		return point(length) + forward(length) * (s - length)
	var p: Dictionary = _piece(s)
	var u: float = s - p.s0
	var f := _flat(p, u)
	return Vector3(f.x, _height(p, u), f.y)

## Unit direction of travel at s, flat (no climb).
func forward(s: float) -> Vector3:
	var h := heading(clampf(s, 0.0, length))
	return Vector3(-sin(h), 0.0, -cos(h))

## Unit vector to the driver's right at s, flat.
func right(s: float) -> Vector3:
	var h := heading(clampf(s, 0.0, length))
	return Vector3(cos(h), 0.0, -sin(h))

## Ground-plane displacement along one road axis. Each vehicle refines its
## position several times per tick. Look up the piece once and skip the height
## curve. Keep the vector rounding and scalar products used by point + axis.
func displacement(world: Vector3, s: float, lateral: bool) -> float:
	if s < 0.0 or s > length:
		var d := world - point(s)
		var direction := right(s) if lateral else forward(s)
		return d.x * direction.x + d.z * direction.z
	var p: Dictionary = _piece(s)
	var u: float = s - p.s0
	var delta := Vector2(world.x, world.z) - _flat(p, u)
	var h: float = p.h0 + p.k * clampf(u, 0.0, p.len)
	var axis := Vector2(cos(h), -sin(h)) if lateral else Vector2(-sin(h), -cos(h))
	return delta.x * axis.x + delta.y * axis.y

## Climb per metre at s (0 on the flat, positive uphill).
func grade(s: float) -> float:
	if s < 0.0 or s > length:
		return 0.0
	var p: Dictionary = _piece(s)
	var t := clampf((s - p.s0) / p.len, 0.0, 1.0)
	return (p.y1 - p.y0) * 6.0 * t * (1.0 - t) / p.len

## A frame at s, offset `side` metres to the right: origin on the road surface,
## -Z along the road (pitched with the climb), +Y up from the road.
func frame(s: float, side := 0.0) -> Transform3D:
	var h := heading(clampf(s, 0.0, length))
	var pitch := atan(grade(s))
	var b := Basis(Vector3.UP, h) * Basis(Vector3.RIGHT, pitch)
	return Transform3D(b, point(s) + right(s) * side)

## Distance along the line of the point nearest to `world` (coarse search, then
## refined). Used when building levels, never while one is running.
func nearest_s(world: Vector3) -> float:
	var best := 0.0
	var best_d := INF
	var s := 0.0
	while s <= length:
		var d := Vector2(point(s).x - world.x, point(s).z - world.z).length()
		if d < best_d:
			best_d = d
			best = s
		s += 2.0
	var step := 1.0
	while step > 0.01:
		for c in [best - step, best + step]:
			var d := Vector2(point(c).x - world.x, point(c).z - world.z).length()
			if d < best_d:
				best_d = d
				best = c
		step *= 0.5
	return best

func _piece(s: float) -> Dictionary:
	# Every wheel, driver and road projection queries the same fixed pieces.
	# At a join use the piece that starts there, including coincident starts.
	return pieces[maxi(0, _starts.bsearch(s, false) - 1)]

func _end_heading() -> float:
	var p: Dictionary = pieces[-1]
	return p.h0 + p.k * p.len

## Position on the ground plane after u metres into a piece: (x, z).
static func _flat(p: Dictionary, u: float) -> Vector2:
	var h0: float = p.h0
	var k: float = p.k
	if k == 0.0:
		return Vector2(p.x0 - sin(h0) * u, p.z0 - cos(h0) * u)
	var h := h0 + k * u
	return Vector2(p.x0 + (cos(h) - cos(h0)) / k, p.z0 - (sin(h) - sin(h0)) / k)

## Height after u metres: an S-curve between the piece's ends, so a ramp starts
## and ends level with the road it joins.
static func _height(p: Dictionary, u: float) -> float:
	var t := clampf(u / p.len, 0.0, 1.0)
	return lerpf(p.y0, p.y1, t * t * (3.0 - 2.0 * t))

## Sharpest bend in a driver's look-ahead. Include both pieces at a join,
## including any coincident starts, just like the full scan.
func max_curve(from: float, to: float) -> float:
	if _max_curve == 0.0:
		return 0.0
	var sharpest := 0.0
	var i := maxi(0, _starts.bsearch(from) - 1)
	while i < pieces.size() and _starts[i] <= to:
		var p: Dictionary = pieces[i]
		if float(p.s0) + float(p.len) >= from:
			sharpest = maxf(sharpest, absf(float(p.k)))
		i += 1
	return sharpest
