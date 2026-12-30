## The maintainer's level rules after build 2 (the design notes, "The
## owner's verdict on build 2 and the level rules it sets"), measured on the
## plan so that a level cannot pass as a convoy ride. A level that says
## b.rules("build3") must meet them: a finding that fails is a hard failure.
## Any other level (the old World 1 levels, World 2) gets the same report as
## warnings, which never fail.
##
## The validator calls rule(run) with one line (LevelValidator.validate) and
## the report tool tools/level/rules.gd prints facts(run). Each check is
## measured, never taken from a label:
##
##   R1 scarcity   The vehicles a runner meets (met(): every vehicle that is
##                 ever within MET_AHEAD m ahead or MET_BEHIND m behind a runner
##                 on the reference line at the two-star pace, up to the
##                 two-star time) are at most a third of the same count in
##                 build 2 (BUILD2, by level id and difficulty). The vehicles
##                 met form clusters (vehicles whose bodies come within LINK m
##                 of each other on one road, joined; the `cluster` key of the
##                 cluster word joins its vehicles whatever the gap); no cluster
##                 holds more than CLUSTER_MAX for longer than PASSING s, and
##                 nowhere do three lanes side by side carry traffic with no
##                 gap over LINK for FULL_STRETCH m or more for longer than
##                 PASSING s.
##   R2 nothing lasts  Every roof on the required line (below) gives a rider
##                 who stands on it from the moment the line lands there at
##                 most HOLD_TIME[difficulty] + LEAVE_SIGNAL s of standing:
##                 then it is gone, leaves (in a build3 level every vehicle
##                 the hold takes, LevelHold),
##                 slides, is wrecked, is ended by a hazard or fire, or the
##                 rider is through the finish. Parked vehicles and fixtures
##                 count like any roof. This replaces "no passive win" for a
##                 build3 level.
##   R3 sideways moves  Every sideways move a flow makes (SIDEWAYS: the words'
##                 `warn`, read generically; take_exit's indicators over its
##                 speed; a merge's LevelTaper.SIGNAL) and every crossing has a
##                 signal of at least SIGNAL_MIN s.
##   R4 road shapes  At least SHAPES_MIN of: an arc of ARC_RADIUS m or less, an
##                 exit, an entry or lane taper, a crossing, a road gap, a ramp
##                 or kicker or rise, an upper road.
##   R5 hard moments (standard)  The required line has a hard transfer within
##                 HARD_GAP_MAX s of the start, of each other and of the finish,
##                 and a b.moment(id, at, "signature", note) lies within
##                 SIGNATURE_NEAR m of a hard transfer on it. Hard is measured:
##                 its timing window (window()) is HARD_WINDOW s or less, it
##                 needs the double jump, a wall kick or a dash, or it lands on
##                 a small top (SMALL_LENGTH, SMALL_WIDTH) or on a roof moving
##                 sideways. On easy every hard transfer of standard has a
##                 transfer of the easy line within SIGNATURE_NEAR m: easy may
##                 widen a window, it does not route round it.
##   R6 leaps      The required line crosses open road in the air between two
##                 clusters (or onto another road) at least LEAPS_MIN times;
##                 open road is OPEN_ROAD m or more between the take-off and
##                 the landing in the frame of the roof left.
##   R7 length (standard; the orchestrator's length rule, team contract
##                 w1/level-length)  The required line takes at least
##                 LENGTH_MIN s (FIRST_LEVEL_MIN for the world's first level,
##                 which teaches) and has at least HARD_MIN hard transfers.
##                 At least one checkpoint (a section after the first that is
##                 not easy-only) lies after a hard transfer of the line, and
##                 no stretch of the line between restart points (the start,
##                 each checkpoint, the finish) is longer than RESTART_MAX s.
##                 At least one transfer of the line changes road: onto
##                 another road (a crossing, an upper road) or over a road
##                 gap. The vehicles met are at most one per VEHICLE_SECONDS
##                 s of the line (VEHICLE_SLACK more). The author report and the
##                 World 1 build3 validator enforce R7 on the standard line.
##
## The required line is the safe runner's route from the level start
## (LevelRoutes.safe(): Flow 0, a tenth of the reach kept in hand), the search
## the validator's rule 2 already makes: the route that keeps the widest
## margins the search knows. Its timing windows are measured for a Flow 0
## runner who uses the whole jump, so a window is the widest any player has.
class_name LevelRules
extends RefCounted

## The rule sets a level may name with b.rules(tag).
const TAGS := ["build3"]
const ID := "eight_rules"
const NUMBER := "R"
const TITLE := "Eight rules (build 3)"

## Build 2's vehicle counts, measured with met() at the shipped "faster"
## preset (2026-12-09): levels/w1/01 to 07 at an earlier version and
## 1-8 at an earlier version. {level id: {difficulty: vehicles met}}.
const BUILD2 := {
	"w1-01-clock-in": {"easy": 71, "standard": 71, "brutal": 69},
	"w1-02-fast-lane": {"easy": 105, "standard": 105, "brutal": 101},
	"w1-03-spill": {"easy": 69, "standard": 69, "brutal": 69},
	"w1-04-double-decker": {"easy": 147, "standard": 147, "brutal": 147},
	"w1-05-toll": {"easy": 82, "standard": 82, "brutal": 82},
	"w1-06-contraflow": {"easy": 179, "standard": 179, "brutal": 179},
	"w1-07-tanker-run": {"easy": 79, "standard": 79, "brutal": 79},
	"w1-08-last-exit": {"easy": 67, "standard": 67, "brutal": 67},
}
## Counts the tests give their own fixture levels (never set by the game).
static var build2_extra := {}

## The runner's view for met(): metres ahead of and behind a runner on the
## reference line at the two-star pace.
const MET_AHEAD := 100.0
const MET_BEHIND := 30.0
## Clusters: vehicles whose bodies come within this many metres (documents'
## units, a gap: scaled with the jump) are one cluster. Within a cluster a
## roof is a step or a short hop away; across this much open road it is a leap.
const LINK := 6.0
const CLUSTER_MIN := 2
const CLUSTER_MAX := 6
## How long a crowd may last: a cluster passing another, a wall of three
## abreast going by.
const PASSING := 2.0
## Three lanes side by side count as full over this many metres of road
## (documents' units, a gap): longer than any one vehicle, so three trucks
## abreast are a cluster and not a wall.
const FULL_STRETCH := 25.0
## Seconds between the frames the clusters are measured on.
const SAMPLE := 0.5
const SIGNAL_MIN := 1.0
## Flow behaviours that move a vehicle sideways. `warn` is read from the
## behaviour, else the catalog's default for it, else none.
const SIDEWAYS := ["lane_change", "cut_in", "swerve", "swerve_round", "off_map", "slide_wide", "weave", "leaves"]
## The hold's word: how a vehicle leaves after the hold time.
const LEAVES := LevelHold.TYPE
const SHAPES_MIN := 3
const ARC_RADIUS := 150.0
const HARD_WINDOW := 0.5
const HARD_GAP_MAX := 15.0
const HARD_GAP_MIN := 10.0
## A top this short or this narrow is a small landing (a tanker's walkway, a cab).
const SMALL_LENGTH := 3.0
const SMALL_WIDTH := 1.0
## A landing roof whose side changes this much within SIDE_TIME s of the landing moves sideways.
const SIDE_MOVE := 0.3
const SIDE_TIME := 0.5
## A window is measured this far either way; longer is reported as "at least".
const WINDOW_SCAN := 3.0
const LEAPS_MIN := 4
## Open road a leap between clusters crosses at the least (documents' units,
## a gap): more than the 2 to 4 m bumper gap inside a cluster and three
## quarters of the flat single jump at Flow 0 (7.8 m at the base preset), so it
## needs a running take-off, not a step.
const OPEN_ROAD := 6.0
const SIGNATURE_NEAR := 30.0
const LENGTH_MIN := 45.0
const FIRST_LEVEL_MIN := 33.0
const HARD_MIN := 4
const RESTART_MAX := 25.0
const VEHICLE_SECONDS := 3.0
const VEHICLE_SLACK := 2

