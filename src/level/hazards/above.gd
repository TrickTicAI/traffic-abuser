## Hazards from above and the side (the maintainer's "obstacles need
## to be more like lasers and stuff"): the plan side of three hazard types,
## shared by the level data check, the plan, the route search, the validator,
## the map and the bot. Each type has its own game file in this folder
## (laser.gd, drop.gd, wrecking_ball.gd) that builds and moves it on the plan
## clock; the geometry both sides use is here, so the plan and the game agree.
## The shared files call in with one line each.
##
## THE WORDS (all through b.hazard(id, type), on the main road's lanes; a
## laser or a wrecking ball may stand over an upper road instead, see ROAD):
##   laser          b.hazard("l1", "laser").at(400).lanes([1, 2, 3]).cycle(4.0, 1.2, 2.0)
##                  .param("height", 4.0) .param("mode", "sweep") ...
##     A beam across its lanes, `thick` metres tall, its underside `height`
##     metres above the road, between emitter posts beside the road. It is on
##     for `active` s of every `period` (its cycle); for `warn` s before each it
##     charges: the posts flash, a thin aim line shows and it hums.
##     mode "pulse": the beam stands across the lanes at `at`, on and off in
##     the rhythm. mode "sweep": one post (on `side`), the beam turns about it
##     in the road's plane during each active time, from `arc` degrees ahead
##     of square to `arc` behind (the next pass back again), so it crosses each
##     lane at a moving place (beam_z). A sweep or ball can make several
##     alternating `passes` per active time, after one warning.
##     What it does: a rider whose body it meets is killed (reason "laser");
##     a beam whose top is at most HOP_CLEAR above the feet is hopped, one
##     whose underside is SLIDE_HEIGHT + 0.15 above them is slid under, one
##     above the head misses. A vehicle whose body it meets (its underside
##     below the roof) is cut: the plan dooms it the moment it will meet the
##     beam (hazard lights from then, a wreck at the cut) and its roof is gone
##     from the cut (LevelHold.ROOF_UNTIL): a rider is lost with it.
##   drop           b.hazard("d1", "drop").at(300).lanes([2]) + an event's .hazard("d1", "fire")
##                  (or a cycle: every active time drops again onto the same place)
##                  .param("object", "container"|"girder") .param("crane", "side"|"over")
##     A heavy load hangs from a crane beside the road ("side") or a gantry
##     over it ("over") for `warn` s (a shadow on the road that darkens, the
##     crane's lamp, a creak), then falls and lands exactly when it turns
##     active. A container is 12 m along one lane (one per lane); a girder lies
##     across all its lanes, 0.87 m deep and 1.04 m tall. Whatever it lands on is
##     crushed and gone (the plan says so, the game removes it), a rider under
##     it dies ("crushed"), and the landed load stays as a safe top in its lanes
##     (kind container or girder, a stopped prop: the lane behind stops short).
##   wrecking_ball  b.hazard("w1", "wrecking_ball").at(500).lanes([1, 2, 3]).cycle(4.0, 1.6, 1.0)
##     A ball on a chain from a boom over the lanes (the art's crane, scaled
##     to `chain`: at 6.12 m the pivot is 9.0 m up and the ball 1.44 m in
##     radius, its centre 2.88 m up at the bottom of the swing). Between active times it is
##     held at one side, `reach` metres outside the outer lane; in each active
##     pass it swings across to the other side (a half pendulum), next time
##     back. For `warn` s before each active time the boom's lamp flashes and the
##     ball's shadow lies on the road. A rider it meets is thrown off hard (the
##     plan loses them); a vehicle it meets is knocked one lane over in the
##     swing's direction (LevelSim moves it: its new path is the plan's), or
##     off the road when there is no lane there (a swerve_off order, roof gone).
##     Its arc is the same wherever it is: a boom over the main road whose
##     ball reaches an upper road's lanes (or the other way round) strikes
##     what it meets there too.
##
## ROAD: .param("road", "<upper road id>") puts a laser or a wrecking ball
## over that upper road (b.road().upper(id, ..)): .lanes() are then that
## road's lanes in the level's numbering (0, -1 on the left; n+1, n+2 on the
## right), all of them on it, and `at` inside the stretch where it runs
## beside the main road. Its heights (`height`, the pivot, the ball's lowest)
## are above that road's deck at `at`; the node stands on the deck
## (Hazard.base_height), so its posts, crane, lamps and shadow are there (the
## ball's shadow on the roof of a vehicle passing under it), and the map
## marks it on that road's lanes. It acts on the vehicles of that road and on
## a rider on their roofs exactly as on the main road: the plan, the route
## search and the bot add the deck's height (a plan vehicle's `y`). A ball
## that knocks a vehicle of an upper road off its inner edge (down onto the
## main road) is a validator failure: swing it from the other side.
##
## Difficulty: like every timed hazard the cycle runs 20 % slower on Easy and
## 15 % faster on Brutal (LevelPlan); for these the warning also grows 20 % on
## Easy (scaled()), so Easy widens the windows and the warnings and Brutal
## tightens the windows; the warning never drops under MIN_WARN.
##
## The validator (warnings(), findings()): warning >= MIN_WARN s scaled by the
## difficulty, a dark gap before every warning (no kill without a warning),
## a beam that reads at speed, and no knock into a lane where a vehicle drives
## (that would be a free collision the plan cannot follow).
class_name LevelAbove
extends RefCounted

const TYPES := ["laser", "drop", "wrecking_ball"]
## A beam whose top is at most this above the feet is cleared by a single jump
## (the jump rises 1.9 m; this keeps the body clear long enough at speed).
const HOP_CLEAR := 1.4
## Metres of road beside the outer lane where a laser's emitter post stands.
const POST_OUT := 1.6
## The same over an upper road: on its shoulder (Road.SHOULDER 1.2 m), not past its edge.
const POST_OUT_UPPER := 0.75
## The least warning, in seconds, on Rush Hour (times the difficulty's scale).
const MIN_WARN := 1.0
## Seconds the plan looks ahead for a vehicle that will meet a laser.
const LOOK := 3.0
const LOOK_STEP := 0.05
## A beam this low or lower only meets wheels: nothing is cut.
const CUT_LOW := 0.3
## m/s sideways of a vehicle the ball knocks over a lane.
const KNOCK_RATE := 7.0
## Metres (beyond both bodies) that must be free in the lane a knocked vehicle goes into.
const KNOCK_ROOM := 4.0
## The least beam that reads at speed.
const MIN_THICK := 0.25
## Ticks the bot keeps its hands off in the air after a hop over a laser (a hop flies about 0.8 s).
const HOP_QUIET_TICKS := 110
## Seconds before a laser reaches it that the bot goes to a top it can hop it from.
const HOP_LOOK := 3.0
## Sub-steps of a trace frame when a fast part (a sweep, the ball) is looked at.
const SUB := 4
## Plan-vehicle keys: the window a ball knocked it in, and that a knock is under way.
const KNOCKED := "knocked"
const KNOCKING := "knocking"
const OBJECTS := ["container", "girder"]
## The girder's art (hz_falling_girder, #22): 7.2 m long (stretched across its lanes), 0.87 m deep, 1.04 m tall.
const GIRDER_DEPTH := 0.87
const GIRDER_TALL := 1.04
const CONTAINER_LENGTH := 12.0
const CONTAINER_WIDTH := 2.44
const CONTAINER_TALL := 2.6

