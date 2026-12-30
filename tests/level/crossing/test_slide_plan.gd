## slide wide, the plan side (LevelSlide). On a fixture with a
## 60 m radius bend in a three-lane road (fixtures/slide_bend.gd): the level
## word and its data (saved and loaded byte for byte, the data check), the
## plan's signal, slide and gone at the vehicle's own times, the trace's
## marks, a rider lost with it and a route that leaves in time, every
## finding of the validator on a broken variant and none on the good level,
## and the map (written to build/test/slide-map/ to look at). Plan only, at
## the shipped movement preset; counts plan steps.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/crossing/fixtures/slide_bend.gd")
const SLIDER := "outer#1"

func _initialize() -> void:
	var def: LevelDef = FIXTURE.make()
	ok(LevelBuilder.problems(def).is_empty(), "the slide fixture builds clean: %s" % [LevelBuilder.problems(def)])
	_data(def)
	var plan := LevelPlan.make(def)
	var times := _plan(plan)
	if not times.is_empty():
		_routes(plan, times)
		_restarts(plan, times)
	_findings(def)
	_map(def)
	done()

# ---- the word and the data ------------------------------------------------------------

func _data(def: LevelDef) -> void:
	var f := def.find("flows", "outer")
	var b: Dictionary = {}
	for x: Dictionary in f.behaviours:
		if String(x.type) == "slide_wide":
			b = x
	ok(not b.is_empty(), ".slide_wide() writes a behaviour of the flow")
	near(float(b.get("at", 0.0)), LevelTuning.along(FIXTURE.AT), 0.001, "`at` is scaled along the road")
	ok(is_equal_approx(float(b.get("warn", 0.0)), 2.0) and int(b.get("dir", 9)) == 0 and (b.get("only", []) as Array).map(func(n: Variant) -> int: return int(n)) == [1],
		"warn and dir are as written and .only() selects the second vehicle: %s" % [b])
	var text := def.to_json()
	var back := LevelDef.from_json(text)
	ok(back != null and back.to_json() == text, "a level with a slide saves to JSON and loads back byte for byte")
	ok(back.check().is_empty(), "and the loaded data checks clean: %s" % [back.check()])
	ok(LevelCatalog.BEHAVIOURS.has("slide_wide"), "the catalog lists the word")
	has_text(Array(FIXTURE.make("lane1").check()), "it would cross 2 lanes to the right edge", "a slide from a lane with two lanes outside it is refused")
	var bad := def.data.duplicate(true)
	for x: Dictionary in bad.flows[0].behaviours:
		x.dir = 2
	has_text(Array(LevelDef.from_data(bad).check()), "dir is -1 (left), 0", "a dir that is not -1, 0 or 1 is refused")
	bad = def.data.duplicate(true)
	bad.road.pieces = [{"straight": 1200.0}]
	has_text(Array(LevelDef.from_data(bad).check()), "the road is straight, so it has no outside", "dir 0 on a straight is refused")
	ok(FIXTURE.make("straight").check().is_empty(), "with dir given a slide on a straight passes the data check (the validator judges it)")

# ---- the plan --------------------------------------------------------------------------

