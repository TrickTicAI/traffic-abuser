## The courses: the First Run and the three fixture tracks, played in the real
## game through the real input path.
##
##   - The rules of a run: the world waits for the first input, the timer
##     counts game ticks, the road kills, a retry is instant, a checkpoint
##     retry keeps the clock running.
##   - A bot finishes every course (the First Run on both its lines), and a
##     passive ride finishes none of them.
##   - What each fixture is for happens: the pile-up at the roadblock (B),
##     traffic that keeps its lanes through curves and over hills (C), the
##     signalled crash and the gantry (First Run).
##
## Everything above runs on the "first" preset of src/tuning.gd (the numbers the
## level's sheet was written for). Then the First Run on the other presets: its
## layout as the tuning stretches it (every preset, always), and the bots
## finishing it. The short form, which CI runs, plays the runner bot on the
## default preset; TA_LONG=1 plays both bots on Faster and on Fastest.
##
## These are automated runs: a bot finish proves a course can be finished and
## the events fire, not that it is fun. Everything is counted in game ticks.
extends SceneTree

const T := 1.0 / 120.0

var check: Check
var game: Game

func _initialize() -> void:
	await process_frame
	check = Check.new("tracks")
	Tuning.pin(Tuning.of("first"))
	game = load("res://main.tscn").instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	_layout()
	_layout_on_presets()
	await _rules()
	await _bots_finish()
	await _passive_rides()
	await _curve_ride()
	await _presets()
	check.finish(self)

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame

func _until(cond: Callable, limit: int) -> int:
	var n := 0
	while not cond.call() and n < limit:
		await physics_frame
		n += 1
	return n

# --- the First Run on paper -------------------------------------------------

## The numbers of level 1-1's build sheet (lanes there count from 1).
func _layout() -> void:
	var run := Tracks.get_track("run")
	var flows := {}
	for spec: Dictionary in run.traffic:
		var id := String(spec.flow)
		if not flows.has(id):
			flows[id] = []
		(flows[id] as Array).append(spec)
	var front := func(spec: Dictionary) -> float: return float(spec.s) + float(Tracks.LENGTH[String(spec.kind)]) * 0.5
	var steady := true
	for id: String in flows:
		for spec: Dictionary in flows[id]:
			steady = steady and float(spec.speed) == float(flows[id][0].speed) and int(spec.lane) == int(flows[id][0].lane)
	check.ok("First Run: every flow has one lane and one speed", steady)
	var speeds := [float(flows.l1_vans[0].speed), float(flows.l2_main[0].speed), float(flows.l3_decks[0].speed)]
	check.ok("First Run: lanes at 23, 20 and 18 m/s from the left (neighbours differ by 3 and 2 m/s)", speeds == [23.0, 20.0, 18.0] and int(flows.l1_vans[0].lane) == 0 and int(flows.l2_main[0].lane) == 1 and int(flows.l3_decks[0].lane) == 2, str(speeds))
	check.ok("First Run: you start on a van in the middle lane, front at 40 m, an empty flatbed 3 m ahead of it",
		int(run.start_vehicle) == 0 and String(run.traffic[0].kind) == "van" and is_equal_approx(front.call(run.traffic[0]), 40.0)
		and String(flows.fa[0].kind) == "flatbed" and is_equal_approx(front.call(flows.fa[0]) - 14.0 - 40.0, 3.0) and not bool(flows.fa[0].cargo))
	var l1: Array = flows.l1_vans
	var l3: Array = flows.l3_decks
	var l2: Array = flows.l2_main
	check.ok("First Run: 50 vans in the fast lane 3 m apart, fronts from 520 m back to 30 m", l1.size() == 50 and is_equal_approx(front.call(l1[0]), 520.0) and is_equal_approx(front.call(l1[-1]), 30.0), "%d, %.0f to %.0f" % [l1.size(), front.call(l1[0]), front.call(l1[-1])])
	check.ok("First Run: 39 empty flatbeds in the slow lane 3 m apart, fronts from 710 m back to 64 m", l3.size() == 39 and is_equal_approx(front.call(l3[0]), 710.0) and is_equal_approx(front.call(l3[-1]), 64.0), "%d, %.0f to %.0f" % [l3.size(), front.call(l3[0]), front.call(l3[-1])])
	check.ok("First Run: the middle lane is van, van, empty flatbed 4 m apart from 560 m back, and empty from fa to 110 m", l2.size() == 34 and is_equal_approx(front.call(l2[0]), 560.0) and String(l2[2].kind) == "flatbed" and front.call(l2[-1]) - 7.0 >= 110.0, "%d, rear %.0f" % [l2.size(), front.call(l2[-1]) - 7.0])
	var road := RoadPath.new(run.origin, run.heading, run.pieces, "run")
	check.ok("First Run: gate at 1,100 m on a road that goes on behind it, one checkpoint at 680 m, the gantry at 520 m, the crash when you pass 720 m",
		float(run.finish_s) == 1100.0 and road.length >= 1400.0 and (run.checkpoints as Array).size() == 1 and float(run.checkpoints[0].at_s) == 680.0
		and float(run.props[0].s) == 520.0 and float(run.props[0].clear) == 4.4 and float(run.events[0].player_s) == 720.0)
	check.ok("First Run: the road turns 12 degrees to the left after 360 m", absf(angle_difference(road.heading(0.0), road.heading(600.0)) - deg_to_rad(12.0)) < 0.001 and is_equal_approx(road.heading(359.0), road.heading(0.0)))
	check.ok("the game opens with the First Run", Tracks.DEFAULT == "run")

