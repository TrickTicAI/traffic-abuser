## What the level bot knows about a crossing (LevelCrossing, LevelCrossRun):
## a cross truck is a roof that moves sideways across the main road on the
## plan clock, stands still along it, and carries a rider off the map at the
## marked line. Everything the bot does differently there is in this file;
## BotWorld and LevelBot each call it from a few single lines.
##
## The world (BotWorld): a cross body becomes a car with its true place, its
## velocity along and across the road (the plan's: it never brakes, so its
## speed across is exact, and the body is held within 0.3 m of the plan), and
## its tops turned to the way it drives (a top's length lies across the road).
## It also carries `cross` (its crossing's id), `line_in` (seconds until its
## front bumper reaches the marked line, from LevelCrossing.front_u and
## exit_u) and `u` (how far across its front is now).
##
## The moves (LevelBot), each one line there calling in here:
##   seeing       a cross car coming over is looked at from further off to the
##                side, and so are the roofs a cross car carries the runner
##                toward (coming(), in _near_cars).
##   getting on   a cross roof is a landing like any other, judged where it
##                will be when the feet come down (BotJump leads a moving
##                target in both axes, with the plan's speed across). It is a
##                landing worth making only when it leaves time to get off
##                before the line and a roof further along comes into reach
##                from it, and stays in reach a moment (way_ahead()), and when
##                the touchdown does not slide the feet into a higher top of
##                the same van, when it is the van's highest top (a cab is
##                lower and leads: the jump off from it falls short), and
##                when the van still carries the runner toward a roof ahead
##                rather than away from all of them (unsafe(), in _unsafe).
##                In the air the bot asks again (still_good(), in _air): a
##                stretched flight lands later. Held at a crossing, the runner
##                waits a short run-up behind the front of the stopped
##                vehicle (ride_goal(), in _ground).
##   the ride     on a cross roof the runner rides: at least RIDE_MIN s, and
##                on until the van has carried it to within ALIGNED (plus the
##                van's motion across over RIDE_LEAD s) of the roof it steps
##                off to (stay_value(), in _stay_value). It waits RUN_UP
##                behind the roof's leading edge so the jump off has a run
##                (ride_goal()).
##   getting off  on a cross roof the runner must leave it before the line
##                (must_leave(), in _must_leave): with LEAVE_AT seconds in
##                hand, or at once when nothing ahead will come into reach,
##                while the way back is still there. The bot then takes the
##                best roof in reach, ahead if it can, back if not.
##   the lane     a cross truck is a wall moving sideways: a flight through
##                the box it sweeps below its roof is blocked, worked out on
##                the plan clock for every cross vehicle, also those still on
##                their approach (flight_hit(), in BotWorld.flight_hits_cars,
##                as LevelCrossing.flight_hit has it for the plan).
##   the signal   the bot does not need the lamps: it knows the plan clock
##                exactly, as a player cannot (LevelCrossing.lamp_on is what
##                a player reads; the fixture's test reports it).
class_name BotCross
extends RefCounted

## Seconds a rider keeps in hand before the front reaches the line: the jump
## off must be pressed before then.
const LINE_MARGIN := 0.35
## Seconds on a cross roof the bot wants after landing: a landing with less
## time than this before the line is not made.
const STAY_MIN := 0.9
## With this many seconds left (after LINE_MARGIN) the rider leaves by any
## roof in reach, back the way it came included.
const LEAVE_AT := 1.6
## A top sloped more than this (end to end, metres) across the road is no
## landing on a cross truck: the bot's spots are flat across the road.
const MAX_TILT := 0.3