# ---- the level word and its data --------------------------------------------------

## b.rules(tag): a rule set the level is held to (LevelBuilder.rules). The
## data keeps a list, `rules`, as the hold (LevelHold.active) reads it.
static func word(b: LevelBuilder, tag: String) -> LevelBuilder:
	if not TAGS.has(tag):
		b._err("rules(\"%s\"): the rule sets are %s" % [tag, ", ".join(TAGS)])
	if not b.d.has("rules"):
		b.d["rules"] = []
	if not (b.d.rules as Array).has(tag):
		(b.d.rules as Array).append(tag)
	return b

## The rule sets a level names (a single string is read as a list of one).
static func tags(def: LevelDef) -> Array:
	var r: Variant = def.data.get("rules", [])
	return r if r is Array else [r]

## The rule sets as text ("" for none).
static func tag(def: LevelDef) -> String:
	return ", ".join(tags(def).map(func(x: Variant) -> String: return String(x)))

## Are the rules hard for this level?
static func hard(def: LevelDef) -> bool:
	return tags(def).has("build3")

## LevelDef.check(): an unknown rule set is a data problem.
static func check(def: LevelDef, out: Array[String]) -> void:
	for t: Variant in tags(def):
		if not TAGS.has(String(t)):
			out.append("rules '%s' is not a rule set; the rule sets are %s" % [t, ", ".join(TAGS)])

## Compare Extreme to Road Rage, the hardest build-2 setting. A level
## absent from build 2 has no historical traffic count (-1).
static func build2(level_id: String, difficulty: String) -> int:
	var row: Dictionary = build2_extra.get(level_id, BUILD2.get(level_id, {}))
	return int(row.get("brutal" if difficulty == LevelCatalog.EXTREME else difficulty, -1))

# ---- the validator's rule -------------------------------------------------------------

## The rule as the validator reports it: {id, number, title, hard, ok, skipped,
## findings}. A level that is not build3 gets one finding that sums up what
## it would fail, as a warning. For a build3 level R2 replaces rule 1 (no
## passive win): `earlier` is the difficulty's rules so far, and rule 1's
## failures there become notes.
static func rule(run: LevelValidator.Run, earlier: Array = []) -> Dictionary:
	var fx := facts(run)
	var out: Array = findings(fx)
	if not bool(fx.hard):
		out = [_f(true, "Warning, not a failure (the level does not say b.rules(\"build3\")): %s. Details: tools/level/rules.gd." % summary(out))]
	for r: Dictionary in earlier:
		if bool(fx.hard) and String(r.id) == "no_passive_win" and not bool(r.ok):
			for f: Dictionary in r.findings:
				if not bool(f.ok):
					f.ok = true
					f.text = "Replaced by R2 (nothing lasts) for a build3 level: " + String(f.text)
			r.ok = true
	if bool(fx.hard) and int(run.plan.def.data.world) not in [1, 2]:
		for f: Dictionary in out:
			if not bool(f.ok) and String(f.text).begins_with("R7"):
				f.ok = true
				f.text = "Warning, not a failure here (tools/level/rules.gd fails it): " + String(f.text)
	var ok := true
	for f: Dictionary in out:
		ok = ok and bool(f.ok)
	return {"id": ID, "number": NUMBER, "title": TITLE, "hard": true, "ok": ok, "skipped": false, "findings": out}

## What a list of findings fails, in one line: the first sentence of each
## rule's first failing finding ("it would meet every rule" when none fails).
static func summary(found: Array) -> String:
	var parts: Array[String] = []
	var seen := {}
	for f: Dictionary in found:
		if bool(f.ok):
			continue
		var text := String(f.text)
		var r := text.get_slice(":", 0)
		if seen.has(r):
			seen[r] = int(seen[r]) + 1
			continue
		seen[r] = 0
		parts.append(text.get_slice(". ", 0).trim_suffix("."))
	if parts.is_empty():
		return "it would meet every rule"
	for i in parts.size():
		var more := int(seen[parts[i].get_slice(":", 0)])
		if more > 0:
			parts[i] += " (and %d more)" % more
	return "it would fail " + "; ".join(parts)