## What a preset changes in the First Run and what it leaves alone.
func _layout_on_presets() -> void:
	var first := Tracks.get_track("run", Tuning.of("first"))
	for preset: String in ["faster", "fastest"]:
		var tune := Tuning.of(preset)
		var k := tune.traffic_scale
		var extra := tune.gap_extra()
		var run := Tracks.get_track("run", tune)
		var flows := {}
		for spec: Dictionary in run.traffic:
			if not flows.has(String(spec.flow)):
				flows[String(spec.flow)] = []
			(flows[String(spec.flow)] as Array).append(spec)
		var gap := func(list: Array) -> float:
			return float(list[0].s) - float(Tracks.LENGTH[String(list[0].kind)]) * 0.5 - (float(list[1].s) + float(Tracks.LENGTH[String(list[1].kind)]) * 0.5)
		var front := func(spec: Dictionary) -> float: return float(spec.s) + float(Tracks.LENGTH[String(spec.kind)]) * 0.5
		var name := tune.title()
		check.ok("First Run on %s: lanes at %.2f, %.2f and %.2f m/s (the first build's times %.2f)" % [name, 23.0 * k, 20.0 * k, 18.0 * k, k],
			is_equal_approx(float(flows.l1_vans[0].speed), 23.0 * k) and is_equal_approx(float(flows.l2_main[0].speed), 20.0 * k) and is_equal_approx(float(flows.l3_decks[0].speed), 18.0 * k))
		check.ok("First Run on %s: gaps of %.2f and %.2f m (3 and 4 m plus the %.2f m a base jump reaches further)" % [name, 3.0 + extra, 4.0 + extra, extra],
			absf(gap.call(flows.l1_vans) - (3.0 + extra)) < 0.001 and absf(gap.call(flows.l3_decks) - (3.0 + extra)) < 0.001 and absf(gap.call(flows.l2_main) - (4.0 + extra)) < 0.001
			and absf(front.call(flows.fa[0]) - 14.0 - 40.0 - (3.0 + extra)) < 0.001, "%.3f %.3f %.3f" % [gap.call(flows.l1_vans), gap.call(flows.l3_decks), gap.call(flows.l2_main)])
		check.ok("First Run on %s: the same road, start, gate, checkpoint, gantry and crash trigger; every lane still filled to where it was" % name,
			run.pieces == first.pieces and float(run.finish_s) == 1100.0 and float(run.checkpoints[0].at_s) == 680.0 and float(run.props[0].s) == 520.0 and float(run.events[0].player_s) == 720.0
			and is_equal_approx(front.call(run.traffic[0]), 40.0) and is_equal_approx(front.call(flows.l1_vans[0]), 520.0) and is_equal_approx(front.call(flows.l3_decks[0]), 710.0)
			and is_equal_approx(front.call(flows.l2_main[0]), 560.0) and front.call(flows.l3_decks[-1]) - 14.0 >= 47.0 and front.call(flows.l3_decks[-1]) - 14.0 < 47.0 + 17.0 + extra)
		var crash: Dictionary = run.events[0].crash
		# The braking is what the tyres hold on every preset (grip 1.1: 10.8 m/s²); see Tracks._first_run.
		check.ok("First Run on %s: the crash signals %.0f m ahead and the vans brake %.3f s apart (the same metres); braking 9 and 7 m/s², 2 s of warning and 10 s stood still as before" % [name, 60.0 * k, 0.08 / k],
			is_equal_approx(float(crash.ahead), 60.0 * k) and is_equal_approx(float(crash.brake), 9.0) and is_equal_approx(float(crash.follow_brake), 7.0)
			and float(crash.brake) < Vehicle.GRIP * 9.8 and is_equal_approx(float(crash.stagger), 0.08 / k) and float(crash.lights) == 2.0 and float(crash.hold) == 10.0)
		# The checkpoint's formation: every vehicle where it is 19.7 / k seconds in.
		var moved := true
		var by_flow := {}
		for spec: Dictionary in run.checkpoints[0].traffic:
			if String(spec.flow) == "l3_decks" and not by_flow.has("l3"):
				by_flow["l3"] = float(spec.s)
		moved = by_flow.has("l3") and absf(float(by_flow.l3) - (float(flows.l3_decks[0].s) + 18.0 * 19.7)) < 0.01
		check.ok("First Run on %s: the checkpoint's formation is the traffic %.2f s in (as far along the road as on the first build)" % [name, 19.7 / k], moved)
	var a := Tracks.get_track("a", Tuning.of("fastest"))
	var a1 := Tracks.get_track("a", Tuning.of("first"))
	check.ok("the fixture tracks take the traffic scale and keep their spacing", is_equal_approx(float(a.traffic[0].speed), float(a1.traffic[0].speed) * 1.5) and float(a.traffic[1].s) == float(a1.traffic[1].s)
		and is_equal_approx(float(a.traffic[0].plan[0].stop_at), float(a1.traffic[0].plan[0].stop_at)))

