## Inspect the built decks on each preset, then follow traffic through
## Clock In in the dressed main scene. The preview observer moves the
## simulation window. No player inputs or forced hazards.
extends "res://tests/level/crossing/check.gd"

const CLOCK := "res://levels/w1/01_clock_in.gd"
const DT := 1.0 / 120.0
var counts := {}
var missed := {}
var worst := {}
var rails := 0
var approach := 0
var corners := 0
var exit_depth := 0.0
var dozer_samples := 0

func _initialize() -> void:
	await process_frame
	for preset: String in Tuning.PRESETS:
		if preset == Tuning.DEFAULT:
			continue
		Tuning.pin(Tuning.of(preset))
		var level := LevelRun.create(CLOCK)
		root.add_child(level)
		level._build_road()
		await physics_frame
		_geometry(level, preset)
		level.free()
	var lab := RoadsideLab.start(self)
	lab.game.load_level(CLOCK)
	var run := lab.game.course as LevelRun
	ok(lab.game.look.built != null, "Clock In has its port scenery")
	lab.game.player.process_mode = Node.PROCESS_MODE_DISABLED
	PhysicsServer3D.set_active(true)
	await physics_frame
	_geometry(run, Tuning.DEFAULT)
	var dozer := run.hazards.hazard("yard_dozer") as Hazard
	for i in 120 * 34:
		await physics_frame
		run.watch(LevelTuning.along(40.0 + run.clock * 24.0), DT)
		if i % 4 != 0:
			continue
		for v: Vehicle in run.traffic.vehicles:
			_measure(run, v)
		for v: Vehicle in run.uppers.service_pier.traffic.vehicles:
			_measure(run, v)
		for v: Vehicle in run.cross.bodies().values():
			_measure(run, v)
		for box: Dictionary in dozer.volumes():
			var p: Vector3 = box.xform * Vector3(0.0, 0.0, -0.2)
			dozer_samples += 1
			if _pavement(run, p).get("collider") != run.road.body:
				missed["dozer"] = p
	print("CLOCK wheel probes ", counts, " worst offsets ", worst)
	ok(missed.is_empty(), "wheel and blade probes without road support: %s" % [missed])
	ok(counts.get("loading_crates#0", 0) > 100 and dozer_samples > 0, "loading truck %d wheel rays and %d blade checks" % [counts.get("loading_crates#0", 0), dozer_samples])
	ok(rails > 0 and approach > 0 and corners > 0, "%d rail, %d pier approach and %d corner samples" % [rails, approach, corners])
	ok(counts.get("yard_vans#0", 0) > 0 and exit_depth > 2.0, "crossing van and dispatch exit (descent %.2f m)" % exit_depth)
	await _road_end(run)
	lab.game.queue_free()
	await process_frame
	done()