## The facts as validator findings, one or a few per rule.
static func findings(fx: Dictionary) -> Array:
	var out: Array = []
	var diff := String(fx.difficulty)
	# R1
	var c: Dictionary = fx.count
	if int(c.build2) < 0:
		out.append(_f(true, "R1 scarcity: %d vehicles met (no build-2 count for this level: it is new)." % int(c.met)))
	else:
		var limit := int(c.limit)
		var ok := int(c.met) <= limit
		out.append(_f(ok, "R1 scarcity: %d vehicles met, build 2 had %d, at most %d (a third).%s" % [int(c.met), int(c.build2), limit,
			"" if ok else " Fix: build the level from clusters of 2 to 6 with open road between; drop continuous flows."]))
	var cl: Dictionary = fx.clusters
	var big: Dictionary = cl.big
	if big.is_empty():
		out.append(_f(true, "R1 clusters: the largest cluster met holds %d vehicles; %d of %d vehicles met never have company." % [int(cl.largest), int(cl.singles), int(c.met)]))
	else:
		out.append(_f(false, "R1 clusters: %d vehicles in one cluster for %s s from %s s near %s m (%s). Fix: break it into clusters of %d to %d with %s m of open road between." % [
			int(big.n), _n(big.lasting), _n(big.t), _n0(big.s), _ids(big.ids), CLUSTER_MIN, CLUSTER_MAX, _n(LevelTuning.gap(LINK))], big.s, big.t, big.ids.slice(0, 6)))
	var full: Dictionary = cl.full
	if not full.is_empty():
		out.append(_f(false, "R1 three lanes full: lanes %s carry traffic side by side over %s m for %s s from %s s near %s m. Fix: open a lane there." % [
			full.lanes, _n0(full.length), _n(full.lasting), _n(full.t), _n0(full.s)], full.s, full.t))
	# R2
	var holds: Array = fx.holds
	var limit_t := float(fx.hold_limit)
	var long: Array = holds.filter(func(h: Dictionary) -> bool: return not bool(h.ok))
	if not bool(fx.line.finished):
		out.append(_f(false, "R2 nothing lasts: not checked, there is no required line (%s)." % fx.line.end))
	elif long.is_empty():
		var most := 0.0
		for h: Dictionary in holds:
			most = maxf(most, float(h.stand))
		out.append(_f(true, "R2 nothing lasts: no roof on the required line can be stood on longer than %s s (hold %s s + signal %s s); the longest is %s s." % [
			_n(limit_t), _n(limit_t - LevelCatalog.LEAVE_SIGNAL), _n(LevelCatalog.LEAVE_SIGNAL), _n(most)]))
	else:
		for h: Dictionary in long.slice(0, 3):
			out.append(_f(false, "R2 nothing lasts: %s can be stood on for %s s from %s s near %s m (%s); the limit is %s s. Fix: give it .leaves(...) or end it (an exit, a wreck, a road end)." % [
				h.id, _n(h.stand), _n(h.t), _n0(h.s), h.ends, _n(limit_t)], h.s, h.t, [String(h.id)]))
		if long.size() > 3:
			out.append(_f(false, "R2 nothing lasts: and %d more roofs on the required line." % (long.size() - 3)))
	# R3
	var late: Array = (fx.signals as Array).filter(func(s: Dictionary) -> bool: return not bool(s.ok))
	if late.is_empty():
		out.append(_f(true, "R3 sideways: %d sideways move%s, each signalled %s s or more ahead." % [(fx.signals as Array).size(), "" if (fx.signals as Array).size() == 1 else "s", _n(SIGNAL_MIN)]))
	for s: Dictionary in late.slice(0, 3):
		out.append(_f(false, "R3 sideways: %s signals %s s before it moves; it needs %s s. Fix: %s." % [s.what, _n(s.warn), _n(SIGNAL_MIN), s.fix], s.get("at", null), null, [String(s.id)]))
	if late.size() > 3:
		out.append(_f(false, "R3 sideways: and %d more moves signalled too late." % (late.size() - 3)))
	# R4
	var kinds: Array = fx.shapes.keys()
	out.append(_f(kinds.size() >= SHAPES_MIN, "R4 road shapes: %d of %d needed (%s).%s" % [kinds.size(), SHAPES_MIN, ", ".join(_shape_list(fx.shapes)) if not kinds.is_empty() else "one straight road",
		"" if kinds.size() >= SHAPES_MIN else " Fix: add a bend of %s m radius or less, an exit, an entry or taper, a crossing, a road end, a ramp or rise, or an upper road." % _n0(ARC_RADIUS)]))
	# R5
	if bool(fx.line.finished):
		var tl: Dictionary = fx.timeline
		if diff == "standard":
			var worst: Dictionary = tl.worst
			if worst.is_empty():
				out.append(_f(true, "R5 hard moments: %d on the required line, never more than %s s apart (start to first, between, last to finish): %s." % [int(tl.count), _n(HARD_GAP_MAX), tl.text]))
			else:
				out.append(_f(false, "R5 hard moments: %s s with none, %s (%d hard transfers: %s). Fix: put a hard transfer (a window of %s s or less, a double jump, a small or sideways landing) on the line there." % [
					_n(worst.gap), worst.where, int(tl.count), tl.text, _n(HARD_WINDOW)], null, worst.t))
			var sig: Dictionary = fx.signature
			out.append(_f(bool(sig.ok), "R5 signature: %s" % sig.text, sig.get("at", null)))
		elif diff == "easy" and fx.has("routed_round"):
			var rr: Array = fx.routed_round
			if rr.is_empty():
				out.append(_f(true, "R5 on easy: every hard transfer of the standard line has a transfer on the easy line (%d hard transfers here)." % int(tl.count)))
			for m: Dictionary in rr.slice(0, 3):
				out.append(_f(false, "R5 on easy: the line routes round standard's hard transfer %s near %s m (%s); no easy transfer within %s m. Fix: widen its window on easy, do not take it away." % [
					"%s to %s" % [m.get("from", "?"), m.get("to", "?")], _n0(m.s), m.get("why", ""), _n0(SIGNATURE_NEAR)], m.s))
		else:
			out.append(_f(true, "R5 hard moments: %d on the required line (judged on standard)." % int(tl.count)))
	# R6
	if bool(fx.line.finished):
		var leaps: Array = fx.leaps
		var ok6 := leaps.size() >= LEAPS_MIN
		out.append(_f(ok6, "R6 leaps: %d across %s m or more of open road between clusters on the required line, %d needed%s.%s" % [
			leaps.size(), _n(LevelTuning.gap(OPEN_ROAD)), LEAPS_MIN, (": " + ", ".join(leaps.slice(0, 6).map(func(l: Dictionary) -> String: return "%s m at %s s" % [_n0(l.s), _n(l.t)]))) if not leaps.is_empty() else "",
			"" if ok6 else " Fix: leave open road between clusters on the line so the runner has to fly it."]))
	# R7
	if bool(fx.line.finished) and diff == "standard" and not (fx.length as Dictionary).is_empty():
		for f: Dictionary in _length_findings(fx.length):
			out.append(f)
	return out

# ---- the facts --------------------------------------------------------------------------

## Everything the rules measure on one difficulty's plan, for the rule and the
## report tool:
##   difficulty, hard, level
##   count     {met, build2, limit}
##   clusters  {largest, singles, big ({} or {n, t, s, ids, lasting}), full ({} or {lanes, length, t, s, lasting})}
##   shapes    {kind: what}
##   signals   [{id, what, warn, ok, fix, at}]
##   line      {finished, finish_t, end, transfers: [moment()]}
##   holds     [{id, t, s, stand, ends, ok}], hold_limit
##   timeline  {count, text, worst ({} or {gap, where, t})}
##   signature {ok, text, at}
##   leaps     the line's transfers that are leaps between clusters
##   routed_round (easy, when standard was measured first): standard's hard transfers the easy line has nothing near
static func facts(run: LevelValidator.Run) -> Dictionary:
	var plan := run.plan
	var def := plan.def
	var diff := plan.difficulty
	var fx := {"level": def.id(), "difficulty": diff, "hard": hard(def)}
	var m := met(plan)
	var b2 := build2(def.id(), diff)
	fx.count = {"met": int(m.count), "build2": b2, "limit": b2 / 3 if b2 >= 0 else -1}
	fx.clusters = _crowds(plan, m)
	fx.shapes = shapes(def)
	fx.signals = signals(plan)
	var line := required_line(run)
	var res: Dictionary = line.res
	var trace: LevelTrace = line.trace
	var moments: Array = []
	if bool(res.finished):
		moments = _moments(plan, trace, res)
	fx.line = {"finished": bool(res.finished), "finish_t": float(res.get("finish_t", -1.0)), "end": String(res.get("end", "")), "transfers": moments}
	fx.hold_limit = LevelHold.hold_time(plan) + LevelCatalog.LEAVE_SIGNAL
	fx.holds = _holds(plan, trace, res, float(fx.hold_limit)) if bool(res.finished) else []
	fx.timeline = _timeline(plan, moments, float(fx.line.finish_t))
	fx.signature = _signature(def, moments)
	fx.leaps = moments.filter(func(t: Dictionary) -> bool: return bool(t.leap))
	fx.length = _length(def, moments, float(fx.line.finish_t), int(m.count)) if bool(res.finished) else {}
	# Easy is judged against standard's line: the validator checks easy first,
	# so standard's hard transfers are worked out here when easy asks.
	var key := "%d|%s" % [def.get_instance_id(), def.id()]
	if diff == "standard":
		_standard_hard[key] = moments.filter(func(t: Dictionary) -> bool: return bool(t.hard))
	if diff == "easy" and bool(res.finished):
		if not _standard_hard.has(key):
			var std := LevelValidator.Run.new(LevelPlan.make(def, "standard"))
			var sl := required_line(std)
			_standard_hard[key] = (_moments(std.plan, sl.trace, sl.res) if bool(sl.res.finished) else []).filter(func(t: Dictionary) -> bool: return bool(t.hard))
		var rr: Array = []
		for h: Dictionary in _standard_hard[key]:
			var near := false
			for t: Dictionary in moments:
				near = near or absf(float(t.s) - float(h.s)) <= SIGNATURE_NEAR
			if not near:
				rr.append(h)
		fx.routed_round = rr
	if _standard_hard.size() > 8:
		_standard_hard.clear()
	return fx

static var _standard_hard := {}

## The required line: the safe runner's search from the level start, on the
## trace the validator's own search used (a level with a chain front is
## searched on the plan paced to the runner, as LevelValidator.Run does).
## {trace, res}.
static func required_line(run: LevelValidator.Run) -> Dictionary:
	var plan := run.plan
	var start := LevelRoutes.start_vehicle(plan, 0)
	var runner := LevelRoutes.safe()
	if run.chase_at == INF:
		return {"trace": plan.live_trace(), "res": run.search(plan.live_trace(), start, 0.0, runner)}
	var slow := run.slow_trace()
	var first := run.search(slow, start, 0.0, runner)
	if not bool(first.finished):
		return {"trace": slow, "res": first}
	var t := LevelRoutes.pass_time(slow, start, first.transfers, run.chase_at)
	var k := t / maxf(plan.ref_time(run.chase_at), 0.1)
	if k >= run.slow_pace():
		return {"trace": slow, "res": first}
	var tr := plan.paced_trace(k)
	return {"trace": tr, "res": run.search(tr, start, 0.0, runner)}

