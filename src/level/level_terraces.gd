## Terraces: roads stacked down a canyon wall beside the main road, all
## running the same way (World 2, level 2-7 Terraces; the level design notes, 
## traffic-abuser-levels/w2-dry-run.md). A terrace is an upper road
## (LevelUpper) that runs straight in and out instead of swinging, so the plan,
## the validator, the map and the bot keep one ruler: every vehicle, hazard and
## coin on any terrace is placed by its distance along the main road, and
## terraces on one side stack outward (LevelDef.offset_in numbers their lanes
## on from the road inside them).
##
## What this file adds to an upper road:
##  - the rock step: under each terrace, from the paved edge of the road inside
##    it to its own outer edge, deadly sandstone up to just under its deck, and
##    a cliff beyond the outermost one. Falling between terraces kills on the
##    rock where you land, never far below (the kill height is local);
##  - ends (`end`): with `land` below 0 the terrace breaks off. Its traffic
##    drives off the end, falls onto a rock shelf at the height of the road
##    inside it (behind a crash barrier on the shelf's inner edge) and is a
##    wreck there: the pour. With `land` 0 or more the deck ends and the road
##    goes on `land` metres above the main road after DROP_RUN metres (an
##    apron): its traffic drives off, falls level and lands on its wheels and
##    drives on, a rider pressed onto the roof: the ride down. The plan flies
##    it (a fall from rest at the vehicles' gravity, measured from the moment
##    its middle passes the end); the game lets the physics fly it and holds
##    its attitude and landing with LevelFlight;
##  - lane exits into a tunnel (road.terrace_exits): one lane of a terrace
##    leaves at `at`: its vehicles are off the road from there and gone
##    `length` metres on, and a rider carried in has taken a `cause`;
##  - tunnels (road.tunnels): a rock roof over some lanes of any road.
## And for the climb back up (LevelClimb): the dump trucks whose lane is next
## to a higher terrace and that kick light an amber roof lamp (`light_climb`)
## LAMP_LEAD metres before their first kick line.
class_name LevelTerraces
extends Node3D

## Metres of road over which a riding end drops to its apron (no surface there).
const DROP_RUN := 4.0
## Metres of rock shelf past a pour end before its face.
const SHELF := 100.0
const BARRIER := 2.0
## The rock is laid in pieces this long along the main road.
const WALL := 0.4            # a tunnel's side wall
const PIECE := 10.0
## The rock top stays this far under a terrace's surface (under its deck slab).
const UNDER_DECK := 0.55
## The cliff beyond the outermost terrace: this wide and this high above it.
const CLIFF_WIDTH := 6.0
const CLIFF_HEIGHT := 24.0
## A climbing dump's roof lamp is lit from this far before its first kick line.
const LAMP_LEAD := 60.0
## Vehicles this close to an end stay on their wheels (not on rails): the physics flies them.
const NEAR_END := 80.0
const ROCK := Color(0.66, 0.36, 0.24)
const ROCK_DARK := Color(0.42, 0.22, 0.15)
const AMBER := Color(1.0, 0.62, 0.08)

var run: LevelRun
var _flight: LevelFlight
var _climbing := {}          # flow id -> the distance its roof lamp lights from

# ---- level data -------------------------------------------------------------------

## Append an entry to one of the road's terrace lists (the builder's words).
static func add(road: Dictionary, list: String, entry: Dictionary) -> void:
	if not road.has(list):
		road[list] = []
	(road[list] as Array).append(entry)

static func is_terrace(u: Dictionary) -> bool:
	return bool(u.get("terrace", false))

## The road.upper entry of an upper road by id ({} when none).
static func spec_of(def: LevelDef, upper_id: String) -> Dictionary:
	for u: Dictionary in def.data.road.get("upper", []):
		if String(u.id) == upper_id:
			return u
	return {}

## The height above the main road of the road inside terrace `u` (the main
## road's 0, or the terrace it stacks on) at s.
static func inner_height(def: LevelDef, u: Dictionary, s: float) -> float:
	var prev := {}
	for o: Dictionary in def.uppers_on(String(u.side)):
		if String(o.id) == String(u.id):
			break
		prev = o
	return 0.0 if prev.is_empty() else def.upper_road(String(prev.id)).height(s)