## Returns {signal, slide, gone, slide_t, at} from the live plan.
func _plan(plan: LevelPlan) -> Dictionary:
	var live := plan.live_trace()
	var ev := {}
	for e: Dictionary in live.log:
		if String(e.id) == SLIDER and ["signal", "slide", "gone"].has(String(e.what)):
			ev[String(e.what)] = e
	ok(ev.has("signal") and ev.has("slide") and ev.has("gone"), "the slider is logged signal, slide and gone: %s" % [ev])
	if ev.size() < 3:
		return {}
	var others := 0
	for e: Dictionary in live.log:
		if String(e.id) != SLIDER and ["signal", "slide"].has(String(e.what)):
			others += 1
	ok(others == 0, "only the selected vehicle slides (%d other signals or slides)" % others)
	var at := LevelTuning.along(FIXTURE.AT)
	var slide_t := float(ev.signal.until)
	var t_sig := float(ev.signal.t)
	var t_sl := float(ev.slide.t)
	var t_gone := float(ev.gone.t)
	print("SLIDE signal %.2f s, slide_t %.3f s, slide %.2f s, gone %.2f s" % [t_sig, slide_t, t_sl, t_gone])
	ok(String(ev.signal.why) == "slides wide at %s" % LevelDef.tidy(str(snappedf(at, 0.1))), "the signal's reason names the place: %s" % ev.signal.why)
	ok(String(ev.gone.why) == "slid wide", "and gone says slid wide: %s" % ev.gone.why)
	near(slide_t - t_sig, 2.0, LevelPlan.DT + 0.001, "the signal comes warn seconds before the slide")
	near(t_sl, slide_t, LevelPlan.DT * 0.5 + 0.001, "the slide is logged at slide_t (the nearest plan step)")
	near(t_gone - t_sl, Vehicle.SLIDE_CLEAR_TIME, LevelPlan.DT * 0.5 + 0.001, "from the outer lane it is gone one clear time later (Vehicle.SLIDE_CLEAR_TIME)")
	# Where its front is at slide_t: at `at` (the time is worked out from its speed).
	var before: Dictionary = live.frame_at(t_sig - LevelPlan.DT).by_id.get(SLIDER, {})
	var at_sig: Dictionary = live.frame_at(t_sig).by_id.get(SLIDER, {})
	var v0 := float(before.v)
	var front_at_slide := float(before.s) + 7.0 + v0 * (slide_t - t_sig)
	near(front_at_slide, at, 0.05, "its front reaches `at` at slide_t at the speed it drove at the signal (%.1f m/s)" % v0)
	ok(not before.has("slide_t") and at_sig.has("slide_t") and is_equal_approx(float(at_sig.slide_t), slide_t), "the trace carries slide_t from the signal on")
	# During the slide: off, marked, outward at a steady rate, turned on the map; gone past the edge.
	var paved := 3.0 * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER
	var steady := true
	var off := true
	var prev := NAN
	var rate := NAN
	var last: Dictionary = {}
	var t := t_sl
	while t < t_gone - 0.001:
		var v: Dictionary = live.frame_at(t).by_id.get(SLIDER, {})
		if v.is_empty():
			break
		off = off and bool(v.off) and bool(v.get("sliding", false)) and float(v.get("turn", 0.0)) <= 0.0
		if not is_nan(prev):
			var d := float(v.side) - prev
			if is_nan(rate):
				rate = d
			steady = steady and absf(d - rate) < 0.001 and d > 0.0
		prev = float(v.side)
		last = v
		t += LevelPlan.DT
	ok(off, "while it slides it is off the road, marked sliding and drawn turned nose-in (to the left)")
	ok(steady, "it moves outward (to the right) at a steady rate (%.2f m per step)" % rate)
	var width := float(LevelCatalog.VEHICLES.flatbed.width)
	ok(float(last.side) + rate - width * 0.5 > paved - 0.01, "by the gone step its whole body is past the paved edge (%.2f m, edge %.2f m)" % [float(last.side) + rate - width * 0.5, paved])
	ok(not (live.frame_at(t_gone).by_id as Dictionary).has(SLIDER), "after that the plan has no such vehicle")
	# Nobody treats it as a leader: the van behind keeps its speed through the slide.
	var behind_v0 := float(live.frame_at(t_sl).by_id["outer#2"].v)
	var behind_v1 := float(live.frame_at(t_gone).by_id["outer#2"].v)
	ok(behind_v1 >= behind_v0 - 0.01, "the van behind it does not brake for the slider (%.2f to %.2f m/s)" % [behind_v0, behind_v1])
	# The other flows: nothing changes for them.
	var log_others := 0
	for e: Dictionary in live.log:
		if not String(e.id).begins_with("outer") and ["wreck", "overlap", "pileup", "caution"].has(String(e.what)):
			log_others += 1
	ok(log_others == 0, "lanes 1 and 2 drive through the bend untouched (no wreck, overlap or caution)")
	return {"signal": t_sig, "slide": t_sl, "gone": t_gone, "slide_t": slide_t, "at": at}