# ---- R1: the vehicles met, clusters, full lanes --------------------------------------------

## The vehicles a runner meets: every vehicle (fixtures and props aside) that
## is on the road within MET_AHEAD m ahead or MET_BEHIND m behind a runner on
## the reference line at the two-star pace, from 0 to the two-star time.
## {count, ids: {id: true}, frames: [frame index], at: [runner s per frame]}.
static func met(plan: LevelPlan) -> Dictionary:
	var trace := plan.live_trace()
	var ids := {}
	var idx: Array[int] = []
	var at: Array[float] = []
	var pace := plan.fast / maxf(plan.par, 0.1)
	var last := trace.index_at(plan.par)
	for i in range(trace.index_at(0.0), last + 1):
		var frame: Dictionary = trace.frames[i]
		var r := plan.ref_s(float(frame.t) * pace)
		idx.append(i)
		at.append(r)
		for v: Dictionary in frame.vehicles:
			if bool(v.off) or not _counts(v):
				continue
			if float(v.s) >= r - MET_BEHIND and float(v.s) <= r + MET_AHEAD:
				ids[v.id] = true
	return {"count": ids.size(), "ids": ids, "frames": idx, "at": at}

## A vehicle that counts as traffic (not a fixed structure or a landed prop).
static func _counts(v: Dictionary) -> bool:
	var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
	return not bool(spec.get("fixture", false)) and not bool(spec.get("prop", false))

## Clusters and full lanes over the frames met() looked at, every SAMPLE s.
static func _crowds(plan: LevelPlan, m: Dictionary) -> Dictionary:
	var trace := plan.live_trace()
	var step := maxi(roundi(SAMPLE / trace.dt), 1)
	var largest := 0
	var company := {}
	var big := {}
	var run_big := {}
	var full := {}
	var run_full := {}
	var frames: Array = m.frames
	for j in range(0, frames.size(), step):
		var frame: Dictionary = trace.frames[frames[j]]
		var r: float = m.at[j]
		var near: Array = []
		for v: Dictionary in frame.vehicles:
			if not bool(v.off) and _counts(v) and float(v.s) >= r - MET_BEHIND and float(v.s) <= r + MET_AHEAD:
				near.append(v)
		var groups := clusters(plan, near)
		var worst: Array = []
		for g: Array in groups:
			largest = maxi(largest, g.size())
			for v: Dictionary in g:
				company[v.id] = bool(company.get(v.id, false)) or g.size() > 1
			if g.size() > CLUSTER_MAX and g.size() > worst.size():
				worst = g
		var t := float(frame.t)
		if worst.is_empty():
			run_big = {}
		else:
			if run_big.is_empty() or worst.size() > int(run_big.n):
				var since := t if run_big.is_empty() else float(run_big.t)
				run_big = {"n": worst.size(), "t": since, "s": _mid(worst), "ids": worst.map(func(v: Dictionary) -> String: return String(v.id))}
			run_big.lasting = t - float(run_big.t) + SAMPLE
			if float(run_big.lasting) > PASSING + 0.001 and (big.is_empty() or float(run_big.lasting) > float(big.lasting)):
				big = run_big.duplicate()
		var wall := _three_full(plan, near)
		if wall.is_empty():
			run_full = {}
		else:
			if run_full.is_empty():
				run_full = wall.duplicate()
				run_full.t = t
			run_full.lasting = t - float(run_full.t) + SAMPLE
			if float(run_full.lasting) > PASSING + 0.001 and (full.is_empty() or float(run_full.lasting) > float(full.lasting)):
				full = run_full.duplicate()
	var singles := 0
	for id: String in company:
		singles += 0 if bool(company[id]) else 1
	return {"largest": largest, "singles": singles, "big": big, "full": full}

static func _mid(group: Array) -> float:
	var s := 0.0
	for v: Dictionary in group:
		s += float(v.s)
	return s / maxf(group.size(), 1)

## The clusters among some vehicles of one frame: lists of vehicles. Two
## vehicles on one road whose bodies come within LINK m are in one cluster,
## and so are the vehicles of one cluster word (their flows' `cluster` key).
static func clusters(plan: LevelPlan, vehicles: Array) -> Array:
	var n := vehicles.size()
	var parent: Array[int] = []
	for i in n:
		parent.append(i)
	var link := LevelTuning.gap(LINK)
	var word := _cluster_keys(plan)
	for i in n:
		var a: Dictionary = vehicles[i]
		for j in range(i + 1, n):
			var b: Dictionary = vehicles[j]
			var joined := false
			var ka := String(word.get(String(a.flow), ""))
			if ka != "" and ka == String(word.get(String(b.flow), "")):
				joined = true
			elif road_of(a) == road_of(b) and _apart(a, b) <= link:
				joined = true
			if joined:
				var ra := _root(parent, i)
				var rb := _root(parent, j)
				if ra != rb:
					parent[rb] = ra
	var by_root := {}
	var order: Array[int] = []
	for i in n:
		var root := _root(parent, i)
		if not by_root.has(root):
			by_root[root] = []
			order.append(root)
		by_root[root].append(vehicles[i])
	var out: Array = []
	for root in order:
		out.append(by_root[root])
	return out

static func _root(parent: Array[int], i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i

## flow id -> the cluster word's id, for the flows that have one.
static func _cluster_keys(plan: LevelPlan) -> Dictionary:
	var out := {}
	for f: Dictionary in plan.flows:
		if String(f.get(LevelCluster.KEY, "")) != "":
			out[String(f.id)] = String(f[LevelCluster.KEY])
	return out

## Which road a trace vehicle is on: the main road, an upper road or a crossing.
static func road_of(v: Dictionary) -> String:
	if v.has(LevelCrossing.KEY):
		return "x:%s" % v[LevelCrossing.KEY]
	if v.has("up"):
		return "up:%s" % v.up
	return "main"

## Half a vehicle's extent along the main road and across it.
static func _halves(v: Dictionary) -> Vector2:
	var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
	if v.has(LevelCrossing.KEY):
		return Vector2(float(spec.width), float(spec.length)) * 0.5      # it lies across the main road
	return Vector2(float(spec.length), float(spec.width)) * 0.5

## The open road between two vehicles' bodies (0 when they overlap).
static func _apart(a: Dictionary, b: Dictionary) -> float:
	var ha := _halves(a)
	var hb := _halves(b)
	var along := maxf(absf(float(a.s) - float(b.s)) - ha.x - hb.x, 0.0)
	var across := maxf(absf(float(a.side) - float(b.side)) - ha.y - hb.y, 0.0)
	return Vector2(along, across).length()

## Three lanes of the main road side by side, each carrying traffic with no
## gap over LINK, over FULL_STRETCH m or more: {lanes, length, s} or {}.
static func _three_full(plan: LevelPlan, vehicles: Array) -> Dictionary:
	var lanes := plan.lanes
	if lanes < 3:
		return {}
	var link := LevelTuning.gap(LINK)
	var spans := {}
	for l in range(1, lanes + 1):
		var iv: Array = []
		for v: Dictionary in vehicles:
			if road_of(v) == "main" and plan.def.lane_at(float(v.side)) == l:
				var h := _halves(v).x
				iv.append(Vector2(float(v.s) - h, float(v.s) + h))
		iv.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x or (p.x == q.x and p.y < q.y))
		var merged: Array = []
		for p: Vector2 in iv:
			if not merged.is_empty() and p.x - (merged[-1] as Vector2).y <= link:
				merged[-1] = Vector2((merged[-1] as Vector2).x, maxf((merged[-1] as Vector2).y, p.y))
			else:
				merged.append(p)
		spans[l] = merged
	var need := LevelTuning.gap(FULL_STRETCH)
	var best := {}
	for l in range(1, lanes - 1):
		for a: Vector2 in spans[l]:
			for b: Vector2 in spans[l + 1]:
				var ab := Vector2(maxf(a.x, b.x), minf(a.y, b.y))
				if ab.y - ab.x < need:
					continue
				for c: Vector2 in spans[l + 2]:
					var abc := Vector2(maxf(ab.x, c.x), minf(ab.y, c.y))
					var length := abc.y - abc.x
					if length >= need and (best.is_empty() or length > float(best.length)):
						best = {"lanes": "%d-%d" % [l, l + 2], "length": length, "s": (abc.x + abc.y) * 0.5}
	return best

