## Kickers: launch ramps across lanes at a road gap's near edge (World 2,
## b.road().kicker()). One shape serves the plan, the map and the running
## game, so a truck the plan flies is a truck the physics flies.
##
## The shape, along the kicker from its foot (u = 0) to its lip (u = 1): a
## curved transition whose slope grows evenly from 0, then, when the lip angle
## is steeper than the curve alone reaches, a straight run at that angle up
## to the lip. Written as `length` metres to a `lip` metres high at `angle`
## degrees (the slope at the lip); angle 0 is the plain curve, which ends at
## atan(2 lip / length). The kicker's length is a distance along the road and
## scales with the traffic (LevelTuning.along); its lip is a height and does
## not. The whole profile stretches with the length, so the slope a truck
## meets at the lip is the authored one divided by the traffic scale: a faster
## truck on a longer kicker leaves it with the same upward speed, and its time
## in the air is the same on every movement preset.
##
## In the game a kicker is road (the deadly layer wheels rest on): a surface
## over the lanes it names with a face down to the road at the lip and sides.
## Each lane's lip edge carries the `w2_kicker_lip` trim, loaded by path, or a
## striped grey stand-in of the agreed footprint when that file is missing.
class_name LevelKickers
extends RefCounted

const LIP_MODEL := "w2_kicker_lip"
## Metres between the cross sections of the built surface.
const STEP := 0.5

## The kicker's lip slope at the base preset (rise per metre along the road),
## from its authored length, lip and angle (degrees; 0 for the plain curve).
static func authored_slope(length: float, lip: float, angle_deg: float) -> float:
	return 2.0 * lip / length if angle_deg <= 0.0 else tan(deg_to_rad(angle_deg))

## Problems with a kicker's numbers ("" when it can be built): the lip angle
## must be one the length and lip allow, between the straight wedge and the
## plain curve.
static func shape_problem(length: float, lip: float, angle_deg: float) -> String:
	if length <= 0.0 or lip <= 0.0:
		return "length and lip must be above 0"
	if angle_deg <= 0.0:
		return ""
	var t := tan(deg_to_rad(angle_deg))
	if t * length < lip - 0.001 or t * length > 2.0 * lip + 0.001:
		return "a lip %.1f m high over %.0f m can end at %.1f to %.1f degrees, not %s" % [lip, length,
			rad_to_deg(atan(lip / length)), rad_to_deg(atan(2.0 * lip / length)), angle_deg]
	return ""

## The share of the kicker (from its foot) that is the curved transition.
static func curve_share(k: Dictionary) -> float:
	var m := float(k.slope) * float(k.authored_length)       # lip slope per unit of u, in lip heights x length
	return clampf(2.0 * (1.0 - float(k.lip) / m), 0.0, 1.0)

## Height of the kicker's surface above the road `s` metres along the road
## (0 off it).
static func height(k: Dictionary, s: float) -> float:
	var u := (s - (float(k.at) - float(k.length))) / float(k.length)
	if u <= 0.0 or u > 1.0:
		return 0.0
	var m := float(k.slope) * float(k.authored_length)
	var c := curve_share(k)
	if c > 0.0 and u <= c:
		return m * u * u / (2.0 * c)
	return m * c * 0.5 + m * (u - c)

## Rise per metre along the road of the kicker's surface at s (0 off it).
static func slope(k: Dictionary, s: float) -> float:
	var u := (s - (float(k.at) - float(k.length))) / float(k.length)
	if u <= 0.0 or u > 1.0:
		return 0.0
	var m := float(k.slope) * float(k.authored_length)
	var c := curve_share(k)
	var per_u := m * u / c if c > 0.0 and u <= c else m
	return per_u / float(k.length)

## The slope at the lip, in this preset's metres (rise per metre along the road).
static func lip_slope(k: Dictionary) -> float:
	return float(k.slope) * float(k.authored_length) / float(k.length)

