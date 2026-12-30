## The spillway leaf and the steam jets (level 2-8 Dam Run, LevelLeaf and
## hazards/spillway_leaf.gd, hazards/steam_jet.gd), on the fixture
## tests/level/fixtures/leaf_lab.gd:
##   - the plan: the leaf's program on the hazards' clock (a steady 1.0 s rise
##     to 30 degrees, held 0.5 s, down in 1.0 s; green only while it is down
##     and the bells are not ringing); the stop line lets a vehicle on only
##     when it can be off before the rise, so no vehicle is ever on the leaf
##     while it moves; the catchers stand past the leaf through a rise;
##   - the game: the leaf body follows the plan's angle; a runner standing on
##     its front half is thrown up and back by the turn; a runner who runs up
##     it and presses jump during the rise is launched forward. Take-off speed,
##     apex and where the feet come down to a flatbed deck (1.4 m) are printed
##     as MEASURE lines for the "first" preset and the game's default preset,
##     with the range of press ticks that land on a catcher's deck;
##   - a steam jet throws a runner standing on a roof straight up at 14 m/s
##     and never kills.
extends "res://tests/level/check.gd"

const LAB_LEVEL := "res://tests/level/fixtures/leaf_lab.gd"
const TICK := 1.0 / 120.0
## A catcher's deck: an empty flatbed whose front is on the catch line.
const DECK := 1.4

var lab: Lab
var run: LevelRun
var player: Player
var leaf_node: Node3D
var _died := false
var _why := ""

func _initialize() -> void:
	await process_frame
	_plan()
	lab = Lab.make(self)
	for preset: String in ["first", Tuning.DEFAULT]:
		OS.set_environment("TA_PRESET", preset)
		pinned_preset = Tuning.pin(Tuning.of(preset))
		print("preset: %s" % pinned_preset.line())
		_open()
		await _game(preset)
		lab.release_all()
		run.queue_free()
		await physics_frame
	done()

# ---- the plan ---------------------------------------------------------------------------

func _plan() -> void:
	var def := LevelBuilder.from_script(LAB_LEVEL)
	ok(def != null and LevelBuilder.problems(def).is_empty(), "the leaf lab loads: %s" % [LevelBuilder.problems(def) if def != null else "no level"])
	var plan := LevelPlan.make(def, "standard")
	var h: Dictionary = LevelLeaf.leaves(plan)[0]
	near(LevelLeaf.angle(h, 3.0), 0.0, 0.001, "plan: flat as the rise starts")
	near(LevelLeaf.angle(h, 3.5), 15.0, 0.001, "plan: half way up half way through the 1.0 s rise (one steady rate)")
	near(LevelLeaf.angle(h, 4.0), 30.0, 0.001, "plan: 30 degrees after 1.0 s")
	near(LevelLeaf.angle(h, 4.4), 30.0, 0.001, "plan: held up")
	near(LevelLeaf.angle(h, 5.0), 15.0, 0.001, "plan: half way down")
	near(LevelLeaf.angle(h, 5.6), 0.0, 0.001, "plan: down after 2.5 s")
	ok(LevelLeaf.lamp(h, 6.0) == "green" and LevelLeaf.lamp(h, 10.4) == "red" and LevelLeaf.lamp(h, 3.2) == "red",
		"plan: green while down, red with the bells and while it moves")
	near(LevelLeaf.to_rise(h, 6.0), 5.0, 0.001, "plan: the next rise is 5.0 s after the line goes green")
	ok(LevelPlan.cycle_state(h, 3.5) == "active" and LevelPlan.cycle_state(h, 10.5) == "warn" and LevelPlan.cycle_state(h, 7.0) == "off",
		"plan: the hazard is active while the leaf moves and warns while the bells ring")
	var sim := LevelSim.new(plan)
	sim.reset()
	var far := LevelLeaf.far_end(h)
	var crossed := {}
	var caught := 0
	var rises := 0
	while sim.time < 60.0:
		sim.step(LevelPlan.DT)
		for v: Dictionary in sim.vehicles:
			if String(v.flow).begins_with("l") and float(v.s) - float(v.half) > far:
				crossed[v.id] = true
		# Half way up each rise: is a catcher standing past the leaf in L1?
		var u := LevelLeaf.cycle_u(h, sim.time)
		if u >= 0.5 and u < 0.5 + LevelPlan.DT:
			rises += 1
			for v: Dictionary in sim.vehicles:
				if String(v.kind) == "flatbed" and v.has("c_line") and absf(float(v.s) + float(v.half) - float(v.c_line)) < 1.5 and float(v.v) < 0.5:
					caught += 1
	var on_leaf := sim.log.filter(func(e: Dictionary) -> bool: return String(e.what) == "leaf")
	ok(on_leaf.is_empty(), "plan: no vehicle is on the leaf while it moves in 60 s (%s)" % [on_leaf.slice(0, 3)])
	ok(crossed.size() >= 6, "plan: the queues cross on green (%d vehicles past the leaf in 60 s)" % crossed.size())
	ok(caught >= 2, "plan: a catcher stands with its front on the catch line half way up %d of %d rises" % [caught, rises])
	var overlaps := sim.log.filter(func(e: Dictionary) -> bool: return String(e.what) == "overlap" or String(e.what) == "pileup")
	ok(overlaps.is_empty(), "plan: nothing runs into anything at the line (%s)" % [overlaps.slice(0, 3)])

