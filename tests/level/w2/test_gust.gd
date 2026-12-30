## Gust bands (World 2, hazard wind_gust, LevelWind) on the fixture
## tests/level/fixtures/w2_wind.gd: the plan's numbers and the running game's.
##  - the plan: a standing jump in a band drifts 0.5 x push x air² (about
##    4.7 m at the base preset); a cycling band blows `active` of each period
##    and shows its curtain `warn` before; the reach rules know the drift: a
##    two-lane hop works in a blowing band and not without it, a hop against
##    the wind that works in calm air fails in it, and a tailwind lengthens a
##    jump along the road;
##  - the game, a runner on a platform in the band: a standing jump drifts as
##    the plan says (measured); holding against the wind cancels it; holding
##    right crosses two lanes (it does not without the wind); a running jump
##    in the tailwind goes further by the drift; a runner standing in the
##    band is not moved.
## Reads state and counts physics ticks only.
extends "res://tests/level/check.gd"

const FIXTURE := "res://tests/level/fixtures/w2_wind.gd"
## How far the game's drift may differ from the plan's (metres).
const AGREE := 0.35
const DT := 1.0 / 120.0
const PLATFORM := 3.0                 # platforms stand this high above the road

var lab: Lab
var run: LevelRun
var plan: LevelPlan

func _initialize() -> void:
	await process_frame
	# Measured on the "first" preset (check.gd); TA_MEASURE_PRESET=faster measures the game's default.
	if OS.get_environment("TA_MEASURE_PRESET") != "":
		pinned_preset = Tuning.pin(Tuning.of(OS.get_environment("TA_MEASURE_PRESET")))
	print("preset: %s" % LevelTuning.describe())
	lab = Lab.make(self)
	run = LevelRun.create(FIXTURE)
	ok(run.problems.is_empty(), "the wind fixture loads: %s" % [run.problems])
	if not run.problems.is_empty():
		done()
		return
	plan = run.plan
	_plan_numbers()
	_reach()
	root.add_child(run)
	run.build()
	run.place(0)
	var hz := run.hazards as LevelHazards
	ok(hz != null and hz.problems.is_empty() and hz.hazard("w_side") != null, "the game builds every band (no placeholder): %s" % [hz.problems if hz != null else "no hazards"])
	await _standing()
	await _cancel()
	await _two_lanes()
	await _tailwind()
	await _still()
	lab.release_all()
	done()

# ---- the plan --------------------------------------------------------------------------------

func _plan_numbers() -> void:
	var bands := LevelWind.bands(plan)
	ok(bands.size() == 3, "the plan has the fixture's three bands: %d" % bands.size())
	var air := LevelReach.air_time(0.0)
	var d := LevelWind.standing_drift(plan, Vector2(LevelTuning.along(150.0), 0.0), 0.0)
	near(d.y, 0.5 * LevelWind.PUSH * air * air, 0.05, "plan: a standing jump in w_side drifts 0.5 x 15.5 x %.3f s² sideways" % air)
	if LevelTuning.is_base():
		near(d.y, 4.7, 0.1, "plan: about 4.7 m over a base jump")
	near(d.x, 0.0, 0.001, "plan: and nothing along the road")
	var out := LevelWind.standing_drift(plan, Vector2(LevelTuning.along(250.0), 0.0), 0.0)
	ok(out.length() < 0.001, "plan: outside every band nothing drifts")
	var cyc: Dictionary = plan.hazards.filter(func(h: Dictionary) -> bool: return h.id == "w_cyc")[0]
	var states := []
	for t: float in [0.5, 1.9, 2.5, 3.2, 4.5]:
		states.append(LevelWind.state(cyc, t))
	ok(states == ["active", "active", "off", "warn", "active"], "plan: w_cyc blows 2 s, calm 2 s, curtain 1 s before each blow: %s" % [states])
	var mid := Vector2(LevelTuning.along(315.0), 0.0)
	ok(LevelWind.standing_drift(plan, mid, 0.2).y > 3.0 and LevelWind.standing_drift(plan, mid, 2.1).length() < 0.001,
		"plan: a jump in w_cyc drifts while it blows and not in the calm")
	var tail := LevelWind.standing_drift(plan, Vector2(LevelTuning.along(470.0), 0.0), 0.0)
	near(tail.x, d.y, 0.05, "plan: the tailwind carries a jump as far along the road (%.2f m)" % tail.x)