## Does kicker `k` cover a lane (from 1)?
static func covers(k: Dictionary, lane: int) -> bool:
	for l: Variant in k.lanes:
		if int(l) == lane:
			return true
	return false

## The kicker whose lanes include `lane` and whose stretch holds s ({} when none).
static func at(kickers: Array, s: float, lane: int) -> Dictionary:
	for k: Dictionary in kickers:
		if s > float(k.at) - float(k.length) and s <= float(k.at) and covers(k, lane):
			return k
	return {}

## The kicker whose lip stands at a gap's near edge, in `lane` ({} when none).
static func at_gap(kickers: Array, g: Dictionary, lane: int) -> Dictionary:
	for k: Dictionary in kickers:
		if absf(float(k.at) - float(g.from)) <= 2.5 and covers(k, lane):
			return k
	return {}

# ---- flight ---------------------------------------------------------------------

## Metres the body of a truck in the game rides above where the plan's take-off
## puts it (the suspension's give under the rear axle alone).
const LIFT := -0.05

## Where a vehicle's axles are, in metres ahead of (front) and behind (rear)
## its middle; a kind without a hull file is taken as 70 % of its half length.
static func axles(kind: String) -> Vector2:
	var h := LevelReach.hull_of(kind)
	if h == null:
		var half := float(LevelCatalog.VEHICLES[kind].get("length", 7.0)) * 0.5
		return Vector2(half * 0.7, half * 0.7)
	return Vector2(-h.front_z, h.rear_z)

## Metres from a vehicle's middle to its front bumper.
static func nose(kind: String) -> float:
	var h := LevelReach.hull_of(kind)
	return float(LevelCatalog.VEHICLES[kind].get("length", 7.0)) * 0.5 if h == null else -h.aabb.position.z

## The flight of a vehicle of `kind` that drives up kicker `k` at `speed` (along
## the road) toward a landing `drop` metres below the lip's road, whose road
## starts again at `land_at`. Heights are of the vehicle's middle above the
## road at the lip. Its take-off is the game's (LevelFlight): held at the
## lip's angle and slope until the rear axle is over the edge, then a free
## flight at VEHICLE_GRAVITY, level, at the horizontal speed it had.
##   leave_s, leave_y, vy   where its middle is and how fast it climbs as the rear axle leaves
##   speed                  its speed along the road in the air
##   touch_s, air           where its middle comes down to the landing's level, seconds after leaving
##   clears                 its rear axle comes down on the landing road
##   margin                 metres past the far edge its rear axle lands (makes),
##                          or metres its front bumper is short of it (negative)
static func flight(k: Dictionary, kind: String, speed: float, drop: float, land_at: float) -> Dictionary:
	var ax := axles(kind)
	var at := float(k.at)
	var m := lip_slope(k)
	var base := ax.x + ax.y
	# The front axle reaches the lip: the middle sits between its axles' heights.
	var h_rear := height(k, at - base)
	var y_cross := h_rear + (height(k, at) - h_rear) * ax.y / base
	var horizontal := speed * cos(atan(m))
	# (The last tick of the take-off ends with a tick of gravity.)
	var vy := horizontal * m - LevelSim.VEHICLE_GRAVITY * Engine.time_scale / float(Engine.physics_ticks_per_second)
	var leave_y := y_cross + m * base + LIFT
	var g := LevelSim.VEHICLE_GRAVITY
	var fall := leave_y + drop
	var air := (vy + sqrt(vy * vy + 2.0 * g * fall)) / g
	var leave_s := at + ax.y
	var touch_s := leave_s + horizontal * air
	var rear := touch_s - ax.y - land_at
	var front := land_at - (touch_s + nose(kind))
	return {"leave_s": leave_s, "leave_y": leave_y, "vy": vy, "speed": horizontal, "touch_s": touch_s, "air": air,
		"clears": rear >= 0.0, "margin": rear if rear >= 0.0 else -maxf(front, 0.0)}

