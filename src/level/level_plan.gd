## A level definition made ready to run on one difficulty: the road, the
## three-star reference line, the flows and hazards with that difficulty's
## authored variants applied, and which sections are checkpoints.
##
## The plan is pure arithmetic on the LevelDef. It has one clock, the plan
## clock: 0 is the tick traffic and the timer start (the first movement
## input). Everything that moves by itself (traffic, hazard cycles, timed
## events) is a function of that clock, which is what makes a checkpoint
## restart possible without saved state: restarting at a section puts the
## clock back to that section's time and rebuilds the world the plan describes
## for that moment (see LevelSim.formation()).
class_name LevelPlan
extends RefCounted

## Step of the plan simulation in seconds.
const DT := 0.1
## The plan simulates this far outside the stretch from start to finish.
const BEHIND := 150.0
const AHEAD := 200.0

var def: LevelDef
var difficulty := "standard"
var rules: Dictionary = {}
var arena: ArenaPlan
var pace := 1.0
var path: RoadPath
var lanes := 3
var start_at := 0.0
var finish_at := 0.0
## The floor of the finish plane, metres above the road at the finish
## (b.finish_floor): only a finish over a gap has one. The plane has no top:
## crossing it at any height finishes (level rule 8).
var finish_low := -INF
var lo := 0.0
var hi := 0.0
var fast := 0.0
var par := 0.0
var one_star := 0.0
## How long the plan is simulated for: past the one-star reference time.
var horizon := 0.0
var sections: Array = []
## Indices into `sections` of the ones that are checkpoints on this difficulty (always includes 0).
var checkpoints: Array[int] = []
var flows: Array = []
var hazards: Array = []
var events: Array = []
## The level's lift bridge on this difficulty, or null.
var lift: LevelLift
var _section_time := {}
var _layouts := {}
var _live: LevelTrace
var _restart := {}
var _paced := {}

static func make(p_def: LevelDef, p_difficulty := "standard") -> LevelPlan:
	var p := LevelPlan.new()
	p.def = p_def
	p.difficulty = p_difficulty if LevelCatalog.DIFFICULTY.has(p_difficulty) else "standard"
	p.rules = LevelCatalog.DIFFICULTY[p.difficulty]
	p.pace = float(p.rules.get("pace", 1.0))
	var d := p_def.data
	p.path = p_def.road_path()
	p.lanes = p_def.lanes()
	p.sections = d.sections
	p.start_at = p_def.start_at()
	p.finish_at = p_def.finish_at()
	var gate: Dictionary = d.finish
	p.finish_low = float(gate.get("easy_low", gate.get("low", -INF))) if p.difficulty == "easy" else float(gate.get("low", -INF))
	p.lo = p.start_at - BEHIND
	p.hi = p.finish_at + AHEAD
	p.fast = float(d.stars.fast)
	p.par = float(d.stars.par)
	p.one_star = float(d.stars.one_star)
	p.horizon = p.one_star * 1.25
	for i in p.sections.size():
		var s: Dictionary = p.sections[i]
		p._section_time[String(s.id)] = float(s.time)
		var is_checkpoint := i == 0
		match String(p.rules.checkpoints):
			"all":
				is_checkpoint = true
			"designed":
				is_checkpoint = i == 0 or not bool(s.easy_only)
		if is_checkpoint:
			p.checkpoints.append(i)
	for f: Dictionary in d.flows:
		var flow := LevelDef.with_variant(f, p.difficulty)
		if p.pace > 1.0:
			flow = flow.duplicate(true)
			for move: Dictionary in flow.behaviours:
				if move.has("warn"):
					move.warn = maxf(float(move.warn), LevelCatalog.WARN_FORCED_MOVE * p.pace)
		p.flows.append(flow)
	var scale := float(p.rules.hazard_time_scale)
	for h: Dictionary in d.hazards:
		if h.get("extreme_only", false) and p.difficulty != LevelCatalog.EXTREME:
			continue
		var authored: bool = (h.get("variants", {}) as Dictionary).has(p.difficulty)
		var hz := LevelDef.with_variant(h, p.difficulty)
		if not authored and scale != 1.0 and float(hz.period) > 0.0:
			hz = hz.duplicate(true)
			hz.period = float(hz.period) * scale
			hz.active = float(hz.active) * scale
			hz.phase = float(hz.phase) * scale
		if not authored: hz = LevelAbove.scaled(hz, scale)       # hazards from above: Easy's longer warning too (hazards/above.gd)
		hz = LevelRoadHazards.prepare(h, hz, p.difficulty)       # road hazards: the difficulty's warning, the active time (hazards/road_hazards.gd)
		if p.pace > 1.0 and LevelCatalog.HAZARDS[hz.type].timed:
			# Starts triggered by a truck/event use warn as their fuse. Preserve
			# the authored meeting, but never shrink a real warning below its floor.
			hz = hz.duplicate(true)
			var forced: bool = LevelCatalog.HAZARDS[hz.type].needs == "forced_move"
			var floor_time := (LevelCatalog.WARN_FORCED_MOVE if forced else LevelCatalog.WARN_SIMPLE) * p.pace
			if hz.type == "laser" and hz.starts_on and not authored:
				hz.warn = floor_time
			else:
				hz.warn = maxf(float(hz.warn), floor_time)
		p.hazards.append(hz)
	p.events = d.events
	if d.has("arena"):
		p.arena = ArenaPlan.new(p)
		p.path = p.arena.path
		p.checkpoints.assign(range(p.arena.stages.size()))
	p.lift = LevelLift.make(p_def, p.difficulty)
	return p

