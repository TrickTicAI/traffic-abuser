## How a road end reads: every gap of the main road
## (b.road().gap(id, from, to[, edge])) that no lift bridge covers gets an
## edge on both banks, from simple boxes and the materials the game already
## has (the gap lamp shader, the hazard stripes, flat colours). Looks only:
## no collision, nothing the plan reads; the gap's kill and fall are the
## road's and the plan's as before. Built by LevelDressing.build under the
## run's statics, node "GapEdge_<id>":
##
##  - "Lip_near", "Lip_far": a lit bar along each bank's edge on the road
##    surface (amber at the near lip, white on the far bank), flat;
##  - "Band_near", "Band_far": a yellow-black hazard band across the cut
##    wall just under each edge;
##  - "WallLights_near", "WallLights_far": a lit band right under each edge
##    ("edge_glow": amber at the lip, white on the far bank), strip lights
##    across the cut wall face and ribs down it, brightest at the top, and
##    "Glow", a light down in the cut before the face: the walls below the lip
##    are lit, the far bank's facing the runner as he comes up to it;
##  - "Rail_<near|far>_<L|R>": a steel guard rail inside each paved edge that
##    runs up to the edge and ends there broken: its last length bent out
##    over the gap and down, torn ("Bent"), a post knocked askew ("Post_down");
##    the road's own barrier tiles stop where the road stops (the W1 deck
##    edge is placed only where all of it has road under it: Dressing);
##  - edge "trench" (the default): "Floor", a dark floor down in the cut,
##    and "Side_L"/"Side_R", the cut's side walls below the road;
##    edge "water": "Water", a dark water surface with a lit line along each
##    wall, and the side walls; edge "none": nothing.
## A level picks it per gap: b.road().gap("trench", 700, 740, "water").
class_name LevelGapEdges
extends RefCounted

const EDGES := ["trench", "water", "none"]
const AMBER := Color(1.0, 0.55, 0.08)
const WHITE := Color(0.95, 0.97, 1.0)
const CYAN := Color(0.2, 0.95, 1.0)
## Metres of steel rail before each bank's edge, and how far inside the paved edge it runs.
const RAIL_RUN := 14.0
const RAIL_IN := 0.75
const POST_EVERY := 2.0
## The bent end: metres long, turned out over the gap and down (degrees).
const BENT_LEN := 2.6
const BENT_OUT := 32.0
const BENT_DOWN := 22.0
## The cut: how deep its walls are lit, where the floor and the water lie (below the road).
const WALL_DEPTH := 8.0
const FLOOR_DEPTH := 9.0
const WATER_DEPTH := 5.5
## Strip lights across a wall face: [metres below the edge, energy].
const STRIPS := [[1.25, 4.5], [2.9, 3.0], [4.9, 2.0], [7.1, 1.2]]
const STRIP_TALL := 0.34
const RIB_EVERY := 2.5
## The light down in the cut before each wall: metres below the road and out from the face, its reach.
const GLOW_DOWN := 3.0
const GLOW_OUT := 2.5
const GLOW_REACH := 16.0

## The edge a gap asks for ("trench" when it names none).
static func edge_of(g: Dictionary) -> String:
	return String(g.get("edge", "trench"))

## The gaps that get an edge: the main road's, but not a lift bridge's.
static func gaps(run: LevelRun) -> Array:
	var out: Array = []
	for g: Dictionary in run.def.data.road.gaps:
		if run.plan.lift != null and run.plan.lift.covers(g):
			continue
		if edge_of(g) == "none":
			continue
		out.append(g)
	return out

