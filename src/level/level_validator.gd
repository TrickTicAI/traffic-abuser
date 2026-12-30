## The level validator: is a LevelDef a sound level, on every difficulty?
##
## It checks the design's hard rules (the design notes, "Rules for
## a good level"): a level that breaks one fails. It also works out the
## review prompts, which are notes for a person and never a failure.
##
## Every finding says what is wrong, where (ids, distances, times) and what
## would fix it, in words a level designer can act on. Reach comes only from
## LevelReach and LevelRoutes (moving roofs, heights and both speeds): nothing
## here reasons about gap distances. Like the route search, the validator
## proves what the plan allows, not a physical run; that is the bot's job.
##
## validate(def) gives the report as a dictionary (the JSON form); text(report)
## prints it. tools/level/validate.gd is the command.
class_name LevelValidator
extends RefCounted

const DIFFICULTIES := LevelCatalog.DIFFICULTIES

## The hard rules, in report order. `number` is the design's rule number.
const RULES := [
	{"id": "sound_data", "number": "0", "title": "Sound data"},
	{"id": "no_passive_win", "number": "1", "title": "No passive win"},
	{"id": "reachable", "number": "2", "title": "Reachable"},
	{"id": "actionable_warning", "number": "3", "title": "Actionable warning"},
	{"id": "fair_restart", "number": "4", "title": "Fair restart"},
	{"id": "traffic", "number": "T", "title": "Traffic never runs into itself"},
	{"id": "flights", "number": "F", "title": "Flights make it or miss clearly"},
	{"id": LevelRules.ID, "number": LevelRules.NUMBER, "title": LevelRules.TITLE},       # the maintainer's rules after build 2 (level_rules.gd)
]

## Seconds the game shows before a wreck a level causes on purpose.
const SCRIPTED_WRECK_WARN := 1.2
## A timed hazard that kills must stay open at least this long between active times.
const OPEN_WINDOW_MIN := 0.6
## Traffic this far before an always-there hazard sets how fast a runner can come at it.
const APPROACH_RANGE := 150.0
## A restart's start vehicle must stand this close to the checkpoint line...
const RESTART_LINE := 3.0
## ...and survive this long without input.
const RESTART_SAFE_TIME := 3.0
## A restart may beat a live arrival by at most this much.
const RESTART_ADVANTAGE := 0.5
## How far from the line a live arrival may be standing.
const ARRIVAL_RANGE := 40.0
## Early arrivals come at this share of the section time.
const EARLY_SHARE := 0.85
## A line's step is looked for this far either side of its distance.
const LINE_NEAR := 30.0
## Seconds of slack either side of the time window a line's step is looked for in.
const LINE_TIME_SLACK := 3.0
## A reference runner with no vehicle this close is stranded.
const STRANDED_RANGE := 15.0

const ASSUMPTIONS := [
	"A vehicle a level wrecks shows hazard lights first: an event's wreck for its warn seconds (1.2 s unless the level says otherwise), wreck_at for its own warn seconds; an exit warns by its indicator distance at the vehicle's speed.",
	"Warnings that arrive while the runner is already in the air are not modelled: a warning counts from when it starts.",
	"Everything is checked on the plan (vehicles on rails, the moving-roof reach model), not on the physical game; a bot run proves a physical finish.",
	"Always-there hazards are approached at the fastest traffic speed in their lanes within 150 m before them plus the runner's Flow 4 top speed (13 m/s).",
	"A fuel tanker's blast and a chain front are plan arithmetic (LevelFire): a blast kills a runner within 5 m, ends the safe line's ride within 15 m (a throw) and wrecks vehicles within 8 m; a front ends a ride when its line reaches the vehicle. A fast line is checked with the front where the three-star line's runner has it.",
]

## One difficulty's plan, with every route search made on it kept, so the
## rules that ask the same question share the answer.
class Run extends RefCounted:
	var plan: LevelPlan
	## Where the runner is when a chain front starts behind them (INF: the level has none).
	var chase_at := INF
	var _cache := {}

	func _init(p_plan: LevelPlan) -> void:
		plan = p_plan
		chase_at = minf(LevelFire.chase_trigger(plan), LevelCollapse.chase_trigger(plan))      # (a collapse wave too)

	## A threat that starts where the runner is starts later for a slower
	## runner. The slowest runner there is: a rider of the slowest lane (and
	## never faster than the two-star pace).
	func slow_pace() -> float:
		if chase_at == INF:
			return 1.0
		var slowest := INF
		for f: Dictionary in plan.flows:
			if not bool(f.restart_only) and float(f.speed) > 0.0:
				slowest = minf(slowest, float(f.speed))
		var ref_speed := (chase_at - plan.start_at) / maxf(plan.ref_time(chase_at), 0.1)
		return maxf(ref_speed / maxf(slowest, 1.0), plan.par / plan.fast)

	## The plan as that slowest runner meets it: the latest the threat can
	## start, so the kindest plan to a runner who does nothing.
	func slow_trace() -> LevelTrace:
		return plan.paced_trace(slow_pace())

	## A search from the level start on the plan as this runner meets it. On a
	## level with a chain front it is made twice: on the slowest runner's plan
	## to see when this runner passes the place the front starts at, then on a
	## plan paced so the front starts at exactly that moment.
	func start_search(start_id: String, runner: Dictionary) -> Dictionary:
		if chase_at == INF:
			return search(plan.live_trace(), start_id, 0.0, runner)
		var first := search(slow_trace(), start_id, 0.0, runner)
		if not bool(first.finished):
			return first
		var t := LevelRoutes.pass_time(slow_trace(), start_id, first.transfers, chase_at)
		var k := t / maxf(plan.ref_time(chase_at), 0.1)
		if k >= slow_pace():
			return first
		return search(plan.paced_trace(k), start_id, 0.0, runner)

	func search(trace: LevelTrace, start_id: String, start_t: float, runner: Dictionary) -> Dictionary:
		var key := "%d|%s|%.2f|%s" % [trace.get_instance_id(), start_id, start_t, runner.name]
		if not _cache.has(key):
			_cache[key] = LevelRoutes.search(trace, start_id, start_t, runner)
		return _cache[key]

# ---- the report ---------------------------------------------------------------

## The full report: {level, name, ok, difficulties: {difficulty: {ok, rules}},
## review, assumptions}. Each rule is {id, number, title, hard, ok, skipped,
## findings: [{ok, text, at, t, ids}]}; `ok` on the report is true only when
## no hard rule fails on any difficulty checked.
static func validate(def: LevelDef, difficulties: Array = DIFFICULTIES) -> Dictionary:
	var report := {"level": def.id(), "name": String(def.data.get("name", "")), "ok": true,
		"checked": difficulties.duplicate(), "difficulties": {}, "review": [], "assumptions": ASSUMPTIONS.duplicate(),
		"tuning": LevelTuning.now().duplicate(), "tuning_text": LevelTuning.describe()}
	var problems := LevelBuilder.problems(def)
	if def.data.has("arena") and problems.is_empty():
		# This route closes on itself. Its finish is damage, not a road plane.
		# Use the cyclic transfers (including the seam) instead of a finite trace.
		report.assumptions = ["Reach uses the moving roof hulls in road coordinates at Flow 0. Confirm steering and attack timing with the physical bot."]
		for diff: String in difficulties:
			var plan := LevelPlan.make(def, diff)
			var rules := [_sound_data(def, problems)]
			var groups := plan.arena.findings(plan)
			var ok := true
			for i in groups.size():
				var row := _rule(i + 1, groups[i])
				rules.append(row)
				ok = ok and bool(row.ok)
			report.difficulties[diff] = {"ok": ok, "rules": rules}
			report.ok = bool(report.ok) and ok
		return report
	var standard: Run = null
	for diff: String in difficulties:
		var rules: Array = []
		if not problems.is_empty():
			rules.append(_sound_data(def, problems))
			for i in range(1, RULES.size()):
				rules.append(_rule(i, [_f(false, "Not checked: fix the data problems under rule 0 first.")], true))
		else:
			var run := Run.new(LevelPlan.make(def, diff))
			if diff == "standard":
				standard = run
			rules.append(_sound_data(def, problems))
			rules.append(_no_passive_win(run))
			rules.append(_reachable(run))
			rules.append(_actionable_warning(run))
			rules.append(_fair_restart(run))
			rules.append(_traffic(run))
			rules.append(_flights(run))
			rules.append(LevelRules.rule(run, rules))       # the maintainer's rules after build 2; for build3 R2 replaces rule 1 (level_rules.gd)
		var ok := true
		for r: Dictionary in rules:
			ok = ok and bool(r.ok)
		report.difficulties[diff] = {"ok": ok, "rules": rules}
		report.ok = bool(report.ok) and ok
	if problems.is_empty():
		report.review = _review(standard if standard != null else Run.new(LevelPlan.make(def, "standard")))
	return report

## One finding. `at` is a distance along the road and `t` a plan time, or null.
static func _f(ok: bool, text: String, at: Variant = null, t: Variant = null, ids: Array = []) -> Dictionary:
	return {"ok": ok, "text": text, "at": null if at == null else snappedf(float(at), 0.1),
		"t": null if t == null else snappedf(float(t), 0.1), "ids": ids}

static func _rule(index: int, findings: Array, skipped := false) -> Dictionary:
	var ok := not skipped
	for f: Dictionary in findings:
		ok = ok and bool(f.ok)
	var r: Dictionary = RULES[index]
	return {"id": r.id, "number": r.number, "title": r.title, "hard": true, "ok": ok, "skipped": skipped, "findings": findings}