## Two trace-like vehicle entries, the first marked with the wind at plan time 0.
func _van(id: String, s: float, lane: int, v: float, windy: bool) -> Dictionary:
	var e := {"id": id, "kind": "van", "s": s, "side": plan.lane_offset(float(lane)), "v": v, "wreck": false, "off": false}
	if windy:
		e.wind = {"t": 0.0, "bands": LevelWind.bands(plan)}
	return e

func _reach() -> void:
	var speed := LevelReach.run_speed(0)
	var at := LevelTuning.along(150.0)
	var v := LevelTuning.along(20.0)
	# A Gust Hop: two lanes right, a little ahead.
	var ahead := LevelTuning.gap(10.0)
	var hop := LevelReach.transfer(_van("a", at, 1, v, true), _van("b", at + ahead, 3, v, false), speed, false, 0.9, 0.3, 0)
	var calm := LevelReach.transfer(_van("a", at, 1, v, false), _van("b", at + ahead, 3, v, false), speed, false, 0.9, 0.3, 0)
	ok(bool(hop.ok) and not bool(calm.ok), "reach: a hop two lanes right (L1 to L3, roof %.1f m ahead) works in the blowing band (%.2f m to spare) and not in calm air (%.2f m short)" % [
		ahead, float(hop.slack), -float(calm.slack)])
	# Against the wind: one lane left, the same distance ahead.
	var into := LevelReach.transfer(_van("a", at, 3, v, true), _van("b", at + ahead, 2, v, false), speed, false, 0.9, 0.3, 0)
	var into_calm := LevelReach.transfer(_van("a", at, 3, v, false), _van("b", at + ahead, 2, v, false), speed, false, 0.9, 0.3, 0)
	ok(bool(into_calm.ok) and not bool(into.ok), "reach: one lane left against the wind works in calm air (%.2f m to spare) and not in the band (%.2f m short)" % [
		float(into_calm.slack), -float(into.slack)])
	# The tailwind: a longer jump along one lane.
	var t_at := LevelTuning.along(460.0)
	var far := LevelTuning.gap(13.0)
	var tw := LevelReach.transfer(_van("a", t_at, 2, v, true), _van("b", t_at + far, 2, v, false), speed, false, 0.9, 0.3, 0)
	var tw_calm := LevelReach.transfer(_van("a", t_at, 2, v, false), _van("b", t_at + far, 2, v, false), speed, false, 0.9, 0.3, 0)
	ok(bool(tw.ok) and not bool(tw_calm.ok), "reach: in the tailwind a roof %.1f m ahead in the lane is reached (%.2f m to spare), in calm air not (%.2f m short)" % [
		far, float(tw.slack), -float(tw_calm.slack)])

# ---- the game --------------------------------------------------------------------------------

## A runner standing on a wide platform at road distance s (doc units), side `side`.
func _stand(s: float, side: float, size := Vector3(18.0, 1.0, 40.0)) -> Player:
	var f := run.road.frame(LevelTuning.along(s), side)
	var top := f.origin + Vector3.UP * PLATFORM
	lab.floor_box(top, size)
	var p := lab.spawn_player(top + Vector3.UP * 0.02, 0.0)
	p.kill_height = -1000.0
	await lab.ticks(30)
	return p

## Step the game: the physics tick, then the hazards (as the running game does).
func _tick() -> void:
	await physics_frame
	run.sim.time += DT
	run.hazards.advance(lab.player, DT)

## Jump, call `steer` every tick in the air, and return the feet's move
## (along the road, to the right) from take-off to touchdown.
func _jump(steer: Callable) -> Vector2:
	var p := lab.player
	var start := run.hazards.call("hazard", "w_side").road_point(p.global_position) as Vector3
	lab.player.press_jump()
	var left := false
	var ticks := 0
	while ticks < 240:
		await _tick()
		ticks += 1
		if not p.on_ground:
			left = true
			steer.call(p)
		elif left:
			break
	lab.release_all()
	var end := run.hazards.call("hazard", "w_side").road_point(p.global_position) as Vector3
	return Vector2(end.z - start.z, end.x - start.x)

