## A second road beside the main one, at its own height: an express viaduct.
##
## It runs parallel to the main road from `from` to `to` (distances along the
## main road), `lanes` wide, on the left or the right, and its height above
## the main road follows `heights` ([[main distance, metres], ...], an S-curve
## between each pair). Before `from` it swings in from further out and after
## `to` it swings away again, so its traffic arrives from somewhere and leaves
## to somewhere: a vehicle on it past `to` has left the level.
##
## Its lanes are numbered on from the main road's: for an upper road on the
## left, lane 0 is the one next to the main road, lane -1 the next one out; on
## the right they are lanes n+1, n+2. A vehicle on it is placed, like every
## other, by its distance along the MAIN road, so the plan, the validator and
## the map need one ruler only.
##
## The line is made of the same straights and arcs as the main road (an arc of
## the main road is an arc of this one with a radius larger or smaller by the
## sideways offset), so it is exact, and its height is read back from the very
## RoadPath the game builds the surface on.
class_name LevelUpper
extends RefCounted

const SWING_ANGLE := 18.0         # degrees each half of the S-bend turns
const SWING_RADIUS := 220.0       # metres; with the angle: 21.5 m sideways over 136 m
const LEAD := 160.0               # straight metres before the S-bend in, and after the one out

var id := ""
var side_sign := -1.0             # -1 on the left of the main road, +1 on the right
## A terrace (LevelTerraces) runs in and out straight, parallel to the main road, instead of swinging.
var straight := false
var lanes := 2
var from := 0.0
var to := 0.0
var centre := 0.0                 # the middle of the upper road, metres right of the main driving line
var path: RoadPath                # its own driving line (the game builds its surface and traffic on it)
var s_from := 0.0                 # distance along `path` where the parallel part starts
var s_to := 0.0
var _main: RoadPath
## Its entry of def.data.road.upper (a terrace's end and lane exits are read from it).
var spec: Dictionary = {}
var _map: Array = []              # [[main s, upper s], ...] at every piece boundary of the parallel part

## `spec` is the entry of def.data.road.upper; `near_lane_side` is the offset
## of the upper lane nearest to the main road.
static func make(spec: Dictionary, main: RoadPath, near_lane_side: float, follow_bends := false) -> LevelUpper:
	var u := LevelUpper.new()
	u.id = String(spec.id)
	u.spec = spec
	u.side_sign = 1.0 if String(spec.side) == "right" else -1.0
	u.lanes = int(spec.lanes)
	u.from = float(spec.from)
	u.straight = bool(spec.get("straight", false))
	u.to = float(spec.to)
	u._main = main
	u.centre = near_lane_side + u.side_sign * float(u.lanes - 1) * 0.5 * LevelCatalog.LANE_WIDTH
	u._build(spec.heights, follow_bends)
	return u

## Height of the upper road above the main road at main distance s (the first
## or last knot's height outside the parallel part).
func height(s: float) -> float:
	var c := clampf(s, from, to)
	return path.point(upper_s(c)).y - _main.point(c).y

## How fast that height changes for a vehicle moving at `speed` (m/s along the main road).
func climb_rate(s: float, speed: float) -> float:
	if s <= from or s >= to:
		return 0.0
	return (height(minf(s + 0.5, to)) - height(maxf(s - 0.5, from))) / (minf(s + 0.5, to) - maxf(s - 0.5, from)) * speed

func covers(s: float) -> bool:
	return s >= from and s <= to

## Distance along the upper road's own line for a distance along the main road.
func upper_s(s: float) -> float:
	return _lerp_map(s, 0, 1)

## And back.
func main_s(su: float) -> float:
	return _lerp_map(su, 1, 0)

func _lerp_map(x: float, a: int, b: int) -> float:
	if x <= float(_map[0][a]):
		return float(_map[0][b]) + (x - float(_map[0][a]))
	for i in range(1, _map.size()):
		if x <= float(_map[i][a]):
			var t := (x - float(_map[i - 1][a])) / maxf(float(_map[i][a]) - float(_map[i - 1][a]), 0.0001)
			return lerpf(float(_map[i - 1][b]), float(_map[i][b]), t)
	return float(_map[-1][b]) + (x - float(_map[-1][a]))