# ---- rule 0: sound data ---------------------------------------------------------

static func _sound_data(def: LevelDef, problems: Array[String]) -> Dictionary:
	var out: Array = []
	for m in problems:
		out.append(_f(false, m))
	if problems.is_empty():
		var st: Dictionary = def.data.stars
		out.append(_f(true, "The data is sound: %s, %s, %s; star times %s < %s < %s s." % [
			_count(def.data.sections.size(), "section"), _count(def.data.flows.size(), "flow"), _count(def.data.hazards.size(), "hazard"), _n(st.fast), _n(st.par), _n(st.one_star)]))
	var unbuilt := _unbuilt(def)
	if not unbuilt.is_empty():
		out.append(_f(true, "Note, not a failure: not built in the game yet: %s." % unbuilt))
	return _rule(0, out)

## Vehicle kinds and hazard types the level uses that the game does not have yet.
static func _unbuilt(def: LevelDef) -> String:
	var kinds: Array[String] = []
	for f: Dictionary in def.data.get("flows", []):
		for k: Variant in f.get("kinds", []):
			var spec: Dictionary = LevelCatalog.VEHICLES.get(String(k), {})
			if not spec.is_empty() and not bool(spec.built) and not kinds.has(String(k)):
				kinds.append(String(k))
	var types: Array[String] = []
	for h: Dictionary in def.data.get("hazards", []):
		var spec: Dictionary = LevelCatalog.HAZARDS.get(String(h.get("type", "")), {})
		if not spec.is_empty() and not bool(spec.built) and not types.has(String(h.type)):
			types.append(String(h.type))
	var parts: Array[String] = []
	if not kinds.is_empty():
		parts.append("vehicle kinds " + ", ".join(kinds))
	if not types.is_empty():
		parts.append("hazard types " + ", ".join(types))
	return "; ".join(parts)

# ---- rule 1: no passive win -------------------------------------------------------

static func _no_passive_win(run: Run) -> Dictionary:
	var plan := run.plan
	var out: Array = []
	# With a chain front in the level: on the plan as the slowest runner meets it.
	var live := run.slow_trace()
	_passive_from(run, live, LevelRoutes.start_vehicle(plan, 0), 0.0, plan.start_at, "the level start", out)
	_one_transfer_breakdown(run, live, LevelRoutes.start_vehicle(plan, 0), out)
	for i in plan.checkpoints:
		if i == 0:
			continue
		var tr := plan.restart_trace(i)
		var sec: Dictionary = plan.sections[i]
		# The attempt timer runs on through a restart, so what a restart's ride
		# earns depends on when the runner got there. The rule is judged for
		# the slowest runner who could still earn two stars: one who reached
		# the checkpoint at the two-star pace. A faster runner has earned the
		# difference by playing; that is not a passive win.
		var late := float(sec.time) * (plan.par / plan.fast - 1.0)
		_passive_from(run, tr, LevelRoutes.start_vehicle(plan, i), tr.t0, float(sec.at),
			"a restart at checkpoint '%s' reached at the two-star pace (%s s)" % [sec.id, _n(float(sec.time) + late)], out, late)
	return _rule(1, out)

static func _passive_from(run: Run, trace: LevelTrace, start_id: String, start_t: float, from_s: float, where: String, out: Array, late := 0.0) -> void:
	var plan := run.plan
	for n in [0, 1]:
		var res := run.search(trace, start_id, start_t, LevelRoutes.idle(n))
		var who := "riding %s from %s with no input" % [start_id, where] if n == 0 \
			else "one best transfer from %s at %s, then no input," % [start_id, where]
		if not bool(res.finished):
			out.append(_f(true, "%s never finishes: %s." % [_cap(who), res.end], null, null, [start_id]))
			continue
		var t := float(res.finish_t) + late
		var route := _route(res.transfers)
		var ridden := start_id if (res.transfers as Array).is_empty() else String(res.transfers[-1].to)
		var stars := mini(3 if t <= plan.fast else (2 if t <= plan.par else 1), int(plan.rules.star_cap))
		if t > plan.par + 0.001:
			out.append(_f(true, "%s finishes at %s s%s: 1 star (par %s s)." % [_cap(who), _n(t), route, _n(plan.par)], null, t, [start_id, ridden]))
			continue
		var pace := (plan.finish_at - from_s) / maxf(plan.par - start_t - late, 0.1)
		var ride_t := start_t if (res.transfers as Array).is_empty() else float(res.transfers[-1].t)
		var v: Dictionary = trace.frame_at(ride_t).by_id.get(ridden, {})
		out.append(_f(false, "Passive win: %s finishes at %s s%s, %d stars (par %s s). %s drives at %s m/s; the par pace from here is %s m/s. Fix: make %s slower, send it off the road before the finish (take_exit, wreck_at) or end its ride with a hazard in its lane." % [
			who, _n(t), route, stars, _n(plan.par), ridden, _n(v.get("v", 0.0)), _n(pace), ridden], null, t, [start_id, ridden]))

## Where "one transfer, then no input" ends, by where the runner lands (lane
## and vehicle kind): every vehicle the start vehicle's rider can reach while
## riding it, each ridden from its landing with no further input. This is the
## form of a designer's "why riding fails" claim ("onto an L3 flatbed you
## finish at 60 s, one star; on an L1 carrier the gantry kills you").
static func _one_transfer_breakdown(run: Run, trace: LevelTrace, start_id: String, out: Array) -> void:
	var plan := run.plan
	var runner := LevelRoutes.idle(1)
	var landed := {}
	var order: Array[String] = []
	for i in range(trace.index_at(trace.t0), trace.frames.size()):
		var frame: Dictionary = trace.frames[i]
		var v: Dictionary = frame.by_id.get(start_id, {})
		if v.is_empty():
			break
		var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
		if LevelRoutes.killed_by(plan, frame, v, spec, runner) != "" or float(v.s) + _front(spec) >= plan.finish_at:
			break
		for b: Dictionary in frame.vehicles:
			if String(b.id) == start_id or bool(b.off) or landed.has(b.id) or absf(float(b.s) - float(v.s)) > LevelRoutes.SEARCH_RANGE:
				continue
			var w := LevelReach.transfer(v, b, float(runner.speed), bool(runner.double), float(runner.margin), float(runner.edge), LevelReach.main_top(String(v.kind)))
			if not bool(w.ok):
				continue
			var land := mini(i + maxi(ceili(float(w.air) / trace.dt), 1), trace.frames.size() - 1)
			landed[b.id] = {"t": float(trace.frames[land].t), "group": "%s %s" % [plan.def.lane_name(_lane_of(plan, b)), b.kind]}
			order.append(String(b.id))
	if order.is_empty():
		out.append(_f(true, "One transfer from %s, by where you land: no other vehicle is ever in reach of its rider." % start_id, null, null, [start_id]))
		return
	var groups := {}
	for id in order:
		var g: String = landed[id].group
		if not groups.has(g):
			groups[g] = {"n": 0, "best": {}, "fail": {}}
		var gr: Dictionary = groups[g]
		gr.n = int(gr.n) + 1
		var res := run.search(trace, id, float(landed[id].t), LevelRoutes.idle(0))
		if bool(res.finished):
			if gr.best.is_empty() or float(res.finish_t) < float(gr.best.t):
				gr.best = {"id": id, "t": float(res.finish_t)}
		elif gr.fail.is_empty():
			gr.fail = {"id": id, "t": float(landed[id].t), "end": String(res.end)}
	var keys: Array = groups.keys()
	keys.sort()       # keys are unique, so the order is fixed
	for g: String in keys:
		var gr: Dictionary = groups[g]
		var head := "One transfer from %s then no input, landing on an %s (%d in reach):" % [start_id, g, gr.n]
		if gr.best.is_empty():
			out.append(_f(true, "%s none finish; e.g. %s (landing at %s s)." % [head, _end_text(String(gr.fail.id), String(gr.fail.end)), _n(gr.fail.t)], null, gr.fail.t, [String(gr.fail.id)]))
			continue
		var t := float(gr.best.t)
		var stars := mini(3 if t <= plan.fast else (2 if t <= plan.par else 1), int(plan.rules.star_cap))
		var rest := "" if gr.fail.is_empty() else "; others end, e.g. %s" % _end_text(String(gr.fail.id), String(gr.fail.end))
		var fix := "" if t > plan.par + 0.001 else " Fix: %s carries an idle rider to the finish under par; send it off the road (take_exit, wreck_at), slow it, or end the ride with a hazard in its lane." % gr.best.id
		out.append(_f(t > plan.par + 0.001, "%s best finishes at %s s on %s, %d star%s (par %s s)%s.%s" % [
			head, _n(t), gr.best.id, stars, "" if stars == 1 else "s", _n(plan.par), rest, fix], null, t, [String(gr.best.id)]))

## "id: how the ride ended", without saying the id twice.
static func _end_text(id: String, end: String) -> String:
	return end if end.begins_with(id) or end.begins_with("on " + id) else "%s: %s" % [id, end]

static func _front(spec: Dictionary) -> float:
	var front := -INF
	for top: Array in spec.tops:
		front = maxf(front, float(top[1]))
	return front

## " (a → b at 3.1 s, 120 m; ...)" for a route's transfers.
static func _route(transfers: Array) -> String:
	if transfers.is_empty():
		return ""
	var parts: Array[String] = []
	for tr: Dictionary in transfers:
		parts.append("%s → %s at %s s near %s m%s" % [tr.from, tr.to, _n(tr.t), _n0(tr.s), " (double jump)" if tr.needs == "double jump" else ""])
	return " (" + "; ".join(parts) + ")"

