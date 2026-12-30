## A gorge beside a causeway: a road gap that only some lanes fall into
## (RoadPart.gap(id, from, to, lanes)). The Road leaves the whole width open
## there; this puts a deck back under the other lanes at the road's own
## height, so their traffic drives on (LevelSim lets them: open_in), and dresses
## the open side as a gorge: rock walls down to a floor FLOOR metres below,
## where trucks that drive off land and lie (the floor is solid for vehicles;
## it is far below the kill height, so a runner never reaches it).
##
## A fixed structure whose top is below the road (the catalog's "ledge", an old
## road deck on the gorge wall) lies in such a gorge: nothing passes under it,
## and the route search looks for it as far as its length (search_extra).
class_name LevelGorge
extends RefCounted

const FLOOR := -40.0
const STEP := 4.0
const ROCK := Color(0.62, 0.43, 0.3)
const ROCK_DARK := Color(0.45, 0.3, 0.22)
const DUST := Color(0.78, 0.62, 0.45)
const DECK := Color(0.2, 0.2, 0.21)
const PAINT := Color(0.8, 0.8, 0.74)
const STRIPE_A := Color(1.0, 0.78, 0.1)
const STRIPE_B := Color(0.12, 0.12, 0.12)
## The barrier on the lane line beside the gorge starts this far before it.
const BARRIER_LEAD := 60.0

## Does a vehicle in `lane` fall into gap `g`? (Every lane of a whole-width gap.)
static func open_in(g: Dictionary, lane: int) -> bool:
	if not g.has("lanes"):
		return true
	for l: Variant in g.lanes:
		if int(l) == lane:
			return true
	return false

## Extra metres the route search looks for vehicle entry `b`: half the length
## of a fixed structure below the road (its middle is far from its near edge).
static func search_extra(b: Dictionary) -> float:
	if not b.has("fixture"):
		return 0.0
	var spec: Dictionary = LevelCatalog.VEHICLES.get(String(b.kind), {})
	return float(spec.length) * 0.5 if float(spec.get("top", 0.0)) <= 0.0 else 0.0

## The bot (BotWorld._add_car): `kick_zones`, the stretches where a vehicle of
## the plan will be up a kicker or flying off one (no place to land on when the
## runner comes down); one whose kicker flight falls short (into a gorge) counts
## as wrecked when its front reaches the foot of the kicker (`doom_in`), so the
## bot leaves it in time.
static func bot_car(run: LevelRun, pv: Dictionary, car: Dictionary) -> void:
	var kickers: Array = run.def.data.road.get("kickers", [])
	if pv.is_empty() or kickers.is_empty():
		return
	var lane := run.def.lane_at(float(pv.side))
	var s := float(pv.s)
	var v := maxf(float(pv.get("v", 0.0)), 1.0)
	var zones: Array = []
	for k: Dictionary in kickers:
		if not LevelKickers.covers(k, lane) or s > float(k.at) + 1.0:
			continue
		var land := LevelKickers.landing(run.def, run.plan.path, k)
		var f := LevelKickers.flight(k, String(pv.kind), v, float(land.drop), float(land.at))
		# Where its middle is up the ramp or in the air: no landing on it there.
		zones.append([float(k.at) - float(k.length) - float(pv.get("half", 0.0)), float(f.touch_s) + 2.0 if bool(f.clears) else INF])
		car.kick_zones = zones
		if bool(f.clears):
			continue
		var foot := float(k.at) - float(k.length)
		var t := (foot - (s + float(pv.get("half", 0.0)))) / v
		car.doom_in = minf(float(car.doom_in), maxf(t, 0.0))

## Sideways span [lo, hi] (metres right of the centre line) of the open lanes
## of `g`, out to the paved edge where an outer lane is open.
static func open_span(road: Road, def: LevelDef, g: Dictionary) -> Vector2:
	var lo := INF
	var hi := -INF
	for l: Variant in g.lanes:
		lo = minf(lo, def.lane_offset(float(l)) - LevelCatalog.LANE_WIDTH * 0.5)
		hi = maxf(hi, def.lane_offset(float(l)) + LevelCatalog.LANE_WIDTH * 0.5)
	if lo <= def.lane_offset(1.0):
		lo = road.left_edge()
	if hi >= def.lane_offset(float(def.lanes())):
		hi = road.right_edge()
	return Vector2(lo, hi)

