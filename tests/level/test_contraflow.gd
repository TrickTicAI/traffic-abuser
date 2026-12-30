## Oncoming traffic (LevelOncoming), on World 1 level 6 "Contraflow": flows
## with a negative speed in the plan, the two head-ons at their crossovers,
## the lane that flips, the wrecks of an earlier crash, the truck that comes
## to rest across the road; and the same in the running game: real bodies
## that face and drive the other way in their lane, nothing wrecked that
## should not be, the broadside truck across lanes 2 to 4. Reads state only.
##
## The suite's form is the plan checks and one short stretch of the running
## game (a lane 4 van ridden from 1,120 m to its stop behind the truck: about
## ten seconds of game). TA_CONTRAFLOW_FULL=1 first rides a lane 3 van past
## both crossovers, for the head-ons as real bodies, and starts the last
## stretch from further back.
extends "res://tests/level/check.gd"

const LEVEL := "res://tests/level/fixtures/build2/06_contraflow.gd"
const TICK := 1.0 / 120.0

func _initialize() -> void:
	await process_frame
	var def := LevelBuilder.from_script(LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "Contraflow is sound: %s" % [LevelBuilder.problems(def)])
	var w := LevelCatalog.LANE_WIDTH

	# ---- the plan ----------------------------------------------------------------------
	var on1: Dictionary = def.find("flows", "on1")
	var on3: Dictionary = def.find("flows", "on3")
	ok(float(on1.speed) < 0.0 and int(on1.lane) == 1 and LevelOncoming.is_flow(on1), "lane 1 is an oncoming flow: a negative speed (%.0f m/s)" % float(on1.speed))
	ok(float(on3.speed) < 0.0 and int(on3.lane) == 3, "and so is lane 3's (%.0f m/s)" % float(on3.speed))
	var bad := LevelBuilder.new()
	bad.level("bad", "Bad").stars(30.0, 60.0, 90.0)
	bad.road().lanes(2).straight(900)
	bad.finish(800)
	bad.section("s1").at(40)
	bad.vehicle("v0", "van", 2, 40, 20)
	bad.start_on("v0", 0)
	bad.flow("wrong").lane(1).kinds(["van"]).speed(-18).gap(30).front(300).count(3).swerve(400, 2)
	has_text(LevelBuilder.problems(bad.build()), "oncoming flow", "an oncoming flow with a behaviour of your traffic is refused")

	var plan := LevelPlan.make(def, "standard")
	var live := plan.live_trace()
	var f0: Dictionary = live.frame_at(0.0)
	var f2: Dictionary = live.frame_at(2.0)
	var coming := 0
	var wrong := 0
	var moved := 0.0
	for v: Dictionary in f0.vehicles:
		if not v.get("on", false):
			continue
		coming += 1
		if float(v.v) > -17.0 or absf(float(v.side) - def.lane_offset(float(int(v.lane)))) > 0.05 or not [1, 3].has(int(v.lane)):
			wrong += 1
		if (f2.by_id as Dictionary).has(v.id):
			moved = float(v.s) - float(f2.by_id[v.id].s)
	ok(coming >= 30 and wrong == 0, "at the start %d vehicles drive down the road at 18 m/s in lanes 1 and 3 (%d do not)" % [coming, wrong])
	near(moved, 36.0, 0.5, "one of them is 36 m further down the road two seconds later")
	var ahead_of := 0
	for v: Dictionary in f0.vehicles:
		if v.get("on", false) and String(v.flow) == "on1" and int(v.k) == 1:
			ahead_of = 1 if float(v.s) > float(f0.by_id["on1#0"].s) else -1
	ok(ahead_of == 1, "vehicle 0 of an oncoming flow is the one furthest down the road: vehicle 1 is behind it, up the road")

	# The two head-ons, at their crossovers and their times.
	var hits := {}
	var horns := {}
	var jinks := {}
	var settled := -1.0
	var overlaps := 0
	for e: Dictionary in live.log:
		match String(e.what):
			"headon":
				hits[String(e.hazard)] = e
			"horn":
				horns[String(e.why)] = e
			"jink":
				jinks[String(e.why)] = e
			"broadside":
				settled = float(e.t)
			"overlap":
				overlaps += 1
	ok(hits.has("ho_1") and hits.has("ho_2"), "both head-ons happen on the plan")
	if hits.has("ho_1") and hits.has("ho_2"):
		ok(float(hits.ho_1.s) > 300.0 and float(hits.ho_1.s) <= 340.0, "the first within 40 m before its crossover at 340 m (%.0f m)" % float(hits.ho_1.s))
		ok(float(hits.ho_2.s) > 470.0 and float(hits.ho_2.s) <= 510.0, "the second before its crossover at 510 m (%.0f m)" % float(hits.ho_2.s))
		ok(float(hits.ho_1.t) < plan.ref_time(340.0) and float(hits.ho_2.t) > plan.ref_time(470.0) and float(hits.ho_2.t) < plan.ref_time(640.0),
			"the first while the three-star runner is still short of it, the second as they pass (%.1f s and %.1f s)" % [float(hits.ho_1.t), float(hits.ho_2.t)])
		near(float(horns.ho_2.until) - float(horns.ho_2.from), 2.0, 0.01, "the second truck's horn starts 2.0 s before it leaves its lane")
		ok(float(hits.ho_2.t) - float(horns.ho_2.from) >= 2.5, "and it is %.1f s from the horn to the crash" % (float(hits.ho_2.t) - float(horns.ho_2.from)))
		near(float(jinks.ho_2.t), float(horns.ho_2.until), 0.15, "it leaves lane 1 at the crossover")
		var crasher: Dictionary = live.frame_at(float(hits.ho_2.t) + 1.0).by_id[String(hits.ho_2.id)]
		ok(bool(crasher.wreck) and absf(float(crasher.side) - def.lane_offset(2.0)) < 0.6 and absf(float(crasher.v)) < 0.1,
			"it ends a wreck standing in lane 2")
		var victim := String(hits.ho_2.why).trim_prefix("hits ")
		ok(LevelRoutes.killed_by(plan, live.frame_at(float(hits.ho_2.t)), live.frame_at(float(hits.ho_2.t)).by_id[victim],
			LevelCatalog.VEHICLES[String(live.frame_at(float(hits.ho_2.t)).by_id[victim].kind)], LevelRoutes.safe()) != "",
			"a runner standing on what it hits (%s) is killed" % victim)
	var easy_horn := 0.0
	var brutal_horn := 0.0
	for e: Dictionary in LevelPlan.make(def, "easy").live_trace().log:
		if String(e.what) == "horn" and String(e.why) == "ho_2":
			easy_horn = float(e.until) - float(e.from)
	for e: Dictionary in LevelPlan.make(def, "brutal").live_trace().log:
		if String(e.what) == "horn" and String(e.why) == "ho_2":
			brutal_horn = float(e.until) - float(e.from)
	ok(absf(easy_horn - 3.0) < 0.01 and absf(brutal_horn - 1.5) < 0.01, "Easy gives 3.0 s of horn and Brutal 1.5 s (%.1f, %.1f)" % [easy_horn, brutal_horn])
	# Traffic behind a crash stops and stays stopped.
	var behind := 0
	var moving := 0
	for v: Dictionary in live.frame_at(40.0).vehicles:
		if int(v.lane) == 2 and not v.get("on", false) and not bool(v.wreck) and float(v.s) < 330.0:
			behind += 1
			if absf(float(v.v)) > 0.05:
				moving += 1
	ok(behind >= 10 and moving == 0, "lane 2 behind the first crash is stopped and stays stopped (%d vehicles, %d moving at 40 s)" % [behind, moving])

	# The lane flip: lane 3 holds none of your traffic past 600 m, and oncoming traffic from 700 m.
	var yours := 0
	var theirs := 0
	var v0_lane := 0
	var early := 0
	for t: float in [24.0, 30.0, 36.0]:
		for v: Dictionary in live.frame_at(t).vehicles:
			if int(v.lane) == 3 and float(v.s) > 600.0 and float(v.s) < 1280.0 and not v.has("fixture"):
				if v.get("on", false):
					theirs += 1
				else:
					yours += 1
	for v: Dictionary in live.frame_at(plan.ref_time(690.0)).vehicles:
		if v.get("on", false) and int(v.lane) == 3 and float(v.s) < 700.0:
			early += 1
	v0_lane = int(live.frame_at(32.0).by_id["v0#0"].lane)
	ok(yours == 0 and theirs >= 10, "past 600 m lane 3 carries only oncoming traffic (%d of yours, %d of theirs seen)" % [yours, theirs])
	ok(early == 0, "none of it is below 700 m before the three-star runner gets there")
	ok(v0_lane == 4, "the start van has been merged right into lane 4")

	# The wrecks of an earlier crash in lane 2, and the flatbeds stopped behind them.
	var pile: Array = []
	var queue_front := -INF
	for v: Dictionary in live.frame_at(45.0).vehicles:
		if String(v.flow) == "ho_pile":
			pile.append(v)
		elif int(v.lane) == 2 and not v.get("on", false) and float(v.s) > 600.0 and float(v.s) < 860.0:
			queue_front = maxf(queue_front, float(v.s) + float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5)
	var pile_back := INF
	var pile_front := -INF
	for v: Dictionary in pile:
		pile_back = minf(pile_back, float(v.s) - float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5)
		pile_front = maxf(pile_front, float(v.s) + float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5)
	ok(pile.size() == 3 and absf(pile_front - 860.0) < 0.01 and bool(pile[0].wreck) and bool(f0.by_id[String(pile[0].id)].wreck),
		"three wrecks stand in lane 2 up to 860 m from the first moment")
	near(pile_back - queue_front, 3.0, 0.3, "the flatbeds have stopped 3 m behind them")

	# The broadside: a truck of its own comes down lane 1, turns at 1,330 m and stands across the road at 1,285 m.
	var fire := plan.ref_time(1150.0)
	ok(horns.has("broadside") and absf(float(horns.broadside.from) - fire) < 0.15, "its horn starts as the three-star runner passes 1,150 m (%.1f s)" % fire)
	near(settled - fire, 5.0, 0.2, "it stands 2.5 s of horn and 2.5 s of slide later")
	var last: Dictionary = live.frame_at(settled + 8.0)
	var slabs := {}
	for v: Dictionary in last.fixtures:
		if String(v.flow) == "broadside":
			slabs[int(v.lane)] = v
	ok(slabs.size() == 4, "from then it is a fixed place to stand in every lane (%d)" % slabs.size())
	if slabs.size() == 4:
		near(float(slabs[4].s) - float(LevelCatalog.VEHICLES[String(slabs[4].kind)].length) * 0.5, 1285.0, 0.05, "its near face is at 1,285 m")
		ok(String(slabs[2].kind) == LevelOncoming.SLAB_DECK and String(slabs[3].kind) == LevelOncoming.SLAB_DECK and String(slabs[4].kind) == LevelOncoming.SLAB_DECK,
			"its deck is over lanes 2 to 4")
	var stop_front := -INF
	var still := true
	for v: Dictionary in last.vehicles:
		if int(v.lane) == 4 and not v.has("fixture") and float(v.s) < 1285.0 and float(v.s) > 1200.0:
			stop_front = maxf(stop_front, float(v.s) + float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5)
			still = still and absf(float(v.v)) < 0.05
	near(1285.0 - stop_front, 3.0, 0.6, "lane 4's traffic has stopped 3 m short of it")
	ok(still, "and stands")
	ok(overlaps == 0, "no vehicle of the plan drives into another outside the head-ons (%d)" % overlaps)
	ok(not bool(LevelRoutes.search(live, "v0#0", 0.0, LevelRoutes.idle(0)).finished), "a rider who never jumps does not finish")
	var safe := LevelRoutes.search(live, "v0#0", 0.0, LevelRoutes.safe())
	ok(bool(safe.finished) and String((safe.transfers as Array).back().to).contains("gate"), "the safe line ends with a leap through the gate from the truck's deck")

	# Reach: an oncoming roof can be landed on, and carries its rider back down the road.
	var mine := {"id": "a", "kind": "van", "s": 400.0, "side": def.lane_offset(2.0), "v": 16.0}
	var theirs_van := {"id": "b", "kind": "van", "s": 420.0, "side": def.lane_offset(1.0), "v": -18.0, "on": true}
	var hop := LevelReach.transfer(mine, theirs_van, 10.0, true, 0.9, 0.3)
	ok(bool(hop.ok), "from a lane 2 roof an oncoming lane 1 roof 20 m ahead can be landed on (it comes to meet the jump)")
	var rider := ""
	for v: Dictionary in f0.vehicles:
		if v.get("on", false) and int(v.lane) == 1 and float(v.s) > 300.0 and float(v.s) < 400.0:
			rider = String(v.id)
	var ride := LevelRoutes.search(live, rider, 0.0, LevelRoutes.idle(0))
	ok(not bool(ride.finished) and String(ride.end).contains("out of the level"), "a rider who stays on one is carried out of the level the wrong way: %s" % ride.end)
	var carrier := {"id": "c", "kind": "carrier", "s": 400.0, "side": def.lane_offset(1.0), "v": -18.0, "on": true}
	var deck_front := INF
	for top: Array in LevelOncoming.tops_of(carrier):
		if float(top[2]) > 3.7:
			deck_front = minf(deck_front, float(top[0]))
	near(deck_front, -9.0, 0.01, "an oncoming carrier's upper deck is over its front, which is its low end")
	# A jump across a lane is hit by what comes down it.
	var from := {"id": "a", "kind": "flatbed", "s": 800.0, "side": def.lane_offset(2.0), "v": 18.0}
	var to := {"id": "b", "kind": "van", "s": 806.0, "side": def.lane_offset(4.0), "v": 16.0}
	var across := LevelReach._between(from, to, LevelCatalog.VEHICLES.flatbed.tops[0], LevelCatalog.VEHICLES.van.tops[0], 13.0, true, 1.0, 0.1)
	ok(bool(across.ok) and across.has("pa"), "from a lane 2 flatbed deck (1.4 m) to a lane 4 van roof: in reach, low over lane 3")
	var truck := {"id": "x", "kind": "carrier", "s": 0.0, "side": def.lane_offset(3.0), "v": -18.0, "on": true, "off": false}
	var hit_at := 0
	var clear_at := 0
	var s := 780.0
	while s <= 900.0:
		truck.s = s
		if LevelOncoming.flight_hit({"vehicles": [from, to, truck]}, from, to, across) == "x":
			hit_at += 1
		else:
			clear_at += 1
		s += 2.0
	var high := LevelReach._between(to, from, LevelCatalog.VEHICLES.van.tops[0], LevelCatalog.VEHICLES.flatbed.tops[0], 13.0, true, 1.0, 0.1)
	truck.s = 815.0
	ok(bool(high.ok) and LevelOncoming.flight_hit({"vehicles": [from, to, truck]}, to, from, high) == "", "the other way, from the van's roof, the jump is over the carrier's top all the way across")
	ok(hit_at >= 5 and clear_at >= 20, "an oncoming carrier in lane 3 hits that jump from some places and not from others (%d of %d two-metre steps)" % [hit_at, hit_at + clear_at])

	# ---- the same level at every movement preset ---------------------------------------------
	# A faster preset drives the traffic faster and makes the jump longer, by different
	# amounts, and vehicles stay the size they are. The spaces a runner jumps, the truck,
	# the drivers behind it and the gate are placed from the preset's own numbers, so it is
	# the same level at each: plan checks only.
	for preset: String in Tuning.PRESETS:
		Tuning.pin(Tuning.of(preset))
		_spaces(preset)
		_ending(preset)
	Tuning.pin(Tuning.of("first"))

	# ---- the running game: the start van ridden, idle, to the broadside -------------------------
	var lab := Lab.make(self)
	var run := LevelRun.create(LEVEL)
	ok(run.problems.is_empty(), "Contraflow loads in the game: %s" % [run.problems])
	root.add_child(run)
	run.build()
	ok(run.oncoming != null and run.oncoming.road.lanes == 4, "the game has a road for the oncoming traffic")
	if run.oncoming != null:
		var worst_line := 0.0
		for at: float in [0.0, 300.0, 420.0, 700.0, 980.0, 1300.0]:
			var a := run.road.frame(at, 1.8).origin
			var b := run.oncoming.road.frame(run.oncoming.length - at, -1.8).origin
			worst_line = maxf(worst_line, a.distance_to(b))
		ok(worst_line < 0.01, "it is the same line laid end to start (off by %.4f m at most)" % worst_line)
	var full := OS.get_environment("TA_CONTRAFLOW_FULL") != ""
	var last_from := 900.0 if full else 1120.0          # the last stretch starts on the lane 4 van nearest below this
	var mount: Vehicle = null
	var player: Player = null
	if full:
		# First the crossovers: the runner stands on the front van of the lane 3 convoy.
		run.place(0)
		mount = run.body_of("l3#0")
	else:
		run.place(1)
		mount = _lane_4_van(run, last_from)
	player = lab.spawn_player(mount.global_transform * (mount.stand_point() + Vector3.UP * 0.01), 0.0, mount.linear_velocity)
	player.kill_height = -1000.0
	run.player_s = run.place_of(mount).x
	run.begin()
	var seen := {}
	var wrecks := {}
	var worst_facing := -1.0
	var worst_side := 0.0
	var slowest := -INF
	var crossed_seen := false
	var guard := 0
	var done_at := -1
	var part := 1 if full else 2
	var game_hits := {}
	var rode := true
	while guard < 9000 and (done_at < 0 or guard < done_at + 240):
		await physics_frame
		run.tick(player, TICK)
		guard += 1
		if part == 1 and (run.plan_time > 30.0 or (game_hits.size() == 2 and run.plan_time > float(game_hits.ho_2.t) + 2.0)):
			# Then the last stretch: from the checkpoint, on a lane 4 van well up the road.
			rode = player.alive and player.ground == mount
			part = 2
			run.place(1)
			mount = _lane_4_van(run, last_from)
			player = lab.spawn_player(mount.global_transform * (mount.stand_point() + Vector3.UP * 0.01), 0.0, mount.linear_velocity)
			player.kill_height = -1000.0
			run.player_s = run.place_of(mount).x
			continue
		if part == 1:
			for e: Dictionary in run.sim.log:
				if String(e.what) == "headon":
					game_hits[String(e.hazard)] = e
		if done_at < 0 and part == 2:
			for v: Dictionary in run.sim.vehicles:
				if v.has("settled"):
					done_at = guard
		if guard % 6 != 0:
			continue
		for id: String in run.bodies:
			var body := run.body_of(id)
			if body == null:
				continue
			var pv := run.sim.find(id)
			if body.is_wreck:
				wrecks[id] = "%s at %.0f m" % [body.wreck_reason, run.place_of(body).x]
			if not body.has_meta("oncoming") or pv.is_empty() or body.is_wreck or pv.has("slide"):
				continue
			var at := run.place_of(body)
			var along := run.road.path.forward(at.x)
			var facing := (-body.global_transform.basis.z).dot(along)
			if pv.has("cross") and pv.has("crossed"):
				crossed_seen = true
				continue
			if absf(at.x - run.player_s) > LevelRun.RAILS_BEYOND or absf(float(pv.cruise)) < 17.0:
				continue             # only those with wheels on the road and a clear lane are judged
			seen[id] = true
			worst_facing = maxf(worst_facing, facing)
			if not pv.has("cross"):
				worst_side = maxf(worst_side, absf(at.y - def.lane_offset(float(int(pv.lane)))))
			slowest = maxf(slowest, body.linear_velocity.dot(along))
	var meant := {"broadside#0": true}
	for hid: String in game_hits:
		meant[String(game_hits[hid].id)] = true
		meant[String(game_hits[hid].why).trim_prefix("hits ")] = true
	for id: String in wrecks:
		if id.begins_with("ho_pile#"):
			meant[id] = true
	var stray := {}
	for id: String in wrecks:
		if not meant.has(id):
			stray[id] = wrecks[id]
	if full:
		ok(rode, "the runner rode a lane 3 van past both crossovers")
	ok(player.alive and player.ground == mount, "the runner rode a lane 4 van to %.0f m" % run.player_s)
	ok(seen.size() >= (12 if full else 5), "oncoming trucks drove past on their wheels (%d seen within %d m)" % [seen.size(), int(LevelRun.RAILS_BEYOND)])
	ok(worst_facing < -0.95, "every one of them faced down the road (the least so: %.3f of the road's direction)" % worst_facing)
	ok(slowest < -10.0, "and drove down it (the slowest at %.1f m/s)" % slowest)
	ok(worst_side < 0.6, "in the lane the plan has it in (off by %.2f m at most)" % worst_side)
	if full:
		ok(crossed_seen, "one was seen swinging out of lane 1 at a crossover")
		ok(game_hits.has("ho_1") and game_hits.has("ho_2"), "both head-ons happened in the game (%s)" % [game_hits.keys()])
	ok(stray.is_empty(), "nothing is a wreck but the vehicles of the head-ons, the pile and the broadside: %s (the head-ons: %s)" % [stray, game_hits])
	var truck_body := run.body_of("broadside#0")
	ok(done_at > 0 and truck_body != null, "the broadside truck came to rest (tick %d)" % done_at)
	if truck_body != null:
		var place := run.place_of(truck_body)
		var along := run.road.path.forward(place.x)
		var nose := -truck_body.global_transform.basis.z
		ok(absf(nose.dot(along)) < 0.05 and nose.dot(run.road.path.right(place.x)) > 0.99, "it stands square across the road, its cab to the right")
		ok(place.y - truck_body.half_length <= def.lane_offset(2.0) - w * 0.5 + 0.1 and place.y + truck_body.half_length >= def.lane_offset(4.0) + w * 0.5 - 0.1,
			"across lanes 2 to 4 (from %.1f to %.1f m right of the line; they are %.1f to %.1f)" % [place.y - truck_body.half_length, place.y + truck_body.half_length,
			def.lane_offset(2.0) - w * 0.5, def.lane_offset(4.0) + w * 0.5])
		near(place.x - 1.3, 1285.0, 0.2, "its near face at 1,285 m")
		ok(truck_body.freeze and truck_body.linear_velocity.length() < 0.01, "and it does not move")
	var deck := run.body_of("broadside.l4#0")
	ok(deck is LevelFixture and deck.collision_layer == Layers.STATIC_SAFE, "its deck over lane 4 is a place to stand")
	ok(run.player_s < 1285.0 and not run.get("_done"), "the rider's van stopped short of it (%.0f m): riding does not finish" % run.player_s)
	run.place(1)
	ok(run.body_of("broadside.l4#0") == null and (deck == null or deck.collision_layer == 0), "after a restart at the checkpoint the truck is not there yet")
	lab.release_all()
	done()