# ---- rule 2: reachable ------------------------------------------------------------

static func _reachable(run: Run) -> Dictionary:
	var plan := run.plan
	var out: Array = []
	var live := plan.live_trace()
	var start := LevelRoutes.start_vehicle(plan, 0)
	var safe := run.start_search(start, LevelRoutes.safe())
	if run.chase_at < INF:
		out.append(_f(true, "A chain front starts behind the runner at %s m: each runner from the start is checked on a plan in which it starts as that runner passes there, an idle rider on the plan of the slowest lane's rider (%s x the three-star line's time)." % [
			_n0(run.chase_at), _n(run.slow_pace())], run.chase_at, null, []))
	if bool(safe.finished):
		out.append(_f(true, "Safe line (Flow 0) from %s finishes at %s s (%s) with %d transfer%s, %s.%s" % [
			start, _n(safe.finish_t), _stars_text(plan, safe), safe.transfers.size(), "" if safe.transfers.size() == 1 else "s",
			"needs the double jump" if bool(safe.needs_double) else "single jumps only", _tightest(safe.transfers)],
			null, safe.finish_t, [start]))
	else:
		var far := maxf(float(safe.reached_s), plan.start_at)
		if String(safe.end).begins_with("still on the road"):
			out.append(_f(false, "No safe line in time: a Flow 0 runner starting on %s is still riding at %s m when the plan ends at %s s (1.25 x the one-star time). Fix: the traffic is too slow for the star times; give the safe line faster roofs to run on, or raise the star times." % [
				start, _n0(far), _n(live.end_time())], far, live.end_time(), [start]))
		else:
			out.append(_f(false, "No safe line: a Flow 0 runner starting on %s gets no further than %s m of the %s m finish (%s). Fix: put a vehicle in reach of that runner near %s m around %s s (when the three-star line passes), or line up the roofs there with closer spacing or matched speeds." % [
				start, _n0(far), _n0(plan.finish_at), safe.end, _n0(far), _n(plan.ref_time(far))], far, plan.ref_time(far), [start]))
	var fast4 := run.search(live, start, 0.0, LevelRoutes.fast(4))
	out.append(_f(true, "Best time on the plan at Flow 4: %s; three-star time %s s%s." % [
		_time_text(fast4), _n(plan.fast), "" if bool(fast4.finished) and float(fast4.finish_t) <= plan.fast + 0.001 else ": out of reach on the plan"],
		null, fast4.get("finish_t", null), [start]))
	for f: Dictionary in LevelPickups.findings(plan, safe, fast4):       # each pickup in reach, none needed (level_pickups.gd)
		out.append(_f(bool(f.ok), String(f.text), f.at, f.t, f.ids))
	if plan.lift != null:
		# A lift bridge: the last jump's window against the lamps' deadline, from the vehicle the plan parks at the top.
		var lead := ""
		var lead_s := -INF
		if live.endgame != null:
			for v: Dictionary in live.endgame.frames[-1].vehicles:
				if float(v.s) > plan.lift.pivot and float(v.s) < plan.lift.tip() and float(v.v) <= 0.01 and float(v.s) > lead_s:
					lead_s = float(v.s)
					lead = String(v.kind)
		# An empty leaf at the end is a finale only for a lift whose last truck hands the runner to a receiver (level_lift.gd).
		var finale := {} if lead != "" else plan.lift.empty_leaf(live.endgame, [safe, fast4, run.search(live, start, 0.0, LevelRoutes.fast(0))])
		if not finale.is_empty():
			out.append(_f(bool(finale.ok), String(finale.text), plan.lift.tip()))
		elif lead == "":
			out.append(_f(false, "Lift '%s': the plan parks no vehicle on the leaf, so there is nothing to jump from. Fix: the reroute's lanes need traffic %s to %s m ahead of the runner at the trigger (%s m)." % [
				plan.lift.id, _n0(plan.lift.ahead_from), _n0(plan.lift.ahead_to), _n0(plan.lift.trigger_at)], plan.lift.pivot))
		else:
			for f: Dictionary in plan.lift.findings(lead):
				out.append(_f(bool(f.ok), String(f.text), plan.lift.pivot))
		for f: Dictionary in plan.lift.last_findings(live.endgame):       # the last truck and the far-bank receivers (level_lift.gd)
			out.append(_f(bool(f.ok), String(f.text), f.at, f.t))
	var lines: Array = plan.def.data.lines
	for l: Dictionary in lines:
		_check_line(run, l, start, out)
	# A line declared for a beginner is played as one: single jumps, no slide, its own lanes.
	for l: Dictionary in lines:
		if not bool(l.get("single", false)):
			continue
		var lanes: Array = []
		for st: Dictionary in l.steps:
			if not lanes.has(int(st.lane)):
				lanes.append(int(st.lane))
		lanes.sort()
		var res := run.start_search(start, LevelRoutes.beginner(lanes))
		var who := "Line '%s' as a beginner plays it (Flow 0, single jumps, no slide, lanes %s)" % [l.id, " and ".join(lanes.map(func(x: int) -> String: return _ln(plan, x)))]
		var must: bool = plan.rules.checkpoints != "none"
		if bool(res.finished) and float(res.finish_t) <= plan.par + 0.001:
			out.append(_f(true, "%s finishes at %s s with %d transfers: two stars (two-star time %s s)." % [who, _n(res.finish_t), res.transfers.size(), _n(plan.par)], null, res.finish_t, [String(l.id)]))
		elif bool(res.finished):
			out.append(_f(not must, "%s finishes at %s s with %d transfer%s: one star (two-star time %s s)%s. Fix: a chain of single jumps must lead forward in those lanes. A hop is checked against the hulls: a flatbed's own cab and headboard stand between its deck and the vehicle ahead, so deck to deck along one lane is not a single jump; offer a deck in the next lane, or vehicles with no wall at the front (vans)." % [
				who, _n(res.finish_t), res.transfers.size(), "" if res.transfers.size() == 1 else "s", _n(plan.par), "" if must else " (Brutal: reported, not required)"], null, res.finish_t, [String(l.id)]))
		else:
			out.append(_f(not must, "%s does not finish: %s (reached %s m)%s." % [who, res.end, _n0(maxf(float(res.reached_s), plan.start_at)), "" if must else " (Brutal: reported, not required)"], res.reached_s, null, [String(l.id)]))
	for l: Dictionary in lines:
		if String(l.kind) != "fast" or String(l.needs) != "":
			continue
		var fast0 := run.search(live, start, 0.0, LevelRoutes.fast(0))
		if bool(fast0.finished) and float(fast0.finish_t) <= plan.fast + 0.001:
			continue
		var level_needed := -1
		var needed_t := 0.0
		for n in range(1, 5):
			var r := run.search(live, start, 0.0, LevelRoutes.fast(n))
			if bool(r.finished) and float(r.finish_t) <= plan.fast + 0.001:
				level_needed = n
				needed_t = float(r.finish_t)
				break
		var hint := "Flow %d reaches %s s" % [level_needed, _n(needed_t)] if level_needed > 0 \
			else "not even Flow 4 reaches it on the plan, so name the ability the line needs or raise the three-star time"
		out.append(_f(false, "Line '%s' states no needs, but at Flow 0 the best time is %s, over the three-star %s s. Fix: add .needs(\"...\") naming the Flow level or ability it needs (%s)." % [
			l.id, _time_text(fast0), _n(plan.fast), hint], null, null, [String(l.id)]))
	return _rule(2, out)

static func _tightest(transfers: Array) -> String:
	if transfers.is_empty():
		return ""
	var best: Dictionary = transfers[0]
	for tr: Dictionary in transfers:
		if float(tr.slack) < float(best.slack):
			best = tr
	return " Tightest transfer: %s → %s at %s s near %s m, %.2f m of reach to spare." % [best.from, best.to, _n(best.t), _n0(best.s), float(best.slack)]

static func _stars_text(plan: LevelPlan, res: Dictionary) -> String:
	var n := LevelRoutes.stars(plan, res)
	return "%d star%s" % [n, "" if n == 1 else "s"]

static func _time_text(res: Dictionary) -> String:
	return "%s s" % _n(res.finish_t) if bool(res.finished) else "no finish"

