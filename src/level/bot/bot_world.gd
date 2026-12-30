## What the level bot sees on one physics tick, read from the game and never
## changed: the runner, the physical vehicles near it with every spot a runner
## can stand on (in road coordinates, moving with the vehicle), what the
## traffic plan says each vehicle will do (leave by an exit, wreck), and the
## level's roof-sweeping hazards with their clearance and timing.
##
## Road coordinates: a Vector2 is (metres along the road, metres right of its
## centre line); heights are world heights, so a climbing road needs nothing
## special. Velocities are along and across the road at that place.
class_name BotWorld
extends RefCounted

const RANGE_BEHIND := 35.0
const RANGE_AHEAD := 60.0
const BEAM_DEPTH := 0.6                   # a low gantry's beam, along the road (design: hazard kit)
const LANE_HALF := LevelCatalog.LANE_WIDTH * 0.5
const SHOULDER := 1.2

var game: Game
var run: LevelRun
var road: Road
var dt := 1.0 / 120.0

## The runner: p (Vector2), y, v (Vector2), vy, frame (Vector2: velocity of
## the surface stood on or last left), h (v - frame), top, cap, on_ground,
## car (the entry stood on, or {}), spot (index), heading.
var me := {}
## Nearby vehicles: id, body, kind, shapes, s, d, vel (Vector2), vy, half,
## wreck, leaving, exit_at, spots [{a0, a1, b0, b1, sc, yc, slope, vy, vel, top, i, id}].
var cars: Array = []
var by_id := {}
## What an entry in `cars` holds when the place that built it has no reading
## of its own (a cross body, a hazard's top or body): refresh() fills these in
## for every entry, so each one has the same shape whoever made it.
const CAR_DEFAULTS := {"wreck": false, "leaving": false, "exit_at": INF, "fixture": false,
	"go_in": INF, "go_accel": 3.0, "doom_in": INF, "caution": false, "flying": false, "changing": false,
	"short_at": INF, "stops_at": INF, "up": ""}
## Metres before an exit at which the vehicles taking it begin to move out.
const EXIT_LEAD := 120.0

## The level's coins still in the world near the runner (read only when
## `want_coins`): s, d (road coordinates), y (world height).
var coins: Array = []
var want_coins := false
var coin_skip := {}               # coin id -> true: tried and not taken; not looked at again this attempt
## Playing for pickups (LevelBot.pickups): while the one slot is empty, the
## level's pickups still in the world join `coins` (with "pickup": its kind),
## so a roof that carries the runner to one is worth going to and the runner
## stands in line with it, as for a coin fixed over the road.
var want_pickups := false
const COIN_BEHIND := 20.0
const COIN_AHEAD := 220.0

## Roof sweeps: id, h (the plan entry), s, lo, hi, clearance, road_y, depth
## (metres along the road), top (the height above which a runner is over it,
## not under it: INF for a beam, the roof of a fixed structure), deep (too
## long to slide under), fixed.
var beams: Array = []
## Things that come down on a lane and kill what is under them (a falling
## container), from the plan: id, h (the plan entry), a0, a1 (its footprint
## along the road), lo, hi, warn, stays (the lane behind it stays shut once it
## has been fired). `drops` below is the same containers as the game shows them
## this tick, for fire_risk; this list also knows a lane that stays shut.
var lane_drops: Array = []
## A vehicle pitched more than this (radians) has its spots read tilted.
const PITCHED := 0.05
## A drop is deadly to a runner under it from this long before it lands.
const ARM_LATE := 0.3              # seconds a flight may be later under a timed arm than predicted
const ARM_EARLY := 0.15            # and earlier
const DROP_LEAD := 0.8
## Metres a flight's feet keep above a fixed top it passes over and does not land on (flight_hits_cars).
const OVER_FIXED := 0.3
## Signals that let queues go (booth lamps): id, h (the plan entry), s (the stop line).
var signals: Array = []
## Walls that end lanes (lane_block hazards: a roadblock, a rubble wall): id, s (its face), lanes.
var walls: Array = []
## Fixed boxes of the level (boards, platforms, deadly boxes): id, a0, a1, lo, hi, y0, y1.
var blocks: Array = []
var _own_blocks := 0               # how many of them are the level's own: the first ones
var _scenery := 0                  # the scenery build the others were read from (its instance id)
var _scenery_check := 0
## Fixed tops a runner can stand on (a roadblock's top): entries like `cars`
## that stand still, with one spot each; `ground` is the body stood on there.
## They are in `cars` on every tick, so a flight lands on them, takes off
## from them and is stopped by their sides like a vehicle's.
var statics: Array = []

## Fire the runner can read (see _read_fire): fuel tankers whose lamps strobe
## {id, p (Vector2), vel, t (seconds until it blows)}, fire fronts {id, s (its
## line), v, depth}, and falling containers that hang or fall {id, a0, a1, lo, hi, t}.
var strobes: Array = []
var fronts: Array = []
var drops: Array = []
## A blast's throw reaches this far (LevelCatalog.BLAST), and a metre for luck.
const BLAST_CLEAR := 16.0

var _plan_index := {}
var _exit_cache := {}
var _flows := {}
var _exits := {}

