## Level 1-3 "Spill" and the incident kit it brought (LevelIncidents and the
## hazards load_spill, traffic_stop, runaway; parked flows): on the plan, and
## in the running game with real vehicles. A load is shed after its warning
## and the drivers behind go round it (or stop, when they cannot); the brake
## wave stops two lanes at the wall without a collision and they stay stopped;
## the runaway rams the last two of L3's queue and throws a runner standing
## there; the parked van at the wall is the step up. Reads state only and
## steps physics ticks; no clock.
extends "res://tests/level/check.gd"

const LEVEL := "res://tests/level/fixtures/spill_build2.gd"
const TICK := 1.0 / 120.0
const WALL := 720.0
const SPILLS := ["spill_t", "spill_a", "spill_b"]

var lab: Lab
var run: LevelRun
var hz: LevelHazards
var player: Player
var struck_log: Array = []

func _initialize() -> void:
	await process_frame
	_plan()
	_plan_stop()
	for preset: String in Tuning.PRESETS:
		Tuning.pin(Tuning.of(preset))
		_restart(preset)
	Tuning.pin(Tuning.of("first"))
	lab = Lab.make(self)
	await _game_spill()
	await _game_wave()
	await _game_thrown()
	await _game_step()
	lab.release_all()
	done()

# ---- the plan ----------------------------------------------------------------------------

