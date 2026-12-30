## Gust bands (World 2, hazard `wind_gust`): stretches of road with sand
## streaming across them. Inside a band that is blowing, a runner in the air
## is pushed at `push` m/s² (15.5 by default: about 4.7 m over a base jump)
## the way the band blows: "right", "left" (across the road) or "forward"
## (along it, a tailwind). A runner standing on a roof is not pushed. Wind
## never kills by itself.
##
## One set of numbers serves everything that plans a jump:
##   the plan    LevelTrace marks every vehicle near a band (snapshot): its
##               `wind` names the bands and the plan time. LevelReach then
##               works a transfer out with the drift the wind adds over that
##               flight (reach_slack): a jump can lean against it or ride it.
##   the bot     BotJump asks bot_drift() for the drift of a planned flight.
##   the game    the band's hazard (src/level/hazards/wind_gust.gd) pushes the
##               airborne player through the player's own PowerMotion.push,
##               every physics tick it is inside a blowing band.
##
## A band covers its lanes sideways (the outer shoulder too where a lane is at
## the road's edge), from `at` to `to` along the road, at any height. Without
## a cycle it blows all the time; with .cycle(period, active, phase) it blows
## for `active` seconds of each period, and for `warn` seconds before each
## blow its sand curtain rises (the warning; it does not push yet).
class_name LevelWind
extends RefCounted

const PUSH := 15.5
## Steps of the drift integration (s).
const STEP := 1.0 / 120.0
## A vehicle this far before a band (or this far past its end) is marked in the
## trace: a jump from it can fly into the band.
const LOOK_BEFORE := 90.0
const LOOK_AFTER := 5.0

## The plan's bands, worked out once per plan:
## [{id, h (the hazard entry), from, to, lo, hi (sideways), dir (Vector2: along, side), push}].
static func bands(plan: LevelPlan) -> Array:
	if plan.has_meta("wind_bands"):
		return plan.get_meta("wind_bands")
	var out: Array = []
	for h: Dictionary in plan.hazards:
		if String(h.type) != "wind_gust" or not bool(h.get("starts_on", true)):
			continue
		out.append(band(plan.def, h))
	plan.set_meta("wind_bands", out)
	return out

## One band from its hazard entry.
static func band(def: LevelDef, h: Dictionary) -> Dictionary:
	var kit: Dictionary = LevelCatalog.HAZARDS.wind_gust.params
	var p: Dictionary = h.get("params", {})
	var lo := INF
	var hi := -INF
	var w := LevelCatalog.LANE_WIDTH * 0.5
	for l: Variant in h.lanes:
		var off := def.lane_offset(float(l))
		lo = minf(lo, off - w - (Road.SHOULDER if int(l) == 1 else 0.0))
		hi = maxf(hi, off + w + (Road.SHOULDER if int(l) == def.lanes() else 0.0))
	var from := float(h.at)
	var to := float(p.get("to", kit.to))
	if to <= from:
		to = from + LevelTuning.along(30.0)
	return {"id": String(h.id), "h": h, "from": from, "to": to, "lo": lo, "hi": hi,
		"dir": direction(String(p.get("dir", kit.dir))), "push": float(p.get("push", kit.push))}

## (along, side) unit vector of a band's direction.
static func direction(dir: String) -> Vector2:
	match dir:
		"left":
			return Vector2(0.0, -1.0)
		"forward":
			return Vector2(1.0, 0.0)
	return Vector2(0.0, 1.0)

## "off", "warn" (the curtain: blows within `warn` seconds) or "active" (blowing)
## for a band's hazard on the hazards' clock at `t`.
static func state(h: Dictionary, t: float) -> String:
	return LevelPlan.cycle_state(h, t)

static func blowing(b: Dictionary, t: float) -> bool:
	return state(b.h, t) == "active"

## Is the road point (along, side) inside band `b`?
static func inside(b: Dictionary, p: Vector2) -> bool:
	return p.x >= float(b.from) and p.x <= float(b.to) and p.y >= float(b.lo) and p.y <= float(b.hi)

## The push (m/s², along and side) on a runner in the air at road point `p` at time `t`.
static func push_at(list: Array, p: Vector2, t: float) -> Vector2:
	var a := Vector2.ZERO
	for b: Dictionary in list:
		if inside(b, p) and blowing(b, t):
			a += (b.dir as Vector2) * float(b.push)
	return a