# ---- the routes ------------------------------------------------------------------------

func _routes(plan: LevelPlan, times: Dictionary) -> void:
	var live := plan.live_trace()
	var t0 := float(times.slide_t) - 3.0
	var idle := LevelRoutes.search(live, SLIDER, t0, LevelRoutes.idle(0))
	ok(not bool(idle.finished) and String(idle.end).contains("slid wide off the road"),
		"a rider who stays on it is lost when it slides: %s" % idle.end)
	var fast := LevelRoutes.search(live, SLIDER, t0, LevelRoutes.fast(0))
	var first: Dictionary = (fast.transfers as Array)[0] if not (fast.transfers as Array).is_empty() else {}
	ok(bool(fast.finished), "a route that leaves it in time is found: %s" % [fast.get("end", "")])
	ok(not first.is_empty() and String(first.from) == SLIDER and float(first.t) + float(first.air) < float(times.slide_t),
		"its first jump leaves the slider and lands before slide_t: %s" % [first])
	# No route lands on it at or after slide_t: searched from every vehicle beside it.
	var late := 0
	for id: String in ["inner#0", "inner#1", "inner#2", "outer#0", "outer#2", "left#0"]:
		var r := LevelRoutes.search(live, id, maxf(float(times.signal) - 2.0, 0.0), LevelRoutes.fast(4))
		for tr: Dictionary in r.transfers:
			if String(tr.to) == SLIDER and float(tr.t) + float(tr.air) >= float(times.slide_t):
				late += 1
	ok(late == 0, "no route found lands on the slider at or after slide_t")
	var b := {"slide_t": 10.0}
	ok(LevelSlide.late_landing(b, 9.5, 0.5) and LevelSlide.late_landing(b, 9.7, 0.4) and not LevelSlide.late_landing(b, 9.4, 0.5)
		and not LevelSlide.late_landing({}, 50.0, 1.0), "late_landing: a landing at or after slide_t is refused, one before is not")
	# A flight inside the swept area while it sweeps is refused; one in lane 1 is not.
	var o := {"id": "o", "kind": "flatbed", "s": 400.0, "v": 20.0, "side": plan.lane_offset(3.0), "slide_t": 10.2, "slide_dir": 1.0}
	var frame := {"t": 10.0, "vehicles": [o]}
	var w := {"air": 0.6, "from_top": [-7.0, 4.0], "to_top": [-7.0, 4.0]}
	var into := LevelSlide.flight_hit(plan, frame, {"s": 395.0, "side": plan.lane_offset(2.0)}, {"s": 405.0, "v": 20.0, "side": plan.lane_offset(3.0)}, w)
	var clear := LevelSlide.flight_hit(plan, frame, {"s": 395.0, "side": plan.lane_offset(1.0)}, {"s": 405.0, "v": 20.0, "side": plan.lane_offset(1.0)}, w)
	var before := LevelSlide.flight_hit(plan, {"t": 8.0, "vehicles": [o]}, {"s": 355.0, "side": plan.lane_offset(2.0)}, {"s": 365.0, "v": 20.0, "side": plan.lane_offset(3.0)}, w)
	ok(into and not clear and not before, "flight_hit: a jump landing in the slider's lane while it sweeps is refused (%s); one in lane 1 (%s) or one over before the slide (%s) is not" % [into, clear, before])

func _restarts(plan: LevelPlan, times: Dictionary) -> void:
	var before := plan.restart_trace(1)
	var after := plan.restart_trace(2)
	var slid_before := false
	for e: Dictionary in before.log:
		if String(e.id) == SLIDER and String(e.what) == "slide":
			slid_before = absf(float(e.t) - float(times.slide)) < 0.001
	ok(slid_before, "a restart before the slide replays it at the same plan time")
	var there := false
	for frame: Dictionary in after.frames:
		there = there or (frame.by_id as Dictionary).has(SLIDER)
	ok(not there, "a restart after the slide's time has no such vehicle")

