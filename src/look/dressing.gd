## Where the scenery of a level goes. From a level (its road line, lanes,
## exits, on-ramps, upper roads, hazards, boards, checkpoints, gate, seed) and
## the themes it names per stretch, this works out a list of placements:
## which piece, where, and whether it is solid. Nothing here makes a node;
## DressingBuild draws the list and builds its collision.
##
## The same level, difficulty and seed always give the same list. Every
## number that varies comes from a hash of the seed and the place, never from
## a running random generator, so one layer cannot shift another.
##
## What it never does:
##  - put a solid shape over lanes, an exit lane, an on-ramp or an upper road
##    below the clear envelope (6.2 m), or in a hazard's own space;
##  - put anything across a line of sight from a roof 150 m before a hazard
##    to the hazard or its warning lamps, or anything that hides them over a
##    stretch of the approach (two places 5 m apart in a row);
##  - put a big frame (a yard crane) beside the road where a hazard is coming
##    up: it could be taken for the hazard;
##  - put a tall piece on an edge two roads share (the jumps between the
##    roads go over it), near a hazard, a checkpoint or the gate;
##  - thin out a solid piece with the quality setting: collision is the same
##    at Low, Medium and High.
class_name Dressing
extends RefCounted

const TILE := 12.0
const CLEAR := 6.2                  # nothing solid over a paved width below this height
const FLIGHT_CLEAR := 24.0          # ...nor below this over a kicker's flight (trucks off a kicker, a rider on top)
const LANE_MARGIN := 0.3            # a solid piece keeps this far outside the outer lane line
const STRIP_HALF := LevelRun.STRIP_WIDTH * 0.5             # half an exit lane or on-ramp (LevelRun.STRIP_WIDTH)
const STRIP_OUT := 0.7              # a strip's own edge tile stands this far outside it
const BEHIND := 150.0               # dressed this far before the first place the runner stands
const TALL_CLEAR := 10.0            # a tall piece keeps this far along the road from a hazard, a checkpoint and the gate
const GANTRY_BEFORE := 80.0         # no sign gantry this far before a hazard (its lamps are not the hazard's)
const GANTRY_AFTER := 25.0
const SHARED_MARGIN := 60.0         # an edge counts as shared this far before and after two roads run together
const BUSY_AFTER := 40.0            # a big frame by the road keeps this far past a hazard too
const HAZARD_ALONG := 10.0          # a hazard's own space: this far before and after it
const HAZARD_HEIGHT := 14.0
const EYE_FROM := 150.0              # a hazard is kept in sight from this far before it...
const EYE_STEP := 5.0               # ...and from every this many metres nearer. From 150 m nothing may cross the
                                    # line; nearer, nothing may hide the hazard at two places in a row (a thin
                                    # post that flicks across the line within 5 m of travel hides nothing)
const EYES: Array[float] = [4.82, 2.92]      # the eye on a van roof and on a flatbed deck
const SIGHT_TARGETS: Array[float] = [2.0, 4.7]
const SIGHT_REACH := 14.0           # only pieces this close to a paved edge are tested against sight lines
const TOUCH_REACH := 30.0           # a piece further than this from every paved edge is out of reach: no collision
const SKYLINE_BEYOND := 1500.0
const GROUND_EASE := 36.0           # the ground changes height over this far either side of a change of theme
const DEFAULT_THEME := "port_approach"

## One road to dress: the main road or an upper road.
class Line extends RefCounted:
	var id := "main"
	var road: Road
	var lanes := 3
	var from := 0.0
	var to := 0.0
	var upper: LevelUpper = null

	func half(sgn: float, s := NAN) -> float:
		return road.right_edge(s) if sgn > 0.0 else -road.left_edge(s)

	func half_lanes() -> float:
		return float(lanes) * Road.LANE_WIDTH * 0.5

	## The distance along the main road of a place on this road.
	func main_s(s: float) -> float:
		return upper.main_s(s) if upper != null else s

var run: LevelRun
var seed_value := 1
var density := 1.0
var lines: Array[Line] = []
var stretches: Array = []               # [{theme, from, to}], distances along the main road, in order
var from_s := 0.0
var to_s := 0.0
var placements: Array[Dictionary] = []  # {piece, model, xform, solid, s, rule, theme, road, lanes}
var skipped: Array[Dictionary] = []     # {piece, s, why}: what a rule wanted and the keep-out rules refused
var lamps: Array[Dictionary] = []       # {at, colour, kind, ground}: the light sources of what was placed, in the world
var grounds: Array[Dictionary] = []     # {from, to, y, colour, shine}: the surface below the road, per stretch
var sight: Array = []                   # [[eye, target, hazard distance], ...] in the world
var boards := {}                        # board id -> {xform (of the board face), width, height}

var _strips: Array = []
var _hazards: Array = []                # {at, x0, x1, base}
var _keep_tall: Array[float] = []       # distances a tall piece keeps away from
var _fixtures: Array = []               # [from, to] of each fixed structure the runner stands on
var _main: Line
var _rays := 0
var _default_theme := DEFAULT_THEME    # the level's world's own first theme

## Work out the dressing of a level. `p_density` (0..1) thins the layers
## marked "thin" and nothing else.
static func of(p_run: LevelRun, p_density := 1.0) -> Dressing:
	var d := Dressing.begin(p_run, p_density)
	Steps.run_all(d.steps())
	return d

## of() in steps (see Steps), for a caller that spreads it over frames: begin()
## makes the empty dressing, its steps() work it out, layer by layer.
static func begin(p_run: LevelRun, p_density := 1.0) -> Dressing:
	var d := Dressing.new()
	d.run = p_run
	d.density = clampf(p_density, 0.0, 1.0)
	d.seed_value = int(p_run.def.data.seed)
	return d

func steps() -> Array:
	return [_survey, _place_all, _unhang]

## The theme of the stretch that holds main distance s.
func theme_at(s: float) -> String:
	for st: Dictionary in stretches:
		if s >= float(st.from) and s < float(st.to):
			return String(st.theme)
	return _default_theme

## Height of the theme's ground above the road surface at s, eased across a change of theme.
func ground_at(s: float) -> float:
	for i in range(1, stretches.size()):
		var edge := float(stretches[i].from)
		if absf(s - edge) < GROUND_EASE:
			var before := float(DressKit.theme(String(stretches[i - 1].theme)).ground.y)
			var after := float(DressKit.theme(String(stretches[i].theme)).ground.y)
			return lerpf(before, after, smoothstep(edge - GROUND_EASE, edge + GROUND_EASE, s))
	return float(DressKit.theme(theme_at(s)).ground.y)

## A number in [0, 1) that depends only on the seed and what is asked.
func chance(a: int, b: int, c := 0) -> float:
	var x := (seed_value * 73856093) ^ (a * 19349663) ^ (b * 83492791) ^ (c * 2654435761)
	x = (x ^ (x >> 13)) * 1274126177
	x = x ^ (x >> 16)
	return float(x & 0xFFFFFF) / 16777216.0