## Height of the middle of a vehicle in flight above the lip's road, `ds`
## metres along the road past its take-off point (see flight()).
static func flight_height(f: Dictionary, ds: float) -> float:
	var t := ds / float(f.speed)
	return float(f.leave_y) + float(f.vy) * t - 0.5 * LevelSim.VEHICLE_GRAVITY * t * t

# ---- in the plan --------------------------------------------------------------------

## The gap whose near edge is a kicker's lip ({} when the kicker launches
## onto road).
static func gap_of(def: LevelDef, k: Dictionary) -> Dictionary:
	for g: Dictionary in def.data.road.gaps:
		if absf(float(g.from) - float(k.at)) <= 2.5:
			return g
	return {}

## Where a flight off kicker `k` comes down: {at: where the landing road
## starts, drop: metres it lies below the lip's road}.
static func landing(def: LevelDef, path: RoadPath, k: Dictionary) -> Dictionary:
	var g := gap_of(def, k)
	var to := float(g.to) if not g.is_empty() else float(k.at)
	return {"at": to, "drop": path.point(float(k.at)).y - path.point(to).y}

## LevelSim, for a vehicle of the plan on the main road that just moved (not a
## physical one): up a kicker it carries the kicker's height (`y`, `vy`);
## when its front axle passes the lip its flight is worked out once (`fly`)
## and LevelSim flies it from then on (fly_step). Returns true when the
## vehicle is over a kicker's gap, which then is this file's business.
static func plan_drive(sim: LevelSim, v: Dictionary) -> bool:
	var kickers: Array = sim.plan.def.data.road.get("kickers", [])
	if kickers.is_empty() or v.has("fly"):
		return v.has("fly")
	var lane := sim.plan.def.lane_at(float(v.side))
	var ax := axles(String(v.kind))
	var s := float(v.s)
	for k: Dictionary in kickers:
		if not covers(k, lane) or s + ax.x < float(k.at) - float(k.length) or s - ax.y > float(k.at) + 1.0:
			continue
		if s + ax.x < float(k.at):
			# On the ramp: the middle rides between its axles' heights.
			var hr := height(k, s - ax.y)
			var hf := height(k, s + ax.x)
			v.y = hr + (hf - hr) * ax.y / (ax.x + ax.y)
			v.vy = float(v.v) * (slope(k, s - ax.y) + slope(k, s + ax.x)) * 0.5
			return false
		var land := landing(sim.plan.def, sim.plan.path, k)
		var f := flight(k, String(v.kind), float(v.v), float(land.drop), float(land.at))
		f.kicker = String(k.id)
		f.land_at = float(land.at)
		f.lip_y = sim.plan.path.point(float(k.at)).y
		f.cross_s = float(k.at) - ax.x
		f.cross_y = float(f.leave_y) - lip_slope(k) * (ax.x + ax.y)
		v.fly = f
		v.v = float(f.speed)
		sim.log.append({"t": sim.time, "what": "launch", "id": v.id, "why": "kicker %s at %.1f m/s: %s by %.1f m" % [k.id, float(f.speed),
			"lands" if bool(f.clears) else "falls short", absf(float(f.margin))],
			"kicker": String(k.id), "lane": lane, "kind": String(v.kind), "speed": float(f.speed), "margin": float(f.margin)})
		fly_step(sim, v, 0.0)
		return true
	v.erase("y")
	v.erase("vy")
	return false

