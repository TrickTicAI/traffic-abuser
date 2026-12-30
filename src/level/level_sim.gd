## The plan simulation: the level's traffic, hazards and events stepped on the
## plan clock, with vehicles as points on rails (place along the road, lane,
## speed) driven by the same rules the real drivers follow: cruise speed, the
## flow's behaviours, keeping distance to the vehicle ahead.
##
## It answers "where is everything at time t when nobody disturbs it". The map
## draws it, the validator searches it, and the running game uses it for
## traffic that is too far from the runner to be a physical vehicle and for
## the formation a checkpoint restart rebuilds. It is not the physics: pile-ups
## and thrown wrecks happen only in the game.
##
## Events triggered by the runner fire when the runner passes them; with
## `follow_reference` the runner is the three-star reference line.
class_name LevelSim
extends RefCounted

const ACCEL := 4.0                # the drivers' limits, as in the game's driver model
const BRAKE := 9.0
## Distance keeping. The game's drivers take min_gap and headway per vehicle;
## a flow's vehicles keep 60 % of the flow's smallest written gap (at most
## KEEP_GAP), so a convoy written 3 m apart stays 3 m apart.
const KEEP_GAP := 4.0
const WAVE_EASE := 60.0             # metres before a brake wave's window over which an arriving vehicle slows into it
const CAUTION_RANGE := 150.0       # how far ahead drivers see hazard lights in their lane
const CAUTION_BRAKE := 7.0         # m/s2 they brake at for it
const CAUTION_STOP := 4.0          # metres short of it they stop
const KEEP_SHARE := 0.6
const HEADWAY := 0.05
const LANE_CHANGE_SPEED := 1.6
const LANE_TOLERANCE := 1.9
const RAMP_APPROACH := 80.0
## formation_steps() runs the plan this many plan seconds a step.
const FORMATION_CHUNK := 0.5
## Metres before an exit's nose where its vehicles start to move out to the
## exit lane: the move takes about 3 s, and a physical truck trails its driver
## by a second, so it is wholly on the exit lane well before the nose.
const EXIT_APPROACH := 120.0
## An exit lane or an on-ramp runs beside the road, its middle this far outside the outer lane's middle.
const SIDE_LANE := 5.0
## What pulls a flying vehicle down: the project's gravity, as the physics uses it.
static var VEHICLE_GRAVITY := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
const EXPLOSION_DELAY := 2.0        # a fuel tanker's fuse and blast: LevelCatalog.BLAST, worked out in LevelFire
const EXPLOSION_RADIUS := 15.0      # the inner third (5 m) kills, the rest throws
const RESTART_CLEARANCE := 4.0
## A vehicle on an upper road is gone from the plan this far past the road's end.
const UPPER_GONE := 140.0

var plan: LevelPlan
var time := 0.0
## Every vehicle on the simulated stretch, as dictionaries:
## id, flow, k, kind, s (middle), side, lane (where it is heading, from 1),
## home (its flow's lane), v, cruise, half (half its length), wreck, wreck_t,
## why, off (on an on-ramp or exit: not on the road), and what LevelIncidents
## puts on it (parked, queued, shed_t, swerved, blind). The game sets `held` on
## a vehicle it has made physical: the simulation then only works out what its
## driver wants (cruise, lane, wreck) and takes its place and speed as given.
var vehicles: Array = []
## What happened, in order: {t, what, id, why} with what one of spawn, wreck,
## gone, event, explode, pileup (a vehicle ran into a wreck), overlap (two
## driving vehicles in one place: a mistake in the level), removed, and the
## incidents' queue, spill, no_spill, swerve, horn, shunt, release (LevelIncidents).
var log: Array = []
var player_s := 0.0
## The runner's lane (from 1), for events that ask for one; 0 = unknown, which
## lets them fire (the reference runner has no lane).
var player_lane := 0
## The plan vehicle the runner stands on ("" in the air, on the road or on the plan's own runner).
var player_on := ""
var follow_reference := true
## How many times slower than the three-star reference line the plan's runner
## is (1: the reference; above 1 slower). Events the runner triggers fire when
## that runner passes them: the validator checks each kind of runner on a plan
## paced for it (LevelPlan.paced_trace).
var pace := 1.0
## Fire: chain fronts and the blasts of the last step (see LevelFire).
var fire: Dictionary = LevelFire.fresh()
## Boulders: the impacts of the last step and the rolling rocks (see LevelRocks).
var rocks: Dictionary = LevelRocks.fresh()
## The section whose restart formation this simulation started from (0 = level start).
var formation_section := 0

var _flow := {}                 # flow id -> {flow, anchor, next_k, count}
var _fired := {}                # event id -> true
var _hazard := {}               # hazard id -> {on, fires: [hazard times]}
## Seconds the hazards have been held still (the Freeze pickup). Hazards run
## on their own clock, the plan's time less this: a cycle and a fired hazard
## both pick up where they stopped. A plan that nobody plays never freezes.
var hazard_delay := 0.0
var _wave_front := {}           # "flow|behaviour index" -> k of the front vehicle when the wave began
## A lift bridge's state in this simulation (LevelLift): {} until its event; {"t0", "tail"} once it runs.
var lift := {}
## Off for a simulation recorded for the route search: the event only notes its moment (see LevelTrace).
var lift_live := true
var _speed_changes: Array = []   # [{t, add, over}]: event actions "speed", every flow's speed changed from then on
## The plan's incident hazards, sorted once (see LevelIncidents.kit).
var incidents := {}
var _ramps := {}
var _exits := {}
var _entries := {}
var _gaps: Array = []