# ---- what the level is --------------------------------------------------------------------

func _survey() -> void:
	var road := run.road
	_main = Line.new()
	_main.road = road
	_main.lanes = run.plan.lanes
	var first := float(run.plan.sections[0].at) if not run.plan.sections.is_empty() else 0.0
	from_s = maxf(road.from_s, first - BEHIND)
	to_s = road.to_s
	_main.from = from_s
	_main.to = to_s
	lines.append(_main)
	for uid: String in run.uppers:
		var geo: LevelUpper = run.uppers[uid].geo
		var l := Line.new()
		l.id = uid
		l.road = run.uppers[uid].road
		l.lanes = geo.lanes
		l.upper = geo
		l.from = maxf(l.road.from_s, geo.upper_s(from_s))
		l.to = l.road.to_s
		lines.append(l)
	_strips = run.strips()
	for h: Dictionary in run.plan.hazards:
		var x0 := INF
		var x1 := -INF
		var base := 0.0
		for lane: Variant in h.lanes:
			var c := run.def.lane_offset(float(lane))
			x0 = minf(x0, c - Road.LANE_WIDTH * 0.5)
			x1 = maxf(x1, c + Road.LANE_WIDTH * 0.5)
			base = maxf(base, run.def.lane_height(int(lane), float(h.at)))
		_hazards.append({"id": String(h.id), "at": float(h.at), "x0": x0, "x1": x1, "base": base, "lanes": h.lanes})
		_keep_tall.append(float(h.at))
	for i: int in run.plan.checkpoints:
		_keep_tall.append(float(run.plan.sections[i].at))
	_keep_tall.append(run.finish_s)
	# A fixed structure the runner stands on (a toll canopy): tall pieces and sign gantries keep clear of it.
	for f: Dictionary in run.def.data.flows:
		var kinds: Array = f.get("kinds", [])
		if kinds.is_empty() or not bool(LevelCatalog.vehicle(String(kinds[0])).get("fixture", false)):
			continue
		var front := float(f.get("front", 0.0))
		var length := float(LevelCatalog.vehicle(String(kinds[0])).get("length", 12.0))
		_fixtures.append([front - length, front])
		var at := front - length
		while at <= front + 0.01:
			_keep_tall.append(at)
			at += TALL_CLEAR * 0.5
	# The level's stretches, in order: a theme runs from its `from` to the next
	# theme's, and the first one also covers the road before it.
	# A theme of another world (a level written before its world had themes) gives way to its own world's first.
	var look: Dictionary = run.def.data.look
	var world := WorldLook.of(String(look.get("kit", "")))
	_default_theme = String(world.get("theme", DEFAULT_THEME))
	var world_no := DressKit.world_of(_default_theme)
	var named: Array = (look.get("themes", []) as Array).duplicate()
	named.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.from) < float(b.from))
	for st: Dictionary in named:
		if not DressKit.THEMES.has(String(st.theme)):
			continue
		var id := String(st.theme) if DressKit.world_of(String(st.theme)) == world_no else _default_theme
		if not stretches.is_empty():
			if id == _default_theme and id != String(st.theme) and String(stretches[-1].theme) == id:
				continue
			stretches[-1].to = float(st.from)
		stretches.append({"theme": id, "from": -INF if stretches.is_empty() else float(st.from), "to": INF})
	if stretches.is_empty():
		stretches.append({"theme": _default_theme, "from": -INF, "to": INF})
	_sight_lines()

## The lines of sight that must stay open: from an eye on a roof in every
## lane, 150 m and nearer before each hazard, to the hazard across its lanes.
func _sight_lines() -> void:
	var def := run.def
	var all_lanes: Array[int] = []
	for l in range(1, _main.lanes + 1):
		all_lanes.append(l)
	for u: Dictionary in def.data.road.get("upper", []):
		for k in int(u.lanes):
			all_lanes.append(-k if String(u.side) == "left" else _main.lanes + 1 + k)
	# The hazards' own warning lamps, where the level is built (they stand beside the lanes).
	var lamps_of := {}
	if run.hazards != null:
		for node: Hazard in run.hazards.list:
			var list: Array[Vector3] = []
			for lamp: MeshInstance3D in node._lamps:
				if is_instance_valid(lamp) and lamp.is_inside_tree():
					list.append(lamp.global_position)
			lamps_of[String(node.id)] = list
	for h: Dictionary in _hazards:
		var at := float(h.at)
		var targets: Array[Vector3] = []
		for lane: Variant in h.lanes:
			for y: float in SIGHT_TARGETS:
				targets.append(lane_point(int(lane), at, y))
		targets.append_array(lamps_of.get(String(h.id), []))
		# From the lanes of the hazard's own road: a deck hides the other road's hazards anyway.
		var on := String(def.upper_of(int(h.lanes[0])).get("id", "main"))
		for lane: int in all_lanes:
			var up := def.upper_of(lane)
			if String(up.get("id", "main")) != on:
				continue
			var back := EYE_FROM
			var station := 0
			var first_ray := _rays
			_rays += EYES.size() * targets.size()
			while back >= EYE_STEP:
				var s := at - back
				back -= EYE_STEP
				station += 1
				if s < from_s or (not up.is_empty() and not def.upper_road(String(up.id)).covers(s)):
					continue
				var ray := first_ray
				for eye: float in EYES:
					var e := lane_point(lane, s, eye)
					for t in targets:
						# [eye, target, the hazard's distance, the eye's, which ray (lane, eye height, target), which place along it]
						sight.append([e, t, at, s, ray, station])
						ray += 1

## A point over the middle of a lane (an upper road's too), `above` its own surface.
func lane_point(lane: int, s: float, above: float) -> Vector3:
	var f := run.road.frame(s, run.def.lane_offset(float(lane)))
	return f.origin + Vector3.UP * (run.def.lane_height(lane, s) + above)

# ---- placing ---------------------------------------------------------------------------------

## Every layer on every line, as steps (one layer on one line each), in the
## order placing them in one go takes.
func _place_all() -> Array:
	var out: Array = []
	# What every road gets, except over a stretch whose theme has road layers of its own.
	var own := false
	for st: Dictionary in stretches:
		own = own or DressKit.theme(String(st.theme)).has("road")
	for line in lines:
		var n := 0
		for layer: Dictionary in DressKit.ROAD_LAYERS:
			if not own:
				out.append(_layer.bind(line, layer, "", n))
			else:
				for st: Dictionary in stretches:
					if not DressKit.theme(String(st.theme)).has("road"):
						out.append(_layer.bind(line, layer, "", n, float(st.from), float(st.to)))
			n += 1
	if own:
		for st: Dictionary in stretches:
			var theme := DressKit.theme(String(st.theme))
			if not theme.has("road"):
				continue
			var n := 50
			for layer: Dictionary in theme.road:
				for line in lines:
					out.append(_layer.bind(line, layer, String(st.theme), n, float(st.from), float(st.to)))
				n += 1
	# Theme layers: each over the stretches of its theme.
	for si in stretches.size():
		var st: Dictionary = stretches[si]
		var a := maxf(float(st.from), from_s)
		var b := minf(float(st.to), to_s)
		if b <= a:
			continue
		var theme := DressKit.theme(String(st.theme))
		out.append(_ground.bind({"from": a, "to": b, "y": float(theme.ground.y), "colour": theme.ground.colour, "shine": float(theme.ground.shine)}))
		var n := 100
		for layer: Dictionary in theme.layers:
			for line in lines:
				out.append(_layer.bind(line, layer, String(st.theme), n, a, b))
			n += 1
	if int(run.def.data.world) == 1:
		out.append(_port_landmarks)
	out.append(_skyline)
	return out