## The spaces between the level's flows at the movement preset in force: each
## is a gap from the vehicle before it, as large as the jump allows, wherever
## the preset's traffic scale has put the flows' far ends.
func _spaces(preset: String) -> void:
	var def := LevelBuilder.from_script(LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "%s: Contraflow is sound: %s" % [preset, LevelBuilder.problems(def)])
	var flows := {}
	for f: Dictionary in def.data.flows:
		flows[String(f.id)] = f
	var rear := func(id: String) -> float: return float(flows[id].front) - LevelBuilder.span(flows[id])
	near(rear.call("l2f") - float(flows.l2.front), LevelTuning.gap(5.0), 0.01, "%s: the flatbeds are one gap ahead of lane 2's vans" % preset)
	near(float(flows.catch.front) - 5.0 - float(flows.l4b.front), LevelTuning.gap(10.0), 0.01, "%s: the hole in lane 4 before the sweeper is 10 m of the base preset's jump" % preset)
	near(rear.call("l4c") - float(flows.catch.front), LevelTuning.gap(5.5), 0.01, "%s: and 5.5 m after it" % preset)
	near(rear.call("v0") - float(flows.l3_tail.front), LevelTuning.gap(4.0), 0.01, "%s: the two vans behind the start van are one gap behind it" % preset)
	near(rear.call("l3") - float(flows.v0.front), LevelTuning.gap(4.0), 0.01, "%s: the convoy is one gap ahead of it" % preset)
	var easy: Dictionary = LevelDef.with_variant(flows.catch, "easy")
	var easy_far: Dictionary = LevelDef.with_variant(flows.l4c, "easy")
	near(float(easy.front) - 5.0 - float(flows.l4b.front), LevelTuning.gap(8.0), 0.01, "%s: on Easy the hole is 8 m before the sweeper" % preset)
	near(float(easy_far.front) - LevelBuilder.span(easy_far) - float(easy.front), LevelTuning.gap(3.5), 0.01, "%s: and 3.5 m after it" % preset)
	ok(float(flows.l4c.front) <= LevelTuning.along(864.5) + 0.01 and float(flows.l4c.front) > LevelTuning.along(864.5) - 12.5,
		"%s: lane 4's long queue still reaches the place its front is written at (%.0f m, written %.0f m)" % [preset, float(flows.l4c.front), LevelTuning.along(864.5)])
	# The convoy is merged into lane 4's long space, which closes on it at both ends.
	var plan := LevelPlan.make(def, "standard")
	var merged: Dictionary = plan.live_trace().frame_at(36.0)
	var by_id: Dictionary = merged.by_id
	var lead: Dictionary = by_id.get("l3#0", {})
	var ahead: Dictionary = by_id.get("l4b#%d" % (int(flows.l4b.count) - 1), {})
	var last: Dictionary = by_id.get("l3_tail#1", {})
	var behind: Dictionary = by_id.get("l4a#0", {})
	ok(not lead.is_empty() and not ahead.is_empty() and not last.is_empty() and not behind.is_empty(), "%s: the convoy and lane 4's vans on both sides of it are on the road at 36 s" % preset)
	if lead.is_empty() or ahead.is_empty() or last.is_empty() or behind.is_empty():
		return
	ok(def.lane_at(float(lead.side)) == 4 and def.lane_at(float(last.side)) == 4, "%s: the whole convoy has been merged into lane 4 by then" % preset)
	var front_gap := float(ahead.s) - float(lead.s) - 7.0
	var rear_gap := float(last.s) - float(behind.s) - 7.0
	ok(front_gap > 2.0 and front_gap < LevelTuning.gap(4.61) + 0.5, "%s: lane 4 has closed to a van's gap ahead of the convoy (%.1f m)" % [preset, front_gap])
	ok(rear_gap > LevelTuning.gap(5.17) - 0.5 and rear_gap < LevelTuning.gap(5.17) + 2.5, "%s: and behind it (%.1f m)" % [preset, rear_gap])

