## The hazards of a level in the running game (src/level/hazards): each is
## built from a level definition, warns for long enough before it can hurt,
## kills or throws a runner in the wrong place and spares one doing the right
## thing, reports a near miss once, comes back exactly on reset(), and treats
## vehicles as described. Runners stand on test platforms; vehicles are real
## physical ones. Reads state only and steps physics ticks; no clock.
extends "res://tests/level/check.gd"

const TICK := 1.0 / 120.0
## A lamp must cover this many pixels of a 1080-pixel-tall view at 90 degrees
## from the hazard's `sight` distance to count as visible.
const MIN_PIXELS := 3.0

var lab: Lab
var run: LevelRun
var hz: LevelHazards
var player: Player
var near_log: Array = []
var struck_log: Array = []
var _props: Array[Node] = []

func _initialize() -> void:
	await process_frame
	lab = Lab.make(self)
	await _kit()
	await _ramp()
	await _tanker()
	lab.release_all()
	done()

# ---- the kit fixture: every hazard type ------------------------------------------------

func _kit() -> void:
	_open("res://tests/level/fixtures/haz_kit.gd")
	ok(hz != null and hz.list.size() == 8, "every hazard of the level is built: %d" % (hz.list.size() if hz != null else -1))
	for hid: String in ["g1", "g2", "arm1", "rb1", "cr1", "box1", "box2", "laser1"]:
		var h := hz.hazard(hid) as Hazard
		ok(h != null and h.id == hid and h.data == run.plan.hazards[hz.list.find(h)], "hazard %s is a node with its plan entry" % hid)
	ok(hz.problems.size() == 1 and String(hz.problems[0]).contains("laser_gate"), "a type the game cannot build is a problem, not a crash: %s" % [hz.problems])
	var laser := hz.hazard("laser1") as Hazard
	var labelled := false
	for c in laser.get_children():
		labelled = labelled or (c is Label3D and (c as Label3D).text.contains("laser_gate"))
	ok(labelled, "and it shows a placeholder post with the type's name")
	near((hz.hazard("g1") as Hazard).params.clearance, 4.6, 0.0001, "a hazard's settings default to the catalog's")
	near((hz.hazard("g2") as Hazard).params.sight, 20.0, 0.0001, "and take the level's values on top")

	var began := Engine.get_physics_frames()
	run.place(0)
	ok(Engine.get_physics_frames() == began, "a restart resets every hazard within the tick")
	var first := _snapshot()
	await _gantry()
	await _arm()
	await _roadblock()
	await _crates()
	await _container()
	run.place(0)
	var again := _snapshot()
	ok(again == first, "reset() puts every hazard back exactly as it was at the level start")
	if again != first:
		var a: Dictionary = JSON.parse_string(first)
		var b: Dictionary = JSON.parse_string(again)
		for k: String in a:
			if JSON.stringify(a[k]) != JSON.stringify(b.get(k)):
				for i in mini((a[k] as Array).size(), (b[k] as Array).size()):
					if JSON.stringify(a[k][i]) != JSON.stringify(b[k][i]):
						print("  differs: %s %s -> %s" % [k, a[k][i], b[k][i]])
						break
				print("  sizes: %s %d -> %d" % [k, (a[k] as Array).size(), (b[k] as Array).size()])

