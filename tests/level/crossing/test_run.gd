## A crossing in the running game (LevelCrossRun), on a fixture level with a
## two-way crossing: the cross road's shape (a long approach on the side
## traffic comes from, a stub that ends at the marked line on the side it
## leaves by, the main road's own surface in the junction), the bodies
## following the plan clock (within 0.3 m of LevelCrossing.front_u from the
## moment they appear to the marked line), what LevelRun sees of them
## (run.bodies while the plan has them, place_of in the main road's
## measure), the signal against LevelCrossing.lamp_on, falling off the end,
## a checkpoint restart that puts it all back the same way twice, a near miss
## with a cross truck paid once (the runner put by the truck's nose: a
## teleport), and the fly-through preview (LevelRun.watch) showing the cross
## traffic. Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/crossing/fixtures/run_two_way.gd")
const TICK := 1.0 / 120.0

func _initialize() -> void:
	await process_frame
	var def: LevelDef = FIXTURE.make()
	var lab := Lab.make(self)
	var run := LevelRun.create(def)
	ok(run.problems.is_empty(), "the fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	ok(run.cross != null, "a level with a crossing has its game side")
	var c: Dictionary = LevelCrossing.list(def)[0]
	var half := LevelCrossing.main_half(def)
	var ride_out := float(c.ride_out)
	await physics_frame
	await physics_frame

	# ---- the road ----
	var space := (run.cross as Node3D).get_world_3d().direct_space_state
	var f := run.road.frame(float(c.at))
	var hit := func(x: float, lane: int) -> String:
		var p := f * Vector3(x, 0.0, -(LevelCrossing.lane_s(c, lane) - float(c.at)))
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 2.0, Layers.WHEEL_MASK)
		var h := space.intersect_ray(q)
		if h.is_empty():
			return ""
		return "%s@%.3f" % [(h.collider as Node).name, (h.position as Vector3).y - p.y]
	# Lane 1's traffic comes from the left and leaves by the right; lane 2's the other way.
	ok(String(hit.call(-(half + 150.0), 1)).begins_with("CrossRoad@0.000"), "cross lane 1 is paved 150 m out on the left, at the main road's height: %s" % hit.call(-(half + 150.0), 1))
	ok(String(hit.call(-(half + 165.0), 1)) == "", "and not 165 m out (it reaches 160 m)")
	ok(String(hit.call(half + ride_out - 0.5, 1)).begins_with("CrossRoad"), "on the right it runs to the marked line, ride_out past the main road's edge")
	ok(String(hit.call(half + ride_out + 0.5, 1)) == "", "and ends there: nothing to drive on half a metre past it")
	ok(String(hit.call(half + 150.0, 2)).begins_with("CrossRoad") and String(hit.call(-(half + ride_out + 0.5), 2)) == ""
		and String(hit.call(-(half + ride_out - 0.5), 2)).begins_with("CrossRoad"), "cross lane 2 is the mirror: long on the right, ending on the left")
	var junction := true
	for x: float in [-half - 0.3, -half + 0.2, -3.0, 0.0, 3.0, half - 0.2, half + 0.3]:
		for lane: int in [1, 2]:
			var h := String(hit.call(x, lane))
			junction = junction and h != "" and h.ends_with("@0.000")
	ok(junction, "across the junction and its edges a wheel always finds ground at one height (the main road's surface in between)")
	var body_node := run.cross.find_child("CrossRoad", true, false) as StaticBody3D
	ok(body_node != null and body_node.collision_layer == Layers.DEADLY, "the cross road is on the deadly layer, as the main road")
	var solid := []
	for n: Node in run.cross.find_children("*", "CollisionObject3D", true, false):
		if n != body_node and not n is Vehicle and not (n.get_parent() is Vehicle):
			solid.append(n.name)
	ok(solid.is_empty(), "nothing of the signal or the end marks can be touched: %s" % [solid])
	ok(run.cross.find_child("SignalBar", true, false) != null and run.cross.find_children("CornerPost*", "", true, false).size() == 4
		and run.cross.find_child("EndBand", true, false) != null, "a signal bar, four corner posts and the lit end band are built")

	# ---- the main board: in the forward view from a 4 m roof all the way to the held place ----
	# The camera's fov is vertical (Camera3D keeps the height); the narrowest setting is the worst case.
	var half_v := GameSettings.FOV_MIN * 0.5
	var half_h := rad_to_deg(atan(tan(deg_to_rad(half_v)) * 16.0 / 9.0))
	var eye_up := 4.0 + Player.EYE_HEIGHT
	var held := LevelCrossRun.held_s(c)
	var worst_board := {}
	var board_ok := true
	for back: float in [LevelCrossRun.SIGHT_FROM, 50.0, 25.0, 10.0, 0.0]:
		for lane in range(1, def.lanes() + 1):
			var a: Dictionary = LevelCrossRun.board_angles(run.road, c, held - back, def.lane_offset(float(lane)), eye_up)
			var good := float(a.centre) <= half_v * 2.0 / 3.0 and float(a.top) <= half_v and float(a.bottom) > -half_v and float(a.across) <= half_h
			board_ok = board_ok and good
			if worst_board.is_empty() or float(a.centre) > float(worst_board.centre):
				worst_board = a.merged({"back": back, "lane": lane})
	var from_held: Dictionary = LevelCrossRun.board_angles(run.road, c, held, 0.0, eye_up)
	var from_far: Dictionary = LevelCrossRun.board_angles(run.road, c, held - LevelCrossRun.SIGHT_FROM, 0.0, eye_up)
	print("BOARD from the held place: centre %.1f deg, top %.1f deg; from %.0f m back: centre %.1f deg (narrowest vertical half field %.0f deg, two thirds %.1f deg)" % [
		from_held.centre, from_held.top, LevelCrossRun.SIGHT_FROM, from_far.centre, half_v, half_v * 2.0 / 3.0])
	ok(board_ok, "from a 4 m roof (eye %.2f m) in every lane, %.0f m before the junction's near edge down to the held place at that edge, the whole main board is in the forward view at the narrowest field of view (%.0f deg high) and its middle at most two thirds of the half field up (%.1f deg): highest %.1f deg (top %.1f deg) from %.0f m back in lane %d; from the held place %.1f deg, from %.0f m back %.1f deg" % [
		eye_up, LevelCrossRun.SIGHT_FROM, GameSettings.FOV_MIN, half_v * 2.0 / 3.0, worst_board.centre, worst_board.top, worst_board.back, worst_board.lane, from_held.centre, LevelCrossRun.SIGHT_FROM, from_far.centre])
	var bar := run.cross.find_child("SignalBar", true, false) as Node3D
	ok(bar != null and run.road.track_s(bar.global_position, float(c.at)) > float(c.at) + LevelCrossing.cross_half(c) + 1.0
		and run.cross.find_children("SignalBarPast", "", true, false).is_empty(),
		"the main board stands beyond the junction's far edge (nothing passes over the runner's head before it): bar at %.1f m, far edge %.1f m" % [
		run.road.track_s(bar.global_position, float(c.at)) if bar != null else NAN, float(c.at) + LevelCrossing.cross_half(c)])

	# ---- where runners fly: no post or board within 2 m of either road's paved width below 8 m ----
	var ch := LevelCrossing.cross_half(c)
	var near_paved: Array = []
	var looked := 0
	for top: Node in run.cross.find_children("*", "Node3D", true, false):
		var nm := String(top.name)
		if not (nm == "SignalBar" or nm.begins_with("CornerPost") or nm.begins_with("EndPost") or nm.begins_with("EndLamp")):
			continue
		var parts: Array = top.find_children("*", "MeshInstance3D", true, false)
		if top is MeshInstance3D:
			parts.append(top)
		for mi: MeshInstance3D in parts:
			looked += 1
			var box := LevelCrossRun.local_box(run, c, mi.global_transform, mi.get_aabb())
			var lo: Vector3 = box[0]
			var hi: Vector3 = box[1]
			if lo.y >= LevelCrossRun.CLEAR_BELOW:
				continue
			var by_main := lo.x < half + LevelCrossRun.CLEAR_OF and hi.x > -(half + LevelCrossRun.CLEAR_OF)
			var by_cross := lo.z < ch + LevelCrossRun.CLEAR_OF and hi.z > -(ch + LevelCrossRun.CLEAR_OF)
			if by_main or by_cross:
				near_paved.append("%s/%s (x %.1f..%.1f, along %.1f..%.1f, up %.1f..%.1f)" % [nm, mi.name, lo.x, hi.x, lo.z, hi.z, lo.y, hi.y])
	ok(looked > 20 and near_paved.is_empty(), "no post or board of the signal or the end marks stands within %.0f m of the main road's paved width (%.1f m each side) or the cross road's (%.1f m) below %.0f m (%d parts looked at): %s" % [
		LevelCrossRun.CLEAR_OF, half, ch, LevelCrossRun.CLEAR_BELOW, looked, near_paved])

	# ---- riding past it: bodies on the plan, run.bodies, the lamps ----
	var start := run.place(0)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var worst := 0.0
	var worst_id := ""
	var tracked := {}
	var in_plan_seen := {}
	var in_plan_most := 0
	var cross_most := 0
	var lamps_wrong := 0
	var diagram_wrong := 0
	var marks_seen := {}
	var lamp_on_ticks := {"left": 0, "right": 0}
	var place_worst := 0.0
	var membership_wrong := 0
	var fell := {}
	var u_in := LevelCrossing.enter_u(def, c)
	var u_out := LevelCrossing.exit_u(def, c)
	var ticks := 0
	while run.clock < 22.0 and ticks < 4000:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		var mine: Dictionary = run.cross.bodies()
		cross_most = maxi(cross_most, mine.size())
		var in_plan := 0
		for vid: String in mine:
			var b: Vehicle = mine[vid]
			var u_plan: float = run.cross.plan_front(vid)
			if u_plan < u_out and not b.is_wreck:
				var off := absf(run.cross.front_of(b) - u_plan)
				tracked[vid] = true
				if off > worst:
					worst = off
					worst_id = "%s at u %.1f" % [vid, u_plan]
			var should := u_plan >= u_in and u_plan < u_out
			if should:
				in_plan += 1
				in_plan_seen[vid] = true
				var dir := LevelCrossing.dir_of(LevelCrossing.find(def, "x1").flows[0] if vid.begins_with("xa") else LevelCrossing.find(def, "x1").flows[1])
				var p := run.place_of(b)
				var lane := 1 if vid.begins_with("xa") else 2
				var length := float(LevelCatalog.VEHICLES[String(b.get_meta("plan_kind"))].length)
				place_worst = maxf(place_worst, maxf(absf(p.x - LevelCrossing.lane_s(c, lane)), absf(p.y - dir * (u_plan - length * 0.5))))
			if should != (run.body_of(vid) == b):
				membership_wrong += 1
			if u_plan > u_out + 3.0:
				fell[vid] = maxf(float(fell.get(vid, 0.0)), run.road.path.point(float(c.at)).y - b.global_position.y)
		in_plan_most = maxi(in_plan_most, in_plan)
		var sig := LevelCrossing.signal_at(run.plan, c, run.clock)
		if run.cross.centre_lit("x1") != (bool(sig.left.busy) or bool(sig.right.busy)):
			diagram_wrong += 1
		for side: String in ["left", "right"]:
			var want := LevelCrossing.lamp_on(run.plan, c, run.clock, side)
			if want != run.cross.lamp_lit("x1", side):
				lamps_wrong += 1
			# The truck mark: at its side's end `warn` seconds out, in the middle at the arrival.
			var wait := float(sig[side]["in"])
			var mark: float = run.cross.mark_at("x1", side)
			if wait <= float(c.warn) and not bool(sig[side].busy):
				marks_seen[side] = true
				if absf(mark - wait / float(c.warn)) > 0.02:
					diagram_wrong += 1
			elif mark >= 0.0:
				diagram_wrong += 1
			if want:
				lamp_on_ticks[side] = int(lamp_on_ticks[side]) + 1
	ok(player.alive, "the runner rode past the crossing between its groups (%s)" % player.death_reason)
	ok(tracked.size() == 3, "the first groups had bodies: %s" % [tracked.keys()])
	ok(worst < 0.3, "every cross body's front stayed within 0.3 m of the plan's front_u from its spawn to the marked line (worst %.3f m, %s)" % [worst, worst_id])
	ok(in_plan_seen.size() == 3 and membership_wrong == 0, "a body is in run.bodies under its plan id exactly while the plan has it (%d wrong ticks)" % membership_wrong)
	ok(place_worst < 0.35, "run.place_of answers in the main road's measure: its cross lane's s and the plan's side (off by %.3f m at most)" % place_worst)
	var fallen := 0
	for vid: String in fell:
		if float(fell[vid]) > 8.0:
			fallen += 1
	ok(fallen >= 2, "past the marked line they drive off the end and fall (%s)" % [fell])
	ok(lamps_wrong == 0 and int(lamp_on_ticks.left) > 0 and int(lamp_on_ticks.right) > 0,
		"each side's lamps are lit exactly when the plan's lamp_on says (%d wrong ticks; lit %s ticks)" % [lamps_wrong, lamp_on_ticks])
	ok(diagram_wrong == 0 and marks_seen.has("left") and marks_seen.has("right"),
		"the diagram: each side's truck mark runs from its end to the middle over the warn time, the middle lit while that side's traffic is in the junction (%d wrong ticks)" % diagram_wrong)
	print("BODIES cross at once %d, of them in run.bodies %d" % [cross_most, in_plan_most])
	ok(cross_most <= 6, "one crossing of three vehicles costs at most %d bodies at once" % cross_most)

	# ---- a checkpoint restart, twice: the same bodies in the same places, lamps as the plan says ----
	var shots: Array = []
	for i in 2:
		var on := run.place(1)
		player = lab.spawn_player(on.global_transform * (on.stand_point() + Vector3.UP * 0.01), 0.0, on.linear_velocity)
		player.kill_height = -1000.0
		var shot := {}
		var mine: Dictionary = run.cross.bodies()
		var exact := 0.0
		for vid: String in mine:
			var b: Vehicle = mine[vid]
			shot[vid] = b.global_position
			exact = maxf(exact, absf(run.cross.front_of(b) - float(run.cross.plan_front(vid))))
		shot["lamps"] = [run.cross.lamp_lit("x1", "left"), run.cross.lamp_lit("x1", "right")]
		shot["in_run"] = run.bodies.keys().filter(func(k: String) -> bool: return k.begins_with("x"))
		shots.append(shot)
		ok(exact < 0.01, "restart %d: every body is where front_u puts it (off %.4f m)" % [i + 1, exact])
		ok(mine.has("xa#0") and mine.has("xb#0") and (shot.in_run as Array).has("xa#0"),
			"restart %d at plan time %.1f s: the left group's flatbed in the junction and in run.bodies, the right group's van on its approach: %s" % [i + 1, run.clock, mine.keys()])
		ok(bool(shot.lamps[0]) == LevelCrossing.lamp_on(run.plan, c, run.clock, "left") and bool(shot.lamps[1]) == LevelCrossing.lamp_on(run.plan, c, run.clock, "right"),
			"restart %d: the lamps as the plan clock has them (%s)" % [i + 1, shot.lamps])
		for k in 30:
			await physics_frame
			run.tick(player, TICK)
	var same: bool = (shots[0] as Dictionary).keys() == (shots[1] as Dictionary).keys()
	for k: String in (shots[0] as Dictionary):
		if k == "lamps" or k == "in_run":
			same = same and str(shots[0][k]) == str(shots[1][k])
		else:
			same = same and (shots[0][k] as Vector3).distance_to(shots[1].get(k, Vector3.INF)) < 0.001
	ok(same, "a restart twice gives the same bodies in the same places and the same lamps")

	# ---- a near miss with a cross truck: the runner just ahead of its nose (put there), once per vehicle ----
	run.place(1)
	var truck: Vehicle = run.cross.bodies().get("xa#0", null)
	ok(truck != null, "restart: the left group's flatbed is in the junction for a near miss")
	if truck != null:
		var nose := truck.global_transform * Vector3(0.0, 1.0, truck.hull.aabb.position.z - Player.RADIUS - 0.6)
		player = lab.spawn_player(nose, 0.0, Vector3.ZERO)
		player.kill_height = -1000.0
		var paid_before := int(run.score.counts.get("near_miss", 0))
		var main_road_s := truck.s
		run.tick(player, TICK)          # the tricks look at the runner beside the nose
		player.global_position += Vector3.UP * 30.0       # out of its way before the physics moves anything
		player.linear_velocity = Vector3.ZERO
		for k in 90:
			await physics_frame
			run.tick(player, TICK)
		var paid := int(run.score.counts.get("near_miss", 0)) - paid_before
		ok(paid == 1, "a pass 0.6 m before a cross truck's nose pays one near miss (%d), though the truck's own distance (%.0f m) says nothing of the main road" % [paid, main_road_s])
		truck = run.cross.bodies().get("xa#0", null)
		if truck != null:
			player.global_position = truck.global_transform * Vector3(0.0, 1.0, truck.hull.aabb.end.z + Player.RADIUS + 0.6)
			run.tick(player, TICK)
			player.global_position += Vector3.UP * 30.0
			for k in 90:
				await physics_frame
				run.tick(player, TICK)
		ok(int(run.score.counts.get("near_miss", 0)) - paid_before == 1, "a second pass by the same truck, behind it, pays nothing more: once per vehicle")
	lab.release_all()

	# ---- the fly-through preview: the cross traffic is there too ----
	run.place(0)
	var seen_preview := {}
	var lamps_preview := 0
	for k in 1500:
		run.watch(float(c.at) - 150.0, TICK)
		for vid: String in run.cross.bodies():
			seen_preview[vid] = true
		if run.cross.lamp_lit("x1", "left") != LevelCrossing.lamp_on(run.plan, c, run.clock, "left"):
			lamps_preview += 1
	ok(seen_preview.has("xa#0") and seen_preview.has("xa#1") and seen_preview.has("xb#0") and lamps_preview == 0,
		"the preview (LevelRun.watch) shows the cross traffic on the plan clock and its lamps: %s" % [seen_preview.keys()])
	done()