# --- the rules of a run -----------------------------------------------------

func _rules() -> void:
	game.load_track("run")
	var van := game.start_vehicle
	var s0 := van.global_position
	await _ticks(40)
	check.ok("before the first input the world stands still and the timer is at zero", game.state == Game.State.READY and game.run_time == 0.0 and van.global_position.is_equal_approx(s0) and game.player.alive)
	Input.action_press("move_right")
	await _ticks(2)
	var counted := game.run_ticks
	await _ticks(12)
	check.ok("the first input starts the run", game.state == Game.State.RUNNING and van.global_position.distance_to(s0) > 1.0)
	check.ok("the timer counts game ticks (12 more ticks: 0.100 s more)", game.run_ticks == counted + 12 and is_equal_approx(game.run_time, float(game.run_ticks) * T), "%d ticks, %.4f s" % [game.run_ticks, game.run_time])
	# Off the side of the van, onto the road.
	await _until(func() -> bool: return game.state == Game.State.DEAD, 400)
	Input.action_release("move_right")
	check.ok("touching the road ends the attempt", game.state == Game.State.DEAD and game.outcome == "road", game.outcome)
	check.ok("the cause of death is on screen on that tick", game.hud.death_text == "ROAD", game.hud.death_text)
	var at_death := game.run_time
	await _ticks(30)
	check.ok("the timer does not run while dead", game.run_time == at_death)
	# Instant retry, through the key.
	var before := Engine.get_physics_frames()
	var wall := Time.get_ticks_usec()
	Bots.press("restart")
	Bots.release("restart")
	var took := await _until(func() -> bool: return game.state == Game.State.READY and is_instance_valid(game.player) and game.player.alive and game.attempts == 2, 60)
	check.fact("restart_wall_ms_this_machine", snappedf(float(Time.get_ticks_usec() - wall) / 1000.0, 0.1))
	check.ok("retry: back on the start vehicle, in control, within 2 ticks of the key (the limit is 0.5 s)", took <= 2 and game.restart_ticks <= 1, "%d ticks" % (Engine.get_physics_frames() - before))
	check.ok("retry with no checkpoint reached: the timer is back at zero and the world waits again", game.run_time == 0.0 and game.checkpoint == 0)
	await _ticks(5)

	# To the checkpoint with the bot, then a death, then the retry.
	game.set_bot("careful")
	await _until(func() -> bool: return game.checkpoint == 1 or game.state == Game.State.DEAD, 120 * 50)
	check.ok("the checkpoint at 680 m is reached and its split is kept", game.checkpoint == 1 and game.splits.has(1) and game.player_s >= 680.0, "s %.0f" % game.player_s)
	check.ok("the split is shown", game.hud.split_text != "", game.hud.split_text)
	game.set_bot("")
	game.automated = false
	Input.action_press("move_right")
	await _until(func() -> bool: return game.state == Game.State.DEAD, 1200)
	Input.action_release("move_right")
	var died_at := game.run_time
	check.ok("a death after the checkpoint", game.state == Game.State.DEAD and died_at > float(game.splits.get(1, INF)))
	Bots.press("restart")
	Bots.release("restart")
	took = await _until(func() -> bool: return game.state == Game.State.RUNNING and is_instance_valid(game.player) and game.player.alive, 60)
	var on := game.player.global_position
	check.ok("checkpoint retry: on an empty flatbed in the middle lane, its front at 680 m, within 2 ticks", took <= 2 and game.start_vehicle.kind == "flatbed" and game.start_vehicle.lane == 1 and game.start_vehicle.cargo_shapes.is_empty() and absf(game.start_vehicle.s + 7.0 - 680.0) < 0.5 and absf(game.player_s - 673.0) < 6.0, "%s at %.0f m, %d ticks" % [game.start_vehicle.name, game.player_s, took])
	var formation: Array = Tracks.get_track("run").checkpoints[0].traffic
	var there := 0
	var expected := 0
	for spec: Dictionary in formation:
		if absf(float(spec.s) - 680.0) < 60.0:
			expected += 1
			there += 1 if _vehicle("%s_%d_%d" % [spec.kind, int(spec.lane), roundi(float(spec.s))]) != null else 0
	await _ticks(24)
	check.ok("checkpoint retry: the clock keeps running and the world is already moving", game.run_time > died_at and game.run_time < died_at + 0.5 and game.player.global_position.distance_to(on) > 2.0 and game.checkpoint == 1, "%.2f after %.2f" % [game.run_time, died_at])
	check.ok("checkpoint retry: the traffic is the plan's formation 19.7 s in (every vehicle within 60 m is where the plan has it)", expected >= 18 and there == expected, "%d of %d" % [there, expected])
	Bots.press("restart_level")
	Bots.release("restart_level")
	await _until(func() -> bool: return game.state == Game.State.READY, 60)
	check.ok("restart the run: from the start, timer at zero, checkpoint forgotten", game.state == Game.State.READY and game.run_time == 0.0 and game.checkpoint == 0 and game.splits.is_empty() and game.start_vehicle.kind == "van")
	Bots.release_all()