func _init(p_plan: LevelPlan) -> void:
	plan = p_plan
	for r: Dictionary in plan.def.data.road.ramps:
		_ramps[String(r.id)] = r
	for e: Dictionary in plan.def.data.road.exits:
		_exits[String(e.id)] = e
	for e: Dictionary in plan.def.data.road.entries:
		_entries[String(e.id)] = e
	_gaps = plan.def.data.road.gaps

# ---- starting -----------------------------------------------------------------------

## The level start: plan time 0, traffic as declared.
func reset() -> void:
	time = 0.0
	vehicles.clear()
	log.clear()
	_flow.clear()
	_fired.clear()
	_hazard.clear()
	_wave_front.clear()
	_speed_changes.clear()
	lift = {}
	fire = LevelFire.fresh()
	rocks = LevelRocks.fresh()
	formation_section = 0
	player_s = plan.start_at
	for h: Dictionary in plan.hazards:
		_hazard[String(h.id)] = {"on": bool(h.starts_on), "fires": []}
	for f: Dictionary in plan.flows:
		if not bool(f.on_event) and not bool(f.restart_only):
			_start_flow(f, plan.section_time(String(f.section)))
	LevelOncoming.reset(self)
	LevelCrossing.step(self)       # the cross traffic of this moment (level_crossing.gd)

## The restart formation of a section: the plan run undisturbed up to that
## section's time, then the section's restart-only vehicles (its start
## vehicle) put in place, with any plan vehicle in their way taken out.
## Nothing here depends on how the runner got there.
func formation(section: int) -> void:
	Steps.run_all(formation_steps(section))

## formation() in steps (see Steps), for a caller that spreads it over frames:
## the plan's run up to the section goes FORMATION_CHUNK plan seconds a step.
## The steps take exactly the plan steps formation() takes.
func formation_steps(section: int) -> Array:
	return [_formation_start.bind(section)]

func _formation_start(section: int) -> Array:
	reset()
	if section <= 0:
		return []
	return [_formation_advance.bind(section)]

func _formation_advance(section: int) -> Array:
	var target := float(plan.sections[section].time)
	advance_to(minf(target, time + FORMATION_CHUNK))
	if time + LevelPlan.DT * 0.5 < target:
		return [_formation_advance.bind(section)]
	return [_formation_place.bind(section)]

func _formation_place(section: int) -> void:
	var sec: Dictionary = plan.sections[section]
	formation_section = section
	player_s = float(sec.at)
	LevelFire.formation(self, sec)
	for f: Dictionary in plan.flows:
		if not bool(f.restart_only) or String(f.section) != String(sec.id):
			continue
		for k in int(f.count):
			var v := _make(f, k, plan.nominal_s(f, k, time, time))
			# It drives as its lane's traffic does by now (an event's change of speed applied).
			v.v = maxf(float(v.base_speed) + speed_added(), 0.0)
			v.cruise = v.v
			# What is in its way: a vehicle in its lane, one on its way into that
			# lane from the next (back from a swerve around a shed load: it would
			# come down on the start vehicle half a second into the restart), or one
			# already moving out of that lane to an exit this one will take too.
			var kept: Array = []
			for o: Dictionary in vehicles:
				var beside: bool = absf(float(o.side) - float(v.side)) < LANE_TOLERANCE \
					or (not o.has("side_target") and _where(o) == _where(v) and int(o.lane) == int(v.lane) \
						and absf(float(o.side) - float(v.side)) < LevelCatalog.LANE_WIDTH + LANE_TOLERANCE) \
					or (o.has("side_target") and int(o.lane) == int(v.lane) and is_equal_approx(float(o.side_target), _exit_side(f)))
				var clash: bool = not bool(o.off) and not o.has("fixture") and beside \
					and absf(float(o.s) - float(v.s)) < float(o.half) + float(v.half) + RESTART_CLEARANCE
				if clash:
					log.append({"t": time, "what": "removed", "id": o.id, "why": "in the way of %s at the restart" % v.id})
				else:
					kept.append(o)
			vehicles = kept
			vehicles.append(v)
			log.append({"t": time, "what": "spawn", "id": v.id, "why": "restart formation"})

## Where a flow's vehicles go when they take an exit (NAN when they take none).
func _exit_side(f: Dictionary) -> float:
	for b: Dictionary in f.behaviours:
		if String(b.type) == "take_exit" and _exits.has(String(b.exit)):
			return side_lane(String(_exits[String(b.exit)].side))
	return NAN

## A copy that runs on by itself: the game keeps one formation per checkpoint
## and restarts from a copy of it.
func clone() -> LevelSim:
	var c := LevelSim.new(plan)
	c.time = time
	c.vehicles = vehicles.duplicate(true)
	c.log = log.duplicate(true)
	c.player_s = player_s
	c.player_lane = player_lane
	c.player_on = player_on
	c.follow_reference = follow_reference
	c.formation_section = formation_section
	for id: String in _flow:
		c._flow[id] = (_flow[id] as Dictionary).duplicate()     # the flow itself is shared: it never changes
	c._fired = _fired.duplicate(true)
	c._hazard = _hazard.duplicate(true)
	c.hazard_delay = hazard_delay
	c._wave_front = _wave_front.duplicate(true)
	c._speed_changes = _speed_changes.duplicate(true)
	c.lift = lift.duplicate(true)
	c.lift_live = lift_live
	c.pace = pace
	c.fire = fire.duplicate(true)
	c.rocks = rocks.duplicate(true)
	return c

## Where an exit lane or an on-ramp runs: metres right of the driving line.
func side_lane(side: String) -> float:
	return plan.lane_offset(float(plan.lanes)) + SIDE_LANE if side == "right" else plan.lane_offset(1.0) - SIDE_LANE

func advance_to(t: float) -> void:
	while time + LevelPlan.DT * 0.5 < t:
		step(LevelPlan.DT)

func find(id: String) -> Dictionary:
	for v: Dictionary in vehicles:
		if String(v.id) == id:
			return v
	return {}