## BotWorld._add_car's first line: a cross body is read here. True when it was.
static func add_car(w: BotWorld, id: String, body: Vehicle) -> bool:
	if not body.has_meta("cross"):
		return false
	var run := w.run
	var place := run.place_of(body)
	var fwd := w.road.path.forward(place.x)
	var right := w.road.path.right(place.x)
	var pv: Dictionary = w._plan_index.get(id, {})
	var lv := body.linear_velocity
	var vel := Vector2(lv.dot(fwd), lv.dot(right))
	var kind := String(body.get_meta("plan_kind", body.kind))
	var spec: Dictionary = LevelCatalog.VEHICLES.get(kind, {})
	var speed := absf(vel.y)
	var u := NAN
	var line_in := INF
	if run.cross != null:
		u = run.cross.plan_front(id)
	var c := LevelCrossing.find(run.def, String(body.get_meta("cross")))
	if not pv.is_empty():
		# The plan's motion: straight across at its stream's speed, nothing along the road.
		vel = Vector2(0.0, float(pv.get("vs", vel.y)))
		speed = absf(vel.y)
	if not is_nan(u) and not c.is_empty() and speed > 0.1:
		line_in = (LevelCrossing.exit_u(run.def, c) - u) / speed
	elif pv.is_empty():
		line_in = 0.0                 # past the line (or not in the plan): it is going
	var car := {"id": id, "body": body, "kind": body.kind, "shapes": BotShapes.of(body), "s": place.x, "d": place.y,
		"vel": vel, "vy": lv.y, "half": float(spec.get("width", 2.5)) * 0.5,
		"wreck": body.is_wreck, "leaving": pv.is_empty() or line_in <= 0.0,
		"exit_at": INF, "spots": [], "fixture": false, "go_in": INF, "go_accel": 3.0, "doom_in": INF,
		"caution": false, "flying": false, "changing": false, "short_at": INF,
		"cross": String(body.get_meta("cross")), "line_in": line_in, "u": u}
	var xf := body.global_transform
	var o := xf.origin
	var list: Array = car.shapes.spots
	for i in list.size():
		var sp: Dictionary = list[i]
		# The top's four corners on the road's ruler: its length lies across the road.
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for corner: Vector2 in [Vector2(sp.x0, sp.z0), Vector2(sp.x1, sp.z0), Vector2(sp.x0, sp.z1), Vector2(sp.x1, sp.z1)]:
			var rel := xf * Vector3(corner.x, float(sp.y0), corner.y) - o
			var q := Vector2(place.x + rel.dot(fwd), place.y + rel.dot(right))
			lo = lo.min(q)
			hi = hi.max(q)
		var ctr := xf * Vector3((float(sp.x0) + float(sp.x1)) * 0.5, (float(sp.y0) + float(sp.y1)) * 0.5, (float(sp.z0) + float(sp.z1)) * 0.5)
		var tilt := absf(float(sp.y1) - float(sp.y0))
		var entry := {"id": id, "i": i, "name": sp.name, "a0": lo.x, "a1": hi.x, "b0": lo.y, "b1": hi.y,
			"sc": (lo.x + hi.x) * 0.5, "yc": ctr.y, "slope": 0.0, "vy": lv.y, "vel": vel, "top": ctr.y + tilt * 0.5}
		if tilt > MAX_TILT:
			entry.hidden = true
		car.spots.append(entry)
	w.cars.append(car)
	w.by_id[id] = car
	return true

## LevelBot._near_cars: what moves across the road toward the runner is in
## sight from further off to the side than the bot looks otherwise, because
## it is where the two will meet that matters: a cross car coming over, and,
## for a runner riding one, the roofs it is carried toward. `me` is
## BotWorld.me (its `frame` is the velocity of the roof stood on or left).
static func coming(c: Dictionary, me: Dictionary) -> bool:
	var closing := (c.vel as Vector2).y - (me.frame as Vector2).y
	if absf(closing) < 1.0:
		return false
	var off := (me.p as Vector2).y - float(c.d)
	return off * closing > 0.0 and absf(off) < LevelBot.LOOK_RANGE_SIDE + absf(closing) * SIGHT_TIME

## LevelBot._stay_value's first line, on a cross roof: what standing on it is
## worth (as _stay_value has it), and far more while the van is still
## carrying the runner across toward a roof further along the road that it
## is not yet in front of: the ride. A person rides the van until the roof
## ahead is in front of them and steps off then, not at the first moment a
## long diagonal leap would do; the step-off is the easy jump, and the ride
## is what the crossing is. must_leave() still ends the ride.
static func stay_value(bot: LevelBot, car: Dictionary, reach: Array) -> float:
	var front := -INF
	for k: int in reach:
		front = maxf(front, float((car.spots[k] as Dictionary).a1))
	var base := front + (car.vel as Vector2).x * float(bot._p.horizon)
	var g := ride_gap(bot, car)
	# The jump off is a flight of about RIDE_LEAD s, and the van's motion across goes with it.
	var riding := _riding_for(bot, car)
	if g > ALIGNED + absf((car.vel as Vector2).y) * RIDE_LEAD or riding < RIDE_MIN:
		return base + RIDE_WORTH
	return base