func _gantry() -> void:
	var g := hz.hazard("g1") as Hazard
	ok(g.state == "active" and g.kill_boxes().size() == 1, "the low gantry is always dangerous")
	var kb: AABB = g.kill_boxes()[0]
	near(kb.position.y, 4.6, 0.01, "its kill box starts at the clearance")
	near(kb.position.z + kb.size.z * 0.5, 200.0, 0.01, "at its place along the road")
	near(kb.size.x, 10.8, 0.01, "and spans all three lanes")
	ok(_visible(g, 200.0 - float(g.params.sight), 3.6), "its flashers are visible and in plain view from %.0f m" % g.params.sight)

	# Warning: always from `sight` metres; from `warn` seconds at the runner's speed.
	await _restart()
	_runner(200.0 - 150.0, 3.6, 3.0)
	await _ticks(2)
	ok(g.warning, "the gantry warns a runner %.0f m away (inside its sight)" % 150.0)
	_runner(200.0 - 175.0, 3.6, 3.0)
	await _ticks(2)
	ok(not g.warning, "but not one outside its sight")
	var g2 := hz.hazard("g2") as Hazard
	_runner(260.0 - 25.0, -3.6, 6.0)
	await _ticks(2)
	ok(not g2.warning, "a short-sight gantry 25 m away does not warn a runner standing still")
	_runner(260.0 - 25.0, -3.6, 6.0, Vector3(0.0, 0.0, -15.0))
	await _ticks(2)
	ok(g2.warning, "but warns one coming at 15 m/s, who reaches it within its 2 s")

	# Standing on a van-high roof: the beam throws the runner back and stays in the way.
	await _restart()
	_platform(170.0, 230.0, 3.6, 3.2)
	_runner(186.0, 3.6, 3.2)
	await _ticks(10)
	lab.hold("move_forward")
	var guard := await _until_dead_or(func() -> bool: return run.player_s > 215.0, 400)
	lab.release_all()
	ok(run.player_s <= 215.0 and player.stats.throws > 0, "a runner standing on a 3.2 m roof runs into the gantry, is thrown and does not get past it (at %.1f m, guard %d)" % [run.player_s, guard])
	ok(_count(struck_log, ["g1", "throw"]) == 1, "the gantry reports the throw once")
	ok(_count(near_log, "g1") == 0, "a strike is not also a near miss")

	# Sliding under it on the same roof: lives, one near miss.
	await _restart()
	_platform(170.0, 230.0, 3.6, 3.2)
	_runner(180.0, 3.6, 3.2)
	await _ticks(10)
	lab.hold("move_forward")
	await _ticks(30)
	lab.hold("slide")
	await _until_dead_or(func() -> bool: return run.player_s > 206.0, 300)
	lab.release("slide")
	await _until_dead_or(func() -> bool: return run.player_s > 215.0, 200)
	lab.release_all()
	ok(player.alive and run.player_s > 215.0, "a runner sliding under the gantry on the same roof lives (at %.1f m)" % run.player_s)
	ok(_count(near_log, "g1") == 1, "and earns exactly one near miss: %s" % [near_log])

	# On a low deck it passes over the head: lives, no near miss.
	await _restart()
	_platform(170.0, 230.0, 3.6, 1.4)
	_runner(186.0, 3.6, 1.4)
	await _ticks(10)
	lab.hold("move_forward")
	await _until_dead_or(func() -> bool: return run.player_s > 215.0, 500)
	lab.release_all()
	ok(player.alive and run.player_s > 215.0 and struck_log.is_empty(), "a runner standing on a 1.4 m deck walks under it (%s, at %.1f m, %s)" % [player.alive, run.player_s, struck_log])
	ok(near_log.is_empty(), "with 1.4 m to spare, which is not a near miss")

	# Every vehicle passes under it.
	await _restart()
	_runner(120.0, 0.0, 6.0)
	_platform(110.0, 130.0, 0.0, 3.0)
	var van := run.traffic.spawn("van", 0, 170.0, 20.0)
	var carrier := run.traffic.spawn("carrier", 2, 170.0, 20.0)
	await _ticks(300)
	ok(van.s > 215.0 and carrier.s > 215.0 and not van.is_wreck and not carrier.is_wreck,
		"a van and a carrier (the tallest roof) drive under the gantry (%.0f m, %.0f m)" % [van.s, carrier.s])