func _init(p_game: Game) -> void:
	game = p_game
	run = game.course as LevelRun
	road = game.road
	dt = Engine.time_scale / float(Engine.physics_ticks_per_second)
	BotJump.wind = LevelWind.bot_callable(run)        # gust bands: the drift of a planned flight (level_wind.gd)
	for f: Dictionary in run.plan.flows:
		_flows[String(f.id)] = f
	for e: Dictionary in run.def.data.road.exits:
		_exits[String(e.id)] = e
	for h: Dictionary in run.plan.hazards:
		var kit: Dictionary = LevelCatalog.HAZARDS[String(h.type)]
		if String(kit.effect) == "lane_kill":
			var reach := float(h.params.get("length", (kit.params as Dictionary).get("length", 6.0))) * 0.5
			for l: Variant in h.lanes:
				var mid := run.plan.lane_offset(float(l))
				lane_drops.append({"id": String(h.id), "h": h, "a0": float(h.at) - reach, "a1": float(h.at) + reach, "lo": mid - LANE_HALF,
					"hi": mid + LANE_HALF, "warn": float(h.warn), "stays": float(h.params.get("stays", 0.0)) > 0.0})
		if String(h.type) == "booth_lamps":
			signals.append({"id": String(h.id), "h": h, "s": float(h.at)})
		if String(kit.effect) == "lane_block":
			walls.append({"id": String(h.id), "s": float(h.at), "lanes": h.lanes})
		if String(kit.effect) != "roof_sweep":
			continue
		var lanes: Array = h.lanes
		var lo := INF
		var hi := -INF
		for l: Variant in lanes:
			var off := run.plan.lane_offset(float(l))
			lo = minf(lo, off - LANE_HALF - (SHOULDER if int(l) == 1 else 0.0))
			hi = maxf(hi, off + LANE_HALF + (SHOULDER if int(l) == run.plan.lanes else 0.0))
		var at := float(h.at)
		# A beam over an upper road's lanes hangs above that road's deck.
		var deck := run.def.lane_height(int(lanes[0]), at) if not lanes.is_empty() else 0.0
		beams.append({"id": String(h.id), "h": h, "s": at, "lo": lo, "hi": hi, "road_y": road.path.point(at).y + deck,
			"clearance": float(h.params.get("clearance", kit.params.clearance)),
			"depth": BEAM_DEPTH, "top": INF, "deep": false,
			# A fixed beam is solid whatever its state (the state only says whether it throws).
			"fixed": not bool(kit.timed)})
	# A fixed structure over the road (a toll canopy) is a beam as deep as it is
	# long: nothing rides under it standing, and a slide does not last that far.
	for pv: Dictionary in (run.sim.vehicles if run.sim != null else []):
		if not pv.has("fixture"):
			continue
		var spec: Dictionary = LevelCatalog.VEHICLES[String(pv.kind)]
		if float(spec.top) <= 0.0:
			continue          # below the road (a ledge in a gorge): no beam over anything
		var road_y := road.path.point(float(pv.s)).y
		beams.append({"id": String(pv.id).get_slice("#", 0), "h": {}, "s": float(pv.s), "lo": float(pv.side) - float(spec.width) * 0.5,
			"hi": float(pv.side) + float(spec.width) * 0.5, "road_y": road_y, "clearance": float(spec.get("skirt", spec.get("under", 0.0))),
			"depth": float(spec.length), "top": road_y + float(spec.top), "deep": true, "fixed": true})
	LevelAbove.bot_beams(self)       # lasers: beams the duck rules know, and the hop rule's (hazards/above.gd)
	_add_blocks()
	_add_statics()

## Hazards that say where their top is (Hazard.top(): a0, a1, b0, b1 in road
## coordinates, y above the road) become standing spots.
func _add_statics() -> void:
	if run.hazards == null:
		return
	for h: Dictionary in run.plan.hazards:
		var node: Node3D = run.hazards.call("hazard", String(h.id))
		if node == null or not node.has_method("top"):
			continue
		var t: Dictionary = node.call("top")
		var y := road.path.point(float(h.at)).y + float(t.y)
		var id := "hz:%s" % String(h.id)
		var sc := (float(t.a0) + float(t.a1)) * 0.5
		var dc := (float(t.b0) + float(t.b1)) * 0.5
		var ha := (float(t.a1) - float(t.a0)) * 0.5
		# A wide top is one spot per lane's width, each walkable from the others:
		# a jump aims at the part in front of it, not at the middle of the road.
		var parts := maxi(roundi((float(t.b1) - float(t.b0)) / Road.LANE_WIDTH), 1)
		var wide := (float(t.b1) - float(t.b0)) / float(parts)
		var all: Array = range(parts)
		var car := {"id": id, "body": null, "kind": String(h.type), "static": true, "ground": node,
			"shapes": {"spots": [], "reach": []},
			"s": sc, "d": dc, "vel": Vector2.ZERO, "vy": 0.0, "half": ha, "wreck": false, "leaving": false,
			"exit_at": INF, "doom_in": INF, "caution": false, "flying": false, "changing": false, "short_at": INF, "spots": [],
			# A fixed platform, like a level's fixture (LevelFixture): nothing to ride, never under a roof.
			"fixture": true, "go_in": INF, "go_accel": 3.0}
		for i in parts:
			var b0 := float(t.b0) + wide * float(i)
			var part := "top" if parts == 1 else "top%d" % (i + 1)
			car.shapes.spots.append({"name": part, "x0": b0 - dc, "x1": b0 + wide - dc, "z0": -ha, "z1": ha, "y0": y, "y1": y})
			car.shapes.reach.append(all)
			car.spots.append({"id": id, "i": i, "name": part, "a0": float(t.a0), "a1": float(t.a1), "b0": b0, "b1": b0 + wide,
				"sc": sc, "yc": y, "slope": 0.0, "vy": 0.0, "vel": Vector2.ZERO, "top": y})
		statics.append(car)

func _add_blocks() -> void:
	# A rubble wall's deadly rock: nothing to fly into.
	if run.hazards != null:
		for h: Dictionary in run.plan.hazards:
			var node: Node3D = run.hazards.call("hazard", String(h.id))
			if node == null or String(h.type) != "rubble_wall":
				continue
			var base := road.path.point(float(h.at)).y
			for bx: AABB in (node as Hazard).kill_boxes():
				blocks.append({"id": String(h.id), "a0": bx.position.z, "a1": bx.end.z, "lo": bx.position.x, "hi": bx.end.x,
					"y0": base + bx.position.y, "y1": base + bx.end.y})
	for pr: Dictionary in run.def.data.props:
		var size: Array = pr.size
		var at := float(pr.at)
		if pr.type == "sign":
			var beam := run.get_node_or_null("Statics/Block_%d" % roundi(at)) as StaticBody3D
			if beam != null and beam.collision_layer == 0:
				continue  # _read_scenery adds the gantry that replaced it.
		var y0 := road.path.point(at).y + float(pr.height)
		blocks.append({"id": String(pr.id), "a0": at - float(size[2]) * 0.5, "a1": at + float(size[2]) * 0.5,
			"lo": float(pr.side) - float(size[0]) * 0.5, "hi": float(pr.side) + float(size[0]) * 0.5,
			"y0": y0, "y1": y0 + float(size[1])})
	_own_blocks = blocks.size()