## Seconds the runner has stood on this cross van, as stay_value has seen
## it: kept per van on the bot as metadata (this class holds no state).
## stay_value is not asked every tick, nor only about the van underfoot, and a
## jump off and back onto the same van takes longer than RIDE_GONE ticks.
static func _riding_for(bot: LevelBot, car: Dictionary) -> float:
	var rides: Dictionary = bot.get_meta(&"cross_rides", {})
	var id := String(car.id)
	var seen: Dictionary = rides.get(id, {})
	if seen.is_empty() or bot._ticks - int(seen.tick) > RIDE_GONE:
		seen = {"since": bot._ticks, "tick": bot._ticks}
	seen.tick = bot._ticks
	rides[id] = seen
	bot.set_meta(&"cross_rides", rides)
	return float(bot._ticks - int(seen.since)) * Engine.time_scale / float(Engine.physics_ticks_per_second)

## LevelBot._ground, with no jump chosen yet, on a cross roof or on something
## standing still short of a crossing: where to stand. Not at the leading edge
## (along the road) where the front goal would put it, but a run-up behind
## the take-off point, so the jump has the run it needs: RUN_UP on a cross
## roof (only a van's width deep that way), HOLD_RUN_UP on a held vehicle
## (the jump onto a cross roof is a long one). `goal` is returned as it is
## anywhere else.
static func ride_goal(bot: LevelBot, car: Dictionary, goal: Vector2) -> Vector2:
	var run_up := RUN_UP
	if not car.has("cross"):
		if not before_crossing(bot, car):
			return goal
		run_up = HOLD_RUN_UP
	var me: Dictionary = bot._w.me
	if int(me.spot) < 0 or int(me.spot) >= (car.spots as Array).size():
		return goal
	var sp: Dictionary = car.spots[int(me.spot)]
	var x := maxf(float(sp.a1) - LevelBot.EDGE - run_up, float(sp.a0) + LevelBot.EDGE)
	return Vector2(minf(goal.x, x), (me.p as Vector2).y if car.has("cross") else goal.y)

## Is `car` standing still (or nearly) with a crossing's near edge less than
## HOLD_RANGE ahead of its front? (Held at a crossing: the way on is a cross roof.)
static func before_crossing(bot: LevelBot, car: Dictionary) -> bool:
	if absf((car.vel as Vector2).x) > 1.0 or bot._w.run == null:
		return false
	var front := float(car.s) + float(car.half)
	for c: Dictionary in LevelCrossing.list(bot._w.run.def):
		var near := float(c.at) - LevelCrossing.cross_half(c) - front
		if near >= 0.0 and near < HOLD_RANGE:
			return true
	return false

## Metres of run-up on a held vehicle (top speed takes 0.9 m), and how far
## short of a crossing a stopped vehicle counts as held at it.
const HOLD_RUN_UP := 1.1
const HOLD_RANGE := 25.0

## Metres of run-up the runner keeps behind its take-off point on a cross roof
## (top speed is reached in top^2 / (2 GROUND_ACCEL), 0.9 m at 13.5 m/s).
const RUN_UP := 1.2

## How far across (metres) the runner on cross car `car` still is from being
## in front of the nearest roof further along the road that the van carries
## it toward; 0 when it is in front of one or none lies that way.
static func ride_gap(bot: LevelBot, car: Dictionary) -> float:
	var me: Dictionary = bot._w.me
	var vs := (car.vel as Vector2).y
	if absf(vs) < 0.5 or float(car.line_in) - LINE_MARGIN <= LEAVE_AT:
		return 0.0
	var y := (me.p as Vector2).y
	var front := float(car.s) + float(car.half)
	var best := INF
	for c: Dictionary in bot._w.cars:
		if String(c.id) == String(car.id) or bool(c.wreck) or bool(c.leaving) or c.has("cross"):
			continue
		if float(c.s) + float(c.half) <= front + 0.5 or float(c.s) - float(c.half) > front + AHEAD:
			continue
		var gap := float(c.d) - y
		if gap * vs <= 0.0:
			continue          # behind the van's way across: riding on takes the runner away from it
		# The van takes the runner across in gap / |vs| s; with time to jump after that.
		if absf(gap) / absf(vs) > float(car.line_in) - LINE_MARGIN - LEAVE_AT:
			continue
		best = minf(best, absf(gap))
	return 0.0 if best == INF else best

## Metres across from the roof ahead (where the feet will come down) at
## which the ride is over, and what the ride is worth to _choose against any
## jump (more than any roof's place).
const ALIGNED := 0.8
## Seconds of the van's motion across that the jump off is taken early by.
const RIDE_LEAD := 1.5
const RIDE_WORTH := 1000.0
## Seconds the runner stands on a cross roof before stepping off at all: the
## ride is the crossing, even when the roof ahead is in reach at once.
const RIDE_MIN := 0.7
## Ticks without a look at a van's roof after which a ride on it starts over.
const RIDE_GONE := 30
## Metres a cross van's top may sit below its highest one and still be ridden
## (a van's cab is 0.7 m under its box, at the end the van leads with).
const LOW_TOP := 0.3