## Each step of a declared line: is a transfer into its lane in reach near its
## distance, at a time a runner on that line could be there?
static func _check_line(run: Run, l: Dictionary, start: String, out: Array) -> void:
	var plan := run.plan
	var live := plan.live_trace()
	var is_safe := String(l.kind) == "safe"
	var runner := LevelRoutes.safe() if is_safe else LevelRoutes.fast(4)
	if bool(l.get("single", false)):
		runner.double = false
		runner.name += ", single jumps"
	# The latest a runner on this line is expected near a distance: the one-star pace for the safe line, par for the fast one.
	var late_scale := (plan.one_star if is_safe else plan.par) / plan.fast
	var start_v: Dictionary = live.frames[0].by_id.get(start, {})
	var prev_lane := _lane_of(plan, start_v) if not start_v.is_empty() else -1
	var steps: Array = l.steps
	for j in steps.size():
		var st: Dictionary = steps[j]
		var at := float(st.at)
		var lane := int(st.lane)
		var name := "Line '%s' step %d (%s m, lane %s%s)" % [l.id, j + 1, _n0(at), _ln(plan, lane), ", " + String(st.note) if String(st.note) != "" else ""]
		if j == 0 and lane == prev_lane and at <= plan.start_at + LINE_NEAR:
			out.append(_f(true, "%s: starts on the start vehicle %s." % [name, start], at, 0.0, [String(l.id), start]))
			prev_lane = lane
			continue
		var t_ref := plan.ref_time(at)
		var t_lo := maxf(t_ref - LINE_TIME_SLACK, 0.0)
		var t_hi := t_ref * late_scale + LINE_TIME_SLACK
		var who := "a Flow 0 runner (safe line)" if is_safe else "a Flow 4 runner (fast line)"
		var ride := LevelTaper.carried(live, plan, prev_lane, lane, at, LINE_NEAR, t_lo, t_hi)       # a merging truck carries its rider over
		if not ride.is_empty():
			out.append(_f(true, "%s: %s merges from lane %s into lane %s at %s s near %s m and carries its rider over." % [
				name, ride.id, _ln(plan, prev_lane), _ln(plan, lane), _n(ride.t), _n0(ride.s)], ride.s, ride.t, [String(l.id), String(ride.id)]))
			prev_lane = lane
			continue
		var found := _find_transfer(live, plan, prev_lane, lane, at, t_lo, t_hi, runner)
		if not found.is_empty() and bool(found.ok):
			out.append(_f(true, "%s: %s → %s in reach for %s at %s s near %s m, %.2f m to spare%s." % [
				name, found.from, found.to, who, _n(found.t), _n0(found.s), float(found.slack), " (double jump)" if found.needs == "double jump" else ""],
				found.s, found.t, [String(l.id), found.from, found.to]))
		else:
			var what := "no vehicle in lane %s near there to jump to" % _ln(plan, lane) if found.is_empty() or not found.has("from") \
				else "the closest was %s → %s at %s s near %s m, short by %s m" % [found.from, found.to, _n(found.t), _n0(found.s), _n(-float(found.slack))]
			var text := "%s: no transfer from lane %s into lane %s within %s m of %s m between %s and %s s for %s; %s." % [
				name, _ln(plan, prev_lane), _ln(plan, lane), _n0(LINE_NEAR), _n0(at), _n(t_lo), _n(t_hi), who, what]
			if is_safe:
				out.append(_f(false, text + " Fix: move the step to where the lanes' roofs line up, or change the traffic there (spacing, speed, head) so a roof in lane %s comes within reach." % _ln(plan, lane),
					at, t_ref, [String(l.id)]))
			else:
				out.append(_f(true, "Note, not a failure (fast line): " + text, at, t_ref, [String(l.id)]))
		prev_lane = lane

## The earliest transfer from a vehicle in lane `from_lane` near `at` onto one
## in `to_lane`, between two plan times. When none works: the closest miss
## (ok false), or {} when there was nothing to try.
static func _find_transfer(trace: LevelTrace, plan: LevelPlan, from_lane: int, to_lane: int, at: float, t_lo: float, t_hi: float, runner: Dictionary) -> Dictionary:
	var best := {}
	for i in range(trace.index_at(t_lo), trace.index_at(t_hi) + 1):
		var frame: Dictionary = trace.frames[i]
		for a: Dictionary in frame.vehicles:
			if _lane_of(plan, a) != from_lane or absf(float(a.s) - at) > LINE_NEAR:
				continue
			if bool(a.wreck) and not bool(runner.wrecks):
				continue
			for b: Dictionary in frame.vehicles:
				if b.id == a.id or bool(b.off) or _lane_of(plan, b) != to_lane or absf(float(b.s) - float(a.s)) > LevelRoutes.SEARCH_RANGE:
					continue
				if bool(b.wreck) and not bool(runner.wrecks):
					continue
				var w := LevelReach.transfer(a, b, float(runner.speed), bool(runner.double), float(runner.margin), float(runner.edge), LevelReach.main_top(String(a.kind)))
				if not bool(w.ok) and a.has("kick"):
					w = LevelClimb.better(w, LevelClimb.kick(plan, float(frame.t), a, b, float(runner.speed), float(runner.margin), float(runner.edge)))    # a dump's kick up a terrace (level_climb.gd)
				var here := {"ok": bool(w.ok), "from": String(a.id), "to": String(b.id), "t": float(frame.t), "s": float(a.s),
					"slack": float(w.slack), "needs": String(w.needs)}
				if bool(w.ok):
					return here
				if best.is_empty() or float(w.slack) > float(best.slack):
					best = here
	return best

## A trace vehicle's lane, from 1 on the left, from where it is now.
static func _lane_of(plan: LevelPlan, v: Dictionary) -> int:
	return plan.def.lane_at(float(v.side))

# ---- rule 3: actionable warning ---------------------------------------------------

static func _actionable_warning(run: Run) -> Dictionary:
	var plan := run.plan
	var out: Array = []
	var live := plan.live_trace()
	for h: Dictionary in plan.hazards:
		var kit: Dictionary = LevelCatalog.HAZARDS[String(h.type)]
		var forced := String(kit.needs) == "forced_move"
		var need := LevelCatalog.WARN_FORCED_MOVE if forced else LevelCatalog.WARN_SIMPLE
		var answer := "a forced move" if forced else "a " + String(kit.needs).replace("_", " ")
		var name := "Hazard '%s' (%s, %s m, lanes %s)" % [h.id, h.type, _n0(h.at), _lanes(h.lanes, plan)]
		var ids := [String(h.id)]
		if String(kit.effect) == "front":
			out.append(_front_warning(plan, h, name, need))
			continue
		if bool(kit.timed):
			var warn := float(h.warn) / plan.pace
			if warn + 0.001 >= need:
				out.append(_f(true, "%s: %s s of warning; the answer is %s, which needs %s s." % [name, _n(warn), answer, _n(need)], h.at, null, ids))
			else:
				out.append(_f(false, "%s: only %s s of warning, but the answer is %s, which needs %s s. Fix: .warn(%s) or more%s." % [
					name, _n(warn), answer, _n(need), _n(need), " (also in its %s variant)" % plan.difficulty if plan.difficulty != "standard" else ""], h.at, null, ids))
			var effect := String(kit.effect)
			if float(h.period) > 0.0 and (effect == "lane_kill" or effect == "roof_sweep"):
				var open := LevelPlan.open_window(h) / plan.pace
				if open + 0.001 >= OPEN_WINDOW_MIN:
					out.append(_f(true, "%s: open for %s s between active times (period %s s, active %s s)." % [name, _n(open), _n(h.period), _n(h.active)], h.at, null, ids))
				else:
					out.append(_f(false, "%s: open for only %s s between active times (period %s s, active %s s); a runner needs %s s to pass. Fix: a longer period or a shorter active time%s." % [
						name, _n(open), _n(h.period), _n(h.active), _n(OPEN_WINDOW_MIN), " in its %s variant" % plan.difficulty if plan.difficulty != "standard" else ""], h.at, null, ids))
			continue
		var sight := float(h.params.get("sight", kit.params.get("sight", -1.0)))
		if sight <= 0.0:
			out.append(_f(true, "%s: nothing to warn of (no sight distance; it is footing, not a threat)." % name, h.at, null, ids))
			continue
		var approach := _fastest_approach(plan, live, h)
		var closing := float(approach.v) + LevelReach.run_speed(4)
		var warning := sight / closing / plan.pace
		var how := "fastest approach %s m/s (%s) + %s m/s runner = %s m/s" % [_n(approach.v), approach.what, _n(LevelReach.run_speed(4)), _n(closing)]
		if warning + 0.001 >= need:
			out.append(_f(true, "%s: seen from %s m; %s gives %s s of warning; the answer is %s, which needs %s s." % [
				name, _n0(sight), how, _n(warning), answer, _n(need)], h.at, null, ids))
		else:
			var slower := sight / need - LevelReach.run_speed(4)
			out.append(_f(false, "%s: seen from %s m; %s gives only %s s of warning, but the answer is %s, which needs %s s. Fix: .param(\"sight\", %s) or more%s." % [
				name, _n0(sight), how, _n(warning), answer, _n(need), _n0(ceilf(need * closing)),
				", or slow the traffic coming at it to %s m/s" % _n(slower) if slower > 0.0 else ""], h.at, null, ids))
	out.append_array(LevelAbove.warnings(plan))       # laser, drop, wrecking ball: >= 1 s, a dark gap before each warning (hazards/above.gd)

	LevelRocks.check(plan, live, out)        # a ring on a roof leaves a way off
	_forced_moves(plan, live, out)
	if out.is_empty():
		out.append(_f(true, "No hazards, exits or scripted wrecks: nothing needs a warning."))
	return _rule(3, out)

## The fastest vehicle in the hazard's lanes within APPROACH_RANGE before it,
## over the whole live trace (any lane when its own lanes have none).
static func _fastest_approach(plan: LevelPlan, live: LevelTrace, h: Dictionary) -> Dictionary:
	var at := float(h.at)
	var own := -1.0
	var own_id := ""
	var any := -1.0
	var any_id := ""
	for frame: Dictionary in live.frames:
		for v: Dictionary in frame.vehicles:
			var s := float(v.s)
			if s < at - APPROACH_RANGE or s > at or bool(v.wreck) or bool(v.off):
				continue
			var speed := float(v.v)
			if (h.lanes as Array).has(float(_lane_of(plan, v))) and speed > own:
				own = speed
				own_id = String(v.id)
			if speed > any:
				any = speed
				any_id = String(v.id)
	if own >= 0.0:
		return {"v": own, "what": "%s in its lanes" % own_id}
	if any >= 0.0:
		return {"v": any, "what": "%s, from another lane: none in its own" % any_id}
	return {"v": 0.0, "what": "no traffic comes at it"}