func _vehicle(named: String) -> Vehicle:
	for v in game.traffic.vehicles:
		if is_instance_valid(v) and String(v.name) == named:
			return v
	return null

# --- bots -------------------------------------------------------------------

## Let a bot play one course. Returns what happened.
func _play(track: String, bot: String, limit_seconds: float) -> Dictionary:
	game.load_track(track)
	game.set_bot(bot)
	var out := {"warned": {}, "wrecked": {}, "worst_lane_error": 0.0, "beacons": 0, "crash_ahead": -1.0, "crash_side": 0.0,
		"stopped": 0, "closest_follower_gap": INF, "most_bodies": 0, "most_on_wheels": 0, "rail_side_error": 0.0, "rail_height_error": 0.0}
	var stopped := {}
	var deaths_before := game.deaths
	var ticks := int(limit_seconds / T)
	for i in ticks:
		await physics_frame
		if not is_instance_valid(game.traffic):
			continue
		for v in game.traffic.vehicles:
			if not is_instance_valid(v):
				continue
			var key := String(v.name)
			if v.hazard and not out.warned.has(key):
				out.warned[key] = game.run_time
				out.crash_ahead = v.s - v.half_length - game.player_s
			if v.hazard:
				out.crash_side = v.side
			if v.has_meta("held") and not v.hazard:
				if absf(v.speed) < 0.2:
					stopped[key] = true
				if v.leader != null and is_instance_valid(v.leader) and not v.leader.is_wreck:
					out.closest_follower_gap = minf(out.closest_follower_gap, v.leader.s - v.s - v.half_length - v.leader.half_length)
			if v.is_wreck and not out.wrecked.has(key):
				out.wrecked[key] = [game.run_time, v.wreck_reason]
			if not v.is_wreck and is_nan(v.stop_at) and absf(v.s - game.player_s) < 150.0:
				out.worst_lane_error = maxf(out.worst_lane_error, absf(v.side - v.lane_offset))
		out.beacons = maxi(out.beacons, game.feel.beacons.size())
		out.most_bodies = maxi(out.most_bodies, game.traffic.vehicles.size())
		var on_wheels := 0
		for v in game.traffic.vehicles:
			if not is_instance_valid(v):
				continue
			if not v.on_rails:
				on_wheels += 1
			elif not v.has_meta("held"):
				out.rail_side_error = maxf(out.rail_side_error, absf(v.side - v.lane_offset))
				out.rail_height_error = maxf(out.rail_height_error, absf(v.global_position.y - game.road.frame(v.s, v.side).origin.y))
		out.most_on_wheels = maxi(out.most_on_wheels, on_wheels)
		if game.state == Game.State.FINISHED:
			break
	await _ticks(3)
	out.stopped = stopped.size()
	out.merge(game.result())
	out["deaths"] = game.deaths - deaths_before
	out["finish_text"] = game.hud.finish_text
	if game.bot is RunnerBot:
		out["decisions"] = (game.bot as RunnerBot).decisions.duplicate()
	game.set_bot("")
	return out

