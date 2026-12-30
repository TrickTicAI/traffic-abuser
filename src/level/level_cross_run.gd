## A crossing in the game: the cross road, its traffic and its signal
## (LevelCrossing is the plan side: where the road lies and where every cross
## vehicle is at a plan time).
##
## The road. Each cross lane is paved out to APPROACH metres on the side its
## traffic comes from and only `ride_out` metres past the main road's paved
## edge on the side it leaves by: there the road ENDS (the marked line), with
## a lit red band across its last metres, chevrons before it and a tall lit
## red post on each side of the line. So a two-way crossing is, per direction,
## a long approach half and a short leaving stub. A lane without traffic ends
## where the lanes with traffic end (nothing paved runs on past the line). Over the main road the cross road
## lays no surface of its own: wheels of both traffics roll on the main
## road. The two deadly decks meet at the shoulder with no internal wall.
##
## The bodies. Each cross vehicle is an ordinary Vehicle with a driver, on a
## driving line of its own (one per direction: straight across, at the main
## road's height, starting LINE_BACK metres out), in a Traffic of its own. It
## is spawned at the far end of its paved approach while the runner is within
## sight of the crossing, headlights on, and its cruise speed is trimmed every
## tick so that its front stays on LevelCrossing.front_u. While the plan has
## it (LevelCrossing.vehicles_at: from `ride_out` short of the main road to
## the marked line) it is in run.bodies under its plan id. Past the line it
## drives off the end and falls; its Traffic frees it far below. A runner
## standing on one whose front has reached the line is lost: "carried off the
## map" (a hard death, as for anything the course itself decides).
##
## The gantry carries a live diagram of the traffic.
## One shape, the crossing's diagram (_diagram), large on a bar over the main
## road BOARD_PAST metres beyond the junction's FAR edge, and small on a post
## at each corner of the junction. The big board stands beyond the junction,
## not before it, so a runner never passes under it while it matters: main
## traffic holds at the junction's near edge, and from a 4 m roof anywhere
## from SIGHT_FROM metres before that edge to the edge itself the whole board
## is in the forward view without looking up (its middle at most two thirds of
## the narrowest vertical half field above the horizon: board_angles()). A
## crossroads on a dark board, a lit truck mark running along its crossbar
## from the side traffic comes from to the middle over the `warn` seconds
## before a group's first bumper reaches the main road, the middle lit while
## the group is in the junction, a border, a pool of amber on the road before
## the junction and a light flashing while any side's lamps are on
## (LevelCrossing.lamp_on). At that moment the group's first vehicle sounds its
## horn and flashes its full beams until it reaches the main road. Nothing of
## the signal or the end marks can be touched, and no post or board stands
## within CLEAR_OF metres of the main road's or the cross road's paved width
## below CLEAR_BELOW metres (where runners fly).
##
## A rider's deadline: every cross roof has lit edges; standing on one, the
## runner sees a three-segment countdown from DEADLINE seconds before its
## front reaches the marked line, and its edges turn red (_deadline).
##
## In the look's dress (dress(), when the look adds its DressingBuild): the
## cross road's mesh is named RoadMesh, so the look lays its road surface on
## it; under a deck road it gets a deck of the kit's own girders and piers,
## along its edges the main road's edge piece, and the main road's barrier
## ends at the opening in its end piece. The dressing itself asks refuses()
## for every piece (one line in Dressing._add): nothing standing in the cross
## road's clear space, no gantry near the signal, nothing across the line
## from a roof to the diagram.
##
## Elsewhere, one line each: LevelTricks asks near_pass() for a near miss
## with a cross body; LevelRun.watch (the fly-through preview) advances it.
##
## Everything follows the plan clock (run.clock): a restart or an attempt's
## end (LevelRun.place) puts bodies and lamps where the plan says.
class_name LevelCrossRun
extends Node3D

## Paved metres out from the main road's edge on the side traffic comes from.
const APPROACH := 160.0
## The driving lines start this far out (beyond the paved approach).
const LINE_BACK := 200.0
## Bodies exist while the runner is this far before the crossing...
const SIGHT_BEFORE := 420.0
## ...to this far past it.
const SIGHT_AFTER := 120.0
## The main board's bar stands this far past the junction's far paved edge;
## the board (BOARD x BOARD_SCALE) hangs with its lower edge BOARD_LOW over
## the road, under a beam at GANTRY_HEIGHT on posts GANTRY_OUT outside the
## main road's paved width. A runner on a flatbed deck (eye 2.92 m) SIGHT_FROM
## metres before the near edge with a 4 m roof 15 m ahead sees over that roof
## everything above about 9.7 m there: the crossbar is at BOARD_CENTRE.
const BOARD_PAST := 10.0
const BOARD_SCALE := 1.4
const BOARD_LOW := 8.4
const BOARD_CENTRE := 11.48        # BOARD_LOW + BOARD.y * BOARD_SCALE / 2 (its border reaches 0.22 m lower)
const GANTRY_HEIGHT := 15.2
const GANTRY_OUT := 2.4
## The diagram's board and its truck mark (metres, at scale 1).
const BOARD := Vector2(7.2, 4.4)
const MARK := Vector3(1.5, 0.8, 0.06)
const ROAD_MARK := Color(0.42, 0.44, 0.48)
## The small repeats: on a post at each corner of the junction, this far
## outside the main road's paved width and the cross road's.
const POST_HEIGHT := 4.6
const CORNER_SCALE := 0.3
const CORNER_OUT := 3.6
const CORNER_ALONG := 2.6
## Where runners fly: no post or board within CLEAR_OF metres of either
## road's paved width below CLEAR_BELOW metres.
const CLEAR_OF := 2.0
const CLEAR_BELOW := 8.0
## The end of a stub: a lit red post this tall on each side of the line,
## END_POST_OUT metres (its middle) outside the cross road's paved width.
const END_POST_HEIGHT := 7.0
const END_POST_OUT := 4.0
## How hard the cruise speed is trimmed toward the plan (1/s).
const TRIM_GAIN := 2.0
const FLASH_HZ := 2.5
const BEAM_HZ := 5.0
const BAND := 3.0                 # the lit red band: the last metres of an ending lane
const CHEVRONS := 3               # chevrons before the band, one every CHEVRON_EVERY m
const CHEVRON_EVERY := 4.0
const REASON := "carried off the map"
const AMBER := Color(1.0, 0.6, 0.05)
const RED := Color(1.0, 0.12, 0.05)
## An arrow that is off is nearly black on its board, so a lit one reads at a glance.
const AMBER_OFF := Color(0.16, 0.11, 0.05)

var run: LevelRun
## One entry per crossing: {"c", "lines": {dir: Road}, "traffic": {dir: Traffic},
## "diagrams": [{marks: {side: MeshInstance3D}, centre, border: [..], reach}] (_diagram),
## "glows": [OmniLight3D], "spills": [MeshInstance3D], "lit": {side: bool}}.
var xs: Array = []
## Every cross body by plan id (also before and after the plan has it).
var _bodies := {}
## Plan id -> {"x": index into xs, "st": stream, "g", "j", "dir", "len", "u0"}.
var _info := {}
## Plan ids whose body was lost before its line (fell, freed): not spawned again this attempt.
var _gone := {}
var _beams := {}                  # plan id -> the full-beam node of a group's first vehicle
var _near_paid := {}              # plan ids a near miss was marked for this attempt
var _roofs := {}                  # plan id -> the lit strips along its roof's edges
var _prev_t := -INF
var _paint_mat: StandardMaterial3D

static func wanted(def: LevelDef) -> bool:
	return not LevelCrossing.list(def).is_empty()

static func make(p_run: LevelRun) -> LevelCrossRun:
	# A level with a slide but no crossing has one too: its dress opens the barrier where the slide leaves.
	if not wanted(p_run.def) and not LevelSlide.has_slides(p_run.plan) and not LevelSideways.has_off_map(p_run.plan):       # (an off_map opens it too: behaviours/sideways.gd)
		return null
	var x := LevelCrossRun.new()
	x.name = "Crossings"
	x.run = p_run
	p_run.add_child(x)
	x._build()
	return x

# ---- building ----------------------------------------------------------------------------