func _standing() -> void:
	await lab.clear()
	await _stand(150.0, 0.0)
	var start := run.road.track_s(lab.player.global_position, LevelTuning.along(150.0))
	var d := await _jump(func(_p: Player) -> void: pass)
	var plan_d := LevelWind.standing_drift(plan, Vector2(start, 0.0), 0.0)
	ok(absf(d.y - plan_d.y) <= AGREE, "game: a standing jump in the band drifts %.2f m right (measured; the plan says %.2f m)" % [d.y, plan_d.y])
	ok(absf(d.x) < 0.3, "game: and does not move along the road (%.2f m)" % d.x)
	await _stand(650.0, 0.0)
	var calm := await _jump(func(_p: Player) -> void: pass)
	ok(Vector2(calm).length() < 0.2, "game: the same jump outside the band comes straight down (%.2f m)" % calm.length())

func _cancel() -> void:
	await lab.clear()
	await _stand(150.0, 0.0)
	# Lean into it: hold left while the body moves right.
	var d := await _jump(func(p: Player) -> void:
		var r := run.road.path.right(run.road.track_s(p.global_position, LevelTuning.along(150.0)))
		if p.linear_velocity.dot(r) > 0.0:
			lab.hold("move_left")
		else:
			lab.release("move_left"))
	ok(absf(d.y) < 0.8, "game: holding left against the wind cancels the drift (lands %.2f m off the take-off line)" % d.y)

func _two_lanes() -> void:
	await lab.clear()
	var lane1 := plan.lane_offset(1.0)
	await _stand(150.0, lane1 + 5.0)
	lab.player.global_position.x -= 5.0
	await lab.ticks(10)
	var hop := await _jump(func(_p: Player) -> void: lab.hold("move_right"))
	ok(hop.y >= 2.0 * LevelCatalog.LANE_WIDTH, "game: a Gust Hop: holding right in the band crosses two lanes (%.2f m right; two lanes are %.1f m)" % [hop.y, 2.0 * LevelCatalog.LANE_WIDTH])
	await lab.clear()
	await _stand(650.0, lane1 + 5.0)
	lab.player.global_position.x -= 5.0
	await lab.ticks(10)
	var plain := await _jump(func(_p: Player) -> void: lab.hold("move_right"))
	ok(plain.y < 2.0 * LevelCatalog.LANE_WIDTH and hop.y - plain.y > 2.0, "game: the same hop in calm air does not (%.2f m): the wind added %.2f m (less than a standing drift: air steering stops at the top speed the wind already gives)" % [plain.y, hop.y - plain.y])

func _tailwind() -> void:
	var lengths := []
	for s: float in [455.0, 655.0]:
		await lab.clear()
		var f := run.road.frame(LevelTuning.along(s), 0.0)
		var top := f.origin + Vector3.UP * PLATFORM
		lab.floor_box(top + run.road.path.forward(LevelTuning.along(s)) * 20.0, Vector3(6.0, 1.0, 60.0))
		var p := lab.spawn_player(top + Vector3.UP * 0.02, 0.0)
		p.kill_height = -1000.0
		await lab.ticks(20)
		lab.hold("move_forward")
		var n := 0
		while n < 120 and lab.hspeed() < Player.RUN_SPEED - 0.05:
			await _tick()
			n += 1
		var d := await _jump(func(_p: Player) -> void: lab.hold("move_forward"))
		lengths.append(d.x)
	var air := LevelReach.air_time(0.0)
	near(float(lengths[1]), Player.RUN_SPEED * air, 0.4, "game: a running jump in calm air goes %.2f m (run speed x air time)" % float(lengths[1]))
	var plan_d := LevelWind.standing_drift(plan, Vector2(LevelTuning.along(470.0), 0.0), 0.0).x
	ok(absf(float(lengths[0]) - float(lengths[1]) - plan_d) <= AGREE + 0.3,
		"game: the same jump in the tailwind goes %.2f m, %.2f m further (the plan's drift %.2f m)" % [float(lengths[0]), float(lengths[0]) - float(lengths[1]), plan_d])

func _still() -> void:
	await lab.clear()
	var p := await _stand(150.0, 0.0)
	var before := p.global_position
	for i in 120:
		await _tick()
	ok(p.on_ground and (p.global_position - before).length() < 0.05, "game: a runner standing in the band is not moved (%.3f m in 1 s)" % (p.global_position - before).length())