## A chain front: how long a rider who never moves has before it reaches them,
## and how far behind the runner its first tankers strobe.
static func _front_warning(plan: LevelPlan, h: Dictionary, name: String, need: float) -> Dictionary:
	var kit: Dictionary = LevelCatalog.HAZARDS[String(h.type)]
	var speed := float(h.params.get("front_speed", kit.params.front_speed))
	var behind := float(h.params.get("behind", kit.params.behind))
	var arm := float(h.params.get("arm", kit.params.arm))
	var slowest := INF
	for f: Dictionary in plan.flows:
		if not bool(f.restart_only) and float(f.speed) > 0.0:
			slowest = minf(slowest, float(f.speed))
	var closing := speed - slowest
	var reached := behind / closing / plan.pace if closing > 0.0 else INF
	var fuse := float(LevelCatalog.BLAST.fuse) / plan.pace
	var text := "%s: starts %s m behind the runner at %s m/s; the slowest lane runs %s m/s, so a rider who never moves is reached after %s; fuel tankers strobe when it is %s m behind them, the first ones %s m behind the runner, %s s before they blow. Keeping ahead is a forced move, which needs %s s." % [
		name, _n0(behind), _n(speed), _n(slowest), "%s s" % _n(reached) if reached < INF else "no time at all: it never catches that lane",
		_n0(arm), _n0(behind - arm), _n(fuse), _n(need)]
	var ok := reached + 0.001 >= need and fuse + 0.001 >= need and behind - arm >= float(LevelCatalog.BLAST.throw)
	if not ok:
		text += " Fix: start it further behind (\"behind\"), at least %s m more than \"arm\" so the first blasts are out of reach." % _n0(float(LevelCatalog.BLAST.throw))
	return _f(ok, text, h.at, null, [String(h.id)])

static func _lanes(list: Array, plan: LevelPlan = null) -> String:
	var parts: Array[String] = []
	for l: Variant in list:
		parts.append(_ln(plan, int(l)) if plan != null else str(int(l)))
	return ", ".join(parts)

## A lane in a message: its number on the main road ("lane 3"), its name on an
## upper road ("lane E1").
static func _ln(plan: LevelPlan, lane: int) -> String:
	return str(lane) if plan.def.upper_of(lane).is_empty() else plan.def.lane_name(lane)

## Moves a level forces on a runner standing on a vehicle: a vehicle that
## takes an exit (its indicators are the warning: `signal` metres at its
## speed), one that wrecks itself (wreck_at: its own `warn` seconds of hazard
## lights), one an event wrecks (the game's fixed scripted-wreck warning,
## assumed), and what a fuel tanker's explosion takes with it.
static func _forced_moves(plan: LevelPlan, live: LevelTrace, out: Array) -> void:
	var need := LevelCatalog.WARN_FORCED_MOVE
	for f: Dictionary in plan.flows:
		for b: Dictionary in f.behaviours:
			match String(b.type):
				"take_exit":
					var e := plan.def.find_road("exits", String(b.exit))
					var signal_m := float(b.get("signal", 200.0))
					var fastest := _flow_speed_before(live, String(f.id), float(e.get("at", 0.0)) - signal_m, float(e.get("at", 0.0)))
					if fastest <= 0.0:
						fastest = float(f.speed) + float(f.jitter.speed)
					var warning := signal_m / maxf(fastest, 0.1) / plan.pace
					var name := "Flow '%s' takes exit '%s' (%s m)" % [f.id, b.exit, _n0(e.get("at", 0.0))]
					if warning + 0.001 >= need:
						out.append(_f(true, "%s: indicators from %s m before it at up to %s m/s give %s s of warning; leaving the vehicle is a forced move, which needs %s s." % [
							name, _n0(signal_m), _n(fastest), _n(warning), _n(need)], e.get("at", 0.0), null, [String(f.id)]))
					else:
						out.append(_f(false, "%s: indicators from only %s m before it at %s m/s give %s s of warning; leaving the vehicle is a forced move, which needs %s s. Fix: .take_exit(\"%s\", %s) or more." % [
							name, _n0(signal_m), _n(fastest), _n(warning), _n(need), b.exit, _n0(ceilf(need * fastest))], e.get("at", 0.0), null, [String(f.id)]))
				"wreck_at":
					var warn := float(b.get("warn", SCRIPTED_WRECK_WARN)) / plan.pace
					var first := _first_wreck(live, String(f.id), "wreck_at")
					var when := " (first %s at %s s)" % [first.id, _n(first.t)] if not first.is_empty() else " (no vehicle of it gets there in the plan)"
					var name := "Flow '%s' wrecks itself at %s m%s" % [f.id, _n0(b.at), when]
					if warn + 0.001 >= need:
						out.append(_f(true, "%s: %s s of hazard lights; a forced move for anyone on it, which needs %s s." % [name, _n(warn), _n(need)],
							b.at, first.get("t", null), [String(f.id)]))
					else:
						out.append(_f(false, "%s: only %s s of hazard lights; a forced move for anyone on it needs %s s. Fix: .wreck_at(%s, %s) or more." % [
							name, _n(warn), _n(need), _n0(b.at), _n(need)], b.at, first.get("t", null), [String(f.id)]))
	var groups := {}
	var order: Array[String] = []
	for e: Dictionary in live.log:
		if e.what != "wreck":
			continue
		var why := String(e.why)
		var cause := ""
		if why == "event":
			cause = "an event wrecks flow '%s'" % String(e.id).get_slice("#", 0)
		elif why.begins_with("explosion of"):
			# The tanker that set it off, when a chain front or a hazard did: one line for all of those.
			cause = "the %s" % why
			if _strobed(live, why.trim_prefix("explosion of ")):
				cause = "the blasts of fuel tankers a front or a hazard set off"
		else:
			continue
		if not groups.has(cause):
			var v: Dictionary = live.frame_at(float(e.t)).by_id.get(e.id, {})
			groups[cause] = {"ids": [], "t0": float(e.t), "t1": float(e.t), "s": float(v.get("s", 0.0))}
			order.append(cause)
		var g: Dictionary = groups[cause]
		g.ids.append(String(e.id))
		g.t1 = float(e.t)
	for cause in order:
		var g: Dictionary = groups[cause]
		var ids: Array = g.ids
		var list := ", ".join(ids.slice(0, 4)) + (" and %d more" % (ids.size() - 4) if ids.size() > 4 else "")
		var when := "at %s s" % _n(g.t0) if is_equal_approx(float(g.t0), float(g.t1)) else "from %s to %s s" % [_n(g.t0), _n(g.t1)]
		var fuse := float(LevelCatalog.BLAST.fuse) / plan.pace
		if cause.begins_with("the blasts"):
			out.append(_f(fuse >= need, "Blasts: fuel tankers that a chain front or a hazard sets off wreck %d vehicle%s within %s m of them %s, first near %s m. Each strobes %s s before it blows. A forced move requires 1.0 s." % [
				ids.size(), "" if ids.size() == 1 else "s", _n(LevelCatalog.BLAST.wreck), when, _n0(g.s), _n(fuse)], g.s, g.t0, ids.slice(0, 6)))
			continue
		if cause.begins_with("the explosion"):
			out.append(_f(fuse >= need, "Scripted wreck, %s: %s %s, first near %s m. The tanker gives %s s of warning for a forced move requiring 1.0 s." % [
				cause, list, when, _n0(g.s), _n(fuse)], g.s, g.t0, ids))
			continue
		# The hazard lights the event gives before the wreck: the shortest of its wreck actions on that flow.
		var flow_id := String(ids[0]).get_slice("#", 0)
		var lights := INF
		for ev: Dictionary in plan.events:
			for a: Dictionary in ev.actions:
				if String(a.type) == "wreck" and String(a.flow) == flow_id:
					lights = minf(lights, float(a.get("warn", SCRIPTED_WRECK_WARN)))
		if lights == INF:
			lights = SCRIPTED_WRECK_WARN
		lights /= plan.pace
		if lights + 0.001 >= need:
			out.append(_f(true, "Scripted wreck, %s: %s %s, first near %s m. A forced move for anyone on them; %s s of hazard lights first meets the 1.0 s rule." % [
				cause, list, when, _n0(g.s), _n(lights)], g.s, g.t0, ids))
		else:
			out.append(_f(false, "Scripted wreck, %s: %s %s, first near %s m. Only %s s of hazard lights; a forced move for anyone on them needs 1.0 s. Fix: give the event's wreck a warn of 1.0 or more." % [
				cause, list, when, _n0(g.s), _n(lights)], g.s, g.t0, ids))

## Was this fuel tanker set off by a front or a hazard (and not by being wrecked)?
static func _strobed(live: LevelTrace, id: String) -> bool:
	for e: Dictionary in live.log:
		if e.what == "strobe" and String(e.id) == id:
			return String(e.why) != "wrecked"
	return false

## The fastest any vehicle of a flow drives while between two distances (0 when none gets there).
static func _flow_speed_before(live: LevelTrace, flow_id: String, from: float, to: float) -> float:
	var fastest := 0.0
	for frame: Dictionary in live.frames:
		for v: Dictionary in frame.vehicles:
			if String(v.flow) == flow_id and not bool(v.off) and float(v.s) >= from and float(v.s) <= to:
				fastest = maxf(fastest, float(v.v))
	return fastest