## How far the wind carries a runner who leaves road point `p` at time `t0`
## moving at `vel` (along, side; world) and spends `air` seconds in the air,
## beyond where they would have come down without it: (along, side) metres.
## The runner's own steering is not in it; the wind's velocity is kept after a
## band is left (nothing slows it in the air).
static func drift(list: Array, t0: float, p: Vector2, vel: Vector2, air: float) -> Vector2:
	if list.is_empty() or air <= 0.0:
		return Vector2.ZERO
	# Only bands this flight can reach.
	var near: Array = []
	var a0 := minf(p.x, p.x + vel.x * air) - 2.0
	var a1 := maxf(p.x, p.x + vel.x * air) + 2.0 + 0.5 * float(PUSH) * air * air
	for b: Dictionary in list:
		if float(b.to) >= a0 and float(b.from) <= a1:
			near.append(b)
	if near.is_empty():
		return Vector2.ZERO
	var w := Vector2.ZERO
	var d := Vector2.ZERO
	var q := p
	var t := 0.0
	while t < air - 0.0001:
		var dt := minf(STEP, air - t)
		var w0 := w
		w += push_at(near, q, t0 + t) * dt
		d += (w0 + w) * 0.5 * dt          # the trapezoid: exact for a steady push
		q += (vel + (w0 + w) * 0.5) * dt
		t += dt
	return d

## LevelTrace: mark a vehicle near a band with what a jump from it needs to
## know (the bands and the plan time).
static func snapshot(sim: LevelSim, v: Dictionary, snap: Dictionary) -> void:
	var list := bands(sim.plan)
	if list.is_empty():
		return
	var s := float(v.s)
	for b: Dictionary in list:
		if s >= float(b.from) - LOOK_BEFORE and s <= float(b.to) + LOOK_AFTER:
			snap.wind = {"t": sim.hazard_time(), "bands": list}
			return

## LevelReach: the metres of reach a transfer has to spare when the wind
## carries the runner `d` (along, side) over the flight. Taking off anywhere
## on the roof left (along a0..a1, sideways -side_a..side_a) and landing
## anywhere on the target (b0..b1, its middle dside away, -side_b..side_b),
## the runner's own part of the trip is what the wind does not already cover.
static func reach_slack(reach: float, d: Vector2, a0: float, a1: float, b0: float, b1: float, side_a: float, side_b: float, dside: float) -> float:
	var x := _outside(d.x, b0 - a1, b1 - a0)
	var y := _outside(d.y, dside - side_b - side_a, dside + side_b + side_a)
	return reach - Vector2(x, y).length()

## How far `x` is outside [lo, hi] (0 inside).
static func _outside(x: float, lo: float, hi: float) -> float:
	if lo > hi:
		var m := (lo + hi) * 0.5
		lo = m
		hi = m
	return lo - x if x < lo else (x - hi if x > hi else 0.0)

## LevelReach: the drift of one flight from vehicle entry `a` (a trace frame's)
## that carries `wind`, taking off `pa` ahead of its middle and `la` right of
## it, landing `pb`, `lb` later in its frame after `air` seconds.
static func reach_drift(a: Dictionary, pa: float, la: float, pb: float, lb: float, air: float) -> Vector2:
	var wd: Dictionary = a.wind
	var vel := Vector2(float(a.v) + (pb - pa) / maxf(air, 0.01), (lb - la) / maxf(air, 0.01))
	return drift(wd.bands, float(wd.t), Vector2(float(a.s) + pa, float(a.side) + la), vel, air)

## The bot (BotJump.wind): the drift of a flight from road point `p` moving at
## `vel` for `t` seconds, taking off `delay` seconds from now (`run` is bound last).
static func bot_drift(p: Vector2, vel: Vector2, t: float, delay: float, run: LevelRun) -> Vector2:
	if run == null or not is_instance_valid(run) or run.plan == null:
		return Vector2.ZERO
	return drift(bands(run.plan), run.hazard_clock + delay, p, vel, t)

## What BotJump should call for this run's level (an empty Callable without bands).
static func bot_callable(run: LevelRun) -> Callable:
	if run == null or run.plan == null or bands(run.plan).is_empty():
		return Callable()
	return bot_drift.bind(run)

## The drift of a standing jump (no run, no steering) from road point `p`
## at plan time `t`, single or with the double jump at the top: for tests and
## the level document.
static func standing_drift(plan: LevelPlan, p: Vector2, t: float, rise := 0.0) -> Vector2:
	return drift(bands(plan), t, p, Vector2.ZERO, LevelReach.air_time(rise))
