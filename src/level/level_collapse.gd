## A collapse wave in the plan (hazard type `collapse_wave`): a stretch of road
## made of segments that drop one after another, from the hazard's `at` up to
## `to`. 2-5 Bridge Out's trestle (8 spans of 40 m at 25 m/s) and 2-8 Dam
## Run's crest (blocks of 20 m that stop at a pier) are both this.
##
## When an event fires the hazard (any trigger: the runner passing a place,
## a time, a vehicle entering a stretch), segment k drops at
##
##     fire + delay + k x segment / front_speed     (on the hazards' clock)
##
## Each segment cracks, sags `sag` metres and sheds dust for the hazard's warn
## time (1.0 s: a forced move) before it drops. A vehicle whose middle is over
## a dropped segment falls (it is gone from the plan); a vehicle behind the
## wave drives into the hole. In the running game the segments are solid
## bodies on the road's own layer over a gap in the road (road_gaps), and a
## dropped one lets go of what stands on it: the physics drops the trucks and
## the runner, so the plan leaves a vehicle the game holds to the game.
##
## Everything here is plan arithmetic, so the map, the validator (the wave
## starts where the runner is: chase_trigger), the route search (a vehicle
## that is gone ends its rider's ride), the idle-ride rule and the bot
## (fall_in) read one truth. fall_in also says when a truck that falls short
## of a kicker's gap leaves the road, for the bot.
class_name LevelCollapse
extends RefCounted

const TYPE := "collapse_wave"
## The bot is told of a kicker gap a truck will fall short of this many seconds before its lip.
const KICKER_LOOK := 10.0

static func is_wave(h: Dictionary) -> bool:
	return String(LevelCatalog.HAZARDS.get(String(h.type), {}).get("effect", "")) == "collapse"

static func param(h: Dictionary, name: String) -> Variant:
	return h.get("params", {}).get(name, LevelCatalog.HAZARDS[String(h.type)].params[name])

## Where the wave stops: `to`, or one segment past `at` when it is not set.
static func end_of(h: Dictionary) -> float:
	var to := float(param(h, "to"))
	return to if to > float(h.at) else float(h.at) + float(param(h, "segment"))

## The segments in order: [{k, a0, a1}] (distances along the road; the last
## one ends at `to` and may be shorter).
static func spans(h: Dictionary) -> Array:
	var out: Array = []
	var seg := maxf(float(param(h, "segment")), 1.0)
	var a := float(h.at)
	var to := end_of(h)
	var k := 0
	while a < to - 0.01:
		out.append({"k": k, "a0": a, "a1": minf(a + seg, to)})
		a += seg
		k += 1
	return out

## The hazards' clock time the wave was fired at (NAN: not yet).
static func fired_at(sim: LevelSim, h: Dictionary) -> float:
	var fires: Array = sim.hazard_switch(String(h.id)).get("fires", [])
	return NAN if fires.is_empty() else float(fires[0])

## When segment `span` drops, on the hazards' clock (NAN: not fired yet).
static func drop_time(sim: LevelSim, h: Dictionary, span: Dictionary) -> float:
	var t0 := fired_at(sim, h)
	if is_nan(t0):
		return NAN
	return t0 + float(param(h, "delay")) + (float(span.a0) - float(h.at)) / maxf(float(param(h, "front_speed")), 0.1)

## "off" before the first crack and after the last drop, "warn" while only
## cracking, "active" from the first drop to the last.
static func state(sim: LevelSim, h: Dictionary, at := NAN) -> String:
	var list := spans(h)
	if list.is_empty() or is_nan(fired_at(sim, h)):
		return "off"
	var now := sim.hazard_time(at)
	var first := drop_time(sim, h, list[0])
	var last := drop_time(sim, h, list[-1])
	if now < first - float(h.warn) or now >= last + 1.0:
		return "off"
	return "warn" if now < first else "active"

## The segments that have dropped by the hazards' clock time `now`.
static func dropped(sim: LevelSim, h: Dictionary, now: float) -> Array:
	var out: Array = []
	for sp: Dictionary in spans(h):
		var t := drop_time(sim, h, sp)
		if not is_nan(t) and now >= t:
			out.append(sp)
	return out

static func _covers(h: Dictionary, lane: int) -> bool:
	for l: Variant in h.lanes:
		if int(l) == lane:
			return true
	return false