## One plan step of a vehicle in the air off a kicker: it keeps its speed and
## follows its flight; past where it comes down it drives on (it made it) or,
## when its nose meets the far side below the road, it is gone (it fell short).
static func fly_step(sim: LevelSim, v: Dictionary, dt: float) -> void:
	var f: Dictionary = v.fly
	v.s = float(v.s) + float(f.speed) * dt
	var s := float(v.s)
	var world: float
	var climb: float
	if s < float(f.leave_s):
		# Over the lip: held at the lip's slope until the rear axle leaves it.
		world = float(f.lip_y) + float(f.cross_y) + (float(f.vy) / float(f.speed)) * (s - float(f.cross_s))
		climb = float(f.vy)
	else:
		var t := (s - float(f.leave_s)) / float(f.speed)
		world = float(f.lip_y) + flight_height(f, s - float(f.leave_s))
		climb = float(f.vy) - LevelSim.VEHICLE_GRAVITY * t
	var ground := sim.plan.path.point(s).y
	if bool(f.clears) and s >= float(f.touch_s):
		v.erase("fly")
		v.y = 0.0
		v.vy = 0.0
		v.cruise = float(v.v)
		sim.log.append({"t": sim.time, "what": "landed", "id": v.id, "why": "off kicker %s" % f.kicker})
		return
	v.y = world - ground
	v.vy = climb
	v.air = true
	if not bool(f.clears) and s + nose(String(v.kind)) >= float(f.land_at) and world < sim.plan.path.point(float(f.land_at)).y:
		v.gone = "fell short of the far side of gap %s" % gap_name(sim.plan.def, f)

## What the validator's flight rule checks for one difficulty's plan: every
## launch in the live plan and each restart clears its gap or falls short of
## it by at least MARGIN, and every gap a kicker throws trucks over lands on
## a level apron of APRON metres. Returns [{ok, text, at, ids}].
const MARGIN := 2.5
const APRON := 40.0
const APRON_LEVEL := 0.25

static func check(plan: LevelPlan) -> Array:
	var out: Array = []
	var kickers: Array = plan.def.data.road.get("kickers", [])
	if kickers.is_empty():
		return [{"ok": true, "text": "No kickers: no flights to check.", "at": null, "ids": []}]
	var traces: Array = [plan.live_trace()]
	for i in plan.checkpoints:
		if i > 0:
			traces.append(plan.restart_trace(i))
	for k: Dictionary in kickers:
		var land := landing(plan.def, plan.path, k)
		var to := float(land.at)
		var y0 := plan.path.point(to).y
		var level := true
		var s := to
		while s <= to + LevelTuning.along(APRON):
			level = level and absf(plan.path.point(s).y - y0) <= APRON_LEVEL
			s += 2.0
		for g: Dictionary in plan.def.data.road.gaps:
			level = level and not (float(g.from) > to + 0.5 and float(g.from) < to + LevelTuning.along(APRON))
		out.append({"ok": level, "text": "Kicker %s lands %s on %s." % [k.id, "%.1f m below its lip's road" % float(land.drop) if float(land.drop) > 0.05 else "level",
			"a level apron of %.0f m or more" % LevelTuning.along(APRON) if level else "a landing that is not a level %.0f m apron: make the road after the gap level and free of gaps" % LevelTuning.along(APRON)],
			"at": to, "ids": [k.id]})
		var by_lane := {}
		var worst := {}
		for tr: LevelTrace in traces:
			for e: Dictionary in tr.log:
				if e.what != "launch" or String(e.get("kicker", "")) != String(k.id):
					continue
				var key := "%s %s %.1f" % [e.lane, e.kind, float(e.speed)]
				if not worst.has(key) or absf(float(e.margin)) < absf(float(worst[key].margin)):
					worst[key] = e
		for key: String in worst:
			var e: Dictionary = worst[key]
			var lane := int(e.lane)
			var clears := float(e.margin) >= 0.0
			if not by_lane.has(lane):
				by_lane[lane] = {"make": 0, "miss": 0}
			by_lane[lane]["make" if clears else "miss"] += 1
			if absf(float(e.margin)) < MARGIN:
				out.append({"ok": false, "text": "Kicker %s: a %s in L%d at %.1f m/s %s by only %.1f m (%s): a flight must make a gap or miss it by %.1f m or more. Fix: change the lane's speed, the gap or the kicker." % [
					k.id, e.kind, lane, float(e.speed), "makes it" if clears else "falls short", absf(float(e.margin)), e.id, MARGIN], "at": float(k.at), "ids": [e.id]})
		var lanes := by_lane.keys()
		lanes.sort()
		var parts: Array = []
		for lane: int in lanes:
			var m: Dictionary = by_lane[lane]
			parts.append("L%d %s" % [lane, "makes it" if int(m.miss) == 0 else ("falls short" if int(m.make) == 0 else "mixed")])
		if not parts.is_empty():
			out.append({"ok": true, "text": "Kicker %s: %s (every flight %.1f m or more either way)." % [k.id, ", ".join(parts), MARGIN], "at": float(k.at), "ids": [k.id]})
	return out

