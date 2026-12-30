## A recording of the plan simulation: one frame every LevelPlan.DT with
## where every vehicle is and what every hazard is doing. Everything that
## asks "what does the level look like at time t" reads one of these.
class_name LevelTrace
extends RefCounted

## The plan this was recorded from (held weakly: the plan keeps its traces).
var plan: LevelPlan:
	get:
		return _plan.get_ref() as LevelPlan
var _plan: WeakRef
var t0 := 0.0
var dt := LevelPlan.DT
## The section whose restart formation the recording starts from (0 = level start).
var section := 0
## Each frame: {t, vehicles: [{id, flow, k, kind, s, side, lane, v, wreck, off}], by_id: {id: vehicle}, hazards: {id: state},
## fixtures: [the entries of `vehicles` that are fixed structures (`fixture` true)]}.
## `s` is the vehicle's middle, `lane` counts from 1, `off` is true while it
## is on an on-ramp or an exit and not on the road.
var frames: Array = []
## The simulation's log (see LevelSim.log): wrecks, vehicles gone, events, explosions, pile-ups, overlaps.
var log: Array = []
## A level with a lift bridge: the recording above is of the level with the
## bridge never raised, and this one is of the bridge raised when the
## reference runner reaches its trigger (from `lift_t0` on, to past the
## deadline). The route search plays every arrival at the trigger through it,
## whenever that arrival is: what the bridge does is counted from the runner's
## own arrival, as in the game.
var endgame: LevelTrace = null
## In an endgame recording: the plan time the lift started. -1 in any other.
var lift_t0 := -1.0
## In an endgame recording: the route searches started in it, kept (LevelRoutes._hand_over).
var handed := {}
## What a route search worked out about this recording and every later search uses again:
## frame index -> {vehicle id -> the vehicles in range of it there} (LevelRoutes.search).
var near := {}
## frame index -> {"from|to|top|runner's reach" -> LevelReach.transfer's answer there}.
var reach := {}

static func record(sim: LevelSim, until: float) -> LevelTrace:
	var tr := LevelTrace.new()
	tr._plan = weakref(sim.plan)
	tr.t0 = sim.time
	tr.section = sim.formation_section
	var lift := sim.plan.lift
	if lift != null and sim.lift.is_empty():
		sim.lift_live = false
	tr._grab(sim)
	while sim.time + tr.dt * 0.5 < until:
		sim.step(tr.dt)
		tr._grab(sim)
		if lift != null and tr.endgame == null and sim.lift.has("asked"):
			tr.endgame = _endgame(sim, lift)
	tr.log = sim.log.duplicate(true)
	if tr.endgame != null:
		for e: Dictionary in tr.endgame.log:
			if e.what == "overlap":
				tr.log.append(e)
	return tr

## The lift raised now, in a copy of the simulation: recorded to past its deadline.
static func _endgame(sim: LevelSim, lift: LevelLift) -> LevelTrace:
	var s2 := sim.clone()
	s2.lift_live = true
	s2.lift = {}
	# What is far behind the bridge never reaches it in that time.
	s2.vehicles = s2.vehicles.filter(func(v: Dictionary) -> bool: return float(v.s) > lift.trigger_at - 260.0)
	var seen := s2.log.size()
	lift.fire(s2)
	var eg := LevelTrace.new()
	eg._plan = weakref(sim.plan)
	eg.t0 = s2.time
	eg.section = sim.formation_section
	eg.lift_t0 = s2.time
	eg._grab(s2)
	while s2.time < eg.t0 + lift.deadline + 3.0:
		s2.step(eg.dt)
		eg._grab(s2)
	eg.log = s2.log.slice(seen)
	return eg