func _arm() -> void:
	var arm := hz.hazard("arm1") as Hazard
	await _restart()
	ok(arm.state == "off" and arm.kill_boxes().is_empty(), "the barrier arm starts off, parked: nothing can hurt")
	ok(_visible(arm, 400.0 - float(arm.params.sight), 3.6), "its tower lamp is visible from %.0f m" % arm.params.sight)
	var colliders := 0
	for n in _descendants(arm.get("pivot")):
		colliders += 1 if n is CollisionObject3D else 0
	ok(colliders == 0, "the arm has no collision: vehicles are never touched by it")
	# Warning from the start of the clock: first warning to first danger.
	_runner(370.0, 3.6, 3.2)
	_platform(360.0, 380.0, 3.6, 3.2)
	var warned_at := -1.0
	var danger_at := -1.0
	var states := {}
	var kb: Array[AABB] = []
	for i in 360:
		await _ticks(1)
		states[arm.state] = true
		if run.clock >= 1.8 and kb.is_empty():
			kb = arm.kill_boxes()
		if arm.warning and warned_at < 0.0:
			warned_at = run.clock
		if not arm.kill_boxes().is_empty() and danger_at < 0.0:
			danger_at = run.clock
	ok(states.has("off") and states.has("warn") and states.has("active"), "it goes off, warn, active on its cycle: %s" % [states.keys()])
	ok(danger_at - warned_at >= float(arm.data.warn) - TICK and danger_at - warned_at >= LevelCatalog.WARN_SIMPLE - TICK,
		"its warning shows %.3f s before it can first hurt (warn %.1f s)" % [danger_at - warned_at, arm.data.warn])
	near(danger_at, 1.0, TICK * 1.5, "and it becomes dangerous when the plan says it is active")
	ok(kb.size() == 1 and kb[0].position.y > 4.19 and kb[0].position.y < 4.21 and kb[0].position.z < 400.0 and kb[0].end.z > 400.0,
		"across the lanes its kill box hangs at the clearance at its place: %s" % [kb])

	# Standing in its swing: thrown.
	await _restart()
	_platform(385.0, 415.0, 3.6, 3.2)
	_runner(404.0, 3.6, 3.2)
	var throws: int = player.stats.throws
	await _until_dead_or(func() -> bool: return run.clock > 1.5, 300)
	ok(_count(struck_log, ["arm1", "throw"]) == 1 and player.stats.throws > throws, "a runner standing in the arm's swing is thrown (%s)" % [struck_log])

	# Walking into it while it is across: thrown back, not past it.
	await _restart()
	_platform(385.0, 415.0, 3.6, 3.2)
	_runner(396.0, 3.6, 3.2)
	while run.clock < 1.5:
		await _ticks(1)
	lab.hold("move_forward")
	await _until_dead_or(func() -> bool: return run.player_s > 405.0, 200)
	lab.release_all()
	ok(player.alive and _count(struck_log, ["arm1", "throw"]) >= 1, "a runner who walks into the lowered arm is thrown back, alive (and may pass once it lifts): %s" % [struck_log])

	# Waiting just before it while it is across: lives, one near miss; then on through.
	await _restart()
	_platform(385.0, 415.0, 3.6, 3.2)
	_runner(398.9, 3.6, 3.2)
	while run.clock < 2.8:
		await _ticks(1)
	ok(player.alive and _count(near_log, "arm1") == 1, "a runner who waits just before the arm lives and earns one near miss: %s" % [near_log])
	lab.hold("move_forward")
	await _until_dead_or(func() -> bool: return run.player_s > 410.0, 200)
	lab.release_all()
	ok(player.alive and run.player_s > 410.0, "and walks on under the parked arm")
	while run.clock < 6.8:
		await _ticks(1)
	ok(_count(near_log, "arm1") == 1 and player.alive, "the next cycle, far from it, adds no near miss")

	# A van under the moving arm is not touched.
	await _restart()
	_runner(370.0, -3.6, 3.2)
	_platform(360.0, 380.0, -3.6, 3.2)
	var van := run.traffic.spawn("van", 2, 381.0, 14.0)
	van.cruise_speed = 14.0
	var worst := 0.0
	while run.clock < 2.4:
		await _ticks(1)
		worst = maxf(worst, absf(van.speed - 14.0))
	ok(not van.is_wreck and van.s > 405.0 and worst < 1.0, "a van passes under the arm while it is active, untouched (speed off by %.2f m/s at most)" % worst)