static func build(run: Node3D, parent: Node3D) -> void:
	var road: Road = run.get("road")
	var def: LevelDef = run.get("def")
	for g: Dictionary in def.data.road.gaps:
		if g.has("lanes"):
			_gorge(road, def, parent, g)
		elif int(def.data.world) == 2 and _unbridged(def, float(g.from)):
			var outer := 1 if def.data.road.upper.front().side == "left" else -1
			LevelGapMarks.broken_end(road, parent, float(g.from), def.lanes(), outer)

static func _unbridged(def: LevelDef, at: float) -> bool:
	var uppers: Array = def.data.road.get("upper", [])
	if uppers.is_empty() or LevelTerraces.is_terrace(uppers.front()):
		return false
	for kicker: Dictionary in def.data.road.get("kickers", []):
		if is_equal_approx(float(kicker.at), at):
			return false
	for h: Dictionary in def.data.hazards:
		if h.type == "spillway_leaf" and is_equal_approx(float(h.at), at):
			return false
	return true

static func _gorge(road: Road, def: LevelDef, parent: Node3D, g: Dictionary) -> void:
	var open := open_span(road, def, g)
	var from := float(g.from)
	var to := float(g.to)
	# The kept lanes: one side or both of the open span.
	var kept: Array[Vector2] = []
	if open.x > road.left_edge() + 0.1:
		kept.append(Vector2(road.left_edge(), open.x))
	if open.y < road.right_edge() - 0.1:
		kept.append(Vector2(open.y, road.right_edge()))
	var root := Node3D.new()
	root.name = "Gorge_" + String(g.id)
	parent.add_child(root)
	# The causeway: deck, lane lines, its face down to the floor on the gorge side.
	var deck_faces := PackedVector3Array()
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock := SurfaceTool.new()
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var floor_faces := PackedVector3Array()
	var s := from
	while s < to - 0.01:
		var s2 := minf(s + STEP, to)
		var a := road.frame(s)
		var b := road.frame(s2)
		var tone := 1.0 if int(floorf(s / STEP)) % 2 == 0 else 1.15
		for span: Vector2 in kept:
			var q := [a * Vector3(span.x, 0, 0), b * Vector3(span.x, 0, 0), b * Vector3(span.y, 0, 0), a * Vector3(span.y, 0, 0)]
			_quad(deck_faces, deck, q, DECK * tone)
			# Lane lines on the deck: the paved edges solid, between lanes dashed.
			for k in def.lanes() + 1:
				var x := def.lane_offset(float(k) + 0.5)
				if x < span.x - 0.01 or x > span.y + 0.01:
					continue
				var edge := absf(x - span.x) < 0.3 or absf(x - span.y) < 0.3 or k == 0 or k == def.lanes()
				if not edge and int(floorf(s / STEP)) % 3 != 0:
					continue
				_quad(PackedVector3Array(), deck, [a * Vector3(x - 0.08, 0.012, 0), b * Vector3(x - 0.08, 0.012, 0),
					b * Vector3(x + 0.08, 0.012, 0), a * Vector3(x + 0.08, 0.012, 0)], PAINT)
			# The causeway's face on the gorge side, down to the floor.
			var edge_x := span.x if span.x >= open.y - 0.01 else span.y
			var wall := [a * Vector3(edge_x, 0, 0), b * Vector3(edge_x, 0, 0), b * Vector3(edge_x, FLOOR, 0), a * Vector3(edge_x, FLOOR, 0)]
			if edge_x == span.y:
				wall.reverse()
			_quad(deck_faces, rock, wall, ROCK_DARK * tone)
		# The far canyon wall beyond the open side's paved edge, and the floor.
		var outer_x := open.x if open.x <= road.left_edge() + 0.01 else open.y
		var out_sign := -1.0 if outer_x == open.x else 1.0
		var far := [a * Vector3(outer_x, 0, 0), b * Vector3(outer_x, 0, 0), b * Vector3(outer_x + out_sign * 6.0, FLOOR, 0), a * Vector3(outer_x + out_sign * 6.0, FLOOR, 0)]
		if out_sign > 0.0:
			far.reverse()
		_quad(PackedVector3Array(), rock, far, ROCK * tone)
		var fl := [a * Vector3(open.x - 8.0, FLOOR, 0), b * Vector3(open.x - 8.0, FLOOR, 0), b * Vector3(open.y + 8.0, FLOOR, 0), a * Vector3(open.y + 8.0, FLOOR, 0)]
		_quad(floor_faces, rock, fl, DUST * tone)
		s = s2
	# The gorge's far end: a rock face from the road down to the floor across the open span.
	var e := road.frame(to)
	var end := [e * Vector3(open.y, 0, 0), e * Vector3(open.x, 0, 0), e * Vector3(open.x, FLOOR, 0), e * Vector3(open.y, FLOOR, 0)]
	_quad(deck_faces, rock, end, ROCK_DARK)
	var start := road.frame(from)
	var near := [start * Vector3(open.x, 0, 0), start * Vector3(open.y, 0, 0), start * Vector3(open.y, FLOOR, 0), start * Vector3(open.x, FLOOR, 0)]
	_quad(PackedVector3Array(), rock, near, ROCK_DARK)
	# Solid: the deck and the causeway face are the road (deadly to touch, wheels rest on it).
	var body := StaticBody3D.new()
	body.name = "Causeway"
	body.collision_layer = Layers.DEADLY
	body.collision_mask = 0
	root.add_child(body)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(deck_faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	# The floor: where the trucks that drove off come to rest.
	var fbody := StaticBody3D.new()
	fbody.name = "GorgeFloor"
	fbody.collision_layer = Layers.DEADLY
	fbody.collision_mask = 0
	root.add_child(fbody)
	var fshape := ConcavePolygonShape3D.new()
	fshape.set_faces(floor_faces)
	fshape.backface_collision = true
	var fcs := CollisionShape3D.new()
	fcs.shape = fshape
	fbody.add_child(fcs)
	for st: SurfaceTool in [deck, rock]:
		var mi := MeshInstance3D.new()
		st.generate_normals()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.95
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(mat)
		mi.mesh = st.commit()
		mi.name = "Deck" if st == deck else "Rock"
		root.add_child(mi)
	_barrier(road, root, open, kept, from - BARRIER_LEAD, to)

## A striped barrier on the line between the open lanes and the kept ones,
## from BARRIER_LEAD metres before the gorge to its end: it reads from far
## off which lanes go on. Drawn only (the lanes are the plan's business).
static func _barrier(road: Road, root: Node3D, open: Vector2, kept: Array[Vector2], from: float, to: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for span: Vector2 in kept:
		var x := span.x if span.x >= open.y - 0.01 else span.y
		var s := from
		var i := 0
		while s < to - 0.01:
			var s2 := minf(s + 2.0, to)
			var a := road.frame(s)
			var b := road.frame(s2)
			var c := STRIPE_A if i % 2 == 0 else STRIPE_B
			for side: float in [-0.2, 0.2]:
				_quad(PackedVector3Array(), st, [a * Vector3(x + side, 0.0, 0), b * Vector3(x + side, 0.0, 0), b * Vector3(x + side, 1.0, 0), a * Vector3(x + side, 1.0, 0)], c)
			_quad(PackedVector3Array(), st, [a * Vector3(x - 0.2, 1.0, 0), b * Vector3(x - 0.2, 1.0, 0), b * Vector3(x + 0.2, 1.0, 0), a * Vector3(x + 0.2, 1.0, 0)], c)
			s = s2
			i += 1
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission = STRIPE_A * 0.25
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "Barrier"
	mi.mesh = st.commit()
	root.add_child(mi)

static func _quad(faces: PackedVector3Array, st: SurfaceTool, q: Array, c: Color) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		faces.append(q[i])
		st.set_color(c)
		st.add_vertex(q[i])