## The look's sign gantries (src/look places one over the road every few
## hundred metres and one at every board) are solid and stand where a high
## jump goes: their boxes over the lanes are fixed boxes like the level's own.
## Read from the scenery the run carries (the node with solid_boxes(), when
## there is one), again when a restart or a change of quality has rebuilt it.
func _read_scenery() -> void:
	var built: Node = null
	for n: Node in run.get_children():
		if n.has_method("solid_boxes"):
			built = n
	var id := built.get_instance_id() if built != null else 0
	if id == _scenery:
		return
	_scenery = id
	blocks.resize(_own_blocks)
	if built == null:
		return
	var half := float(run.plan.lanes) * Road.LANE_WIDTH * 0.5 + Player.RADIUS
	for e: Dictionary in built.call("solid_boxes"):
		if not String(e.piece).begins_with("gantry"):
			continue
		var xf: Transform3D = e.xform
		var box: AABB = e.box
		var at := road.track_s(xf * box.get_center(), float(e.s))
		var origin := road.path.point(at)
		var fwd := road.path.forward(at)
		var right := road.path.right(at)
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for k in 8:
			var d := xf * box.get_endpoint(k) - origin
			var q := Vector3(d.dot(fwd), d.y, d.dot(right))
			lo = lo.min(q)
			hi = hi.max(q)
		if hi.z < -half or lo.z > half:
			continue            # a post beside the road
		blocks.append({"id": "the %s at %d m" % [e.piece, roundi(at)], "a0": at + lo.x, "a1": at + hi.x, "lo": lo.z, "hi": hi.z,
			"y0": origin.y + lo.y, "y1": origin.y + hi.y})

## Read the game as it is now.
func refresh() -> void:
	_scenery_check -= 1
	if _scenery_check <= 0:
		_scenery_check = 30
		_read_scenery()
	var player := game.player
	var s := game.player_s
	var fwd := road.path.forward(s)
	var right := road.path.right(s)
	var pos := player.global_position
	var v := player.linear_velocity
	var frame_w := player.ground_velocity if player.on_ground else player.air_frame
	var vel := Vector2(v.dot(fwd), v.dot(right))
	var frame := Vector2(frame_w.dot(fwd), frame_w.dot(right))
	var h := vel - frame
	me = {"p": Vector2(s, road.side_at(pos, s)), "y": pos.y, "v": vel, "vy": v.y, "frame": frame, "h": h,
		"top": player.top_speed(), "cap": maxf(h.length(), player.top_speed()), "on_ground": player.on_ground,
		"heading": road.path.heading(s), "fwd": fwd, "right": right, "car": {}, "spot": -1}
	_plan_index.clear()
	for pv: Dictionary in run.sim.vehicles:
		_plan_index[String(pv.id)] = pv
	cars.clear()
	by_id.clear()
	for id: String in run.bodies.keys():
		var body := run.body_of(id)
		if body == null:
			continue
		var at_s := run.place_of(body).x
		if at_s < s - RANGE_BEHIND or at_s > s + RANGE_AHEAD:
			continue
		_add_car(id, body)
	coins.clear()
	if want_coins and run.coins != null:
		for c: Dictionary in run.def.data.coins:
			var cid := String(c.id)
			if not run.coins.places.has(cid) or coin_skip.has(cid):
				continue
			var at: Vector3 = run.coins.places[cid]
			if absf(at.x - pos.x) + absf(at.z - pos.z) > COIN_AHEAD * 1.5:
				continue
			var cs := road.track_s(at, s)
			if cs > s - COIN_BEHIND and cs < s + COIN_AHEAD:
				coins.append({"id": cid, "s": cs, "d": road.side_at(at, cs), "y": at.y,
					"car": "%s#%d" % [c.flow, int(c.index)] if c.has("flow") else ""})
	if want_pickups and game.collectibles != null and game.abilities != null and game.abilities.pickup == "":
		for pid: String in game.collectibles.pickups:
			var item := game.collectibles.pickups[pid] as Collectible
			if not item.present or game.collectibles.pickups_held.has(pid):
				continue
			var at := item.global_position
			var ps := road.track_s(at, s)
			if ps > s - COIN_BEHIND and ps < s + COIN_AHEAD:
				coins.append({"id": "pickup:" + pid, "s": ps, "d": road.side_at(at, ps), "y": at.y, "car": "", "pickup": item.kind})
	for st: Dictionary in statics:
		if float(st.s) + float(st.half) < s - RANGE_BEHIND or float(st.s) - float(st.half) > s + RANGE_AHEAD:
			continue
		cars.append(st)
		by_id[String(st.id)] = st
		# Standing on it: the body underfoot is one of the hazard's own.
		var g := player.ground as Node
		if player.on_ground and g != null and is_instance_valid(g) and (g == st.ground or (st.ground as Node).is_ancestor_of(g)):
			me.car = st
			var first: Dictionary = st.spots[0]
			me.spot = clampi(int(((me.p as Vector2).y - float(first.b0)) / (float(first.b1) - float(first.b0))), 0, (st.spots as Array).size() - 1)
	LevelRoadHazards.bot_cars(self)       # the road hazards' bodies: obstacles, never landings (hazards/road_hazards.gd)
	# The vehicle underfoot, even when the plan has let go of it (it is leaving the level).
	var under := player.ground as Vehicle if is_instance_valid(player.ground) else null
	if under is DumpBed:
		under = (under as DumpBed).truck       # a dump truck's bed is part of its truck
	if under != null and is_instance_valid(under):
		var uid := String(under.get_meta("plan_id", "?%d" % under.get_instance_id()))
		if not by_id.has(uid):
			_add_car(uid, under)
		me.car = by_id[uid]
		var local := under.global_transform.affine_inverse() * pos
		me.spot = BotShapes.spot_under((by_id[uid] as Dictionary).shapes, local)
	for c: Dictionary in cars:
		c.merge(CAR_DEFAULTS)       # adds only the keys its builder left out (every value is plain)
	_read_fire()

## What burns or is about to: every physical fuel tanker whose lamps strobe
## (its body carries the time it blows at), every fire front with its line and
## speed, and every container hanging over the road with its footprint. All
## of it is on show in the game: lamps, the wall of fire, the lit footprint.
func _read_fire() -> void:
	strobes.clear()
	fronts.clear()
	drops.clear()
	for id: String in run.bodies.keys():
		var body := run.body_of(id)
		if body == null or not body.has_meta("fuse_t"):
			continue
		var place := run.place_of(body)
		var lv := body.linear_velocity
		strobes.append({"id": id, "p": place, "vel": Vector2(lv.dot(road.path.forward(place.x)), lv.dot(road.path.right(place.x))),
			"t": float(body.get_meta("fuse_t")) - run.clock})
	if run.hazards == null:
		return
	for hz: Variant in run.hazards.get("list"):
		var node := hz as Hazard
		if node == null:
			continue
		if node.type == "fire_front":
			var line := float(node.get("line_s"))
			if not is_nan(line):
				fronts.append({"id": node.id, "s": line, "v": float(node.call("speed")), "depth": float(node.get("depth"))})
		elif node.type == "falling_container" and node.warning:
			var until := INF
			for w: Array in node.windows(run.clock):
				if float(w[0]) > run.clock - 0.05:
					until = minf(until, float(w[0]) - run.clock)
			for box: AABB in node.kill_boxes():
				drops.append({"id": node.id, "a0": box.position.z, "a1": box.end.z, "lo": box.position.x, "hi": box.end.x, "t": maxf(until, 0.0)})
		elif node.has_method("bot_drops"):
			drops.append_array(node.call("bot_drops"))        # boulders: where each will land and when
	LevelAbove.bot_drops(self)       # a drop's footprint, the ball's next pass over each lane (hazards/above.gd)