func _bots_finish() -> void:
	# The First Run, fast line.
	var r := await _play("run", "runner", 70.0)
	_finished("First Run, runner bot (the fast lane)", r)
	check.at_most("First Run, runner bot: inside the level's two-star time (s)", float(r.seconds), 45.5)
	check.ok("First Run, fast lane: it runs forward along the vans (10 or more roof-to-roof hops)", int(r.stats.hops) >= 10, str(r.stats))
	check.ok("First Run, fast lane: the slide under the gantry, on a van's roof, without being hit", int(r.stats.slides) >= 1 and int(r.stats.throws) == 0, str(r.stats))
	var warned: Dictionary = r.warned
	var wrecked: Dictionary = r.wrecked
	var victim := String(warned.keys()[0]) if warned.size() == 1 else ""
	check.ok("First Run: passing 720 m sets one fast-lane van signalling, its rear 60 to 70 m ahead", warned.size() == 1 and victim.begins_with("van_0_") and float(r.crash_ahead) >= 60.0 and float(r.crash_ahead) < 70.0, "%s, %.1f m ahead" % [str(warned.keys()), float(r.crash_ahead)])
	var signalled := float(wrecked.get(victim, [INF])[0]) - float(warned.get(victim, -INF))
	check.ok("First Run: it signals for 2.0 s, then brakes and slews into the median barrier, a wreck within 3 s more", signalled >= 2.0 and signalled <= 5.0 and String(wrecked.get(victim, [0, ""])[1]) in ["crash", "impact"], "%.2f s, %s" % [signalled, str(wrecked.get(victim))])
	check.ok("First Run: the wreck lies in the median, clear of the fast lane (its middle 3 m or more left of the lane's)", float(r.crash_side) <= -3.6 - 3.0, "%.2f" % float(r.crash_side))
	check.ok("First Run: it carries a blinking beacon", int(r.beacons) == 1, str(r.beacons))
	check.ok("First Run: nothing else is wrecked, and the vans behind it stop without touching", wrecked.size() == 1 and int(r.stopped) >= 3 and float(r.closest_follower_gap) > 0.4, "%s, %d stopped, closest %.2f m" % [str(wrecked.keys()), int(r.stopped), float(r.closest_follower_gap)])
	check.ok("First Run: the finish shows the time", String(r.finish_text).contains("%.2f" % float(r.seconds)), String(r.finish_text))
	check.at_most("First Run: vehicles with a body at once (the window)", float(r.most_bodies), 95.0)
	check.at_most("First Run: of those, on wheel physics at once (the ones within 60 m of the runner)", float(r.most_on_wheels), 40.0)
	check.ok("First Run: the far ones, on rails, keep their lane line and the road's height", float(r.rail_side_error) <= 0.15 and float(r.rail_height_error) <= 0.03,
		"side %.3f m, height %.3f m" % [float(r.rail_side_error), float(r.rail_height_error)])
	check.fact("first_run_runner_s", r.seconds)
	# The First Run, safe line.
	r = await _play("run", "careful", 80.0)
	_finished("First Run, careful bot (the safe line)", r)
	check.at_most("First Run, careful bot: one hop onto a slow-lane deck and the ride (the sheet has 58 s for it)", float(r.seconds), 60.0)
	check.ok("First Run, safe line: under the gantry standing on a deck: no slide, nothing hit", int(r.stats.jumps) >= 1 and int(r.stats.slides) == 0 and int(r.stats.throws) == 0, str(r.stats))
	check.fact("first_run_careful_s", r.seconds)
	# The fixtures.
	r = await _play("a", "runner", 90.0)
	_finished("track A (convoy), runner bot", r)
	check.ok("track A: no vehicle wrecks", (r.wrecked as Dictionary).is_empty(), str((r.wrecked as Dictionary).keys()))
	check.fact("track_a_s", r.seconds)
	r = await _play("b", "runner", 100.0)
	_finished("track B (roadblock, gaps, ramp), runner bot", r)
	var impacts := 0
	for key: String in r.wrecked:
		impacts += 1 if String(r.wrecked[key][1]) == "impact" else 0
	check.at_least("track B: the lane that does not brake piles into the roadblock (vehicles wrecked by impact)", float(impacts), 2.0)
	check.ok("track B: the gaps are crossed on foot (jumps off the ramp and between the slabs)", int(r.stats.jumps) >= 4 and float(r.s) >= 625.0, str(r.stats))
	check.fact("track_b_s", r.seconds)
	r = await _play("c", "runner", 90.0)
	_finished("track C (curves, hills, carrier ramp), runner bot", r)
	check.ok("track C: no vehicle wrecks on the curves and hills", (r.wrecked as Dictionary).is_empty(), str((r.wrecked as Dictionary).keys()))
	check.at_most("track C: every driven vehicle keeps to its lane line, within the half metre it has (m)", float(r.worst_lane_error), 0.5)
	check.ok("track C: the carrier is boarded by its ramp (a single jump from the low deck, then up the slope)", int(r.stats.double_jumps) == 0 and int(r.stats.jumps) == 1 and _said(r, "to carrier"), str(r.stats))
	check.fact("track_c_s", r.seconds)