## LevelBot._must_leave's first line, on a cross roof: the marked line is the
## reason to go, with LEAVE_AT seconds in hand; and sooner when nothing ahead
## will come into reach before then, so that the way back is still there
## ("" while it is worth waiting for the jump ahead).
static func must_leave(bot: LevelBot, car: Dictionary) -> String:
	if not car.has("cross"):
		return ""
	var left := float(car.line_in) - LINE_MARGIN
	if bool(car.leaving) or left <= LEAVE_AT:
		return "it carries the runner off the map at %s's line in %.1f s" % [car.cross, maxf(float(car.line_in), 0.0)]
	var me: Dictionary = bot._w.me
	if way_ahead(bot, car, me.p, float(me.y), 0.0, left) < 0.0:
		return "nothing ahead comes into reach before %s's line (in %.1f s): back while it can" % [car.cross, float(car.line_in)]
	return ""

## LevelBot._unsafe's first line: a landing on a cross roof is a mistake when
## it comes too late to get off again before the line, or when no roof ahead
## comes into reach from it before then: the bot does not get on a cross
## truck it can only ride off the map or step back from ("" when it is fine).
static func unsafe(bot: LevelBot, c: Dictionary, sp: Dictionary, est: Dictionary) -> String:
	if not c.has("cross"):
		return ""
	var t_land := float(est.t_land)
	var left := float(c.line_in) - t_land - LINE_MARGIN
	if bool(c.leaving) or left < STAY_MIN:
		return "it reaches %s's line %.1f s after the landing" % [c.cross, float(c.line_in) - t_land]
	for o: Dictionary in c.spots:
		if not bool(o.get("hidden", false)) and float(o.yc) > float(sp.yc) + LOW_TOP:
			return "its higher roof is the one to ride: the jump off from a cab is short of the roof ahead"
	var wall := _slides_into(bot, c, sp, est)
	if wall != "":
		return wall
	var aim: Vector2 = est.get("aim", Vector2((float(sp.a0) + float(sp.a1)) * 0.5, (float(sp.b0) + float(sp.b1)) * 0.5) + (c.vel as Vector2) * t_land)
	# Asked several times a tick for the same landing (the choice, the exact window): worked out once.
	var key := "%s/%d|%d|%d|%d" % [c.id, int(sp.i), roundi(t_land * 20.0), roundi(aim.x * 4.0), roundi(aim.y * 4.0)]
	if _cache_tick != bot._ticks:
		_cache_tick = bot._ticks
		_cache.clear()
	if not _cache.has(key):
		var y := BotJump.spot_height(sp, float(sp.sc))
		_cache[key] = way_ahead(bot, c, aim, y, t_land + maxf(STEP_ON, RIDE_MIN), t_land + left, BOARD_SHARE, BOARD_HOLD)
	if float(_cache[key]) < 0.0:
		return "no roof ahead comes into reach from it before %s's line" % c.cross
	if not _carried_toward(bot, c, aim.y):
		return "it has carried the way on behind it: the ride would be away from every roof ahead"
	return ""

## Is some roof ahead (as ride_gap looks) still across the road the way the
## van goes from `y`, or within ALIGNED of it? A van that has already gone past
## them all would only take the runner further away for the ride.
static func _carried_toward(bot: LevelBot, car: Dictionary, y: float) -> bool:
	var vs := (car.vel as Vector2).y
	if absf(vs) < 0.5:
		return true
	var front := float(car.s) + float(car.half)
	for c: Dictionary in bot._w.cars:
		if String(c.id) == String(car.id) or bool(c.wreck) or bool(c.leaving) or c.has("cross"):
			continue
		if float(c.s) + float(c.half) <= front + 0.5 or float(c.s) - float(c.half) > front + AHEAD:
			continue
		if (float(c.d) - y) * signf(vs) > -ALIGNED:
			return true
	return false