## Why a vehicle is no place to be `t` seconds from now and for `stay` seconds
## after ("" when fire does not threaten it): a strobing tanker's blast will
## reach it, the fire front will, or a container will land on it.
func fire_risk(c: Dictionary, t: float, stay: float) -> String:
	var speed := (c.vel as Vector2).x
	var half := float(c.half)
	for k: Dictionary in strobes:
		var tb := float(k.t)
		if tb > t + stay or String(k.id) == String(c.id) and tb < 0.0:
			continue
		if String(k.id) == String(c.id):
			return "it blows in %.1f s" % tb
		# Where both are when it blows: the blast's centre against the vehicle's body.
		var u := maxf(tb, 0.0)
		var centre: Vector2 = (k.p as Vector2) + (k.vel as Vector2) * u
		var at := Vector2(float(c.s) + speed * u, float(c.d))
		var d := Vector2(maxf(absf(centre.x - at.x) - half, 0.0), maxf(absf(centre.y - at.y) - 1.3, 0.0)).length()
		if d <= BLAST_CLEAR:
			return "the blast of %s in %.1f s reaches it" % [k.id, tb]
	for f: Dictionary in fronts:
		var closing := float(f.v) - speed
		if closing <= 0.0:
			continue
		var reached := (float(c.s) - half - float(f.s)) / closing
		if reached < t + stay:
			return "the fire reaches it in %.1f s" % reached
	for dr: Dictionary in drops:
		if float(c.d) < float(dr.lo) - 1.3 or float(c.d) > float(dr.hi) + 1.3 or float(dr.t) > t + stay:
			continue
		var at := float(c.s) + speed * float(dr.t)
		if at + half > float(dr.a0) - 2.0 and at - half < float(dr.a1) + 2.0:
			return "%s %s %s in %.1f s" % [dr.get("what", "the container"), dr.id, dr.get("does", "lands on it"), float(dr.t)]
	return ""

## Is this vehicle going over a kicker's gap and making it (from the kicker's
## foot until 40 m past where the landing road starts, not a wreck, and the
## plan does not see it fall)? The bot stands over its middle (LevelBot._ground).
func in_flight(c: Dictionary) -> bool:
	if bool(c.get("wreck", false)) or float(c.get("doom_in", INF)) < INF:
		return false
	for k: Dictionary in run.def.data.road.get("kickers", []):
		if LevelKickers.covers(k, run.def.lane_at(float(c.d))) and float(c.s) > float(k.at) - float(k.length) - 20.0 \
				and float(c.s) < float(LevelKickers.landing(run.def, run.plan.path, k).at) + 40.0:
			return true
	return false

func _add_car(id: String, body: Vehicle) -> void:
	if BotCross.add_car(self, id, body): return       # a cross body: its tops turned, its motion across (bot_cross.gd)
	# Its place on the main road's ruler (a body on an upper road has its own road's numbers).
	var place := run.place_of(body)
	var fwd := road.path.forward(place.x)
	var right := road.path.right(place.x)
	var lv := body.linear_velocity
	var pv: Dictionary = _plan_index.get(id, {})
	var bed := DumpBed.of(body)
	# The body's kind is its model's name; one whose model is named apart from its catalog
	# kind (the double_trailer's "double") is looked up by the kind the plan gave it.
	var kind := String(body.kind) if LevelCatalog.VEHICLES.has(String(body.kind)) else String(body.get_meta("plan_kind", body.kind))
	var car := {"id": id, "body": body, "kind": kind, "shapes": _dump_shapes(bed) if bed != null else BotShapes.of(body), "s": place.x, "d": place.y,
		"vel": Vector2(lv.dot(fwd), lv.dot(right)), "vy": lv.y, "half": body.half_length,
		"wreck": body.is_wreck or bool(pv.get("wreck", false)),
		"leaving": body.has_meta("leaving") or pv.has("leaving") or pv.is_empty(),
		"exit_at": _exit_at(id, pv), "spots": [], "fixture": body.has_meta("fixture"),
		# A vehicle standing in a queue: seconds until its signal lets it go (INF: not soon, or never).
		"go_in": _go_in(pv, body), "go_accel": 3.0,
		# The level wrecks it at a known plan time; the lane behind it stops.
		"doom_in": minf((float(body.get_meta("doomed")) if body.has_meta("doomed") else float(pv.get("doom_t", INF))) - run.clock,
			LevelCollapse.fall_in(run.sim, pv, run.clock)),      # (or it falls: a collapse wave, short of a kicker's gap)
		"caution": body.has_meta("caution") or bool(pv.get("caution", false)),
		# Where the plan stands it still for good (a station it is driven to and parked at), and the road it is on.
		"stops_at": float(pv.station) if pv.has("station") else INF, "up": String(pv.get("up", ""))}
	# A wreck below the edge of a terrace is behind a crash barrier.
	# Keep its volume for collision checks, but never aim a jump at it.
	if pv.get("pour", false):
		car.below_edge = true
	_read_drops(car)
	LevelSlide.bot_read(car, pv, run.clock)       # a slider's roof leaves at its slide time (behaviours/slide_wide.gd)
	LevelHold.bot_read(car, pv, run)       # a roof's hold left, and when a signalled one is gone (behaviours/leave_after_hold.gd)
	LevelLift.bot_read(car, pv)       # a lift's last truck: gone at its fall, leaving once it falls (level_lift.gd)
	LevelSideways.bot_read(car, pv, run.clock)       # when its roof moves sideways (behaviours/sideways.gd)
	LevelRoadHazards.bot_read(car, pv, run.clock)       # a roof a shove moves sideways soon (hazards/road_hazards.gd)
	# Kickers (World 2): on a flight stretch it flies, not drives; and where the plan's flight says it falls short.
	var lane := run.def.lane_at(place.y)
	var kickers := not (run.def.data.road.get("kickers", []) as Array).is_empty()
	car.flying = LevelKickers.in_flight_stretch(run.def, road.path, place.x, lane)
	# On a level with kickers (World 2), speeding up on the plan (a speed zone before a gap): a
	# jump that counts on its speed now misses. (Elsewhere the bot copes with the changes it meets.)
	car.changing = kickers and float(pv.get("cruise", 0.0)) - float(pv.get("v", 0.0)) > 0.5 and not pv.has("fly")
	car.short_at = LevelKickers.falls_short_at(run.plan, pv, place.x, lane, maxf(float(pv.get("v", 0.0)), (car.vel as Vector2).x))
	LevelGorge.bot_car(run, pv, car)          # kickers: up one or flying is no place to land; one that falls short is left (level_gorge.gd)
	var xf := body.global_transform
	var o := xf.origin
	var list: Array = car.shapes.spots
	# Nose up or down (parked on a tilted leaf of road): its tops are read where they are.
	car.pitched = absf(xf.basis.z.y) > PITCHED and not body.is_wreck
	for i in list.size():
		var sp: Dictionary = list[i]
		var c := xf * Vector3((float(sp.x0) + float(sp.x1)) * 0.5, (float(sp.y0) + float(sp.y1)) * 0.5, (float(sp.z0) + float(sp.z1)) * 0.5)
		var rel := c - o
		if bool(car.pitched):
			var xm := (float(sp.x0) + float(sp.x1)) * 0.5
			var rear := xf * Vector3(xm, float(sp.y1), float(sp.z1))
			var nose := xf * Vector3(xm, float(sp.y0), float(sp.z0))
			var ar := place.x + (rear - o).dot(fwd)
			var an := place.x + (nose - o).dot(fwd)
			var pv3 := body.velocity_at(c)
			var hbp := (float(sp.x1) - float(sp.x0)) * 0.5
			var dcp := place.y + rel.dot(right)
			car.spots.append({"id": id, "i": i, "name": sp.name, "a0": minf(ar, an), "a1": maxf(ar, an), "b0": dcp - hbp, "b1": dcp + hbp,
				"sc": (ar + an) * 0.5, "yc": (rear.y + nose.y) * 0.5, "slope": (nose.y - rear.y) / maxf(an - ar, 0.001), "vy": pv3.y,
				"vel": Vector2(pv3.dot(fwd), pv3.dot(right)), "top": maxf(rear.y, nose.y), "pitched": true})
			continue
		var sc := place.x + rel.dot(fwd)
		var dc := place.y + rel.dot(right)
		var ha := (float(sp.z1) - float(sp.z0)) * 0.5
		var hb := (float(sp.x1) - float(sp.x0)) * 0.5
		var slope := (float(sp.y0) - float(sp.y1)) / maxf(float(sp.z1) - float(sp.z0), 0.001)
		var entry := {"id": id, "i": i, "name": sp.name, "a0": sc - ha, "a1": sc + ha, "b0": dc - hb, "b1": dc + hb,
			"sc": sc, "yc": c.y, "slope": slope, "vy": lv.y, "vel": car.vel,
			"top": c.y + absf(slope) * ha}
		if not bool(car.fixture):
			_roof_over(entry)
		if bed != null and String(sp.name) == "bed" and LevelDump.busy(bed._program(), run.clock, run.clock + BED_LOOKAHEAD):
			entry.hidden = true        # it is about to move (or moving): no place to land or to stay
		car.spots.append(entry)
	cars.append(car)
	by_id[id] = car