## The plan's ending at the movement preset in force (see _initialize).
func _ending(preset: String) -> void:
	var def := LevelBuilder.from_script(LEVEL)
	var plan := LevelPlan.make(def, "standard")
	var live := plan.live_trace()
	var k := LevelTuning.traffic()
	var pace := absf(float(def.find("flows", "on1").speed))
	var horn_t := -1.0
	var slide_t := -1.0
	var rest_t := -1.0
	var crashes: Array = []
	for e: Dictionary in live.log:
		match String(e.what):
			"horn":
				if String(e.why) == "broadside":
					horn_t = float(e.t)
			"slide":
				slide_t = float(e.t)
			"broadside":
				rest_t = float(e.t)
			"overlap", "pileup":
				if horn_t >= 0.0:
					crashes.append("%s %s at %.1f s" % [e.id, e.why, float(e.t)])
	ok(horn_t > 0.0 and slide_t > horn_t and rest_t > slide_t, "%s: the truck sounds its horn, turns and comes to rest (%.1f, %.1f, %.1f s)" % [preset, horn_t, slide_t, rest_t])
	if rest_t < 0.0:
		return
	var coming: Dictionary = (live.frame_at(horn_t + 1.0).by_id as Dictionary).get("broadside#0", {})
	near(absf(float(coming.get("v", 0.0))), pace, 0.05, "%s: it comes down lane 1 at the lane's own pace (the setting the level leaves alone is scaled with the traffic)" % preset)
	ok(crashes.is_empty(), "%s: from its horn on no vehicle of the plan runs into another: %s" % [preset, crashes])
	# The slide starts faster than the lane drives: nothing is ahead of the truck for it to catch.
	var caught: Array = []
	var through: Array = []
	var t := slide_t
	var end := live.end_time()
	var slab_s := float(LevelTuning.along(1285.0)) + LevelOncoming.SLAB_DEPTH * 0.5
	while t <= end:
		var frame: Dictionary = live.frame_at(t)
		var truck: Dictionary = (frame.by_id as Dictionary).get("broadside#0", {})
		for v: Dictionary in frame.vehicles:
			if not v.get("on", false) or int(v.lane) != 1 or String(v.id) == "broadside#0":
				continue
			var half := float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5
			if t < rest_t and not truck.is_empty() and absf(float(v.s) - float(truck.s)) < half + float(LevelCatalog.VEHICLES[String(truck.kind)].length) * 0.5:
				caught.append("%s at %.1f s" % [v.id, t])
			if t >= rest_t and absf(float(v.s) - slab_s) < half + LevelOncoming.SLAB_DEPTH * 0.5 - 0.05:
				through.append("%s at %.1f s" % [v.id, t])
		t += 0.1
	ok(caught.is_empty(), "%s: the sliding truck catches up with no oncoming vehicle: %s" % [preset, caught.slice(0, 4)])
	ok(through.is_empty(), "%s: no oncoming vehicle drives into the truck where it lies: %s" % [preset, through.slice(0, 4)])
	# The drivers behind it stand in a queue on its far side.
	var last: Dictionary = live.frame_at(end)
	var nearest := INF
	var standing := 0
	var moving := 0
	for v: Dictionary in last.vehicles:
		if v.get("on", false) and int(v.lane) == 1 and not v.has("fixture") and float(v.s) > slab_s and float(v.s) < slab_s + 60.0 and String(v.id) != "broadside#0":
			nearest = minf(nearest, float(v.s) - float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5 - (slab_s + LevelOncoming.SLAB_DEPTH * 0.5))
			if absf(float(v.v)) < 0.3:
				standing += 1
			else:
				moving += 1
	ok(standing >= 2 and moving == 0, "%s: lane 1's drivers behind the truck stand (%d within 60 m, %d still moving at %.0f s)" % [preset, standing, moving, end])
	near(nearest, LevelOncoming.STOP_GAP, 1.0, "%s: the first of them %.0f m short of it" % [preset, LevelOncoming.STOP_GAP])
	# The gate is one leap past the truck: the same jump at every preset, though the road is longer.
	var past := float(def.data.finish.at) - (slab_s + LevelOncoming.SLAB_DEPTH * 0.5)
	near(past, LevelTuning.leap(12.4, 3.85), 0.01, "%s: the gate is one leap past the truck's far edge (12.4 m at the base preset)" % preset)
	if preset == "loose":
		ok(past > 12.4 * k + 0.5, "Loose: its longer flight places the gate beyond the traffic scale (%.1f m against %.1f m)" % [past, 12.4 * k])
	else:
		ok(k <= 1.0 or past < 12.4 * k - 0.5, "%s: which is less than the traffic's scale would put it at (%.1f m against %.1f m)" % [preset, past, 12.4 * k])
	var deck: Dictionary = (last.by_id as Dictionary).get("broadside.l4#0", {})
	var leap := LevelOncoming.leap(plan, deck, LevelRoutes.safe()) if not deck.is_empty() else {}
	ok(not leap.is_empty() and float(leap.get("slack", -1.0)) > 0.3 and float(leap.get("slack", 99.0)) < 2.5,
		"%s: from its deck a runner at Flow 0 leaps through the gate with the double jump, with %.2f m to spare" % [preset, float(leap.get("slack", -1.0))])
	var single: Dictionary = LevelRoutes.safe()
	single.double = false
	ok(not deck.is_empty() and LevelOncoming.leap(plan, deck, single).is_empty(), "%s: and not with a single jump: the gate is a leap, not a step" % preset)

## The lane 4 van of the running game that is furthest up the road below `below` metres.
func _lane_4_van(run: LevelRun, below: float) -> Vehicle:
	var best: Vehicle = null
	for id: String in run.bodies:
		var b := run.body_of(id)
		if b != null and not b.has_meta("oncoming") and not b.has_meta("fixture") and run.sim.find(id).get("lane", 0) == 4 \
				and run.place_of(b).x < below and (best == null or b.s > best.s):
			best = b
	return best
