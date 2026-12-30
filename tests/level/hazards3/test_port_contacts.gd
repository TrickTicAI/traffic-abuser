## Probe the shipped models with fresh runner capsules. Step the hazard
## clock explicitly to test both sides of a contact at the same instant.
## The *_run tests exercise the events and physics at full speed.
extends "res://tests/level/crossing/check.gd"

const TICK := 1.0 / 120.0
const RAM := preload("res://tests/level/hazards3/fixtures/ram_road.gd")
var lab: Lab

func _initialize() -> void:
	await process_frame
	lab = Lab.make(self)
	var clock := _start("res://levels/w1/01_clock_in.gd")
	_loaded(clock)
	_ball(clock.hazards.hazard("wharf_ball"))
	await _dozer(clock.hazards.hazard("yard_dozer"))
	_drop(clock.hazards.hazard("crane_drop"))
	_beam(clock.hazards.hazard("clock_scanner"))
	_beam(clock.hazards.hazard("shift_laser"))
	clock.place(1)
	for id: String in ["shift_laser", "clock_scanner"]:
		var h := clock.hazards.hazard(id) as Hazard
		_pose(h, 23.0)
		var beam := h.get("beam") as MeshInstance3D
		var glow := h.get("_beam_light") as OmniLight3D
		ok(beam.is_visible_in_tree() and not h.get("aim").visible and glow.light_color.r > 0.9
			and glow.light_color.g < 0.2 and glow.light_energy > 0.0, "%s red at 23 s from the quay restart" % id)
		_check(h, beam.global_position - Vector3.UP * 0.9, "laser", "early live contact after restart")
	clock.free()
	var last := _start("res://levels/w1/08_last_exit.gd")
	_drum(last.hazards.hazard("drum"))
	last.free()
	var shove := _start(RAM.make())
	shove.watch(LevelTuning.along(160.0), LevelPlan.DT)
	_ram(shove.hazards.hazard("ram"))
	shove.free()
	lab.release_all()
	done()

func _start(source: Variant) -> LevelRun:
	var run := LevelRun.create(source)
	root.add_child(run)
	run.build()
	run.place(0)
	run.begin()
	return run

func _pose(h: Hazard, time: float) -> void:
	h.run.sim.time = time
	h.advance(null, TICK)

func _check(h: Hazard, feet: Vector3, effect: String, label: String) -> void:
	var player := lab.spawn_player(feet)
	var result := {"why": "clear"}
	player.died.connect(func(why: String) -> void: result.why = why)
	h.advance(player, TICK)
	if player.stats.throws > 0:
		result.why = "throw"
	ok(result.why == effect, "%s %s expected %s, got %s" % [h.id, label, effect, result.why])

func _loaded(run: LevelRun) -> void:
	run.watch(LevelTuning.along(622.0), LevelPlan.DT)
	var h := run.hazards.hazard("drum_rack") as Hazard
	h.advance(null, TICK)
	var body := run.body_of(h.get("roof_vid"))
	var drum := h.get_node("RoofDrum") as Node3D
	if body == null or not drum.visible:
		ok(false, "Clock In has a visible drum riding the loaded truck")
		return
	var p := body.to_local(drum.global_position)
	var deck := body.hull.top_height(p.x, p.z, true)
	ok(deck >= 3.9 and absf(p.y - LevelRoofDrum.radius() - deck) < 0.01,
		"Clock In drum sits on top of the crates at %.2f m" % deck)

func _ball(h: Hazard) -> void:
	var swing := h.get("swing") as Node3D
	var end := Vector3.DOWN * LevelAbove.BALL_CHAIN
	_pose(h, 0.0)
	var held := swing.global_transform * end
	ok((h.get_node("SafeContact") as StaticBody3D).collision_layer == Layers.RUNNER_ONLY, "held weight is solid")
	_pose(h, h.data.phase + h.data.active * 0.5)
	var centre := swing.global_transform * end
	var r := LevelAbove.BALL_RADIUS * swing.global_basis.x.length()
	ok(held.distance_to(centre) > 4.0, "weight swings from the side across the pier")
	var feet := centre - Vector3.UP * 0.9
	_check(h, feet + Vector3(r, 0, r) * 0.92, "clear", "outside round edge")
	_check(h, feet + Vector3.RIGHT * (r + Player.RADIUS - 0.04), "throw", "graze at equator")
	var first: Vector3 = h.volumes()[0].throw
	_pose(h, h.data.phase + h.data.active * 0.5 + h.data.active / h.data.params.passes)
	var second: Vector3 = h.volumes()[0].throw
	ok(first.dot(h.global_basis.x) > 0.0 and second.dot(h.global_basis.x) < 0.0, "ball returns across the pier")
	_check(h, feet, "throw", "return swing")