static func _first_wreck(live: LevelTrace, flow_id: String, why_prefix: String) -> Dictionary:
	for e: Dictionary in live.log:
		if e.what == "wreck" and String(e.id).get_slice("#", 0) == flow_id and String(e.why).begins_with(why_prefix):
			return {"id": String(e.id), "t": float(e.t)}
	return {}

# ---- rule 4: fair restart -------------------------------------------------------------

static func _fair_restart(run: Run) -> Dictionary:
	var plan := run.plan
	var out: Array = []
	var live := plan.live_trace()
	for i in plan.checkpoints:
		if i == 0:
			continue
		var sec: Dictionary = plan.sections[i]
		var name := "Checkpoint '%s' (%s m, %s s)" % [sec.id, _n0(sec.at), _n(sec.time)]
		var at := float(sec.at)
		var t_sec := float(sec.time)
		var tr := plan.restart_trace(i)
		var start := LevelRoutes.start_vehicle(plan, i)
		# (b) the start vehicle: there, on the line, whole, and alive for the first seconds.
		out.append(_restart_vehicle(plan, tr, start, at, name))
		# (a) a way on from a standstill at Flow 0.
		var safe := run.search(tr, start, tr.t0, LevelRoutes.safe())
		if bool(safe.finished):
			out.append(_f(true, "%s: from the restart formation a Flow 0 runner on %s finishes at %s s with %d transfers." % [
				name, start, _n(safe.finish_t), safe.transfers.size()], at, tr.t0, [start]))
		else:
			var far := maxf(float(safe.reached_s), at)
			out.append(_f(false, "%s: no way on from the restart: a Flow 0 runner on %s gets no further than %s m (%s). Fix: give the restart formation a vehicle in reach of %s (a start vehicle in a lane next to slower traffic), or put the start vehicle where traffic is." % [
				name, start, _n0(far), safe.end, start], far, tr.t0, [start]))
		# (c) a restart is never better than arriving live.
		var near := _arrival_vehicle(live, t_sec, at)
		var r4 := run.search(tr, start, tr.t0, LevelRoutes.fast(4))
		if near.is_empty():
			out.append(_f(true, "%s: restart against live not compared: no live vehicle near the line at %s s (see the nominal arrival)." % [name, _n(t_sec)], at, t_sec, [start]))
		else:
			var l4 := run.search(live, String(near.id), t_sec, LevelRoutes.fast(4))
			var better := bool(r4.finished) and (not bool(l4.finished) or float(r4.finish_t) < float(l4.finish_t) - RESTART_ADVANTAGE)
			var cmp := "Flow 4 from the restart %s, arriving live on %s %s" % [_time_text(r4), near.id, _time_text(l4)]
			if not better:
				out.append(_f(true, "%s: a restart is no shortcut: %s." % [name, cmp], at, t_sec, [start, String(near.id)]))
			else:
				var sv: Dictionary = tr.frames[0].by_id.get(start, {})
				out.append(_f(false, "%s: a restart is a shortcut: %s (more than %s s better%s). Fix: make the restart start vehicle %s (%s m/s) no faster than the live traffic at the line (%s at %s m/s), or move it to the live traffic's lane." % [
					name, cmp, _n(RESTART_ADVANTAGE), "" if bool(l4.finished) else "; live: " + String(l4.end), start, _n(sv.get("v", 0.0)), near.id, _n(near.v)],
					at, t_sec, [start, String(near.id)]))
		# (d) live arrivals early, on time and late have a way on.
		var arrivals := [["early", t_sec * EARLY_SHARE, "0.85 x the section time"], ["on time", t_sec, "the section time"],
			["late", t_sec * plan.par / plan.fast, "the par pace"]]
		for a: Array in arrivals:
			var t := float(a[1])
			var who := "%s: arriving live %s (%s s, %s)" % [name, a[0], _n(t), a[2]]
			# A chain front that started before the line is where a runner of that pace has it.
			var live_a := plan.paced_trace(t / t_sec) if run.chase_at < at else live
			var v := _arrival_vehicle(live_a, t, at)
			if v.is_empty():
				out.append(_f(false, "%s: no vehicle within %s m of the line. Fix: keep traffic near %s m at %s s (a flow passing the line then), or move the checkpoint." % [
					who, _n0(ARRIVAL_RANGE), _n0(at), _n(t)], at, t, []))
				continue
			var res := run.search(live_a, String(v.id), t, LevelRoutes.safe())
			if bool(res.finished):
				out.append(_f(true, "%s on %s (%s m from the line): a Flow 0 runner finishes at %s s." % [who, v.id, _n0(absf(float(v.s) - at)), _n(res.finish_t)], at, t, [String(v.id)]))
			else:
				out.append(_f(false, "%s on %s (%s m from the line): no way on at Flow 0, reaching %s m (%s). Fix: give a runner arriving then a roof in reach after the line." % [
					who, v.id, _n0(absf(float(v.s) - at)), _n0(maxf(float(res.reached_s), at)), res.end], at, t, [String(v.id)]))
	if out.is_empty():
		var why := plan.difficulty + " has no checkpoints" if plan.rules.checkpoints == "none" else "the level has no checkpoints on %s" % plan.difficulty
		out.append(_f(true, "Nothing to check: %s." % why))
	return _rule(4, out)

## Where a runner who arrives live at a checkpoint's line at `t` is taken to
## stand: the nearest vehicle or structure to the line (LevelTrace.
## nearest_vehicle's rule and tie-break), leaving out every roof that is under
## a structure's underside at that moment: its rider was thrown off on the way
## in, so nobody arrives on it ({} when nothing is within ARRIVAL_RANGE).
static func _arrival_vehicle(trace: LevelTrace, t: float, at: float) -> Dictionary:
	return trace.nearest_vehicle(trace.index_at(t), at, 0, ARRIVAL_RANGE, true)

## Is the restart's start vehicle on the road, on the line, whole, and not
## wrecked or deadly to stand on during its first seconds?
static func _restart_vehicle(plan: LevelPlan, tr: LevelTrace, start: String, at: float, name: String) -> Dictionary:
	var v0: Dictionary = tr.frames[0].by_id.get(start, {})
	if v0.is_empty():
		return _f(false, "%s: the start vehicle %s is not in the restart formation. Fix: give the section a start vehicle on the road at the line." % [name, start], at, tr.t0, [start])
	# Distance from the line to the vehicle's body: 0 when the line is under it.
	var off := maxf(absf(float(v0.s) - at) - float(LevelCatalog.VEHICLES[String(v0.kind)].length) * 0.5, 0.0)
	if bool(v0.off):
		return _f(false, "%s: the start vehicle %s is off the road (on a ramp) at the restart. Fix: start the section on a vehicle in a lane." % [name, start], v0.s, tr.t0, [start])
	if off > RESTART_LINE:
		return _f(false, "%s: the start vehicle %s is %s m from the line (at most %s m). Fix: put its front at %s m when the section starts." % [name, start, _n(off), _n0(RESTART_LINE), _n0(at)], v0.s, tr.t0, [start])
	if bool(v0.wreck):
		return _f(false, "%s: the start vehicle %s is a wreck. Fix: start the section on a driving vehicle." % [name, start], at, tr.t0, [start])
	var idle := LevelRoutes.idle(0)
	for i in range(0, tr.index_at(tr.t0 + RESTART_SAFE_TIME) + 1):
		var frame: Dictionary = tr.frames[i]
		var v: Dictionary = frame.by_id.get(start, {})
		var t := float(frame.t)
		if v.is_empty():
			return _f(false, "%s: the start vehicle %s leaves the road %s s after the restart (%s). Fix: give the runner %s s at least." % [
				name, start, _n(t - tr.t0), LevelRoutes._why_gone(tr, start), _n(RESTART_SAFE_TIME)], at, t, [start])
		if bool(v.wreck):
			return _f(false, "%s: the start vehicle %s is wrecked %s s after the restart (%s). Fix: move the wreck or the checkpoint so the first %s s are safe." % [
				name, start, _n(t - tr.t0), LevelRoutes._why_wreck(tr, start), _n(RESTART_SAFE_TIME)], v.s, t, [start])
		var killer := LevelRoutes.killed_by(plan, frame, v, LevelCatalog.VEHICLES[String(v.kind)], idle)
		if killer != "":
			return _f(false, "%s: standing on the start vehicle %s kills the runner %s s after the restart (%s). Fix: move the checkpoint or the hazard so the first %s s are safe." % [
				name, start, _n(t - tr.t0), killer, _n(RESTART_SAFE_TIME)], v.s, t, [start])
	return _f(true, "%s: the start vehicle %s is %s and safe to stand on for the first %s s." % [
		name, start, "on the line" if off <= 0.0 else "%s m from the line" % _n(off), _n0(RESTART_SAFE_TIME)], at, tr.t0, [start])

# ---- traffic: never runs into itself -------------------------------------------------------

