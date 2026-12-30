## slide wide in the running game (LevelRun, physical bodies,
## LevelSlide's game side), on the slide fixture (fixtures/slide_bend.gd):
## the flatbed's body is warned and then told to slide_wide() once, each at
## the plan's time within 0.15 s, off rails from the signal on, with the
## level's hazard lights and the slide strip; it leaves over the outside edge
## within the vehicle's clear time and is never a wreck; the plan's vehicle is
## gone and the body falls and is freed; the other flows are untouched; a
## restart before the slide replays it the same way twice, one after it has
## no such vehicle; a runner left standing on it falls with it and the fall
## ends the attempt. Measures how far the plan's own slider (the live plan,
## no body) is from the body along the road when the body clears the edge.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/crossing/fixtures/slide_bend.gd")
const TICK := 1.0 / 120.0
const SLIDER := "outer#1"

var lab: Lab
var run: LevelRun

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT and Tuning.active().preset != "first", "played at the shipped preset (%s)" % Tuning.active().preset)
	var def: LevelDef = FIXTURE.make()
	lab = Lab.make(self)
	run = LevelRun.create(def)
	ok(run.problems.is_empty(), "the fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	await physics_frame
	var live := _live_times()
	var first := await _ride(0, "the level start", true)
	_report_main(first, live)
	var again := []
	for i in 2:
		again.append(await _ride(1, "the restart at 'before' (%d)" % (i + 1), false))
	if again.size() == 2 and not (again[0] as Dictionary).is_empty() and not (again[1] as Dictionary).is_empty():
		var a: Dictionary = again[0]
		var b: Dictionary = again[1]
		ok(a.signals == 1 and a.slides == 1 and absf(float(a.warned_t) - float(b.warned_t)) < 0.001 and absf(float(a.slid_t) - float(b.slid_t)) < 0.001
			and absf(float(a.slide_s) - float(b.slide_s)) < 0.01 and absf(float(a.clear_t) - float(b.clear_t)) < 0.02,
			"a restart before the slide replays signal and slide identically: warned %.2f/%.2f s, slid %.2f/%.2f s at %.3f/%.3f m, clear after %.3f/%.3f s" % [
				a.warned_t, b.warned_t, a.slid_t, b.slid_t, a.slide_s, b.slide_s, a.clear_t, b.clear_t])
		near(float(a.slid_t), float(first.plan_slide), 0.15, "and at the time the plan gives the slide")
	await _after()
	await _rider()
	lab.release_all()
	done()

## The plan's own times (the live plan, no bodies).
func _live_times() -> Dictionary:
	var out := {}
	for e: Dictionary in run.plan.live_trace().log:
		if String(e.id) == SLIDER and ["signal", "slide", "gone"].has(String(e.what)):
			out[String(e.what)] = float(e.t)
	return out

## Ride the inner flow's first flatbed from a section's start past the slide.
## Returns what was measured of the slider's body.
func _ride(section: int, where: String, watch_others: bool) -> Dictionary:
	var start := run.place(section)
	if start == null:
		ok(false, "%s: a start vehicle" % where)
		return {}
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	if section == 0:
		run.begin()
	var m := {"signals": 0, "slides": 0, "warned_t": NAN, "slid_t": NAN, "slide_s": NAN, "clear_t": NAN, "clear_s": NAN, "plan_signal": NAN,
		"plan_slide": NAN, "plan_gone": NAN, "rails_after_signal": 0, "wreck": false, "had_body_at_signal": false, "lights": false, "strip": false,
		"freed": NAN, "drop": 0.0, "in_bodies_after_gone": false, "worst_lane": 0.0, "worst_lane_id": "", "others_wrecked": [], "edge_s_plan": NAN}
	var body: Vehicle = null
	var seen := run.sim.log.size()
	var road := run.road
	var ticks := 0
	var last_s := 0.0
	while ticks < 120 * 40:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		for i in range(seen, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			if String(e.id) == SLIDER:
				match String(e.what):
					"signal": m.plan_signal = float(e.t); m.had_body_at_signal = run.body_of(SLIDER) != null
					"slide": m.plan_slide = float(e.t)
					"gone": m.plan_gone = float(e.t)
		seen = run.sim.log.size()
		var b := run.body_of(SLIDER)
		if b != null and b != body:
			body = b
			body.warned.connect(func(_v: Vehicle) -> void:
				m.signals = int(m.signals) + 1
				m.warned_t = run.sim.time)
			body.slid.connect(func(_v: Vehicle) -> void:
				m.slides = int(m.slides) + 1
				m.slid_t = run.sim.time
				m.slide_s = body.s)
		if body != null and is_instance_valid(body):
			last_s = body.s
			m.drop = road.path.point(body.s).y - body.global_position.y
			if not is_nan(float(m.warned_t)) and body.on_rails:
				m.rails_after_signal = int(m.rails_after_signal) + 1
			m.wreck = bool(m.wreck) or body.is_wreck
			m.lights = bool(m.lights) or body.find_child("HazardLights", false, false) != null
			m.strip = bool(m.strip) or body.find_child("SlideStrip", false, false) != null
			if not is_nan(float(m.slid_t)) and is_nan(float(m.clear_t)) and _all_out(body, road):
				m.clear_t = run.clock - float(m.slid_t)
				m.clear_s = body.s
				m.edge_s_plan = _live_s(run.clock)
			if not is_nan(float(m.plan_gone)) and run.bodies.values().has(body):
				m.in_bodies_after_gone = true
		elif m.has("drop") and is_nan(float(m.freed)):
			m.freed = run.clock
		if watch_others and ticks > 120:
			for vid: String in run.bodies:
				if vid.begins_with("outer"):
					continue
				var o := run.body_of(vid)
				if o == null:
					continue
				var lane := int(def_lane(vid))
				var err := absf(o.side - run.plan.lane_offset(float(lane)))
				if err > float(m.worst_lane):
					m.worst_lane = err
					m.worst_lane_id = "%s at %.0f m" % [vid, o.s]
				if o.is_wreck and not (m.others_wrecked as Array).has(vid):
					(m.others_wrecked as Array).append(vid)
		if not is_nan(float(m.freed)) or (not is_nan(float(m.plan_gone)) and run.clock > float(m.plan_gone) + 6.0):
			break
	m.last_s = last_s
	print("RIDE %s: %s" % [where, m])
	ok(int(m.signals) == 1 and int(m.slides) == 1, "%s: the slider's body is warned once and told to slide once (%d, %d)" % [where, m.signals, m.slides])
	return m

func def_lane(vid: String) -> int:
	return 2 if vid.begins_with("inner") else 1

## The whole hull outside the paved edge on the right (the slide's side).
func _all_out(v: Vehicle, road: Road) -> bool:
	var box := v.hull.aabb
	for x: float in [box.position.x, box.end.x]:
		for y: float in [box.position.y, box.end.y]:
			for z: float in [box.position.z, box.end.z]:
				var w := v.global_transform * Vector3(x, y, z)
				if road.side_at(w, road.track_s(w, v.s)) <= road.right_edge():
					return false
	return true

## The live plan's slider (no body) at plan time t, interpolated; NAN when it has none then.
func _live_s(t: float) -> float:
	var tr := run.plan.live_trace()
	var i := tr.index_at(t)
	var a: Dictionary = tr.frames[i].by_id.get(SLIDER, {})
	if a.is_empty():
		return NAN
	var ta := float(tr.frames[i].t)
	return float(a.s) + float(a.v) * (t - ta)

func _report_main(m: Dictionary, live: Dictionary) -> void:
	if m.is_empty():
		return
	near(float(m.warned_t), float(m.plan_signal), 0.15, "the body's warn() comes at the plan's signal")
	near(float(m.slid_t), float(m.plan_slide), 0.15, "its slide_wide() at the plan's slide time")
	near(float(m.plan_slide), float(live.get("slide", NAN)), 0.15, "which is the live plan's slide time too (%.2f s)" % float(live.get("slide", NAN)))
	ok(bool(m.had_body_at_signal), "it is a physical body from the signal on")
	ok(int(m.rails_after_signal) == 0, "never on rails from the signal on (%d ticks on rails)" % m.rails_after_signal)
	ok(bool(m.lights) and bool(m.strip), "it flashes the level's hazard lights and carries the slide strip")
	ok(not is_nan(float(m.clear_t)) and float(m.clear_t) <= Vehicle.SLIDE_CLEAR_TIME,
		"its whole hull is over the outside edge within the clear time (%.3f s; bound %.1f s)" % [m.clear_t, Vehicle.SLIDE_CLEAR_TIME])
	ok(not is_nan(float(m.clear_s)) and float(m.clear_s) - float(m.slide_s) <= Vehicle.SLIDE_TRAVEL,
		"and within the travel (%.1f m; bound %.0f m)" % [float(m.clear_s) - float(m.slide_s), Vehicle.SLIDE_TRAVEL])
	ok(not bool(m.wreck), "it is never a wreck")
	ok(not is_nan(float(m.plan_gone)) and absf(float(m.plan_gone) - float(m.plan_slide) - Vehicle.SLIDE_CLEAR_TIME) < 0.051 and not bool(m.in_bodies_after_gone),
		"the plan's vehicle is gone one clear time after the slide and the body is out of run.bodies")
	ok(not is_nan(float(m.freed)), "the body falls and is freed by the traffic (at %.1f s; it was %.1f m below the road last)" % [float(m.freed), float(m.drop)])
	ok((m.others_wrecked as Array).is_empty() and float(m.worst_lane) < 0.6,
		"the other flows are untouched: no wreck %s, lane error at most %.2f m (%s)" % [m.others_wrecked, m.worst_lane, m.worst_lane_id])
	var diff := float(m.clear_s) - float(m.edge_s_plan)
	print("PLAN_VS_BODY when the body clears the edge: body %.2f m, live plan %.2f m, body ahead by %.2f m" % [m.clear_s, m.edge_s_plan, diff])
	ok(not is_nan(diff) and absf(diff) < LevelSlide.SWEEP_MARGIN, "the plan's slider and the body are within %.0f m along the road when it clears the edge (%.2f m)" % [LevelSlide.SWEEP_MARGIN, diff])

## A restart after the slide: no such vehicle, in the plan or as a body.
func _after() -> void:
	var start := run.place(2)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	var seen := false
	for i in 240:
		await physics_frame
		run.tick(player, TICK)
		seen = seen or not run.sim.find(SLIDER).is_empty() or run.body_of(SLIDER) != null
		for n: Node in run.traffic.get_children():
			seen = seen or String(n.get_meta("plan_id", "")) == SLIDER
	ok(not seen, "a restart at 'after' (past the slide's time) shows no slider")

## A runner left standing on the flatbed when it slides: it carries them
## off the road and the fall below kill_depth ends the attempt.
func _rider() -> void:
	run.place(0)
	run.begin()
	var body := run.body_of(SLIDER)
	ok(body != null, "the slider has a body at the start")
	if body == null:
		return
	await physics_frame
	var stand := body.stand_point()
	var player := lab.spawn_player(body.global_transform * (stand + Vector3.UP * 0.01), 0.0, body.velocity_at(body.global_transform * stand))
	var slid := NAN
	var died := NAN
	var ticks := 0
	while player.alive and ticks < 120 * 30:
		await physics_frame
		player.kill_height = run.road.path.point(run.player_s).y - run.kill_depth
		run.tick(player, TICK)
		ticks += 1
		if is_nan(slid) and is_instance_valid(body) and body.sliding:
			slid = run.clock
	died = run.clock
	ok(not is_nan(slid) and not player.alive and died > slid,
		"a runner who stays on it slides off with it and dies in the fall %.1f s after the slide: '%s'" % [died - slid, player.death_reason])