## What the level's drops (falling containers) mean for a vehicle: it is as
## good as wrecked from the moment one is coming down on it, and a lane a drop
## has shut stops behind it for good.
func _read_drops(car: Dictionary) -> void:
	for drop: Dictionary in lane_drops:
		if float(car.d) < float(drop.lo) or float(car.d) > float(drop.hi):
			continue
		var fires: Array = run.sim.hazard_switch(String(drop.id)).fires
		if fires.is_empty():
			continue
		var pv: Dictionary = _plan_index.get(String(car.id), {})
		if bool(drop.stays) and float(car.s) + float(car.half) < float(drop.a0) + 1.0 and not (pv.get("runs", []) as Array).has(drop.id):
			car.caution = true
		for ft: float in fires:
			var land := ft + float(drop.warn) - run.sim.hazard_time(run.clock)      # on the hazards' own clock (an ability can hold it)
			if land < -0.2:
				continue
			# Under it at any moment of its last stretch down?
			for u: float in [land - DROP_LEAD, land - DROP_LEAD * 0.5, land]:
				var at := float(car.s) + (car.vel as Vector2).x * maxf(u, 0.0)
				if at + float(car.half) > float(drop.a0) - 1.0 and at - float(car.half) < float(drop.a1) + 1.0:
					car.doom_in = minf(float(car.doom_in), land - DROP_LEAD)
					break

## The wall that ends this vehicle's lane ahead of it ({} when none): {id, s}.
func wall_ahead(car: Dictionary) -> Dictionary:
	var lane := run.def.lane_at(float(car.d))
	var best := {}
	for w: Dictionary in walls:
		# The plan's lanes are floats (2.0), lane_at an int: compare as ints.
		if float(w.s) >= float(car.s) and (w.lanes as Array).any(func(l: Variant) -> bool: return int(l) == lane) \
				and (best.is_empty() or float(w.s) < float(best.s)):
			best = w
	return best

## Seconds ahead a dump bed that will be announced, raised or lowered is kept off limits.
const BED_LOOKAHEAD := 2.5
static var _dump_cache := {}

## A dump truck's spots with its bed at the angle it has now (cab and the bed as one slope).
static func _dump_shapes(bed: DumpBed) -> Dictionary:
	var key := roundi(bed.deg * 4.0)
	if not _dump_cache.has(key):
		_dump_cache[key] = BotShapes._build(LevelDump.hull_tops(float(key) / 4.0), [])
	return _dump_cache[key]

## A top that is under a fixed structure cannot be landed on or stood on:
## the part of it still in the open is what is left of the spot, and a spot
## wholly under the roof is `hidden`.
func _roof_over(spot: Dictionary) -> void:
	for b: Dictionary in beams:
		if not bool(b.deep) or float(spot.b1) < float(b.lo) or float(spot.b0) > float(b.hi):
			continue
		if float(spot.top) + Player.SLIDE_HEIGHT > float(b.top):
			continue        # not under it: beside it at its height, or above
		var e0 := float(b.s) - float(b.depth) * 0.5 - Player.RADIUS
		var e1 := float(b.s) + float(b.depth) * 0.5 + Player.RADIUS
		if float(spot.a1) <= e0 or float(spot.a0) >= e1:
			continue
		if float(spot.a1) > e1:
			spot.a0 = maxf(float(spot.a0), e1)       # coming out from under it
		elif float(spot.a0) < e0:
			spot.a1 = minf(float(spot.a1), e0)       # going in
		else:
			spot.hidden = true