## Place a second row behind the roadside scenery. Each composition is
## anchored to a gameplay event so a changed traffic preset moves it too.
func _port_landmarks() -> void:
	var at := {}
	for h: Dictionary in _hazards:
		at[h.id] = float(h.at)
	for gap: Dictionary in run.def.data.road.gaps:
		at[gap.id] = float(gap.from)
	match run.id:
		"w1-01-clock-in" when at.has("wharf_ball"):
			# The broken quay opens onto the freighter alongside the service pier.
			_landmark("ship", at.broken_quay + 56, 1, 48)
			_landmark("crane_sts", at.broken_quay + 74, -1, 45)
			_landmark("control", at.wharf_ball + 55, -1, 32)
		"w1-02-fast-lane" when at.has("inspection_scanner"):
			# A customs shed on the scanner side, a pair of raised jibs at the lock.
			_row("warehouse", at.inspection_scanner + 42, 1, 6)
			_landmark("crane_far_up", at.harbour_lock + 28, -1, 59)
			_landmark("crane_far_up", at.harbour_lock + 74, -1, 59)
		"w1-03-spill" when at.has("transfer_spill"):
			# Loading bays line the cargo transfer. The floodlights bracket the vault.
			_row("warehouse", at.transfer_spill - 36, -1, 8)
			_landmark("flood", at.drum - 24, -1, 34)
			_landmark("flood", at.drum + 25, 1, 34)
		"w1-04-double-decker" when at.has("crest_swing"):
			# Tall, staggered masts give a height reference on the drop back down.
			for i in 4:
				_landmark("flood", at.crest_swing - 42 + i * 46, 1, 34)
			_landmark("ship", at.open_berth + 30, -1, 43)
		"w1-05-toll" when at.has("paper_load"):
			_row("warehouse", at.paper_load + 76, 1, 5)
			_landmark("control", at.green + 16, -1, 32)
			_landmark("flood", at.green + 6, 1, 34)
		"w1-06-contraflow" when at.has("paving_load"):
			# Screen off the work yard and follow the reversed lane with work lights.
			_row("noise", at.intrusion - 36, 1, 8, 0.65, 0.0)
			for i in 3:
				_landmark("flood", at.paving_load - 70 + i * 56, -1, 33)
		"w1-07-tanker-run" when at.has("trench"):
			# The refinery closes in around the fuse, then stops at the trench.
			for i in 4:
				_landmark("tank_farm", at.fire + 22 + i * 76, -1 if i % 2 else 1, 36)
			_landmark("tank_farm", at.trench - 94, -1, 42)
			_landmark("flood", at.trench + 20, 1, 38)
		"w1-08-last-exit" when at.has("yard_ball"):
			_row("yard_fence", at.yard_ball - 80, -1, 9, 0.65, 0.0)
			_landmark("control", at.scanner + 45, 1, 35)
			_landmark("crane_sts", at.lift + 65, -1, 48)
			_landmark("crane_sts", at.lift + 65, 1, 48)

func _row(piece: String, s: float, side: int, count: int, setback := 32.0, height := NAN) -> void:
	for i in count:
		_landmark(piece, s + TILE * i, side, setback, height)

func _landmark(piece: String, s: float, side: int, setback: float, height := NAN) -> void:
	var info := DressKit.piece(piece, _main.lanes)
	var quay := piece.begins_with("crane")
	var turn := _turn("quay" if quay else "along", side, 0.0)
	var box := Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * (info.bounds as AABB)
	var reach := -box.position.x if side > 0 else box.end.x
	var x := side * (_outer(s, side) + setback + reach)
	var floor_y := ground_at(s) if is_nan(height) else height
	var xf := _main.road.frame(s, x)
	xf.basis = Basis(Vector3.UP, _main.road.path.heading(s) + turn)
	xf.origin.y += floor_y
	if not is_nan(height):
		# The 12 m acoustic panels and fence have their own narrow quay.
		if not _main.road.has_surface(s - 6.0) or not _main.road.has_surface(s + 6.0):
			return
		if _add(_main, piece, info, xf, s, "landmark", theme_at(s)):
			var wall := DressKit.piece("retaining_wall")
			var support := xf.translated_local(Vector3(0.0, 1.8, 0.0))
			_add(_main, "retaining_wall", wall, support, s, "foundation", theme_at(s))
	else:
		_add(_main, piece, info, xf, s, "landmark", theme_at(s))

func _ground(g: Dictionary) -> void:
	grounds.append(g)

func _layer(line: Line, layer: Dictionary, theme: String, index: int, a := -INF, b := INF) -> void:
	# A road layer covers the whole road; a theme layer the stretch (in the main road's distances).
	match String(layer.rule):
		"edge": _edges(line, layer, theme, index, a, b)
		"curve": _curve_signs(line, layer, theme, index, a, b)
		"under": _under(line, layer, theme, index, a, b)
		"line": _lines(line, layer, theme, index, a, b)
		"over": _over(line, layer, theme, index, a, b)
		"beside": _beside(line, layer, theme, index, a, b)
		"far": _far(line, layer, theme, index, a, b)
		"ahead": _ahead(line, layer, theme, index, a, b)
		"centre": _centre(line, layer, theme, index, a, b)

## The stations k * every + phase of a layer on a line, within the stretch.
func _stations(line: Line, layer: Dictionary, a: float, b: float) -> Array:
	var every := float(layer.every)
	var phase := float(layer.get("phase", every * 0.5))
	var out: Array = []
	var k := int(ceilf((line.from - phase) / every))
	while float(k) * every + phase < line.to:
		var s := float(k) * every + phase
		var ms := line.main_s(s)
		if ms >= a and ms < b:
			out.append([k, s])
		k += 1
	return out

func _thinned(layer: Dictionary, info: Dictionary, index: int, k: int, side := 0) -> bool:
	return bool(layer.get("thin", false)) and not bool(info.solid) and density < 1.0 and chance(index * 7 + 3, k, side) >= density