## One plan step, after the vehicles have moved: segments that drop now are
## logged; a vehicle over a dropped one falls (one the game holds falls by the
## physics instead).
static func step(sim: LevelSim, _dt: float) -> void:
	var now := sim.hazard_time()
	for h: Dictionary in sim.plan.hazards:
		if not is_wave(h) or is_nan(fired_at(sim, h)):
			continue
		var st: Dictionary = sim._hazard[String(h.id)]
		var down := dropped(sim, h, now)
		for i in range(int(st.get("dropped", 0)), down.size()):
			sim.log.append({"t": sim.time, "what": "collapse", "id": String(h.id), "why": "segment %d (%.0f-%.0f m) drops" % [int(down[i].k), float(down[i].a0), float(down[i].a1)]})
		st.dropped = down.size()
		if down.is_empty():
			continue
		for v: Dictionary in sim.vehicles:
			if v.has("gone") or v.has("up") or v.has("held") or v.has("fly") or v.has("fixture") or bool(v.get("off", false)):
				continue
			if not _covers(h, sim.plan.def.lane_at(float(v.side))):
				continue
			var ax := LevelKickers.axles(String(v.kind))
			var s := float(v.s)
			for sp: Dictionary in down:
				# An axle over the hole: it goes in.
				if _over(s + ax.x, sp) or _over(s - ax.y, sp):
					v.gone = "fell with segment %d of %s" % [int(sp.k), h.id]
					break

static func _over(x: float, sp: Dictionary) -> bool:
	return x >= float(sp.a0) and x < float(sp.a1)

## The stretches of road the game builds as a gap with the segments' bodies
## over it: [[from, to], ...].
static func road_gaps(plan: LevelPlan) -> Array:
	var out: Array = []
	for h: Dictionary in plan.hazards:
		if is_wave(h):
			out.append([float(h.at), end_of(h)])
	return out

## Where the runner is when a wave is fired by their passing (INF: none is):
## the validator checks each runner on a plan paced so the wave starts as
## that runner passes there (as for a chain front, LevelFire.chase_trigger).
static func chase_trigger(plan: LevelPlan) -> float:
	var at := INF
	for e: Dictionary in plan.events:
		if String(e.trigger.get("type", "")) != "player_passes":
			continue
		for a: Dictionary in e.actions:
			if String(a.type) != "hazard" or String(a.get("set", "")) != "fire":
				continue
			for h: Dictionary in plan.hazards:
				if String(h.id) == String(a.target) and is_wave(h):
					at = minf(at, float(e.trigger.at))
	return at

## Seconds from plan time `now` until plan vehicle `v` leaves the road by
## falling (INF: not that the plan can see): a wave's segment drops under it,
## it drives into a wave's hole, or it goes over a kicker's lip too slow to
## make the far side (counted from its lip: a truck that falls short is no
## place to be once it is off the lip). For the bot (BotWorld.doom_in).
static func fall_in(sim: LevelSim, v: Dictionary, now: float) -> float:
	if v.is_empty() or v.has("up") or v.has("fixture") or v.has("gone"):
		return INF
	var best := INF
	var s := float(v.s)
	var speed := maxf(float(v.get("v", 0.0)), 0.0)
	var ax := LevelKickers.axles(String(v.kind))
	var lane := sim.plan.def.lane_at(float(v.side))
	if v.has("fly"):
		return 0.0 if not bool(v.fly.clears) else INF
	var hnow := sim.hazard_time(now)
	for h: Dictionary in sim.plan.hazards:
		if not is_wave(h) or is_nan(fired_at(sim, h)) or not _covers(h, lane):
			continue
		for sp: Dictionary in spans(h):
			var td := drop_time(sim, h, sp) - hnow
			# While an axle is over the segment (at its speed now) and the segment is down.
			var t_in := 0.0 if s + ax.x >= float(sp.a0) else ((float(sp.a0) - s - ax.x) / speed if speed > 0.1 else INF)
			var t_out := (float(sp.a1) - s + ax.y) / speed if speed > 0.1 else (INF if s - ax.y < float(sp.a1) else -INF)
			var t := maxf(maxf(td, t_in), 0.0)
			if t < t_out:
				best = minf(best, t)
	for k: Dictionary in sim.plan.def.data.road.get("kickers", []):
		if not LevelKickers.covers(k, lane) or s > float(k.at) or speed < 0.1:
			continue
		var to_lip := (float(k.at) - s) / speed
		if to_lip > KICKER_LOOK:
			continue
		var land := LevelKickers.landing(sim.plan.def, sim.plan.path, k)
		if land.is_empty():
			continue
		# The speed it leaves the lip at: still gathering speed toward its cruise (a speed zone before a
		# kicker) it gets there at most at the drivers' ACCEL.
		var lip_speed := speed
		var cruise := float(v.get("cruise", speed))
		if cruise > speed:
			lip_speed = minf(cruise, sqrt(speed * speed + 2.0 * LevelSim.ACCEL * (float(k.at) - s)))
		var f := LevelKickers.flight(k, String(v.kind), lip_speed, float(land.drop), float(land.at))
		if not bool(f.clears):
			best = minf(best, to_lip)
	return best