## Whether a hazard is switched on, and the plan times it was fired at by events.
func hazard_switch(hazard_id: String) -> Dictionary:
	return _hazard.get(hazard_id, {"on": false, "fires": []})

## The hazards' clock now, or at plan time `at`.
func hazard_time(at := NAN) -> float:
	return (time if is_nan(at) else at) - hazard_delay

## A vehicle is set off from outside the plan (a Pulse shot at a fuel tanker):
## hazard lights for `warn` seconds, then it wrecks. False when it cannot be
## (not in the plan, a wreck already, or already going).
func set_off(vehicle_id: String, warn: float, why: String) -> bool:
	var v := find(vehicle_id)
	if v.is_empty() or bool(v.wreck) or v.has("doom_t") or v.has("gone"):
		return false
	_doom(v, warn, why)
	return true

## "off", "warn" or "active" for a hazard right now, or at plan time `at`
## (the game passes its own clock, which runs between the plan's steps).
func hazard_state(h: Dictionary, at := NAN) -> String:
	if LevelCatalog.HAZARDS[String(h.type)].effect == "front":
		return LevelFire.state(self, h)
	if LevelCatalog.HAZARDS[String(h.type)].effect == "collapse":
		return LevelCollapse.state(self, h, at)
	var now := hazard_time(at)
	var st: Dictionary = _hazard[String(h.id)]
	var best := "off"
	for ft: float in st.fires:
		var u := now - ft
		var active_for := float(h.active) if float(h.active) > 0.0 else 1.0
		if u >= float(h.warn) and u < float(h.warn) + active_for:
			return "active"
		if u >= 0.0 and u < float(h.warn):
			best = "warn"
	if not bool(st.on):
		return best
	if float(h.period) <= 0.0 and bool(LevelCatalog.HAZARDS[String(h.type)].timed):
		return best         # a timed hazard without a cycle only acts when fired
	var cyc := LevelPlan.cycle_state(h, now)
	return cyc if cyc != "off" else best

# ---- one step -----------------------------------------------------------------------

func step(dt: float) -> void:
	time += dt
	if follow_reference:
		player_s = plan.ref_s(time / pace)
	_run_events()
	_containers()
	_enter()
	LevelCrossing.step(self)       # the cross traffic of this moment (level_crossing.gd)
	LevelOncoming.step(self)
	# Front to back, ties by id, so every run steps vehicles in the same order.
	vehicles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.s) > float(b.s) if float(a.s) != float(b.s) else String(a.id) < String(b.id))
	for i in vehicles.size():
		var v: Dictionary = vehicles[i]
		if v.has(LevelCrossing.KEY): continue       # cross traffic runs on the clock alone (level_crossing.gd)
		if v.has("fixture"):
			continue        # a fixed structure (a toll canopy): it is in the list as a place to stand, nothing more
		if v.has(LevelSlide.SLIDING): LevelSlide.step(self, v, dt); continue       # sliding off the road: its own motion (behaviours/slide_wide.gd)
		if LevelHold.step(self, v, dt): continue       # its hold ran out: the leave's own motion (behaviours/leave_after_hold.gd)
		if LevelRoadHazards.step(self, v, dt): continue       # a bulldozer shoves it: the shove's own motion (hazards/road_hazards.gd)
		if v.has("doom_t") and not bool(v.wreck) and time >= float(v.doom_t):
			_wreck(v, String(v.doom_why))       # its hazard lights have run their time
		if bool(v.wreck):
			if v.has("on"):
				LevelOncoming.wrecked(self, v, dt)
				continue
			var coast_from := float(v.s)
			v.v = maxf(float(v.v) - BRAKE * dt, 0.0)
			v.s = float(v.s) + float(v.v) * dt
			_wall_stop(i, coast_from)
			continue
		if v.has("fly") and not v.has("held"):
			LevelKickers.fly_step(self, v, dt)     # in the air off a kicker: its flight, not its driver
			continue
		if v.has("on"):
			LevelOncoming.drive(self, i, dt)        # it drives the other way: its own driver
			continue
		_drive(v, i)
		LevelIncidents.drive(self, i)     # parked, queued at a stop, shedding a load, a runaway
		LevelRocks.drive(self, i)         # round a rock or a wreck in its lane (go_round)
		v.cruise = minf(minf(float(v.cruise), minf(_caution(i), _falling(v))), _shut_lane(v))
		v.cruise = LevelOncoming.cap(self, i, float(v.cruise))      # a lane shut by a crash ahead
		if plan.lift != null and plan.lift.drive(self, v, i):
			continue        # parked for a lift bridge: it stays where it is, and turns with the leaf
		v.cruise = LevelRoadHazards.cap(self, i, float(v.cruise))       # a bulldozer coming down its lane (hazards/road_hazards.gd)
		if v.has("held"):
			if v.has("up"): _on_upper(v)       # held on an upper road: from the body's place it leaves with its road past the end, as an unheld one does
			else: LevelTerraces.on_main(self, v)
			_held_gaps(v)       # held on the main road: a gap its body reaches and cannot cross takes it, as it takes an unheld one
			continue        # a physical vehicle in the game: its place and speed come from there
		var desired := float(v.cruise)
		# The nearest vehicle ahead in the same lane sets the pace.
		for j in range(i - 1, -1, -1):
			var o: Dictionary = vehicles[j]
			if float(o.s) - float(v.s) > 120.0 or v.has("blind"):
				break           # (a runaway's driver does not see who is ahead)
			if _where(o) == _where(v) and absf(float(o.side) - float(v.side)) < LANE_TOLERANCE:
				var gap := float(o.s) - float(o.half) - float(v.s) - float(v.half)
				if gap < -1.0:
					# Into a wreck is a pile-up, the expected end of a crash. Into
					# a driving vehicle means the level put two vehicles in one place.
					var what := "pileup" if bool(o.wreck) or _wreck_ahead(o, 80.0) else "overlap"
					log.append({"t": time, "what": what, "id": v.id, "why": "runs into %s" % o.id})
					_wreck(v, "ran into %s" % o.id)
					_wreck(o, "hit by %s" % v.id)
				var safe := float(v.keep) + maxf(float(v.v), 0.0) * HEADWAY
				desired = minf(desired, maxf(float(o.v), 0.0) + (gap - safe) * 0.8)
				break
		desired = maxf(desired, 0.0)
		v.v = maxf(float(v.v) + clampf((desired - float(v.v)) * 3.0, -BRAKE, ACCEL) * dt, 0.0)
		var before := float(v.s)
		v.s = before + float(v.v) * dt
		v.side = move_toward(float(v.side), float(v.get("side_target", plan.lane_offset(float(v.lane)))), float(v.get("side_rate", LANE_CHANGE_SPEED)) * dt)
		if v.has("up"):
			_on_upper(v)
		else:
			LevelTerraces.on_main(self, v)
		if not bool(v.off):
			_road_effects(v, before)
	LevelAbove.step(self)       # lasers cut, drops land, the wrecking ball knocks (hazards/above.gd)
	LevelRocks.step(self, dt)
	LevelFire.step(self, dt)
	LevelCollapse.step(self, dt)       # a collapse wave's segments drop (level_collapse.gd)
	LevelRoadHazards.after(self)       # barrels meet what they roll into (hazards/road_hazards.gd)
	var kept: Array = []
	for v: Dictionary in vehicles:
		if v.has("gone"):
			log.append({"t": time, "what": "gone", "id": v.id, "why": v.gone})
		elif float(v.s) <= plan.hi and not (v.has("on") and float(v.s) < plan.lo):
			kept.append(v)
	vehicles = kept