static func owns(h: Dictionary) -> bool:
	return TYPES.has(String(h.get("type", "")))

static func param(h: Dictionary, key: String) -> Variant:
	return (h.get("params", {}) as Dictionary).get(key, LevelCatalog.HAZARDS[String(h.type)].params.get(key))

## The upper road a laser or a wrecking ball stands over ("" for the main road).
static func road_id(h: Dictionary) -> String:
	if String(h.get("type", "")) == "drop":
		return ""
	var r: Variant = param(h, "road")
	return "" if r == null else String(r)

## The road a lane is on: "" for the main road, an upper road's id, "?" for no lane.
static func lane_road(def: LevelDef, lane: int) -> String:
	if lane >= 1 and lane <= def.lanes():
		return ""
	var u := def.upper_of(lane)
	return "?" if u.is_empty() else String(u.id)

## Height of the hazard's road deck above the main road at its place (0 on the main road).
static func base(def: LevelDef, h: Dictionary) -> float:
	var r := road_id(h)
	return 0.0 if r == "" else def.upper_road(r).height(float(h.at))

## Height of a plan vehicle's (or a trace frame vehicle's) road above the main road.
static func deck(v: Dictionary) -> float:
	return float(v.get("y", 0.0)) if v.has("up") else 0.0

## Whether a vehicle in `lane` is the hazard's to judge: in its own lanes; for
## the wrecking ball also in any lane of another road (its arc decides).
static func _judges(def: LevelDef, h: Dictionary, lane: int) -> bool:
	return covers(h, lane) or (String(h.type) == "wrecking_ball" and lane_road(def, lane) != road_id(h))

static func covers(h: Dictionary, lane: int) -> bool:
	for l: Variant in h.lanes:
		if int(l) == lane:
			return true
	return false

## The x range (metres right of the driving line) its lanes cover, edge to edge.
static func span(def: LevelDef, h: Dictionary) -> Vector2:
	var x0 := INF
	var x1 := -INF
	for l: Variant in h.lanes:
		var c := def.lane_offset(float(l))
		x0 = minf(x0, c - LevelCatalog.LANE_WIDTH * 0.5)
		x1 = maxf(x1, c + LevelCatalog.LANE_WIDTH * 0.5)
	return Vector2(x0, x1)

## The active time of a cycle that holds hazard time t: [start, length, index], or [].
static func window(h: Dictionary, t: float) -> Array:
	var period := float(h.period)
	if period <= 0.0:
		return []
	var u := t - float(h.phase)
	if u < 0.0:
		return []
	var n := floori(u / period)
	var r := u - float(n) * period
	if r < float(h.active):
		return [float(h.phase) + float(n) * period, float(h.active), n]
	return []

## Plan seconds from `t` to the start of the next active time of a cycle (INF without one).
static func to_next(h: Dictionary, t: float) -> float:
	var period := float(h.period)
	if period <= 0.0:
		return INF
	var u := t - float(h.phase)
	if u < 0.0:
		return -u
	return period - fposmod(u, period)

## The difficulty's scale on the warning too (LevelPlan.make, for a hazard of
## these types without its own variant).
## Only up: on Road Rage the cycle tightens and the warning stays.
static func scaled(h: Dictionary, scale: float) -> Dictionary:
	if not owns(h) or scale <= 1.0:
		return h
	var out := h.duplicate(true)
	out.warn = float(h.warn) * scale
	return out

# ---- laser ---------------------------------------------------------------------------------

## The beam's underside and top above the road.
static func band(h: Dictionary) -> Vector2:
	var y := float(param(h, "height"))
	return Vector2(y, y + float(param(h, "thick")))

static func sweeps(h: Dictionary) -> bool:
	return String(param(h, "mode")) == "sweep"

## A sweeping laser's post: x (metres right of the driving line).
static func post_x(def: LevelDef, h: Dictionary) -> float:
	var sp := span(def, h)
	var out := post_out(h)
	return sp.x - out if String(param(h, "side")) == "left" else sp.y + out

## Metres beyond its outer lanes' edges where a laser's posts stand.
static func post_out(h: Dictionary) -> float:
	return POST_OUT if road_id(h) == "" else POST_OUT_UPPER

## The beam's angle about its post (radians, positive turns it ahead on the
## far side) at hazard time t, during an active time; 0 for a pulse.
static func sweep_angle(h: Dictionary, t: float) -> float:
	var w := window(h, t)
	if w.is_empty() or not sweeps(h):
		return 0.0
	var u := (t - float(w[0])) / float(w[1])
	var across := pingpong(u * int(param(h, "passes")), 1.0)
	var arc := deg_to_rad(float(param(h, "arc")))
	return arc * (1.0 - 2.0 * across) * (1.0 if int(w[2]) % 2 == 0 else -1.0)

## Metres ahead of `at` where the beam crosses the line x at hazard time t
## while in its cycle (NAN outside one). If the simulation has confirmed
## the beam is live, a fixed pulse can also be fired by a vehicle event
## outside that cycle. Only a sweep needs the cycle to know its angle.
static func beam_z(def: LevelDef, h: Dictionary, x: float, t: float, live := false) -> float:
	if live and not sweeps(h):
		return 0.0
	if window(h, t).is_empty():
		return NAN
	if not sweeps(h):
		return 0.0
	return absf(x - post_x(def, h)) * tan(sweep_angle(h, t))

## The farthest the beam gets from `at` along the road over its lanes.
static func reach(def: LevelDef, h: Dictionary) -> float:
	if not sweeps(h):
		return float(param(h, "thick")) * 0.5
	var sp := span(def, h)
	var far := maxf(absf(sp.x - post_x(def, h)), absf(sp.y - post_x(def, h)))
	return far * tan(deg_to_rad(float(param(h, "arc"))))