func _edges(line: Line, layer: Dictionary, theme: String, index: int, a: float, b: float) -> void:
	var name := String(layer.piece)
	var info := DressKit.piece(name, line.lanes)
	if (info.parts as Array).is_empty():
		return
	var sides := String(layer.get("sides", "both"))
	var out := float(layer.get("out", 0.0))
	var lift := float(layer.get("lift", 0.0))
	for st: Array in _stations(line, layer, a, b):
		var k: int = st[0]
		var s: float = st[1]
		var how := sides
		if how == "theme":
			# The lamps' rhythm is the theme's: alternating sides, or a pair at every station.
			how = String(DressKit.theme(theme_at(line.main_s(s))).get("lamps", "alternate"))
		var want: Array[float] = [-1.0, 1.0]
		if how == "alternate":
			want = [1.0 if posmod(k, 2) == 0 else -1.0]
		elif how == "left":
			want = [-1.0]
		elif how == "right":
			want = [1.0]
		if bool(layer.get("surface", false)) and not _paved(line, s):
			continue
		if bool(layer.get("whole", false)) and not _whole_on_surface(line, s, info):
			continue
		for sgn: float in want:
			if _thinned(layer, info, index, k, int(sgn)):
				continue
			# A rock step stands only under an upper road's edge that faces the road below it.
			if bool(layer.get("shared", false)):
				if line.upper != null and _shared(line, s, sgn):
					var at := line.road.frame(s, sgn * (line.half(sgn, s) + out)) * Transform3D(Basis(), Vector3(0.0, lift, 0.0))
					_add(line, name, info, _sided(at, sgn), s, String(layer.rule), theme)
				continue
			var placed := _edge_piece(line, name, info, s, sgn, out, lift, layer, theme)
			if not placed and how == "alternate":
				_edge_piece(line, name, info, s, -sgn, out, lift, layer, theme)

## True when a piece placed at s has road under all of its length (its
## bounds along -z, a metre apart): a tile that would reach over a gap is left out.
func _whole_on_surface(line: Line, s: float, info: Dictionary) -> bool:
	var b: AABB = info.bounds
	var z := b.position.z
	while z <= b.end.z + 0.001:
		if not _paved(line, s - z):
			return false
		z += 1.0
	return _paved(line, s - b.end.z)

## Road at s for the edge pieces: the line's surface, and on the main road a
## lift bridge's opening as well (the bridge is its own art; its edges stay as they were).
func _paved(line: Line, s: float) -> bool:
	if line.road.has_surface(s):
		return true
	if line.upper != null or run.plan.lift == null:
		return false
	for g: Dictionary in run.def.data.road.gaps:
		if run.plan.lift.covers(g) and s >= float(g.from) and s <= float(g.to):
			return true
	return false

## One `side` piece at s on one side of a line: on the outer edge of an exit
## lane or on-ramp where one runs there, and on the road's own edge too while
## the two are apart.
func _edge_piece(line: Line, name: String, info: Dictionary, s: float, sgn: float, out: float, lift: float, layer: Dictionary, theme: String) -> bool:
	var rule := String(layer.rule)
	var any := false
	var use := name
	var use_info := info
	var shared := _shared(line, s, sgn)
	if shared:
		if bool(info.tall):
			skipped.append({"piece": name, "s": s, "why": "an edge two roads share"})
			return false
		var instead := String((DressKit.PIECES[name] as Dictionary).get("shared", ""))
		if instead == "none":
			return false
		if instead != "":
			use = instead
			use_info = DressKit.piece(instead)
	var apart := true
	for strip: Array in _strips_on(line, s, sgn):
		var c := float((strip[2] as Callable).call(s))
		var h := float((strip[3] as Callable).call(s))
		var c2 := float((strip[2] as Callable).call(s + 1.0))
		var h2 := float((strip[3] as Callable).call(s + 1.0))
		var x := absf(c) + STRIP_HALF + STRIP_OUT + out
		var at := line.road.frame(s, sgn * x)
		at.origin.y += h + lift
		at.basis *= Basis(Vector3.UP, -atan(c2 - c)) * Basis(Vector3.RIGHT, atan(h2 - h))
		# A barrier must not continue into air past a service lane's end.
		if s - (use_info.bounds as AABB).end.z < float(strip[0]) or s - (use_info.bounds as AABB).position.z > float(strip[1]):
			apart = false
			continue
		any = _add(line, use, use_info, _sided(at, sgn), s, rule, theme) or any
		# The road's own edge is built only while every strip is still apart from it (an on-ramp coming in).
		for ds: float in [-TILE * 0.5, 0.0, TILE * 0.5]:
			var near := clampf(s + ds, float(strip[0]), float(strip[1]))
			apart = apart and absf(float((strip[2] as Callable).call(near))) - STRIP_HALF - line.half(sgn, s) > 0.15
	if not apart:
		return any
	var xf := line.road.frame(s, sgn * (line.half(sgn, s) + out)) * Transform3D(Basis(), Vector3(0.0, lift, 0.0))
	return _add(line, use, use_info, _sided(xf, sgn), s, rule, theme) or any

## A `side` piece's frame on the left edge: turned half round, so its road side still faces the road.
static func _sided(xf: Transform3D, sgn: float) -> Transform3D:
	return xf if sgn > 0.0 else xf * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)

## The exit lanes and on-ramps that run beside the main road on this side at s.
func _strips_on(line: Line, s: float, sgn: float) -> Array:
	var out: Array = []
	if line != _main:
		return out
	for strip: Array in _strips:
		if s >= float(strip[0]) and s <= float(strip[1]) and signf(float((strip[2] as Callable).call(s))) == sgn:
			out.append(strip)
	return out

## True where this edge of this road faces another road that runs beside it:
## the jumps between the two roads go over it.
func _shared(line: Line, s: float, sgn: float) -> bool:
	if line == _main:
		for other in lines:
			if other.upper != null and other.upper.side_sign == sgn and s > other.upper.from - SHARED_MARGIN and s < other.upper.to + SHARED_MARGIN:
				return true
		return false
	var ms := line.main_s(s)
	return sgn == -line.upper.side_sign and ms > line.upper.from - SHARED_MARGIN and ms < line.upper.to + SHARED_MARGIN

func _curve_signs(line: Line, layer: Dictionary, theme: String, index: int, a: float, b: float) -> void:
	var info := DressKit.piece(String(layer.piece), line.lanes)
	if (info.parts as Array).is_empty():
		return
	for st: Array in _stations(line, layer, a, b):
		var s: float = st[1]
		if s < 0.0 or s > line.road.path.length:
			continue
		var k := float(line.road.path._piece(s).k)
		if k == 0.0:
			continue
		# A left-hand curve (k > 0) has its outside on the right; the arrows point into the bend.
		var sgn := 1.0 if k > 0.0 else -1.0
		_edge_piece(line, String(layer.piece), info, s, sgn, 0.0, 0.0, layer, theme)