## A vehicle of an upper road: how high its road is here and how fast that
## changes, and whether it is beside the main road at all. Before the upper
## road joins and after it leaves, nobody can reach it; past its end it has
## left the level and takes a rider with it.
func _on_upper(v: Dictionary) -> void:
	var u := plan.def.upper_road(String(v.up))
	var s := float(v.s)
	v.y = u.height(s)
	v.vy = u.climb_rate(s, float(v.v))
	v.off = not u.covers(s)
	if s > u.to and not v.has("leaving"):
		v.leaving = String(v.up)
	if s > u.to + UPPER_GONE:
		v.gone = "left with the %s road" % v.up
	LevelTerraces.on_upper(self, v, u)       # a terrace's end, a lane into a tunnel (level_terraces.gd)

## Which piece of road a vehicle is on: the road itself, an on-ramp, or an
## exit. Only vehicles on the same piece can be in each other's way.
func _where(v: Dictionary) -> String:
	if v.has(LevelCrossing.KEY): return "x:" + String(v[LevelCrossing.KEY])       # a cross road: never in the main road's way (level_crossing.gd)
	if v.has("fixture"):
		return "fixture:" + String(v.id)     # never in a vehicle's way: traffic passes under or beside it
	if v.has("pour"):
		return "pour:" + String(v.id)        # off the end of a terrace, on the shelf below (LevelTerraces)
	if v.has("on"):
		return "on"                        # oncoming traffic: a road piece of its own (LevelOncoming)
	if v.has("up"):
		return "up:" + String(v.up)       # an upper road is a road of its own from end to end
	if not bool(v.off):
		return ""
	if v.has("leaving"):
		return "out:" + String(v.leaving)
	return "in:" + String((_flow[String(v.flow)].flow as Dictionary).entry)

## Is there a wreck in this vehicle's lane within `within` metres ahead of it?
## (Then a crash into it is part of that pile-up, not a level mistake.)
func _wreck_ahead(v: Dictionary, within: float) -> bool:
	for o: Dictionary in vehicles:
		if bool(o.wreck) and float(o.s) > float(v.s) and float(o.s) - float(v.s) <= within \
				and absf(float(o.side) - float(v.side)) < LANE_TOLERANCE:
			return true
	return false

## Drivers behind a vehicle of a signalled crash (an event's wreck with
## `stop`: one the level is about to wreck or has wrecked that way, or one
## already stopping for it) slow down and stop short of it instead of running into it. A crash nobody signalled still ends in a pile-up.
## Returns the speed that stops vehicle `i` CAUTION_STOP metres behind it.
func _caution(i: int) -> float:
	var v: Dictionary = vehicles[i]
	for j in range(i - 1, -1, -1):
		var o: Dictionary = vehicles[j]
		if float(o.s) - float(v.s) > CAUTION_RANGE:
			break
		if (o.has("doom_stop") or o.has("caution")) and _where(o) == _where(v) and absf(float(o.side) - float(v.side)) < LANE_TOLERANCE:
			# Stopping for hazard lights, it puts its own on: the queue behind stops the same way.
			if not v.has("caution"):
				v.caution = true
				log.append({"t": time, "what": "caution", "id": v.id, "why": "hazard lights ahead on %s" % o.id})
			var room := float(o.s) - float(o.half) - float(v.s) - float(v.half) - CAUTION_STOP
			return sqrt(2.0 * CAUTION_BRAKE * maxf(room, 0.0))
	return INF

## What the vehicle's flow tells its driver right now: cruise speed and lane.
## What the events' "speed" actions add to every flow's speed now (a surge
## comes on over its `over` seconds).
func speed_added() -> float:
	var add := 0.0
	for c: Dictionary in _speed_changes:
		add += float(c.add) * (clampf((time - float(c.t)) / float(c.over), 0.0, 1.0) if float(c.over) > 0.0 else 1.0)
	return add