## Seconds from plan time `now` (within LOOK) at which the beam first meets the
## body of plan vehicle `v` driving on at its speed, or -1.
static func laser_meet(sim: LevelSim, h: Dictionary, v: Dictionary) -> float:
	var speed := maxf(float(v.v), 0.0)
	var half := float(v.half)
	var t := 0.0
	while t <= LOOK + 0.0001:
		var at := sim.time + t
		if sim.hazard_state(h, at) == "active":
			var z := beam_z(sim.plan.def, h, float(v.side), sim.hazard_time(at), true)
			var s := float(v.s) + speed * t
			if not is_nan(z) and absf(float(h.at) + z - s) <= half:
				return t
		t += LOOK_STEP
	return -1.0

# ---- wrecking ball ---------------------------------------------------------------------------

## The wrecking crane's art (hz_wrecking_ball, design notes) at chain 6.12 m:
## the pivot 9.0 m above the road, the ball 1.44 m in radius, the mast 7.1 m
## to the side of the pivot. Another chain scales all of it.
const BALL_CHAIN := 6.12
const BALL_PIVOT := 9.0
const BALL_RADIUS := 1.44
const BALL_MAST := 7.1

## The ball's swing: pivot x and height (above its own road's deck), chain
## length, largest angle, radius, the art's scale, and `base`: that deck's
## height above the main road (0 on the main road).
static func ball_geo(def: LevelDef, h: Dictionary) -> Dictionary:
	var sp := span(def, h)
	var chain := float(param(h, "chain"))
	var k := chain / BALL_CHAIN
	var half := (sp.y - sp.x) * 0.5 + float(param(h, "reach"))
	return {"px": (sp.x + sp.y) * 0.5, "py": BALL_PIVOT * k, "chain": chain, "scale": k,
		"amax": asin(clampf(half / chain, 0.05, 0.95)), "r": BALL_RADIUS * k, "base": base(def, h)}

## Keep the one-hit guard per crossing, including on the return trip.
static func swing_key(h: Dictionary, t: float) -> String:
	var w := window(h, t)
	if w.is_empty():
		return ""
	var passage := floori((t - float(w[0])) * int(param(h, "passes")) / float(w[1]))
	return "%s|%d|%d" % [h.id, int(w[2]), passage]

## Where the ball is at hazard time t: Vector3(x, y of its centre above the
## MAIN road (its deck's height included), the sideways way it moves in the
## current or last swing: +1 right, -1 left).
static func ball_pose(def: LevelDef, h: Dictionary, t: float) -> Vector3:
	var g := ball_geo(def, h)
	var start := 1.0 if String(param(h, "side")) == "right" else -1.0
	var period := maxf(float(h.period), 0.01)
	var u := t - float(h.phase)
	var n := 0
	var f := 0.0
	if u >= 0.0:
		n = floori(u / period)
		f = clampf((u - float(n) * period) / maxf(float(h.active), 0.01), 0.0, 1.0)
	# Swing n goes from sign*amax to -sign*amax; before the first it waits at the start side.
	var sgn := start * (1.0 if posmod(n, 2) == 0 else -1.0)
	var passes := int(param(h, "passes"))
	var progress := f * passes
	var pass_index := mini(floori(progress), passes - 1)
	if pass_index % 2 == 1:
		sgn = -sgn
	# A powered series accelerates into each crossing and brakes at the
	# ends. Keep the velocity continuous through every reversal.
	var fraction := progress - pass_index
	if passes > 1:
		fraction = smoothstep(0.0, 1.0, fraction)
	var theta := float(g.amax) * sgn * cos(PI * fraction)
	# Take up the slack before releasing the weight. The small wind-up
	# stays outside the strike arc. Both ends meet the held pose at rest.
	var warning := float(h.warn)
	var remaining := to_next(h, t)
	if warning > 0.0 and remaining <= warning and (u < 0.0 or f >= 1.0):
		var pull := sin(PI * remaining / warning)
		theta += signf(theta) * minf(0.14, PI * 0.48 - absf(theta)) * pull * pull
	return Vector3(float(g.px) + float(g.chain) * sin(theta), float(g.base) + float(g.py) - float(g.chain) * cos(theta), -sgn)

## Does the ball (a sphere at `pose` of radius r, at `at` along the road)
## meet the box x0..x1, s0..s1, y0..y1?
static func sphere_box(pose: Vector3, r: float, at: float, x0: float, x1: float, s0: float, s1: float, y0: float, y1: float) -> bool:
	var dx := maxf(maxf(x0 - pose.x, pose.x - x1), 0.0)
	var dy := maxf(maxf(y0 - pose.y, pose.y - y1), 0.0)
	var ds := maxf(maxf(s0 - at, at - s1), 0.0)
	return dx * dx + dy * dy + ds * ds <= r * r

# ---- drop ------------------------------------------------------------------------------------

## The footprint of one landed piece in each lane: [{lane, x, s0, s1, kind}].
static func drop_pieces(def: LevelDef, h: Dictionary) -> Array:
	var out: Array = []
	var girder := String(param(h, "object")) == "girder"
	var half := GIRDER_DEPTH * 0.5 if girder else CONTAINER_LENGTH * 0.5
	for l: Variant in h.lanes:
		out.append({"lane": int(l), "x": def.lane_offset(float(l)), "s0": float(h.at) - half, "s1": float(h.at) + half,
			"kind": "girder" if girder else "container"})
	return out

# ---- the data check (LevelDef._check_hazards) ---------------------------------------------------