func _under(line: Line, layer: Dictionary, theme: String, _index: int, a: float, b: float) -> void:
	var info := DressKit.piece(String(layer.piece), line.lanes)
	if (info.parts as Array).is_empty():
		return
	for st: Array in _stations(line, layer, a, b):
		var s: float = st[1]
		if not line.road.has_surface(s):
			continue
		var xf := line.road.frame(s)
		if layer.piece in ["span", "pier"]:
			# No girders sticking through a cut bank. Keep a pier only
			# when the span that it carries can stand here too.
			if not _continuous(line.road, s - TILE * 0.5, s + TILE * 0.5):
				continue
			# There is no one-lane casting. Fit the actual imported width
			# to the paving, including an asymmetric shoulder at a split.
			var bounds: AABB = info.bounds
			var left := line.road.left_edge(s)
			var right := line.road.right_edge(s)
			for z: float in [bounds.position.z, bounds.end.z]:
				left = maxf(left, line.road.left_edge(s - z))
				right = minf(right, line.road.right_edge(s - z))
			# On tight curves the corner of a straight flange can reach
			# outside the shoulder. Inset by the measured bend and keep the
			# flange below the asphalt even where the grade changes.
			var inset := 0.04
			var lower := 0.0
			for ds: float in [-TILE * 0.5, TILE * 0.5]:
				var end := line.road.frame(s + ds)
				inset = maxf(inset, absf((end.origin - xf.origin).dot(xf.basis.x)) + 0.04)
				lower = maxf(lower, xf.origin.y - xf.basis.z.y * ds - end.origin.y)
			xf.origin += xf.basis.x * ((left + right) * 0.5)
			xf.origin.y -= lower + 0.05
			xf.basis.x *= maxf(0.1, right - left - 2.0 * inset) / bounds.size.x
			if layer.piece == "pier":
				# A column stays vertical, even under a ramp.
				xf.basis = Basis(Vector3.UP, line.road.path.heading(s)).scaled_local(Vector3(xf.basis.x.length(), 1.0, 1.0))
		_add(line, String(layer.piece), info, xf, s, "under", theme)

static func _continuous(road: Road, start: float, end: float) -> bool:
	if start < road.from_s or end > road.to_s:
		return false
	for gap: Array in road.gaps:
		if start < float(gap[1]) and end > float(gap[0]):
			return false
	return true

## Fit the yellow stencil to each actual slab. A straight 12 m tile on
## the tighter port bends crosses the white stripe or projects into air.
func _shoulder_paint(line: Line, info: Dictionary, theme: String, a: float, b: float) -> void:
	var road := line.road
	for i in range(1, road.sections.size()):
		var s0 := road.sections[i - 1]
		var s1 := road.sections[i]
		var s := (s0 + s1) * 0.5
		if s1 - s0 < 0.001 or s < line.from or s >= line.to or line.main_s(s) < a or line.main_s(s) >= b or not road.has_surface(s):
			continue
		if road.in_junction(s0, s1):
			continue
		for side: float in [-1.0, 1.0]:
			if minf(road.shoulder_at(s0, side), road.shoulder_at(s1, side)) < 0.8:
				continue
			var x := side * (line.half_lanes() + 0.26)
			var p := road.frame(s0, x).origin
			var q := road.frame(s1, x).origin
			var basis := Basis.looking_at(q - p, Vector3.UP)
			basis.z *= p.distance_to(q) / TILE
			_add(line, "mark_edge", info, Transform3D(basis, (p + q) * 0.5), s, "line", theme)

func _lines(line: Line, layer: Dictionary, theme: String, index: int, a: float, b: float) -> void:
	var info := DressKit.piece(String(layer.piece), line.lanes)
	if (info.parts as Array).is_empty():
		return
	if layer.piece == "mark_edge":
		_shoulder_paint(line, info, theme, a, b)
		return
	var offsets: Array[float] = []
	match String(layer.get("on", "lanes")):
		"lanes":
			# Studs sit 0.25 m off each dashed line, so both read.
			for i in range(1, line.lanes):
				offsets.append((float(i) - float(line.lanes) * 0.5) * Road.LANE_WIDTH + 0.25)
		"centres":
			for i in line.lanes:
				offsets.append(line.road.lane_offset(i))
	for st: Array in _stations(line, layer, a, b):
		var k: int = st[0]
		var s: float = st[1]
		var bounds: AABB = info.bounds
		if not _continuous(line.road, s - bounds.end.z, s - bounds.position.z) or line.road.in_junction(s - bounds.end.z, s - bounds.position.z):
			continue
		for i in offsets.size():
			if _thinned(layer, info, index, k, i):
				continue
			_add(line, String(layer.piece), info, line.road.frame(s, offsets[i]), s, "line", theme)

## Sign gantries: one at each of the level's boards (the board's text goes on
## its message board), and one every `every` metres where nothing is near.
func _over(line: Line, layer: Dictionary, theme: String, _index: int, a: float, b: float) -> void:
	if line != _main:
		return
	var taken: Array[float] = []
	for p: Dictionary in run.def.data.props:
		if String(p.type) != "sign":
			continue
		var s := float(p.at)
		if s < a or s >= b:
			continue
		taken.append(s)
		# At a board only a full gantry will do (its message board carries the text);
		# where one does not fit, the level's own board stays.
		var where := _gantry(line, s, theme, false)
		if not where.is_empty():
			boards[String(p.id)] = where
	for st: Array in _stations(line, layer, a, b):
		var s: float = st[1]
		var free := s > 0.0 and s < run.finish_s - 40.0
		for t in taken:
			free = free and absf(t - s) > 110.0
		for h: Dictionary in _hazards:
			free = free and (s < float(h.at) - GANTRY_BEFORE or s > float(h.at) + GANTRY_AFTER)
		for i: int in run.plan.checkpoints:
			free = free and absf(float(run.plan.sections[i].at) - s) > 30.0
		for fx: Array in _fixtures:
			free = free and (s < float(fx[0]) - GANTRY_BEFORE or s > float(fx[1]) + GANTRY_AFTER)
		if free:
			_gantry(line, s, theme)
		else:
			skipped.append({"piece": "gantry", "s": s, "why": "a board, hazard, checkpoint, fixed structure or the gate is near"})

## A full gantry where both of its posts have ground to stand on, else an arm
## from the side that does. Returns where its message board is ({} when nothing fits).
func _gantry(line: Line, s: float, theme: String, arm_too := true) -> Dictionary:
	var full := DressKit.piece("gantry", line.lanes)
	if not (full.parts as Array).is_empty() and not _shared(line, s, -1.0) and not _shared(line, s, 1.0):
		var xf := line.road.frame(s)
		if _add(line, "gantry", full, xf, s, "over", theme):
			return _board_of(full, xf)
	var arm := DressKit.piece("gantry_cantilever")
	if not arm_too or (arm.parts as Array).is_empty():
		return {}
	# The arm stands on the right edge only: mirrored for the left it would be drawn inside out.
	if _shared(line, s, 1.0) or not _strips_on(line, s, 1.0).is_empty():
		return {}
	var at := line.road.frame(s, line.half(1.0))
	if _add(line, "gantry_cantilever", arm, at, s, "over", theme):
		return _board_of(arm, at)
	return {}