## The speed a lane shut by something that landed on it and stays (a falling
## container with `stays`) leaves a driver behind it: from the warning on
## they brake to stop CAUTION_STOP short of it. A driver too close to stop
## when the warning began drives on (`runs`), and is under it or past it when
## it lands. INF for everyone else.
func _shut_lane(v: Dictionary) -> float:
	var limit := INF
	for h: Dictionary in plan.hazards:
		if float(h.params.get("stays", 0.0)) <= 0.0 or (_hazard[String(h.id)].fires as Array).is_empty():
			continue
		if v.has("up") or not _covers(h, plan.def.lane_at(float(v.side))) or (v.get("runs", []) as Array).has(h.id):
			continue
		var room := shut_from(h) - CAUTION_STOP - (float(v.s) + float(v.half))
		if room < -CAUTION_STOP - 1.0:
			continue          # already under it or past it
		var here := sqrt(2.0 * CAUTION_BRAKE * maxf(room, 0.0))
		if here < float(v.cruise) and not v.has("caution"):
			# Braking for it, it puts its hazard lights on: the queue behind stops short of it in turn.
			v.caution = true
			log.append({"t": time, "what": "caution", "id": v.id, "why": "its lane is shut ahead by %s" % h.id})
		limit = minf(limit, here)
	return limit

## Where a hazard that stays shuts its lane from: the rear end of what landed.
static func shut_from(h: Dictionary) -> float:
	return float(h.at) - float(h.params.get("length", LevelCatalog.HAZARDS[String(h.type)].params.get("length", 6.0))) * 0.5

## A hazard that stays has just been fired: the drivers in its lanes who can
## no longer stop short of it are marked to drive on.
func _mark_runs(h: Dictionary) -> void:
	if float(h.params.get("stays", 0.0)) <= 0.0:
		return
	for v: Dictionary in vehicles:
		if v.has("up") or bool(v.wreck) or not _covers(h, plan.def.lane_at(float(v.side))):
			continue
		var room := shut_from(h) - CAUTION_STOP - (float(v.s) + float(v.half))
		if float(v.v) * float(v.v) / (2.0 * CAUTION_BRAKE) > room - float(v.v) * 0.3:
			if not v.has("runs"):
				v.runs = []
			(v.runs as Array).append(h.id)

func _drive(v: Dictionary, i := -1) -> void:
	var st: Dictionary = _flow[String(v.flow)]
	var f: Dictionary = st.flow
	var k := int(v.k)
	var cruise := maxf(float(v.base_speed) + speed_added(), 0.0)
	var lane := int(v.home)
	var s := float(v.s)
	var t := time - float(st.anchor)
	v.erase("side_target")
	if String(f.entry) != "" and bool(v.off) and not v.has("leaving"):
		# Coming up an on-ramp beside the road: on the road once its middle passes the joining point.
		var en: Dictionary = _entries[String(f.entry)]
		v.off = s < float(en.at)
		if bool(v.off):
			v.side_target = side_lane(String(en.side))
	var list: Array = f.behaviours
	for bi in list.size():
		var b: Dictionary = list[bi]
		if not _selected(b, k):
			continue
		if LevelSideways.is_move(b): lane = LevelSideways.drive(self, v, b, bi, lane); continue       # signal, then the move (behaviours/sideways.gd)
		match String(b.type):
			"weave":
				var u := t - float(b.get("phase", 0.0)) - float(b.get("stagger", 0.0)) * float(maxi(k, 0))
				var first := fposmod(u, float(b.period)) < float(b.period) * 0.5
				lane = int(b.lanes[0]) if first else int(b.lanes[1])
			"brake_wave":
				var key := "%s|%d" % [f.id, bi]
				if t >= float(b.start) and not _wave_front.has(key):
					_wave_front[key] = _front_k(String(f.id))
				if _wave_front.has(key):
					var u := t - float(b.start) - float(b.get("stagger", 0.4)) * float(maxi(k - int(_wave_front[key]), 0))
					var repeat := float(b.get("repeat", 0.0))
					if repeat > 0.0 and u >= 0.0:
						u = fposmod(u, repeat)
					# With a window (`from`, `until`), only the vehicles in it slow; one
					# coming up to it in a slow phase eases down over WAVE_EASE metres.
					var w_from := float(b.get("from", -1.0))
					var w_until := float(b.get("until", -1.0))
					var into := 1.0 if w_from < 0.0 else clampf(1.0 - (w_from - s) / WAVE_EASE, 0.0, 1.0)
					if w_until >= 0.0 and s >= w_until:
						into = 0.0
					if u >= 0.0 and u < float(b.hold) and into > 0.0:
						cruise = minf(cruise, lerpf(cruise, float(b.to_speed), into))
			"speed_zone":
				if s >= float(b.from) and s < float(b.to):
					cruise = float(b.speed)
			"swerve":
				var back := float(b.get("back_at", -1.0))
				if s >= float(b.at) and (back < 0.0 or s < back):
					lane = int(b.to_lane)
			"leave_slots", "merge":
				var lc := LevelTaper.drive(self, v, i, b, cruise, lane)      # lane tapers (level_taper.gd)
				cruise = float(lc[0])
				lane = int(lc[1])
			"take_ramp":
				var r: Dictionary = _ramps.get(String(b.ramp), {})
				if not r.is_empty() and s >= float(r.at) - RAMP_APPROACH and s < float(r.at) + 40.0:
					lane = int(r.lane)
					if float(b.get("speed", -1.0)) > 0.0:
						cruise = float(b.speed)
			"wreck_at":
				if s >= float(b.at):
					_doom(v, float(b.get("warn", 1.2)), "wreck_at %s" % b.at)
			"slide_wide": LevelSlide.drive(self, v, b)       # signal, then the slide (behaviours/slide_wide.gd)

			"tip", "kick":
				LevelDump.drive(self, v, b)        # a dump truck's bed (its program on the plan clock)
			"queue":
				if i >= 0:
					cruise = LevelQueue.drive(self, i, b, cruise)
			"take_exit":
				var e: Dictionary = _exits.get(String(b.exit), {})
				if not e.is_empty() and s >= float(e.at) - EXIT_APPROACH:
					v.side_target = side_lane(String(e.side))     # out to the exit lane beside the road
					if s >= float(e.at):
						# Past the exit's nose it is off the road; a runner can still jump back for a while.
						v.off = true
						v.leaving = String(e.id)
						if s >= float(e.at) + float(e.get("length", 30.0)):
							v.gone = "left by exit %s" % e.id
	v.cruise = cruise
	v.lane = lane