## Seconds until a vehicle standing in a queue is let go by its signal, from
## the plan: its lamp's time to green, and a moment more for each vehicle that
## starts before it. INF for a vehicle that is moving, is not in a queue, is
## at a closed booth, or is too far back to go on the next green.
func _go_in(pv: Dictionary, body: Vehicle) -> float:
	if pv.is_empty() or not pv.has("q_line") or pv.has("q_out") or absf(body.speed) > 0.5:
		return INF
	var f: Dictionary = _flows.get(String(pv.flow), {})
	var h := {}
	var stagger := 0.2
	for b: Dictionary in f.get("behaviours", []):
		if String(b.type) == "queue":
			h = LevelQueue.signal_of(run.plan, b)
			stagger = float(b.get("stagger", 0.2))
	var line := float(pv.q_line)
	var short := line - (float(pv.s) + float(pv.half))
	if h.is_empty() or short < -LevelQueue.THROUGH or short > 30.0:
		return INF
	var ahead := 0
	for o: Dictionary in run.sim.vehicles:
		if float(o.s) > float(pv.s) and float(o.s) + float(o.half) < line + LevelQueue.THROUGH and not o.has("fixture") \
				and absf(float(o.side) - float(pv.side)) < LevelSim.LANE_TOLERANCE:
			ahead += 1
	if ahead > 2:
		return INF
	return LevelQueue.to_green(h, run.def.lane_at(float(pv.side)), run.clock) + float(ahead) * stagger

## Where the plan sends this vehicle off the road (the exit's nose), or INF.
func _exit_at(id: String, pv: Dictionary) -> float:
	if _exit_cache.has(id):
		return _exit_cache[id]
	var at := INF
	if pv.has("up"):
		# Its whole road leaves the main road's side at the upper road's end.
		at = run.def.upper_road(String(pv.up)).to
		at = minf(at, LevelTerraces.lane_exit_at(run.def, pv))      # a terrace lane into a tunnel
	if not pv.is_empty():
		var f: Dictionary = _flows.get(String(pv.flow), {})
		for b: Dictionary in f.get("behaviours", []):
			if String(b.type) == "take_exit" and _selected(b, int(pv.k)) and _exits.has(String(b.exit)):
				# Exiting vehicles start moving out this far before the exit.
				at = minf(at, float(_exits[String(b.exit)].at) - EXIT_LEAD)
		_exit_cache[id] = at
	return at

static func _selected(b: Dictionary, k: int) -> bool:
	if b.has("only"):
		for n: Variant in b.only:
			if int(n) == k:
				return true
		return false
	if b.has("every"):
		return posmod(k - int(b.get("offset", 0)), int(b.every)) == 0
	return true

# ---- questions about the world --------------------------------------------------

## Whether a runner standing on `sp` touches `coin` when under it (the
## coin's own reach, LevelCoins.REACH, around the standing body).
static func coin_over(coin: Dictionary, sp: Dictionary) -> bool:
	return float(coin.d) >= float(sp.b0) - 0.5 and float(coin.d) <= float(sp.b1) + 0.5 \
		and float(coin.y) >= float(sp.top) - 0.5 and float(coin.y) <= float(sp.top) + Player.HEIGHT + 0.5

## How many coins a runner on these spots of a vehicle comes to: those that
## ride on it over a top it can walk to, and those fixed over the road ahead
## of `from_s` that the vehicle carries the runner through within `horizon`
## seconds at its speed.
func coins_for(car: Dictionary, reach: Array, horizon: float, from_s: float) -> int:
	var n := 0
	var vx := maxf((car.vel as Vector2).x, 0.0)
	for coin: Dictionary in coins:
		var rides := String(coin.car)
		if rides != "" and rides != String(car.id):
			continue
		for k: int in reach:
			var sp: Dictionary = car.spots[k]
			if not coin_over(coin, sp):
				continue
			if rides != "":
				if float(coin.s) >= float(sp.a0) - 0.5 and float(coin.s) <= float(sp.a1) + 0.5:
					n += 1
					break
			elif float(coin.s) >= maxf(from_s, float(sp.a0)) - 0.5 and float(coin.s) <= float(sp.a1) + vx * horizon:
				n += 1
				break
	return n

## How many coins hang in the air between the runner and a landing on `sp`
## (riding ahead of a vehicle's nose or fixed over a gap): past the runner,
## short of the landing, within a metre of the straight line there, and no
## higher than a jump from here rises.
func coins_on_way(sp: Dictionary) -> int:
	var n := 0
	var p: Vector2 = me.p
	var to := Vector2(float(sp.sc), (float(sp.b0) + float(sp.b1)) * 0.5)
	if to.x - p.x < 2.0:
		return 0
	var feet := float(me.y)
	for coin: Dictionary in coins:
		if float(coin.s) < p.x + 1.0 or float(coin.s) > float(sp.a0) + 0.5:
			continue
		if float(coin.y) < minf(feet, float(sp.top)) or float(coin.y) > feet + Player.JUMP_SPEED * Player.JUMP_SPEED / (2.0 * Player.GRAVITY_RISING) + Player.HEIGHT:
			continue
		var t := (float(coin.s) - p.x) / (to.x - p.x)
		if absf(lerpf(p.y, to.y, t) - float(coin.d)) <= 1.0:
			n += 1
	return n

## Where to stand on these spots for the next coin: under the nearest one
## that rides on this vehicle, else in line with the next one fixed over the
## road ahead (the vehicle carries the runner through it). {} when none.
func coin_goal(car: Dictionary, reach: Array) -> Dictionary:
	var best := {}
	var p: Vector2 = me.p
	for coin: Dictionary in coins:
		var rides := String(coin.car)
		if rides != "" and rides != String(car.id):
			continue
		for k: int in reach:
			var sp: Dictionary = car.spots[k]
			if not coin_over(coin, sp):
				continue
			var q := Vector2(clampf(float(coin.s), float(sp.a0), float(sp.a1)), clampf(float(coin.d), float(sp.b0), float(sp.b1)))
			var far := 0.0
			if rides != "":
				if absf(q.x - float(coin.s)) > 0.5:
					continue
				far = p.distance_to(q)
			else:
				if float(coin.s) < p.x - 0.5 or float(coin.s) > float(sp.a1) + 60.0:
					continue
				# Fixed over the road: stand in line with it (on this top when it comes over it).
				q.x = clampf(p.x, float(sp.a0), float(sp.a1))
				far = 100.0 + float(coin.s) - p.x
			if best.is_empty() or far < float(best.far):
				best = {"id": String(coin.id), "q": q, "spot": k, "far": far}
	return best