func _build() -> void:
	_paint_mat = StandardMaterial3D.new()
	_paint_mat.vertex_color_use_as_albedo = true
	_paint_mat.roughness = 0.7
	_paint_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for c: Dictionary in LevelCrossing.list(run.def):
		var x := {"c": c, "lines": {}, "traffic": {}, "diagrams": [], "glows": [], "spills": [],
			"lit": {"left": false, "right": false}}
		var holder := Node3D.new()
		holder.name = "Crossing_" + String(c.id)
		add_child(holder)
		x.node = holder
		for dir: float in [1.0, -1.0]:
			x.lines[dir] = _line(holder, c, dir)
		_surface(holder, c)
		_end_marks(holder, c)
		_gantry(holder, x)
		_corner_posts(holder, x)
		xs.append(x)
	# The look dresses the level after it is built (and again after a change of quality): the
	# cross road takes the same dress then (dress()).
	run.child_entered_tree.connect(_on_course_child)

## Where the main road is at the crossing: the frame on its line at `at`
## (x right, -z along the main road).
func _frame(c: Dictionary) -> Transform3D:
	return run.road.frame(float(c.at))

func _main_half() -> float:
	return LevelCrossing.main_half(run.def)

static func _ride_out(c: Dictionary) -> float:
	return float(c.get("ride_out", LevelCrossing.DEFAULT_RIDE_OUT))

## The driving line of one direction: straight across at the main road's height.
func _line(holder: Node3D, c: Dictionary, dir: float) -> Road:
	var main := run.road.path
	var at := float(c.at)
	var u0 := _u0()
	var start := main.point(at) + main.right(at) * (dir * u0)
	var heading := rad_to_deg(main.heading(at)) - dir * 90.0
	var total := LINE_BACK * 2.0 + _main_half() * 2.0 + 200.0
	var path := RoadPath.new(start, heading, [{"straight": total}], "cross_%s_%s" % [c.id, "right" if dir > 0.0 else "left"])
	var r := Road.new()
	r.name = "Line_%s" % ("to_right" if dir > 0.0 else "to_left")
	holder.add_child(r)
	# No surface of its own (setup() would lay one): the line and the lanes only.
	r.path = path
	r.lanes = int(c.lanes)
	r.gaps = []
	r.from_s = 0.0
	r.to_s = total
	return r

## u (front bumper from the main road's centre line, the way the stream drives) at s = 0 of a driving line.
func _u0() -> float:
	return -(_main_half() + LINE_BACK)

## The side a cross lane's traffic comes from: -1 left, +1 right, 0 for a lane without traffic.
static func _lane_from(c: Dictionary, lane: int) -> float:
	for st: Dictionary in c.get("flows", []):
		if int(st.lane) == lane:
			return -LevelCrossing.dir_of(st)
	return 0.0

## How far out the lane is paved on side `sigma` (-1 left, +1 right), from the main road's edge.
## A lane without traffic ends where a lane with traffic ends on that side.
static func _reach(c: Dictionary, lane: int, sigma: float) -> float:
	var from := _lane_from(c, lane)
	if from == 0.0:
		for st: Dictionary in c.get("flows", []):
			if -LevelCrossing.dir_of(st) != sigma:
				return _ride_out(c)
		return APPROACH
	if from == sigma:
		return APPROACH
	return _ride_out(c)

## Main-road metres (relative to `at`) of a cross lane's two paved edges, shoulders included on the outer lanes.
static func _lane_span(c: Dictionary, lane: int) -> Vector2:
	var mid := LevelCrossing.lane_s(c, lane) - float(c.at)
	var w := LevelCatalog.LANE_WIDTH * 0.5
	var lo := mid - w - (Road.SHOULDER if lane == 1 else 0.0)
	var hi := mid + w + (Road.SHOULDER if lane == int(c.lanes) else 0.0)
	return Vector2(lo, hi)

## The paved cross road outside the main road: one strip per lane and side,
## slabs every Road.STEP metres, lane lines, on the deadly layer.
func _surface(holder: Node3D, c: Dictionary) -> void:
	var f := _frame(c)
	var half := _main_half()
	var deck := Road.Deck.new()
	var n := f.basis.y
	for lane in range(1, int(c.lanes) + 1):
		var span := _lane_span(c, lane)
		for sigma: float in [-1.0, 1.0]:
			var reach := _reach(c, lane, sigma)
			var before := _reach(c, lane - 1, sigma) if lane > 1 else 0.0
			var after := _reach(c, lane + 1, sigma) if lane < int(c.lanes) else 0.0
			var d := 0.0
			while d < reach - 0.001:
				var d2 := minf(d + Road.STEP, reach)
				# A neighbouring lane may end halfway through this slab.
				if before > d:
					d2 = minf(d2, before)
				if after > d:
					d2 = minf(d2, after)
				var q := _rect(f, sigma * (half + d), sigma * (half + d2), span, 0.0)
				deck.slab(q, n, Road.Deck.ASPHALT * (1.0 if floori(d / Road.STEP) % 2 == 0 else 1.18))
				if d >= before:
					deck.wall(q[3], q[0])
				if d >= after:
					deck.wall(q[1], q[2])
				if d2 == reach:
					if sigma > 0.0:
						deck.wall(q[2], q[3])
					else:
						deck.wall(q[0], q[1])
				d = d2
	# Lane lines: solid along the paved edges, dashed between two lanes as far as both are paved.
	var lanes := int(c.lanes)
	for sigma: float in [-1.0, 1.0]:
		for b in lanes + 1:
			var m := (float(b) - float(lanes) * 0.5) * LevelCatalog.LANE_WIDTH
			var line := Vector2(m - 0.08, m + 0.08)
			var r_lo := _reach(c, b, sigma) if b >= 1 else 0.0
			var r_hi := _reach(c, b + 1, sigma) if b < lanes else 0.0
			var both := minf(r_lo, r_hi)
			var d := 0.0
			var k := 0
			while d < both - 0.01:
				var d2 := minf(d + Road.STEP, both)
				if k % 3 == 0:
					deck.paint(_rect(f, sigma * (half + d), sigma * (half + d2), line, 0.012), n)
				d = d2
				k += 1
			if maxf(r_lo, r_hi) > both + 0.01:
				deck.paint(_rect(f, sigma * (half + both), sigma * (half + maxf(r_lo, r_hi)), line, 0.012), n)
	deck.build(holder, "CrossRoad")

## The four corners of a patch of ground at the crossing: x from x0 to x1
## (right of the main line), main-road metres from span.x to span.y, `up`
## above the road; ordered so the face looks up (as Road builds its slabs).
func _rect(f: Transform3D, x0: float, x1: float, span: Vector2, up: float) -> Array:
	var a := minf(x0, x1)
	var b := maxf(x0, x1)
	# Local -z is along the main road: main-road metres m sit at z = -m.
	return [f * Vector3(a, up, -span.x), f * Vector3(a, up, -span.y), f * Vector3(b, up, -span.y), f * Vector3(b, up, -span.x)]

