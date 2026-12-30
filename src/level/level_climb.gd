## The Climb Kick (level 2-7 Terraces): a dump truck's kick (LevelDump) with a
## jump pressed during the raise throws the runner up to the terrace above its
## lane. This file is the plan's side of it: which dumps climb, and whether a
## runner on one can land on a given vehicle of a higher road (the route
## search's transfer, LevelRoutes).
##
## The throw is worked out the way the game does it (MEASURED in
## tests/level/w2/test_terraces.gd): the runner on the pad's centre (`r`
## metres from the hinge) leaves with the pad point's velocity, which is
## perpendicular to the bed at its angle now and as fast as its turn (rate x r),
## plus the jump's own upward speed; it falls at the runner's gravity (22 up,
## 30 down) and steers in the air from the pad's frame at AIR_ACCEL up to its
## top running speed. A landing counts when the apex is at least CLEAR metres
## above the target's roof and the steering needed to be over the roof when
## the feet come down to it (sideways to the other road, and along to the roof)
## fits in what the air time allows.
##
## The bed settings that make it work are the level's (kick angle and raise);
## a 35 degree kick in 0.3 s (2-2's) tops out 10.3 to 11.6 m above the road
## and does not clear a van 8 m up (11.2 m) with a metre to spare. 2-7's
## climbing dumps kick 45 degrees in 0.3 s (pad 13.1 m/s): apex 12.9 to 13.9 m.
class_name LevelClimb
extends RefCounted

## The apex must clear the target's roof by this much (the design's rule).
const CLEAR := 1.0
## A climb is to a road at least this much higher.
const LIFT := 4.0

## Is `lane` a lane of the main road next to the inner edge of a terrace?
static func below_terrace(def: LevelDef, lane: int) -> bool:
	if not def.upper_of(lane).is_empty():
		return false
	var l := def.upper_on("left")
	var r := def.upper_on("right")
	return (lane == 1 and LevelTerraces.is_terrace(l)) or (lane == def.lanes() and LevelTerraces.is_terrace(r))

## Is there any climbing dump in the level (a kicking flow below a terrace)?
static func any(plan: LevelPlan) -> bool:
	for f: Dictionary in plan.flows:
		if not settings_of(f).is_empty() and below_terrace(plan.def, int(f.lane)):
			return true
	return false

## The kick settings of a flow ({} when its vehicles do not kick):
## {angle (degrees), raise (seconds)} on the plan's difficulty.
static func settings_of(f: Dictionary, brutal := false) -> Dictionary:
	for b: Dictionary in f.get("behaviours", []):
		if String(b.type) != "kick":
			continue
		var raise := float(b.get("raise", 0.3))
		if brutal and float(b.get("raise_brutal", -1.0)) > 0.0:
			raise = float(b.raise_brutal)
		return {"angle": float(b.get("angle", 35.0)), "raise": raise}
	return {}

## How far (metres) a runner can move in `t` seconds of air from the frame of
## the surface left, steering at AIR_ACCEL up to `top` m/s.
static func steer_reach(t: float, top: float) -> float:
	var a := Player.AIR_ACCEL
	var t_top := top / a
	if t <= t_top:
		return 0.5 * a * t * t
	return 0.5 * a * t_top * t_top + top * (t - t_top)

## The throw off a pad at bed angle `deg` (now) of a kick of `angle` degrees
## in `raise` seconds, with the jump pressed: {up, back (m/s, relative to the
## truck), y (feet above the truck's road), x (metres ahead of its middle)}.
static func throw(deg: float, angle: float, raise: float, jump := true) -> Dictionary:
	var sp := LevelDump.spec()
	var r := float(sp.length) - float(sp.pad) * 0.5
	var w := deg_to_rad(angle) / raise
	var th := deg_to_rad(deg)
	return {"up": (LevelTuning.value("jump") if jump else 0.0) + w * r * cos(th), "back": w * r * sin(th),
		"y": float(sp.floor) + r * sin(th), "x": float(sp.hinge) + r * cos(th)}

## Height of the feet `t` seconds after leaving at `up` m/s from `y0`.
static func height(y0: float, up: float, t: float) -> float:
	var g_up := LevelTuning.value("g_up")
	var t_apex := up / g_up
	if t <= t_apex:
		return y0 + up * t - 0.5 * g_up * t * t
	var apex := y0 + up * up / (2.0 * g_up)
	return apex - 0.5 * LevelTuning.value("g_down") * (t - t_apex) * (t - t_apex)

## Seconds until the feet come down to `level` (falling), -1 when they never get above it.
static func time_down(y0: float, up: float, level: float) -> float:
	var g_up := LevelTuning.value("g_up")
	var apex := y0 + up * up / (2.0 * g_up)
	if apex < level:
		return -1.0
	return up / g_up + sqrt(2.0 * (apex - level) / LevelTuning.value("g_down"))

## Of two transfers, the one in reach, else the one closer to it.
static func better(w: Dictionary, k: Dictionary) -> Dictionary:
	if bool(k.ok) or float(k.slack) > float(w.get("slack", -INF)):
		return k
	return w

## The route search's transfer (LevelRoutes): from dump `a`, kicking now, onto
## vehicle `b` of a higher road, both entries of the trace frame at plan time
## `t`. Returns LevelReach.transfer's shape ({ok, air, needs "kick", slack,
## from_top, to_top, to_index}).
static func kick(plan: LevelPlan, t: float, a: Dictionary, b: Dictionary, speed: float, margin: float, edge: float) -> Dictionary:
	var no := {"ok": false, "air": 0.0, "needs": "", "slack": -INF}
	if not a.has("kick") or not LevelDump.has_bed(String(a.kind)) or bool(b.off) or bool(b.wreck):
		return no
	var k: Dictionary = a.kick
	if t < float(k.up) or t > float(k.end):
		return no
	if not below_terrace(plan.def, plan.def.lane_at(float(a.side))):
		return no
	var lift := float(b.get("y", 0.0)) - float(a.get("y", 0.0))
	if lift < LIFT:
		return no
	var f := {}
	for pf: Dictionary in plan.flows:
		if String(pf.id) == String(a.flow):
			f = pf
	var st := settings_of(f, plan.difficulty == "brutal")
	if st.is_empty():
		return no
	var th := throw(float(a.get("bed_deg", 0.0)), float(st.angle), float(st.raise))
	var b_tops: Array = LevelDump.entry_tops(b)
	var best := no
	for ib in b_tops.size():
		var tb: Array = b_tops[ib]
		var roof := lift + float(tb[2])
		var apex := float(th.y) + float(th.up) * float(th.up) / (2.0 * LevelTuning.value("g_up"))
		if apex < roof + CLEAR:
			continue
		var air := time_down(float(th.y), float(th.up), roof)
		# Along, in b's frame: where the feet would come down with no steering.
		var free := float(a.s) + float(th.x) + (float(a.v) - float(th.back) - float(b.v)) * air - float(b.s)
		var lo := float(tb[0]) + edge
		var hi := float(tb[1]) - edge
		var along := 0.0 if free >= lo and free <= hi else minf(absf(free - lo), absf(free - hi))
		var across := maxf(absf(float(b.side) - float(a.side)) - maxf(float(tb[3]) * 0.5 - edge, 0.0), 0.0)
		var slack := steer_reach(air, speed) * margin - Vector2(along, across).length()
		if slack > float(best.slack):
			best = {"ok": slack >= 0.0, "air": air, "needs": "kick", "slack": slack,
				"from_top": [float(th.x) - 1.0, float(th.x) + 1.0, float(th.y), 2.4], "to_top": tb, "to_index": ib}
	return best