## LevelBot._air, flying to a planned landing `key` ("car id/spot name")
## with the solution `sol` (BotJump.solve's: t, aim, w): false when it is on a
## cross roof and that landing is no longer one to make (unsafe()). A flight
## can stretch (a double jump pressed late comes down later and further
## across), and a cross roof's time to its line runs out meanwhile.
static func still_good(bot: LevelBot, key: String, sol: Dictionary) -> bool:
	var c: Dictionary = bot._w.by_id.get(key.get_slice("/", 0), {})
	if not c.has("cross") or not sol.has("aim"):
		return true
	for sp: Dictionary in c.spots:
		if String(sp.name) == key.get_slice("/", 1):
			var me: Dictionary = bot._w.me
			var est := {"t_land": float(sol.t), "aim": sol.aim, "vel": (me.frame as Vector2) + (sol.get("w", me.h) as Vector2)}
			return unsafe(bot, c, sp, est) == ""
	return true

## A touchdown on a cross roof comes in fast across the road (the van moves
## 10 to 16 m/s under a runner who had none of that speed): the feet slide on
## along the top until the run is braked. Where a higher top of the same van
## lies the way they slide (a cab roof in front of the box: the box's face is
## a wall), a slide longer than the room to it ends against that face, and a
## jump pressed then goes into it (a Brutal run at 12.5 m/s came down on the
## cab at 16.8 m/s toward the box, jumped and fell back). Such a landing is
## not made. "" when the touchdown is clear.
static func _slides_into(bot: LevelBot, c: Dictionary, sp: Dictionary, est: Dictionary) -> String:
	var me: Dictionary = bot._w.me
	var flying: Vector2 = est.get("vel", (me.frame as Vector2) + (me.h as Vector2))
	var rel := flying - (c.vel as Vector2)
	if absf(rel.y) < 1.0 or not est.has("aim"):
		return ""
	var slide := rel.y * rel.y / (2.0 * Player.GROUND_ACCEL) + Player.RADIUS
	var shift := (c.vel as Vector2).y * float(est.t_land)
	var aim: Vector2 = est.aim
	for o: Dictionary in c.spots:
		if int(o.i) == int(sp.i) or float(o.top) <= float(sp.top) + 0.3:
			continue
		var room := INF
		if rel.y < 0.0 and float(o.b1) <= float(sp.b0) + 0.2:
			room = aim.y - (float(sp.b0) + shift)
		elif rel.y > 0.0 and float(o.b0) >= float(sp.b1) - 0.2:
			room = (float(sp.b1) + shift) - aim.y
		if slide > room:
			return "the touchdown (%.1f m/s across) slides %.1f m into the face of its %s; %.1f m of room" % [absf(rel.y), slide, o.name, room]
	return ""

## Getting on, the way off is looked for from this many seconds after the
## landing (the touchdown and a reaction; RIDE_MIN when that is longer: the
## ride comes first), and must stay open for BOARD_HOLD
## samples in a row: a way that is there only for an instant is missed by a
## landing a few tenths of a metre from its aim.
const STEP_ON := 0.2
const BOARD_HOLD := 3
## How far ahead along the road a roof may be to be a way off.
const AHEAD := 30.0
## Seconds of its motion a cross car is looked for from beyond the side range.
const SIGHT_TIME := 1.5
## The share of top speed the runner is taken to be running at when it jumps
## off (way_ahead), and the flight time the run is aimed with. The runner is
## at top speed within a metre (Player.GROUND_ACCEL), but a cross roof is
## only a van's width deep along the road.
const RUN_SHARE := 0.85
## Getting on, the way off is judged with less run than that: the landing
## point and the touchdown are not known exactly yet.
const BOARD_SHARE := 0.85
const AIR := 0.7
## Metres short of a cross roof's leading edge (along the road) the jump off goes from.
const EDGE_IN := 0.4
static var _cache := {}
static var _cache_tick := -1