static func _traffic(run: Run) -> Dictionary:
	var plan := run.plan
	var out: Array = []
	var seen := {}
	var traces: Array = [["the live plan", plan.live_trace()]]
	for i in plan.checkpoints:
		if i > 0:
			traces.append(["the restart at '%s'" % plan.sections[i].id, plan.restart_trace(i)])
	for pair: Array in traces:
		var tr: LevelTrace = pair[1]
		for e: Dictionary in tr.log:
			if e.what != "overlap":
				continue
			var other := String(e.why).trim_prefix("runs into ")
			var key := "%s|%s|%.1f" % [e.id, other, float(e.t)]
			if seen.has(key):
				continue
			seen[key] = true
			out.append(_overlap(plan, tr, e, other, String(pair[0])))
	var pileups := 0
	for e: Dictionary in plan.live_trace().log:
		pileups += 1 if e.what == "pileup" else 0
	if out.is_empty():
		out.append(_f(true, "No driving vehicle runs into another in the live plan or any restart formation%s." % (
			"" if pileups == 0 else " (%d pile-up%s into wrecks, the expected end of a crash)" % [pileups, "" if pileups == 1 else "s"])))
	out.append_array(LevelTaper.findings(plan, traces))       # lanes a taper closed stay empty (level_taper.gd)
	out.append_array(LevelSlide.findings(plan, traces))       # slides wide: an empty swept area, a sharp arc, a signal in time (behaviours/slide_wide.gd)
	out.append_array(LevelHold.findings(plan, traces))       # leaves after the hold: safe wherever it fires (behaviours/leave_after_hold.gd)
	out.append_array(LevelSideways.findings(plan, traces))       # sideways moves: a signal in time, a clear lane, a clear side (behaviours/sideways.gd)
	out.append_array(LevelAbove.findings(plan, traces))       # cuts, crushes and knocks; no knock into a taken lane (hazards/above.gd)
	out.append_array(LevelCrossing.findings(plan, traces))       # cross traffic meets nothing and lets its rider off in time (level_crossing.gd)
	out.append_array(LevelRoadHazards.findings(plan, traces))       # bulldozers: shoves after the warning, on a clear way (hazards/road_hazards.gd)
	return _rule(5, out)

# ---- flights: trucks off kickers make their gap or miss it clearly (World 2) ----------------

static func _flights(run: Run) -> Dictionary:
	var out: Array = []
	for c: Dictionary in LevelKickers.check(run.plan):
		out.append(_f(bool(c.ok), String(c.text), c.at, null, c.ids))
	return _rule(6, out)

static func _overlap(plan: LevelPlan, tr: LevelTrace, e: Dictionary, other: String, where: String) -> Dictionary:
	var id := String(e.id)
	var t := float(e.t)
	var frame := tr.frame_at(t)
	var v: Dictionary = frame.by_id.get(id, {})
	var s := float(v.get("s", 0.0))
	var lane := _lane_of(plan, v) if not v.is_empty() else -1
	var fa := plan.def.find("flows", id.get_slice("#", 0))
	var fb := plan.def.find("flows", other.get_slice("#", 0))
	var cause := ""
	if fa.is_empty() or fb.is_empty():
		cause = "two vehicles placed in the same spot"
	elif String(fa.id) == String(fb.id):
		cause = "flow '%s' runs into its own vehicles: its gaps are too small for its jitter, speeds or behaviours" % fa.id
	else:
		var ia := plan.def.section_index(String(fa.section))
		var ib := plan.def.section_index(String(fb.section))
		var later: Dictionary = fa if ia >= ib else fb
		var earlier: Dictionary = fb if ia >= ib else fa
		if ia != ib:
			cause = "flow '%s' of the later section '%s' is described (at %s s) where flow '%s' already is; move its head or its lane" % [
				later.id, later.section, _n(plan.section_time(String(later.section))), earlier.id]
		elif bool(fa.on_event) or bool(fb.on_event):
			cause = "flow '%s' is spawned by an event where flow '%s' already is" % [fa.id if bool(fa.on_event) else fb.id, fb.id if bool(fa.on_event) else fa.id]
		else:
			cause = "flows '%s' and '%s' are described on top of each other in lane %s; move a head or a lane" % [fa.id, fb.id, _ln(plan, lane)]
	return _f(false, "Traffic runs into itself in %s: %s runs into %s at %s s near %s m in lane %s. Likely cause: %s." % [
		where, id, other, _n(t), _n0(s), _ln(plan, lane), cause], s, t, [id, other])

# ---- review prompts ------------------------------------------------------------------

## Notes for a person: numbers the design asks about, each with a one-line reading.
static func _review(run: Run) -> Array:
	var plan := run.plan
	var def := plan.def
	var d := def.data
	var out: Array = []
	var live := plan.live_trace()
	var start := LevelRoutes.start_vehicle(plan, 0)
	var road := plan.finish_at - plan.start_at

	out.append(_note("length", "Three-star time", plan.fast, "%s s; the design asks for 30 to 90 s%s." % [
		_n(plan.fast), "" if plan.fast >= 30.0 and plan.fast <= 90.0 else ": outside it"]))
	out.append(_note("road", "Road from start to finish", road, "%s m; the design's levels run 400 to 1,500 m%s." % [
		_n0(road), "" if road >= 400.0 and road <= 1500.0 else ": outside it"]))
	var lo := INF
	var hi := -INF
	for f: Dictionary in plan.flows:
		lo = minf(lo, float(f.speed))
		hi = maxf(hi, float(f.speed))
	var pace := road / plan.fast
	var reading := "traffic runs %s to %s m/s" % [_n(lo), _n(hi)]
	if pace > hi:
		reading += ", so the three-star line must run forward %s m/s faster than the fastest traffic" % _n(pace - hi)
	else:
		reading += ", so riding the fastest traffic keeps the pace: make sure it does not reach the finish"
	out.append(_note("pace", "Average pace the three-star line asks", snappedf(pace, 0.1), "%s m/s; %s." % [_n(pace), reading]))

	var kinds := {}
	for l: Dictionary in d.lines:
		kinds[String(l.kind)] = true
	var safe := run.start_search(start, LevelRoutes.safe())
	var fast4 := run.search(live, start, 0.0, LevelRoutes.fast(4))
	var gain := float(safe.finish_t) - float(fast4.finish_t) if bool(safe.finished) and bool(fast4.finished) else 0.0
	var declared := "safe and fast lines declared" if kinds.has("safe") and kinds.has("fast") \
		else "lines declared: %s (the design asks for a safe and a fast one)" % (", ".join(kinds.keys()) if not kinds.is_empty() else "none")
	out.append(_note("lines", "Two lines", snappedf(gain, 0.1), "%s; Flow 4 is %s s faster than the safe line on the plan%s." % [
		declared, _n(gain), "" if bool(fast4.finished) and float(fast4.finish_t) <= plan.fast + 0.001 else "; Flow 4 does not reach the three-star time on the plan"]))

	out.append(_lane_speeds(plan, live))
	out.append(_checkpoint_note(plan, live))

	var moments: Array[String] = []
	var payoff := false
	for m: Dictionary in d.moments:
		moments.append("%s (%s, %s m)" % [m.id, m.kind, _n0(m.at)])
		payoff = payoff or (String(m.kind) == "payoff" and plan.ref_time(float(m.at)) >= plan.fast - 5.0)
	out.append(_note("moments", "Moments", moments.size(), "%d declared%s; %s." % [moments.size(),
		": " + ", ".join(moments) if not moments.is_empty() else "", "a payoff moment is in the last 5 s of the three-star line" if payoff else "no payoff moment in the last 5 s of the three-star line"]))
	out.append(_coins_note(plan))
	out.append(_stranded(plan, live))
	var unbuilt := _unbuilt(def)
	out.append(_note("unbuilt", "Not built yet", unbuilt if unbuilt != "" else "none", unbuilt + "." if unbuilt != "" else "Everything the level uses exists in the game."))
	return out

static func _note(id: String, title: String, value: Variant, text: String) -> Dictionary:
	return {"id": id, "title": title, "text": text, "value": value}

## Speed differences between neighbouring lanes, where the three-star line is, every 25 m.
static func _lane_speeds(plan: LevelPlan, live: LevelTrace) -> Dictionary:
	var world := int(plan.def.data.world)
	var early := world >= 1 and world <= 2 and int(plan.def.data.index) <= 4
	var biggest := 0.0
	var where := 0.0
	var over4 := 0
	var over8 := 0
	var s := plan.start_at
	while s <= plan.finish_at:
		var frame := live.frame_at(plan.ref_time(s))
		var sum := {}
		var count := {}
		for v: Dictionary in frame.vehicles:
			if bool(v.wreck) or bool(v.off) or absf(float(v.s) - s) > 40.0:
				continue
			var lane := _lane_of(plan, v)
			sum[lane] = float(sum.get(lane, 0.0)) + float(v.v)
			count[lane] = int(count.get(lane, 0)) + 1
		var worst := 0.0
		for lane in range(1, plan.lanes):
			if count.has(lane) and count.has(lane + 1):
				worst = maxf(worst, absf(float(sum[lane]) / count[lane] - float(sum[lane + 1]) / count[lane + 1]))
		if worst > biggest:
			biggest = worst
			where = s
		over4 += 1 if worst > 4.0 else 0
		over8 += 1 if worst > 8.0 else 0
		s += 25.0
	var text := "largest difference between neighbouring lanes %s m/s near %s m" % [_n(biggest), _n0(where)]
	if early and over4 > 0:
		text += "; an early level of world %d goes over 4 m/s at %s sampled every 25 m (the design keeps early levels to 0 to 4)" % [world, _count(over4, "place")]
	if over8 > 0:
		text += "; over 8 m/s at %s: the design uses 8 to 10 m/s only as an intercept with a fallback" % _count(over8, "place")
	if biggest > 10.0:
		text += "; above the design's 10 m/s"
	return _note("lane_speeds", "Lane speed differences", snappedf(biggest, 0.1), text + ".")