static func build(run: LevelRun, statics: Node3D) -> void:
	for g: Dictionary in gaps(run):
		var root := Node3D.new()
		root.name = "GapEdge_" + String(g.id)
		statics.add_child(root)
		var from := float(g.from)
		var to := float(g.to)
		for end: Array in [["near", from, 1.0], ["far", to, -1.0]]:
			var tag := String(end[0])
			var s := float(end[1])
			var d := float(end[2])         # into the gap from this bank: +1 along the road, -1 back
			var lo := run.road.left_edge(s)
			var hi := run.road.right_edge(s)
			var f := run.road.frame(s)
			var lip_colour := AMBER if tag == "near" else WHITE
			# The edge: a lit bar on the surface along it (a mesh, flat: nothing to stand on).
			_slab(root, "Lip_" + tag, f, lo, hi, -d * 0.2, 0.0, 0.04, 0.3, LevelGapMarks.lamp(lip_colour, 4.0, 0.0, 0.0))
			# The wall below it: a hazard band under the edge, strips across, ribs down.
			_slab(root, "Band_" + tag, f, lo, hi, d * 0.05, -0.95, 0.5, 0.06, Hazard.stripe_material())
			var lights := Node3D.new()
			lights.name = "WallLights_" + tag
			lights.transform = f
			root.add_child(lights)
			Hazard.box(lights, Vector3(hi - lo, 0.36, 0.08), Vector3((lo + hi) * 0.5, -0.05 - 0.18, -d * 0.09),
				LevelGapMarks.lamp(lip_colour, 5.0, 0.0, 0.0)).name = "edge_glow"
			for i in STRIPS.size():
				var st: Array = STRIPS[i]
				Hazard.box(lights, Vector3(hi - lo - 0.4, STRIP_TALL, 0.06), Vector3((lo + hi) * 0.5, -float(st[0]), -d * 0.07),
					LevelGapMarks.lamp(AMBER, float(st[1]), 0.0, 0.0)).name = "strip_%d" % i
			var x := lo + 0.6
			var n := 0
			while x < hi - 0.4:
				for k in 3:
					var y0 := 0.9 + float(k) * 2.3
					Hazard.box(lights, Vector3(0.22, 2.1, 0.05), Vector3(x, -(y0 + 1.05), -d * 0.07),
						LevelGapMarks.lamp(AMBER, 1.6 - float(k) * 0.5, 0.0, 0.0)).name = "rib_%d" % n
					n += 1
				x += RIB_EVERY
			var glow := OmniLight3D.new()
			glow.name = "Glow"
			glow.light_color = AMBER
			glow.light_energy = 2.5
			glow.omni_range = GLOW_REACH
			glow.shadow_enabled = false
			glow.position = Vector3((lo + hi) * 0.5, -GLOW_DOWN, -d * GLOW_OUT)
			lights.add_child(glow)
			# The rails, each side, broken at the edge.
			for sgn: float in [-1.0, 1.0]:
				_rail(run, root, "Rail_%s_%s" % [tag, "L" if sgn < 0.0 else "R"], s, d, (lo + RAIL_IN) if sgn < 0.0 else (hi - RAIL_IN), sgn)
		# The cut below the road between the banks.
		var lo := run.road.left_edge((from + to) * 0.5)
		var hi := run.road.right_edge((from + to) * 0.5)
		var mid := run.road.frame((from + to) * 0.5)
		var length := to - from
		var dark := Hazard.flat_material(Color(0.07, 0.07, 0.08))
		for sgn: float in [-1.0, 1.0]:
			var wx := (lo - 0.3) if sgn < 0.0 else (hi + 0.3)
			var side := Hazard.box(root, Vector3(0.6, FLOOR_DEPTH - 0.6, length), Vector3.ZERO, dark)
			side.name = "Side_L" if sgn < 0.0 else "Side_R"
			side.transform = mid * Transform3D(Basis(), Vector3(wx, -0.6 - (FLOOR_DEPTH - 0.6) * 0.5, 0.0))
		if edge_of(g) == "water":
			var water := Hazard.box(root, Vector3(hi - lo, 0.1, length), Vector3.ZERO, _water_material())
			water.name = "Water"
			water.transform = mid * Transform3D(Basis(), Vector3((lo + hi) * 0.5, -WATER_DEPTH, 0.0))
			for end: Array in [[from, 1.0], [to, -1.0]]:
				Hazard.box(water, Vector3(hi - lo, 0.06, 0.25), Vector3(0.0, 0.08, (-(float(end[0]) - (from + to) * 0.5)) + float(end[1]) * -0.3),
					LevelGapMarks.lamp(CYAN, 2.0, 0.6, 0.0)).name = "foam"
		else:
			var floor_ := Hazard.box(root, Vector3(hi - lo + 1.2, 0.3, length), Vector3.ZERO, dark)
			floor_.name = "Floor"
			floor_.transform = mid * Transform3D(Basis(), Vector3((lo + hi) * 0.5, -FLOOR_DEPTH, 0.0))

## A box across the road at frame `f` from x `lo` to `hi`, `along` metres down the road, `up` above the surface.
static func _slab(root: Node3D, name: String, f: Transform3D, lo: float, hi: float, along: float, up: float, tall: float, deep: float, m: Material) -> void:
	var mi := Hazard.box(root, Vector3(hi - lo, tall, deep), Vector3.ZERO, m)
	mi.name = name
	mi.transform = f * Transform3D(Basis(), Vector3((lo + hi) * 0.5, up + tall * 0.5, -along))