func _said(r: Dictionary, what: String) -> bool:
	for d: String in r.get("decisions", []):
		if d.contains(what):
			return true
	return false

func _finished(what: String, r: Dictionary) -> void:
	var ok := String(r.state) == "FINISHED" and int(r.deaths) == 0
	check.ok("%s: finishes, without a death" % what, ok, "%s after %.2f s at %.0f m, %d deaths" % [r.state, float(r.seconds), float(r.s), int(r.deaths)])
	if not ok:
		for d: String in r.get("decisions", []):
			print("    ", d)

# --- the passive ride -------------------------------------------------------

func _passive_rides() -> void:
	for track in Tracks.ALL:
		game.load_track(track)
		game.set_bot("idle")
		var van := game.start_vehicle
		var still := 0
		for i in int(80.0 / T):
			await physics_frame
			if game.state != Game.State.RUNNING and i > 10:
				break
			still = still + 1 if is_instance_valid(van) and absf(van.speed) < 0.05 else 0
			if still > 240:
				break
		var how := "the start vehicle stops at %.0f m" % game.player_s if game.state == Game.State.RUNNING else "%s at %.0f m" % [game.outcome, game.player_s]
		check.ok("a passive ride does not finish %s" % ("the First Run" if track == "run" else "track " + track.to_upper()), game.state != Game.State.FINISHED and game.player_s < float(game.course.get("finish_s")) - 50.0, how)
		game.set_bot("")