func _roadblock() -> void:
	var rb := hz.hazard("rb1") as Hazard
	await _restart()
	ok(_visible(rb, 600.0 - float(rb.params.sight), -3.6), "the roadblock's beacons are visible from %.0f m" % rb.params.sight)
	ok(rb.kill_boxes().is_empty(), "the roadblock has no kill box: it never kills the runner by itself")
	_runner(600.0 - 180.0, -3.6, 3.0)
	await _ticks(2)
	ok(rb.warning, "its beacons flash for a runner inside its sight")
	_runner(600.0 - 220.0, -3.6, 3.0)
	await _ticks(2)
	ok(not rb.warning, "and not for one outside it")

	# A van drives into it: the impact wrecks it at the wall.
	_runner(560.0, 3.6, 3.2)
	_platform(550.0, 570.0, 3.6, 3.2)
	var van := run.traffic.spawn("van", 0, 560.0, 18.0)
	var guard := 0
	while not van.is_wreck and guard < 400:
		await _ticks(1)
		guard += 1
	await _ticks(120)
	var front := van.s + van.half_length
	ok(van.is_wreck and van.wreck_reason == "impact", "a van that drives into the roadblock is wrecked by the impact (%s)" % van.wreck_reason)
	ok(absf(front - 600.0) < 1.5, "and stops at the wall: front at %.2f m (the plan stops it at 600.00)" % front)
	print("NOTE roadblock: physical van front stops at %.2f m, the plan puts it at 600.00 m" % front)

	# Its top is safe to stand on.
	await _restart()
	_runner(600.4, -3.6, float(rb.params.height) + 0.3)
	await _ticks(90)
	ok(player.alive and player.on_ground and player.ground == rb.get("wall"), "a runner can stand on the wall's top")

	# Running into its face from a low deck does not kill.
	await _restart()
	_platform(575.0, 599.9, -3.6, 1.4)
	_runner(590.0, -3.6, 1.4)
	await _ticks(10)
	lab.hold("move_forward")
	await _ticks(120)
	lab.release_all()
	ok(player.alive and struck_log.is_empty(), "running into its face from a 1.4 m deck stops the runner and does not kill")

	# Clearing it closely in the air: one near miss.
	await _restart()
	_platform(601.0, 620.0, -3.6, 1.4)
	_runner(597.0, -3.6, float(rb.params.height) + 0.6, Vector3(0.0, 2.0, -9.0))
	await _until_dead_or(func() -> bool: return run.player_s > 606.0 and player.on_ground, 240)
	ok(player.alive and _count(near_log, "rb1") == 1, "a runner who jumps over the wall within a metre earns one near miss: %s" % [near_log])

func _crates() -> void:
	var cr := hz.hazard("cr1") as Hazard
	await _restart()
	var crates: Array = cr.get("crates")
	var inside := true
	for c: RigidBody3D in crates:
		var p := cr.road_point(c.global_position)
		inside = inside and p.z > 791.0 and p.z < 809.0 and absf(p.x) < 1.6 and c.collision_layer == Layers.WRECKS
	ok(crates.size() == 8 and inside, "8 crates lie on lane 2 over 16 m, on the wrecks layer")
	ok(_visible(cr, 800.0 - float(cr.params.sight), 0.0), "the spill's lamps are visible from %.0f m" % cr.params.sight)
	var homes := _crate_places(crates)

	# A van ploughs through without being wrecked.
	_runner(780.0, 3.6, 3.2)
	_platform(770.0, 790.0, 3.6, 3.2)
	var van := run.traffic.spawn("van", 1, 770.0, 18.0)
	var guard := 0
	while van.s < 815.0 and guard < 600:
		await _ticks(1)
		guard += 1
	var moved := 0
	for i in crates.size():
		moved += 1 if (crates[i] as RigidBody3D).global_position.distance_to(homes[i]) > 1.0 else 0
	ok(not van.is_wreck and van.s >= 815.0, "a van at 18 m/s ploughs through the crates without being wrecked (at %.0f m, %s)" % [van.s, van.wreck_reason])
	ok(moved >= 2, "and pushes them aside: %d moved" % moved)

	# reset() puts them back exactly.
	await _restart()
	crates = cr.get("crates")
	ok(_crate_places(crates) == homes, "reset() puts every crate back where the level put it")

	# Hopping: a crate is a safe surface.
	var c0 := crates[0] as RigidBody3D
	var top := c0.global_position + Vector3.UP * 1.2
	_runner(cr.road_point(top).z, cr.road_point(top).x, top.y)
	await _ticks(90)
	ok(player.alive and player.ground == c0, "a runner who lands on a crate stands on it")

	# A crate flying at the runner pushes them and does not kill.
	await _restart()
	crates = cr.get("crates")
	var c1 := crates[1] as RigidBody3D
	var at := cr.road_point(c1.global_position)
	_platform(at.z - 3.0, at.z + 3.0, at.x + 4.6, 0.3, 6.0)
	_runner(at.z, at.x + 2.6, 0.3)
	await _ticks(10)
	c1.linear_velocity = Vector3(8.0, 5.0, 0.0)
	var throws: int = player.stats.throws
	var before := player.linear_velocity
	await _ticks(40)
	ok(player.alive and (player.stats.throws > throws or (player.linear_velocity - before).length() > 1.0),
		"a crate flung at the runner pushes them (throws %d, velocity now %s) without killing (%s)" % [player.stats.throws - throws, player.linear_velocity, player.death_reason])
	ok(_count(struck_log, ["cr1", "throw"]) == 1, "and is reported as a throw once: %s" % [struck_log])

	# A crate flying past within a metre: one near miss.
	await _restart()
	crates = cr.get("crates")
	var c2 := crates[2] as RigidBody3D
	at = cr.road_point(c2.global_position)
	_platform(at.z - 4.0, at.z + 4.0, at.x + 2.0, 0.3, 1.4)
	_runner(at.z, at.x + 1.9, 0.3)
	await _ticks(10)
	c2.linear_velocity = Vector3(0.0, 4.0, -12.0)
	await _ticks(60)
	ok(player.alive and _count(near_log, "cr1") == 1 and struck_log.is_empty(), "a crate flying past within a metre is one near miss: %s (%s)" % [near_log, player.death_reason])