## A steel rail at `x` (metres right of the line) up to the bank's edge at `s`,
## the gap on side `d`; its end bent out (side `sgn`) over the gap and down.
static func _rail(run: LevelRun, root: Node3D, name: String, s: float, d: float, x: float, sgn: float) -> void:
	var rail := Node3D.new()
	rail.name = name
	root.add_child(rail)
	var steel := Hazard.flat_material(Color(0.6, 0.62, 0.66))
	var post_m := Hazard.flat_material(Color(0.32, 0.33, 0.36))
	var strip := LevelGapMarks.lamp(AMBER, 1.8, 0.0, 0.0)
	var end_s := s - d * 0.4
	var a := end_s - d * RAIL_RUN
	var u := 0.0
	var n := 0
	while u < RAIL_RUN - 0.01:
		var s0 := a + d * u
		var s1 := a + d * minf(u + POST_EVERY, RAIL_RUN)
		var p := run.road.frame(s0, x).origin
		var q := run.road.frame(s1, x).origin
		_beam(rail, p + Vector3.UP * 0.7, q + Vector3.UP * 0.7, Vector3(0.08, 0.32, 0.0), steel, "beam_%d" % n)
		_beam(rail, p + Vector3.UP * 0.88, q + Vector3.UP * 0.88, Vector3(0.1, 0.05, 0.0), strip, "reflector_%d" % n)
		Hazard.box(rail, Vector3(0.14, 0.9, 0.14), p + Vector3.UP * 0.45, post_m).name = "post_%d" % n
		n += 1
		u += POST_EVERY
	# The broken end: the last length turned out over the gap and down, its torn tip twisted.
	var f := run.road.frame(end_s, x)
	var into := -f.basis.z * d
	var out := f.basis.x * sgn
	var way := (into * cos(deg_to_rad(BENT_OUT)) + out * sin(deg_to_rad(BENT_OUT))).normalized()
	way = (way * cos(deg_to_rad(BENT_DOWN)) - Vector3.UP * sin(deg_to_rad(BENT_DOWN))).normalized()
	var p0 := f.origin + Vector3.UP * 0.7
	var p1 := p0 + way * BENT_LEN
	var bent := Node3D.new()
	bent.name = "Bent"
	rail.add_child(bent)
	_beam(bent, p0, p1, Vector3(0.08, 0.32, 0.0), steel, "beam")
	_beam(bent, p0 + Vector3.UP * 0.18, p1 + Vector3.UP * 0.18, Vector3(0.1, 0.05, 0.0), strip, "reflector_bent")
	var tip := Hazard.box(bent, Vector3(0.06, 0.28, 0.7), Vector3.ZERO, steel)
	tip.name = "torn"
	tip.transform = Transform3D(Basis.looking_at(way, Vector3.UP) * Basis(Vector3.BACK, deg_to_rad(38.0 * sgn)) * Basis(Vector3.UP, deg_to_rad(25.0 * sgn)), p1 + way * 0.3)
	# The last post, knocked askew at the edge.
	var post := Hazard.box(rail, Vector3(0.14, 0.9, 0.14), Vector3.ZERO, post_m)
	post.name = "Post_down"
	post.transform = Transform3D(f.basis * Basis(Vector3.BACK, deg_to_rad(-24.0 * sgn)) * Basis(Vector3.RIGHT, deg_to_rad(14.0 * d)), f.origin + Vector3.UP * 0.4)

## A box from p to q, `size` across (x) and high (y).
static func _beam(parent: Node3D, p: Vector3, q: Vector3, size: Vector3, m: Material, name: String) -> void:
	var span := p.distance_to(q)
	if span < 0.01:
		return
	var mi := Hazard.box(parent, Vector3(size.x, size.y, span), Vector3.ZERO, m)
	mi.name = name
	mi.transform = Transform3D(Basis.looking_at(q - p, Vector3.UP), (p + q) * 0.5)

static var _water: StandardMaterial3D = null

static func _water_material() -> StandardMaterial3D:
	if _water == null:
		_water = StandardMaterial3D.new()
		_water.albedo_color = Color(0.03, 0.07, 0.11)
		_water.metallic = 0.6
		_water.roughness = 0.08
		_water.emission_enabled = true
		_water.emission = Color(0.05, 0.25, 0.35)
		_water.emission_energy_multiplier = 0.4
	return _water