func _grab(sim: LevelSim) -> void:
	var vents: Array = sim.plan.def.data.road.get("updrafts", [])
	var flights := not (sim.plan.def.data.road.get("kickers", []) as Array).is_empty()
	var list: Array = []
	var fixed: Array = []
	var by_id := {}
	for v: Dictionary in sim.vehicles:
		var snap := {"id": v.id, "flow": v.flow, "k": v.k, "kind": v.kind, "s": v.s, "side": v.side,
			"lane": v.lane, "v": v.v, "wreck": v.wreck, "off": v.off}
		if v.has("up"):
			snap.up = v.up
			snap.y = v.y
			snap.vy = v.vy
		elif v.has("y"):
			# Up a kicker or in the air off one (LevelKickers); `air` while flying.
			snap.y = v.y
			snap.vy = v.vy
			if v.has("fly"):
				snap.air = true
		for vent: Dictionary in vents:
			if int(v.lane) == int(vent.lane) and absf(float(v.s) - float(vent.at)) <= float(LevelCatalog.VEHICLES[v.kind].length) * 0.5 + LevelUpdraft.RADIUS:
				snap.updraft = vent
		if flights:
			snap.g = sim.plan.path.point(float(v.s)).y       # the road's own height here: a landing may lie lower
		if v.has("fuse_t"):
			snap.fuse_t = v.fuse_t        # a strobing fuel tanker: the plan time it blows at
		LevelDump.snapshot(v, sim.time, snap)     # a dump truck's bed: angle, tops while up, a kick
		LevelWind.snapshot(sim, v, snap)          # near a gust band: a jump from it drifts (level_wind.gd)
		if bool(v.off):
			snap.real_side = LevelFire.place(sim, v).y
		for key: String in ["parked", "queued", "shed_t", "rock", "mg", "slot"]:      # incidents (LevelIncidents), rocks (LevelRocks), merges (LevelTaper)
			if v.has(key):
				snap[key] = v[key]
		for key: String in ["mg", "slot"]:      # merges (LevelTaper)
			if v.has(key):
				snap[key] = v[key]
		if v.has("rock"):
			snap.rock = v.rock            # a wreck a boulder lies on (LevelRocks)
		if v.has("fixture"):
			snap.fixture = true
			fixed.append(snap)
		# Oncoming traffic and its crashes (LevelOncoming): `on` drives down the
		# road, `horn_until` when its warning ends, `turn` how far a slide has
		# turned it, `hit_t` when a head-on took it, `still` a wreck that was always there.
		LevelSlide.snap(v, snap)       # a slide's time and mark (behaviours/slide_wide.gd)
		LevelHold.snap(v, snap)       # a roof that is gone at a time, a leaver (behaviours/leave_after_hold.gd)
		LevelSideways.snap(sim, v, snap)       # its sideways moves' windows (behaviours/sideways.gd)
		LevelCrossing.snap(v, snap)       # cross traffic: its crossing and speed across (level_crossing.gd)
		LevelRoadHazards.snap(v, snap)       # a shove under way or coming (hazards/road_hazards.gd)
		for key: String in ["on", "horn_until", "crossed", "turn", "hit_t", "still"]:
			if v.has(key):
				snap[key] = v[key]
		list.append(snap)
		by_id[v.id] = snap
	var hz := {}
	for h: Dictionary in sim.plan.hazards:
		hz[h.id] = sim.hazard_state(h)
	var frame := {"t": sim.time, "vehicles": list, "by_id": by_id, "hazards": hz, "fixtures": fixed}
	LevelRoadHazards.frame(sim, frame)       # where the road hazards' bodies are (hazards/road_hazards.gd)
	if sim.plan.lift != null and sim.lift.has("t0"):
		# The leaf's angle (radians) and how fast it grows.
		frame.lift = sim.plan.lift.angle(sim.plan.lift.since(sim))
		frame.lift_w = sim.plan.lift.turning(sim.plan.lift.since(sim))
	# Fire (LevelFire): where each chain front's line is, and the blasts of this step.
	var fronts := {}
	for fid: String in sim.fire.fronts:
		if not bool(sim.fire.fronts[fid].out):
			fronts[fid] = float(sim.fire.fronts[fid].s)
	if not fronts.is_empty():
		frame.fronts = fronts
	if not (sim.fire.blasts as Array).is_empty():
		frame.blasts = (sim.fire.blasts as Array).duplicate(true)
	LevelRocks.grab(sim, frame)        # boulders: this step's impacts and the rolling rocks
	frames.append(frame)

func end_time() -> float:
	return t0 + dt * float(frames.size() - 1)

## Index of the frame nearest to plan time t.
func index_at(t: float) -> int:
	return clampi(roundi((t - t0) / dt), 0, frames.size() - 1)

func frame_at(t: float) -> Dictionary:
	return frames[index_at(t)]

## The vehicle nearest to distance s in a frame, optionally only in one lane
## (0 for any) and only if on the road and not wrecked. Empty when there is none within `within` metres.
## A live checkpoint arrival also needs enough headroom to stand on the roof.
func nearest_vehicle(frame: int, s: float, lane := 0, within := 40.0, require_headroom := false) -> Dictionary:
	var best := {}
	var best_d := within
	var snapshot: Dictionary = frames[frame]
	for v: Dictionary in snapshot.vehicles:
		if bool(v.wreck) or bool(v.off) or (lane > 0 and int(v.lane) != lane):
			continue
		var dist := absf(float(v.s) - s)
		if dist < best_d or (dist == best_d and not best.is_empty() and String(v.id) < String(best.id)):
			if require_headroom and LevelRoutes.under_structure(snapshot, v, LevelCatalog.VEHICLES[String(v.kind)]) != "":
				continue
			best_d = dist
			best = v
	return best