static func check(def: LevelDef, h: Dictionary, out: Array[String]) -> void:
	if not owns(h):
		return
	var what := "hazard '%s'" % h.id
	var road := road_id(h)
	if road == "":
		for l: Variant in h.lanes:
			if not def.upper_of(int(l)).is_empty():
				out.append("%s: a %s stands on the main road's lanes, not on lane %d of an upper road%s" % [what, h.type, int(l),
					"" if String(h.type) == "drop" else " (over an upper road it names it: .param(\"road\", id))"])
	else:
		_check_road(def, h, road, what, out)
	# End opposite the start so the next cycle can return from there.
	if String(h.type) in ["laser", "wrecking_ball"]:
		var passes := float(param(h, "passes"))
		if passes < 1.0 or passes != floorf(passes) or int(passes) % 2 == 0:
			out.append("%s: passes must be a positive odd count" % what)
	match String(h.type):
		"laser":
			if not ["pulse", "sweep"].has(String(param(h, "mode"))):
				out.append("%s: mode '%s' is pulse or sweep" % [what, param(h, "mode")])
			if not ["left", "right"].has(String(param(h, "side"))):
				out.append("%s: side '%s' is left or right" % [what, param(h, "side")])
			if float(param(h, "height")) < 0.0 or float(param(h, "thick")) <= 0.0:
				out.append("%s: height %s and thick %s must be 0 or more and above 0" % [what, param(h, "height"), param(h, "thick")])
			if float(param(h, "arc")) <= 0.0 or float(param(h, "arc")) >= 75.0:
				out.append("%s: arc %s degrees is above 0 and under 75" % [what, param(h, "arc")])
			if float(h.period) <= 0.0:
				out.append("%s: a laser needs .cycle(period, active) (an event may switch it on or off)" % what)
		"wrecking_ball":
			if not ["left", "right"].has(String(param(h, "side"))):
				out.append("%s: side '%s' is left or right (where the ball waits before its first swing)" % [what, param(h, "side")])
			if float(h.period) <= 0.0:
				out.append("%s: a wrecking ball needs .cycle(period, active): each active time is one swing across" % what)
			if float(param(h, "chain")) < 3.0:
				out.append("%s: chain %s m: at least 3 m (the crane scales with it)" % [what, param(h, "chain")])
		"drop":
			if not OBJECTS.has(String(param(h, "object"))):
				out.append("%s: object '%s' is one of %s" % [what, param(h, "object"), OBJECTS])
			if not ["side", "over"].has(String(param(h, "crane"))):
				out.append("%s: crane '%s' is side or over" % [what, param(h, "crane")])

## A laser or a wrecking ball over an upper road: the road exists, its lanes
## are all that road's, and it stands where the road runs beside the main one.
static func _check_road(def: LevelDef, h: Dictionary, road: String, what: String, out: Array[String]) -> void:
	var spec := {}
	var names: Array = []
	for u: Dictionary in def.data.road.get("upper", []):
		names.append(String(u.id))
		if String(u.id) == road:
			spec = u
	if spec.is_empty():
		out.append("%s: road '%s' is not an upper road of this level (%s)" % [what, road, ", ".join(names) if not names.is_empty() else "it has none"])
		return
	var first := 1 - int(spec.lanes) if String(spec.side) == "left" else def.lanes() + 1
	for l: Variant in h.lanes:
		if lane_road(def, int(l)) != road:
			out.append("%s: lane %d is not on the upper road '%s' (its lanes are %d to %d)" % [what, int(l), road, first, first + int(spec.lanes) - 1])
	var u := def.upper_road(road)
	if float(h.at) < u.from or float(h.at) > u.to:
		out.append("%s: at %.0f m the upper road '%s' is not beside the main road (it is from %.0f to %.0f m)" % [what, float(h.at), road, u.from, u.to])

# ---- the plan (LevelSim.step, after the vehicles moved) -----------------------------------------

static func step(sim: LevelSim) -> void:
	for h: Dictionary in sim.plan.hazards:
		match String(h.type):
			"laser":
				_laser_step(sim, h)
			"drop":
				_drop_step(sim, h)
			"wrecking_ball":
				_ball_step(sim, h)
	for v: Dictionary in sim.vehicles:
		if v.has(KNOCKING) and absf(float(v.side) - sim.plan.lane_offset(float(v.home))) < 0.05:
			v.erase(KNOCKING)
			v.erase("side_rate")

## A vehicle a hazard here can meet: on the main road, or on an upper road
## where that runs beside it (`off` before it joins and after it leaves).
static func _road_vehicle(v: Dictionary) -> bool:
	return not (v.has("fixture") or v.has("prop") or bool(v.get("off", false)) or v.has("on")
		or v.has(LevelCrossing.KEY) or v.has("fly") or v.has("gone"))

static func _laser_step(sim: LevelSim, h: Dictionary) -> void:
	var far := reach(sim.plan.def, h)
	var lift := base(sim.plan.def, h)
	for v: Dictionary in sim.vehicles:
		if not _road_vehicle(v) or bool(v.wreck) or v.has("doom_t"):
			continue
		var b := band(h) + Vector2.ONE * (lift - deck(v))        # the beam above this vehicle's own road
		var top := float(LevelCatalog.VEHICLES[String(v.kind)].top)
		if b.x >= top - 0.05 or b.y <= CUT_LOW:
			continue        # over its roof, or under its body
		if not covers(h, sim.plan.def.lane_at(float(v.side))):
			continue
		var ahead := float(h.at) - far - (float(v.s) + float(v.half))
		if ahead > maxf(float(v.v), 0.0) * LOOK + 1.0 or float(v.s) - float(v.half) > float(h.at) + far:
			continue
		var t := laser_meet(sim, h, v)
		if t < 0.0:
			continue
		sim._doom(v, t, "cut by laser %s" % h.id)
		v[LevelHold.ROOF_UNTIL] = sim.time + t
		sim.log.append({"t": sim.time, "what": "cut", "id": v.id, "why": "laser %s cuts it at %.1f s (beam %.1f-%.1f m, roof %.1f m)" % [h.id, sim.time + t, b.x, b.y, top]})

static func _drop_step(sim: LevelSim, h: Dictionary) -> void:
	if sim.hazard_state(h) != "active" or sim.hazard_state(h, sim.time - LevelPlan.DT) == "active":
		return          # it lands on the step it turns active
	var pieces := drop_pieces(sim.plan.def, h)
	for v: Dictionary in sim.vehicles:
		if v.has("prop") or v.has("fixture") or v.has("up") or v.has("gone") or v.has(LevelCrossing.KEY):
			continue
		for p: Dictionary in pieces:
			if absf(float(v.side) - float(p.x)) < LevelCatalog.LANE_WIDTH * 0.5 + 0.9 \
					and float(v.s) + float(v.half) >= float(p.s0) and float(v.s) - float(v.half) <= float(p.s1):
				v.gone = "crushed by %s" % h.id
				v[LevelHold.ROOF_UNTIL] = sim.time
				sim.log.append({"t": sim.time, "what": "crushed", "id": v.id, "why": "the %s of %s landed on it" % [param(h, "object"), h.id]})
				break
	for p: Dictionary in pieces:
		var id := "%s.%d" % [h.id, int(p.lane)]
		if not sim.find(id).is_empty():
			continue
		var half := (float(p.s1) - float(p.s0)) * 0.5
		sim.vehicles.append({"id": id, "flow": "", "k": 0, "kind": String(p.kind), "s": float(h.at), "side": float(p.x),
			"lane": int(p.lane), "home": int(p.lane), "v": 0.0, "base_speed": 0.0, "cruise": 0.0, "half": half, "wreck": true,
			"wreck_t": sim.time, "why": "landed", "keep": 0.0, "off": false, "prop": true, "doom_stop": true})
		sim.log.append({"t": sim.time, "what": "landed", "id": id, "why": "hazard %s" % h.id})