# ---- the game ---------------------------------------------------------------------------

func _open() -> void:
	run = LevelRun.create(LAB_LEVEL)
	ok(run.problems.is_empty(), "the leaf lab runs: %s" % [run.problems])
	root.add_child(run)
	run.build()
	leaf_node = run.hazards.call("hazard", "leaf")
	ok(leaf_node != null and leaf_node.get("leaf") != null, "game: the leaf has a body")

func _restart() -> void:
	lab.release_all()
	run.place(0)
	run.begin()

func _height() -> float:
	var s := run.road.track_s(player.global_position, run.player_s)
	return player.global_position.y - run.road.path.point(s).y

func _road_s() -> float:
	return run.road.track_s(player.global_position, run.player_s)

## A runner on the leaf `r` metres from the hinge, in L1's line, facing along the road.
func _on_leaf(r: float) -> void:
	var leaf: RigidBody3D = leaf_node.get("leaf")
	var side := run.def.lane_offset(1.0) - (run.def.lane_offset(1.0) + run.def.lane_offset(2.0)) * 0.5
	var at: Vector3 = leaf_node.call("deck_point", r, side) + leaf.global_transform.basis.y * 0.03
	var fwd := -run.road.frame(float(leaf_node.data.at)).basis.z
	player = lab.spawn_player(at, atan2(-fwd.x, -fwd.z), leaf_node.call("velocity_at", at))
	player.kill_height = -1000.0
	_died = false
	player.died.connect(func(r2: String) -> void:
		_died = true
		_why = r2)
	run.player_s = float(leaf_node.data.at) + r

## Ticks until the hazards' clock reaches `t` (a stand-in runner off to the side keeps the run ticking).
func _until(t: float) -> void:
	var n := 0
	while run.hazard_clock < t - 0.0001 and n < 6000:
		await physics_frame
		run.tick(player, TICK)
		n += 1

func _game(preset: String) -> void:
	var h: Dictionary = leaf_node.data
	var rise0 := float(h.phase) + float(h.period)       # the second rise: the queues have come up by then
	# Angle check while a parked runner stands on L3's start van.
	_restart()
	player = lab.spawn_player(run.road.frame(float(h.at) - 60.0, run.def.lane_offset(3.0)).origin + Vector3.UP * 30.0)
	player.kill_height = -1000.0
	player.gravity_scale = 0.0
	var worst := 0.0
	await _until(rise0 - 0.2)
	var leaf: RigidBody3D = leaf_node.get("leaf")
	var home: Transform3D = leaf_node.get("_home")
	for i in 300:
		await physics_frame
		run.tick(player, TICK)
		var pitch := rad_to_deg((-home.basis.z).signed_angle_to(-leaf.global_transform.basis.z, home.basis.x))
		worst = maxf(worst, absf(pitch - LevelLeaf.angle(h, run.hazard_clock)))
	near(worst, 0.0, 0.5, "game (%s): the leaf body is at the plan's angle through a cycle (worst %.2f deg)" % [preset, worst])
	# Standing still on the front half through the rise.
	var stand := await _launch(12.0, -100000, rise0)
	ok(not stand.is_empty() and bool(stand.thrown) and not bool(stand.died), "game (%s): standing on the leaf's front half, the rise throws the runner and does not kill" % preset)
	if not stand.is_empty() and bool(stand.thrown):
		print("MEASURE leaf (%s) standing at 12 m: take-off %.2f m/s up, %.2f m/s along the road at %.2f s into the rise; apex %.2f m above the road; feet back at %.1f m: %.1f m from the hinge (%s)" % [
			preset, float(stand.vy), float(stand.along), float(stand.t_off), float(stand.apex), float(stand.down_at), float(stand.down_at) - float(h.at), String(stand.on)])
		ok(float(stand.along) < 0.5 and float(stand.down_at) - float(h.at) < 20.0, "game (%s): a standing throw goes up and slightly back, onto the leaf or behind it (%.1f m from the hinge)" % [preset, float(stand.down_at) - float(h.at)])
	# Running up from 1.5 m and jumping k ticks into the rise.
	var catch_front := LevelLeaf.far_end(h) + 18.0
	var catch_from := catch_front - 14.0 + 0.4
	var catch_to := catch_front - 2.96 - 0.4
	var works: Array = []
	var rows: Array = []
	for k in range(0, 121, 6):
		var r := await _launch(1.5, k, rise0, true)
		if r.is_empty() or not bool(r.thrown):
			rows.append("%d:none(%s %s)" % [k, _why, r.get("where", "")])
			continue
		var good := float(r.down_at) >= catch_from and float(r.down_at) <= catch_to and not bool(r.died)
		rows.append("%d:%s %.1fup %.1ffwd %.1fm @%.1f" % [k, "ok" if good else "--", float(r.vy), float(r.along), float(r.apex), float(r.down_at) - float(h.at)])
		if good:
			works.append(k)
	print("MEASURE leaf (%s) run-up from 1.5 m, jump pressed k ticks into the rise (rise 120 ticks; catcher deck %.1f-%.1f m from the hinge): %s" % [
		preset, catch_from - float(h.at), catch_to - float(h.at), ", ".join(rows)])
	var first := int(works.min()) if not works.is_empty() else 0
	var last := int(works.max()) if not works.is_empty() else -6
	print("MEASURE leaf (%s) launch window onto the catcher deck: press from tick %d to tick %d of the rise (%.2f s, sampled every 6 ticks)" % [preset, first, last, float(last - first + 6) * TICK])
	ok(float(last - first + 6) * TICK >= 0.25, "game (%s): a range of press ticks of at least 0.25 s lands on the catcher's deck (%d to %d)" % [preset, first, last])
	await _jet(preset)

