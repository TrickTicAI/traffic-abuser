## The lift bridge's last truck and far-bank receiver (
## LevelLift's header): on the fixture tests/level/fixtures/lift_last_truck.gd.
## The plan: the crest van leads its lane's row from the crest, its roof is a
## take-off until its fall and gone from then, it signals 1.5 s and falls off
## the leaf's side; the parked receiver past the tip is left alone by the
## reroute and its speed; the data check, the validator's findings and the
## map's words know both; the signal may start on the last truck's approach to
## its station when it stands there at the release, and a leaf left empty at
## the end passes only with a proven route from the last truck onto the
## receiver (a second fixture, lift_last_truck_empty.gd). The routes: the fastest route leaves from the crest
## van and lands on the receiver. The game: the bot plays the level from the
## start and finishes, its last roof-to-roof take-off is from the crest van to
## the receiver, and the crest van's body leaves the leaf and falls below it.
## Played on the shipped preset (bot_check.gd), Standard, the FAST profile.
## An automated run: it proves the bot's path, not that a person can play it.
## Reads state only; time is counted in physics ticks.
extends "res://tests/level/bot_check.gd"

const LEVEL := "res://tests/level/fixtures/lift_last_truck.gd"
## The runner's start van is the last truck and the leaf is empty at the end (LevelLift.empty_leaf).
const EMPTY := "res://tests/level/fixtures/lift_last_truck_empty.gd"
const CREST := "crest#0"
const FAR := "far#0"

func _initialize() -> void:
	await process_frame
	_plan_checks()
	await _bot_run()
	done()

func _plan_checks() -> void:
	var def := LevelBuilder.from_script(LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "the fixture is sound: %s" % [LevelBuilder.problems(def)])
	var bad := LevelBuilder.from_script(LEVEL)
	bad.data.road.lift.last_truck.flow = "far"
	bad.data.road.lift.last_truck.signal = 0.5
	has_text(bad.check(), "which the lift does not reroute", "a last truck outside the rerouted lanes is a data problem")
	has_text(bad.check(), "it must be 1 s or more", "so is a signal under a second")
	var plan := LevelPlan.make(def, "standard")
	var lift := plan.lift
	ok(String(lift.last.get("flow", "")) == "crest" and String(lift.last.fall) == "right" and lift.receivers == ["far"],
		"the lift has its last truck (out of L2 of two: off the right side) and its receiver: %s %s" % [lift.last, lift.receivers])
	var eg := plan.live_trace().endgame
	ok(eg != null, "the plan raises the lift")
	if eg == null:
		return
	var t0 := eg.lift_t0
	var fall_t := t0 + float(lift.last.at)
	var logged := {}
	for e: Dictionary in eg.log:
		if String(e.get("id", "")) == CREST:
			logged[String(e.what)] = float(e.t)
	ok(logged.has("lift_last") and logged.has("parked") and logged.has("lift_signal") and logged.has("lift_fall") and logged.has("gone"),
		"the crest van is named the last truck, parks, signals, falls and is gone: %s" % logged)
	near(float(logged.get("lift_signal", -1.0)), fall_t - 1.5, LevelPlan.DT, "its signal starts 1.5 s before the fall")
	near(float(logged.get("lift_fall", -1.0)), fall_t, LevelPlan.DT, "it falls %s s after the trigger" % lift.last.at)
	# Where and how it stands, and the receiver while it waits.
	var at_warn := {}
	var far_first := {}
	var far_max_v := 0.0
	for frame: Dictionary in eg.frames:
		var c: Dictionary = (frame.by_id as Dictionary).get(CREST, {})
		var f: Dictionary = (frame.by_id as Dictionary).get(FAR, {})
		if far_first.is_empty() and not f.is_empty():
			far_first = f
		if not f.is_empty():
			far_max_v = maxf(far_max_v, float(f.v))
		if at_warn.is_empty() and not c.is_empty() and float(frame.t) >= fall_t - 1.5:
			at_warn = c
	ok(not at_warn.is_empty() and float(at_warn.v) < 0.05 and absf(float(at_warn.s) + 3.5 - (lift.tip() - 1.0)) < 0.3,
		"at its signal it stands at the crest, its front 1 m short of the tip: %s" % at_warn)
	near(float(at_warn.get(LevelHold.ROOF_UNTIL, -1.0)), fall_t, 0.001, "its roof is a place to stand until the fall (roof_until)")
	ok(not far_first.is_empty() and float(far_first.s) - 3.5 > lift.tip() and far_max_v <= LevelTuning.along(7.0) + 0.05,
		"the receiver waits past the tip and then keeps its own speed, never the lift's: first %s, fastest %.2f m/s" % [far_first, far_max_v])
	# The validator's findings and the map's words.
	for f: Dictionary in lift.last_findings(eg):
		ok(bool(f.ok), "validator: %s" % f.text)
	has_text(lift.last_findings(eg).map(func(f: Dictionary) -> String: return String(f.text)), "allowed for the lift's planned last-truck fall",
		"the validator allows this release at the finish, naming it the lift's planned last-truck fall")
	ok(LevelLift.flow_words(def, def.find("flows", "crest")).contains("last truck") and LevelLift.flow_words(def, def.find("flows", "far")).contains("receiver"),
		"the map names the last truck and the receiver")
	# The routes: the fastest way off the leaf is from the crest van onto the receiver.
	var r := LevelRoutes.search(plan.live_trace(), LevelRoutes.start_vehicle(plan, 0), 0.0, LevelRoutes.fast(0))
	var hop := (r.transfers as Array).filter(func(tr: Dictionary) -> bool: return String(tr.from) == CREST and String(tr.to) == FAR)
	ok(bool(r.finished) and not hop.is_empty() and float(hop[0].t) + float(hop[0].air) < fall_t,
		"the Flow 0 fast route leaves the crest van for the receiver before its fall: %s" % JSON.stringify(r.transfers))
	_leaf_in_the_way(plan, eg, fall_t)
	_signal_on_approach(float(logged.get("parked", -1.0)) - t0)
	_empty_leaf()

