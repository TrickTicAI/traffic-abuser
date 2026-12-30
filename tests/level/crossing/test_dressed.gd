## A crossing in the real game with each world's look (main.tscn, a level
## loaded as a menu would, scenery and all): the film fixture
## (fixtures/run_film.gd) with the default look, World 1's night_port, and
## again in World 2's dry_run (fixtures/run_film_dry.gd). The runner stands on
## the start van (the idle bot) and rides it along the main road through the
## junction; two groups of cross traffic come across before it gets there.
## Per look:
##  - the dressing leaves the cross road's clear space empty: no piece with
##    collision in it (the dressing's list and the physics world both asked),
##    and every solid piece at least 0.5 m clear of an 18 m carrier's swept
##    path (2.6 m wide, in the middle of its lane);
##  - the cross road takes the look's road surface; where the main road is a
##    deck the cross road has one too; the main road's barrier ends at the
##    opening in its end pieces; no gantry of the dressing near the signal
##    and nothing of it across a line from a roof 35 to 75 m back to the
##    crossing's diagram;
##  - every cross vehicle of both groups crosses and goes over the marked
##    line without becoming a wreck, its front within 0.3 m of the plan's
##    front_u all the way; no main-road vehicle is wrecked; the runner on the
##    van is alive past the junction.
## And a slide wide (fixtures/slide_bend.gd, and slide_bend_dry.gd in dry_run):
## the dressing leaves the outside edge open where the slider leaves, the
## barrier ends there in its end pieces, and the slider goes over the edge
## and falls without becoming a wreck.
## Played at the shipped movement preset; counts physics ticks. Automated.
extends "res://tests/level/crossing/check.gd"

const LEVELS := [
	["res://tests/level/crossing/fixtures/run_film.gd", "night_port", true],
	["res://tests/level/crossing/fixtures/run_film_dry.gd", "dry_run", false],
]
## An 18 m carrier is 2.6 m wide; the clearance asked for on each side of it.
const CARRIER_HALF := 1.3
const CLEARANCE := 0.5
const LIMIT_TICKS := 40 * 120

const SLIDES := [
	["res://tests/level/crossing/fixtures/slide_bend.gd", "night_port"],
	["res://tests/level/crossing/fixtures/slide_bend_dry.gd", "dry_run"],
]
const SLIDER := "outer#1"

func _initialize() -> void:
	await process_frame
	for l: Array in LEVELS:
		await _play(String(l[0]), String(l[1]), bool(l[2]))
	for l: Array in SLIDES:
		await _slide(String(l[0]), String(l[1]))
	done()