# --- an idle rider through the curves ---------------------------------------

func _curve_ride() -> void:
	var course := TrackCourse.open("c")
	var index := -1
	for i in (course.data.traffic as Array).size():
		var spec: Dictionary = course.data.traffic[i]
		if String(spec.kind) == "carrier" and index < 0:
			index = i
	course.data.start_vehicle = index
	game.load_course(course)
	game.set_bot("idle")
	var carrier := game.start_vehicle
	await _until(func() -> bool: return game.run_time >= 2.0, 600)
	var start := carrier.to_local(game.player.global_position)
	var off := 0
	var drift := 0.0
	var turned := 0.0
	var climbed := carrier.global_position.y
	var heading := carrier.global_rotation.y
	for i in int(60.0 / T):
		await physics_frame
		if game.state != Game.State.RUNNING or game.player_s >= 700.0:
			break
		if not game.player.on_ground or game.player.ground != carrier:
			off += 1
		drift = maxf(drift, (carrier.to_local(game.player.global_position) - start).length())
		turned = maxf(turned, absf(angle_difference(heading, carrier.global_rotation.y)))
		climbed = maxf(climbed, carrier.global_position.y)
	check.ok("an idle rider on a carrier through both curves and over the hill (to 700 m): never off its deck", off == 0 and game.player_s >= 700.0 and game.player.alive and not carrier.is_wreck, "off %d ticks, reached %.0f m" % [off, game.player_s])
	check.at_most("...and the feet stay where they stood (m of drift)", drift, 0.15)
	check.ok("...on a road that really turned and climbed", turned > 0.8 and climbed > 6.0, "%.2f rad, %.1f m" % [turned, climbed])
	game.set_bot("")

# --- the other presets -------------------------------------------------------

