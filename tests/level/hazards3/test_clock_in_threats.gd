## Automated encounter tests on Clock In itself. Start the real traffic plan
## just upstream of each hazard, with the player placed on a roof. This
## isolates the decision from earlier jumps. test_bot_levels_0 plays it all.
extends "res://tests/level/crossing/check.gd"

const LEVEL := "res://levels/w1/01_clock_in.gd"
const TICK := 1.0 / 120.0

var lab: Lab
var run: LevelRun
var strike := ""

func _initialize() -> void:
	await process_frame
	lab = Lab.make(self)
	run = LevelRun.create(LEVEL)
	root.add_child(run)
	run.build()
	run.hazards.struck.connect(func(id: String, _effect: String) -> void: strike = id)
	await physics_frame
	var crane := run.hazards.hazard("crane_drop") as Hazard
	var rig := crane.get_node("Crane") as Node3D
	var origin := rig.to_global(Vector3(10.55, 2.04, 0.0))
	var query := PhysicsPointQueryParameters3D.new()
	query.position = origin
	query.collision_mask = Layers.SCENERY
	var contacts := run.get_world_3d().direct_space_state.intersect_point(query)
	ok(contacts.any(func(c: Dictionary) -> bool: return c.collider == crane.get_node("PortalLegs")),
		"the portal's wheel sill blocks the player at its visible, stretched position")
	await _ride("crane_drop", "quay_4#0", 16.0, "crushed")
	await _ride("crane_drop", "pier_2#0", 18.0, "clear")
	await _shove()
	await _ride("wharf_ball", "pier_3#0", 22.0, "throw")
	await _ride("wharf_ball", "pier_2#0", 22.0, "clear")
	# A late reflex or an early hop should both fail. Two launches
	# 0.2 s apart should work, with no frame-perfect input needed.
	for lead: float in [0.0, 0.05, 0.25, 0.45, 0.8]:
		var answer := "clear" if lead in [0.25, 0.45] else "laser"
		await _ride("shift_laser", "shift_1#0", 27.0, answer, lead)
		await _ride("clock_scanner", "clock_van#0", 29.3, answer, lead)
	run.queue_free()
	done()

func _approach(roof: String, start: float) -> Vehicle:
	strike = ""
	var formation := LevelSim.new(run.plan)
	formation.reset()
	formation.advance_to(start)
	run._formations[0] = formation
	run.place(0)
	run.watch(float(formation.find(roof).s), LevelPlan.DT)
	run.begin()
	return run.body_of(roof)

# Follow the service pier as the live event fires on the road below. The
# target has to be a physical truck before the blade reaches it.
func _shove() -> void:
	var pier := _approach("pier_2#0", 18.0)
	var dozer := run.hazards.hazard("yard_dozer") as Hazard
	var blade := dozer.get_node("Dozer_2") as Node3D
	var first := Vector3.ZERO
	var approach := 0.0
	var sideways := 0.0
	var pushed_at := INF
	var target := run.body_of("loading_crates#0")
	for tick in 840:
		await physics_frame
		var focus := run.road.track_s(pier.global_position, run.player_s)
		run.watch(focus, TICK)
		if blade.visible and dozer.state == "warn":
			first = blade.global_position
		if blade.visible and dozer.state == "active" and first != Vector3.ZERO:
			approach = maxf(approach, first.distance_to(blade.global_position))
		if is_instance_valid(target) and target.freeze and target.get_meta("plan_shove", "") == dozer.id:
			if is_inf(pushed_at):
				pushed_at = target.s - focus
			sideways = maxf(sideways, -target.side)
	ok(approach > 40.0, "lit dozer drives %.1f m toward the pier approach" % approach)
	ok(pushed_at > 0.0 and pushed_at < 70.0 and sideways > 7.0,
		"blade shoves the real crate truck %.1f m left, starting %.1f m ahead of the tanker" % [sideways, pushed_at])
	var shoves := run.sim.log.filter(func(e: Dictionary) -> bool: return e.what == "shove")
	ok(shoves.size() == 1 and shoves[0].id == "loading_crates#0", "only the crate truck is shoved")

func _ride(id: String, roof: String, start: float, expected: String, lead := 0.0) -> void:
	var body := _approach(roof, start)
	var hazard := run.hazards.hazard(id) as Hazard
	# The quay transfer launches from the cab, ahead of the crates.
	var feet := body.stand_point()
	if roof == "quay_4#0":
		feet = Vector3(0.0, body.hull.top_height(0.0, -5.4), -5.4)
	var player := lab.spawn_player(body.to_global(feet + Vector3.UP * 0.01),
		body.global_rotation.y, body.linear_velocity)
	var warned := 0.0
	var live := true
	var peak := 0.0
	var previous := Vector3.ZERO
	var jumped := false
	var result := "short"
	var first := Vector3.ZERO
	var travel := 0.0
	var part: Node3D
	match id:
		"crane_drop": part = hazard.get("loads")[1].node
		"wharf_ball": part = hazard.get_node("SafeContact")
		_: part = hazard.get("beam")
	# Allow the van to clear the far edge after a slower merge.
	for tick in roundi(6.0 / TICK):
		await physics_frame
		run.tick(player, TICK)
		if hazard.state == "warn":
			warned += TICK
		live = live and hazard.state == "active" and part.is_visible_in_tree() and not hazard.volumes().is_empty()
		if tick == 0:
			first = part.global_position
		else:
			peak = maxf(peak, previous.distance_to(part.global_position) / TICK)
		previous = part.global_position
		travel = maxf(travel, first.distance_to(part.global_position))
		if not player.alive:
			result = player.death_reason
			break
		if player.stats.throws > 0:
			result = "throw"
			break
		# Measure lead to the moving beam where it will meet this lane.
		# The fixed post can be several metres ahead of the actual hit.
		var point := hazard.to_local(player.global_position)
		var distance := point.z
		if lead > 0.0:
			distance += LevelAbove.beam_z(run.def, hazard.data, point.x, run.hazard_clock + lead)
		if lead > 0.0 and not jumped and player.on_ground and distance < lead * player.linear_velocity.length():
			player.press_jump()
			jumped = true
		if distance < -6.0:
			result = "clear"
			break
	var label := "%s from %s, %s" % [id, roof, "%.2f s lead" % lead if lead > 0.0 else "passive"]
	var source := "" if expected == "clear" else id
	ok(result == expected and jumped == (lead > 0.0) and strike == source, "%s at %.2f s expected %s, got %s from %s" % [label, run.clock, expected, result, strike])
	if id == "crane_drop":
		ok(warned >= 1.0, "%s showed warning for %.2f s during approach" % [label, warned])
	else:
		ok(live, "%s visible and live throughout the approach" % label)
	if id == "wharf_ball":
		ok(peak > 20.0, "%s reached %.1f m/s" % [label, peak])
	ok(travel > 2.0, "%s moved %.2f m through approach" % [label, travel])
	await lab.clear()