static func _ball_step(sim: LevelSim, h: Dictionary) -> void:
	if sim.hazard_state(h) != "active":
		return
	var t := sim.hazard_time()
	var key := swing_key(h, t)
	if key.is_empty():
		return
	var def := sim.plan.def
	var r := float(ball_geo(def, h).r)
	for v: Dictionary in sim.vehicles:
		if not _road_vehicle(v) or String(v.get(KNOCKED, "")) == key or v.has(LevelHold.ORDER):
			continue
		var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
		var x := float(v.side)
		var hw := float(spec.width) * 0.5
		var y0 := deck(v)
		var met := false
		var dir := 0.0
		for k in SUB:
			var tk := t - LevelPlan.DT * float(SUB - 1 - k) / float(SUB)
			var pose := ball_pose(def, h, tk)
			var s := float(v.s) - float(v.v) * (t - tk)
			if sphere_box(pose, r, float(h.at), x - hw, x + hw, s - float(v.half), s + float(v.half), y0 + 0.4, y0 + float(spec.top)):
				met = true
				dir = pose.z
				break
		if not met:
			continue
		v[KNOCKED] = key
		var from := def.lane_at(x)
		var lane := from + int(dir)
		if lane_road(def, lane) != lane_road(def, from):
			# Over the edge of its road: the leave family's swerve off, from now, its roof gone.
			var road := "the %s road" % v.up if v.has("up") else "the road"
			v[LevelHold.ORDER] = {"warn_t": sim.time, "t": sim.time, "move": "swerve_off", "dir": dir, "why": "knocked off by %s" % h.id}
			v[LevelHold.ROOF_UNTIL] = sim.time
			sim.log.append({"t": sim.time, "what": "knock", "id": v.id, "why": "%s knocks it off %s to the %s" % [h.id, road, "right" if dir > 0.0 else "left"]})
			if v.has("up") and dir * def.upper_road(String(v.up)).side_sign < 0.0:
				sim.log.append({"t": sim.time, "what": "knock_down", "id": v.id, "why": "%s knocks it off the inner edge of %s, down onto the main road" % [h.id, road]})
			continue
		v.home = lane
		v.lane = lane
		v.side_rate = KNOCK_RATE
		v[KNOCKING] = true
		sim.log.append({"t": sim.time, "what": "knock", "id": v.id, "why": "%s knocks it into lane %d" % [h.id, lane]})
		var to_x := def.lane_offset(float(lane))
		for o: Dictionary in sim.vehicles:
			if String(o.id) == String(v.id) or not (_road_vehicle(o) or o.has("prop")):
				continue
			if absf(float(o.side) - to_x) < LevelSim.LANE_TOLERANCE \
					and absf(float(o.s) - float(v.s)) < float(o.half) + float(v.half) + KNOCK_ROOM:
				sim.log.append({"t": sim.time, "what": "knock_blocked", "id": v.id, "why": "%s knocks it into lane %d where %s is" % [h.id, lane, o.id]})
				break

# ---- the route search (LevelRoutes) -------------------------------------------------------------

## Whether a runner presses keys at all (the idle runners never hop).
static func _hops(runner: Dictionary) -> bool:
	return bool(runner.get("hops", int(runner.max_transfers) < 0))

## What of these kills a runner standing on `v` in this frame ("" when nothing).
static func kills(plan: LevelPlan, frame: Dictionary, v: Dictionary, spec: Dictionary, runner: Dictionary) -> String:
	if bool(v.get("off", false)) or bool(spec.get("fixture", false)):
		return ""
	var lane := plan.def.lane_at(float(v.side))
	var top := float(spec.top) + deck(v)        # the feet above the main road (an upper road's deck included)
	var front := _front(spec)
	var rear := -float(spec.length) * 0.5
	var t1 := float(frame.t)
	for h: Dictionary in plan.hazards:
		if not owns(h) or String(frame.hazards.get(h.id, "off")) != "active" or not _judges(plan.def, h, lane):
			continue
		match String(h.type):
			"laser":
				var b := band(h) + Vector2.ONE * base(plan.def, h)
				if b.x >= top + LevelCatalog.STAND_HEIGHT or b.y <= top + 0.02:
					continue        # over the head, or under the feet (a cut is the roof's end, ROOF_UNTIL)
				if _hops(runner) and b.y <= top + HOP_CLEAR:
					continue
				if bool(runner.ducks) and b.x >= top + LevelCatalog.SLIDE_HEIGHT + 0.15:
					continue
				for k in SUB:
					var tk := t1 - LevelPlan.DT * float(SUB - 1 - k) / float(SUB)
					var z := beam_z(plan.def, h, float(v.side), tk, true)
					var s := float(v.s) - float(v.v) * (t1 - tk)
					if not is_nan(z) and float(h.at) + z >= s + rear - 0.3 and float(h.at) + z <= s + front + 0.3:
						return "hit by laser %s (beam %.1f-%.1f m, roof %.1f m)" % [h.id, b.x, b.y, top]
			"drop":
				for p: Dictionary in drop_pieces(plan.def, h):
					if int(p.lane) == lane and float(v.s) + front >= float(p.s0) and float(v.s) + rear <= float(p.s1):
						return "crushed by %s" % h.id
			"wrecking_ball":
				var r := float(ball_geo(plan.def, h).r)
				var hw := float(spec.width) * 0.5
				for k in SUB:
					var tk := t1 - LevelPlan.DT * float(SUB - 1 - k) / float(SUB)
					var pose := ball_pose(plan.def, h, tk)
					var s := float(v.s) - float(v.v) * (t1 - tk)
					if not sphere_box(pose, r, float(h.at), float(v.side) - hw, float(v.side) + hw, s + rear, s + front, top, top + LevelCatalog.STAND_HEIGHT):
						continue
					if bool(runner.ducks) and pose.y - r >= top + LevelCatalog.SLIDE_HEIGHT + 0.15:
						continue        # high in its arc: slid under (no hop: what it meets, it knocks from under the feet)
					return "thrown off by wrecking ball %s" % h.id
	return ""

