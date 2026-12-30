## Fire in the plan: fuel tankers that strobe and blow, and the chain front
## that runs up the road and sets them off (hazard types `tanker_blast` and
## `fire_front`). Everything here is plan arithmetic on a LevelSim, so the map,
## the validator, the bot and the running game read one truth.
##
## A fuel tanker's blast (LevelCatalog.BLAST, the maintainer's ruling): from its
## strobe to the blast 2.0 s on every difficulty; it kills within 5 m of the
## tank's centre, throws out to 15 m and wrecks vehicles within 8 m. Distances
## are level distances (along the road and across it) from the tanker's middle
## to the nearest point of the other vehicle's body, or to the runner.
##
## A strobing tanker keeps driving: `fuse_t` on a plan vehicle is the plan time
## it blows at. A wrecked fuel tanker gets a fuse from the moment it is wrecked.
##
## The chain front is a line across every lane at one distance along the road.
## It starts `behind` metres behind the runner when an event fires its hazard,
## moves at `front_speed`, and stops for good at `to`. The `depth` metres
## behind the line burn and kill up to `height`; a vehicle the line reaches is
## wrecked, and one the burning stretch has passed is gone. A fuel tanker
## strobes when the line is `arm` metres behind its middle.
##
## The state lives on the simulation as `sim.fire`:
##   fronts   hazard id -> {s, v, to, t0, out}
##   blasts   the blasts of the last step: [{id, s, side, t}]
class_name LevelFire
extends RefCounted

## After a restart no tanker starts to strobe for this long (so none blows in the first 3.5 s).
const RESTART_QUIET := 1.5

static func fresh() -> Dictionary:
	return {"fronts": {}, "blasts": []}

static func is_fuel(v: Dictionary) -> bool:
	return bool(LevelCatalog.VEHICLES[String(v.kind)].get("explodes", false))

static func _param(h: Dictionary, name: String) -> Variant:
	return h.params.get(name, LevelCatalog.HAZARDS[String(h.type)].params[name])

## Where a plan vehicle's middle really is: (distance along the road, metres
## right of the driving line). The plan keeps a vehicle on an on-ramp at the
## side lane; the ramp itself comes in at an angle (LevelRun.ramp_side).
static func place(sim: LevelSim, v: Dictionary) -> Vector2:
	var side := float(v.side)
	if bool(v.off) and not v.has("leaving") and not v.has("up") and v.has("flow"):
		var f: Dictionary = sim.plan.def.find("flows", String(v.flow))
		var en: Dictionary = sim.plan.def.find_road("entries", String(f.get("entry", "")))
		if not en.is_empty() and absf(side) > 0.01:
			side += signf(side) * LevelRun.RAMP_ANGLE * maxf(float(en.at) - float(v.s), 0.0)
	return Vector2(float(v.s), side)

## Metres from a blast's centre to the nearest point of a vehicle's body.
static func body_distance(centre: Vector2, at: Vector2, half_length: float, half_width: float) -> float:
	return Vector2(maxf(absf(centre.x - at.x) - half_length, 0.0), maxf(absf(centre.y - at.y) - half_width, 0.0)).length()

## Throw speed (m/s) at `d` metres from a blast: 18 at the kill radius falling
## smoothly to 6 at the throw radius, 0 outside it.
static func throw_speed(d: float) -> float:
	var b: Dictionary = LevelCatalog.BLAST
	if d > float(b.throw):
		return 0.0
	var u := clampf((d - float(b.kill)) / (float(b.throw) - float(b.kill)), 0.0, 1.0)
	return lerpf(float(b.throw_near), float(b.throw_far), u * u * (3.0 - 2.0 * u))

## The tanker starts to strobe: it blows one fuse later.
static func ignite(sim: LevelSim, v: Dictionary, why: String, since := NAN) -> void:
	if v.has("fuse_t") or v.has("gone") or not is_fuel(v):
		return
	v.fuse_t = (sim.time if is_nan(since) else since) + float(LevelCatalog.BLAST.fuse)
	sim.log.append({"t": sim.time, "what": "strobe", "id": v.id, "why": why, "until": v.fuse_t})