## Seconds of three-star play between checkpoints, and what hard thing follows each within 10 s.
static func _checkpoint_note(plan: LevelPlan, live: LevelTrace) -> Dictionary:
	var marks: Array = []
	for i in plan.checkpoints:
		marks.append(float(plan.sections[i].time))
	marks.append(plan.fast)
	var gaps: Array[String] = []
	var off := false
	for i in range(1, marks.size()):
		var g: float = marks[i] - marks[i - 1]
		gaps.append(_n(g))
		off = off or g < 25.0 or g > 35.0
	var parts: Array[String] = ["%d checkpoint%s after the start; seconds of three-star play between them and to the finish: %s" % [
		plan.checkpoints.size() - 1, "" if plan.checkpoints.size() == 2 else "s", ", ".join(gaps)]]
	if plan.fast > 45.0 and off:
		parts.append("the design asks for one every 25 to 35 s on levels over 45 s")
	for i in plan.checkpoints:
		if i == 0:
			continue
		var sec: Dictionary = plan.sections[i]
		var t0 := float(sec.time)
		var hard: Array[String] = []
		for h: Dictionary in plan.hazards:
			var th := plan.ref_time(float(h.at))
			if th >= t0 and th <= t0 + 10.0:
				hard.append("%s at %s s" % [h.id, _n(th - t0)])
		for m: Dictionary in plan.def.data.moments:
			var tm := plan.ref_time(float(m.at))
			if tm >= t0 and tm <= t0 + 10.0:
				hard.append("moment %s at %s s" % [m.id, _n(tm - t0)])
		for e: Dictionary in live.log:
			if e.what == "wreck" and float(e.t) >= t0 and float(e.t) <= t0 + 10.0 and not String(e.why).begins_with("collision"):
				hard.append("wreck of %s at %s s" % [e.id, _n(float(e.t) - t0)])
				break
		parts.append("after '%s': %s" % [sec.id, ", ".join(hard) if not hard.is_empty() else "nothing hard within 10 s (a checkpoint belongs just before a hard decision)"])
	return _note("checkpoints", "Checkpoints", marks.size() - 2, "; ".join(parts) + ".")

static func _coins_note(plan: LevelPlan) -> Dictionary:
	var coins: Array = plan.def.data.coins
	var fast_line := {}
	for l: Dictionary in plan.def.data.lines:
		if String(l.kind) == "fast":
			fast_line = l
			break
	var fixed := 0
	var fixed_on := 0
	var riding := 0
	var riding_on := 0
	var riding_flows: Array[String] = []
	for c: Dictionary in coins:
		if c.has("flow"):
			# A riding coin moves with its vehicle: on the fast line when the line uses that vehicle's lane.
			riding += 1
			var f := plan.def.find("flows", String(c.flow))
			if not riding_flows.has(String(c.flow)):
				riding_flows.append(String(c.flow))
			var used := false
			for st: Dictionary in fast_line.get("steps", []):
				used = used or int(st.lane) == int(f.get("lane", 0))
			riding_on += 1 if used else 0
			continue
		fixed += 1
		var lane := -1
		for st: Dictionary in fast_line.get("steps", []):
			if float(st.at) <= float(c.at):
				lane = int(st.lane)
		var coin_lane := float(c.side) / LevelCatalog.LANE_WIDTH + float(plan.lanes - 1) * 0.5 + 1.0
		fixed_on += 1 if lane >= 1 and absf(coin_lane - float(lane)) <= 0.6 else 0
	var text := "%d coins (the design asks for about 20, on the risky line): %d fixed, %d riding" % [coins.size(), fixed, riding]
	if riding > 0:
		text += " (on %s)" % ", ".join(riding_flows)
	if not coins.is_empty():
		if fast_line.is_empty():
			text += "; no fast line declared to check them against"
		else:
			text += "; on the fast line's lanes: %d of the fixed, %d of the riding" % [fixed_on, riding_on]
	return _note("coins", "Coins", coins.size(), text + ".")

## Stretches of the three-star line with no vehicle within STRANDED_RANGE of the runner.
static func _stranded(plan: LevelPlan, live: LevelTrace) -> Dictionary:
	var stretches: Array[String] = []
	var total := 0.0
	var from_t := -1.0
	var t := 0.0
	while t <= plan.fast + 0.001:
		var s := plan.ref_s(t)
		var near := false
		for v: Dictionary in live.frame_at(t).vehicles:
			if bool(v.off):
				continue
			var half := float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5
			if absf(float(v.s) - s) - half <= STRANDED_RANGE:
				near = true
				break
		if not near and from_t < 0.0:
			from_t = t
		if (near or t + live.dt > plan.fast + 0.001) and from_t >= 0.0:
			var length := t - from_t
			if length >= 0.5:
				total += length
				stretches.append("%s to %s m (%s to %s s)" % [_n0(plan.ref_s(from_t)), _n0(s), _n(from_t), _n(t)])
			from_t = -1.0
		t += live.dt
	var text := "the three-star line always has a vehicle within %s m" % _n0(STRANDED_RANGE) if stretches.is_empty() \
		else "no vehicle within %s m of the three-star line for %s s: %s" % [_n0(STRANDED_RANGE), _n(total), ", ".join(stretches.slice(0, 4))]
	return _note("stranded", "Stretches with no vehicle near", snappedf(total, 0.1), text + ".")

# ---- text ------------------------------------------------------------------------------

## The report as text: the verdict, a table of hard rules by difficulty, the
## findings (all on standard, failures on the others), the review notes and
## the assumptions.
static func text(report: Dictionary) -> String:
	var lines: Array[String] = []
	var diffs: Array = report.checked
	var verdict := "PASS: no hard rule fails on " if bool(report.ok) else "FAIL: a hard rule fails on "
	var failing: Array[String] = []
	for diff: String in diffs:
		if not bool(report.difficulties[diff].ok):
			failing.append(diff)
	lines.append("Level %s \"%s\": %s%s" % [report.level, report.name, verdict, ", ".join(diffs) if bool(report.ok) else ", ".join(failing)])
	if report.has("tuning_text"):
		lines.append("Built and checked for: %s." % report.tuning_text)
	var head := "Hard rule".rpad(36)
	for diff: String in diffs:
		head += diff.rpad(10)
	lines.append(head)
	for k in RULES.size():
		var row := ("  %s %s" % [RULES[k].number, RULES[k].title]).rpad(36)
		for diff: String in diffs:
			var r: Dictionary = report.difficulties[diff].rules[k]
			row += ("SKIP" if bool(r.skipped) else ("PASS" if bool(r.ok) else "FAIL")).rpad(10)
		lines.append(row)
	lines.append("  5 Every difficulty: checked %s" % ", ".join(diffs))
	var main: String = "standard" if diffs.has("standard") else String(diffs[0])
	lines.append("")
	lines.append("Findings on %s:" % main)
	for r: Dictionary in report.difficulties[main].rules:
		if bool(r.skipped):
			continue
		lines.append("[%s %s] %s" % [r.number, r.title, "PASS" if bool(r.ok) else "FAIL"])
		for f: Dictionary in r.findings:
			lines.append("  %s %s" % ["ok  " if bool(f.ok) else "FAIL", f.text])
	for diff: String in diffs:
		if diff == main:
			continue
		var fails: Array[String] = []
		for r: Dictionary in report.difficulties[diff].rules:
			if bool(r.skipped):
				continue
			for f: Dictionary in r.findings:
				if not bool(f.ok):
					fails.append("  FAIL [%s %s] %s" % [r.number, r.title, f.text])
		lines.append("")
		if fails.is_empty():
			lines.append("On %s: every hard rule passes." % diff)
		else:
			lines.append("Failures on %s:" % diff)
			lines.append_array(fails)
	if not (report.review as Array).is_empty():
		lines.append("")
		lines.append("Review prompts (notes, never a failure):")
		for n: Dictionary in report.review:
			lines.append("  %s: %s" % [n.title, n.text])
	lines.append("")
	lines.append("Assumptions:")
	for a: Variant in report.assumptions:
		lines.append("  - %s" % a)
	return "\n".join(lines) + "\n"

## One level in a few lines, for a run over many: the verdict, then every
## failing finding with its difficulty and rule.
static func summary(report: Dictionary) -> String:
	var diffs: Array = report.checked
	var lines: Array[String] = []
	lines.append("%s %s \"%s\"" % ["PASS" if bool(report.ok) else "FAIL", report.level, report.name])
	# The same failure on several difficulties is listed once, with all of them.
	var where := {}
	var order: Array[String] = []
	for diff: String in diffs:
		for r: Dictionary in report.difficulties[diff].rules:
			if bool(r.skipped):
				continue
			for f: Dictionary in r.findings:
				if bool(f.ok):
					continue
				var key := "[%s %s] %s" % [r.number, r.title, f.text]
				if not where.has(key):
					where[key] = []
					order.append(key)
				where[key].append(diff)
	for key in order:
		lines.append("  %s %s" % [", ".join(where[key]), key])
	return "\n".join(lines)

## A number for a message: one decimal, without a trailing ".0".
static func _n(x: Variant) -> String:
	var v := snappedf(float(x), 0.1)
	return str(int(v)) if v == floorf(v) else "%.1f" % v

static func _cap(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)

## "1 hazard", "3 hazards".
static func _count(n: int, word: String) -> String:
	return "%d %s%s" % [n, word, "" if n == 1 else "s"]

## A whole number for distances.
static func _n0(x: Variant) -> String:
	return str(roundi(float(x)))