static func _selected(b: Dictionary, k: int) -> bool:
	if b.has("only"):
		for n: Variant in b.only:
			if int(n) == k:
				return true
		return false
	if b.has("every"):
		return posmod(k - int(b.get("offset", 0)), int(b.every)) == 0
	return true

func _front_k(flow_id: String) -> int:
	var best := 1 << 30
	for v: Dictionary in vehicles:
		if String(v.flow) == flow_id:
			best = mini(best, int(v.k))
	return 0 if best == 1 << 30 else best

## Roadblocks, falling things, gaps: what the road does to a vehicle that just moved.
func _road_effects(v: Dictionary, before: float) -> void:
	var front := float(v.s) + float(v.half)
	var lane := plan.def.lane_at(float(v.side))
	for h: Dictionary in plan.hazards:
		var effect := String(LevelCatalog.HAZARDS[String(h.type)].effect)
		if effect != "lane_block" and effect != "lane_kill":
			continue
		if not _covers(h, lane) or hazard_state(h) != "active":
			continue
		var at := float(h.at)
		if effect == "lane_block":
			if front >= at and before + float(v.half) < at + 2.0:
				v.s = at - float(v.half)
				v.v = 0.0
				_wreck(v, "hit %s" % h.id)
		else:
			var reach := float(h.params.get("length", LevelCatalog.HAZARDS[String(h.type)].params.get("length", 6.0))) * 0.5
			if front >= at - reach and float(v.s) - float(v.half) <= at + reach:
				_wreck(v, "hit by %s" % h.id)
	if not v.has("up") and LevelKickers.plan_drive(self, v):
		return                # up a kicker's lip and over its gap: LevelKickers flies it
	_gaps_reached(v, before)

## A gap of the main road the vehicle's front reached since `before` (its
## middle then) takes it, unless a kicker's or a ramp's flight carries it over.
func _gaps_reached(v: Dictionary, before: float) -> void:
	if v.has("up") or bool(v.off):
		return            # the main road's gaps are not in an upper road, an exit lane or an on-ramp
	var front := float(v.s) + float(v.half)
	var lane := plan.def.lane_at(float(v.side))
	for g: Dictionary in _gaps:
		if plan.lift != null and plan.lift.covers(g):
			continue         # a lift bridge's leaf is road
		if before + float(v.half) < float(g.from) and front >= float(g.from):
			if not LevelGorge.open_in(g, lane):
				continue     # a gorge beside a causeway: this lane keeps its deck (level_gorge.gd)
			if not LevelKickers.at_gap(plan.def.data.road.get("kickers", []), g, lane).is_empty():
				continue     # a kicker's gap: its vehicles fly it (LevelKickers)
			if not _clears_gap(v, lane, g):
				v.gone = "fell into gap %s" % g.id

## A vehicle the game holds: its place comes from its body each step, so the
## gaps are judged between the place it had at the last step and this one.
func _held_gaps(v: Dictionary) -> void:
	var before := float(v.get("held_s", v.s))
	v.held_s = float(v.s)
	if before > float(v.s) or float(v.s) - before > 10.0:
		before = float(v.s)     # held again after a while, or a restart: no stretch to judge
	if not bool(v.wreck) and not v.has("fly") and not v.has("y"):
		_gaps_reached(v, before)

## A wreck coasting into a wall (a lane_block hazard: a roadblock, a rubble
## wall) stops at its face, behind the wrecks already stopped there, instead
## of sliding through it (where the game would build its body inside the rock).
func _wall_stop(i: int, before: float) -> void:
	var v: Dictionary = vehicles[i]
	if v.has("held") or bool(v.off):
		return
	var lane := plan.def.lane_at(float(v.side))
	for h: Dictionary in plan.hazards:
		if String(LevelCatalog.HAZARDS[String(h.type)].effect) != "lane_block" or not _covers(h, lane) or hazard_state(h) != "active":
			continue
		var at := float(h.at)
		if before + float(v.half) >= at + 2.0:
			continue            # it was past the wall already
		var face := at
		for j in range(i - 1, -1, -1):
			var o: Dictionary = vehicles[j]
			if float(o.s) - float(v.s) > 80.0:
				break
			if bool(o.wreck) and float(o.s) - float(o.half) <= at and _where(o) == _where(v) and absf(float(o.side) - float(v.side)) < LANE_TOLERANCE:
				face = minf(face, float(o.s) - float(o.half))
		if float(v.s) + float(v.half) > face:
			v.s = face - float(v.half)
			v.v = 0.0

## Does a vehicle reaching a gap's edge get across? Only off a ramp in its
## lane, and only if its speed carries it the gap's length.
func _clears_gap(v: Dictionary, lane: int, g: Dictionary) -> bool:
	var width := float(g.to) - float(g.from)
	if width <= 1.5:
		return true
	for r: Dictionary in _ramps.values():
		if int(r.lane) != lane or absf(float(r.at) - float(g.from)) > 2.5:
			continue
		var angle := atan2(float(r.height), float(r.length))
		var up := float(v.v) * sin(angle)
		var air := (up + sqrt(up * up + 2.0 * VEHICLE_GRAVITY * float(r.height))) / VEHICLE_GRAVITY
		return float(v.v) * cos(angle) * air >= width + float(v.half)
	return false