# ---- for the bot ---------------------------------------------------------------------

## Is a vehicle at `s` in `lane` on a kicker's flight stretch (up the kicker,
## over the gap or just landed)? A rider has nothing to jump to there that
## moves the way the road does.
static func in_flight_stretch(def: LevelDef, path: RoadPath, s: float, lane: int) -> bool:
	for k: Dictionary in def.data.road.get("kickers", []):
		if not covers(k, lane):
			continue
		var land := landing(def, path, k)
		if s >= float(k.at) - float(k.length) - 3.0 and s <= float(land.at) + 15.0:
			return true
	return false

## Where the plan vehicle `pv` (a LevelSim vehicle) falls short of a gap: the
## lip of the next kicker ahead in its lane that it flies off too slowly, at
## the speed its flow drives there; INF when it makes every one.
static func falls_short_at(plan: LevelPlan, pv: Dictionary, s: float, lane: int, speed: float) -> float:
	var kickers: Array = plan.def.data.road.get("kickers", [])
	if kickers.is_empty() or pv.is_empty():
		return INF
	var flow: Dictionary = {}
	for f: Dictionary in plan.flows:
		if String(f.id) == String(pv.get("flow", "")):
			flow = f
	var best := INF
	for k: Dictionary in kickers:
		if not covers(k, lane) or float(k.at) <= s or float(k.at) >= best:
			continue
		var v := speed
		for b: Dictionary in flow.get("behaviours", []):
			if String(b.type) == "speed_zone" and float(k.at) >= float(b.from) and float(k.at) < float(b.to):
				v = maxf(v, float(b.speed))
		var land := landing(plan.def, plan.path, k)
		if not bool(flight(k, String(pv.get("kind", "van")), v, float(land.drop), float(land.at)).clears):
			best = float(k.at)
	return best

static func gap_name(def: LevelDef, f: Dictionary) -> String:
	var g := gap_of(def, def.find_road("kickers", String(f.kicker)))
	return String(g.get("id", f.kicker))

## Does a rider standing on plan vehicle `v` (a trace frame's entry) pass the
## finish plane at or above its floor? (Always, without a floor: the plane has
## no top, level rule 8.)
static func through_gate(plan: LevelPlan, v: Dictionary, spec: Dictionary) -> bool:
	if plan.finish_low == -INF:
		return true
	var feet := float(v.get("y", 0.0)) + float(spec.top)
	if v.has("g"):
		feet += float(v.g) - plan.path.point(plan.finish_at).y
	return feet + Player.HEIGHT >= plan.finish_low

# ---- in the game -----------------------------------------------------------------

## Build every kicker of a level run under `parent`.
static func build(run: Node3D, parent: Node3D) -> void:
	var road: Road = run.get("road")
	var def: LevelDef = run.get("def")
	for k: Dictionary in def.data.road.get("kickers", []):
		_kicker(road, def, parent, k)