# ---- R2: how long a roof on the line can be stood on ----------------------------------------

## Each roof of the required line, from the moment the line lands on it: how
## long a rider can stand there and what ends it.
static func _holds(plan: LevelPlan, trace: LevelTrace, res: Dictionary, limit: float) -> Array:
	var out: Array = []
	var start := LevelRoutes.start_vehicle(plan, 0)
	var rides: Array = [{"id": start, "t": 0.0}]
	for tr: Dictionary in res.transfers:
		if trace.frame_at(float(tr.t)).by_id.has(String(tr.to)):
			rides.append({"id": String(tr.to), "t": float(tr.t) + float(tr.air)})
	var runner := LevelRoutes.safe()
	for ride: Dictionary in rides:
		var stood := stand(plan, trace, String(ride.id), float(ride.t), runner, limit)
		stood.id = ride.id
		stood.t = ride.t
		stood.ok = float(stood.stand) <= limit + 0.001
		out.append(stood)
	return out

## How long a rider who lands on vehicle `id` at plan time `t0` and never
## moves stays on it: {stand, ends, s}. The scan stops a little past `limit`.
static func stand(plan: LevelPlan, trace: LevelTrace, id: String, t0: float, runner: Dictionary, limit := INF) -> Dictionary:
	var first := trace.index_at(t0)
	var v0: Dictionary = trace.frames[first].by_id.get(id, {})
	var out := {"stand": 0.0, "ends": "", "s": float(v0.get("s", 0.0))}
	if v0.is_empty():
		out.ends = "not on the road then"
		return out
	if _leaves(plan, v0):
		out.stand = LevelHold.hold_time(plan) + LevelCatalog.LEAVE_SIGNAL
		out.ends = "it leaves after the hold time"
		# It may still end sooner: scan on below, up to then.
		limit = minf(limit, float(out.stand))
	var kind := String(v0.kind)
	for i in range(first, trace.frames.size()):
		var frame: Dictionary = trace.frames[i]
		var t := float(frame.t) - t0
		var v: Dictionary = frame.by_id.get(id, {})
		var why := ""
		if v.is_empty():
			why = LevelRoutes._why_gone(trace, id)
		elif bool(v.off):
			why = "it leaves the road"
		elif String(v.kind) != kind:
			why = "it shed its load"
		elif v.has(LevelSlide.SLIDING):
			why = "it slides wide"
		elif v.has(LevelHold.ROOF_UNTIL) and float(frame.t) >= float(v[LevelHold.ROOF_UNTIL]):
			why = "its roof goes (%s)" % String(v.get(LevelHold.ORDER, {}).get("why", "roof_until"))
		elif bool(v.wreck):
			why = "it is wrecked"
		else:
			var spec: Dictionary = LevelCatalog.VEHICLES[kind]
			var killer := LevelRoutes.killed_by(plan, frame, v, spec, runner)
			if killer != "":
				why = killer
			elif not v.has(LevelCrossing.KEY) and float(v.s) + LevelRoutes._front(spec) >= plan.finish_at:
				why = "it carries the rider through the finish"
		if why != "":
			if out.ends == "" or t < float(out.stand):
				out.stand = t
				out.ends = why
			return out
		if t > limit + 0.5:
			if out.ends == "":
				out.stand = t
				out.ends = "still standing %s s later%s" % [_n(t), " (parked)" if v.has("parked") else (" (a fixture)" if v.has("fixture") else "")]
			return out
	if out.ends == "":
		out.stand = trace.end_time() - t0
		out.ends = "still there when the plan ends"
	return out

## Does this vehicle leave after the hold time? Where the hold is on (a
## build3 level) every vehicle it takes does (LevelHold.holdable: a vehicle of
## a flow on the main or an upper road while it drives; not a parked one, a
## fixture, a wreck, one off the road, oncoming or cross traffic, a slider or
## one in the air), with or without the word.
static func _leaves(plan: LevelPlan, v: Dictionary) -> bool:
	return LevelHold.active(plan) and LevelHold.holdable(v)

# ---- R3: signals before sideways moves --------------------------------------------------------

## Every sideways move the level's flows make and every crossing, with the
## seconds of signal before it: [{id, what, warn, ok, fix, at}].
static func signals(plan: LevelPlan) -> Array:
	var out: Array = []
	for f: Dictionary in plan.flows:
		for b: Dictionary in f.get("behaviours", []):
			var type := String(b.type)
			var warn := -1.0
			var fix := ""
			if SIDEWAYS.has(type):
				var spec: Dictionary = LevelCatalog.BEHAVIOURS.get(type, {})
				var dflt: float = float((spec.get("optional", {}) as Dictionary).get("warn", 0.0))
				if type == LEAVES:
					dflt = LevelCatalog.LEAVE_SIGNAL
				warn = float(b.get("warn", dflt))
				var has_warn: bool = (spec.get("optional", {}) as Dictionary).has("warn") or (spec.get("required", []) as Array).has("warn")
				fix = "give .%s(...) a warn of %s or more" % [type, _n(SIGNAL_MIN)] if has_warn \
					else "use a move with a signal (lane_change, cut_in, swerve with warn) instead of %s" % type
			elif type == "take_exit":
				var speed := maxf(float(f.speed) + float((f.get("jitter", {}) as Dictionary).get("speed", 0.0)), 0.1)
				warn = float(b.get("signal", 200.0)) / speed
				fix = ".take_exit(\"%s\", %s) or more" % [b.exit, _n0(ceilf(SIGNAL_MIN * speed))]
			elif type == "merge":
				warn = LevelTaper.SIGNAL
				fix = "a merge signals %s s (LevelTaper.SIGNAL): keep merging traffic off the line or ask for a longer merge signal" % _n(LevelTaper.SIGNAL)
			else:
				continue
			var at: Variant = b.get("at", null)
			out.append({"id": String(f.id), "what": "flow '%s' %s%s" % [f.id, type, " at %s m" % _n0(at) if at != null else ""], "warn": warn / plan.pace,
				"ok": warn / plan.pace + 0.001 >= SIGNAL_MIN, "fix": fix, "at": at})
	for c: Dictionary in LevelCrossing.list(plan.def):
		var warn := float(c.get("warn", LevelCrossing.DEFAULT_WARN)) / plan.pace
		out.append({"id": String(c.id), "what": "crossing '%s' at %s m" % [c.id, _n0(c.at)], "warn": warn, "ok": warn + 0.001 >= SIGNAL_MIN,
			"fix": ".warn(%s) on the crossing" % _n(SIGNAL_MIN), "at": c.at})
	return out

# ---- R4: road shapes ---------------------------------------------------------------------------