## The first moment (seconds from now) from `t0` to `t1` at which a runner
## on cross car `car` reaches a roof further along the road with a jump (or a
## jump and the double jump), at `p` at `t0` (height `y`) and carried with
## the car, and stays open for `hold` samples in a row (0.1 s apart); -1
## when none does. The runner is taken to be running toward the
## roof at `share` of top speed when it jumps (a touchdown with a direction
## held keeps the run, and a few steps on the roof give it), never faster.
static func way_ahead(bot: LevelBot, car: Dictionary, p: Vector2, y: float, t0: float, t1: float, share := RUN_SHARE, hold := 1) -> float:
	var w := bot._w
	var vel: Vector2 = car.vel
	var top := float(w.me.top)
	var front := float(car.s) + float(car.half)
	var step := 0.1
	var n := int(floor(maxf(t1 - t0, 0.0) / step)) + 1
	for c: Dictionary in w.cars:
		if String(c.id) == String(car.id) or bool(c.wreck) or bool(c.leaving) or c.has("cross"):
			continue
		if float(c.s) + float(c.half) <= front + 0.5 or float(c.s) - float(c.half) > front + AHEAD:
			continue
		for sp: Dictionary in c.spots:
			if bool(sp.get("hidden", false)):
				continue
			var run := 0
			for k in n:
				var tau := t0 + step * float(k)
				var q := p + vel * (tau - t0)
				# The run-up is along the roof: the jump goes from its leading edge.
				q.x = maxf(q.x, front - EDGE_IN)
				# Toward where the roof will be when the feet come down, about AIR seconds on.
				var to := Vector2((float(sp.a0) + float(sp.a1)) * 0.5, (float(sp.b0) + float(sp.b1)) * 0.5) + (sp.vel as Vector2) * (tau + AIR) - q - vel * AIR
				var h := to.normalized() * top * share if to.length() > 0.1 else Vector2.ZERO
				var sol := BotJump.solve(q, y, Player.JUMP_SPEED, vel, h, top, sp, bot._p.margin, bot._p.pull, tau)
				if not bool(sol.ok) and bool(bot._p.double):
					sol = bot._double_plan(q, y, vel, h, top, sp, tau)
				run = run + 1 if bool(sol.ok) else 0
				if run >= hold:
					return tau - step * float(hold - 1)
	return -1.0

## BotWorld.flight_hits_cars's last line: a flight (as there: from `p` at
## height `y`, vertical speed `vy`, moving at `vel` for `t` seconds, starting
## `delay` seconds from now) against the crossings' traffic on the plan clock,
## every cross vehicle where LevelCrossing.front_u puts it at each moment,
## also those still on their approach: a cross truck is a wall moving
## sideways, and the box it sweeps below its roof is no place to fly through.
## Vehicles listed in `skip` (by id, or a spot "id/i") are left out: the roof
## taken off from and the one landed on. "" when nothing is hit.
static func flight_hit(w: BotWorld, p: Vector2, y: float, vy: float, vel: Vector2, t: float, delay: float, skip: Array) -> String:
	var run := w.run
	var list := LevelCrossing.list(run.def)
	if list.is_empty() or t <= 0.0:
		return ""
	var r := Player.RADIUS
	var a_lo := minf(p.x, p.x + vel.x * t)
	var a_hi := maxf(p.x, p.x + vel.x * t)
	var t0 := run.clock + delay
	for c: Dictionary in list:
		var at := float(c.at)
		var reach := LevelCrossing.cross_half(c) + r + 2.0
		if a_hi < at - reach or a_lo > at + reach:
			continue
		var road_y := w.road.path.point(at).y
		var u_out := LevelCrossing.exit_u(run.def, c)
		for st: Dictionary in LevelCrossing.streams(c, run.difficulty):
			var dir := LevelCrossing.dir_of(st)
			var mid := LevelCrossing.lane_s(c, int(st.lane))
			var count := int(st.count)
			var span := LevelCrossing.groups(run.def, c, st, t0, t0 + t)
			for g in range(span.x, span.y + 1):
				for j in count:
					var vid := "%s#%d" % [st.id, g * count + j]
					if _skipped(skip, vid):
						continue
					var kind := LevelCrossing.kind_of(st, j)
					var spec: Dictionary = LevelCatalog.VEHICLES[kind]
					var half_s := float(spec.width) * 0.5 + r
					var length := float(spec.length)
					var roof := road_y + maxf(float(spec.top), LevelReach.hull_top(kind)) - 0.15
					for k in range(1, FLIGHT_SAMPLES + 1):
						var u := t * float(k) / float(FLIGHT_SAMPLES)
						var f := p + vel * u
						if absf(f.x - mid) > half_s:
							continue
						if BotJump.height_at(y, vy, u) >= roof:
							continue
						var front := LevelCrossing.front_u(run.def, st, g, j, t0 + u)
						if front > u_out + length:
							continue            # gone over the end
						var l0 := minf(dir * front, dir * (front - length)) - r
						var l1 := maxf(dir * front, dir * (front - length)) + r
						if f.y >= l0 and f.y <= l1:
							return "runs into cross %s %s" % [kind, vid]
	return ""

const FLIGHT_SAMPLES := 16

static func _skipped(skip: Array, vid: String) -> bool:
	for e: Variant in skip:
		var k := String(e)
		if k == vid or k.begins_with(vid + "/"):
			return true
	return false