func _board_of(info: Dictionary, xf: Transform3D) -> Dictionary:
	for part: Dictionary in info.parts:
		if String(part.name) == "light_board":
			var box: AABB = (part.xform as Transform3D) * (part.mesh as Mesh).get_aabb()
			return {"xform": xf * Transform3D(Basis(), box.get_center() + Vector3(0.0, 0.0, 0.04)), "width": box.size.x, "height": box.size.y}
	return {}

func _beside(line: Line, layer: Dictionary, theme: String, index: int, a: float, b: float) -> void:
	if line != _main:
		return
	var pieces: Array = layer.pieces
	var sides := String(layer.get("sides", "both"))
	for st: Array in _stations(line, layer, a, b):
		var k: int = st[0]
		var s: float = st[1]
		for sgn: float in [-1.0, 1.0]:
			if (sides == "left" and sgn > 0.0) or (sides == "right" and sgn < 0.0):
				continue
			var side_i := 0 if sgn < 0.0 else 1
			if chance(index, k, side_i) >= float(layer.get("chance", 1.0)):
				continue
			var name := String(pieces[int(chance(index + 31, k, side_i) * float(pieces.size())) % pieces.size()])
			var info := DressKit.piece(name, line.lanes)
			if (info.parts as Array).is_empty() or _thinned(layer, info, index, k, side_i):
				continue
			var yaw := _turn(String(layer.get("turn", "along")), sgn, chance(index + 57, k, side_i))
			var box := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * (info.bounds as AABB)
			var reach := -box.position.x if sgn > 0.0 else box.end.x       # how far the piece reaches back toward the road
			if bool(layer.get("origin", false)):
				reach = 0.0
			var x := _outer(s, sgn) + float(layer.out) + reach
			var xf := line.road.frame(s, sgn * x)
			var lift := float(layer.ground) + ground_at(s) - float(DressKit.theme(theme).ground.y)
			if bool(layer.get("above", false)):
				lift += _upper_lift(s, sgn)
			xf = Transform3D(Basis(Vector3.UP, line.road.path.heading(clampf(s, 0.0, line.road.path.length)) + yaw),
				xf.origin + Vector3.UP * lift)
			_add(line, name, info, xf, s, "far" if bool(layer.get("always", false)) else "beside", theme)

## Turn of a `free` piece about its own centre. "along": its -x side faces the
## road (a stack's ledge, a quay row). "quay": its -x side faces away (a crane's
## boom over the water). "any": one of the two ways round, a little askew.
## "drift": along the road, up to a quarter turn off.
static func _turn(how: String, sgn: float, r: float) -> float:
	match how:
		"quay":
			return PI if sgn > 0.0 else 0.0
		"any":
			return (0.0 if r < 0.5 else PI * 0.5) + (r * 7.0 - floorf(r * 7.0) - 0.5) * 0.5
		"drift":
			return (r - 0.5) * 1.5
		"spin":
			return r * TAU
	return 0.0 if sgn > 0.0 else PI

## How far from the main driving line the ground vehicles drive on reaches on
## one side at s: the paved edge, an exit lane or on-ramp, an upper road.
func _outer(s: float, sgn: float) -> float:
	var x := run.side_edge(s, sgn, 30.0)
	for other in lines:
		if other.upper == null or other.upper.side_sign != sgn:
			continue
		var u := other.upper
		# Beside the stretch where it runs with the main road, and out to where it swings away.
		var lead := LevelUpper.LEAD + 2.0 * deg_to_rad(LevelUpper.SWING_ANGLE) * LevelUpper.SWING_RADIUS + LevelRun.UPPER_BEFORE
		if s > u.from - lead and s < u.to + lead and other.road.has_surface(u.upper_s(s)):
			var swing := 0.0 if (s > u.from - 20.0 and s < u.to + 20.0) else 23.0
			x = maxf(x, absf(u.centre) + other.half(1.0) + 1.0 + swing)
	return x

## How far above the main road the highest road beside it on this side stands at s (a terrace).
func _upper_lift(s: float, sgn: float) -> float:
	var lift := 0.0
	for other in lines:
		if other.upper != null and other.upper.side_sign == sgn and s > other.upper.from and s < other.upper.to:
			lift = maxf(lift, other.upper.height(s))
	return lift

func _far(line: Line, layer: Dictionary, theme: String, index: int, a: float, b: float) -> void:
	if line != _main:
		return
	var pieces: Array = layer.pieces
	var sides := String(layer.get("sides", "both"))
	var per_km := float(layer.per_km)
	# One candidate place per 50 m of road, taken with the chance that gives `per_km`.
	var k := int(ceilf(a / 50.0))
	while float(k) * 50.0 < b:
		var s := float(k) * 50.0 + 25.0
		k += 1
		if s < a or s >= b:
			continue
		for sgn: float in [-1.0, 1.0]:
			if (sides == "left" and sgn > 0.0) or (sides == "right" and sgn < 0.0):
				continue
			var side_i := 0 if sgn < 0.0 else 1
			if chance(index, k, side_i) >= per_km * 0.05:
				continue
			var name := String(pieces[int(chance(index + 31, k, side_i) * float(pieces.size())) % pieces.size()])
			var info := DressKit.piece(name, line.lanes)
			if (info.parts as Array).is_empty() or _thinned(layer, info, index, k, side_i):
				continue
			var span: Array = layer.out
			var size := (info.bounds as AABB).size
			var x := _outer(s, sgn) + lerpf(float(span[0]), float(span[1]), chance(index + 77, k, side_i)) + maxf(size.x, size.z) * 0.5
			var yaw := _turn(String(layer.get("turn", "spin")), sgn, chance(index + 57, k, side_i))
			var at := line.road.frame(s, sgn * x).origin
			var xf := Transform3D(Basis(Vector3.UP, line.road.path.heading(clampf(s, 0.0, line.road.path.length)) + yaw),
				at + Vector3.UP * (float(layer.ground) + ground_at(s) - float(DressKit.theme(theme).ground.y)))
			_add(line, name, info, xf, s, "far", theme)

## A pair that closes the view: one each side of the road, near the end of the stretch.
func _ahead(line: Line, layer: Dictionary, theme: String, _index: int, a: float, b: float) -> void:
	if line != _main:
		return
	var s := minf(b, to_s) - 30.0
	if s <= a:
		return
	var n := 0
	for sgn: float in [-1.0, 1.0]:
		var name := String(layer.pieces[n % (layer.pieces as Array).size()])
		n += 1
		var info := DressKit.piece(name, line.lanes)
		if (info.parts as Array).is_empty():
			continue
		var x := _outer(s, sgn) + float(layer.out) + (info.bounds as AABB).size.x * 0.5
		var at := line.road.frame(s, sgn * x).origin
		_add(line, name, info, Transform3D(Basis(Vector3.UP, line.road.path.heading(clampf(s, 0.0, line.road.path.length))), at + Vector3.UP * float(layer.ground)), s, "ahead", theme)