## Whether a sweep is in the way t seconds from now: a fixed beam always, a
## timed one (an arm) while the plan's clock says it is active.
func beam_live(beam: Dictionary, t: float) -> bool:
	if bool(beam.get("fixed", false)):
		return true
	return run.sim.hazard_state(beam.h, run.clock + maxf(t - frozen_for(), 0.0)) == "active"

## Seconds the hazards stay held by a Freeze the runner used (0 when none):
## their clock stands still that long, so what they do t seconds from now is
## what the plan has for max(t - this, 0).
func frozen_for() -> float:
	if not run.hazards_frozen or game.abilities == null:
		return 0.0
	return maxf(float(game.abilities.effects.get("freeze", 0.0)), 0.0)

## The highest the feet may be under a beam, standing (crouched false) or sliding.
func feet_limit(beam: Dictionary, crouched: bool) -> float:
	if crouched and bool(beam.get("deep", false)):
		return -INF        # a slide does not last the length of a structure
	return float(beam.road_y) + float(beam.clearance) - (Player.SLIDE_HEIGHT if crouched else Player.HEIGHT)

## The part (along the road, now) of a spot where a runner standing up fits
## under a beam with `spare` metres to spare, or Vector2.INF when none does.
func low_part(spot: Dictionary, beam: Dictionary, crouched: bool, spare := 0.04) -> Vector2:
	var limit := feet_limit(beam, crouched) - spare
	var slope := float(spot.slope)
	var y0 := BotJump.spot_height(spot, float(spot.a0))
	var y1 := BotJump.spot_height(spot, float(spot.a1))
	if maxf(y0, y1) <= limit:
		return Vector2(float(spot.a0), float(spot.a1))
	if minf(y0, y1) > limit or absf(slope) < 0.001:
		return Vector2.INF
	var cut := float(spot.sc) + (limit - float(spot.yc)) / slope
	return Vector2(float(spot.a0), cut) if slope > 0.0 else Vector2(cut, float(spot.a1))

## Seconds until a beam is over the along-position `a` of something moving at `speed` (INF: never).
static func beam_eta(beam: Dictionary, a: float, speed: float) -> float:
	var edge := float(beam.s) - (float(beam.get("depth", BEAM_DEPTH)) - BEAM_DEPTH) * 0.5
	if speed <= 0.5:
		return INF if edge > a else -INF
	return (edge - a) / speed

## Seconds until the along-position `a` of something moving at `speed` is out
## from under a beam's far side (-INF: it already is).
static func beam_exit(beam: Dictionary, a: float, speed: float) -> float:
	var edge := float(beam.s) + (float(beam.get("depth", BEAM_DEPTH)) - BEAM_DEPTH) * 0.5
	if speed <= 0.5:
		return INF if edge > a else -INF
	return (edge - a) / speed

## beam_eta for a point of a vehicle (a car entry): a vehicle standing in a
## queue will be moving once its signal lets it go, pulling away at its
## queue's acceleration.
func eta(beam: Dictionary, a: float, car: Dictionary) -> float:
	var speed := (car.vel as Vector2).x
	var plain := beam_eta(beam, a, speed)
	if speed > 0.5 or plain != INF or float(car.get("go_in", INF)) == INF:
		return plain
	var edge := float(beam.s) - (float(beam.get("depth", BEAM_DEPTH)) - BEAM_DEPTH) * 0.5
	return float(car.go_in) + sqrt(2.0 * maxf(edge - a, 0.0) / float(car.go_accel))

## The fixed structure a point would be under (feet at world height y), or {}.
func roof_over(p: Vector2, y: float) -> Dictionary:
	for b: Dictionary in beams:
		if bool(b.deep) and y < float(b.top) - 0.3 and p.y >= float(b.lo) and p.y <= float(b.hi) \
				and absf(p.x - float(b.s)) < float(b.depth) * 0.5 + Player.RADIUS:
			return b
	return {}

## Sideways position of the lane a queue will leave by next: the lane of a
## signal near `at` that is green with time in hand, else the one whose green
## comes soonest. NAN when no signal is near.
func leaving_side(at: float) -> float:
	var best := NAN
	var best_t := INF
	for sg: Dictionary in signals:
		if absf(float(sg.s) - at) > 40.0:
			continue
		var h: Dictionary = sg.h
		for l: Variant in h.lanes:
			var left := LevelQueue.green_left(h, int(l), run.clock)
			var t := 0.0 if left >= 1.5 else (LevelQueue.to_green(h, int(l), run.clock) if left <= 0.0 else float(h.period) - float(h.active) + left)
			if t < best_t:
				best_t = t
				best = run.plan.lane_offset(float(l))
	return best

## Beams whose lanes cover a sideways position.
func beams_over(d: float) -> Array:
	var out: Array = []
	for b: Dictionary in beams:
		if d >= float(b.lo) and d <= float(b.hi):
			out.append(b)
	return out

## Is a runner whose head is at world height `head` under a beam right now
## (inside its depth and lanes, the beam live)? Returns the beam or {}.
func beam_hit(p: Vector2, head: float) -> Dictionary:
	for b: Dictionary in beams:
		if absf(p.x - float(b.s)) > float(b.depth) * 0.5 + Player.RADIUS:
			continue
		if p.y < float(b.lo) or p.y > float(b.hi):
			continue
		if head > float(b.road_y) + float(b.clearance) and head - Player.HEIGHT < float(b.top) - 0.3 and beam_live(b, 0.0):
			return b
	return {}