## The cause of leaving by an exit or a terrace's lane exit ("exit" when it names none).
static func exit_cause(def: LevelDef, exit_id: String) -> String:
	var e := def.find_road("exits", exit_id)
	if e.is_empty():
		for x: Dictionary in def.data.road.get("terrace_exits", []):
			if String(x.id) == exit_id:
				e = x
	return String(e.get("cause", "exit"))

## Where a plan vehicle's lane leaves into a tunnel (INF when it does not).
static func lane_exit_at(def: LevelDef, pv: Dictionary) -> float:
	var at := INF
	for x: Dictionary in def.data.road.get("terrace_exits", []):
		if not pv.is_empty() and int(x.lane) == int(pv.get("home", -999)):
			at = minf(at, float(x.at))
	return at

## Stretches of an upper road's own line without a surface (Road.setup gaps):
## past a pour end, and the drop of a riding end.
static func surface_gaps(u: Dictionary, geo: LevelUpper) -> Array:
	if not is_terrace(u) or not u.has("end"):
		return []
	var at := float(u.end.at)
	if float(u.end.land) < 0.0:
		return [[geo.upper_s(at), geo.path.length + 400.0]]
	return [[geo.upper_s(at), geo.upper_s(at + DROP_RUN) + 1.0]]

## True for a plan vehicle near a terrace's end: it keeps its wheels (the
## physics flies it off the end), never rails.
static func near_end(def: LevelDef, v: Dictionary) -> bool:
	if not v.has("up"):
		return false
	var u := spec_of(def, String(v.up))
	return u.has("end") and absf(float(v.s) - float(u.end.at)) < NEAR_END

# ---- the plan ---------------------------------------------------------------------

## LevelSim._on_upper, after it has set a vehicle's height on its upper road:
## the end of a terrace and the lane exits.
static func on_upper(sim: LevelSim, v: Dictionary, geo: LevelUpper) -> void:
	var u := spec_of(sim.plan.def, String(v.up))
	if not is_terrace(u):
		return
	var s := float(v.s)
	if u.has("end") and s >= float(u.end.at):
		var at := float(u.end.at)
		if float(u.end.land) < 0.0:
			# Off the end of a broken terrace: onto the shelf, a wreck.
			v.y = inner_height(sim.plan.def, u, at)
			v.vy = 0.0
			v.off = true
			v.pour = true
			sim._wreck(v, "drove off the end of the %s road" % u.id)
		else:
			# Off the deck: a fall from rest onto the apron below, at its own speed along.
			var h := float(u.heights[0][1])
			var t := (s - at) / maxf(float(v.v), 1.0)
			var y := h - 0.5 * LevelSim.VEHICLE_GRAVITY * t * t
			if y > float(u.end.land):
				v.y = y
				v.vy = -LevelSim.VEHICLE_GRAVITY * t
				v.air = true
				if not v.has("ride_down"):
					v.ride_down = true
					sim.log.append({"t": sim.time, "what": "launch", "id": v.id, "why": "off the end of the %s road" % u.id})
			else:
				v.y = float(u.end.land)
				v.vy = 0.0
				if v.has("air"):
					v.erase("air")
					sim.log.append({"t": sim.time, "what": "landed", "id": v.id, "why": "on the %s road's apron" % u.id})
	lane_exits(sim, v)

## A main-road vehicle (LevelSim, each step): a lane into a tunnel (2-7's
## quarry bore in T3's L1, where the climbing dumps leave before the pile).
static func on_main(sim: LevelSim, v: Dictionary) -> void:
	if not (sim.plan.def.data.road.get("terrace_exits", []) as Array).is_empty():
		lane_exits(sim, v)

## A vehicle in a lane that leaves into a tunnel: off the road at the mouth,
## gone `length` metres in (behind the bore's closed back wall).
static func lane_exits(sim: LevelSim, v: Dictionary) -> void:
	var s := float(v.s)
	for x: Dictionary in sim.plan.def.data.road.get("terrace_exits", []):
		if int(x.lane) != int(v.home) or s < float(x.at):
			continue
		v.off = true
		v.leaving = String(x.id)
		if s >= float(x.at) + float(x.length):
			v.gone = "left by the tunnel %s" % x.id