## A slide wide (LevelSlide) in the dressed game: the dressing leaves the
## outside edge open where it leaves (LevelCrossRun.slide_openings), the
## barrier ends there in its end pieces, and the slider goes over the edge and
## falls without becoming a wreck on the way; nobody else is wrecked.
func _slide(path: String, kit: String) -> void:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.set_bot("idle")
	game.load_level(path, "standard")
	await physics_frame
	var run := game.course as LevelRun
	var look := game.look
	var opens := LevelCrossRun.slide_openings(run)
	ok(look.kit == kit and look.built != null and opens.size() == 1, "%s slide: the bend is dressed and has one slide opening: %s" % [kit, opens])
	if opens.is_empty():
		game.queue_free()
		return
	var o: Dictionary = opens[0]
	var half := LevelCrossing.main_half(run.def)
	var inside: Array = []
	for sb: Dictionary in look.built.solid_boxes():
		if float(sb.s) < float(o.s0) - 60.0 or float(sb.s) > float(o.s1) + 60.0:
			continue
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		for i in 8:
			var p := look.dressing.road_point((sb.xform as Transform3D) * (sb.box as AABB).get_endpoint(i), float(sb.s))
			lo = lo.min(p)
			hi = hi.max(p)
		var out := hi.y > half - Road.SHOULDER and lo.y < half + LevelCrossRun.SLIDE_OUT if float(o.sigma) > 0.0 \
			else lo.y < -(half - Road.SHOULDER) and hi.y > -(half + LevelCrossRun.SLIDE_OUT)
		if out and hi.x > float(o.s0) and lo.x < float(o.s1) and lo.z < LevelCrossRun.CLEAR_UP and hi.z > -LevelCrossRun.FALL_DEPTH:
			inside.append("%s at s %.1f" % [sb.piece, float(sb.s)])
	ok(inside.is_empty(), "%s slide: nothing solid of the dressing on the %s edge from %.0f to %.0f m: %s" % [kit, "right" if float(o.sigma) > 0.0 else "left", float(o.s0), float(o.s1), inside])
	var ends := 0
	var dress := run.cross.find_child("CrossDress", false, false) if run.cross != null else null
	if dress != null:
		for n in dress.get_children():
			ends += 1 if String(n.name).begins_with("BarrierEnd_%s_slide" % o.flow) else 0
	ok(ends == 2, "%s slide: the barrier ends at both sides of the opening in its end pieces (%d)" % [kit, ends])
	game.call("_begin")
	var slider: Vehicle = null
	var over := false
	var fell := 0.0
	var wrecked := ""
	var others: Array = []
	var ticks := 0
	var road_y := run.road.path.point(float(o.s0)).y
	while ticks < LIMIT_TICKS:
		await physics_frame
		ticks += 1
		if slider == null:
			slider = run.body_of(SLIDER)
		if slider != null and is_instance_valid(slider):
			var p := look.dressing.road_point(slider.global_position, clampf(slider.s, float(o.s0) - 50.0, float(o.s1) + 50.0))
			if p.y * float(o.sigma) > half:
				over = true
			fell = maxf(fell, road_y - slider.global_position.y)
			if slider.is_wreck and wrecked == "" and road_y - slider.global_position.y < 1.0:
				wrecked = "%s at %.1f m along, %.1f m across" % [slider.wreck_reason, p.x, p.y]
		for vid: String in run.bodies:
			var b := run.body_of(vid)
			if vid != SLIDER and b != null and b.is_wreck and not others.has(vid):
				others.append(vid)
		if fell > 20.0 or (slider != null and not is_instance_valid(slider)) or not game.player.alive:
			break
	ok(over and fell > 8.0, "%s slide: the slider went over the outside edge and fell (%.1f m)" % [kit, fell])
	ok(wrecked == "", "%s slide: it did not become a wreck on the road (%s)" % [kit, wrecked])
	ok(others.is_empty() and game.player.alive, "%s slide: nobody else was wrecked and the runner is alive: %s %s" % [kit, others, game.player.death_reason])
	print("SLIDE %s %d ticks, fell %.1f m" % [kit, ticks, fell])
	game.queue_free()
	await physics_frame
	await physics_frame