## The First Run on every other preset: both bots finish it without a death,
## the crash still plays, and a faster preset is a faster run. Then a change of
## the traffic scale in the middle of a run.
func _presets() -> void:
	var first_runner := float(check.facts.get("first_run_runner_s", 45.5))
	var first_careful := float(check.facts.get("first_run_careful_s", 60.0))
	var before := first_runner
	var long := Check.long_form()
	var presets: Array = ["faster", "fastest"] if long else [Tuning.DEFAULT]
	print("tracks: the First Run's bots on %s (%s)" % [", ".join(presets), "long form" if long else "short form: TA_LONG=1 plays both bots on Faster and Fastest"])
	for preset: String in presets:
		var tune := Tuning.pin(Tuning.of(preset))
		var r := await _play("run", "runner", 70.0)
		_finished("First Run on %s, runner bot (the fast lane)" % tune.title(), r)
		check.ok("First Run on %s: the result names the preset" % tune.title(), String(r.preset) == preset and String(r.finish_text).contains(tune.title().to_upper()), "%s, %s" % [r.preset, r.finish_text])
		check.ok("First Run on %s, runner bot: faster than on the preset below it (%.2f s there)" % [tune.title(), before], float(r.seconds) < before - 1.0, "%.2f s" % float(r.seconds))
		check.ok("First Run on %s, fast lane: hops along the vans, the slide under the gantry, nothing hit" % tune.title(), int(r.stats.hops) >= 8 and int(r.stats.slides) >= 1 and int(r.stats.throws) == 0, str(r.stats))
		var warned: Dictionary = r.warned
		var wrecked: Dictionary = r.wrecked
		var victim := String(warned.keys()[0]) if warned.size() == 1 else ""
		check.ok("First Run on %s: one fast-lane van signals %.0f m or more ahead, wrecks into the median, and the vans behind it stop without touching" % [tune.title(), 60.0 * tune.traffic_scale],
			warned.size() == 1 and victim.begins_with("van_0_") and float(r.crash_ahead) >= 60.0 * tune.traffic_scale and wrecked.size() == 1 and wrecked.has(victim)
			and float(r.crash_side) <= -3.6 - 3.0 and int(r.stopped) >= 3 and float(r.closest_follower_gap) > 0.4,
			"%s %.1f m ahead, wrecked %s, side %.2f, %d stopped, closest %.2f m" % [str(warned.keys()), float(r.crash_ahead), str(wrecked.keys()), float(r.crash_side), int(r.stopped), float(r.closest_follower_gap)])
		check.fact("first_run_runner_s_%s" % preset, r.seconds)
		before = float(r.seconds)
		if not long:
			continue
		r = await _play("run", "careful", 80.0)
		_finished("First Run on %s, careful bot (the safe line)" % tune.title(), r)
		check.ok("First Run on %s, careful bot: quicker than on the first build (%.2f s there), no slide, nothing hit" % [tune.title(), first_careful], float(r.seconds) < first_careful - 1.0 and int(r.stats.slides) == 0 and int(r.stats.throws) == 0, "%.2f s %s" % [float(r.seconds), str(r.stats)])
		check.fact("first_run_careful_s_%s" % preset, r.seconds)
	# The traffic slider in the middle of a run: every vehicle takes the new speed.
	var tune := Tuning.pin(Tuning.of("first"))
	game.load_track("run")
	game.set_bot("idle")
	await _until(func() -> bool: return game.run_time >= 1.0, 600)
	var van := game.start_vehicle
	var was := van.speed
	var bodies := game.traffic.vehicles.size()
	tune.set_value("traffic_scale", 1.25)
	# Every vehicle has its new cruise speed at once; the convoys take a few
	# seconds to open up to it (each waits for the one ahead).
	var told := 0
	for v in game.traffic.vehicles:
		for lane_speed: float in [23.0, 20.0, 18.0]:
			told += 1 if is_instance_valid(v) and absf(v.cruise_speed - lane_speed * 1.25) < 0.01 else 0
	var all_told := told == game.traffic.vehicles.size()
	var at_speed := func() -> bool:
		for v in game.traffic.vehicles:
			if is_instance_valid(v) and (v.is_wreck or absf(v.speed - v.cruise_speed) > 0.6):
				return false
		return true
	var took := await _until(at_speed, 1800)
	var wrecks := 0
	for v in game.traffic.vehicles:
		wrecks += 1 if is_instance_valid(v) and v.is_wreck else 0
	check.ok("the traffic scale changed in the middle of a run (1.0 to 1.25): every vehicle on the road is given its new speed at once and is driving it within 15 s, none is lost or wrecked",
		all_told and took < 1800 and wrecks == 0 and absf(van.speed - was * 1.25) < 0.5 and game.traffic.vehicles.size() >= bodies - 6 and tune.label() == Tuning.CUSTOM and game.state == Game.State.RUNNING,
		"the start van %.2f to %.2f m/s, %d of %d given the new speed, all driving it after %.1f s, %d wrecks" % [was, van.speed, told, bodies, float(took) * T, wrecks])
	Bots.press("restart_level")
	Bots.release("restart_level")
	await _until(func() -> bool: return game.state == Game.State.READY, 60)
	check.ok("...and the next run from the start is laid out for it", is_equal_approx(float(game.course.data.traffic_scale), 1.25) and is_equal_approx(game.start_vehicle.cruise_speed, 25.0), "%.2f m/s" % game.start_vehicle.cruise_speed)
	game.set_bot("")
	Tuning.pin(Tuning.of("first"))