func _plan() -> void:
	var def := LevelBuilder.from_script(LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "Spill loads: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var live := plan.live_trace()
	var events := {}
	var by_what := {}
	for e: Dictionary in live.log:
		if String(e.what) == "event":
			events[String(e.id)] = float(e.t)
		if not by_what.has(String(e.what)):
			by_what[String(e.what)] = []
		(by_what[String(e.what)] as Array).append(e)
	ok(not by_what.has("overlap") and not by_what.has("pileup"), "nothing on the plan drives into anything: %s" % [(by_what.get("overlap", []) as Array).slice(0, 3) + (by_what.get("pileup", []) as Array).slice(0, 3)])

	# The three loads.
	for hid: String in SPILLS:
		var fired := float(events.get("e_" + hid, -1.0))
		var warn := _entry(by_what.get("warn", []), "(%s)" % hid)
		var spill := _entry(by_what.get("spill", []), "(%s)" % hid)
		ok(fired > 0.0 and not warn.is_empty() and is_equal_approx(float(warn.t), fired), "%s: its event starts one truck's hazard lights (%s at %.1f s)" % [hid, warn.get("id", "none"), fired])
		var then: Dictionary = live.frame_at(fired)
		var truck: Dictionary = then.by_id.get(warn.get("id", ""), {})
		var runner := plan.ref_s(fired)
		var rear := float(truck.get("s", 0.0)) - 7.0
		ok(String(truck.get("kind", "")) == "flatbed_crates" and int(truck.get("lane", 0)) == 2, "%s: it is a loaded flatbed in L2" % hid)
		ok(rear >= runner + 25.0 - 0.5 and rear <= runner + 82.0 + 0.5, "%s: its rear is 25 to 82 m ahead of the runner (%.1f m)" % [hid, rear - runner])
		var nearer := 0
		for v: Dictionary in then.vehicles:
			if String(v.kind) == "flatbed_crates" and int(v.lane) == 2 and not bool(v.off) and float(v.s) - 7.0 >= runner + 25.0 and float(v.s) < float(truck.get("s", 0.0)) - 0.1:
				nearer += 1
		ok(nearer == 0, "%s: and no loaded flatbed in range is nearer" % hid)
		near(float(spill.get("t", 0.0)) - fired, 2.5, 0.11, "%s: the load goes 2.5 s after the lights come on" % hid)
		ok(String(spill.get("id", "")) == String(warn.get("id", "?")), "%s: from the same truck" % hid)
		var after: Dictionary = live.frame_at(float(spill.get("t", 0.0)) + 0.2)
		ok(String((after.by_id.get(warn.get("id", ""), {}) as Dictionary).get("kind", "")) == "flatbed", "%s: the truck drives on as an empty flatbed" % hid)
		var round_it := _entries(by_what.get("swerve", []), "load of %s" % hid)
		var back := _entries(by_what.get("back", []), "load of %s" % hid)
		ok(round_it.size() >= 2, "%s: the drivers behind go round it through L3 (%d)" % [hid, round_it.size()])
		if hid != "spill_b":
			ok(back.size() == round_it.size(), "%s: and every one comes back to L2 past the load (%d of %d)" % [hid, back.size(), round_it.size()])
		else:
			# The last load goes near the queue: those with no room to come back stand in L3, unharmed.
			var end: Dictionary = live.frame_at(50.0)
			var unharmed := true
			for e: Dictionary in round_it:
				var v: Dictionary = end.by_id.get(e.id, {})
				unharmed = unharmed and not bool(v.get("wreck", true)) and (int(v.lane) == 2 or float(v.v) < 0.2)
			ok(back.size() >= 3 and unharmed, "%s: %d come back to L2, the rest stand in L3 behind the wrecks, unharmed" % [hid, back.size()])
	ok(not by_what.has("no_spill"), "every spill found a truck")

	# The wave: L1 and L2 stand at the wall, with room, and stay.
	var at_rest: Dictionary = live.frame_at(34.0)
	var later: Dictionary = live.frame_at(50.0)
	for lane: int in [1, 2]:
		var queue := _lane(at_rest, lane, WALL - 120.0, WALL)
		var front: Dictionary = queue[0] if not queue.is_empty() else {}
		var front_end := float(front.get("s", 0.0)) + _half(front)
		ok(queue.size() >= 8, "L%d: a queue stands in the last 120 m before the wall (%d vehicles)" % [lane, queue.size()])
		ok(front_end <= WALL - 1.0 and front_end >= WALL - 3.5, "L%d: its first driver stops just short of the wall (%.2f m before it)" % [lane, WALL - front_end])
		var all_still := true
		var least := INF
		var stays := true
		for i in queue.size():
			var v: Dictionary = queue[i]
			all_still = all_still and float(v.v) < 0.2 and not bool(v.wreck) and v.has("queued")
			if i > 0:
				least = minf(least, float(queue[i - 1].s) - _half(queue[i - 1]) - float(v.s) - _half(v))
			var then: Dictionary = later.by_id.get(v.id, {})
			stays = stays and absf(float(then.get("s", -1.0)) - float(v.s)) < 0.3 and not bool(then.get("wreck", true))
		ok(all_still, "L%d: every one of them is stopped and none is a wreck" % lane)
		ok(least >= 2.0, "L%d: with room between them (smallest gap %.2f m)" % [lane, least])
		ok(stays, "L%d: and 16 s later they stand where they stopped" % lane)
	ok(_entries(by_what.get("queue", []), "bw1").size() == 1, "the brake wave is logged once")

	# The runaway and the step.
	var horn := _entry(by_what.get("horn", []), "pu1")
	var shunt := _entry(by_what.get("shunt", []), "pu1")
	ok(String(horn.get("id", "")) == "runaway#0" and String(shunt.get("id", "")) == "runaway#0", "the runaway sounds its horn and then hits: %s" % [shunt.get("why", "nothing")])
	near(float(shunt.get("t", 0.0)) - float(horn.get("t", 0.0)), 3.0, 0.6, "the impact comes 3 s after the horn starts")
	var wrecked: Array = []
	for e: Dictionary in by_what.get("wreck", []):
		wrecked.append(String(e.id))
	wrecked.sort()
	ok(wrecked == ["l3#1", "l3#2", "runaway#0"], "it wrecks itself and the last two of L3's queue, nothing else on the level: %s" % [wrecked])
	var first: Dictionary = live.frames[0]
	var step0: Dictionary = first.by_id.get("step#0", {})
	var step1: Dictionary = later.by_id.get("step#0", {})
	near(float(step0.get("s", 0.0)) + 3.5, WALL - 0.3, 0.01, "the step van stands with its front 0.3 m before the wall")
	ok(step0.has("parked") and is_equal_approx(float(step1.get("s", 0.0)), float(step0.get("s", -1.0))) and not bool(step1.get("wreck", true)), "and stands there untouched after the shunt")
	var l3_front: Dictionary = later.by_id.get("l3#0", {})
	ok(not bool(l3_front.get("wreck", true)) and float(l3_front.get("v", 1.0)) < 0.1 \
		and float(step1.get("s", 0.0)) - 3.5 - float(l3_front.get("s", 0.0)) - _half(l3_front) >= 2.0, "the front of L3's queue stands behind it, untouched")

	# Beyond the wall: the convoy waits for the runner, the crash site never moves.
	var go := _entry(by_what.get("release", []), "driving")
	ok(String(go.get("id", "")) == "beyond_l1" and is_equal_approx(float(go.get("t", -1.0)), float(events.get("e_beyond", -2.0))), "the convoy beyond the wall is set driving when the runner is over it (%.1f s)" % float(go.get("t", -1.0)))
	var before: Dictionary = live.frame_at(float(go.get("t", 0.0)) - 0.2)
	var driving: Dictionary = live.frame_at(float(go.get("t", 0.0)) + 6.0)
	var stood := true
	var moved := true
	var site_still := true
	for v: Dictionary in before.vehicles:
		if String(v.flow) == "beyond_l1":
			stood = stood and float(v.v) == 0.0
			moved = moved and float((driving.by_id[v.id] as Dictionary).v) > 10.0
		if String(v.flow) == "site":
			site_still = site_still and float(v.v) == 0.0 and float((later.by_id[v.id] as Dictionary).v) == 0.0
	ok(stood and moved, "it stands until then and drives 6 s later")
	ok(site_still, "the crash site's vehicles stand for the whole level")

## The restart at cp_brake, at every movement preset: the start van is whole
## for the first seconds, whatever the traffic around it was doing. The
## vans of its lane swerve round the shed loads and come back; at a faster
## preset one of them is on its way back into the lane, beside the start van,
## at the restart's moment (found at "fastest": it came down on the van half a
## second in). The restart formation leaves out what is on its way into the
## start vehicle's lane as it does what is in it (LevelSim.formation).
func _restart(preset: String) -> void:
	var def := LevelBuilder.from_script(LEVEL)
	var plan := LevelPlan.make(def, "standard")
	var cp := -1
	for i in plan.sections.size():
		if String(plan.sections[i].id) == "cp_brake":
			cp = i
	ok(cp > 0, "%s: Spill has its checkpoint cp_brake" % preset)
	if cp <= 0:
		return
	var tr := plan.restart_trace(cp)
	var start := LevelRoutes.start_vehicle(plan, cp)
	var t0 := float(plan.sections[cp].time)
	var after: Dictionary = tr.frame_at(t0 + 3.0).by_id.get(start, {})
	var crashes: Array = []
	for e: Dictionary in tr.log:
		if ["overlap", "pileup"].has(String(e.what)) and float(e.t) < t0 + 3.0:
			crashes.append("%s %s at %.1f s" % [e.id, e.why, float(e.t)])
	ok(not after.is_empty() and not bool(after.wreck) and crashes.is_empty(),
		"%s: 3 s after a restart at cp_brake the start van drives on, whole, and nothing has run into anything: %s" % [preset, crashes])
	var beside: Array = []
	var first: Dictionary = tr.frames[0]
	var sv: Dictionary = first.by_id.get(start, {})
	for v: Dictionary in first.vehicles:
		if String(v.id) != start and not sv.is_empty() and int(v.lane) == int(sv.lane) and not bool(v.off) \
				and absf(float(v.s) - float(sv.s)) < 4.0 + 0.5 * (float(LevelCatalog.VEHICLES[String(v.kind)].length) + float(LevelCatalog.VEHICLES[String(sv.kind)].length)):
			beside.append("%s (%.1f m along, %.1f m across)" % [v.id, float(v.s) - float(sv.s), float(v.side) - float(sv.side)])
	ok(beside.is_empty(), "%s: no vehicle that drives in its lane, or is on its way into it, is within 4 m of it as the restart begins: %s" % [preset, beside])

## A lane with no way round: the drivers behind the load stop short of it.
func _plan_stop() -> void:
	var def := LevelBuilder.from_script("res://tests/level/fixtures/spill_stop.gd")
	ok(LevelBuilder.problems(def).is_empty(), "the fixture loads: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var live := plan.live_trace()
	var spill := {}
	var bad: Array = []
	var no_spill := 0
	var release_t := -1.0
	for e: Dictionary in live.log:
		match String(e.what):
			"spill":
				spill = e
			"swerve", "overlap", "pileup", "wreck":
				bad.append(e)
			"no_spill":
				no_spill += 1
			"release":
				release_t = float(e.t)
	ok(not spill.is_empty() and bad.is_empty(), "with no lane to go to, a load is shed and nobody swerves, wrecks or collides: %s" % [bad.slice(0, 3)])
	ok(no_spill == 1, "a spill fired where no loaded truck is in range sheds nothing and says so")
	var shed: Dictionary = live.frame_at(float(spill.get("t", 0.0)))
	var rear := float((shed.by_id.get(spill.get("id", ""), {}) as Dictionary).get("s", 0.0)) - 7.0
	var later: Dictionary = live.frame_at(float(spill.get("t", 0.0)) + 14.0)
	var queue := _lane(later, 1, rear - 90.0, rear)
	var front_end := (float(queue[0].s) + _half(queue[0])) if not queue.is_empty() else INF
	ok(queue.size() >= 4 and front_end <= rear - 2.0 - 1.0 and front_end >= rear - 2.0 - 6.0, "the first driver behind stops short of the load (%.1f m before the truck's place when it went)" % (rear - front_end))
	var still := true
	for v: Dictionary in queue:
		still = still and float(v.v) < 0.2 and not bool(v.wreck)
	ok(still, "and the %d behind it stand in a queue" % queue.size())
	var truck_later: Dictionary = later.by_id.get(spill.get("id", ""), {})
	ok(float(truck_later.get("v", 0.0)) > 18.0 and String(truck_later.get("kind", "")) == "flatbed", "the truck itself drives on, empty")
	# The parked flow.
	near(release_t, 6.0, 0.11, "an event releases the parked flow")
	var parked: Dictionary = live.frame_at(5.0)
	var freed: Dictionary = live.frame_at(14.0)
	var was_still := true
	var drives := true
	var n := 0
	for v: Dictionary in parked.vehicles:
		if String(v.flow) == "lot":
			n += 1
			was_still = was_still and float(v.v) == 0.0 and v.has("parked")
			drives = drives and float((freed.by_id[v.id] as Dictionary).v) > 15.0
	ok(n >= 3 and was_still and drives, "its %d vehicles stand until then and drive at their speed after" % n)
	var wrong := LevelBuilder.from_script("res://tests/level/fixtures/spill_stop.gd")
	for e: Dictionary in wrong.data.events:
		for a: Dictionary in e.actions:
			if String(a.type) == "release":
				a.flow = "vans"
	has_text(wrong.check(), "parked", "releasing a flow that is not parked is a problem in the level")

# ---- the running game --------------------------------------------------------------------

## From the start, riding the start van: the first load goes off a real truck.
func _game_spill() -> void:
	_open()
	var start := run.place(0)
	_stand_on(start)
	run.begin()
	var guard := 0
	while not (run.sim.hazard_switch("spill_t") as Dictionary).has("truck") and guard < 1200:
		await _ticks(1)
		guard += 1
	var st: Dictionary = run.sim.hazard_switch("spill_t")
	var truck := run.body_of(String(st.get("truck", "")))
	ok(truck != null and not truck.cargo_shapes.is_empty(), "the truck picked is a real one with its crates strapped on (%s)" % st.get("truck", "none"))
	if truck == null:
		return
	await _ticks(4)
	ok(truck.get_node_or_null("HazardLights") != null, "it shows its hazard lights through the warning")
	ok((hz.hazard("spill_t") as Hazard).warning or (hz.hazard("spill_t") as Hazard).state == "warn", "and the spill is in its warning state")
	var loaded := truck.cargo_shapes.size()
	var reached_l3 := 0.0
	var l3 := run.def.lane_offset(3.0)
	guard = 0
	while (st.get("zones", []) as Array).is_empty() and guard < 600:
		await _ticks(1)
		guard += 1
	near(float(guard) * TICK, 2.5, 0.25, "the load goes 2.5 s after the lights come on")
	await _ticks(3)
	var spill := hz.hazard("spill_t")
	var crates: Array = spill.get("crates")
	ok(truck.cargo_shapes.is_empty() and crates.size() == loaded and loaded >= 4, "its %d crates come loose" % loaded)
	ok(truck.get_node_or_null("HazardLights") == null and not truck.has_meta("doomed"), "and its lights go out: it drives on")
	var zone: Dictionary = (st.zones as Array)[0]
	# Six seconds: the crates come to rest, the traffic behind goes round.
	for i in 720:
		await _ticks(1)
		for pv: Dictionary in run.sim.vehicles:
			if pv.has("swerved") and pv.has("held"):
				var b := run.body_of(String(pv.id))
				if b != null:
					reached_l3 = maxf(reached_l3, 1.0 - absf(run.place_of(b).y - l3) / 3.6)
	var behind := 0
	var in_lane := 0
	var resting := 0
	var span := Vector2(INF, -INF)
	var l2 := run.def.lane_offset(2.0)
	for c: RigidBody3D in crates:
		var s := run.road.path.nearest_s(c.global_position)
		var side := (c.global_position - run.road.path.point(s)).dot(run.road.path.right(s))
		span = Vector2(minf(span.x, s), maxf(span.y, s))
		if s < truck.s - truck.half_length:
			behind += 1
		if absf(side - l2) <= 2.4:
			in_lane += 1
		if c.linear_velocity.length() < 0.5 and c.global_position.y - run.road.path.point(s).y < 2.2:
			resting += 1
		else:
			print("NOTE spill: a crate at %.1f m moves at %.2f m/s, %.2f m above the road" % [s, c.linear_velocity.length(), c.global_position.y - run.road.path.point(s).y])
	print("NOTE spill: %d crates lie from %.1f to %.1f m (the plan's zone is %.1f to %.1f m), %d in L2" % [crates.size(), span.x, span.y, float(zone.from), float(zone.to), in_lane])
	ok(behind == crates.size(), "every crate is off the truck and behind it")
	ok(resting == crates.size(), "they have come to rest on the road")
	ok(in_lane >= crates.size() - 1, "in the truck's lane (%d of %d within L2)" % [in_lane, crates.size()])
	ok(span.x >= float(zone.from) - 3.0 and span.y <= float(zone.to) + 3.0, "inside the stretch the plan keeps its traffic out of")
	ok(reached_l3 > 0.75, "the drivers behind really go round through L3")
	var wrecks: Array = []
	for id: String in run.bodies:
		if (run.bodies[id] as Vehicle).is_wreck:
			wrecks.append(id)
	ok(wrecks.is_empty(), "no vehicle is wrecked by the spill: %s" % [wrecks])
	ok(player.alive and player.on_ground and player.ground == start, "a runner who does nothing rides the start van round the load")
	# A restart puts the crates back on the truck.
	run.place(0)
	ok((spill.get("crates") as Array).is_empty() and (run.sim.hazard_switch("spill_t").get("zones", []) as Array).is_empty(), "a restart takes the spilled crates away")

## From the checkpoint, riding its van: the queue at the wall, and the shunt seen from L2.
func _game_wave() -> void:
	var sv := run.place(1)
	_stand_on(sv)
	run.begin()
	struck_log.clear()
	await _ticks(2)
	var laid := 0
	for hid: String in SPILLS:
		laid += ((hz.hazard(hid).get("crates")) as Array).size()
	ok(laid >= 12, "at the checkpoint the loads that went before it lie on the road (%d crates)" % laid)
	var strobe := false
	var doomed := false
	var guard := 0
	var pu: Dictionary = run.sim.hazard_switch("pu1")
	while float(pu.get("hit_t", -1.0)) < 0.0 and guard < 900:
		await _ticks(1)
		guard += 1
		var r := run.body_of("runaway#0")
		strobe = strobe or (r != null and r.get_node_or_null("RunawayStrobe") != null)
		for id: String in pu.get("hit", []):
			var b := run.body_of(id)
			doomed = doomed or (b != null and b.has_meta("doomed"))
	ok(float(pu.get("hit_t", -1.0)) >= 0.0, "the runaway hits L3's queue in the game (%.1f s)" % float(pu.get("hit_t", -1.0)))
	ok(strobe and doomed, "before that it strobes, and the vehicles it will hit flash their hazard lights")
	while run.plan_time < 33.0 and guard < 3000:
		await _ticks(1)
		guard += 1
	var names := ["runaway#0", "l3#1", "l3#2"]
	var hit := true
	for id: String in names:
		hit = hit and run.body_of(id) != null and run.body_of(id).is_wreck
	ok(hit, "the runaway and the last two of the queue are wrecks")
	var step := run.body_of("step#0")
	var l3_front := run.body_of("l3#0")
	ok(step != null and not step.is_wreck and absf(step.speed) < 0.2 and absf(step.s + step.half_length - (WALL - 0.3)) < 0.6, "the step van stands at the wall, untouched")
	ok(l3_front != null and not l3_front.is_wreck, "the front of L3's queue is not wrecked")
	for lane: int in [1, 2]:
		var queue: Array = []
		var side0 := run.def.lane_offset(float(lane))
		for id: String in run.bodies:
			var b := run.bodies[id] as Vehicle
			if absf(run.place_of(b).y - side0) < 1.2 and b.s > WALL - 100.0 and b.s < WALL:
				queue.append(b)
		queue.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.s > b.s)
		var fine := queue.size() >= 6
		var least := INF
		var lit := 0
		for i in queue.size():
			var b: Vehicle = queue[i]
			fine = fine and not b.is_wreck and absf(b.speed) < 0.3
			if i > 0:
				least = minf(least, (queue[i - 1] as Vehicle).s - (queue[i - 1] as Vehicle).half_length - b.s - b.half_length)
			var lights := b.get_node_or_null("BrakeLights") as Node3D
			if lights != null and lights.visible:
				lit += 1
		var front_end: float = ((queue[0] as Vehicle).s + (queue[0] as Vehicle).half_length) if not queue.is_empty() else INF
		ok(fine, "L%d: the %d real vehicles before the wall stand still and none is a wreck" % [lane, queue.size()])
		ok(front_end < WALL - 0.5 and front_end > WALL - 4.0, "L%d: the first stops short of the wall without touching it (%.2f m before it)" % [lane, WALL - front_end])
		ok(least > 1.0, "L%d: none touches the one ahead (smallest gap %.2f m)" % [lane, least])
		ok(lit == queue.size(), "L%d: all of them show brake lights (%d of %d)" % [lane, lit, queue.size()])
	ok(struck_log.is_empty(), "a runner in L2 is not thrown by the shunt: %s" % [struck_log])
	ok(player.alive and player.ground == sv, "and rides the checkpoint van into the queue")

## Standing on the last van of L3's queue when the carrier arrives.
func _game_thrown() -> void:
	var sv := run.place(1)
	_stand_on(sv)
	run.begin()
	struck_log.clear()
	var pu: Dictionary = run.sim.hazard_switch("pu1")
	ok(pu.has("impact_t") and (pu.get("hit", []) as Array).size() == 2, "at the checkpoint the horn is already sounding for two vehicles: %s" % [pu.get("hit", [])])
	var last := run.body_of(String((pu.hit as Array)[0])) if pu.has("hit") else null
	for id: String in pu.get("hit", []):
		var b := run.body_of(id)
		if b != null and (last == null or b.s < last.s):
			last = b
	if last == null:
		ok(false, "the last vehicle of the queue is a real one")
		return
	_stand_on(last)
	var guard := 0
	while float(pu.get("hit_t", -1.0)) < 0.0 and guard < 900:
		await _ticks(1)
		guard += 1
	var fwd := run.road.path.forward(run.player_s)
	var speed := player.linear_velocity.dot(fwd)
	await _ticks(2)
	speed = maxf(speed, player.linear_velocity.dot(fwd))
	ok(struck_log == [["pu1", "throw"]], "a runner on the last vehicle is thrown by the shunt, reported once: %s" % [struck_log])
	ok(int(player.stats.throws) >= 1 and speed >= 7.0, "forward at about 8 m/s (%.1f m/s)" % speed)
	ok(player.alive, "and is alive in the air")

## The climb: from the parked van's roof to the top of the wall with one jump.
func _game_step() -> void:
	var sv := run.place(1)
	_stand_on(sv)
	run.begin()
	await _ticks(2)
	var step := run.body_of("step#0")
	var rb := hz.hazard("rb1") as Hazard
	var top: Dictionary = rb.call("top")
	near(float(top.y) - 3.2, 1.8, 0.01, "the wall's top is 1.8 m above a van's roof")
	ok(float(top.a0) == WALL and float(top.a1) >= WALL + 2.0, "and at least 2 m deep")
	_stand_on(step)
	await _ticks(20)
	ok(player.on_ground and player.ground == step, "a runner can stand on the step van")
	var jumps := int(player.stats.jumps)
	# From a standstill at the front of the box roof: jump, and hold forward in the air.
	# The runner lets go of forward where braking ends 0.2 m behind the roof's
	# front edge: a runner who reaches an edge faster than 1.5 m/s leaves the
	# top (the movement table's "Edges" row in the design notes).
	var front := step.s + 1.6
	lab.hold("move_forward")
	var guard := 0
	while guard < 240:
		var v := player.linear_velocity.dot(run.road.path.forward(run.player_s))
		if run.player_s + v * TICK + v * v / (2.0 * Player.STOP_DECEL) >= front - 0.2:
			break
		await _ticks(1)
		guard += 1
	lab.release("move_forward")
	await _ticks(40)
	var drift := absf((player.linear_velocity - step.linear_velocity).dot(run.road.path.forward(run.player_s)))
	ok(run.player_s < front and run.player_s > front - 0.5 and drift < 0.1, "the runner stops within half a metre of the roof's front edge (%.2f m behind it, %.2f m/s along the van)" % [front - run.player_s, drift])
	near(player.global_position.y - run.road.path.point(run.player_s).y, 3.2, 0.15, "standing at the front of its box roof (at %.1f m), feet above the road" % run.player_s)
	var press := InputEventAction.new()
	press.action = "jump"
	press.pressed = true
	Input.parse_input_event(press)
	lab.hold("move_forward")
	await _ticks(2)
	var let_go := InputEventAction.new()
	let_go.action = "jump"
	let_go.pressed = false
	Input.parse_input_event(let_go)
	guard = 0
	while guard < 400 and not (player.on_ground and guard > 20):
		await _ticks(1)
		guard += 1
	lab.release_all()
	await _ticks(30)
	var feet := player.global_position.y - run.road.path.point(run.player_s).y
	ok(player.alive and player.on_ground and player.ground == rb.get("wall"), "one jump from its roof lands on the wall (feet %.2f m above the road at %.1f m)" % [feet, run.player_s])
	ok(int(player.stats.jumps) - jumps == 1 and int(player.stats.double_jumps) == 0, "with a single jump and no double jump")

# ---- helpers -----------------------------------------------------------------------------

func _open() -> void:
	run = LevelRun.create(LEVEL)
	ok(run.problems.is_empty(), "the level opens as a course: %s" % [run.problems])
	root.add_child(run)
	run.build()
	hz = run.hazards as LevelHazards
	ok(hz.problems.is_empty(), "the game builds every hazard of the level: %s" % [hz.problems])
	hz.struck.connect(func(hid: String, effect: String) -> void: struck_log.append([hid, effect]))

func _stand_on(v: Vehicle) -> void:
	var top: Dictionary = v.hull.tops[0]
	var local := Vector3(0.0, float(top.y0) + 0.01, (float(top.z0) + float(top.z1)) * 0.5)
	player = lab.spawn_player(v.global_transform * local, run.road.path.heading(v.s), v.linear_velocity)
	player.kill_height = -1000.0

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		run.tick(player, TICK)

static func _half(v: Dictionary) -> float:
	return float(LevelCatalog.VEHICLES[String(v.get("kind", "van"))].length) * 0.5

## The vehicles of a frame in a lane between two distances, on the road, front first.
static func _lane(frame: Dictionary, lane: int, from: float, to: float) -> Array:
	var out: Array = []
	for v: Dictionary in frame.vehicles:
		if int(v.lane) == lane and not bool(v.off) and float(v.s) >= from and float(v.s) <= to:
			out.append(v)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) > float(b.s))
	return out

static func _entry(list: Array, part: String) -> Dictionary:
	var found := _entries(list, part)
	return found[0] if not found.is_empty() else {}

static func _entries(list: Array, part: String) -> Array:
	var out: Array = []
	for e: Dictionary in list:
		if String(e.get("why", "")).contains(part) or String(e.get("id", "")) == part:
			out.append(e)
	return out