func _play(path: String, kit: String, deck: bool) -> void:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.set_bot("idle")
	game.load_level(path, "standard")
	await physics_frame
	var run := game.course as LevelRun
	var look := game.look
	ok(look.kit == kit and look.built != null and run.cross != null, "%s: the level is dressed in its world's look with a crossing" % kit)
	var def := run.def
	var c: Dictionary = LevelCrossing.list(def)[0]
	var at := float(c.at)

	# ---- the scenery leaves the cross road clear ----
	var rects := LevelCrossRun.clear_rects(def, c)
	var inside: Array = []
	var clear_min := INF
	var clear_what := ""
	for sb: Dictionary in look.built.solid_boxes():
		var box := LevelCrossRun.local_box(run, c, sb.xform, sb.box)
		var lo: Vector3 = box[0]
		var hi: Vector3 = box[1]
		for r: Dictionary in rects:
			if hi.x > float(r.x0) and lo.x < float(r.x1) and hi.z > float(r.m0) and lo.z < float(r.m1) \
					and lo.y < LevelCrossRun.CLEAR_UP and hi.y > float(r.floor):
				inside.append("%s at s %.1f" % [sb.piece, float(sb.s)])
				break
		# Clearance to a carrier's swept path in each cross lane, for a solid box beside the cross road.
		if lo.y >= LevelCrossRun.CLEAR_UP or hi.y <= 0.02:
			continue
		for lane in range(1, int(c.lanes) + 1):
			var mid := LevelCrossing.lane_s(c, lane) - at
			for sigma: float in [-1.0, 1.0]:
				var reach := LevelCrossRun._reach(c, lane, sigma) + (LevelCrossRun.FALL_CLEAR if LevelCrossRun._reach(c, lane, sigma) < LevelCrossRun.APPROACH else 0.0)
				var half := LevelCrossing.main_half(def)
				var x0 := minf(sigma * half, sigma * (half + reach))
				var x1 := maxf(sigma * half, sigma * (half + reach))
				if hi.x <= x0 or lo.x >= x1:
					continue
				var gap := maxf(lo.z - (mid + CARRIER_HALF), (mid - CARRIER_HALF) - hi.z)
				if gap < clear_min:
					clear_min = gap
					clear_what = "%s at s %.1f beside cross lane %d" % [sb.piece, float(sb.s), lane]
	ok(inside.is_empty(), "%s: no dressing piece with collision in the cross road's clear space: %s" % [kit, inside])
	ok(clear_min >= CLEARANCE, "%s: every solid piece is %.2f m or more clear of an 18 m carrier's swept path (nearest %.2f m: %s)" % [kit, CLEARANCE, clear_min, clear_what])
	print("CLEARANCE %s nearest solid piece %.2f m from a carrier's side (%s)" % [kit, clear_min, clear_what])
	# The physics world agrees: a box over each clear rectangle (above the road, below CLEAR_UP) meets nothing.
	var space := run.get_world_3d().direct_space_state
	var f := run.road.frame(at)
	var touched: Array = []
	for r: Dictionary in rects:
		var size := Vector3(float(r.x1) - float(r.x0), LevelCrossRun.CLEAR_UP - 0.3, float(r.m1) - float(r.m0))
		var shape := BoxShape3D.new()
		shape.size = size
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = f * Transform3D(Basis(), Vector3((float(r.x0) + float(r.x1)) * 0.5, 0.25 + size.y * 0.5, -(float(r.m0) + float(r.m1)) * 0.5))
		q.collision_mask = Layers.SOLID
		for h: Dictionary in space.intersect_shape(q, 16):
			var who := h.collider as Node
			if who is Vehicle or (who != null and who.get_parent() is Vehicle):
				continue
			touched.append(String(run.get_path_to(who)))
	ok(touched.is_empty(), "%s: the physics world has nothing solid over the cross road below %.0f m: %s" % [kit, LevelCrossRun.CLEAR_UP, touched])
	var gantries := 0
	for p: Dictionary in look.dressing.placements:
		if String(p.rule) == "over" and float(p.s) > LevelCrossRun.held_s(c) - LevelCrossRun.SIGNAL_CLEAR and float(p.s) < LevelCrossRun.board_s(c) + 15.0:
			gantries += 1
	var held := LevelCrossRun.held_s(c)
	var hiding: Array = []
	for p: Dictionary in look.dressing.placements:
		var info := DressKit.piece(String(p.piece), int(p.lanes))
		if not bool(info.flat) and float(p.s) > held - 100.0 and float(p.s) < LevelCrossRun.board_s(c) + 10.0 and LevelCrossRun._hides_signal(run, c, p.xform, info.bounds):
			hiding.append("%s at s %.1f" % [p.piece, float(p.s)])
	var refused := {}
	for k: Dictionary in look.dressing.skipped:
		var why := String(k.why)
		if why.contains("cross") and (why.contains("road") or why.contains("signal")):
			refused[why + " (" + String(k.piece) + ")"] = int(refused.get(why + " (" + String(k.piece) + ")", 0)) + 1
	print("REFUSED %s %s" % [kit, refused])
	ok(hiding.is_empty(), "%s: nothing of the dressing crosses a line from a roof 15 to 75 m before the junction to the crossing's main board: %s" % [kit, hiding])
	# Over a 4 m roof 15 m ahead, from a flatbed deck (eye 2.92 m) 75 m before the junction, the line rises to this at the board.
	var over := 2.92 + (4.0 - 2.92) / 15.0 * (LevelCrossRun.SIGHT_FROM + LevelCrossRun.board_s(c) - held)
	ok(over < LevelCrossRun.BOARD_CENTRE, "%s: the main board's crossbar (%.1f m up) shows over a 4 m roof 15 m ahead from 75 m before the junction (the sightline passes %.1f m up)" % [kit, LevelCrossRun.BOARD_CENTRE, over])
	ok(gantries == 0, "%s: no gantry of the dressing from %.0f m before the junction to past the crossing's signal bar (%d)" % [kit, LevelCrossRun.SIGNAL_CLEAR, gantries])

	# ---- the cross road's dress ----
	var skinned := 0
	for n in run.cross.find_children("RoadMesh", "MeshInstance3D", true, false):
		skinned += 1 if (n as MeshInstance3D).material_override is ShaderMaterial else 0
	ok(skinned == 1, "%s: the cross road has the look's road surface" % kit)
	var dress := run.cross.find_child("CrossDress", false, false)
	var spans := 0
	var edges := 0
	var ends := 0
	if dress != null:
		for n in dress.get_children():
			spans += 1 if String(n.name).contains("span") else 0
			edges += 1 if String(n.name).contains("edge") or String(n.name).contains("rail") else 0
			ends += 1 if String(n.name).begins_with("BarrierEnd") else 0
	ok(dress != null and (spans > 20) == deck and edges > 10, "%s: the cross road is dressed: %d girders under it (a deck: %s), %d edge pieces" % [kit, spans, deck, edges])
	ok(ends == 4, "%s: the main road's barrier ends at the opening on both sides in its end pieces (%d)" % [kit, ends])

	# ---- the run ----
	game.call("_begin")
	var u_out := LevelCrossing.exit_u(def, c)
	var all_ids: Dictionary = {}
	for st: Dictionary in LevelCrossing.streams(c, run.difficulty):
		for j in int(st.count):
			all_ids["%s#%d" % [st.id, j]] = false
	var wrecks: Array = []
	var wrecked := {}
	var wander := 0.0
	var worst := 0.0
	var worst_id := ""
	var main_wrecks: Array = []
	var past: Dictionary = {}
	var ticks := 0
	var far_side := at + LevelCrossing.cross_half(c) + 20.0
	while ticks < LIMIT_TICKS:
		await physics_frame
		ticks += 1
		var mine: Dictionary = run.cross.bodies()
		for vid: String in mine:
			var b: Vehicle = mine[vid]
			var u_plan: float = run.cross.plan_front(vid)
			# Past the marked line it drives off the end and falls: what happens to it then is the fall's.
			if b.is_wreck and u_plan < u_out and not wrecked.has(vid):
				wrecked[vid] = true
				wrecks.append("%s (%s) at u %.1f" % [vid, b.wreck_reason, u_plan])
			if u_plan < u_out and not b.is_wreck:
				# How far it wanders across its lane (main-road metres from the lane's middle).
				var lane := int(LevelCrossing.find(def, String(c.id)).flows[0].lane) if vid.begins_with("xa") else int(LevelCrossing.find(def, String(c.id)).flows[1].lane)
				wander = maxf(wander, absf(run.place_of(b).x - LevelCrossing.lane_s(c, lane)))
				var off := absf(run.cross.front_of(b) - u_plan)
				if off > worst:
					worst = off
					worst_id = "%s at u %.1f" % [vid, u_plan]
			elif u_plan >= u_out and all_ids.has(vid):
				all_ids[vid] = true
				past[vid] = true
		for vid: String in run.bodies:
			var b := run.body_of(vid)
			if b != null and not run.cross.owns(vid) and b.is_wreck and not main_wrecks.has(vid):
				main_wrecks.append(vid)
		if not game.player.alive or (run.player_s > far_side and past.size() == all_ids.size()):
			break
	var lost: Array = all_ids.keys().filter(func(k: String) -> bool: return not bool(all_ids[k]))
	ok(lost.is_empty(), "%s: every cross vehicle of both groups reached the marked line and went over it (%d of %d; missing %s)" % [kit, past.size(), all_ids.size(), lost])
	ok(wrecks.is_empty(), "%s: no cross vehicle became a wreck: %s" % [kit, wrecks])
	ok(worst < 0.3, "%s: every cross body's front stayed within 0.3 m of the plan's front_u to the marked line (worst %.3f m, %s)" % [kit, worst, worst_id])
	ok(main_wrecks.is_empty(), "%s: no main-road vehicle was wrecked: %s" % [kit, main_wrecks])
	ok(game.player.alive and run.player_s > far_side, "%s: the runner on the main-road van is alive past the junction (%.0f m, crossing at %.0f m; %s)" % [kit, run.player_s, at, game.player.death_reason])
	ok(clear_min - wander >= CLEARANCE, "%s: with the most a cross body wandered from its lane's middle (%.2f m), the nearest solid piece is still %.2f m from its side" % [kit, wander, clear_min - wander])
	print("RUN %s %d ticks, %.1f s of plan time; cross bodies wandered %.2f m at most" % [kit, ticks, run.clock, wander])
	game.queue_free()
	await physics_frame
	await physics_frame