## One rise with the runner on the leaf `r` m from the hinge, placed 0.2 s
## before it starts; jump pressed `k` ticks after it starts (negative: never),
## running forward from the placement when `run_up`.
func _launch(r: float, k: int, rise0: float, run_up := false) -> Dictionary:
	_restart()
	player = lab.spawn_player(run.road.frame(float(leaf_node.data.at) - 60.0, run.def.lane_offset(3.0)).origin + Vector3.UP * 30.0)
	player.gravity_scale = 0.0
	player.kill_height = -1000.0
	await _until(rise0 - (0.35 if run_up else 0.2))
	_on_leaf(r)
	if run_up:
		lab.hold("move_forward")
	var out := {"thrown": false, "died": false, "apex": -INF}
	var pressed := false
	var off := -1.0
	var n := 0
	var prev_h := _height()
	while n < 600:
		await physics_frame
		run.tick(player, TICK)
		n += 1
		if _died:
			out.died = true
			out.where = "s%+.1f h%.1f t%.2f p%s" % [_road_s() - float(leaf_node.data.at), _height(), run.hazard_clock - rise0, pressed]
			break
		if not pressed and k >= 0 and run.hazard_clock >= rise0 + float(k) * TICK - 0.0001:
			player.press_jump()
			pressed = true
		if off < 0.0 and run.hazard_clock > rise0 and not player.on_ground:
			off = run.hazard_clock
			out.thrown = true
			out.vy = player.linear_velocity.y
			out.along = player.linear_velocity.dot(-run.road.frame(float(leaf_node.data.at)).basis.z)
			out.t_off = off - rise0
		if off >= 0.0:
			var hgt := _height()
			out.apex = maxf(float(out.apex), hgt)
			if player.linear_velocity.y < 0.0 and hgt <= DECK and prev_h > DECK:
				out.down_at = _road_s()
				out.on = "air"
				break
			if player.on_ground and run.hazard_clock - off > 0.1:
				out.down_at = _road_s()
				out.on = String(player.ground.name) if player.ground != null else "?"
				break
			prev_h = hgt
	lab.release_all()
	if off >= 0.0 and not out.has("down_at"):
		out.down_at = _road_s()
		out.on = "timeout"
	return out

## A steam jet's burst throws a runner on a roof straight up and never kills.
func _jet(preset: String) -> void:
	_restart()
	var j: Node3D = run.hazards.call("hazard", "j1")
	var jd: Dictionary = j.data
	var base := run.road.frame(float(jd.at), run.def.lane_offset(3.0))
	var deck := lab.floor_box(base.origin + Vector3.UP * 4.0, Vector3(2.4, 0.4, 6.0))
	player = lab.spawn_player(base.origin + Vector3.UP * 4.05)
	player.kill_height = -1000.0
	_died = false
	player.died.connect(func(_r: String) -> void: _died = true)
	run.player_s = float(jd.at)
	var best := 0.0
	var n := 0
	while n < 600:
		await physics_frame
		run.tick(player, TICK)
		n += 1
		best = maxf(best, player.linear_velocity.y)
	deck.queue_free()
	ok(not _died, "game (%s): a steam jet never kills" % preset)
	near(best, 14.0, 0.8, "game (%s): a burst throws a runner standing on a roof straight up at 14 m/s (%.2f)" % [preset, best])