func _container() -> void:
	var box1 := hz.hazard("box1") as Hazard
	var box2 := hz.hazard("box2") as Hazard
	await _restart()
	ok(box1.state == "off" and not box1.warning, "the event-fired container waits, dark")

	# Empty lane, runner beside it on a deck in lane 2, a metre or so from its side.
	_platform(985.0, 1015.0, 1.0, 1.4, 2.0)
	_runner(1000.0, 1.54, 1.4)
	var warned_at := -1.0
	var landed_at := -1.0
	var seen := false
	while run.clock < 5.6:
		await _ticks(1)
		if box1.warning and warned_at < 0.0:
			warned_at = run.clock
		if run.clock >= 3.3 and run.clock < 3.3 + TICK:
			seen = _visible(box1, 1000.0 - float(box1.params.sight), 3.6)
		if not (box1.get("landed") as Array).is_empty() and landed_at < 0.0:
			landed_at = run.clock
	near(warned_at, 3.0, TICK * 1.5, "the event fires it at 3 s: the marker and beam show at once")
	ok(seen, "while it hangs, its lamps are visible from %.0f m" % box1.params.sight)
	near(landed_at, 4.2, TICK * 1.5, "it lands exactly when the plan turns it active (3 s + 1.2 s warning)")
	ok(landed_at - warned_at >= LevelCatalog.WARN_FORCED_MOVE - TICK, "after %.2f s of warning (1.0 s needed to leave the lane)" % (landed_at - warned_at))
	ok(player.alive and _count(near_log, "box1") == 1, "a runner who left the lane lives, with one near miss for standing close: %s" % [near_log])
	var c := (box1.get("landed") as Array)[0] as RigidBody3D
	near(box1.road_point(c.global_position).y, 0.0, 0.1, "it came down on the road")
	ok(c.collision_layer == Layers.WRECKS, "and stays as a wreck")
	ok((box2.get("landed") as Array).size() == 1, "the cycling container dropped on its cycle too (at 3 s)")
	var top := c.global_position + Vector3.UP * 3.2
	_runner(1000.0, 3.6, top.y)
	await _ticks(90)
	ok(player.alive and player.ground == c, "the landed container is safe to stand on")

	# Under it on a deck in its lane: dies.
	await _restart()
	ok((box1.get("landed") as Array).is_empty() and not (box1.get("columns")[0].falling as Node3D).visible, "reset() takes the landed container away")
	_platform(985.0, 1015.0, 3.6, 1.4)
	_runner(1000.0, 3.6, 1.4)
	await _until_dead_or(func() -> bool: return run.clock > 4.6, 700)
	ok(not player.alive and player.death_reason == "falling container", "a runner under it dies (%s at %.2f s)" % [player.death_reason, run.clock])
	ok(_count(struck_log, ["box1", "kill"]) == 1, "the container reports the kill once")

	# A van under it is wrecked and the container rests on its roof.
	await _restart()
	_runner(980.0, -3.6, 3.2)
	_platform(970.0, 990.0, -3.6, 3.2)
	var van := run.traffic.spawn("van", 2, 1000.0, 0.0)
	van.cruise_speed = 0.0
	while run.clock < 4.8:
		await _ticks(1)
	var landed: Array = box1.get("landed")
	ok(van.is_wreck and van.wreck_reason == "falling container", "a van under it is wrecked (%s)" % van.wreck_reason)
	ok(landed.size() == 1 and box1.road_point((landed[0] as Node3D).global_position).y > 2.0,
		"and the container comes to rest on top of it (%.2f m up)" % (box1.road_point((landed[0] as Node3D).global_position).y if landed.size() > 0 else -1.0))