func lane_offset(lane: float) -> float:
	return def.lane_offset(lane)

## The plan time at which its section starts (0 for the first).
func section_time(section_id: String) -> float:
	return float(_section_time.get(section_id, 0.0))

# ---- the three-star reference line ------------------------------------------------

## Where a three-star run is at plan time t: straight lines between the
## start, each section's time and the finish at the three-star time. Past the
## finish it carries on at the last pace.
func ref_s(t: float) -> float:
	var pts := _ref_points()
	for i in range(1, pts.size()):
		if t <= pts[i].x or i == pts.size() - 1:
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			return a.y + (b.y - a.y) * (t - a.x) / (b.x - a.x)
	return start_at

## When a three-star run passes distance s.
func ref_time(s: float) -> float:
	var pts := _ref_points()
	for i in range(1, pts.size()):
		if s <= pts[i].y or i == pts.size() - 1:
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			return a.x + (b.x - a.x) * (s - a.y) / (b.y - a.y)
	return 0.0

## (time, distance) corners of the reference line.
func _ref_points() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for s: Dictionary in sections:
		pts.append(Vector2(float(s.time), float(s.at)))
	pts.append(Vector2(fast, finish_at))
	return pts

# ---- traffic as declared -------------------------------------------------------------

## Kind of vehicle number k of a flow (kinds repeat down the flow).
static func kind_of(flow: Dictionary, k: int) -> String:
	var kinds: Array = flow.kinds
	return String(kinds[posmod(k, kinds.size())])

## A repeatable number from -1 to 1 for one vehicle of one flow.
func jitter(flow_id: String, k: int, salt: String) -> float:
	var h := ("%d|%s|%d|%s" % [int(def.data.seed), flow_id, k, salt]).hash()
	return float(h % 20001) / 10000.0 - 1.0