## The marked line on every lane that ends: a lit red band over the last
## BAND metres, red and white chevrons pointing off the end before it, and a
## tall lit red post on each side of the line, END_POST_OUT outside the paved
## width (so a rider carried side-on sees it come: test_carry).
func _end_marks(holder: Node3D, c: Dictionary) -> void:
	var f := _frame(c)
	var half := _main_half()
	var end := half + _ride_out(c)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var red_verts := PackedVector3Array()
	var red_normals := PackedVector3Array()
	var red_colors := PackedColorArray()
	var n := f.basis.y
	var white := Color(0.92, 0.92, 0.9)
	var red := Color(0.85, 0.08, 0.05)
	for sigma: float in [-1.0, 1.0]:
		var lo := INF
		var hi := -INF
		for lane in range(1, int(c.lanes) + 1):
			if _reach(c, lane, sigma) >= APPROACH:
				continue
			var span := _lane_span(c, lane)
			lo = minf(lo, span.x)
			hi = maxf(hi, span.y)
			_quad(red_verts, red_normals, red_colors, _rect(f, sigma * (end - BAND), sigma * end, span, 0.02), n, RED)
			# Chevrons: a V per lane pointing the way off the end, alternately red and white.
			var mid := (LevelCrossing.lane_s(c, lane) - float(c.at))
			for i in CHEVRONS:
				var tip := end - BAND - 1.0 - float(i) * CHEVRON_EVERY
				for arm: float in [-1.0, 1.0]:
					var a := f * Vector3(sigma * (tip - 1.6), 0.016, -(mid + arm * 1.4))
					var b := f * Vector3(sigma * tip, 0.016, -mid)
					_quad(verts, normals, colors, _bar(a, b, 0.22, n), n, red if i % 2 == 0 else white)
		if lo == INF:
			continue
		# A tall lit red post on each side of the line, outside the cross road's whole paved width
		# (END_POST_OUT to its middle): where only one lane of a two-way road ends, not on the other lane.
		var ch := LevelCrossing.cross_half(c)
		for edge: float in [minf(lo, -ch) - END_POST_OUT, maxf(hi, ch) + END_POST_OUT]:
			var foot := f * Vector3(sigma * end, 0.0, -edge)
			var k := 0 if edge < lo else 1
			var post := Hazard.box(holder, Vector3(0.35, END_POST_HEIGHT + 6.0, 0.35), foot + n * ((END_POST_HEIGHT - 6.0) * 0.5), Hazard.lamp_material(RED, true))
			post.name = "EndPost_%s_%d" % ["right" if sigma > 0.0 else "left", k]
			var lamp := FleetLights.lens(foot + n * (END_POST_HEIGHT + 0.35), Vector3.ONE * 0.7, Hazard.lamp_material(RED, true))
			holder.add_child(lamp)
			lamp.name = "EndLamp_%s_%d" % ["right" if sigma > 0.0 else "left", k]
			var light := OmniLight3D.new()
			light.name = "EndPostGlow_%s_%d" % ["right" if sigma > 0.0 else "left", k]
			light.light_color = RED
			light.omni_range = 10.0
			light.light_energy = 2.0
			light.position = foot + n * (END_POST_HEIGHT - 1.0)
			holder.add_child(light)
		var glow := OmniLight3D.new()
		glow.name = "EndGlow_%s" % ("right" if sigma > 0.0 else "left")
		glow.light_color = RED
		glow.omni_range = 14.0
		glow.light_energy = 2.5
		glow.position = f * Vector3(sigma * (end - BAND * 0.5), 2.5, -(lo + hi) * 0.5)
		holder.add_child(glow)
	var marks := MeshInstance3D.new()
	marks.name = "EndChevrons"
	marks.mesh = _mesh(verts, normals, colors, _paint_mat)
	holder.add_child(marks)
	var band := MeshInstance3D.new()
	band.name = "EndBand"
	var lit := StandardMaterial3D.new()
	lit.albedo_color = RED
	lit.emission_enabled = true
	lit.emission = RED
	lit.emission_energy_multiplier = 4.0
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.cull_mode = BaseMaterial3D.CULL_DISABLED
	band.mesh = _mesh(red_verts, red_normals, red_colors, lit)
	holder.add_child(band)

## A flat bar from a to b, `w` wide, lying on the ground.
static func _bar(a: Vector3, b: Vector3, w: float, n: Vector3) -> Array:
	var side := (b - a).cross(n).normalized() * (w * 0.5)
	return [a - side, b - side, b + side, a + side]

## The signal bar over the main road, BOARD_PAST metres beyond the
## junction's far paved edge: two posts outside the main road's paved width,
## a beam and, hanging from it over the middle of the road, the crossing's
## diagram at BOARD_SCALE (_diagram), with its glow. And the pool of amber on
## the road before the junction, where main traffic holds. Looks only.
func _gantry(holder: Node3D, x: Dictionary) -> void:
	var c: Dictionary = x.c
	var half := _main_half()
	var rig := Node3D.new()
	rig.name = "SignalBar"
	rig.transform = run.road.frame(board_s(c))
	holder.add_child(rig)
	var frame := Hazard.model("w1_cross_gantry")
	frame.scale.x = maxf(half + GANTRY_OUT, 9.0) / 9.0
	rig.add_child(frame)
	var board := Node3D.new()
	board.name = "Diagram"
	board.position = Vector3(0.0, BOARD_CENTRE, 0.3)
	rig.add_child(board)
	_diagram(board, x, BOARD_SCALE, true)
	var glow := OmniLight3D.new()
	glow.light_color = AMBER
	glow.omni_range = 26.0
	glow.light_energy = 0.0
	glow.position = Vector3(0.0, -2.5, 1.5)
	board.add_child(glow)
	(x.glows as Array).append(glow)
	# A pool of amber on the road before the junction, flashing with the border (drawn, not a light).
	var pool := MeshInstance3D.new()
	pool.name = "Spill"
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0 * half - 0.8, 22.0)
	pool.mesh = plane
	pool.transform = run.road.frame(held_s(c) - 12.0) * Transform3D(Basis(), Vector3(0.0, 0.04, 0.0))
	pool.material_override = _spill_material()
	pool.visible = false
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(pool)
	(x.spills as Array).append(pool)

## Main-road metres of the main board's bar: BOARD_PAST beyond the junction's far paved edge.
static func board_s(c: Dictionary) -> float:
	return float(c.at) + LevelCrossing.cross_half(c) + BOARD_PAST

## Main-road metres of the junction's near paved edge, where main traffic holds.
static func held_s(c: Dictionary) -> float:
	return float(c.at) - LevelCrossing.cross_half(c)

## How a runner's eye `eye` (on the road's frame at main-road metres `s`,
## `side` metres right of its line, `up` over the road) sees the main board
## of crossing `c`, looking along the road: {"centre", "top", "bottom", "across"}
## in degrees (above the horizon; "across" from straight ahead).
static func board_angles(road: Road, c: Dictionary, s: float, side: float, up: float) -> Dictionary:
	var e := road.frame(s, side)
	var eye := e.origin + e.basis.y * up
	var bf := road.frame(board_s(c))
	var fwd := -e.basis.z
	var out := {}
	for k: String in ["centre", "top", "bottom"]:
		var y := BOARD_CENTRE + (BOARD.y * BOARD_SCALE * 0.5 if k == "top" else (-BOARD.y * BOARD_SCALE * 0.5 if k == "bottom" else 0.0))
		var d := bf * Vector3(0.0, y, 0.3) - eye
		var ahead := d.dot(fwd)
		out[k] = rad_to_deg(atan2(d.dot(e.basis.y), Vector2(ahead, d.dot(e.basis.x)).length()))
		if k == "centre":
			out.across = rad_to_deg(atan2(absf(d.dot(e.basis.x)) + BOARD.x * BOARD_SCALE * 0.5, ahead))
	return out

static var _spill: StandardMaterial3D = null

## The amber pool on the road under a lit board: additive and unlit.
static func _spill_material() -> StandardMaterial3D:
	if _spill == null:
		_spill = StandardMaterial3D.new()
		_spill.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spill.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spill.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_spill.albedo_color = Color(AMBER.r, AMBER.g, AMBER.b, 0.22)
		_spill.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _spill

## A post at each corner of the junction with a small copy of the diagram,
## outside both roads' paved widths by more than CLEAR_OF (with its board).
func _corner_posts(holder: Node3D, x: Dictionary) -> void:
	var c: Dictionary = x.c
	var f := _frame(c)
	var half := _main_half()
	var ch := LevelCrossing.cross_half(c)
	for along: float in [-1.0, 1.0]:
		for sigma: float in [-1.0, 1.0]:
			var post := Node3D.new()
			post.name = "CornerPost_%s_%s" % ["far" if along > 0.0 else "near", "right" if sigma > 0.0 else "left"]
			post.transform = f * Transform3D(Basis(), Vector3(sigma * (half + CORNER_OUT), 0.0, -along * (ch + CORNER_ALONG)))
			holder.add_child(post)
			var support := Hazard.model("w1_beacon_post")
			support.scale.y = POST_HEIGHT / 3.43
			post.add_child(support)
			var board := Node3D.new()
			board.position = Vector3(0.0, POST_HEIGHT + 0.7, 0.15)
			post.add_child(board)
			_diagram(board, x, CORNER_SCALE, false)