# ---- the game ---------------------------------------------------------------------

## Build the terraces' rock, shelves, barriers and tunnels under `parent` and
## the node that flies vehicles off riding ends and lights climbing dumps
## (added to the run). Null on a level without terraces or tunnels.
static func build(p_run: LevelRun, parent: Node3D) -> LevelTerraces:
	var def := p_run.def
	var any := not (def.data.road.get("tunnels", []) as Array).is_empty()
	for u: Dictionary in def.data.road.get("upper", []):
		any = any or is_terrace(u)
	if not any:
		return null
	var t := LevelTerraces.new()
	t.name = "Terraces"
	t.run = p_run
	p_run.add_child(t)
	t._flight = LevelFlight.new()
	t._flight.run = p_run
	t.add_child(t._flight)
	for side: String in ["left", "right"]:
		t._rock(parent, side)
	for tn: Dictionary in def.data.road.get("tunnels", []):
		t._tunnel(parent, tn)
	t._find_climbers()
	return t

func _physics_process(dt: float) -> void:
	_fly(dt)
	_pour()
	_lamps()

## A truck driving to a broken end does not brake for the wrecks on the shelf
## below it: they are off its road.
func _pour() -> void:
	for uid: String in run.uppers:
		var u := spec_of(run.def, uid)
		if not u.has("end") or float(u.end.land) >= 0.0 or run.uppers[uid].traffic == null:
			continue
		var lip := (run.uppers[uid].geo as LevelUpper).upper_s(float(u.end.at))
		for v: Vehicle in (run.uppers[uid].traffic as Traffic).vehicles:
			if is_instance_valid(v) and v.leader != null and is_instance_valid(v.leader) and v.leader.s > lip and v.leader.is_wreck:
				v.leader = null

## Vehicles in the air off a riding end: LevelFlight's attitude and landing.
func _fly(dt: float) -> void:
	for uid: String in run.uppers:
		var u := spec_of(run.def, uid)
		if not u.has("end") or float(u.end.land) < 0.0 or run.uppers[uid].traffic == null:
			continue
		var geo: LevelUpper = run.uppers[uid].geo
		var lip := geo.upper_s(float(u.end.at))
		var land := geo.upper_s(float(u.end.at) + DROP_RUN)
		for v: Vehicle in (run.uppers[uid].traffic as Traffic).vehicles:
			if not is_instance_valid(v) or v.is_wreck or v.on_rails or v.wheels_down >= 4:
				continue
			if v.s >= lip - 6.0 and v.s <= land + LevelFlight.APRON:
				_flight.hold(v, dt, land)

## The road's lateral span of a road's paved surface (main-road side metres): Vector2(left, right).
func _paved(lanes: Vector2i) -> Vector2:
	var w := LevelCatalog.LANE_WIDTH
	return Vector2(run.def.lane_offset(float(lanes.x)) - w * 0.5 - Road.SHOULDER, run.def.lane_offset(float(lanes.y)) + w * 0.5 + Road.SHOULDER)

## The rock under every terrace on one side, the shelves of its pour ends and
## the cliff beyond the outermost one.
func _rock(parent: Node3D, side: String) -> void:
	var list: Array = run.def.uppers_on(side).filter(func(u: Dictionary) -> bool: return is_terrace(u))
	if list.is_empty():
		return
	var sgn := -1.0 if side == "left" else 1.0
	var inner := run.road.left_edge() if sgn < 0.0 else run.road.right_edge()
	var from := run.plan.lo - 60.0
	var to := run.plan.path.length + 80.0
	for i in list.size():
		var u: Dictionary = list[i]
		var span := _paved(run.def.upper_lanes(u))
		var outer := span.x if sgn < 0.0 else span.y
		var body := _rock_body(parent, "Rock_" + String(u.id))
		var st := _surface()
		var geo := run.def.upper_road(String(u.id))
		var s := from
		while s < to:
			var mid := s + PIECE * 0.5
			var top := _rock_top(u, geo, mid)
			var lo := minf(inner, outer)
			var hi := maxf(inner, outer)
			_piece(body, st, mid, Vector2(lo, hi), -3.0, top, ROCK)
			if i == list.size() - 1 and bool(u.get("cliff", true)):
				# The cliff beyond the outermost terrace.
				var c0 := outer + sgn * CLIFF_WIDTH
				_piece(body, st, mid, Vector2(minf(outer, c0), maxf(outer, c0)), -3.0, geo.height(mid) + CLIFF_HEIGHT, ROCK_DARK)
			s += PIECE
		_finish(body, st)
		if u.has("end") and float(u.end.land) < 0.0:
			_barrier(parent, u, inner)
		inner = outer