## `free` pieces measured from the main road's centre line (a dam's face under the crest, its
## water beside it): tiled every `every` metres along the stretch, or one at its middle.
func _centre(line: Line, layer: Dictionary, theme: String, _index: int, a: float, b: float) -> void:
	if line != _main:
		return
	var from := maxf(a, maxf(from_s, 0.0))
	var to := minf(b, to_s)
	if to <= from:
		return
	var info := DressKit.piece(String(layer.piece), line.lanes)
	if (info.parts as Array).is_empty():
		return
	var every := float(layer.get("every", 0.0))
	var count := 1 if every <= 0.0 else maxi(1, ceili((to - from) / every - 0.25))
	var first := (from + to) * 0.5 + float(layer.get("along", 0.0)) - every * float(count - 1) * 0.5
	for i in count:
		var s := first + every * float(i)
		var at := line.road.frame(s, float(layer.get("side", 0.0))).origin
		var yaw := line.road.path.heading(clampf(s, 0.0, line.road.path.length)) + deg_to_rad(float(layer.get("turn", 0.0)))
		_add(line, String(layer.piece), info, Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * float(layer.get("ground", 0.0))), s, "far", theme)

## A piece that hangs between two others (a wire between poles) goes where either end's support
## was left out. Its span runs from its origin toward its own -z.
func _unhang() -> void:
	var hung := false
	for p: Dictionary in placements:
		hung = hung or (DressKit.PIECES.get(String(p.piece), {}) as Dictionary).has("hangs")
	if not hung:
		return
	var kept: Array[Dictionary] = []
	for p: Dictionary in placements:
		var def: Dictionary = DressKit.PIECES.get(String(p.piece), {})
		if def.has("hangs"):
			var xf: Transform3D = p.xform
			var ends := [xf.origin, xf * Vector3(0.0, 0.0, -float(def.get("span", 0.0)))]
			var held := 0
			for q: Dictionary in placements:
				if String(q.piece) == String(def.hangs):
					for e: Vector3 in ends:
						held += 1 if (q.xform as Transform3D).origin.distance_to(e) < 2.5 else 0
			if held < 2:
				skipped.append({"piece": String(p.piece), "s": float(p.s), "why": "nothing to hang from"})
				continue
		kept.append(p)
	placements = kept

## The far skyline: the card in a ring round the whole level (a world whose first theme names none has none).
func _skyline() -> void:
	var card := String(DressKit.theme(String(stretches[0].theme)).get("skyline", "skyline"))
	if card == "":
		return
	var info := DressKit.piece(card)
	if (info.parts as Array).is_empty():
		return
	var path := run.road.path
	var centre := Vector3.ZERO
	var count := 0
	var s := 0.0
	var low := INF
	while s <= path.length:
		centre += path.point(s)
		low = minf(low, path.point(s).y)
		count += 1
		s += 50.0
	centre /= float(maxi(count, 1))
	var radius := 0.0
	s = 0.0
	while s <= path.length:
		radius = maxf(radius, Vector2(path.point(s).x - centre.x, path.point(s).z - centre.z).length())
		s += 50.0
	radius += SKYLINE_BEYOND
	var width := (info.bounds as AABB).size.x
	var cards := maxi(6, int(ceilf(TAU * radius / width)))
	# Each card is a chord of the ring: stretched a little so the ends meet.
	var stretch := 2.0 * radius * tan(PI / float(cards)) / width
	for i in cards:
		var ang := TAU * float(i) / float(cards)
		var at := Vector3(centre.x + sin(ang) * radius, low - 34.0, centre.z + cos(ang) * radius)
		# The picture faces +z: turn it to look at the level's middle.
		var basis := Basis(Vector3.UP, ang + PI) * Basis.from_scale(Vector3(stretch, 1.0, 1.0))
		placements.append({"piece": card, "model": String(info.model), "xform": Transform3D(basis, at), "solid": false,
			"s": 0.0, "rule": "skyline", "theme": "", "road": "main", "lanes": 0})

# ---- the keep-out rules -----------------------------------------------------------------------

## Place a piece unless a rule forbids it. Returns whether it was placed.
func _add(line: Line, name: String, info: Dictionary, xf: Transform3D, s: float, rule: String, theme: String) -> bool:
	var ms := line.main_s(s)
	if LevelCrossRun.refuses(self, name, info, xf, ms, rule): return false
	if bool(info.tall):
		for t in _keep_tall:
			if absf(t - ms) < TALL_CLEAR:
				skipped.append({"piece": name, "s": ms, "why": "a hazard, a checkpoint or the gate is here"})
				return false
	if bool(info.busy):
		for h: Dictionary in _hazards:
			if ms > float(h.at) - EYE_FROM and ms < float(h.at) + BUSY_AFTER:
				skipped.append({"piece": name, "s": ms, "why": "it could be taken for the hazard ahead"})
				return false
	var solid := bool(info.solid)
	if solid:
		if _out_of_reach(xf, info, ms):
			solid = false
		else:
			var hit := _zone_hit(xf, info, ms)
			if hit != "":
				skipped.append({"piece": name, "s": ms, "why": "it would stand in " + hit})
				return false
	if not bool(info.flat) and _blocks_sight(xf, info, ms):
		skipped.append({"piece": name, "s": ms, "why": "it would hide a hazard from a roof"})
		return false
	placements.append({"piece": name, "model": String(info.model), "xform": xf, "solid": solid, "s": ms, "rule": rule,
		"theme": theme, "road": line.id, "lanes": line.lanes})
	for l: Dictionary in info.lamps:
		var at: Vector3 = xf * (l.at as Vector3)
		lamps.append({"at": at, "colour": l.colour, "kind": l.kind, "ground": _surface_under(line, at, s), "s": ms, "road": line.id})
	return true

## Height of this line's road surface under a point near distance s along it.
func _surface_under(line: Line, at: Vector3, s: float) -> float:
	return line.road.path.point(line.road.track_s(at, s)).y

## A point in the main road's terms: (distance along, metres right of the line, height above the surface).
func road_point(world: Vector3, guess: float) -> Vector3:
	var road := run.road
	var s := road.track_s(world, guess)
	return Vector3(s, road.side_at(world, s), world.y - road.path.point(s).y)

## True when no part of the piece is within reach of a runner: further than
## TOUCH_REACH from every paved edge, or wholly below where a fall ends.
func _out_of_reach(xf: Transform3D, info: Dictionary, ms: float) -> bool:
	var box: AABB = info.bounds
	var near := INF
	var top := -INF
	for i in 8:
		var p := road_point(xf * box.get_endpoint(i), ms)
		near = minf(near, absf(p.y) - _outer(p.x, signf(p.y)))
		top = maxf(top, p.z)
	return near > TOUCH_REACH or top < -run.kill_depth - 1.0