func _build(heights: Array, follow_bends: bool) -> void:
	# The parallel part: the main road's pieces between `from` and `to`, cut at
	# every height knot, each with the rise to the next cut.
	var cuts: Array[float] = [from, to]
	for p: Dictionary in _main.pieces:
		for c: float in [float(p.s0), float(p.s0) + float(p.len)]:
			if c > from + 0.01 and c < to - 0.01:
				cuts.append(c)
	for k: Array in heights:
		if float(k[0]) > from + 0.01 and float(k[0]) < to - 0.01:
			cuts.append(float(k[0]))
	cuts.sort()
	var h0 := _main.heading(from)
	var p0 := _main.point(from) + _main.right(from) * centre + Vector3.UP * _knot_height(heights, from)
	# Walk the approach backwards from the join, then reverse it. This
	# keeps the exact parallel arcs and the traffic's distance along them.
	var incoming := _lead(from, -1.0, follow_bends)
	var back := RoadPath.new(p0, rad_to_deg(h0) + 180.0, incoming)
	var spec: Array = []
	incoming.reverse()
	for piece: Dictionary in incoming:
		if piece.has("arc"):
			piece.arc = -float(piece.arc)
		spec.append(piece)
	s_from = back.length
	var su := s_from
	_map = [[from, su]]
	for i in range(1, cuts.size()):
		var a := cuts[i - 1]
		var b := cuts[i]
		if b - a < 0.01:
			continue
		var mid := (a + b) * 0.5
		var mp: Dictionary = _main._piece(mid)
		var rise := (_knot_height(heights, b) + _main.point(b).y) - (_knot_height(heights, a) + _main.point(a).y)
		var piece := {}
		var length := b - a
		if float(mp.k) == 0.0:
			piece = {"straight": length}
		else:
			var r := 1.0 / absf(float(mp.k))
			var ang := float(mp.k) * length                  # radians, + is left
			var ru := r + centre * signf(float(mp.k))        # a line to the left of a left turn is the inside one
			piece = {"arc": rad_to_deg(ang), "radius": ru}
			length = absf(ang) * ru
		if absf(rise) > 0.0001:
			piece.rise = rise
		spec.append(piece)
		su += length
		_map.append([b, su])
	s_to = su
	spec.append_array(_lead(to, 1.0, follow_bends))
	path = RoadPath.new(back.point(back.length), rad_to_deg(back.heading(back.length)) - 180.0, spec, id)

## The unused tail of a port approach can pass above a cross street.
## Only lift complete pieces before the first possible rear bumper. Keep
## the horizontal arcs, stationing and every drivable grade unchanged.
func bridge_approach(over: float, level_by: float, height_y: float) -> bool:
	var finish := float(path._piece(level_by).s0)
	if finish - over < 16.0:
		return false
	var base := path.point(finish).y
	for p: Dictionary in path.pieces:
		var s := float(p.s0)
		if s >= finish:
			break
		p.y0 = lerpf(height_y, base, smoothstep(over, finish, s))
		p.y1 = lerpf(height_y, base, smoothstep(over, finish, s + float(p.len)))
	return true

## A straight run-out along the tangent can cut back through the lower
## lanes when the main road bends. In the port, flare away relative to
## the actual road instead. Fit tangent arcs through successive offsets:
## a circular arc turns twice the angle from its tangent to its chord.
func _lead(join: float, direction: float, follow_bends: bool) -> Array:
	if straight:
		return [{"straight": LEAD + 2.0 * deg_to_rad(SWING_ANGLE) * SWING_RADIUS}]
	var bend := -direction * side_sign * SWING_ANGLE
	if not follow_bends:
		return [{"arc": bend, "radius": SWING_RADIUS}, {"arc": -bend, "radius": SWING_RADIUS}, {"straight": LEAD}]
	var flare := 2.0 * SWING_RADIUS * sin(deg_to_rad(SWING_ANGLE))
	var shift := 2.0 * SWING_RADIUS * (1.0 - cos(deg_to_rad(SWING_ANGLE)))
	var length := flare + LEAD
	# The incoming deck also extends behind the first traffic spawn.
	if direction < 0.0:
		length = maxf(length, join)
	var spec: Array = []
	var last := _main.point(join) + _main.right(join) * centre
	var heading := _main.heading(join) + (PI if direction < 0.0 else 0.0)
	var count := ceili(length / 8.0)
	for i in range(1, count + 1):
		var d := length * i / count
		var s := join + direction * d
		var offset := centre + side_sign * shift * smoothstep(0.0, flare, d)
		var target := _main.point(s) + _main.right(s) * offset
		var chord := Vector2(last.x - target.x, last.z - target.z)
		var half := wrapf(atan2(chord.x, chord.y) - heading, -PI, PI)
		if absf(half) < 0.00001:
			spec.append({"straight": chord.length()})
		else:
			spec.append({"arc": rad_to_deg(2.0 * half), "radius": chord.length() / (2.0 * absf(sin(half)))})
			heading += 2.0 * half
		last = target
	return spec

## The height written for main distance s: an S-curve between the knots around it.
static func _knot_height(heights: Array, s: float) -> float:
	if heights.is_empty():
		return 0.0
	if s <= float(heights[0][0]):
		return float(heights[0][1])
	for i in range(1, heights.size()):
		if s <= float(heights[i][0]):
			var t := (s - float(heights[i - 1][0])) / maxf(float(heights[i][0]) - float(heights[i - 1][0]), 0.0001)
			return lerpf(float(heights[i - 1][1]), float(heights[i][1]), t * t * (3.0 - 2.0 * t))
	return float(heights[-1][1])