## The last truck's signal may start on its last approach to its station
## (Last Exit: the fall earlier, in view). With the fall half a
## second after it parks and a 2 s signal, it signals while still braking up
## the leaf: allowed, as it stands at its station at the release, the signal is
## 2 s (horn, hazard lights) and its roof is a take-off until the fall. With
## the fall before it reaches its station it fails: the release must find it
## stopped where planned.
func _signal_on_approach(parked_u: float) -> void:
	ok(parked_u > 3.0, "the crest van parks %.2f s after the trigger" % parked_u)
	var early := LevelBuilder.from_script(LEVEL)
	early.data.road.lift.last_truck.at = parked_u + 0.5
	early.data.road.lift.last_truck.signal = 2.0
	ok(LevelBuilder.problems(early).is_empty(), "a 2 s signal starting before it parks is sound data: %s" % [LevelBuilder.problems(early)])
	var plan := LevelPlan.make(early, "standard")
	var eg := plan.live_trace().endgame
	var fall_t := eg.lift_t0 + parked_u + 0.5
	var at_warn := {}
	var signal_t := -1.0
	for e: Dictionary in eg.log:
		if String(e.get("id", "")) == CREST and String(e.what) == "lift_signal":
			signal_t = float(e.t)
	for frame: Dictionary in eg.frames:
		var c: Dictionary = (frame.by_id as Dictionary).get(CREST, {})
		if at_warn.is_empty() and not c.is_empty() and float(frame.t) + 0.001 >= fall_t - 2.0:
			at_warn = c
	ok(not at_warn.is_empty() and float(at_warn.v) > 0.5, "at its signal the crest van is still moving up to its station: %s" % at_warn)
	near(signal_t, fall_t - 2.0, LevelPlan.DT, "the signal (horn, hazard lights) starts 2 s before the fall")
	near(float(at_warn.get(LevelHold.ROOF_UNTIL, -1.0)), fall_t, 0.001, "its roof is a take-off until the fall while it moves (roof_until)")
	var found := plan.lift.last_findings(eg)
	for f: Dictionary in found:
		ok(bool(f.ok), "validator, signal on the approach: %s" % f.text)
	has_text(found.map(func(f: Dictionary) -> String: return String(f.text)), "on its last approach to its station",
		"the validator names the signal on the approach and checks the station at the release")
	var late := LevelBuilder.from_script(LEVEL)
	late.data.road.lift.last_truck.at = parked_u - 0.4
	late.data.road.lift.last_truck.signal = 1.5
	var lp := LevelPlan.make(late, "standard")
	var bad := lp.lift.last_findings(lp.live_trace().endgame).filter(func(f: Dictionary) -> bool: return not bool(f.ok))
	ok(bad.size() == 1 and String(bad[0].text).contains("not stopped at its station"),
		"NEGATIVE: a fall before it reaches its station fails at the release: %s" % [bad.map(func(f: Dictionary) -> String: return String(f.text))])