## The road shapes a level has: {kind: what}.
static func shapes(def: LevelDef) -> Dictionary:
	var out := {}
	var r: Dictionary = def.data.road
	var tight: Array[String] = []
	var rises := 0
	for p: Dictionary in r.pieces:
		if p.has("arc") and float(p.get("radius", INF)) <= ARC_RADIUS:
			tight.append("%s m" % _n0(p.radius))
		if absf(float(p.get("rise", 0.0))) > 0.01:
			rises += 1
	if not tight.is_empty():
		out.arc = "bend of radius " + ", ".join(tight)
	if not (r.get("exits", []) as Array).is_empty():
		out.split = "%d exit%s" % [(r.exits as Array).size(), "" if (r.exits as Array).size() == 1 else "s"]
	var tapers := (def.data.hazards as Array).filter(func(h: Dictionary) -> bool: return String(h.type) == "lane_taper").size()
	if not (r.get("entries", []) as Array).is_empty() or tapers > 0:
		out.merge = "%d entr%s, %d taper%s" % [(r.get("entries", []) as Array).size(), "y" if (r.get("entries", []) as Array).size() == 1 else "ies", tapers, "" if tapers == 1 else "s"]
	if not LevelCrossing.list(def).is_empty():
		out.crossing = "%d crossing%s" % [LevelCrossing.list(def).size(), "" if LevelCrossing.list(def).size() == 1 else "s"]
	if not (r.get("gaps", []) as Array).is_empty():
		out.gap = "%d road end%s" % [(r.gaps as Array).size(), "" if (r.gaps as Array).size() == 1 else "s"]
	var lifts := (r.get("ramps", []) as Array).size() + (r.get("kickers", []) as Array).size()
	if lifts > 0 or rises > 0:
		out.ramp = "%d ramp%s or kicker%s, %d rising piece%s" % [lifts, "" if lifts == 1 else "s", "" if lifts == 1 else "s", rises, "" if rises == 1 else "s"]
	if not (r.get("upper", []) as Array).is_empty():
		out.upper = "upper road %s" % ", ".join((r.upper as Array).map(func(u: Dictionary) -> String: return String(u.id)))
	return out

const SHAPE_ORDER := ["arc", "split", "merge", "crossing", "gap", "ramp", "upper"]

static func _shape_list(found: Dictionary) -> Array:
	var out: Array = []
	for k: String in SHAPE_ORDER:
		if found.has(k):
			out.append(String(found[k]))
	return out

# ---- R5 and R6: the transfers of the line ---------------------------------------------------

## Each transfer of the line, measured: {t, s, from, to, air, needs, window,
## window_open (the scan hit WINDOW_SCAN), small, sideways, hard, why, open,
## between, leap}. `needs` is the double jump only when no single jump makes
## the transfer anywhere in its window.
static func _moments(plan: LevelPlan, trace: LevelTrace, res: Dictionary) -> Array:
	var out: Array = []
	var landed := 0.0
	var comps := {}
	for tr: Dictionary in res.transfers:
		var m := {"t": float(tr.t), "s": float(tr.s), "from": String(tr.from), "to": String(tr.to), "air": float(tr.air), "needs": String(tr.needs),
			"window": INF, "window_open": false, "small": false, "sideways": false, "open": 0.0, "between": false, "leap": false,
			"road_from": "", "road_to": "", "s_from": float(tr.s), "s_to": float(tr.s)}
		var i := trace.index_at(float(tr.t))
		var frame: Dictionary = trace.frames[i]
		var a: Dictionary = frame.by_id.get(m.from, {})
		var b: Dictionary = frame.by_id.get(m.to, {})
		if not a.is_empty() and not b.is_empty():
			m.road_from = road_of(a)
			m.road_to = road_of(b)
			m.s_from = float(a.s)
			m.s_to = float(b.s)
			var w := window(plan, trace, m.from, m.to, float(tr.t), landed)
			m.window = float(w.window)
			m.window_open = bool(w.open)
			if m.needs == "double jump" and bool(w.single):
				m.needs = "jump"        # the search took the double at its moment; a single jump makes it within the window
			var safe := LevelRoutes.safe()
			var reach := LevelReach.transfer(a, b, float(safe.speed), true, float(safe.margin), float(safe.edge), -1)
			if not bool(reach.ok):
				reach = LevelReach.transfer(a, b, LevelReach.run_speed(0), true, 1.0, 0.1, -1)
			if reach.has("to_top"):
				var top: Array = reach.to_top
				m.small = float(top[1]) - float(top[0]) <= SMALL_LENGTH + 0.001 or float(top[3]) <= SMALL_WIDTH + 0.001
			if reach.has("pa"):
				m.open = Vector2(float(reach.pb) - float(reach.pa), float(reach.lb) - float(reach.la)).length()
			m.sideways = _moves_sideways(trace, m.to, float(tr.t) + float(tr.air))
			if not comps.has(i):
				comps[i] = _component_of(plan, frame, float(a.s))
			var ci: Dictionary = comps[i]
			m.between = road_of(a) != road_of(b) or int(ci.get(m.from, -1)) != int(ci.get(m.to, -2))
			m.leap = bool(m.between) and float(m.open) + 0.001 >= LevelTuning.gap(OPEN_ROAD)
		var why: Array[String] = []
		if float(m.window) <= HARD_WINDOW + 0.001:
			why.append("a %s s window" % _n(m.window))
		if m.needs != "jump" and m.needs != "":
			why.append("needs the %s" % m.needs if m.needs.contains("jump") else "needs a %s" % m.needs)
		if bool(m.small):
			why.append("a small landing")
		if bool(m.sideways):
			why.append("lands on a roof moving sideways")
		m.hard = not why.is_empty()
		m.why = ", ".join(why)
		out.append(m)
		landed = float(tr.t) + float(tr.air)
	return out

## Cluster index of each vehicle near distance `s` in a frame: {id: index}.
static func _component_of(plan: LevelPlan, frame: Dictionary, s: float) -> Dictionary:
	var near: Array = []
	for v: Dictionary in frame.vehicles:
		if not bool(v.off) and _counts(v) and absf(float(v.s) - s) <= LevelRoutes.SEARCH_RANGE + 20.0:
			near.append(v)
	var out := {}
	var groups := clusters(plan, near)
	for g in groups.size():
		for v: Dictionary in groups[g]:
			out[String(v.id)] = g
	return out

## Does vehicle `id` move sideways around plan time t (SIDE_MOVE m within SIDE_TIME s either way)?
static func _moves_sideways(trace: LevelTrace, id: String, t: float) -> bool:
	var i := trace.index_at(t)
	var v: Dictionary = trace.frames[i].by_id.get(id, {})
	if v.is_empty():
		return false
	if v.has(LevelCrossing.KEY):
		return true
	var k := ceili(SIDE_TIME / trace.dt)
	for j in [i - k, i + k]:
		var o: Dictionary = trace.frames[clampi(j, 0, trace.frames.size() - 1)].by_id.get(id, {})
		if not o.is_empty() and absf(float(o.side) - float(v.side)) >= SIDE_MOVE:
			return true
	return false