static func _kicker(road: Road, def: LevelDef, parent: Node3D, k: Dictionary) -> void:
	var lanes: Array = (k.lanes as Array).map(func(x: Variant) -> int: return int(x))
	lanes.sort()
	var lo := def.lane_offset(float(lanes[0])) - LevelCatalog.LANE_WIDTH * 0.5
	var hi := def.lane_offset(float(lanes[-1])) + LevelCatalog.LANE_WIDTH * 0.5
	# Out to the paved edge where the kicker takes the outer lane.
	if int(lanes[0]) == 1:
		lo = road.left_edge()
	if int(lanes[-1]) == def.lanes():
		hi = road.right_edge()
	var body := StaticBody3D.new()
	body.name = "Kicker_" + String(k.id)
	body.collision_layer = Layers.DEADLY
	body.collision_mask = 0
	parent.add_child(body)
	body.set_meta("kicker", k)
	var faces := PackedVector3Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := float(k.at) - float(k.length)
	var n := maxi(ceili(float(k.length) / STEP), 2)
	var concrete := Color(0.55, 0.47, 0.4)
	var paint := Color(0.95, 0.75, 0.2)
	for i in n:
		var s0 := start + float(k.length) * float(i) / float(n)
		var s1 := start + float(k.length) * float(i + 1) / float(n)
		var a := road.frame(s0)
		var b := road.frame(s1)
		var h0 := height(k, s0)
		var h1 := height(k, s1)
		var quad := [a * Vector3(lo, h0, 0), b * Vector3(lo, h1, 0), b * Vector3(hi, h1, 0), a * Vector3(hi, h0, 0)]
		# Chevrons painted up the last third, so the lip reads from far off.
		var tone := concrete * (1.0 if i % 2 == 0 else 1.08)
		_quad(faces, st, quad, tone)
		if float(i) / float(n) > 0.66 and i % 3 == 0:
			for l: int in lanes:
				var x := def.lane_offset(float(l))
				var mark := [a * Vector3(x - 1.2, h0 + 0.015, 0), b * Vector3(x - 1.2, h1 + 0.015, 0),
					b * Vector3(x + 1.2, h1 + 0.015, 0), a * Vector3(x + 1.2, h0 + 0.015, 0)]
				_quad(PackedVector3Array(), st, mark, paint)
		# Sides: from the road up to the surface.
		for x: float in [lo, hi]:
			var side := [a * Vector3(x, 0, 0), b * Vector3(x, 0, 0), b * Vector3(x, h1, 0), a * Vector3(x, h0, 0)]
			if x == hi:
				side.reverse()
			_quad(faces, st, side, concrete * 0.8)
	# The lip's face, down to the road (the gap's wall carries on below it).
	var f := road.frame(float(k.at))
	var lip := height(k, float(k.at))
	var face := [f * Vector3(hi, 0, 0), f * Vector3(hi, lip, 0), f * Vector3(lo, lip, 0), f * Vector3(lo, 0, 0)]
	_quad(faces, st, face, concrete * 0.7)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Surface"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	body.add_child(mi)
	# The lip trim on each lane: origin on the lip's top edge, lane centre.
	for l: int in lanes:
		var trim := Hazard.model(LIP_MODEL)
		if trim == null:
			trim = _stand_in_trim()
		trim.name = "Lip_L%d" % l
		trim.transform = road.frame(float(k.at), def.lane_offset(float(l))) * Transform3D(
			Basis(Vector3.RIGHT, atan(lip_slope(k))), Vector3(0.0, lip, 0.0))
		body.add_child(trim)
	LevelGapMarks.build(road, def, parent, k, lo, hi, lanes)       # how the lip, the gap and the apron read from afar

## The grey stand-in of the lip trim: a striped edge one lane wide.
static func _stand_in_trim() -> Node3D:
	var holder := Node3D.new()
	Hazard.box(holder, Vector3(LevelCatalog.LANE_WIDTH - 0.1, 0.12, 0.6), Vector3(0.0, 0.0, 0.25), Hazard.stripe_material())
	return holder

static func _quad(faces: PackedVector3Array, st: SurfaceTool, q: Array, c: Color) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		faces.append(q[i])
		st.set_color(c)
		st.add_vertex(q[i])