func _dozer(h: Hazard) -> void:
	h.run.sim.hazard_switch(h.id).fires.append(0.0)
	var rig := h.get_node("Dozer_2") as Node3D
	_pose(h, 0.1)
	var start := rig.global_position
	ok(rig.visible and (rig.get_node("SafeContact") as StaticBody3D).collision_layer == Layers.RUNNER_ONLY, "waiting blade blocks the runner")
	# Run into the stationary blade above road level. Without a solid
	# warning the runner would have passed a metre through it in 30 ticks.
	var player := lab.spawn_player(rig.to_global(Vector3(0, 1.6, 2.0)), rig.global_rotation.y, -rig.global_basis.z * 12.5)
	lab.hold("move_forward")
	await lab.ticks(30)
	lab.release_all()
	var z := rig.to_local(player.global_position).z
	ok(player.alive and z > 0.1 and z < 0.5, "physical blade stops the runner safely at %.2f m" % z)
	_pose(h, h.data.warn + 0.5)
	ok((rig.global_position - start).dot(h.global_basis.z) > 4.0, "blade advances toward runner")
	_check(h, rig.to_global(Vector3(4, 0.2, 0)), "clear", "beside blade")
	_check(h, rig.to_global(Vector3(0, 0.2, 0)), "crushed", "on blade")

func _drop(h: Hazard) -> void:
	h.run.sim.hazard_switch(h.id).fires.append(0.0)
	_pose(h, h.data.warn + 0.02)
	_check(h, h.to_global(Vector3(h.run.def.lane_offset(1), 0.1, 0)), "clear", "adjacent lane")
	_check(h, h.to_global(Vector3(h.run.def.lane_offset(2), 0.1, 0)), "crushed", "under landing")

func _beam(h: Hazard) -> void:
	var beam := h.get("beam") as MeshInstance3D
	var aim := h.get("aim") as Node3D
	var t := float(h.data.phase)
	_pose(h, t - 0.2)
	ok(aim.visible and not beam.visible, "%s only the dashed sight during charge" % h.id)
	_check(h, aim.global_position - Vector3.UP * 0.9, "clear", "warning")
	_pose(h, t + 0.2)
	var start := beam.global_position
	_pose(h, t + 0.75 * h.data.active / h.data.params.passes)
	ok(start.distance_to(beam.global_position) > 1.0, "%s live sweep turns" % h.id)
	if h.id == "clock_scanner":
		_check(h, h.to_global(Vector3(h.run.def.lane_offset(1), 3.5, 0)), "clear", "uncovered lane")
	var bounds := beam.transform * beam.mesh.get_aabb()
	var boxes := h.volumes()
	ok(beam.visible and not aim.visible and boxes.size() == 1 and bounds.is_equal_approx(boxes[0].box),
		"%s imported beam matches its active volume" % h.id)
	_check(h, beam.global_position + Vector3.UP * (bounds.size.y * 0.5 + 0.2), "clear", "over beam")
	_check(h, beam.global_position - Vector3.UP * 0.9, "laser", "through beam")

func _drum(h: Hazard) -> void:
	var drum := h.get_node("RoofDrum") as Node3D
	var body := h.run.body_of(h.get("roof_vid"))
	_pose(h, 0.0)
	if body == null or not body.has_node("DrumCargo"):
		ok(false, "Last Exit starts with solid cargo on the carrier")
		return
	var cargo := body.get_node("DrumCargo") as CollisionShape3D
	var rest := drum.global_position
	ok(cargo.shape is CylinderShape3D and rest.distance_to(cargo.global_position) < 0.01, "cargo cylinder aligned to the strapped drum")
	h.run.sim.hazard_switch(h.id).fires.append(0.0)
	_pose(h, 0.5)
	ok(not cargo.disabled and not drum.get_node("Strap").visible, "rocking drum stays solid after strap releases")
	_check(h, rest - Vector3.UP * 0.6, "clear", "warning is harmless")
	_pose(h, h.data.warn + 0.5)
	ok(cargo.disabled and rest.distance_to(drum.global_position) > 1.0, "rolling drum leaves its old spot clear")
	_check(h, drum.global_position + Vector3.UP * (LevelRoofDrum.radius() + 0.2), "clear", "jump above roll")
	var rim := drum.global_position + (body.global_basis.y + body.global_basis.z) * LevelRoofDrum.radius()
	_check(h, rim - Vector3.UP * 0.12, "clear", "skim over round rim")
	_check(h, drum.global_position - Vector3.UP * 0.6, "crushed", "rolling contact")
	_pose(h, h.data.warn + LevelRoofDrum.roll_dist(h.data, body.kind) / LevelRoofDrum.speed(h.data) + 0.2)
	ok(drum.visible and not h.warning and h.volumes().is_empty(), "unlit fallen drum is harmless")

func _ram(h: Hazard) -> void:
	var ram := h.get("ram") as Node3D
	_pose(h, 0.2)
	var start := ram.global_position
	ok(ram.visible and (ram.get_node("SafeContact") as StaticBody3D).collision_layer == Layers.RUNNER_ONLY, "ram solid during warning")
	_pose(h, h.data.warn + 0.3)
	ok(start.distance_to(ram.global_position) > 1.0, "ram moves alongside convoy")
	_check(h, ram.to_global(Vector3(0, 6, -1)), "clear", "above ram")
	_check(h, ram.to_global(Vector3(0, 0.2, -1)), "crushed", "ram contact")