## How a flow's pattern of kinds and gaps repeats: `n` vehicles per repeat,
## `period` metres per repeat, `prefix[j]` metres from the front of vehicle 0
## to the front of vehicle j, `lengths[j]` the length of vehicle j.
func layout(flow: Dictionary) -> Dictionary:
	var id := String(flow.id)
	if _layouts.has(id):
		return _layouts[id]
	var kinds: Array = flow.kinds
	var gaps: Array = flow.gaps
	var n := kinds.size() * gaps.size() / _gcd(kinds.size(), gaps.size())
	var prefix := PackedFloat64Array([0.0])
	var lengths := PackedFloat64Array()
	for j in n:
		var length := float(LevelCatalog.VEHICLES[String(kinds[j % kinds.size()])].length)
		lengths.append(length)
		prefix.append(prefix[j] + length + float(gaps[j % gaps.size()]))
	var lay := {"n": n, "period": prefix[n], "prefix": prefix, "lengths": lengths}
	_layouts[id] = lay
	return lay

static func _gcd(a: int, b: int) -> int:
	return a if b == 0 else _gcd(b, a % b)

## Where the middle of vehicle k of a flow would be at plan time t if nothing
## ever changed its speed. `anchor` is the moment the flow is described at;
## `base` is added to its place (the runner's distance, for a flow placed
## ahead of the runner).
func nominal_s(flow: Dictionary, k: int, t: float, anchor: float, base := 0.0) -> float:
	if LevelOncoming.is_flow(flow):
		return LevelOncoming.nominal_s(self, flow, k, t, anchor, base)
	var lay := layout(flow)
	var n := int(lay.n)
	var r := posmod(k, n)
	var q := (k - r) / n
	var front := base + float(flow.front) - (float(q) * float(lay.period) + float(lay.prefix[r])) \
		+ jitter(String(flow.id), k, "s") * float(flow.jitter.gap)
	return front - float(lay.lengths[r]) * 0.5 + nominal_speed(flow, k) * (t - anchor)

## Negative for an oncoming flow (it drives down the road).
func nominal_speed(flow: Dictionary, k: int) -> float:
	var speed := float(flow.speed) + jitter(String(flow.id), k, "v") * float(flow.jitter.speed)
	return minf(speed, 0.0) if float(flow.speed) < 0.0 else maxf(speed, 0.0)

# ---- hazards on the clock ------------------------------------------------------------

## What a hazard is doing at plan time t when it is switched on and runs on
## its cycle: "off", "warn" (the warning before an active time) or "active".
## A hazard without a cycle is always "active".
static func cycle_state(h: Dictionary, t: float) -> String:
	var period := float(h.period)
	if period <= 0.0:
		return "active"
	var u := t - float(h.phase)
	if u >= 0.0 and fposmod(u, period) < float(h.active):
		return "active"
	var to_next := -u if u < 0.0 else period - fposmod(u, period)
	return "warn" if to_next <= float(h.warn) else "off"

## Seconds a cycling hazard stays passable between two active times.
static func open_window(h: Dictionary) -> float:
	return float(h.period) - float(h.active) if float(h.period) > 0.0 else 0.0

# ---- traces --------------------------------------------------------------------------

## The level played by the plan alone from the start, sampled every DT: the
## traffic a runner on the reference line meets, with nothing disturbed.
func live_trace() -> LevelTrace:
	if _live == null:
		var sim := LevelSim.new(self)
		sim.reset()
		_live = LevelTrace.record(sim, horizon)
	return _live

## The same for a runner `pace` times slower than the three-star reference
## line (below 1: faster): the events that runner triggers fire when they pass
## them. A threat that starts where the runner is (a chain front) is only
## where it would be for a runner of that pace.
func paced_trace(pace: float) -> LevelTrace:
	var key := snappedf(pace, 0.001)
	if is_equal_approx(key, 1.0):
		return live_trace()
	if not _paced.has(key):
		var sim := LevelSim.new(self)
		sim.pace = key
		sim.reset()
		_paced[key] = LevelTrace.record(sim, horizon)
	return _paced[key]

## The level from a restart at section i: its restart formation, then the plan.
func restart_trace(section: int) -> LevelTrace:
	if not _restart.has(section):
		var sim := LevelSim.new(self)
		sim.formation(section)
		_restart[section] = LevelTrace.record(sim, horizon)
	return _restart[section]