## The timing window of a transfer from `from` to `to` that works at plan
## time t: the run of frames around t in which a Flow 0 runner using the whole
## jump makes it (as the route search checks a transfer: reach, hulls, beams,
## traffic in the way), not before `landed` (when the line came down on
## `from`). {window, open: true when the scan reached WINDOW_SCAN}.
static func window(plan: LevelPlan, trace: LevelTrace, from: String, to: String, t: float, landed := -INF) -> Dictionary:
	var i := trace.index_at(t)
	var scan := ceili(WINDOW_SCAN / trace.dt)
	var lo := i
	var hi := i
	var open := false
	var kicks := not LevelPanels.walls(plan).is_empty()
	var floor_i := trace.index_at(landed) if landed > -INF else 0
	while lo - 1 >= maxi(floor_i, i - scan) and _works(plan, trace.frames[lo - 1], from, to, kicks):
		lo -= 1
	while hi + 1 < trace.frames.size() and hi + 1 <= i + scan and _works(plan, trace.frames[hi + 1], from, to, kicks):
		hi += 1
	open = lo <= i - scan or hi >= i + scan
	# Does a single jump make it at some moment of the window? Then the double is not needed.
	var single := false
	for j in range(lo, hi + 1):
		if _works(plan, trace.frames[j], from, to, false, false):
			single = true
			break
	return {"window": float(hi - lo + 1) * trace.dt, "open": open, "single": single}

static func _works(plan: LevelPlan, frame: Dictionary, from: String, to: String, kicks: bool, allow_double := true) -> bool:
	var a: Dictionary = frame.by_id.get(from, {})
	var b: Dictionary = frame.by_id.get(to, {})
	if a.is_empty() or b.is_empty() or bool(a.off) or bool(b.off) or bool(b.wreck) or a.has(LevelSlide.SLIDING):
		return false
	var speed := LevelReach.run_speed(0)
	var w := LevelReach.transfer(a, b, speed, allow_double, 1.0, 0.1, -1)
	if not bool(w.ok) and kicks:
		w = LevelPanels.kick(plan, a, b, speed, 1.0, 0.1)
	if not bool(w.ok):
		return false
	if LevelRoutes._jump_meets_beam(plan, frame, a, b, w) != "" or LevelOncoming.flight_hit(frame, a, b, w) != "" or LevelCrossing.flight_hit(frame, a, b, w) != "":
		return false
	return not LevelSlide.flight_hit(plan, frame, a, b, w)

## The hard transfers on the line in time: {count, text, worst}. `worst` is the
## longest stretch over HARD_GAP_MAX s with none (start to the first, between
## two, the last to the finish), or {}.
static func _timeline(plan: LevelPlan, moments: Array, finish_t: float) -> Dictionary:
	var times: Array[float] = []
	var parts: Array[String] = []
	for m: Dictionary in moments:
		if bool(m.hard):
			if not times.is_empty() and float(m.t) - times[-1] < 1.0:
				continue        # the same moment: a hop straight after a hard one
			parts.append("%s s (%s)" % [_n(m.t), m.why])
			times.append(float(m.t))
	var worst := {}
	var prev := 0.0
	var prev_name := "the start"
	var marks: Array = times.duplicate()
	if finish_t >= 0.0:
		marks.append(finish_t)
	for k in marks.size():
		var t: float = marks[k]
		var name := "the finish" if k == times.size() else "the hard transfer at %s s" % _n(t)
		var gap := t - prev
		if gap > HARD_GAP_MAX + 0.001 and (worst.is_empty() or gap > float(worst.gap)):
			worst = {"gap": gap, "where": "from %s to %s" % [prev_name, name], "t": prev}
		prev = t
		prev_name = name
	return {"count": times.size(), "times": times, "text": "; ".join(parts) if not parts.is_empty() else "none", "worst": worst}

## The signature leap: a moment of kind "signature" within SIGNATURE_NEAR m of
## a hard transfer on the line.
static func _signature(def: LevelDef, moments: Array) -> Dictionary:
	var sigs: Array = (def.data.get("moments", []) as Array).filter(func(m: Dictionary) -> bool: return String(m.kind) == "signature")
	if sigs.is_empty():
		return {"ok": false, "text": "no b.moment(id, at, \"signature\", note). Fix: mark the level's signature leap, a hard transfer on the required line."}
	for sig: Dictionary in sigs:
		for m: Dictionary in moments:
			if bool(m.hard) and absf(float(m.s) - float(sig.at)) <= SIGNATURE_NEAR:
				return {"ok": true, "at": sig.at, "text": "'%s' at %s m is the hard transfer %s → %s at %s s (%s)." % [sig.id, _n0(sig.at), m.from, m.to, _n(m.t), m.why]}
	var sig: Dictionary = sigs[0]
	return {"ok": false, "at": sig.at, "text": "'%s' at %s m has no hard transfer of the required line within %s m. Fix: make the leap there hard (a window of %s s or less, a double jump, a small or sideways landing) and on the line, or move the moment to one that is." % [
		sig.id, _n0(sig.at), _n0(SIGNATURE_NEAR), _n(HARD_WINDOW)]}

# ---- text --------------------------------------------------------------------------------

## The report tool's text for one difficulty's facts.
static func text(fx: Dictionary) -> String:
	var lines: Array[String] = []
	var c: Dictionary = fx.count
	lines.append("== %s on %s (%s)" % [fx.level, fx.difficulty, "build3: the rules are hard" if bool(fx.hard) else "not build3: warnings only"])
	lines.append("Vehicles met: %d now, build 2 %s%s" % [int(c.met), str(int(c.build2)) if int(c.build2) >= 0 else "-", ", at most %d" % int(c.limit) if int(c.build2) >= 0 else " (new level)"])
	var cl: Dictionary = fx.clusters
	lines.append("Clusters: the largest %d; %d vehicles never have company%s%s" % [int(cl.largest), int(cl.singles),
		"; %d in one for %s s at %s s" % [int(cl.big.n), _n(cl.big.lasting), _n(cl.big.t)] if not (cl.big as Dictionary).is_empty() else "",
		"; lanes %s full over %s m for %s s at %s s" % [cl.full.lanes, _n0(cl.full.length), _n(cl.full.lasting), _n(cl.full.t)] if not (cl.full as Dictionary).is_empty() else ""])
	lines.append("Road shapes (%d): %s" % [(fx.shapes as Dictionary).size(), ", ".join(_shape_list(fx.shapes)) if not (fx.shapes as Dictionary).is_empty() else "none"])
	var sig_late := (fx.signals as Array).filter(func(s: Dictionary) -> bool: return not bool(s.ok))
	lines.append("Sideways moves: %d, %d signalled under %s s%s" % [(fx.signals as Array).size(), sig_late.size(), _n(SIGNAL_MIN),
		": " + ", ".join(sig_late.map(func(s: Dictionary) -> String: return "%s %s s" % [s.what, _n(s.warn)])) if not sig_late.is_empty() else ""])
	var line: Dictionary = fx.line
	if not bool(line.finished):
		lines.append("Required line: none (%s)" % line.end)
		return "\n".join(lines)
	lines.append("Required line (safe runner, Flow 0): finishes at %s s with %d transfers" % [_n(line.finish_t), (line.transfers as Array).size()])
	lines.append("  %7s %7s  %-24s %8s  %s" % ["t s", "at m", "transfer", "window", "hard because / leap"])
	var prev_hard := 0.0
	for m: Dictionary in line.transfers:
		var win := "-" if float(m.window) == INF else ("%s%s s" % [">" if bool(m.window_open) else "", _n(m.window)])
		var note: Array[String] = []
		if bool(m.hard):
			note.append("HARD +%s s: %s" % [_n(float(m.t) - prev_hard), m.why])
			prev_hard = float(m.t)
		if bool(m.leap):
			note.append("LEAP over %s m of open road" % _n(m.open))
		elif bool(m.between):
			note.append("between clusters, %s m" % _n(m.open))
		lines.append("  %7s %7s  %-24s %8s  %s" % [_n(m.t), _n0(m.s), "%s → %s" % [m.from, m.to], win, "; ".join(note)])
	var tl: Dictionary = fx.timeline
	lines.append("Hard moments: %d; %s" % [int(tl.count), "never more than %s s apart" % _n(HARD_GAP_MAX) if (tl.worst as Dictionary).is_empty() else "%s s with none %s" % [_n(tl.worst.gap), tl.worst.where]])
	lines.append("Signature: %s" % ("ok, " if bool(fx.signature.ok) else "MISSING, ") + String(fx.signature.text))
	lines.append("Leaps between clusters: %d (%d needed)" % [(fx.leaps as Array).size(), LEAPS_MIN])
	lines.append("Hold check (at most %s s on one roof):" % _n(fx.hold_limit))
	for h: Dictionary in fx.holds:
		lines.append("  %s %-18s from %s s: %s s, %s" % ["ok  " if bool(h.ok) else "LONG", h.id, _n(h.t), _n(h.stand), h.ends])
	if fx.has("routed_round"):
		var rr: Array = fx.routed_round
		lines.append("Standard's hard transfers the easy line routes round: %s" % ("none" if rr.is_empty() else ", ".join(rr.map(func(m: Dictionary) -> String: return "%s m" % _n0(m.s)))))
	return "\n".join(lines)