## Whether a transfer from `v` to `b` in this frame (window `w`) flies
## through a live beam or the ball.
static func flight_hit(plan: LevelPlan, frame: Dictionary, v: Dictionary, b: Dictionary, w: Dictionary) -> bool:
	if bool(v.get("off", false)) or bool(b.get("off", false)):
		return false
	var from_lane := plan.def.lane_at(float(v.side))
	var to_lane := plan.def.lane_at(float(b.side))
	var air := float(w.air)
	var s0 := float(v.s) + float(w.from_top[0])
	var s1 := float(b.s) + float(b.v) * air + float(w.to_top[1])
	var lo := minf(s0, float(b.s) + float(b.v) * air + float(w.to_top[0])) - 0.5
	var hi := maxf(s1, float(v.s) + float(w.from_top[1])) + 0.5
	# Heights above the main road: an upper road's deck under either vehicle counts.
	var low := minf(float(w.from_top[2]) + deck(v), float(w.to_top[2]) + deck(b))
	var high := maxf(float(w.from_top[2]) + deck(v), float(w.to_top[2]) + deck(b)) + 2.0
	for h: Dictionary in plan.hazards:
		if not owns(h) or String(frame.hazards.get(h.id, "off")) == "off":
			continue
		if not _judges(plan.def, h, from_lane) and not _judges(plan.def, h, to_lane):
			continue
		match String(h.type):
			"laser":
				var bd := band(h) + Vector2.ONE * base(plan.def, h)
				if bd.x <= low + 0.3 or bd.x >= high + LevelCatalog.STAND_HEIGHT:
					continue        # under the take-off and the landing, or high over the whole arc
				var far := reach(plan.def, h)
				if float(h.at) + far < lo or float(h.at) - far > hi:
					continue
				for k in 5:
					if not window(h, float(frame.t) + air * float(k) / 4.0).is_empty():
						return true
			"wrecking_ball":
				var r := float(ball_geo(plan.def, h).r) + 0.5
				var x0 := minf(float(v.side), float(b.side)) - 1.0
				var x1 := maxf(float(v.side), float(b.side)) + 1.0
				for k in 7:
					var tk := float(frame.t) + air * float(k) / 6.0
					if window(h, tk).is_empty():
						continue
					if sphere_box(ball_pose(plan.def, h, tk), r, float(h.at), x0, x1, lo, hi, low, high + LevelCatalog.STAND_HEIGHT):
						return true
	return false

static func _front(spec: Dictionary) -> float:
	var front := -INF
	for top: Array in spec.tops:
		front = maxf(front, float(top[1]))
	return front

# ---- the validator ---------------------------------------------------------------------------------

## Rule 3 (actionable warning), for each hazard of these types.
static func warnings(plan: LevelPlan) -> Array:
	var out: Array = []
	var scale := float(plan.rules.hazard_time_scale)
	for h: Dictionary in plan.hazards:
		if not owns(h):
			continue
		var name := "Hazard '%s' (%s, %s m)" % [h.id, h.type, _n(float(h.at))]
		var need := MIN_WARN * maxf(scale, 1.0)
		var warn := float(h.warn)
		if warn + 0.001 >= need:
			out.append(_f(true, "%s: %s s of warning before every %s (at least %s s on %s)." % [name, _n(warn), _what(h), _n(need), plan.difficulty], h.at, [h.id]))
		else:
			out.append(_f(false, "%s: only %s s of warning before %s; %s needs at least %s s. Fix: .warn(%s) or more." % [
				name, _n(warn), _what(h), plan.difficulty, _n(need), _n(ceilf(need * 10.0) / 10.0)], h.at, [h.id]))
		if float(h.period) > 0.0:
			var dark := float(h.period) - float(h.active) - warn
			if dark >= 0.2:
				out.append(_f(true, "%s: %s s dark between the end of one active time and the next warning: never a kill without a warning." % [name, _n(dark)], h.at, [h.id]))
			else:
				out.append(_f(false, "%s: the warning runs into the active time before it (period %s s, active %s s, warning %s s): the next one is not announced. Fix: a longer period or a shorter active time." % [
					name, _n(float(h.period)), _n(float(h.active)), _n(warn)], h.at, [h.id]))
		if String(h.type) == "laser" and float(param(h, "thick")) + 0.001 < MIN_THICK:
			out.append(_f(false, "%s: a beam %s m thick does not read at speed. Fix: .param(\"thick\", %s) or more." % [name, _n(float(param(h, "thick"))), _n(MIN_THICK)], h.at, [h.id]))
	return out

## Rule 5 (traffic): what these did to the vehicles, and no knock into a taken lane.
static func findings(plan: LevelPlan, traces: Array) -> Array:
	var out: Array = []
	var mine := false
	for h: Dictionary in plan.hazards:
		mine = mine or owns(h)
	if not mine:
		return out
	var seen := {}
	var counts := {}
	for pair: Array in traces:
		var tr: LevelTrace = pair[1]
		for e: Dictionary in tr.log:
			match String(e.what):
				"cut", "crushed", "knock":
					if String(pair[0]) == "the live plan":
						counts[e.what] = int(counts.get(e.what, 0)) + 1
				"knock_down":
					var key := "%s|%s|down" % [e.id, pair[0]]
					if seen.has(key):
						continue
					seen[key] = true
					out.append(_f(false, "In %s, at %s s: %s: it would fall onto the traffic below, which the plan cannot follow. Fix: swing it from the other side (.param(\"side\", ..)) so it knocks outward." % [
						pair[0], _n(float(e.t)), e.why], null, [String(e.id)]))
				"knock_blocked":
					var key := "%s|%s" % [e.id, pair[0]]
					if seen.has(key):
						continue
					seen[key] = true
					out.append(_f(false, "In %s, at %s s: %s: a free collision the plan cannot follow. Fix: an empty lane on the side the ball swings to, or a different period." % [
						pair[0], _n(float(e.t)), e.why], null, [String(e.id)]))
	if out.is_empty():
		out.append(_f(true, "Hazards from above: %d vehicle%s cut by a laser, %d crushed by a drop, %d knocked by a wrecking ball in the live plan; every knock goes into an empty lane or off the road (an upper road's outer edge)." % [
			int(counts.get("cut", 0)), "" if int(counts.get("cut", 0)) == 1 else "s", int(counts.get("crushed", 0)), int(counts.get("knock", 0))]))
	return out

static func _what(h: Dictionary) -> String:
	match String(h.type):
		"laser":
			return "beam (a charge-up flash, a hum)"
		"drop":
			return "drop (a shadow, the crane's lamp, a creak)"
	return "swing (the boom's lamp, the ball's shadow)"

static func _f(ok: bool, text: String, at: Variant = null, ids: Array = []) -> Dictionary:
	return {"ok": ok, "text": text, "at": null if at == null else snappedf(float(at), 0.1), "t": null, "ids": ids}

static func _n(x: float) -> String:
	return String.num(snappedf(x, 0.01))

