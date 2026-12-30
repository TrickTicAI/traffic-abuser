## A second road at its own height (an express viaduct), on World 1 level 4:
## its lanes and heights in the level data, its exact line beside the main
## road, its traffic in the plan (reachable only where the two roads run side
## by side, gone with a rider past its end), a hop between two heights, and
## the same thing in the running game: real trucks on a real road in the air.
## Reads state only.
extends "res://tests/level/check.gd"

const LEVEL := "res://tests/level/fixtures/double_decker_build2.gd"
const TICK := 1.0 / 120.0

func _initialize() -> void:
	await process_frame
	var def := LevelBuilder.from_script(LEVEL)
	ok(LevelBuilder.problems(def).is_empty(), "Double Decker is sound: %s" % [LevelBuilder.problems(def)])
	var w := LevelCatalog.LANE_WIDTH

	# Lanes: the express's are numbered on from the main road's, one lane's width further out.
	near(def.lane_offset(1.0), -w, 0.001, "L1 is where it was")
	near(def.lane_offset(0.0), -3.0 * w, 0.001, "lane 0, the express lane next to the main road, is a lane's width beyond the next lane line")
	near(def.lane_offset(-1.0), -4.0 * w, 0.001, "lane -1 is the outer express lane")
	ok(def.lane_at(-3.0 * w) == 0 and def.lane_at(-4.0 * w - 0.5) == -1 and def.lane_at(-w) == 1 and def.lane_at(-1.7 * w) == 1,
		"a place beside the road is in the lane it is nearest to, on either road")
	ok(def.is_lane(0) and def.is_lane(-1) and not def.is_lane(-2) and def.is_lane(3) and not def.is_lane(4), "lanes -1 to 3 exist, no others")
	ok(def.lane_name(-1) == "E1" and def.lane_name(0) == "E2" and def.lane_name(2) == "L2", "they are called E1, E2 and L1 to L3")
	near(def.lane_height(0, 700.0), 7.4, 0.01, "the express is 7.4 m up on the high road")
	near(def.lane_height(0, 1000.0), 3.0, 0.01, "3.0 m in the saddle")
	near(def.lane_height(1, 700.0), 0.0, 0.001, "the main road is the ground")
	var bad := LevelBuilder.new()
	bad.level("bad", "Bad").stars(30.0, 60.0, 90.0)
	bad.road().lanes(2).straight(900).upper("express", "left", 2, 200, 700, [[200, 1.0], [700, 5.0]])
	bad.finish(800)
	bad.section("s1").at(40)
	bad.vehicle("v0", "van", 1, 40, 20)
	bad.start_on("v0", 0)
	bad.vehicle("lost", "van", -2, 300, 20)
	var told := false
	for p: String in LevelBuilder.problems(bad.build()):
		told = told or (p.contains("lane -2 does not exist") and p.contains("express"))
	ok(told, "a lane that is on neither road is refused, and the message names the upper road's lanes")

	# Its line: exactly `centre` beside the main road wherever they run together, curves included.
	var geo := def.upper_road("express")
	var main := def.road_path()
	var worst := 0.0
	var worst_back := 0.0
	for s: float in [300.0, 350.0, 420.0, 500.0, 604.0, 700.0, 900.0, 1024.0, 1150.0, 1268.0, 1340.0]:
		var su := geo.upper_s(s)
		var want := main.point(s) + main.right(s) * geo.centre
		var got := geo.path.point(su)
		worst = maxf(worst, Vector2(got.x - want.x, got.z - want.z).length())
		worst_back = maxf(worst_back, absf(geo.main_s(su) - s))
	ok(worst < 0.01 and worst_back < 0.01, "the express's own line is %.1f m left of the main road's all the way, through both curves (off by %.4f m at most)" % [-geo.centre, worst])
	var before := geo.path.point(geo.upper_s(300.0) - 200.0)
	var s_before := main.nearest_s(before)
	ok((before - main.point(s_before)).dot(main.right(s_before)) < geo.centre - 15.0, "before it joins it comes in from further out (%.1f m out, 200 m earlier)" % (before - main.point(s_before)).dot(main.right(s_before)))

	# The plan: an express truck can be reached only beside the main road, and is gone past the end.
	var plan := LevelPlan.make(def, "standard")
	var sim := LevelSim.new(plan)
	sim.formation(0)
	var watched := ""
	for v: Dictionary in sim.vehicles:
		# (An E1 truck: E2's stop behind the load shed there, below.)
		if v.has("up") and int(v.lane) == -1 and float(v.s) < 250.0 and float(v.s) > 150.0 and watched == "":
			watched = String(v.id)
			ok(bool(v.off), "an express truck that has not joined yet (%s at %.0f m) cannot be reached" % [v.id, float(v.s)])
	var joined := false
	var high := 0.0
	var left_at := -1.0
	var gone_why := ""
	for i in 900:
		sim.step(LevelPlan.DT)
		var v := sim.find(watched)
		if v.is_empty():
			break
		if not bool(v.off):
			joined = true
			high = maxf(high, float(v.y))
		elif joined and left_at < 0.0:
			left_at = float(v.s)
	for e: Dictionary in sim.log:
		if e.what == "gone" and String(e.id) == watched:
			gone_why = String(e.why)
	ok(joined and absf(high - 7.4) < 0.05, "beside the main road it can be, and it climbs with its road to %.1f m" % high)
	ok(left_at > 1340.0 and left_at < 1345.0 and gone_why.contains("express"), "past the express's end it has left (%.0f m): %s" % [left_at, gone_why])

	# The two loads shed onto the road: one on the freeway, where a driver behind moves over
	# to L3 if it has room and stops short if not, one on the express, where the drivers
	# behind stop short of it and stay.
	var shed := {}
	var moved_over := 0
	for e: Dictionary in sim.log:
		if e.what == "spill":
			shed[String(e.id).get_slice("#", 0)] = float(e.t)
		elif e.what == "swerve" and String(e.why).contains("spill_m"):
			moved_over += 1
	ok(shed.has("m2") and shed.has("e2") and float(shed.m2) < 15.0 and float(shed.e2) > 25.0,
		"a loaded flatbed sheds in L2 early in the level and another on the express near its end: %s" % [shed])
	var held_up := 0
	var wrong_lane := 0
	var standing_l2 := 0
	for v: Dictionary in sim.vehicles:
		if not v.has("up") and v.has("stop_line") and int(v.lane) == 2:
			standing_l2 += 1
		if v.has("up") and v.has("stop_line"):
			held_up += 1
			if int(v.lane) != 0 or float(v.v) > 0.5:
				wrong_lane += 1
	ok(moved_over + standing_l2 >= 2, "behind the freeway's load L2 moves over where L3 has room and stops short of it where it has none (%d moved over, %d standing)" % [moved_over, standing_l2])
	ok(held_up >= 2 and wrong_lane == 0, "behind the express's load the E2 drivers stop short of it and stay in their lane (%d standing)" % held_up)

	# A hop between two heights.
	var carrier := {"kind": "carrier", "s": 400.0, "side": def.lane_offset(1.0), "v": 21.0}
	var deck := LevelReach.main_top("carrier")
	var low := {"kind": "van", "s": 404.0, "side": def.lane_offset(0.0), "v": 24.0, "y": 1.2, "vy": 0.0}
	var hop := LevelReach.transfer(carrier, low, 11.5, true, 1.0, 0.3, deck)
	ok(bool(hop.ok) and hop.needs == "jump", "from a carrier's upper deck (3.8 m) to an express van roof 0.6 m higher, a lane's width of air between: a single jump")
	var mid := low.duplicate()
	mid.y = 3.0
	hop = LevelReach.transfer(carrier, mid, 11.5, true, 1.0, 0.3, deck)
	ok(bool(hop.ok) and hop.needs == "jump" and int(hop.to_index) == 1, "in the saddle (3.0 m) a single jump still reaches the van's cab top, 1.7 m up")
	mid.y = 3.6
	hop = LevelReach.transfer(carrier, mid, 11.5, true, 1.0, 0.3, deck)
	ok(bool(hop.ok) and hop.needs == "double jump", "0.6 m more and it takes the double jump")
	var top := low.duplicate()
	top.y = 7.4
	ok(not bool(LevelReach.transfer(carrier, top, 11.5, true, 1.0, 0.3, deck).ok), "6.8 m higher: out of reach")
	var down := LevelReach.transfer(top, {"kind": "van", "s": 412.0, "side": def.lane_offset(1.0), "v": 21.0}, 11.5, false, 1.0, 0.3, 0)
	ok(bool(down.ok) and float(down.air) > 1.0, "from that roof down to a van on the main road: a single jump that falls for %.2f s" % float(down.air))
	var climbing := low.duplicate()
	climbing.y = 1.2
	climbing.vy = 1.0
	var flat_air := float(LevelReach.transfer(carrier, low, 11.5, true, 1.0, 0.3, deck).air)
	ok(float(LevelReach.transfer(carrier, climbing, 11.5, true, 1.0, 0.3, deck).air) < flat_air, "a roof that is climbing is met earlier in the jump")

	# Riding the express to its end is leaving the level.
	var live := plan.live_trace()
	var frame: Dictionary = live.frame_at(20.0)
	var rider := ""
	for v: Dictionary in frame.vehicles:
		if v.has("up") and not bool(v.off) and String(v.kind) == "van" and int(v.lane) == -1 and rider == "":
			rider = String(v.id)
	var ride := LevelRoutes.search(live, rider, 20.0, LevelRoutes.idle(0))
	ok(rider != "" and not bool(ride.finished), "a rider who stays on an express van (%s) never finishes: %s" % [rider, ride.end])

	# The running game: the start van is ridden, idle, to just before the first beam.
	var lab := Lab.make(self)
	var run := LevelRun.create(LEVEL)
	ok(run.problems.is_empty(), "Double Decker loads in the game: %s" % [run.problems])
	root.add_child(run)
	run.build()
	# The finish is a line (level rule 8): a band on each road, lights outside all the paving, no gate.
	var across := LevelDressing.extent(run, run.finish_s)
	ok(across.x < def.lane_offset(-1.0) - 1.0 and across.y > def.lane_offset(3.0) + 1.0, "at the finish the paved width takes in the express (%.1f to %.1f m)" % [across.x, across.y])
	var line := run.find_child("FinishLine", true, false) as Node3D
	var above := run.find_child("FinishLine_express", true, false) as Node3D
	ok(line != null and above != null and above.global_position.y - line.global_position.y > 6.0,
		"the finish line is a band on the main road and one on the express above it")
	var lights: Array = []
	var line_top := 0.0
	for part: Node in (line.get_children() if line != null else []):
		var box := ((part as MeshInstance3D).mesh as BoxMesh).size
		line_top = maxf(line_top, (part as Node3D).position.y + box.y * 0.5)
		if String(part.name).begins_with("Light"):
			lights.append((part as Node3D).position.x)
	lights.sort()
	ok(lights.size() == 2 and float(lights[0]) < across.x and float(lights[1]) > across.y,
		"its two lights stand outside everything paved, the express too (%s)" % [lights])
	ok(line_top <= Props.FINISH_LIGHT_HIGH and run.find_child("FinishGate*", true, false) == null,
		"nothing of the finish stands over a road: its highest part is %.1f m, and there is no gate" % line_top)
	if ResourceLoader.exists("res://assets/models/checkpoint_pad.glb"):
		var b0 := run.find_child("Checkpoint_cp_saddle_0", true, false) as Node3D
		var b1 := run.find_child("Checkpoint_cp_saddle_1", true, false) as Node3D
		ok(b0 != null and b1 != null and run.road.side_at(b0.global_position, 860.0) < def.lane_offset(-1.0) - 3.0
			and run.road.side_at(b1.global_position, 860.0) > def.lane_offset(3.0) + 3.0,
			"a beacon stands at each end of the checkpoint line, outside everything paved")
	var start := run.place(0)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var seen := {}
	var wrecks := {}
	var worst_height := 0.0
	var worst_side := 0.0
	var highest := 0.0
	var most := 0
	var guard := 0
	while run.player_s < 545.0 and guard < 4200:
		await physics_frame
		run.tick(player, TICK)
		guard += 1
		if guard % 6 != 0:
			continue
		most = maxi(most, run.bodies.size())
		for id: String in run.bodies:
			var body := run.body_of(id)
			if body == null:
				continue
			if body.is_wreck:
				wrecks[id] = "%s at %.0f m" % [body.wreck_reason, run.place_of(body).x]
			if not body.has_meta("upper"):
				continue
			var at := run.place_of(body)
			if not geo.covers(at.x) or at.x < 310.0:
				continue
			seen[id] = true
			var lane := 0 if id.begins_with("e2#") else -1
			var up := body.global_position.y - run.road.path.point(at.x).y
			worst_height = maxf(worst_height, absf(up - geo.height(at.x) - body.global_position.y + (run.uppers.express.road as Road).frame(body.s, body.side).origin.y))
			worst_side = maxf(worst_side, absf(at.y - def.lane_offset(float(lane))))
			highest = maxf(highest, up)
	ok(player.alive and player.ground == start, "the runner rode the start van to %.0f m" % run.player_s)
	ok(seen.size() >= 6, "express trucks drove beside the main road on their own road (%d seen)" % seen.size())
	ok(worst_height < 0.05, "that road is at the plan's height above the main road wherever a truck was (off by %.3f m at most)" % worst_height)
	ok(worst_side < 0.6, "the trucks keep their express lane as the plan places it (off by %.2f m at most)" % worst_side)
	ok(highest > 3.0, "and climb with it (a truck was seen %.1f m above the main road)" % highest)
	ok(wrecks.is_empty(), "nothing wrecked on either road: %s" % [wrecks])
	ok(most <= LevelRun.MAX_BODIES + 12, "the physical vehicles stay near the budget: at most %d" % most)
	# The freeway's load lies in L2 where the ride passed it; a load laid on the express lies on its deck.
	var in_l2 := 0
	for c: Node in get_nodes_in_group("hazard_loose"):
		if String(c.get_meta("spill", "")) == "spill_m":
			var at := (c as Node3D).global_position
			var cs := run.road.track_s(at, 380.0)
			if absf(run.road.side_at(at, cs) - def.lane_offset(2.0)) < 2.2 and at.y - run.road.path.point(cs).y < 2.5:
				in_l2 += 1
	ok(in_l2 >= 8, "the freeway's crates lie in L2 on the road (%d of them)" % in_l2)
	var upper_spill: Node3D = (run.hazards as LevelHazards).hazard("spill_e")
	upper_spill.call("_lay", {"truck": "test", "lane": 0, "from": 700.0, "to": 730.0, "t": 0.0})
	var on_deck := 0
	for c: RigidBody3D in upper_spill.get("crates"):
		var cs := run.road.track_s(c.global_position, 710.0)
		var up := c.global_position.y - run.road.path.point(cs).y
		if absf(up - def.lane_height(0, cs) - 0.6) < 0.4 and absf(run.road.side_at(c.global_position, cs) - def.lane_offset(0.0)) < 1.6:
			on_deck += 1
	ok(on_deck >= 10, "a load laid on the express lies on its deck, 7.4 m up in E2 (%d crates)" % on_deck)
	lab.release_all()
	done()