static func _covers(h: Dictionary, lane: int) -> bool:
	for l: Variant in h.lanes:
		if int(l) == lane:
			return true
	return false

## The driver is lost: hazard lights for `warn` seconds, then the vehicle is a wreck.
## With `stop` the drivers behind it see the lights and stop short of it;
## without, they find out too late and pile into the wreck.
func _doom(v: Dictionary, warn: float, why: String, stop := false) -> void:
	if bool(v.wreck) or v.has("doom_t"):
		return
	if warn <= 0.0:
		_wreck(v, why)
		return
	if stop:
		v.doom_stop = true
	v.doom_t = time + warn
	v.doom_why = why
	log.append({"t": time, "what": "warn", "id": v.id, "why": why, "until": time + warn})

func _wreck(v: Dictionary, why: String) -> void:
	if bool(v.wreck) or v.has("fixture"):
		return
	v.wreck = true
	v.wreck_t = time
	v.why = why
	log.append({"t": time, "what": "wreck", "id": v.id, "why": why})

## A falling container that an event dropped stays where it landed: the plan
## keeps it as a stopped wreck in each of its lanes (kind "container", marked
## `prop`: the hazard builds its body, not the traffic). Drivers behind it stop
## short of it, as behind a signalled crash, and a runner can stand on it.
func _containers() -> void:
	for h: Dictionary in plan.hazards:
		if String(h.type) != "falling_container":
			continue
		var fires: Array = _hazard[String(h.id)].fires
		for i in fires.size():
			if hazard_time() + 0.0001 < float(fires[i]) + float(h.warn):       # fire times are hazard times
				continue
			for l: Variant in h.lanes:
				var id := "%s.%d.%d" % [h.id, i, int(l)]
				if not find(id).is_empty():
					continue
				var length := float(h.params.get("length", LevelCatalog.HAZARDS[String(h.type)].params.length))
				vehicles.append({"id": id, "flow": "", "k": i, "kind": "container", "s": float(h.at), "side": plan.lane_offset(float(l)),
					"lane": int(l), "home": int(l), "v": 0.0, "base_speed": 0.0, "cruise": 0.0, "half": length * 0.5, "wreck": true,
					"wreck_t": time, "why": "landed", "keep": 0.0, "off": false, "prop": true, "doom_stop": true})
				log.append({"t": time, "what": "landed", "id": id, "why": "hazard %s" % h.id})

## Drivers stop short of the place a container is about to fall on, when they
## still can; one too close to stop drives on under it. Returns the speed that
## stops vehicle `v` CAUTION_STOP metres before the footprint.
func _falling(v: Dictionary) -> float:
	if bool(v.off) or v.has("up"):
		return INF
	var lane := plan.def.lane_at(float(v.side))
	for h: Dictionary in plan.hazards:
		if String(h.type) != "falling_container" or not _covers(h, lane) or hazard_state(h) != "warn":
			continue
		var reach := float(h.params.get("length", LevelCatalog.HAZARDS[String(h.type)].params.length)) * 0.5
		var room := float(h.at) - reach - float(v.s) - float(v.half) - CAUTION_STOP
		if room < 0.0:
			continue
		if not v.has("caution"):
			if float(v.v) * float(v.v) / (2.0 * BRAKE) > room:
				continue
			v.caution = true
			log.append({"t": time, "what": "caution", "id": v.id, "why": "the warning of %s ahead" % h.id})
		return sqrt(2.0 * CAUTION_BRAKE * room)
	return INF

# ---- flows --------------------------------------------------------------------------

func _start_flow(f: Dictionary, anchor: float) -> void:
	if LevelOncoming.is_flow(f):
		LevelOncoming.start_flow(self, f, anchor)
		return
	var count := int(f.count)
	var base := player_s if bool(f.relative) else 0.0
	var st := {"flow": f, "anchor": anchor, "base": base, "next_k": 0, "count": count}
	_flow[String(f.id)] = st
	var k0 := 0
	var k1 := count - 1
	if count == 0:
		# An endless stream: the numbers whose places are on the simulated stretch now.
		var lay := plan.layout(f)
		var pitch := float(lay.period) / float(lay.n)
		var head := base + float(f.front) + float(f.speed) * (time - anchor)
		k0 = ceili((head - plan.hi) / pitch) - int(lay.n) - 2
		k1 = floori((head - plan.lo) / pitch) + int(lay.n) + 2
	var last := k0 - 1
	# A parked flow stands where it is described, whenever the plan gets to it.
	var at_t := anchor if bool(f.get("parked", false)) else time
	for k in range(k0, k1 + 1):
		var s := plan.nominal_s(f, k, at_t, anchor, base)
		if s > plan.hi:
			last = k
			continue
		if s < plan.lo:
			break
		vehicles.append(_make(f, k, s))
		last = k
	st.next_k = last + 1