# ---- the ramp fixture: gaps, ramps and flying trucks -----------------------------------------

func _ramp() -> void:
	_open("res://tests/level/fixtures/haz_ramp.gd")
	var marks: Array = hz.road_marks.get("marks")
	var kinds := marks.map(func(m: Dictionary) -> String: return String(m.kind))
	ok(kinds.has("gap") and kinds.has("ramp"), "the gap and the ramp get their warnings: %s" % [kinds])
	for mark: Dictionary in marks:
		if mark.kind != "gap":
			continue
		# Both shoulders at every distance, with working light parts on the
		# imported signs and striped posts. A pile of eight at one spot fails.
		for side: float in [-1.0, 1.0]:
			for back: float in [60.0, 40.0, 20.0, 0.5]:
				var post := back == 0.5
				var key := "w1_beacon_post" if post else "w1_sign_chevron"
				var part := "light_beacon" if post else "light_strip"
				var x := side * (run.road.half_width() + (0.6 if post else 0.9))
				var at := run.road.frame(float(mark.s) - back, x).origin
				var count := 0
				for n in _descendants(mark.node):
					if n is Node3D and n.scene_file_path == DressKit.MODELS % key and n.global_position.distance_to(at) < 0.01:
						var lens := n.find_child(part, true, false) as MeshInstance3D
						if lens != null and lens.is_visible_in_tree() and lens.mesh != null:
							count += 1
				ok(count == 1, "%s has one %s on side %.0f, %.1f m before the gap" % [mark.id, key, side, back])
	for flow_id: String in ["fast_vans", "fast_carriers", "slow_vans"]:
		var f := run.def.find("flows", flow_id)
		var kind := String(f.kinds[0])
		var speed := float(f.speed)
		var half := float(LevelCatalog.VEHICLES[kind].length) * 0.5
		var ramp := run.def.find_road("ramps", String(f.behaviours[0].ramp))
		var gap: Dictionary = {}
		for g: Dictionary in run.def.data.road.gaps:
			if absf(float(g.from) - float(ramp.at)) < 2.5:
				gap = g
		await _restart()
		var plan_clears: bool = run.sim._clears_gap({"v": speed, "half": half}, int(ramp.lane), gap)
		var from := float(gap.from)
		_platform(from - 150.0, from - 130.0, -3.6, 3.2)
		_runner(from - 140.0, -3.6, 3.2)
		# A truck put on the road by hand is not one of the plan's: the level
		# keeps the plan's own trucks on their wheels near a ramp, this one is
		# kept there by switching the rails off.
		run.traffic.rails_beyond = INF
		var v := run.traffic.spawn(kind, int(ramp.lane) - 1, from - 80.0, speed)
		v.cruise_speed = speed
		var top_y := -INF
		var guard := 0
		var at_lip := -1.0
		while guard < 900 and is_instance_valid(v):
			await _ticks(1)
			guard += 1
			top_y = maxf(top_y, v.global_position.y - run.road.path.point(v.s).y)
			if at_lip < 0.0 and v.s + v.half_length >= from:
				at_lip = v.speed
			if v.global_position.y < -3.0 or v.s - v.half_length > float(gap.to) + 20.0:
				break
		var fell := not is_instance_valid(v) or v.global_position.y < -3.0
		var cleared := not fell and v.s - v.half_length > float(gap.to) + 5.0 and not v.is_wreck
		print("NOTE ramp: %s at %.1f m/s (%.1f m/s at the lip) over the %.0f m gap: plan says %s, physics %s (rear at %.1f m, highest %.2f m, %s)" %
			[kind, speed, at_lip, float(gap.to) - from, "clears" if plan_clears else "falls", "clears" if cleared else ("falls" if fell else "stops"),
			(v.s - v.half_length) if is_instance_valid(v) else NAN, top_y, (v.wreck_reason if v.is_wreck else "not wrecked") if is_instance_valid(v) else "gone"])
		ok(cleared == plan_clears and (cleared or fell), "a %s at its flow speed %.0f m/s %s the %.0f m gap, as the plan says" %
			[kind, speed, "clears" if plan_clears else "falls into", float(gap.to) - from])