## A finale that leaves the leaf empty (LevelLift.empty_leaf): the start van is
## the last truck and the only vehicle parked up the leaf; once it falls the
## leaf is empty. The validator accepts it, because the route search goes
## from the last truck onto the receiver and the receiver carries the runner
## to the line (a leap through the gate off it). NEGATIVE: with no route, or
## with the receiver never released (it carries nobody to the line), the empty
## leaf still fails; with no receiver word the old rule (nothing parked on the
## leaf) stands.
func _empty_leaf() -> void:
	var def := LevelBuilder.from_script(EMPTY)
	ok(LevelBuilder.problems(def).is_empty(), "the empty-leaf fixture is sound: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var eg := plan.live_trace().endgame
	ok(eg != null, "the empty-leaf plan raises the lift")
	if eg == null:
		return
	var parked: Array = []
	for v: Dictionary in eg.frames[-1].vehicles:
		if float(v.s) > plan.lift.pivot and float(v.s) < plan.lift.tip() and float(v.v) <= 0.01:
			parked.append(v.id)
	var logged := {}
	for e: Dictionary in eg.log:
		logged[String(e.what)] = String(e.get("id", ""))
	ok(parked.is_empty() and logged.get("lift_last", "") == "s1.start#0" and logged.get("lift_fall", "") == "s1.start#0",
		"the start van is the last truck and falls; at the end nothing stands on the leaf: %s %s" % [parked, logged])
	var texts := _rule2(plan)
	has_text(texts, "the finale is proven", "the validator accepts the empty leaf: the route goes from the last truck to the receiver and over the line")
	ok(not texts.any(func(t: String) -> bool: return t.contains("parks no vehicle on the leaf")), "and does not ask for a vehicle parked on the leaf")
	for f: Dictionary in plan.lift.last_findings(eg):
		ok(bool(f.ok), "validator, empty leaf: %s" % f.text)
	ok(not bool(plan.lift.empty_leaf(eg, []).get("ok", true)), "NEGATIVE: an empty leaf with no route to the receiver fails")
	var far := LevelBuilder.from_script(EMPTY)
	far.data.events = (far.data.events as Array).filter(func(e: Dictionary) -> bool: return String(e.id) != "e_far")
	var fp := LevelPlan.make(far, "standard")
	var far_texts := _rule2(fp, false)
	has_text(far_texts, "no route found goes from the last truck onto a receiver",
		"NEGATIVE: with the receiver never released (parked past the tip, it carries nobody to the line) the empty leaf fails")
	var none := LevelBuilder.from_script(EMPTY)
	none.data.road.lift.erase("receivers")
	has_text(_rule2(LevelPlan.make(none, "standard"), false), "parks no vehicle on the leaf",
		"NEGATIVE: with no receiver word the old rule stands: nothing parked on the leaf fails")

## The texts of the validator's rule 2 (reachable) on a plan; `passed`: the empty-leaf finding's verdict wanted.
func _rule2(plan: LevelPlan, passed := true) -> Array:
	var r: Dictionary = LevelValidator._reachable(LevelValidator.Run.new(plan))
	var texts: Array = []
	for f: Dictionary in r.findings:
		texts.append(String(f.text))
		if String(f.text).contains("the leaf is empty") or String(f.text).contains("parks no vehicle"):
			ok(bool(f.ok) == passed, "the leaf finding is %s: %s" % ["passed" if passed else "failed", f.text])
	return texts

## An ordinary transfer's flight meets the leaf at its angle at each moment
## (Last Exit: a hop off a roof low on the leaf toward the
## receiver doubled into the rising tip). A hop the reach model allows, from
## a van standing low on the leaf to the parked receiver, is refused by the
## route search's leaf check with the leaf at 20 degrees, and not while the
## leaf has barely moved; the crest van's own hop is never refused.
func _leaf_in_the_way(plan: LevelPlan, eg: LevelTrace, fall_t: float) -> void:
	var lift := plan.lift
	var runner := LevelRoutes.fast(4)
	var early := {}
	var steep := {}
	var parked := {}        # the last frame with the crest van at its station and the receiver still parked
	for frame: Dictionary in eg.frames:
		var u := float(frame.t) - eg.lift_t0
		if early.is_empty() and u >= lift.delay + 0.05:
			early = frame
		if steep.is_empty() and float(frame.lift) >= deg_to_rad(20.0):
			steep = frame
		var c: Dictionary = (frame.by_id as Dictionary).get(CREST, {})
		var f: Dictionary = (frame.by_id as Dictionary).get(FAR, {})
		if float(frame.t) < fall_t - 1.0 and not c.is_empty() and float(c.v) < 0.05 and not f.is_empty() and float(f.v) < 0.05:
			parked = frame
	ok(not early.is_empty() and not steep.is_empty() and not parked.is_empty(),
		"the recording has the leaf just moving, at 20 degrees, and the crest van and the receiver both standing")
	if early.is_empty() or steep.is_empty() or parked.is_empty():
		return
	var far: Dictionary = (parked.by_id as Dictionary)[FAR]
	var refused := []
	var allowed_early := 0
	var u0 := lift.pivot + 3.0
	while u0 < lift.tip() - 6.0:
		# A van standing low on the leaf, as a rerouted roof would.
		var low := {"id": "low", "kind": "van", "s": u0, "v": 0.0, "side": float(far.side), "off": false, "wreck": false}
		if _hop(lift, steep, low, far, runner, eg) == "refused":
			refused.append(snappedf(u0, 0.1))
			if _hop(lift, early, low, far, runner, eg) == "clear":
				allowed_early += 1
		u0 += 1.0
	ok(not refused.is_empty(), "a Flow 4 hop from a van low on the leaf to the receiver that the reach model allows runs into the leaf at 20 degrees and is refused (vans at %s m)" % [refused])
	ok(allowed_early > 0, "the same hop is not refused while the leaf has barely moved (%d of %d)" % [allowed_early, refused.size()])
	var c: Dictionary = (parked.by_id as Dictionary)[CREST]
	ok(_hop(lift, parked, c, far, runner, eg) == "clear",
		"the hop from the crest van over the tip to the receiver is clear of the leaf (%.1f degrees)" % rad_to_deg(float(parked.lift)))

## "clear": the reach model allows the hop and its flight is clear of the
## leaf; "refused": allowed, but it runs into the leaf; "no reach": not allowed.
func _hop(lift: LevelLift, frame: Dictionary, v: Dictionary, b: Dictionary, runner: Dictionary, eg: LevelTrace) -> String:
	var pair := LevelLift.posed(lift, frame, v, b, runner)
	var w := LevelReach.transfer(pair[0], pair[1], float(runner.speed), bool(runner.double), float(runner.margin), float(runner.edge))
	if not bool(w.ok):
		return "no reach"
	return "refused" if LevelLift.flight_hit(eg, frame, v, b, w, runner) else "clear"

## The bot's flight check (BotWorld.flight_blocked) with the leaf at 20
## degrees or more in the game: a jump off a roof low on the leaf toward the
## receiver runs into it; the same jump off a roof at the crest does not.
func _bot_leaf(bot: LevelBot, run: LevelRun) -> String:
	var lift := run.plan.lift
	var th := run.lift_bridge.theta
	var hinge_y := run.road.path.point(lift.pivot).y
	var roof := 2.6
	var d := 0.0
	var vel := Vector2(LevelTuning.along(14.0), 0.0)
	var low_u := 4.0
	var low := bot._w.flight_blocked(Vector2(lift.pivot + low_u * cos(th), d), hinge_y + low_u * sin(th) + roof, Player.JUMP_SPEED, vel, 1.0)
	var top_u := lift.length - 0.5
	var high := bot._w.flight_blocked(Vector2(lift.pivot + top_u * cos(th), d), hinge_y + top_u * sin(th) + roof, Player.JUMP_SPEED, vel, 1.0)
	if not low.contains("rising leaf"):
		return "from 4 m up the leaf at %.1f degrees: %s" % [rad_to_deg(th), low]
	if high.contains("rising leaf"):
		return "from the crest at %.1f degrees: %s" % [rad_to_deg(th), high]
	return "ok"

## The bot from the start, watching the crest van's body.
func _bot_run() -> void:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(LEVEL, "standard")
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	bot.max_restarts = 0
	var run := game.course as LevelRun
	var dropped := false
	var lowest := INF
	var fell_t := -1.0
	var ticks := 0
	var after := 0          # ticks watched since the run ended: the truck may still be falling
	var leaf_checked := ""
	while ticks < int(LIMIT_SECONDS * 120.0) and after < 480:
		await physics_frame
		ticks += 1
		if bot.stopped or game.state == Game.State.FINISHED:
			after += 1
			if lowest < -8.0 or fell_t < 0.0:
				break
		if run == null or run.sim == null:
			continue
		if leaf_checked == "" and run.lift_bridge != null and run.lift_bridge.theta >= deg_to_rad(20.0):
			leaf_checked = _bot_leaf(bot, run)
		if fell_t < 0.0 and run.sim.find(CREST).has(LevelLift.FALLING):
			fell_t = run.sim.time
		var body := run.body_of(CREST)
		if body != null and is_instance_valid(body):
			dropped = dropped or body.has_meta("lift_dropped")
			if dropped:
				lowest = minf(lowest, body.global_position.y - run.road.path.point(run.plan.lift.tip()).y)
	ok(leaf_checked == "ok", "the bot's flight check knows the rising leaf: %s" % leaf_checked)
	var r := bot.result()
	var log: Array = bot.log
	print("  run lift_last_truck: %s" % JSON.stringify(_brief(r)))
	ok(bool(r.finished), "the bot finishes the fixture from the start: %s" % JSON.stringify(_brief(r)))
	var takeoffs := log.filter(func(e: Dictionary) -> bool: return String(e.what) == "takeoff")
	var leap := takeoffs.filter(func(e: Dictionary) -> bool: return String(e.from).begins_with(CREST) and String(e.to).begins_with(FAR))
	ok(not leap.is_empty(), "the bot leaves from the last truck for the receiver: %s" % JSON.stringify(takeoffs.slice(-3)))
	var landed := log.filter(func(e: Dictionary) -> bool: return String(e.what) == "landed" and String(e.get("on", "")).begins_with(FAR))
	ok(not landed.is_empty(), "and lands on the receiver: %s" % JSON.stringify(landed))
	ok(fell_t > 0.0 and dropped and lowest < -4.0,
		"the last truck falls in the game: it starts at %.1f s, leaves the leaf and goes %.1f m below the tip's road height" % [fell_t, -lowest])
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