func _geometry(run: LevelRun, preset: String) -> void:
	var main := run.road
	var up: Road = run.uppers.service_pier.road
	var geo: LevelUpper = run.uppers.service_pier.geo
	var c: Dictionary = LevelCrossing.list(run.def)[0]
	var f := main.frame(float(c.at))
	var crossing := run.cross.xs[0].node.get_node("CrossRoad") as StaticBody3D
	# The service pier used to stop in mid-air just beyond the cross
	# street. Cast up from the actual paved approach under the span.
	var clearance := INF
	var overhead := 0
	for x in range(10, 60):
		var p := f * Vector3(float(x), 0.0, 0.0)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.1, p + Vector3.UP * 14.0, Layers.DEADLY)
		q.hit_back_faces = false
		var hit := run.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			clearance = minf(clearance, hit.position.y - p.y)
			if _pavement(run, p).get("collider") == crossing:
				overhead += 1
	ok(overhead >= 4 and clearance >= Dressing.CLEAR, "%s pier clears %d m of crossing by %.2f m" % [preset, overhead, clearance])
	var room := geo.s_from - LevelRun.UPPER_APPROACH - up.from_s
	ok(room > 12.0, "%s pier trucks spawn with %.1f m of road behind them" % [preset, room])
	var gap: Array = main.gaps[0]
	var middle := main.path.point((gap[0] + gap[1]) * 0.5)
	ok(gap[1] - gap[0] >= LevelTuning.along(40.0) and _pavement(run, middle).is_empty(), "%s open water, %.1f m" % [preset, gap[1] - gap[0]])
	var sim := LevelSim.new(run.plan)
	sim.formation(0)
	for id: String in ["loading_crates#0", "shift_1#0", "shift_2#0"]:
		var car := sim.find(id)
		var rear := float(car.s) - float(car.half)
		ok(rear >= gap[1] and _pavement(run, main.frame(rear, float(car.side)).origin).get("collider") == main.body,
			"%s %s starts %.2f m past the far bank" % [preset, id, rear - gap[1]])
	var end := LevelCrossing.exit_u(run.def, c)
	ok(_pavement(run, f * Vector3(-end + 0.1, 0, 0)).get("collider") == crossing and _pavement(run, f * Vector3(-end - 0.1, 0, 0)).is_empty(), "%s crossing ends on the marked line" % preset)

func _pavement(run: LevelRun, p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.DOWN * 0.3, Layers.DEADLY)
	q.hit_back_faces = false
	return run.get_world_3d().direct_space_state.intersect_ray(q)

## The crane can stop the entire convoy before the bank. Send an extra
## van down the unblocked lane after the observation to isolate the fall.
func _road_end(run: LevelRun) -> void:
	var gap: Array = run.road.gaps[0]
	var van := run.traffic.spawn("van", 0, gap[0] - 20.0, LevelTuning.along(18.0))
	var start := van.global_position.y
	var drop := 0.0
	var lifted := false
	var guided := false
	for i in 120 * 5:
		await physics_frame
		if not is_instance_valid(van):
			break
		if van.s < gap[0]:
			guided = guided or van.on_rails
		drop = maxf(drop, start - van.global_position.y)
		if drop > 3.0 and van.on_rails:
			lifted = true
	ok(guided and drop > 8.0 and not lifted, "distant van falls %.1f m, rails re-engaged %s" % [drop, lifted])

func _measure(run: LevelRun, v: Vehicle) -> void:
	if not is_instance_valid(v) or v.is_queued_for_deletion():
		return
	var id := String(v.get_meta("plan_id"))
	if v.road == run.road and not run.bodies.has(id):
		if v.on_rails and v.global_position.y < run.road.path.point(v.s).y - 2.0:
			missed[id] = "rails past the lip"
		return
	# The ball and blade deliberately push vehicles off their roads.
	if v.is_wreck or v.sliding or v.has_meta("left_level") or v.get_meta("hold_move", "") == "swerve_off":
		return
	if v.on_rails:
		rails += 1
	if v.has_meta("upper") and v.s < run.uppers.service_pier.geo.s_from:
		approach += 1
	if v.road == run.road and absf(float(v.road.path._piece(v.s).k)) > 0.0:
		corners += 1
	if id == "dispatch#0":
		exit_depth = maxf(exit_depth, -v.global_position.y)
	for w in v._wheel_local:
		var p := v.to_global(w - Vector3.UP * Vehicle.RAY_TOP)
		var hit := _pavement(run, p)
		counts[id] = int(counts.get(id, 0)) + 1
		# As in Vehicle, retry a ray that coincides with a triangle seam.
		if hit.is_empty() or String(hit.collider.name) not in ["RoadBody", "CrossRoad"]:
			hit = _pavement(run, p - v.global_basis.z * 0.01)
		if hit.is_empty() or String(hit.collider.name) not in ["RoadBody", "CrossRoad"]:
			missed[id] = "at %.2f s, %.2f m" % [run.clock, v.s]
		else:
			worst[id] = maxf(float(worst.get(id, 0.0)), absf(p.y - hit.position.y))