## An event fired hazard `h` (LevelSim._act): start a front, or set off a tanker.
static func fired(sim: LevelSim, h: Dictionary) -> void:
	match String(LevelCatalog.HAZARDS[String(h.type)].effect):
		"front":
			if sim.fire.fronts.has(String(h.id)):
				return
			var s := sim.player_s - float(_param(h, "behind"))
			sim.fire.fronts[String(h.id)] = {"s": s, "v": float(_param(h, "front_speed")), "to": float(_param(h, "to")), "t0": sim.time, "out": false}
			sim.log.append({"t": sim.time, "what": "front", "id": String(h.id), "why": "starts at %.0f m, %.0f m behind the runner" % [s, float(_param(h, "behind"))]})
		"blast":
			var flow := String(_param(h, "flow"))
			var ahead := float(_param(h, "ahead"))
			var pick := {}
			for v: Dictionary in sim.vehicles:
				if not is_fuel(v) or v.has("fuse_t") or v.has("gone") or (flow != "" and String(v.get("flow", "")) != flow):
					continue
				if flow == "" and not LevelSim._covers(h, sim.plan.def.lane_at(float(v.side))):
					continue
				if ahead >= 0.0:
					# The nearest one whose rear is at least that far ahead of the runner.
					if float(v.s) - float(v.half) >= sim.player_s + ahead and (pick.is_empty() or float(v.s) < float(pick.s)):
						pick = v
				elif pick.is_empty() or absf(float(v.s) - float(h.at)) < absf(float(pick.s) - float(h.at)):
					pick = v
			if not pick.is_empty():
				ignite(sim, pick, "hazard %s" % h.id)

## One step of the plan, after the vehicles have moved: fronts advance and
## burn, fuses run out.
static func step(sim: LevelSim, dt: float) -> void:
	sim.fire.blasts = []
	for h: Dictionary in sim.plan.hazards:
		var fr: Dictionary = sim.fire.fronts.get(String(h.id), {})
		if fr.is_empty() or bool(fr.out):
			continue
		fr.s = float(fr.s) + float(fr.v) * dt
		if float(fr.s) >= float(fr.to):
			fr.s = float(fr.to)
			fr.out = true
			sim.log.append({"t": sim.time, "what": "front_out", "id": String(h.id), "why": "burnt out at %.0f m" % float(fr.to)})
		var line := float(fr.s)
		var arm := float(_param(h, "arm"))
		var depth := float(_param(h, "depth"))
		for v: Dictionary in sim.vehicles:
			if v.has("gone") or v.has("up") or v.has("fixture") or v.has(LevelCrossing.KEY):       # a fixed structure does not burn; cross traffic keeps to its clock
				continue
			var s := float(v.s)
			if line - depth >= s + float(v.half):
				# The burning stretch has passed it (or began beyond it: the crash that
				# started the fire is behind): nothing is left, and nothing left to blow.
				if not v.has("prop"):
					v.gone = "burnt out"
				continue
			if is_fuel(v) and line >= s - arm:
				ignite(sim, v, "the front is %.0f m behind it" % arm)
			if line >= s - float(v.half) and not bool(v.wreck):
				sim._wreck(v, "caught by the fire")
	_blasts(sim)

## Fuses that have run out: the tanker is gone, vehicles in reach are wrecked
## (a fuel tanker among them starts its own fuse: the chain).
static func _blasts(sim: LevelSim) -> void:
	var reach := float(LevelCatalog.BLAST.wreck)
	for v: Dictionary in sim.vehicles:
		if v.has("gone") or not is_fuel(v):
			continue
		if bool(v.wreck) and not v.has("fuse_t"):
			ignite(sim, v, "wrecked", float(v.wreck_t))
		if not v.has("fuse_t") or sim.time + 0.0001 < float(v.fuse_t):
			continue
		var c := place(sim, v)
		sim.log.append({"t": sim.time, "what": "explode", "id": v.id, "why": "its fuse ran out", "s": c.x, "side": c.y})
		v.gone = "exploded"
		sim.fire.blasts.append({"id": String(v.id), "s": c.x, "side": c.y, "t": sim.time})
		for o: Dictionary in sim.vehicles:
			if o == v or o.has("gone") or o.has("up") or o.has("prop") or o.has("fixture") or o.has(LevelCrossing.KEY):
				continue
			var half_width := float(LevelCatalog.VEHICLES[String(o.kind)].width) * 0.5
			if body_distance(c, place(sim, o), float(o.half), half_width) <= reach:
				sim._wreck(o, "explosion of %s" % v.id)