## The crossing's one sign: a crossroads on a dark board, seen by a runner
## coming along the main road. The main road runs up the board, the cross
## road across it. While a side's lamps are on (LevelCrossing.lamp_on), a lit
## truck mark runs along the crossbar from that side's end to the middle over
## the `warn` seconds before its group's first bumper reaches the main road;
## while a vehicle of that side is in the junction the middle square is lit
## instead. A flashing border draws the eye. Board size: BOARD (x `scale`).
## Its parts go to x.diagrams for _signal(). Looks only.
func _diagram(board: Node3D, x: Dictionary, scale: float, border: bool) -> void:
	var w := BOARD.x * scale
	var h := BOARD.y * scale
	var road := 1.0 * scale
	var dim := Hazard.flat_material(ROAD_MARK, 0.6)
	Hazard.box(board, Vector3(w, h, 0.12), Vector3.ZERO, Hazard.flat_material(Hazard.BLACK))
	Hazard.box(board, Vector3(road, h - 0.4 * scale, 0.05), Vector3(0.0, 0.0, 0.08), dim)
	Hazard.box(board, Vector3(w - 0.4 * scale, road, 0.05), Vector3(0.0, 0.0, 0.08), dim)
	var d := {"reach": (w - 0.4 * scale - MARK.x * scale) * 0.5, "marks": {}, "border": []}
	d.centre = Hazard.box(board, Vector3(road * 1.25, road * 1.25, 0.05), Vector3(0.0, 0.0, 0.11), Hazard.flat_material(AMBER_OFF))
	for side: String in ["left", "right"]:
		var mark := Hazard.box(board, MARK * Vector3(scale, scale, 1.0), Vector3.ZERO, Hazard.lamp_material(AMBER, true))
		mark.visible = false
		d.marks[side] = mark
	if border:
		for up: float in [-1.0, 1.0]:
			d.border.append(Hazard.box(board, Vector3(w + 0.4, 0.22, 0.1), Vector3(0.0, up * (h * 0.5 + 0.11), 0.1), Hazard.flat_material(AMBER_OFF)))
			d.border.append(Hazard.box(board, Vector3(0.22, h + 0.4, 0.1), Vector3(up * (w * 0.5 + 0.11), 0.0, 0.1), Hazard.flat_material(AMBER_OFF)))
	(x.diagrams as Array).append(d)

static func _quad(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, q: Array, n: Vector3, col: Color) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		verts.append(q[i])
		normals.append(n)
		colors.append(col)