## Height of the rock top under terrace `u` at s.
func _rock_top(u: Dictionary, geo: LevelUpper, s: float) -> float:
	if u.has("end"):
		var at := float(u.end.at)
		if float(u.end.land) < 0.0 and s > at:
			# The shelf the pour lands on: level with the road inside, then down at its face.
			return inner_height(run.def, u, at) if s < at + SHELF else -0.3
	var h := geo.height(s)
	return h - UNDER_DECK if h > UNDER_DECK + 0.3 else -0.3

## The crash barrier on a shelf's inner edge: the wrecks stay on the shelf.
func _barrier(parent: Node3D, u: Dictionary, inner: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Barrier_" + String(u.id)
	body.collision_layer = Layers.STATIC_SAFE
	body.collision_mask = 0
	parent.add_child(body)
	var st := _surface()
	var at := float(u.end.at)
	var base := inner_height(run.def, u, at)
	var x := inner - 0.25 * signf(inner)
	var s := at - 10.0
	while s < at + SHELF:
		_piece(body, st, s + PIECE * 0.5, Vector2(x - 0.25, x + 0.25), base - 0.3, base + BARRIER, Color(0.78, 0.76, 0.72))
		s += PIECE
	_finish(body, st)

## A tunnel: a rock roof over its lanes `clear` metres above their road, up
## to the road outside it, with a wall on each side; closed at its far end
## when a lane exit leaves into it.
func _tunnel(parent: Node3D, tn: Dictionary) -> void:
	var lanes: Array = (tn.lanes as Array).map(func(x: Variant) -> int: return int(x))
	lanes.sort()
	var w := LevelCatalog.LANE_WIDTH
	# The walls stand inside the tunnel's own lanes' lines, so traffic in the
	# lane beside it passes; at a road's paved edge they stand beyond it.
	var lo := run.def.lane_offset(float(lanes[0])) - w * 0.5 + WALL
	var hi := run.def.lane_offset(float(lanes[-1])) + w * 0.5 - WALL
	if run.def.upper_of(int(lanes[0])).is_empty() and int(lanes[0]) == 1:
		lo = run.road.left_edge() - 0.2 + WALL
	if run.def.upper_of(int(lanes[-1])).is_empty() and int(lanes[-1]) == run.def.lanes():
		hi = run.road.right_edge() + 0.2 - WALL
	var body := _rock_body(parent, "Tunnel_" + String(tn.id))
	var st := _surface()
	var from := float(tn.from)
	var to := float(tn.to)
	var closed := false
	for x: Dictionary in run.def.data.road.get("terrace_exits", []):
		closed = closed or (lanes.has(int(x.lane)) and float(x.at) >= from and float(x.at) <= to)
	var s := from
	while s < to - 0.01:
		var len := minf(PIECE, to - s)
		var mid := s + len * 0.5
		var base := run.def.lane_height(int(lanes[0]), mid)
		var clear := base + float(tn.clear)
		var roof := maxf(clear + 2.5, _outer_height(int(lanes[0]), mid) - UNDER_DECK)
		_piece(body, st, mid, Vector2(lo - WALL, hi + WALL), clear, roof, ROCK, len)
		_piece(body, st, mid, Vector2(lo - WALL, lo), base - 0.5, clear, ROCK_DARK, len)
		_piece(body, st, mid, Vector2(hi, hi + WALL), base - 0.5, clear, ROCK_DARK, len)
		s += len
	if closed:
		var base := run.def.lane_height(int(lanes[0]), to)
		_piece(body, st, to + 0.5, Vector2(lo - WALL, hi + WALL), base - 0.5, base + float(tn.clear), Color(0.05, 0.04, 0.04), 1.0)
	_finish(body, st)

## The height of the road outside lane `lane`'s road (the next terrace out), or 0.
func _outer_height(lane: int, s: float) -> float:
	var u := run.def.upper_of(lane)
	var side := "left" if lane < 1 else "right"
	var list := run.def.uppers_on(side)
	var i := -1 if u.is_empty() else list.find(u)
	if i + 1 < list.size():
		return run.def.upper_road(String(list[i + 1].id)).height(s)
	return 0.0

static func _rock_body(parent: Node3D, p_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = p_name
	body.collision_layer = Layers.DEADLY
	body.collision_mask = 0
	parent.add_child(body)
	return body

static func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

## One box of rock: `span` metres right of the main road's driving line,
## from `y0` to `y1` above it, centred `mid` along it, PIECE (or `len`) long.
func _piece(body: StaticBody3D, st: SurfaceTool, mid: float, span: Vector2, y0: float, y1: float, color: Color, len := PIECE) -> void:
	if y1 - y0 < 0.05 or span.y - span.x < 0.05:
		return
	var f := run.road.frame(mid)
	var size := Vector3(span.y - span.x, y1 - y0, len + 0.6)
	var centre := Vector3((span.x + span.y) * 0.5, (y0 + y1) * 0.5, 0.0)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = f * Transform3D(Basis(), centre)
	body.add_child(cs)
	var xf := f * Transform3D(Basis(), centre)
	var h := size * 0.5
	# Faces: +x, -x, +y, -y, +z, -z (the tone varies a little with height, a hint of strata).
	var faces := [
		[Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z)],
		[Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z)],
		[Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)],
		[Vector3(-h.x, -h.y, h.z), Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z)],
		[Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)],
		[Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)],
	]
	for fi in faces.size():
		var q: Array = faces[fi]
		var tone := color * (1.08 if fi == 2 else (0.92 if fi < 2 else 1.0))
		tone.a = 1.0
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_color(tone)
			st.add_vertex(xf * (q[k] as Vector3))