## The first drive zone or hazard space a solid piece would stand in ("" when it is clear of all).
func _zone_hit(xf: Transform3D, info: Dictionary, ms: float) -> String:
	for box: AABB in info.boxes:
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		var world: Array[Vector3] = []
		for i in 8:
			var w := xf * box.get_endpoint(i)
			world.append(w)
			var p := road_point(w, ms)
			lo = lo.min(p)
			hi = hi.max(p)
		# The main road's lanes.
		if hi.x > run.road.from_s and lo.x < run.road.to_s and hi.y > -_main.half_lanes() - LANE_MARGIN and lo.y < _main.half_lanes() + LANE_MARGIN \
				and lo.z < CLEAR and hi.z > -0.3:
			return "the lanes"
		# Over a kicker's flight (World 2): trucks and their riders fly high above the lanes.
		if hi.y > -_main.half_lanes() - LANE_MARGIN and lo.y < _main.half_lanes() + LANE_MARGIN and lo.z < FLIGHT_CLEAR \
				and _over_flight(lo.x, hi.x):
			return "a kicker's flight"
		# Exit lanes and on-ramps.
		for strip: Array in _strips:
			if hi.x < float(strip[0]) or lo.x > float(strip[1]):
				continue
			for s: float in [lo.x, (lo.x + hi.x) * 0.5, hi.x]:
				var at := clampf(s, float(strip[0]), float(strip[1]))
				var c := float((strip[2] as Callable).call(at))
				var h := float((strip[3] as Callable).call(at))
				if hi.y > c - STRIP_HALF - 0.05 and lo.y < c + STRIP_HALF + 0.05 and lo.z < h + CLEAR and hi.z > h - 0.5:
					return "an exit lane or on-ramp"
		# Upper roads, in their own terms (they swing away from the main road at both ends).
		for other in lines:
			if other.upper == null:
				continue
			var ulo := Vector3(INF, INF, INF)
			var uhi := Vector3(-INF, -INF, -INF)
			for w in world:
				var su := other.road.track_s(w, other.upper.upper_s(ms))
				var p := Vector3(su, other.road.side_at(w, su), w.y - other.road.path.point(su).y)
				ulo = ulo.min(p)
				uhi = uhi.max(p)
			if uhi.x > other.road.from_s and ulo.x < other.road.to_s and uhi.y > -other.half_lanes() - LANE_MARGIN and ulo.y < other.half_lanes() + LANE_MARGIN \
					and ulo.z < CLEAR and uhi.z > -2.0:
				return "an upper road"
		# A hazard's own space.
		for h: Dictionary in _hazards:
			if hi.x > float(h.at) - HAZARD_ALONG and lo.x < float(h.at) + HAZARD_ALONG and hi.y > float(h.x0) - 0.5 and lo.y < float(h.x1) + 0.5 \
					and lo.z < float(h.base) + HAZARD_HEIGHT and hi.z > float(h.base) - 0.5:
				return "a hazard's space"
	return ""

## True when a stretch [a, b] of the main road overlaps where trucks fly off a
## kicker: from the kicker's foot to 20 m past where its gap lands.
func _over_flight(a: float, b: float) -> bool:
	for k: Dictionary in run.def.data.road.get("kickers", []):
		var land := LevelKickers.landing(run.def, run.road.path, k)
		if b > float(k.at) - float(k.length) and a < float(land.at) + 20.0:
			return true
	# Dump trucks (World 2, 2-2): a kick throws a rider about 11 m up and a
	# raised bed carries one 5 m up, from a flow's first tip or kick line to
	# its last (plus the throw).
	for f: Dictionary in run.def.data.flows:
		var lo := INF
		var hi := -INF
		for bh: Dictionary in f.get("behaviours", []):
			match String(bh.get("type", "")):
				"tip":
					lo = minf(lo, maxf(float(bh.at), run.road.from_s))
					hi = maxf(hi, float(bh.get("lower", bh.at)))
				"kick":
					for line: Variant in bh.get("lines", []):
						lo = minf(lo, float(line))
						hi = maxf(hi, float(line))
		if lo < INF and b > lo and a < hi + 80.0:
			return true
	return false

## True when the piece would cross a line of sight from a roof to a hazard.
func _blocks_sight(xf: Transform3D, info: Dictionary, ms: float) -> bool:
	if sight.is_empty():
		return false
	var near := false
	for h: Dictionary in _hazards:
		near = near or (ms > float(h.at) - EYE_FROM - 30.0 and ms < float(h.at) + 30.0)
	if not near:
		return false
	var bounds: AABB = info.bounds
	# Only what stands by the road and reaches up into the view can hide anything.
	var close := false
	for i in 8:
		var p := road_point(xf * bounds.get_endpoint(i), ms)
		close = close or absf(p.y) < _outer(p.x, signf(p.y)) + SIGHT_REACH
	if not close:
		return false
	var inv := xf.affine_inverse()
	var boxes: Array = info.boxes if bool(info.solid) else [bounds]
	var last := {}                  # ray -> the last place along it where this piece was in the way
	for seg: Array in sight:
		# Only a piece between the eye and the hazard can stand in the way.
		if ms < float(seg[3]) - 30.0 or ms > float(seg[2]) + 30.0:
			continue
		var a: Vector3 = inv * (seg[0] as Vector3)
		var b: Vector3 = inv * (seg[1] as Vector3)
		if not bounds.grow(0.05).intersects_segment(a, b):
			continue
		for box: AABB in boxes:
			if box.intersects_segment(a, b):
				# From the furthest place it may not cross the line at all; nearer, not at two places in a row.
				var station := int(seg[5])
				if station == 1 or int(last.get(seg[4], -9)) == station - 1:
					return true
				last[seg[4]] = station
				break
	return false

# ---- what was made, for tests and reports ------------------------------------------------------------

## A text of every placement, the same for the same level, difficulty and seed.
func signature() -> String:
	var lines_out := PackedStringArray()
	for p: Dictionary in placements:
		var xf: Transform3D = p.xform
		lines_out.append("%s %s %s %.3f %.3f %.3f %.4f %.4f %.4f" % [p.model, p.road, "solid" if bool(p.solid) else "looks",
			xf.origin.x, xf.origin.y, xf.origin.z, xf.basis.x.x, xf.basis.x.z, xf.basis.y.y])
	return "\n".join(lines_out)

## How many of each piece were placed, and how many are solid.
func counts() -> Dictionary:
	var out := {}
	for p: Dictionary in placements:
		var c: Dictionary = out.get(p.piece, {"placed": 0, "solid": 0})
		c.placed += 1
		if bool(p.solid):
			c.solid += 1
		out[p.piece] = c
	return out