# ---- small helpers -------------------------------------------------------------------------

# ---- R7: length, checkpoints, a change of road -----------------------------------------------

## {first, need, t, hard, restarts: [{id, t, after_hard}], worst ({} or {gap, where, t}),
##  change ({} or {t, s, what}), met, budget}
static func _length(def: LevelDef, moments: Array, finish_t: float, met_count: int) -> Dictionary:
	var first := int(def.data.get("world", 0)) == 1 and int(def.data.get("index", 0)) == 1
	var hard_t: Array = []
	for m: Dictionary in moments:
		if bool(m.hard) and (hard_t.is_empty() or float(m.t) - float(hard_t[-1]) >= 1.0):
			hard_t.append(float(m.t))
	var restarts: Array = []
	var secs: Array = def.data.sections
	for k in range(1, secs.size()):
		var sec: Dictionary = secs[k]
		if bool(sec.get("easy_only", false)):
			continue
		var t := _line_time_at(moments, float(sec.at), finish_t)
		restarts.append({"id": String(sec.id), "t": t, "s": float(sec.at), "after_hard": hard_t.any(func(h: float) -> bool: return h < t)})
	var worst := {}
	var marks: Array = [{"t": 0.0, "name": "the start"}]
	for r: Dictionary in restarts:
		marks.append({"t": float(r.t), "name": "checkpoint '%s'" % r.id})
	marks.append({"t": finish_t, "name": "the finish"})
	for k in range(1, marks.size()):
		var gap := float(marks[k].t) - float(marks[k - 1].t)
		if gap > RESTART_MAX + 0.001 and (worst.is_empty() or gap > float(worst.gap)):
			worst = {"gap": gap, "where": "from %s to %s" % [marks[k - 1].name, marks[k].name], "t": float(marks[k - 1].t)}
	var change := {}
	var gaps: Array = (def.data.road.get("gaps", []) as Array)
	for m: Dictionary in moments:
		if String(m.road_from) != "" and String(m.road_from) != String(m.road_to):
			change = {"t": float(m.t), "s": float(m.s), "what": "%s to %s (%s to %s)" % [m.from, m.to, _road_name(m.road_from), _road_name(m.road_to)]}
			break
		var over := gaps.filter(func(g: Dictionary) -> bool: return float(m.s_from) < float(g.to) and float(m.s_to) > float(g.from) and (float(m.s_from) < float(g.from) or float(m.s_to) > float(g.to)))
		if not over.is_empty():
			change = {"t": float(m.t), "s": float(m.s), "what": "%s to %s over the road end '%s'" % [m.from, m.to, over[0].id]}
			break
	return {"first": first, "need": FIRST_LEVEL_MIN if first else LENGTH_MIN, "t": finish_t,
		"hard": hard_t.size(), "restarts": restarts, "worst": worst, "change": change, "met": met_count,
		"budget": int(floor(finish_t / VEHICLE_SECONDS)) + VEHICLE_SLACK}

## The line's time when it passes `s`: the first transfer at or past it (the finish when none is).
static func _line_time_at(moments: Array, s: float, finish_t: float) -> float:
	for m: Dictionary in moments:
		if float(m.s) >= s:
			return float(m.t)
	return finish_t

static func _road_name(r: String) -> String:
	if r == "main":
		return "the main road"
	if r.begins_with("x:"):
		return "crossing '%s'" % r.substr(2)
	if r.begins_with("up:"):
		return "upper road '%s'" % r.substr(3)
	return r

static func _length_findings(L: Dictionary) -> Array:
	var out: Array = []
	var add := func(ok: bool, text: String, t: Variant = null) -> void:
		out.append(_f(ok, text, null, t))
	var long_ok := float(L.t) + 0.001 >= float(L.need)
	add.call(long_ok, "R7 length: the line takes %s s on standard, at least %s s needed%s.%s" % [_n(L.t), _n0(L.need), " (the world's first level, which teaches)" if bool(L.first) else "",
		"" if long_ok else " Fix: add sections with new moments (a different obstacle kind or road shape in each); never slow the runner or stretch empty road."])
	var hard_ok := int(L.hard) >= HARD_MIN
	add.call(hard_ok, "R7 hard moments: %d on the line, at least %d needed.%s" % [int(L.hard), HARD_MIN, "" if hard_ok else " Fix: a hard moment every 10 to 15 s."])
	var cps: Array = L.restarts
	var after: Array = cps.filter(func(r: Dictionary) -> bool: return bool(r.after_hard))
	if cps.is_empty():
		add.call(false, "R7 checkpoint: the level has none. Fix: b.section(id).at(m) after a hard moment, so a death costs at most about %s s." % _n0(RESTART_MAX))
	elif after.is_empty():
		add.call(false, "R7 checkpoint: %s, but none after a hard moment of the line. Fix: put a checkpoint just after one." % ", ".join(cps.map(func(r: Dictionary) -> String: return "'%s' at %s s" % [r.id, _n(r.t)])), float(cps[0].t))
	else:
		add.call(true, "R7 checkpoint: %s." % ", ".join(cps.map(func(r: Dictionary) -> String: return "'%s' at %s s%s" % [r.id, _n(r.t), " after a hard moment" if bool(r.after_hard) else ""])))
	var worst: Dictionary = L.worst
	if not worst.is_empty():
		add.call(false, "R7 restarts: %s s of the line %s with no checkpoint, at most %s s. Fix: a checkpoint in that stretch." % [_n(worst.gap), worst.where, _n0(RESTART_MAX)], float(worst.t))
	var ch: Dictionary = L.change
	add.call(not ch.is_empty(), ("R7 change of road: %s at %s s." % [ch.what, _n(ch.t)]) if not ch.is_empty() else
		"R7 change of road: the line never leaves the main road. Fix: a road end with a leap to the next road, a crossing ridden to a second road, or an upper or lower road on the line.", ch.get("t", null))
	var budget_ok := int(L.met) <= int(L.budget)
	add.call(budget_ok, "R7 vehicles: %d met in %s s, at most %d (one per %s s, %d more).%s" % [int(L.met), _n(L.t), int(L.budget), _n0(VEHICLE_SECONDS), VEHICLE_SLACK, "" if budget_ok else " Fix: fewer vehicles, never full lanes."])
	return out

static func _f(ok: bool, text: String, at: Variant = null, t: Variant = null, ids: Array = []) -> Dictionary:
	return LevelValidator._f(ok, text, at, t, ids)

static func _ids(ids: Array) -> String:
	return ", ".join(ids.slice(0, 6)) + (" and %d more" % (ids.size() - 6) if ids.size() > 6 else "")

static func _n(x: Variant) -> String:
	return LevelValidator._n(x)

static func _n0(x: Variant) -> String:
	return LevelValidator._n0(x)