static func _mesh(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, mat: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	return mesh

# ---- what the look's dressing keeps clear (Dressing._add asks refuses()) -----------------------------

## Along the main road, each side of a cross road's paved width (its shoulders
## included). A 2.6 m carrier in the middle of a 3.6 m lane has 0.5 m to its
## lane's edge, the outer lanes 1.2 m of shoulder more; this adds a metre.
const CLEAR_MARGIN := 1.0
## An edge piece (the main road's barrier) stops this much further from the
## cross road: room for the barrier's own end piece (END_PIECES).
const END_ROOM := 4.0
## Nothing of the dressing stands over the cross road below this height.
const CLEAR_UP := 6.0
## Past the marked line nothing stands where a vehicle drives off the end and
## falls: this far on, down to FALL_DEPTH below the road.
const FALL_CLEAR := 25.0
const FALL_DEPTH := 14.0
## No gantry of the dressing from this far before the junction's near edge
## to a little past the signal bar (its boards are not the crossing's).
const SIGNAL_CLEAR := 105.0
## The signal must be read from a roof this far before the junction's near
## edge (where main traffic holds)...
const SIGHT_FROM := 75.0
## ...and nearer, from these eye heights over every main lane (a van roof, a flatbed deck): no piece of
## the dressing crosses a line from such an eye to the diagram's middle or its crossbar's ends.
const SIGHT_AT: Array[float] = [75.0, 55.0, 35.0, 15.0]
const SIGHT_EYES: Array[float] = [4.82, 2.92]
## A big frame by the road (a yard crane, a crusher) keeps out of this stretch
## before a crossing and after it: it could be taken for the signal.
const BUSY_BEFORE := 150.0
const BUSY_AFTER := 40.0

## What a crossing keeps clear, in its own frame (x metres right of the main
## line, m main-road metres from `at`): per lane and side the paved strip from
## inside the main road's shoulder out to its reach (the approach, or the stub
## to the marked line) plus CLEAR_MARGIN, and past a stub's line the fall.
## Each: {x0, x1, m0, m1, floor}: a piece in that rectangle that reaches above
## `floor` and starts below CLEAR_UP is in the way.
static func clear_rects(def: LevelDef, c: Dictionary) -> Array:
	var half := LevelCrossing.main_half(def)
	var out: Array = []
	for lane in range(1, int(c.lanes) + 1):
		var span := _lane_span(c, lane)
		for sigma: float in [-1.0, 1.0]:
			var reach := _reach(c, lane, sigma)
			var a := sigma * (half - Road.SHOULDER)
			var b := sigma * (half + reach + CLEAR_MARGIN)
			out.append({"x0": minf(a, b), "x1": maxf(a, b), "m0": span.x - CLEAR_MARGIN, "m1": span.y + CLEAR_MARGIN, "floor": 0.02})
			if reach < APPROACH:
				var e := sigma * (half + reach)
				var g := sigma * (half + reach + FALL_CLEAR)
				out.append({"x0": minf(e, g), "x1": maxf(e, g), "m0": span.x - CLEAR_MARGIN, "m1": span.y + CLEAR_MARGIN, "floor": -FALL_DEPTH})
	return out

## Whether the look's dressing leaves a piece out for a crossing (one line in
## Dressing._add asks, for every piece it is about to place): a standing piece
## in a cross road's clear space, a gantry of its own near the crossing's
## signal, or a big frame that could be taken for that signal. A piece left
## out goes to the dressing's `skipped` with the reason.
static func refuses(d: Dressing, piece: String, info: Dictionary, xf: Transform3D, ms: float, rule: String) -> bool:
	for c: Dictionary in LevelCrossing.list(d.run.def):
		var why := _in_the_way(d.run, c, info, xf, ms, rule)
		if why != "":
			d.skipped.append({"piece": piece, "s": ms, "why": why})
			return true
	for o: Dictionary in slide_openings(d.run):
		if _in_slide(d, o, info, xf, ms, rule):
			d.skipped.append({"piece": piece, "s": ms, "why": "the slide of flow '%s' leaves the road here" % o.flow})
			return true
	return false

## A slide wide (LevelSlide) leaves the road over its outside edge: from
## SLIDE_BEFORE metres before its `at` to Vehicle.SLIDE_TRAVEL_MIDDLE plus its
## flow's longest vehicle past it, nothing of the dressing stands on that side
## from inside the shoulder out to SLIDE_OUT, between FALL_DEPTH below the road
## and CLEAR_UP above it (an edge piece also keeps END_ROOM further off). The
## open edge is also the player's cue that something leaves there.
const SLIDE_BEFORE := 5.0
const SLIDE_OUT := 30.0

## Every authored slide's opening: {flow, sigma (+1 right), s0, s1}, main-road metres.
static func slide_openings(run: LevelRun) -> Array:
	var out: Array = LevelSideways.openings(run)       # where an off_map leaves (behaviours/sideways.gd)
	if run.plan == null or not LevelSlide.has_slides(run.plan):
		return out
	for f: Dictionary in run.plan.flows:
		var longest := 0.0
		for k: Variant in f.get("kinds", []):
			longest = maxf(longest, float(LevelCatalog.vehicle(String(k)).get("length", 12.0)))
		for b: Dictionary in f.get("behaviours", []):
			if String(b.type) != LevelSlide.TYPE:
				continue
			var at := float(b.at)
			out.append({"flow": String(f.id), "sigma": LevelSlide.resolve_dir(run.def.road_path(), b),
				"s0": at - SLIDE_BEFORE, "s1": at + Vehicle.SLIDE_TRAVEL_MIDDLE + longest})
	return out

static func _in_slide(d: Dressing, o: Dictionary, info: Dictionary, xf: Transform3D, ms: float, rule: String) -> bool:
	if bool(info.get("flat", false)) or ms < float(o.s0) - 60.0 or ms > float(o.s1) + 60.0:
		return false
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	var bounds: AABB = info.bounds
	for i in 8:
		var p := d.road_point(xf * bounds.get_endpoint(i), ms)
		lo = lo.min(p)
		hi = hi.max(p)
	var grow := END_ROOM if rule == "edge" else 0.0
	var half := LevelCrossing.main_half(d.run.def)
	var sigma := float(o.sigma)
	var near := half - Road.SHOULDER
	var side_in := (hi.y > near and lo.y < half + SLIDE_OUT) if sigma > 0.0 else (lo.y < -near and hi.y > -(half + SLIDE_OUT))
	return side_in and hi.x > float(o.s0) - grow and lo.x < float(o.s1) + grow and lo.z < CLEAR_UP and hi.z > -FALL_DEPTH

static func _in_the_way(run: LevelRun, c: Dictionary, info: Dictionary, xf: Transform3D, ms: float, rule: String) -> String:
	var at := float(c.at)
	var ch := LevelCrossing.cross_half(c)
	if rule == "over" and ms > held_s(c) - SIGNAL_CLEAR and ms < board_s(c) + 15.0:
		return "a crossing's signal is near"
	if bool(info.get("busy", false)) and ms > at - ch - BUSY_BEFORE and ms < at + ch + BUSY_AFTER:
		return "it could be taken for a crossing's signal"
	if bool(info.get("flat", false)):
		return ""
	if ms > held_s(c) - SIGHT_FROM - 15.0 and ms < board_s(c) + 5.0 and _hides_signal(run, c, xf, info.bounds as AABB):
		return "it would hide the crossing's signal from a roof"
	var box := local_box(run, c, xf, info.bounds as AABB)
	var lo: Vector3 = box[0]
	var hi: Vector3 = box[1]
	var grow := END_ROOM if rule == "edge" else 0.0
	for r: Dictionary in clear_rects(run.def, c):
		if hi.x > float(r.x0) and lo.x < float(r.x1) and hi.z > float(r.m0) - grow and lo.z < float(r.m1) + grow \
				and lo.y < CLEAR_UP and hi.y > float(r.floor):
			return "the cross road of crossing '%s'" % c.id
	return ""

## Whether a box (in the frame `xf`) crosses a line from a roof before
## crossing `c` to its main board (SIGHT_AT before the near edge, SIGHT_EYES).
static func _hides_signal(run: LevelRun, c: Dictionary, xf: Transform3D, bounds: AABB) -> bool:
	var inv := xf.affine_inverse()
	var board := run.road.frame(board_s(c))
	var targets: Array[Vector3] = []
	for tx: float in [-BOARD.x * BOARD_SCALE * 0.4, 0.0, BOARD.x * BOARD_SCALE * 0.4]:
		targets.append(board * Vector3(tx, BOARD_CENTRE, 0.3))
	for lane in range(1, run.def.lanes() + 1):
		for back: float in SIGHT_AT:
			var e := run.road.frame(held_s(c) - back, run.def.lane_offset(float(lane)))
			for eye: float in SIGHT_EYES:
				var a := inv * (e.origin + e.basis.y * eye)
				for t: Vector3 in targets:
					if bounds.intersects_segment(a, inv * t):
						return true
	return false

## A box (in the frame `xf`) in a crossing's frame, as [lo, hi]: x metres right
## of the main line, y above the road, z main-road metres past `at`.
static func local_box(run: LevelRun, c: Dictionary, xf: Transform3D, bounds: AABB) -> Array:
	var inv := run.road.frame(float(c.at)).affine_inverse() * xf
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in 8:
		var p := inv * bounds.get_endpoint(i)
		p.z = -p.z
		lo = lo.min(p)
		hi = hi.max(p)
	return [lo, hi]

# ---- the cross road in the look's dress ---------------------------------------------------------------

## The end piece of a main-road edge piece (art/scenery.md: a 4 m terminal,
## its nose at +z), and where its origin sits across the edge piece's frame.
const END_PIECES := {
	"deck_edge": ["w1_barrier_end", -0.3], "barrier": ["w1_barrier_end", -0.3],
	"w2_deck_edge": ["w2_guard_rail_end", 0.0], "w2_guard_rail": ["w2_guard_rail_end", 0.0],
}
const END_LENGTH := 4.0

var _dressed: Node3D = null
var _supports: StaticBody3D
var _rails: StaticBody3D
var _cross_tiles := {}

func _on_course_child(n: Node) -> void:
	if n is DressingBuild:
		dress((n as DressingBuild).dressing)
		if not n.tree_exiting.is_connected(_undress):
			n.tree_exiting.connect(_undress)

func _undress() -> void:
	if _dressed != null and is_instance_valid(_dressed):
		_dressed.queue_free()
	_dressed = null

## The cross road in the dress the look gives the main road there.
## PROVISIONAL: built from the kit pieces the dressing itself lays under and
## beside the main road (DressKit.road_layers of the theme at the crossing);
## the crossing's own models come from the art team. Where the main road is a
## deck (an "under" layer: World 1's girders and piers, World 2's old
## viaduct), every paved strip of the cross road gets the same girders,
## stretched across to its width, and the same piers or bents; on the ground
## (World 2's grade road) it lies on the sand as the main road does. Along its
## outer edges goes the main road's edge piece, and where the main road's
## barrier was cut for the cross road (refuses()) its own end piece stands.
## Use the port kit's authored hulls under the deck and along the barriers.
func dress(d: Dressing) -> void:
	_undress()
	_dressed = Node3D.new()
	_dressed.name = "CrossDress"
	add_child(_dressed)
	_supports = StaticBody3D.new()
	_supports.name = "CrossSupports"
	_supports.collision_layer = Layers.DEADLY
	_supports.collision_mask = 0
	_dressed.add_child(_supports)
	# Cross traffic has a reserved clear envelope right to its lane
	# edges. Catch the player on the rail without deflecting that traffic.
	_rails = StaticBody3D.new()
	_rails.name = "CrossRails"
	_rails.collision_layer = Layers.RUNNER_ONLY | Layers.SCENERY
	_rails.collision_mask = 0
	_dressed.add_child(_rails)
	for x: Dictionary in xs:
		var c: Dictionary = x.c
		var unders: Array = []
		var edge := ""
		for l: Dictionary in DressKit.road_layers(d.theme_at(float(c.at))):
			if String(l.rule) == "under":
				unders.append(l)
			elif String(l.rule) == "edge" and edge == "" and not bool(DressKit.piece(String(l.piece)).tall):
				edge = String(l.piece)
		var blocks := _blocks(c)
		for b: Dictionary in blocks:
			for l: Dictionary in unders:
				_deck(c, b, String(l.piece), float(l.every))
		if edge != "":
			_side_edges(c, blocks, edge)
		# One batch per repeated model per crossing. Keep the barrier
		# ends separate, as they have individual orientations and art.
		for mesh: Mesh in _cross_tiles:
			var tiles: Array = _cross_tiles[mesh]
			var group := MultiMesh.new()
			group.transform_format = MultiMesh.TRANSFORM_3D
			group.mesh = mesh
			group.instance_count = tiles.size()
			for i in tiles.size():
				group.set_instance_transform(i, tiles[i])
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = group
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_dressed.add_child(instance)
		_cross_tiles.clear()
	for o: Dictionary in openings(run):
		_edge_ends(d, o)

## Where the main road's edge is left open, in its own measure: each
## crossing's mouth on both sides (its paved width and CLEAR_MARGIN) and each
## slide's outside edge (slide_openings). {name, sigma, s0, s1}.
static func openings(p_run: LevelRun) -> Array:
	var out: Array = []
	for c: Dictionary in LevelCrossing.list(p_run.def):
		var lo := INF
		var hi := -INF
		for lane in range(1, int(c.lanes) + 1):
			var span := _lane_span(c, lane)
			lo = minf(lo, span.x - CLEAR_MARGIN)
			hi = maxf(hi, span.y + CLEAR_MARGIN)
		for sigma: float in [-1.0, 1.0]:
			out.append({"name": "%s_%s" % [c.id, "right" if sigma > 0.0 else "left"], "sigma": sigma, "s0": float(c.at) + lo, "s1": float(c.at) + hi})
	for o: Dictionary in slide_openings(p_run):
		out.append({"name": "%s_slide" % o.flow, "sigma": o.sigma, "s0": o.s0, "s1": o.s1})
	return out

## The cross road's paved area on each side as blocks of neighbouring lanes
## paved equally far: {sigma, m0, m1 (main-road metres from `at`), reach, lanes},
## in order of m on each side.
func _blocks(c: Dictionary) -> Array:
	var out: Array = []
	for sigma: float in [-1.0, 1.0]:
		var cur := {}
		for lane in range(1, int(c.lanes) + 1):
			var span := _lane_span(c, lane)
			var reach := _reach(c, lane, sigma)
			if not cur.is_empty() and float(cur.reach) == reach:
				cur.m1 = span.y
				cur.lanes = int(cur.lanes) + 1
				continue
			cur = {"sigma": sigma, "m0": span.x, "m1": span.y, "reach": reach, "lanes": 1}
			out.append(cur)
	return out

## A piece's frame on the cross road: `d` metres out from the main road's
## paved edge on side `sigma`, at main-road metres `m` past `at`; its -z points
## out along the cross road, its x along the main road; stretched by `scale`.
func _cross_frame(c: Dictionary, sigma: float, d: float, m: float, scale := Vector3.ONE) -> Transform3D:
	var z := Vector3(-sigma, 0.0, 0.0)
	var x := Vector3(0.0, 0.0, sigma)
	var basis := Basis(x * scale.x, Vector3.UP * scale.y, z * scale.z)
	return _frame(c) * Transform3D(basis, Vector3(sigma * (_main_half() + d), 0.0, -m))

## One under-deck layer below a block: a tile piece (as long as its spacing,
## the girders) end to end out to the block's reach, the last ones shortened
## to fit; a post piece (piers, bents) every `every` metres from half that out.
func _deck(c: Dictionary, b: Dictionary, piece: String, every: float) -> void:
	var info := DressKit.piece(piece, int(b.lanes))
	if (info.parts as Array).is_empty():
		return
	var mesh := DressKit.merged(info)
	var bounds: AABB = info.bounds
	var width := float(b.m1) - float(b.m0)
	# Keep the flange just inside the shell to avoid coplanar sides.
	var sx := (width - 0.08) / maxf(bounds.size.x, 0.1)
	var reach := float(b.reach)
	var mid := (float(b.m0) + float(b.m1)) * 0.5
	if bounds.size.z >= every * 0.9:
		var n := maxi(1, ceili(reach / every - 0.01))
		var tile := reach / float(n)
		for i in n:
			_put(mesh, _cross_frame(c, float(b.sigma), tile * (float(i) + 0.5), mid, Vector3(sx, 1.0, tile / every)), piece, info.model)
	else:
		var d := every * 0.5
		while d < reach - 3.0:
			_put(mesh, _cross_frame(c, float(b.sigma), d, mid, Vector3(sx, 1.0, 1.0)), piece, info.model)
			d += every

## The main road's edge piece along the cross road's outer edges: on each
## approach block's two long sides, as far as no neighbouring block is paved
## beside it (a stub to the marked line has none).
func _side_edges(c: Dictionary, blocks: Array, piece: String) -> void:
	var info := DressKit.piece(piece)
	if (info.parts as Array).is_empty():
		return
	var mesh := DressKit.merged(info)
	var tile_len := maxf((info.bounds as AABB).size.z, 1.0)
	for b: Dictionary in blocks:
		for upper: bool in [false, true]:
			var m := float(b.m1) if upper else float(b.m0)
			var from := 0.0
			for o: Dictionary in blocks:
				if o != b and float(o.sigma) == float(b.sigma) and absf((float(o.m0) if upper else float(o.m1)) - m) < 0.01:
					from = maxf(from, float(o.reach))
			var reach := float(b.reach)
			# A stub that ends at the marked line has none: from the main road they would hide its end marks.
			if reach < APPROACH or reach <= from + 0.5:
				continue
			var n := maxi(1, ceili((reach - from) / tile_len - 0.01))
			var tile := (reach - from) / float(n)
			# A side piece has the road on its -x: here -x looks back across the block.
			var out := 1.0 if upper else -1.0
			for i in n:
				var dd := from + tile * (float(i) + 0.5)
				var f := _frame(c)
				var x := Vector3(0.0, 0.0, -out)
				var z := x.cross(Vector3.UP) * (tile / tile_len)
				var origin := Vector3(float(b.sigma) * (_main_half() + dd), 0.0, -m)
				_put(mesh, f * Transform3D(Basis(x, Vector3.UP, z), origin), piece, info.model)

## The end piece at each cut end of the main road's edge pieces at an
## opening, nose toward the opening (only where the kit has one: END_PIECES;
## and only where the edge really is cut there).
func _edge_ends(d: Dressing, o: Dictionary) -> void:
	var sigma := float(o.sigma)
	var s0 := float(o.s0)
	var s1 := float(o.s1)
	var half := _main_half()
	var ends := [{}, {}]            # the last piece before the opening, the first after it
	var cut := true                 # no edge piece is left across the opening on this side
	for p: Dictionary in d.placements:
		if String(p.road) != "main" or String(p.rule) != "edge" or not END_PIECES.has(String(p.piece)):
			continue
		var xf: Transform3D = p.xform
		var at := d.road_point(xf.origin, float(p.s))
		if signf(at.y) != sigma or absf(absf(at.y) - half) > 1.0:
			continue                # the other side, or the edge of an exit lane
		var info := DressKit.piece(String(p.piece), int(p.lanes))
		var bounds: AABB = info.bounds
		var a := INF
		var b := -INF
		for i in 8:
			var sp := d.road_point(xf * bounds.get_endpoint(i), float(p.s)).x
			a = minf(a, sp)
			b = maxf(b, sp)
		if b > s0 - 40.0 and a < s1 + 40.0:
			cut = cut and (b <= s0 + 0.01 or a >= s1 - 0.01)
		if b <= s0 + 0.01 and b > s0 - 40.0 and (ends[0].is_empty() or b > float(ends[0].s)):
			ends[0] = {"s": b, "p": p}
		if a >= s1 - 0.01 and a < s1 + 40.0 and (ends[1].is_empty() or a < float(ends[1].s)):
			ends[1] = {"s": a, "p": p}
	if not cut:
		return
	for k in 2:
		var e: Dictionary = ends[k]
		if e.is_empty():
			continue
		var spec: Array = END_PIECES[String(e.p.piece)]
		var scene := load(DressKit.MODELS % String(spec[0])) as PackedScene
		if scene == null:
			continue
		var xf: Transform3D = e.p.xform
		var bounds: AABB = DressKit.piece(String(e.p.piece), int(e.p.lanes)).bounds
		# The tile's end nearer the opening, on the barrier's own line across the edge piece.
		var joint := xf * Vector3(float(spec[1]), 0.0, bounds.position.z)
		var other := xf * Vector3(float(spec[1]), 0.0, bounds.end.z)
		var sj := d.road_point(joint, float(e.p.s)).x
		var so := d.road_point(other, float(e.p.s)).x
		if (k == 0 and so > sj) or (k == 1 and so < sj):
			var t := joint
			joint = other
			other = t
		var toward := joint - other
		toward.y = 0.0
		var node := scene.instantiate() as Node3D
		node.name = "BarrierEnd_%s_%s" % [o.name, "before" if k == 0 else "after"]
		# Its x across the edge (outward, as the edge piece's), its nose (+z) toward the opening.
		node.transform = Transform3D(Basis(xf.basis.x.normalized(), Vector3.UP, toward.normalized()), joint)
		_dressed.add_child(node)

func _put(mesh: Mesh, xf: Transform3D, piece: String, model: String) -> void:
	if piece in ["span", "pier"]:
		DressingBuild.support(_supports, model, xf)
	elif piece == "deck_edge":
		DressingBuild.support(_rails, model, xf)
	if OS.has_feature("web"):
		if not _cross_tiles.has(mesh):
			_cross_tiles[mesh] = []
		_cross_tiles[mesh].append(xf)
		return
	var mi := MeshInstance3D.new()
	mi.name = "Dress_%s_%d" % [piece, _dressed.get_child_count()]
	mi.mesh = mesh
	mi.transform = xf
	_dressed.add_child(mi)

# ---- what LevelRun asks ----------------------------------------------------------------------

## A new attempt (LevelRun.place, after its own bodies): new traffics, and
## the bodies and lamps the plan clock has now.
func place() -> void:
	for x: Dictionary in xs:
		for dir: float in [1.0, -1.0]:
			var old: Variant = (x.traffic as Dictionary).get(dir, null)
			if old != null and is_instance_valid(old):
				(old as Traffic).clear()
				(old as Traffic).queue_free()
			var t := Traffic.new()
			t.name = "Traffic_%s" % ("to_right" if dir > 0.0 else "to_left")
			(x.node as Node3D).add_child(t)
			t.setup(x.lines[dir] as Road)       # focus_s stays NAN: always on wheels
			x.traffic[dir] = t
	_bodies.clear()
	_info.clear()
	_gone.clear()
	_beams.clear()
	_near_paid.clear()
	_roofs.clear()
	_prev_t = run.clock
	_update(null)

## A near miss with a cross body. LevelTricks._near_misses asks this for
## every body it looks at (one line) and leaves a cross body to it: true for a
## body this node keeps. LevelTricks picks bodies by their distance along the
## main road, which says nothing of one coming across it. Here a pass within
## LevelTricks.NEAR of a cross body's front or rear, at a passing speed of at
## least LevelTricks.CLOSING, puts it in the tricks' `near` table (id -> their
## clock), once per vehicle an attempt; the tricks pay it as any near miss
## once the runner has survived it.
func near_pass(vid: String, body: Vehicle, centre: Vector3, player: Player, near: Dictionary, clock: float) -> bool:
	if not owns(vid):
		return false
	if _near_paid.has(vid) or near.has(vid):
		return true
	var local := body.global_transform.affine_inverse() * centre
	var box: AABB = body.hull.aabb
	var nearest := Vector3(clampf(local.x, box.position.x, box.end.x), clampf(local.y, box.position.y, box.end.y),
		clampf(local.z, box.position.z, box.end.z))
	var gap := local.distance_to(nearest) - Player.RADIUS
	var at_an_end := local.z < box.position.z + 0.3 or local.z > box.end.z - 0.3
	var passing := (body.linear_velocity - player.linear_velocity).length()
	if at_an_end and gap <= LevelTricks.NEAR and passing >= LevelTricks.CLOSING:
		near[vid] = clock
		_near_paid[vid] = true
	return true

## True for a plan id whose body this node keeps (LevelRun leaves it alone).
func owns(vid: String) -> bool:
	return _bodies.has(vid)

## A cross body's place in the main road's measure: (distance along it, metres right of its line).
func place_of(body: Vehicle) -> Vector2:
	var at := float(body.get_meta("cross_at", run.player_s))
	var s := run.road.track_s(body.global_position, at)
	return Vector2(s, run.road.side_at(body.global_position, s))

## Every tick, after the plan's steps.
func advance(player: Player, _dt: float) -> void:
	_update(player)

# ---- every tick -----------------------------------------------------------------------------------

func _update(player: Player) -> void:
	var t := run.clock
	var def := run.def
	for i in xs.size():
		var x: Dictionary = xs[i]
		var c: Dictionary = x.c
		var at := float(c.at)
		var near := run.player_s > at - SIGHT_BEFORE and run.player_s < at + SIGHT_AFTER
		var u_out := LevelCrossing.exit_u(def, c)
		var u_far := -(_main_half() + APPROACH)
		for st: Dictionary in LevelCrossing.streams(c, run.difficulty):
			var speed := maxf(float(st.speed), 0.1)
			var count := int(st.count)
			var span := LevelCrossing.groups(def, c, st, t, t + (APPROACH + _main_half()) / speed)
			for g in range(span.x, span.y + 1):
				_horn(x, st, g, t)
				if not near:
					continue
				for j in count:
					var u := LevelCrossing.front_u(def, st, g, j, t)
					var length := float(LevelCatalog.VEHICLES[LevelCrossing.kind_of(st, j)].length)
					if u < u_far + length or u >= u_out:
						continue
					var vid := "%s#%d" % [st.id, g * count + j]
					if _bodies.has(vid) or _gone.has(vid):
						continue
					_spawn(i, c, st, g, j, u, vid)
		_signal(x, t)
	_prev_t = t
	# The bodies: the plan's speed, run.bodies while the plan has them, gone when freed.
	for vid: String in _bodies.keys():
		var body: Variant = _bodies[vid]
		var info: Dictionary = _info[vid]
		if body == null or not is_instance_valid(body) or (body as Vehicle).is_queued_for_deletion():
			_bodies.erase(vid)
			if run.bodies.get(vid, null) == body:
				run.bodies.erase(vid)
			_gone[vid] = true
			continue
		var v := body as Vehicle
		var x: Dictionary = xs[int(info.x)]
		var c: Dictionary = x.c
		var at := float(c.at)
		var near := run.player_s > at - SIGHT_BEFORE - 20.0 and run.player_s < at + SIGHT_AFTER + 20.0
		var u_plan := LevelCrossing.front_u(def, info.st, int(info.g), int(info.j), t)
		var u_in := LevelCrossing.enter_u(def, c)
		var u_out := LevelCrossing.exit_u(def, c)
		var under := player != null and is_instance_valid(player) and player.ground == v
		if not near and not under:
			_drop(vid, v)
			continue
		if not v.is_wreck:
			if u_plan < u_out:
				v.cruise_speed = clampf(float(info.speed) + TRIM_GAIN * (u_plan - front_of(v)), 0.0, float(info.speed) * 1.6 + 2.0)
			else:
				v.cruise_speed = float(info.speed)
		if u_plan >= u_in and u_plan < u_out:
			run.bodies[vid] = v
		elif run.bodies.get(vid, null) == v:
			run.bodies.erase(vid)
		if u_plan >= u_out:
			v.set_meta("left_level", REASON)
			if under and player.alive:
				player.die(REASON, true)
		var beam: Variant = _beams.get(vid, null)
		if beam != null and is_instance_valid(beam):
			var arrive := LevelCrossing.arrival(info.st, int(info.g), 0)
			var warn := float(c.get("warn", LevelCrossing.DEFAULT_WARN))
			(beam as Node3D).visible = t >= arrive - warn and t < arrive and SignalPalette.blink(t, BEAM_HZ)
	_deadline(player)

## How far across its body's front bumper is, the way it drives (LevelCrossing's u).
func front_of(body: Vehicle) -> float:
	var info: Dictionary = _info.get(String(body.get_meta("plan_id", "")), {})
	if info.is_empty():
		return NAN
	return body.s + float(info.len) * 0.5 + float(info.u0)

## The plan front of a body now (NAN for one this node does not know).
func plan_front(vid: String) -> float:
	var info: Dictionary = _info.get(vid, {})
	if info.is_empty():
		return NAN
	return LevelCrossing.front_u(run.def, info.st, int(info.g), int(info.j), run.clock)

## Every cross body this node keeps now, by plan id (approach, in the plan, falling).
func bodies() -> Dictionary:
	var out := {}
	for vid: String in _bodies:
		if is_instance_valid(_bodies[vid]):
			out[vid] = _bodies[vid]
	return out

## Whether a side's lamps are lit now (the plan's lamp_on at the last update).
func lamp_lit(crossing_id: String, side: String) -> bool:
	for x: Dictionary in xs:
		if String(x.c.id) == crossing_id:
			return bool(x.lit[side])
	return false

func _spawn(i: int, c: Dictionary, st: Dictionary, g: int, j: int, u: float, vid: String) -> void:
	var x: Dictionary = xs[i]
	var dir := LevelCrossing.dir_of(st)
	var kind := LevelCrossing.kind_of(st, j)
	var spec: Dictionary = LevelCatalog.VEHICLES[kind]
	var model := String(spec.get("model", kind))
	var length := float(spec.length)
	var u0 := _u0()
	var lane := int(c.lanes) - int(st.lane) if dir > 0.0 else int(st.lane) - 1
	var traffic: Traffic = x.traffic[dir]
	var body := traffic.spawn(model, lane, u - length * 0.5 - u0, float(st.speed))
	body.name = vid.replace("#", "_").replace(".", "_")
	if not bool(spec.get("cargo", false)) and not body.cargo_shapes.is_empty():
		# The kind is the empty one: take the model's strapped cargo off.
		body.clear_cargo()
	body.blind = true             # it follows the plan, not the vehicle ahead
	body.set_meta("plan_id", vid)
	body.set_meta("plan_kind", kind)
	body.set_meta("cross", String(c.id))
	body.set_meta("cross_at", float(c.at))
	_roofs[vid] = _roof_edges(body)
	if j == 0:
		_beams[vid] = _full_beam(body)
	_bodies[vid] = body
	_info[vid] = {"x": i, "st": st, "g": g, "j": j, "dir": dir, "len": length, "u0": u0, "speed": float(st.speed)}

func _drop(vid: String, body: Vehicle) -> void:
	_bodies.erase(vid)
	_beams.erase(vid)
	if run.bodies.get(vid, null) == body:
		run.bodies.erase(vid)
	var info: Dictionary = _info[vid]
	(xs[int(info.x)].traffic[float(info.dir)] as Traffic).remove(body)
	_info.erase(vid)

## The signal as the plan clock has it (LevelCrossing.signal_at): per side,
## the truck mark `warn` seconds out runs to the middle, the middle lit while
## that side's traffic is in the junction, the border, pool and glow flashing
## while any side's lamps are on.
func _signal(x: Dictionary, t: float) -> void:
	var c: Dictionary = x.c
	var warn := float(c.get("warn", LevelCrossing.DEFAULT_WARN))
	var sig := LevelCrossing.signal_at(run.plan, c, t)
	var flash := SignalPalette.blink(t, FLASH_HZ)
	var any := false
	var busy := false
	for side: String in ["left", "right"]:
		var on := bool(sig[side].busy) or float(sig[side]["in"]) <= warn
		x.lit[side] = on
		any = any or on
		busy = busy or bool(sig[side].busy)
	var lit := Hazard.lamp_material(AMBER, true)
	var off := Hazard.flat_material(AMBER_OFF)
	for d: Dictionary in x.diagrams:
		for side: String in ["left", "right"]:
			var mark: MeshInstance3D = d.marks[side]
			var wait := float(sig[side]["in"])
			mark.visible = wait <= warn and not bool(sig[side].busy)
			if mark.visible:
				var from := -1.0 if side == "left" else 1.0
				mark.position = Vector3(from * float(d.reach) * clampf(wait / maxf(warn, 0.1), 0.0, 1.0), 0.0, 0.14)
		(d.centre as MeshInstance3D).material_override = lit if busy else off
		for mi: MeshInstance3D in d.border:
			mi.material_override = lit if any and flash else off
	for pool: MeshInstance3D in x.spills:
		pool.visible = any and flash
	for l: OmniLight3D in x.glows:
		l.light_energy = (4.0 if flash else 1.0) if any else 0.0

## Where a side's truck mark is on the first board now: 1 at its end, 0 in the
## middle, -1 when it is not shown. And whether the middle is lit.
func mark_at(crossing_id: String, side: String) -> float:
	for x: Dictionary in xs:
		if String(x.c.id) == crossing_id and not (x.diagrams as Array).is_empty():
			var d: Dictionary = x.diagrams[0]
			var mark: MeshInstance3D = d.marks[side]
			return absf(mark.position.x) / float(d.reach) if mark.visible else -1.0
	return -1.0

func centre_lit(crossing_id: String) -> bool:
	for x: Dictionary in xs:
		if String(x.c.id) == crossing_id and not (x.diagrams as Array).is_empty():
			return (x.diagrams[0].centre as MeshInstance3D).material_override == Hazard.lamp_material(AMBER, true)
	return false

## A group's first vehicle sounds its horn as its side's lamps come on
## (only when that moment passes in play, not on a restart inside it).
func _horn(x: Dictionary, st: Dictionary, g: int, t: float) -> void:
	var at := LevelCrossing.arrival(st, g, 0) - float(x.c.get("warn", LevelCrossing.DEFAULT_WARN))
	if not (_prev_t < at and t >= at):
		return
	var body: Variant = _bodies.get("%s#%d" % [st.id, g * int(st.count)], null)
	if body != null and is_instance_valid(body):
		_sound("horn", body as Vehicle)

# ---- the rider's deadline ------------------------------------------------------------------------------

## A rider on a cross roof cannot see the marked line coming (it is behind
## the cab, beside the main road). From DEADLINE seconds before that roof's
## front reaches the line, while the runner stands on it, a countdown of
## DEADLINE_SEGMENTS segments shows on screen (one goes out every
## DEADLINE / DEADLINE_SEGMENTS seconds) and the roof's edge strips turn red
## and flash. PROVISIONAL: drawn here until the HUD has a place for it.
const DEADLINE := 2.0
const DEADLINE_SEGMENTS := 3
const EDGE_HZ := 6.0

## The segments the countdown shows now (0: none).
var deadline_shown := 0
var _deadline_ui: CanvasLayer = null
var _deadline_bars: Array[ColorRect] = []

func _deadline(player: Player) -> void:
	var left := INF
	var riding := ""
	if player != null and is_instance_valid(player) and player.alive and player.ground is Vehicle:
		var vid := String((player.ground as Vehicle).get_meta("plan_id", ""))
		if owns(vid) and _info.has(vid):
			var info: Dictionary = _info[vid]
			left = (LevelCrossing.exit_u(run.def, xs[int(info.x)].c) - plan_front(vid)) / maxf(float(info.speed), 0.1)
			riding = vid
	var n := 0
	if left > 0.0 and left <= DEADLINE:
		n = mini(DEADLINE_SEGMENTS, ceili(left / (DEADLINE / float(DEADLINE_SEGMENTS)) - 0.0001))
	deadline_shown = n
	if n > 0 and _deadline_ui == null:
		_make_deadline_ui()
	if _deadline_ui != null:
		_deadline_ui.visible = n > 0
		for i in _deadline_bars.size():
			_deadline_bars[i].color = RED if i < n else Color(0.18, 0.05, 0.04, 0.85)
	var flash := SignalPalette.blink(run.clock, EDGE_HZ)
	for vid: String in _roofs:
		var strips: Variant = _roofs[vid]
		if strips == null or not is_instance_valid(strips):
			continue
		var late := vid == riding and n > 0
		var mat := Hazard.lamp_material(RED, true) if late and flash else (Hazard.flat_material(RED) if late else _edge_material())
		for mi: MeshInstance3D in (strips as Node3D).get_children():
			mi.material_override = mat

func _make_deadline_ui() -> void:
	_deadline_ui = CanvasLayer.new()
	_deadline_ui.name = "CrossDeadline"
	_deadline_ui.layer = 40
	add_child(_deadline_ui)
	var box := HBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -165.0
	box.offset_right = 165.0
	box.offset_top = 150.0
	box.offset_bottom = 176.0
	box.add_theme_constant_override("separation", 12)
	_deadline_ui.add_child(box)
	for i in DEADLINE_SEGMENTS:
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(102.0, 26.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(bar)
		_deadline_bars.append(bar)
	var label := Label.new()
	label.text = "ROAD ENDS"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.anchor_left = 0.5
	label.anchor_right = 0.5
	label.offset_left = -165.0
	label.offset_right = 165.0
	label.offset_top = 118.0
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", RED)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	_deadline_ui.add_child(label)

static var _edge_mat: StandardMaterial3D = null

static func _edge_material() -> StandardMaterial3D:
	if _edge_mat == null:
		_edge_mat = StandardMaterial3D.new()
		_edge_mat.albedo_color = AMBER
		_edge_mat.emission_enabled = true
		_edge_mat.emission = AMBER
		_edge_mat.emission_energy_multiplier = 2.5
		_edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _edge_mat

## Follow the actual hull edges, including offset booms and sloping decks.
## The crossing deadline flashes these lenses red while the runner rides.
func _roof_edges(body: Vehicle) -> Node3D:
	var node := Node3D.new()
	node.name = "RoofEdges"
	for t: Dictionary in body.tops():
		var front := float(t.z0)
		var rear := float(t.z1)
		var left := float(t.x0)
		var right := float(t.x1)
		var rise := float(t.y0) - float(t.y1)
		var length := Vector2(rear - front, rise).length()
		var mid := Vector3((left + right) * 0.5, (float(t.y0) + float(t.y1)) * 0.5 + 0.05, (front + rear) * 0.5)
		for x: float in [left + 0.06, right - 0.06]:
			var lamp := FleetLights.lens(Vector3(x, mid.y, mid.z), Vector3(0.12, 0.08, length), _edge_material())
			lamp.rotate_x(atan2(rise, rear - front))
			node.add_child(lamp)
		var size := Vector3(right - left, 0.08, 0.12)
		node.add_child(FleetLights.lens(Vector3(mid.x, float(t.y0) + 0.05, front + 0.06), size, _edge_material()))
		node.add_child(FleetLights.lens(Vector3(mid.x, float(t.y1) + 0.05, rear - 0.06), size, _edge_material()))
	body.add_child(node)
	return node

## Normal headlights are part of the model. Flash over the same pair of
## lenses on the group's first vehicle, even when its load overhangs the cab.
func _full_beam(body: Vehicle) -> Node3D:
	var node := Node3D.new()
	node.name = "FullBeam"
	var mat := Hazard.flat_material(Color(1.0, 1.0, 0.92), 12.0)
	var box := body.hull.aabb
	for head: MeshInstance3D in body.visual.find_children("light_head_*", "MeshInstance3D", true, false):
		var at := body.to_local(head.to_global(head.mesh.get_aabb().get_center()))
		node.add_child(FleetLights.lens(at + Vector3.FORWARD * 0.05, Vector3(0.7, 0.45, 0.2), mat))
	var beam := SpotLight3D.new()
	beam.light_color = Color(1.0, 1.0, 0.9)
	beam.light_energy = 12.0
	beam.spot_range = 70.0
	beam.spot_angle = 28.0
	beam.position = Vector3(0.0, box.position.y + 1.4, box.position.z - 0.3)
	node.add_child(beam)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 1.0, 0.9)
	glow.omni_range = 16.0
	glow.light_energy = 4.0
	glow.position = Vector3(0.0, box.position.y + 2.0, box.position.z - 1.5)
	node.add_child(glow)
	node.visible = false
	body.add_child(node)
	return node

func _sound(id: String, body: Vehicle) -> void:
	var game: Variant = run.get("_game")
	if not game is Object or not is_instance_valid(game):
		return
	var feel: Variant = (game as Object).get("feel")
	if not feel is Object:
		return
	var audio: Variant = (feel as Object).get("audio")
	if audio is Object and (audio as Object).has_method("play"):
		(audio as Object).call("play", id, {"follow": body, "owner": body})