## Vehicles of running flows that have reached the back of the simulated stretch.
func _enter() -> void:
	for id: String in _flow:
		var st: Dictionary = _flow[id]
		var f: Dictionary = st.flow
		if bool(f.restart_only) or bool(f.get("parked", false)):
			continue
		if LevelOncoming.is_flow(f):
			LevelOncoming.enter(self, st)
			continue
		while int(st.count) == 0 or int(st.next_k) < int(st.count):
			var k := int(st.next_k)
			var s := plan.nominal_s(f, k, time, float(st.anchor), float(st.base))
			if s < plan.lo or plan.nominal_speed(f, k) <= 0.0:
				break
			st.next_k = k + 1
			var v := _make(f, k, s)
			# It comes in at the speed its driver would hold behind what is ahead; when a
			# queue has backed up to where it would come in, it stays away.
			var blocked := false
			for o: Dictionary in vehicles:
				if _where(o) != _where(v) or absf(float(o.side) - float(v.side)) >= LANE_TOLERANCE:
					continue
				if absf(float(o.s) - s) < float(o.half) + float(v.half) + 1.0:
					blocked = true
					break
				var gap := float(o.s) - float(o.half) - s - float(v.half)
				if gap > 0.0 and gap < 120.0:
					v.v = clampf(maxf(float(o.v), 0.0) + (gap - float(v.keep)) * 0.8, 0.0, float(v.v))
			if not blocked:
				vehicles.append(v)

func _make(f: Dictionary, k: int, s: float) -> Dictionary:
	if not _flow.has(String(f.id)):
		_flow[String(f.id)] = {"flow": f, "anchor": time, "base": 0.0, "next_k": int(f.count), "count": int(f.count)}
	var kind := LevelPlan.kind_of(f, k)
	var speed := plan.nominal_speed(f, k)
	var least := KEEP_GAP / KEEP_SHARE
	for g: Variant in f.gaps:
		least = minf(least, float(g))
	var entering: bool = String(f.entry) != "" and s < float(_entries.get(String(f.entry), {"at": -INF}).at)
	var side := side_lane(String(_entries[String(f.entry)].side)) if entering else plan.lane_offset(float(f.lane))
	var v := {"id": "%s#%d" % [f.id, k], "flow": String(f.id), "k": k, "kind": kind, "s": s,
		"side": side, "lane": int(f.lane), "home": int(f.lane), "v": speed,
		"base_speed": speed, "cruise": speed, "half": float(LevelCatalog.VEHICLES[kind].length) * 0.5,
		"wreck": false, "wreck_t": -1.0, "why": "", "keep": least * KEEP_SHARE, "off": entering}
	if bool(f.get("parked", false)):
		v.parked = true
		v.v = 0.0
	if bool(LevelCatalog.VEHICLES[kind].get("fixture", false)):
		v.fixture = true
	if LevelOncoming.is_flow(f):
		v.on = true
	var up := plan.def.upper_of(int(f.lane))
	if not up.is_empty():
		v.up = String(up.id)
		_on_upper(v)
		v.erase("gone")
	return v

# ---- events ------------------------------------------------------------------------

func _run_events() -> void:
	for e: Dictionary in plan.events:
		var id := String(e.id)
		if bool(e.once) and _fired.has(id):
			continue
		var w: Dictionary = e.trigger
		var hit := false
		match String(w.type):
			"player_passes":
				hit = player_s >= float(w.at) and not _fired.has(id)
				if hit and w.has("lane") and player_lane > 0 and player_lane != int(w.lane):
					_fired[id] = true      # passed in another lane: this event's moment is gone
					hit = false
			"finish":
				hit = player_s >= plan.finish_at and not _fired.has(id)
			"time":
				hit = time >= plan.section_time(String(e.section)) + float(w.t) and not _fired.has(id)
			"vehicle_enters":
				var inside := false
				for v: Dictionary in vehicles:
					if String(v.flow) == String(w.flow) and float(v.s) >= float(w.from) and float(v.s) <= float(w.to):
						inside = true
						break
				# Fires on the step a vehicle is first inside; again only after the stretch has been empty.
				hit = inside and not bool(_fired.get(id + "|inside", false))
				_fired[id + "|inside"] = inside
		if not hit:
			continue
		_fired[id] = true
		log.append({"t": time, "what": "event", "id": id, "why": String(w.type)})
		for a: Dictionary in e.actions:
			_act(a)

func _act(a: Dictionary) -> void:
	match String(a.type):
		"spawn":
			var f: Dictionary = {}
			for pf: Dictionary in plan.flows:
				if String(pf.id) == String(a.flow):
					f = pf
			if not f.is_empty() and not _flow.has(String(f.id)):
				_start_flow(f, time)
		"wreck":
			var warn := float(a.get("warn", 1.2))
			if float(a.get("ahead", -1.0)) >= 0.0:
				# The nearest vehicle of the flow whose rear is at least that far ahead of the runner.
				var pick := {}
				for v: Dictionary in vehicles:
					if String(v.flow) == String(a.flow) and not bool(v.wreck) and not bool(v.off) and not v.has("doom_t") \
							and float(v.s) - float(v.half) >= player_s + float(a.ahead) \
							and (pick.is_empty() or float(v.s) < float(pick.s)):
						pick = v
				if not pick.is_empty():
					_doom(pick, warn, "event", bool(a.get("stop", false)))
			else:
				for v: Dictionary in vehicles:
					if String(v.flow) == String(a.flow) and (int(a.get("index", -1)) < 0 or int(a.index) == int(v.k)):
						_doom(v, warn, "event", bool(a.get("stop", false)))
		"hazard":
			var st: Dictionary = _hazard.get(String(a.target), {})
			if not st.is_empty():
				match String(a.set):
					"on":
						st.on = true
					"off":
						st.on = false
					"fire":
						st.fires.append(hazard_time())
						for h: Dictionary in plan.hazards:
							if String(h.id) == String(a.target):
								_mark_runs(h)
								LevelFire.fired(self, h)
								LevelIncidents.fired(self, h)
								LevelRocks.fired(self, h)
		"lift":
			if plan.lift != null:
				plan.lift.fire(self)
		"speed":
			_speed_changes.append({"t": time, "add": float(a.add), "over": float(a.get("over", 0.0))})
		"release":
			LevelIncidents.release(self, String(a.flow))
		_:
			pass        # narrate, music, camera, collapse, open: the game acts on these; the log has them