# ---- the tanker fixture: blasts -----------------------------------------------------------------

func _tanker() -> void:
	_open("res://tests/level/fixtures/haz_tanker.gd")
	await _restart()
	_platform(40.0, 70.0, 3.6, 3.2)
	_runner(55.0, 3.6, 3.2)
	var flashed := false
	var exploded_at := -1.0
	var flash_states := {}
	while run.clock < 3.5:
		await _ticks(1)
		var ids: Array = hz.blasts.get("warning_ids")
		if ids.has("fuel#0"):
			flashed = true
			var body := run.bodies.get("fuel#0", null) as Vehicle
			if body != null:
				var holder := body.get_node_or_null("BlastWarning") as Node3D
				if holder != null:
					flash_states[(holder.get_child(0) as MeshInstance3D).material_override] = true
		if exploded_at < 0.0 and not (hz.blasts.get("fireballs") as Array).is_empty():
			exploded_at = run.clock
	ok(flashed and flash_states.size() == 2, "a wrecked fuel tanker flashes its warning lamps until it goes off")
	near(exploded_at, 3.0, 0.11, "the plan sets it off 2 s after the wreck and the blast shows")
	ok(not run.bodies.has("fuel#0"), "the tanker is gone")
	while run.clock < 6.0:
		await _ticks(1)
	var balls: Array = hz.blasts.get("fireballs")
	ok(balls.is_empty(), "the fireball grows and fades within 2.8 s on the plan clock: %s" % [balls.map(func(f: Dictionary) -> String: return "%s at %.2f" % [f.id, f.t])])

	# explode() itself (LevelCatalog.BLAST; the exact distances are test_tanker's): within 5 m
	# kills, out to 15 m throws, a metre more is a near miss.
	var at := run.road.frame(300.0, 0.0).origin
	for case: Array in [[3.0, "kill"], [8.0, "throw"], [15.5, "near"]]:
		await _restart()
		var dist: float = case[0]
		_platform(300.0 + dist + Player.RADIUS - 1.0, 300.0 + dist + Player.RADIUS + 1.0, 0.0, 0.3, 2.0)
		_runner(300.0 + dist + Player.RADIUS, 0.0, 0.3)
		await _ticks(10)
		var throws: int = player.stats.throws
		hz.explode("test", at, LevelSim.EXPLOSION_RADIUS)
		await _ticks(2)
		match String(case[1]):
			"kill":
				ok(not player.alive and player.death_reason == "explosion" and _count(struck_log, ["test", "kill"]) == 1, "a runner %.0f m from a blast dies" % dist)
			"throw":
				ok(player.alive and player.stats.throws > throws and player.linear_velocity.y > 2.0 and player.linear_velocity.z < -2.0 and _count(struck_log, ["test", "throw"]) == 1,
					"a runner %.0f m from a blast is thrown away from it and up (%s)" % [dist, player.linear_velocity])
			"near":
				ok(player.alive and _count(near_log, "test") == 1 and struck_log.is_empty(), "a runner %.1f m from a blast earns one near miss" % dist)
	# Vehicles and loose bodies in range.
	await _restart()
	_platform(150.0, 170.0, 3.6, 3.2)
	_runner(160.0, 3.6, 3.2)
	var van := run.traffic.spawn("van", 2, 308.0, 0.0)
	van.cruise_speed = 0.0
	var far := run.traffic.spawn("van", 2, 340.0, 0.0)
	far.cruise_speed = 0.0
	var crate := RigidBody3D.new()
	crate.add_to_group("cargo")
	crate.collision_layer = Layers.WRECKS
	crate.collision_mask = Layers.VEHICLE_MASK
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	crate.add_child(cs)
	run.add_child(crate)
	crate.global_position = run.road.frame(294.0, -3.6).origin + Vector3.UP * 0.5
	_props.append(crate)
	await _ticks(30)
	hz.explode("test", at, LevelSim.EXPLOSION_RADIUS)
	await _ticks(3)
	ok(van.is_wreck and van.wreck_reason == "explosion" and van.linear_velocity.length() > 1.0, "a van 8 m away is wrecked and pushed (%.1f m/s)" % van.linear_velocity.length())
	ok(not far.is_wreck, "one 40 m away is not")
	ok(crate.linear_velocity.length() > 2.0, "loose cargo in range is pushed (%.1f m/s)" % crate.linear_velocity.length())