# ---- the map (MapStrip) ------------------------------------------------------------------------

const MAP_RED := "#d6336c"
const MAP_DARK := "#7a1d3f"

## Each hazard of these types on the strip: a laser's beam line across its
## lanes (a fan for a sweep) with the answer for a van's roof, a drop's
## footprint with an arrow down, the ball's arc across the lanes.
static func draw_marks(strip: MapStrip, s0: float, s1: float, road_top: float) -> void:
	for h: Dictionary in strip.plan.hazards:
		if not owns(h) or float(h.at) < s0 - 20.0 or float(h.at) > s1 + 20.0:
			continue
		var lanes: Array = h.lanes
		if lanes.is_empty():
			continue
		var lo := 1 << 20
		var hi := -1
		for l: Variant in lanes:
			lo = mini(lo, int(l))
			hi = maxi(hi, int(l))
		var y0 := strip.y_of_lane(float(lo) - 0.5, road_top)
		var y1 := strip.y_of_lane(float(hi) + 0.5, road_top)
		var x := strip.x_of(float(h.at), s0)
		strip.svg.open("above-%s" % MapSvg.safe_id(String(h.id)))
		match String(h.type):
			"laser":
				var b := band(h)
				if sweeps(h):
					var far := strip.x_of(float(h.at) + reach(strip.plan.def, h), s0) - x
					var py := y0 - 6.0 if String(param(h, "side")) == "left" else y1 + 6.0
					var oy := y1 if String(param(h, "side")) == "left" else y0
					strip.svg.polygon(PackedVector2Array([Vector2(x, py), Vector2(x - far, oy), Vector2(x + far, oy)]), "#ffd0de", MAP_RED, 1.0, "3 2")
					strip.svg.circle(x, py, 3.0, MAP_RED)
				for k in 2:
					strip.svg.line(x - 1.5 + 3.0 * float(k), y0 - 4.0, x - 1.5 + 3.0 * float(k), y1 + 4.0, MAP_RED, 1.6)
				strip.svg.text(x + 4.0, y0 - 6.0, "laser%s %s-%s m: %s" % [_over(h), _n(b.x), _n(b.y), answer(h, float(LevelCatalog.VEHICLES.van.top))], 10.0, MAP_DARK, "start", true)
			"drop":
				for p: Dictionary in drop_pieces(strip.plan.def, h):
					var px0 := strip.x_of(float(p.s0), s0)
					var px1 := strip.x_of(float(p.s1), s0)
					var ly := strip.y_of_lane(float(p.lane), road_top)
					strip.svg.rect(px0, ly - 7.0, maxf(px1 - px0, 2.0), 14.0, "#ffe3e3", MAP_RED, 1.4, "4 2")
				strip.svg.path("M %s %s L %s %s M %s %s L %s %s L %s %s" % [MapSvg.n(x), MapSvg.n(y0 - 14.0), MapSvg.n(x), MapSvg.n(y0 - 3.0),
					MapSvg.n(x - 3.5), MapSvg.n(y0 - 6.5), MapSvg.n(x), MapSvg.n(y0 - 2.5), MapSvg.n(x + 3.5), MapSvg.n(y0 - 6.5)], "none", MAP_RED, 1.6)
				strip.svg.text(x + 5.0, y0 - 6.0, "drop: %s from a crane %s" % [param(h, "object"), "beside the road" if String(param(h, "crane")) == "side" else "over the road"], 10.0, MAP_DARK, "start", true)
			"wrecking_ball":
				strip.svg.path("M %s %s Q %s %s %s %s" % [MapSvg.n(x - 6.0), MapSvg.n(y0 - 4.0), MapSvg.n(x + 8.0), MapSvg.n((y0 + y1) * 0.5), MapSvg.n(x - 6.0), MapSvg.n(y1 + 4.0)],
					"none", MAP_RED, 1.6, "4 2")
				strip.svg.circle(x + 1.0, (y0 + y1) * 0.5, 4.5, MAP_RED, MAP_DARK, 1.0)
				var passes := int(param(h, "passes"))
				var swings := "one swing" if passes == 1 else "%d swings" % passes
				strip.svg.text(x + 8.0, y0 - 6.0, "wrecking ball%s: %s every %s s" % [_over(h), swings, _n(float(h.period))], 10.0, MAP_DARK, "start", true)
		strip.svg.close()

## " over the <id> road" for a hazard over an upper road, else "".
static func _over(h: Dictionary) -> String:
	return "" if road_id(h) == "" else " over the %s road" % road_id(h)

## What a laser asks of a rider whose feet are at `top`: "jump", "slide",
## "nothing" (over the head) or "leave" (it cuts the roof, or neither works).
static func answer(h: Dictionary, top: float) -> String:
	var b := band(h)
	if b.x >= top + LevelCatalog.STAND_HEIGHT:
		return "over a van's roof" if is_equal_approx(top, float(LevelCatalog.VEHICLES.van.top)) else "nothing"
	if b.y <= top + 0.02 or b.x < top - 0.05:
		return "cuts a van, leave it" if is_equal_approx(top, float(LevelCatalog.VEHICLES.van.top)) else "leave"
	if b.y <= top + HOP_CLEAR:
		return "jump it from a van" if is_equal_approx(top, float(LevelCatalog.VEHICLES.van.top)) else "jump"
	if b.x >= top + LevelCatalog.SLIDE_HEIGHT + 0.15:
		return "slide under it on a van" if is_equal_approx(top, float(LevelCatalog.VEHICLES.van.top)) else "slide"
	return "leave"

# ---- the bot (BotWorld, LevelBot) ---------------------------------------------------------------

## BotWorld._init: every laser is a beam the bot's duck rules know (a timed
## one: live while the plan says active), marked `laser` so the hop rule
## (bot_hops, bot_hop) takes the ones a jump clears.
static func bot_beams(w: BotWorld) -> void:
	for h: Dictionary in w.run.plan.hazards:
		if String(h.type) != "laser":
			continue
		var sp := span(w.run.def, h)
		var at := float(h.at)
		var b := band(h)
		var road_y := w.road.path.point(at).y + base(w.run.def, h)       # over an upper road: its deck
		w.beams.append({"id": String(h.id), "h": h, "s": at, "lo": sp.x - 0.6, "hi": sp.y + 0.6, "road_y": road_y,
			"clearance": b.x, "depth": maxf(reach(w.run.def, h) * 2.0, float(param(h, "thick"))), "top": road_y + b.y,
			"deep": false, "fixed": false, "laser": true})