# ---- the validator ---------------------------------------------------------------------

func _traces(plan: LevelPlan) -> Array:
	var traces: Array = [["the live plan", plan.live_trace()]]
	for i in plan.checkpoints:
		if i > 0:
			traces.append(["the restart at '%s'" % plan.sections[i].id, plan.restart_trace(i)])
	return traces

func _fails(def: LevelDef) -> Array:
	var plan := LevelPlan.make(def)
	var out: Array = []
	for f: Dictionary in LevelSlide.findings(plan, _traces(plan)):
		if not bool(f.ok):
			out.append(String(f.text))
	return out

func _findings(def: LevelDef) -> void:
	var good := _fails(def)
	ok(good.is_empty(), "the good level has no slide finding: %s" % [good])
	var plan := LevelPlan.make(def)
	var all := LevelSlide.findings(plan, _traces(plan))
	var texts: Array = all.map(func(f: Dictionary) -> String: return String(f.text))
	has_text(texts, "Flow 'outer' slides wide at", "the good level's slide is described")
	has_text(texts, "swept area is empty", "and its swept area is said to be empty")
	for pair: Array in [
		["tailgate", "is in its swept area", "a vehicle close behind it in its lane"],
		["exit", "exit 'ex_r'", "an exit lane on the slide's side"],
		["straight", "where the road is straight", "a slide on a straight"],
		["wide", "radius or tighter", "a slide on an arc wider than 150 m"],
		["tight", "tighter than 45 m", "a slide on an arc tighter than 45 m"],
		["warn", "only 0.8 s of signal", "a signal under 1.0 s"],
		["fast", "the slide's bounds hold up to 27.5 m/s", "a flow faster than 27.5 m/s"],
		["finish", "before the finish", "a slide within 60 m of the finish"]]:
		var bad := FIXTURE.make(String(pair[0]))
		ok(LevelBuilder.problems(bad).is_empty(), "the '%s' variant builds: %s" % [pair[0], LevelBuilder.problems(bad)])
		has_text(_fails(bad), String(pair[1]), "a finding fires on %s" % pair[2])
	# The finding reaches the validator's report (its traffic rule).
	var report := LevelValidator.validate(def, ["standard"])
	var seen := false
	for r: Dictionary in report.difficulties.standard.rules:
		for f: Dictionary in r.findings:
			seen = seen or String(f.text).contains("swept area is empty")
	ok(seen, "the validator's report carries the slide's findings")

# ---- the map --------------------------------------------------------------------------

func _map(def: LevelDef) -> void:
	var map := LevelMap.draw(def)
	var svg := map.to_svg()
	ok(map.no_traffic == "", "the fixture's traffic is drawn")
	ok(svg.contains('id="slide-outer-%d"' % roundi(LevelTuning.along(FIXTURE.AT))), "the slide is marked on the straightened road")
	var mo := {}
	for m: Dictionary in map.moments:
		for title: String in m.titles:
			if title.begins_with(SLIDER):
				mo = m
	ok(not mo.is_empty(), "a moment shows the slide: %s" % [map.moments.map(func(m: Dictionary) -> String: return "%s %s" % [m.t, m.titles])])
	if not mo.is_empty():
		ok(svg.contains('id="snapshot-%d-vehicle-outer-1"' % int(mo.number)), "and the sliding flatbed is drawn in it")
	ok(map._flow_words(def.find("flows", "outer")).contains("slides wide at"), "the flow's description says it slides wide: %s" % map._flow_words(def.find("flows", "outer")))
	ok(LevelMap.draw(LevelDef.from_json(def.to_json())).to_svg() == svg, "the same map from the level's JSON")
	var out := ProjectSettings.globalize_path("res://build/test/slide-map")
	var written := map.save(out)
	ok(written.size() >= 1, "the map is written: %s" % [written])