## A flight that leaves `p` (height y, vertical speed vy) moving at `vel`
## along the road for `t` seconds, starting `delay` seconds from now: what it
## would run into ("" when nothing): a live beam passed head-high, or a fixed box.
## `leaf_vy`: the jump's up speed for the rising leaf of a lift bridge when it
## is known better than `vy` (the climb of a pitched top; NAN: `vy`).
func flight_blocked(p: Vector2, y: float, vy: float, vel: Vector2, t: float, delay := 0.0, head := Player.HEIGHT, leaf_vy := NAN) -> String:
	var r := Player.RADIUS
	for b: Dictionary in beams:
		# A structure with a roof is only in the way of feet below that roof.
		var slack := 0.05 if bool(b.deep) else 0.3
		var hit := _crossing(p, y, vy, vel, t, float(b.s) - float(b.depth) * 0.5 - r - slack, float(b.s) + float(b.depth) * 0.5 + r + slack,
			float(b.lo), float(b.hi), float(b.road_y) + float(b.clearance) - head - 0.1, float(b.top) - 0.35)
		# A timed arm that drops just after the flight is predicted to pass, or
		# lifts just before, is as good as down: a flight is not known to the tick.
		if hit >= 0.0 and (beam_live(b, delay + hit) or beam_live(b, delay + hit + ARM_LATE) or beam_live(b, delay + hit - ARM_EARLY)):
			return "passes under %s head-high" % b.id
	for k: Dictionary in blocks:
		var hit := _crossing(p, y, vy, vel, t, float(k.a0) - r, float(k.a1) + r, float(k.lo) - r, float(k.hi) + r,
			float(k.y0) - head, float(k.y1))
		if hit >= 0.0:
			return "runs into %s" % k.id
	if LevelLift.bot_leaf_hit(self, p, y, vy if is_nan(leaf_vy) else leaf_vy, vel, t, delay):
		return "runs into the rising leaf"       # a raised lift bridge's leaf at its angle then (level_lift.gd)
	return ""

## A flight (as for flight_blocked) against the vehicles: the first spot whose
## footprint the feet would enter while below its top ("" when none). The spot
## taken off from and the target spot (keys "id/index") are not obstacles, nor
## any part of a vehicle listed by id (the one taken off from: its own tops
## are left or climbed by the flight, which the landing solve already judges).
func flight_hits_cars(p: Vector2, y: float, vy: float, vel: Vector2, t: float, delay: float, skip: Array) -> String:
	return _flight_hits(p, y, vy, vel, t, delay, skip, false)

## As flight_hits_cars, for the fixed tops alone (a double jump timed in the air, LevelBot._air_double).
func flight_over_fixed(p: Vector2, y: float, vy: float, vel: Vector2, t: float, delay: float, skip: Array) -> String:
	return _flight_hits(p, y, vy, vel, t, delay, skip, true)

func _flight_hits(p: Vector2, y: float, vy: float, vel: Vector2, t: float, delay: float, skip: Array, fixed_only: bool) -> String:
	var r := Player.RADIUS
	var lo_a := minf(p.x, p.x + vel.x * t) - 30.0
	var hi_a := maxf(p.x, p.x + vel.x * t) + 30.0
	# The structures the flight leaves from or lands on (a top of theirs is in `skip`).
	var own := {}
	for k: Variant in skip:
		own[String(k).get_slice("/", 0)] = true
	for c: Dictionary in cars:
		if float(c.s) < lo_a or float(c.s) > hi_a:
			continue
		if fixed_only and (not bool(c.get("static", false)) or own.has(String(c.id))):
			continue
		var cv: Vector2 = c.vel
		var q := p - cv * delay
		var rel := vel - cv
		# A fixed top the flight only passes over (a wall of containers across the
		# road) is cleared by OVER_FIXED: feet that skim it land on it, or catch its
		# edge. Not the one the feet leave from (LevelBot._own names no fixture).
		var over := OVER_FIXED if bool(c.get("static", false)) and not own.has(String(c.id)) and not _stands_on(c, q, y) else -0.15
		for sp: Dictionary in c.spots:
			if skip.has("%s/%d" % [c.id, int(sp.i)]) or skip.has(String(c.id)):
				continue
			var hit := -1.0
			if bool(sp.get("pitched", false)):
				hit = _crossing_tilted(q, y, vy, rel, t, delay, sp, r)
			else:
				hit = _crossing(q, y, vy, rel, t, float(sp.a0) - r, float(sp.a1) + r, float(sp.b0) - r, float(sp.b1) + r,
					-INF, float(sp.top) + over)
			if hit >= 0.0:
				return "runs into %s/%s" % [c.id, sp.name]
	if fixed_only:
		return ""
	return BotCross.flight_hit(self, p, y, vy, vel, t, delay, skip)       # the crossings' traffic on the plan clock (bot_cross.gd)

## Whether feet at `p` (road coordinates relative to the structure), height
## `y`, are on one of fixed structure `c`'s tops: a flight from there leaves it.
static func _stands_on(c: Dictionary, p: Vector2, y: float) -> bool:
	var r := Player.RADIUS
	for sp: Dictionary in c.spots:
		if p.x >= float(sp.a0) - r and p.x <= float(sp.a1) + r and p.y >= float(sp.b0) - r and p.y <= float(sp.b1) + r \
				and y >= float(sp.top) - 0.3:
			return true
	return false

## As _crossing, for a tilted top (a vehicle parked on a leaf of road): the
## feet are inside its footprint and below its surface where they are over it
## (not below its highest end, which a hop up a row of tilted roofs always is).
## `p` and `vel` are relative to the vehicle; the top rises with `sp.vy`.
static func _crossing_tilted(p: Vector2, y: float, vy: float, vel: Vector2, t: float, delay: float, sp: Dictionary, r: float) -> float:
	for i in 13:
		var u := t * float(i) / 12.0
		var along := p.x + vel.x * u
		var side := p.y + vel.y * u
		if along < float(sp.a0) - r or along > float(sp.a1) + r or side < float(sp.b0) - r or side > float(sp.b1) + r:
			continue
		var surface := BotJump.spot_height(sp, clampf(along, float(sp.a0), float(sp.a1))) + float(sp.get("vy", 0.0)) * (u + delay)
		if BotJump.height_at(y, vy, u) < surface - 0.15:
			return u
	return -1.0

## The first time in [0, t] at which the feet are inside the along range
## [a0, a1], the side range [lo, hi], and between heights f0 and f1; -1 when never.
static func _crossing(p: Vector2, y: float, vy: float, vel: Vector2, t: float, a0: float, a1: float, lo: float, hi: float,
		f0: float, f1: float) -> float:
	var t0 := 0.0
	var t1 := t
	if absf(vel.x) < 0.01:
		if p.x < a0 or p.x > a1:
			return -1.0
	else:
		var u0 := (a0 - p.x) / vel.x
		var u1 := (a1 - p.x) / vel.x
		t0 = maxf(t0, minf(u0, u1))
		t1 = minf(t1, maxf(u0, u1))
	if t0 > t1:
		return -1.0
	for i in 9:
		var u := lerpf(t0, t1, float(i) / 8.0)
		var side := p.y + vel.y * u
		var h := BotJump.height_at(y, vy, u)
		if side >= lo and side <= hi and h > f0 and h < f1:
			return u
	return -1.0