func _finish(body: StaticBody3D, st: SurfaceTool) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Look"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	body.add_child(mi)

# ---- climbing dumps ------------------------------------------------------------------

## The flows of kicking dump trucks in a main-road lane next to a terrace.
func _find_climbers() -> void:
	for f: Dictionary in run.def.data.flows:
		var first := INF
		for b: Dictionary in f.behaviours:
			if String(b.type) == "kick":
				for l: Variant in b.lines:
					first = minf(first, float(l))
		if first == INF or not LevelClimb.below_terrace(run.def, int(f.lane)):
			continue
		_climbing[String(f.id)] = first - LevelTuning.along(LAMP_LEAD)

## Light the roof lamp of each climbing dump from its distance on.
func _lamps() -> void:
	if _climbing.is_empty() or run.traffic == null:
		return
	for v: Vehicle in run.traffic.vehicles:
		if not is_instance_valid(v) or v.has_meta("climb_lamp") or not v.has_meta("plan_id"):
			continue
		var flow := String(v.get_meta("plan_id")).get_slice("#", 0)
		if not _climbing.has(flow) or v.s < float(_climbing[flow]):
			continue
		v.set_meta("climb_lamp", true)
		var lamp := v.find_child("light_climb", true, false) as Node3D
		if lamp == null:
			lamp = Node3D.new()
			lamp.name = "light_climb"
			# On the cab roof's front: an amber up-arrow lamp, seen from behind and from above.
			Hazard.box(lamp, Vector3(0.5, 0.9, 0.12), Vector3(0.0, 0.45, 0.0), Hazard.flat_material(AMBER, 3.0))
			Hazard.box(lamp, Vector3(1.1, 0.35, 0.12), Vector3(0.0, 0.9, 0.0), Hazard.flat_material(AMBER, 3.0))
			lamp.position = Vector3(0.0, 3.15, -3.0)
			v.add_child(lamp)
		lamp.visible = true