# ---- helpers ----------------------------------------------------------------------------------------

func _open(path: String) -> void:
	if run != null and is_instance_valid(run):
		run.free()
	_clear_props()
	run = LevelRun.create(path)
	ok(run.problems.is_empty(), "%s loads: %s" % [path.get_file(), run.problems])
	root.add_child(run)
	run.build()
	hz = run.hazards as LevelHazards
	hz.near_miss.connect(func(hid: String) -> void: near_log.append(hid))
	hz.struck.connect(func(hid: String, effect: String) -> void: struck_log.append([hid, effect]))

## The level start: traffic rebuilt, hazards reset, the clock running, and
## the runner parked on a platform out of everything's way.
func _restart() -> void:
	lab.release_all()
	_clear_props()
	run.place(0)
	run.begin()
	near_log.clear()
	struck_log.clear()
	_platform(10.0, 30.0, 7.0, 3.0)
	_runner(20.0, 7.0, 3.0)
	await _ticks(1)

func _clear_props() -> void:
	for p in _props:
		if is_instance_valid(p):
			p.free()
	_props.clear()

## A static, safe platform along the road from s0 to s1, its top `top` above the road.
func _platform(s0: float, s1: float, side: float, top: float, width := 3.0) -> void:
	var mid := (s0 + s1) * 0.5
	var b := lab.floor_box(run.road.frame(mid, side).origin + Vector3.UP * top, Vector3(width, 0.4, s1 - s0))
	_props.append(b)

## A fresh runner with its feet at (s, side, height), facing along the road.
func _runner(s: float, side: float, height: float, velocity := Vector3.ZERO) -> void:
	player = lab.spawn_player(run.road.frame(s, side).origin + Vector3.UP * (height + 0.01), 0.0, velocity)
	player.kill_height = -1000.0
	run.player_s = s

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		run.tick(player, TICK)

## Tick until the runner dies or `done` says so; returns the ticks used.
func _until_dead_or(done_when: Callable, limit: int) -> int:
	var n := 0
	while n < limit and player.alive and not done_when.call():
		await _ticks(1)
		n += 1
	return n

func _count(log: Array, entry: Variant) -> int:
	var n := 0
	for e: Variant in log:
		n += 1 if e == entry else 0
	return n

func _descendants(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	for c in node.get_children():
		out.append(c)
		out.append_array(_descendants(c))
	return out

func _crate_places(crates: Array) -> Array:
	var out: Array = []
	for c: RigidBody3D in crates:
		out.append(c.global_position)
	return out

## A lamp of the hazard covers MIN_PIXELS or more at its sight distance, seen
## from a runner's eye on a van roof in a lane, with nothing solid in between.
func _visible(h: Hazard, from_s: float, side: float) -> bool:
	var eye := run.road.frame(from_s, side).origin + Vector3.UP * (3.2 + Player.EYE_HEIGHT)
	var lamps: Array = h.get("_lamps")
	var space := run.get_world_3d().direct_space_state
	for mi: MeshInstance3D in lamps:
		if not mi.is_visible_in_tree():
			continue
		var box_size := (mi.mesh as BoxMesh).size if mi.mesh is BoxMesh else Vector3.ONE * (mi.mesh as TorusMesh).outer_radius * 2.0
		var size := minf(box_size.x, box_size.y)
		var at := mi.global_position
		var pixels := size / eye.distance_to(at) * rad_to_deg(1.0) * (1080.0 / 90.0)
		var q := PhysicsRayQueryParameters3D.create(eye, at, Layers.SOLID)
		if pixels >= MIN_PIXELS and space.intersect_ray(q).is_empty():
			return true
	return false

## Every hazard's state and the place of everything under it, rounded,
## taken right after a reset (before physics moves anything).
func _snapshot() -> String:
	var out := {}
	for h in hz.list:
		var parts: Array = [h.state, h.warning]
		for n in _descendants(h):
			if n is Node3D:
				var p := (n as Node3D).global_position
				parts.append([String(n.name), snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001), (n as Node3D).visible])
		out[h.id] = parts
	return JSON.stringify(out)