## A restart formation (LevelSim.formation, after the plan has run to the
## section's time): a front that had started stands `restart_behind` metres
## behind the checkpoint, what is behind it is gone, and the fuel tankers
## within `arm` metres ahead of it have already burnt out.
static func formation(sim: LevelSim, sec: Dictionary) -> void:
	for h: Dictionary in sim.plan.hazards:
		var fr: Dictionary = sim.fire.fronts.get(String(h.id), {})
		if fr.is_empty() or bool(fr.out):
			continue
		var line := minf(float(sec.at) - float(_param(h, "restart_behind")), float(fr.to))
		fr.s = line
		var arm := float(_param(h, "arm"))
		for v: Dictionary in sim.vehicles:
			if v.has("up") or v.has("prop") or v.has("fixture") or v.has(LevelCrossing.KEY):
				continue
			var burnt := float(v.s) - float(v.half) <= line or bool(v.wreck) and float(v.s) <= line + arm
			# A fuel tanker the front would set off within RESTART_QUIET of the restart has gone
			# off already: those within `arm`, and a few metres more in a lane slower than the front.
			var until_strobe := (float(v.s) - arm - line) / maxf(float(fr.v) - float(v.v), 0.1)
			if burnt or (is_fuel(v) and (until_strobe < RESTART_QUIET or v.has("fuse_t"))):
				v.gone = "burnt out before the restart"
		var kept: Array = []
		for v: Dictionary in sim.vehicles:
			if v.has("gone"):
				sim.log.append({"t": sim.time, "what": "removed", "id": v.id, "why": v.gone})
			else:
				kept.append(v)
		sim.vehicles = kept

## "off" before it starts and after it has burnt out, "active" while it runs.
static func state(sim: LevelSim, h: Dictionary) -> String:
	var fr: Dictionary = sim.fire.fronts.get(String(h.id), {})
	return "off" if fr.is_empty() or bool(fr.out) else "active"

## Where a front's line is at plan time `now` (the game's clock runs between
## the plan's steps); NAN when it has not started or has burnt out.
static func front_at(sim: LevelSim, hazard_id: String, now := NAN) -> float:
	var fr: Dictionary = sim.fire.fronts.get(hazard_id, {})
	if fr.is_empty() or bool(fr.out):
		return NAN
	return minf(float(fr.s) + float(fr.v) * ((sim.time if is_nan(now) else now) - sim.time), float(fr.to))

## Does a plan have a threat that starts where the runner is (a chain front)?
## Then when it starts depends on the runner's pace, and the validator checks
## each kind of runner on a plan paced for it (LevelPlan.paced_trace).
static func chase_trigger(plan: LevelPlan) -> float:
	var at := INF
	for e: Dictionary in plan.events:
		if String(e.trigger.get("type", "")) != "player_passes":
			continue
		for a: Dictionary in e.actions:
			if String(a.type) != "hazard" or String(a.get("set", "")) != "fire":
				continue
			for h: Dictionary in plan.hazards:
				if String(h.id) == String(a.target) and LevelCatalog.HAZARDS[String(h.type)].effect == "front":
					at = minf(at, float(e.trigger.at))
	return at

## What fire does to a runner standing on trace vehicle `v` in `frame`
## (LevelRoutes.killed_by): "" when nothing. The front kills when its line
## reaches the vehicle (its middle for a runner who stands still on it, its
## rear for one who uses the whole roof). A blast kills within the kill radius
## of where the runner can be; a runner who keeps clear of trouble (the safe
## line) also counts a throw as the end of the ride.
static func kills(plan: LevelPlan, frame: Dictionary, v: Dictionary, spec: Dictionary, runner: Dictionary) -> String:
	if v.has("up"):
		return ""
	var half := float(spec.length) * 0.5
	var careful := float(runner.get("edge", 0.0)) > 0.0
	var fronts: Dictionary = frame.get("fronts", {})
	for id: String in fronts:
		if float(fronts[id]) >= float(v.s) - (half if careful else 0.0):
			return "caught by the fire front '%s'" % id
	for b: Dictionary in frame.get("blasts", []):
		var c := Vector2(float(b.s), float(b.side))
		var at := Vector2(float(v.s), float(v.get("real_side", v.side)))
		var d := body_distance(c, at, half, float(spec.width) * 0.5) if careful else c.distance_to(at)
		if d <= float(LevelCatalog.BLAST.kill):
			return "killed by the blast of %s" % b.id
		if not bool(runner.get("wrecks", true)) and d <= float(LevelCatalog.BLAST.throw):
			return "thrown by the blast of %s" % b.id
	return ""