## LevelBot's beam rules: a laser beam whose top is at most HOP_CLEAR over
## feet at world height `feet` is the hop rule's, not the duck rule's.
static func bot_hops(beam: Dictionary, feet: float) -> bool:
	return beam.has("laser") and float(beam.top) - feet <= HOP_CLEAR

## For a laser beam over vehicle `car`: -1 when feet at world height `feet`
## hop it, else the index of a top in `reach` (the tops walkable from here)
## a hop clears it from, else -2 (the duck rules then deal with it).
static func bot_hop_spot(car: Dictionary, reach: Array, beam: Dictionary, feet: float) -> int:
	if not beam.has("laser"):
		return -2
	if bot_hops(beam, feet):
		return -1
	var best := -2
	for k: int in reach:
		var sp: Dictionary = car.spots[k]
		if float(sp.top) < float(beam.top) - 0.3 and bot_hops(beam, float(sp.top)) and (best < 0 or float(sp.top) > float(car.spots[best].top)):
			best = k
	return best

## LevelBot._ground: the goal on this vehicle while a live laser that a hop
## clears only from another of its tops comes within HOP_LOOK seconds: onto
## that top (the highest), in line with where the runner is.
static func bot_goal(w: BotWorld, car: Dictionary, reach: Array, goal: Vector2) -> Vector2:
	var p: Vector2 = w.me.p
	for beam: Dictionary in w.beams:
		if not beam.has("laser") or p.y < float(beam.lo) or p.y > float(beam.hi):
			continue
		var k := bot_hop_spot(car, reach, beam, float(w.me.y))
		if k == -2:
			continue
		var eta := w.eta(beam, p.x, car)
		if eta < -0.3 or eta > HOP_LOOK or not w.beam_live(beam, maxf(eta, 0.0)):
			continue
		if k == -1:
			k = int(w.me.spot)          # hop-able here: stay on this top (not on, say, a lower cab in front)
			if k < 0:
				return goal
			p = goal
		var sp: Dictionary = car.spots[k]
		return Vector2(clampf(p.x, float(sp.a0) + 0.6, maxf(float(sp.a1) - 0.6, float(sp.a0) + 0.6)), clampf(p.y, float(sp.b0) + 0.4, maxf(float(sp.b1) - 0.4, float(sp.b0) + 0.4)))
	return goal

## LevelBot._ground: true on the tick to press jump straight up so a laser
## beam passes under the feet (the top of the single jump about where it passes).
static func bot_hop(w: BotWorld, car: Dictionary) -> bool:
	var me := w.me
	var p: Vector2 = me.p
	var feet := float(me.y)
	var player := w.game.player
	var speed := player.linear_velocity.dot(w.road.path.forward(p.x))
	for beam: Dictionary in w.beams:
		if not beam.has("laser") or not bot_hops(beam, feet) or float(beam.top) <= feet + 0.02:
			continue
		if p.y < float(beam.lo) or p.y > float(beam.hi) or bool(car.get("fixture", false)):
			continue
		var h: Dictionary = beam.h
		if absf(float(h.at) - p.x) > 40.0:
			continue
		var need := float(beam.top) - feet + 0.15
		var up := Player.JUMP_SPEED
		var peak := up * up / (2.0 * BotJump.G_UP)
		if need >= peak:
			continue
		var t_up := (up - sqrt(up * up - 2.0 * BotJump.G_UP * need)) / BotJump.G_UP
		var t_down := up / BotJump.G_UP + sqrt(2.0 * (peak - need) / BotJump.G_DOWN)
		var mid := (t_up + t_down) * 0.5
		var crossing := (Player.RADIUS + float(param(h, "thick")) * 0.5 + 0.1) / maxf(absf(speed), 1.0)
		var t := 0.0
		while t <= mid + 0.1:
			var live := w.run.sim.hazard_state(h, w.run.clock + t) == "active"
			var z := beam_z(w.run.def, h, p.y, w.run.hazard_clock + t, live)
			if live and not is_nan(z) \
					and absf(p.x + speed * t - (float(h.at) + z)) <= Player.RADIUS + float(param(h, "thick")) * 0.5 + 0.1:
				return t <= mid + w.dt and t + crossing >= t_up
			t += w.dt
	return false

## BotWorld._read_fire: a drop's footprint while it hangs (its landing time),
## and the stretch of each lane the ball will cross in its next swing (when).
static func bot_drops(w: BotWorld) -> void:
	var run := w.run
	if run.sim == null:
		return
	for h: Dictionary in run.plan.hazards:
		match String(h.type):
			"drop":
				var st := run.sim.hazard_state(h, run.clock)
				if st != "warn":
					continue
				var t := 0.0
				while t < float(h.warn) + 0.2 and run.sim.hazard_state(h, run.clock + t) != "active":
					t += w.dt
				for p: Dictionary in drop_pieces(run.def, h):
					var x := float(p.x)
					var half := LevelCatalog.LANE_WIDTH * 0.5
					w.drops.append({"id": String(h.id), "a0": float(p.s0), "a1": float(p.s1), "lo": x - half, "hi": x + half, "t": t,
						"what": "the %s" % p.kind})
			"wrecking_ball":
				if run.sim.hazard_state(h, run.clock) == "off" and run.sim.hazard_state(h, run.clock + 3.0) == "off":
					continue
				var r := float(ball_geo(run.def, h).r)
				var lanes: Array = (h.lanes as Array).duplicate()
				for l: int in run.def.all_lanes():
					if lane_road(run.def, l) != road_id(h):
						lanes.append(l)        # another road's lane: where the arc reaches a roof there
				for l: Variant in lanes:
					var x := run.def.lane_offset(float(l))
					var own := covers(h, int(l))
					var dk := run.def.lane_height(int(l), float(h.at))
					var t := 0.0
					while t <= 4.0:
						var hz_t := run.hazard_clock + t
						if not window(h, hz_t).is_empty() and run.sim.hazard_state(h, run.clock + t) == "active":
							var pose := ball_pose(run.def, h, hz_t)
							if absf(pose.x - x) <= r + LevelCatalog.LANE_WIDTH * 0.5 \
									and (own or (pose.y - r <= dk + float(LevelCatalog.VEHICLES.van.top) + LevelCatalog.STAND_HEIGHT and pose.y + r >= dk + 0.4)):
								w.drops.append({"id": String(h.id), "a0": float(h.at) - r, "a1": float(h.at) + r,
									"lo": x - LevelCatalog.LANE_WIDTH * 0.5, "hi": x + LevelCatalog.LANE_WIDTH * 0.5, "t": t,
									"what": "the wrecking ball", "does": "swings through it"})
								break
						t += 0.05
