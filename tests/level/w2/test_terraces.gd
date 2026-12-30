## Terraces (level 2-7, LevelTerraces and LevelClimb), on lab levels: roads
## stacked down a rock wall on one ruler, 7.0 m apart and 8 m a step; a road
## that breaks off (its convoy wrecks on the shelf below and never reaches the
## next road's lanes); a road whose deck ends over an apron (its vans fall
## level and drive on); a lane into a tunnel ("wrong turn"); and the Climb
## Kick MEASURED in the running game: a dump below the terrace, 45 degrees in
## 0.3 s, a jump pressed anywhere in the raise clears a van roof 8 m up by a
## metre at 7 m across, and an idle rider comes down on the dumps.
extends "res://tests/level/check.gd"

const TICK := 1.0 / 120.0
const ROOF := 8.0 + 3.2         # a van's roof on the middle terrace, above the low road
## The climbing dumps' kick, as 2-7 builds it (env CLIMB_ANGLE / CLIMB_RAISE try others).
static var ANGLE := float(OS.get_environment("CLIMB_ANGLE")) if OS.get_environment("CLIMB_ANGLE") != "" else 45.0
static var RAISE := float(OS.get_environment("CLIMB_RAISE")) if OS.get_environment("CLIMB_RAISE") != "" else 0.25

var lab: Lab
var run: LevelRun
var player: Player
var _died := false
var _why := ""

func _initialize() -> void:
	await process_frame
	_data()
	_plan()
	_throw_numbers()
	lab = Lab.make(self)
	await _ends_in_game()
	await _climb_in_game()
	done()

## A terrace lab: the start `at` (on a van in L3), the climbing dumps and T2's
## vans near 40 m, and near the ends a pair of riders on T2, a pair of trucks
## on T1 and a van in the bore lane.
static func _lab(at := 40.0) -> LevelDef:
	var b := LevelBuilder.new()
	b.level("terrace-lab", "Terrace lab").world(2, 7).idea("terraces")
	b.look("dry_run").music("w2").random_seed(7)
	b.road().lanes(3).straight(1700) \
		.terrace("mid", "left", 2, 8.0, 0, 1500).terrace_end("mid", 1280, 0.0) \
		.terrace("top", "left", 2, 16.0, 0, 1300).terrace_end("top", 1200) \
		.terrace_exit("bore", -1, 1120, "wrong turn", 30) \
		.tunnel("bore_roof", [-1], 1120, 1178, 5.5)
	b.stars(40.0, 50.0, 70.0)
	b.finish(1600).kill_depth(4.0)
	b.section("start").at(at)
	b.start_vehicle("van", 3, 21.0)
	b.flow("climb").lane(1).kinds(["dump_truck"]).speed(21.0).gap(3.0).front(80.0).count(3).kick([150.0], {"angle": ANGLE, "raise": RAISE})
	b.flow("vans").lane(0).kinds(["van"]).speed(22.0).gap(2.0).fill(-100, 600)
	b.flow("rider").lane(0).kinds(["van"]).speed(22.0).front(1150.0).count(2).gap(4.0)
	b.flow("pour").lane(-2).kinds(["dump_truck"]).speed(18.0).front(1150.0).count(2).gap(6.0)
	b.flow("bore").lane(-1).kinds(["van"]).speed(22.0).front(1060.0).count(1)
	return b.build()

func _data() -> void:
	var def := _lab()
	ok(LevelBuilder.problems(def).is_empty(), "the lab is sound: %s" % [LevelBuilder.problems(def)])
	near(def.lane_offset(1.0), -3.6, 0.001, "L1 is where it always is")
	near(def.lane_offset(0.0), -10.6, 0.001, "the middle terrace's near lane is 7.0 m left of L1")
	near(def.lane_offset(-2.0), -21.2, 0.001, "the top terrace's near lane is 7.0 m left of the middle terrace's far lane")
	ok(def.lane_name(0) == "M2" and def.lane_name(-1) == "M1" and def.lane_name(-2) == "T2" and def.lane_name(-3) == "T1",
		"lanes are called M1, M2 (middle) and T1, T2 (top): %s %s %s %s" % [def.lane_name(-1), def.lane_name(0), def.lane_name(-3), def.lane_name(-2)])
	near(def.lane_height(0, 600.0), 8.0, 0.01, "the middle terrace is 8 m up")
	near(def.lane_height(-2, 600.0), 16.0, 0.01, "the top terrace is 16 m up")
	ok(def.lane_at(-10.0) == 0 and def.lane_at(-22.0) == -2 and def.lane_at(-4.0) == 1, "a place is in the lane of the road it is over")
	ok(LevelClimb.below_terrace(def, 1) and not LevelClimb.below_terrace(def, 2) and not LevelClimb.below_terrace(def, 0),
		"L1 is the lane below the terrace, the only one that climbs")
	var bad := LevelBuilder.new()
	bad.level("bad", "Bad").stars(30.0, 60.0, 90.0)
	bad.road().lanes(2).straight(900).upper("a", "left", 2, 100, 800, [[100, 6.0], [800, 6.0]]).upper("b", "left", 2, 100, 800, [[100, 12.0], [800, 12.0]])
	bad.finish(800)
	bad.section("s1").at(40)
	bad.start_vehicle("van", 1, 20)
	var told := false
	for p: String in LevelBuilder.problems(bad.build()):
		told = told or p.contains("only terraces stack")
	ok(told, "two ordinary upper roads on one side are refused: only terraces stack")

func _plan() -> void:
	var def := _lab()
	var plan := LevelPlan.make(def, "standard")
	var sim := LevelSim.new(plan)
	sim.formation(0)
	var seen := {"pour_wreck": 0, "pour_reason": "", "pour_inner": INF, "ride_low": 0, "ride_wreck": 0, "bore_leaving": false, "bore_gone": false}
	while sim.time < 12.0:
		sim.step(0.1)
		for v: Dictionary in sim.vehicles:
			var f := String(v.flow)
			if f == "pour" and float(v.s) > 1200.0:
				if bool(v.wreck):
					seen.pour_wreck = int(seen.pour_wreck) + 1
					seen.pour_reason = String(v.get("why", ""))
				seen.pour_inner = minf(float(seen.pour_inner), absf(float(v.side)))
			if f == "rider" and float(v.s) > 1290.0:
				if absf(float(v.get("y", 0.0))) < 0.05:
					seen.ride_low = int(seen.ride_low) + 1
				if bool(v.wreck):
					seen.ride_wreck = int(seen.ride_wreck) + 1
			if f == "bore" and float(v.s) > 1120.0:
				seen.bore_leaving = bool(seen.bore_leaving) or v.has("leaving")
	ok(int(seen.pour_wreck) > 0, "the top terrace's trucks wreck off its broken end in the plan (%s)" % seen.pour_reason)
	ok(float(seen.pour_inner) > absf(def.lane_offset(-1.0)) + 1.8, "and stay out of the middle terrace's lanes (nearest %.1f m out)" % float(seen.pour_inner))
	ok(int(seen.ride_low) > 0 and int(seen.ride_wreck) == 0, "the middle terrace's vans drive off its end and on at the low road's level, unwrecked")
	for e: Dictionary in sim.log:
		seen.bore_gone = bool(seen.bore_gone) or (String(e.id) == "bore#0" and String(e.what) == "gone" and String(e.why).contains("tunnel"))
	ok(bool(seen.bore_leaving) and bool(seen.bore_gone), "a van in the tunnel lane leaves the level into the bore")
	ok(LevelTerraces.exit_cause(def, "bore") == "wrong turn", "a rider carried into the bore is told: wrong turn")

func _throw_numbers() -> void:
	# The plan's numbers for the throw (LevelClimb), against the game's below.
	var best := -INF
	var worst := INF
	var n := roundi(RAISE * 120.0)
	for k in range(1, n):
		var deg := ANGLE * float(k) / float(n)        # a kick raises at an even rate
		var th := LevelClimb.throw(deg, ANGLE, RAISE)
		var apex := float(th.y) + float(th.up) * float(th.up) / (2.0 * LevelTuning.value("g_up"))
		best = maxf(best, apex)
		worst = minf(worst, apex)
	ok(worst >= ROOF + LevelClimb.CLEAR, "on the %s preset the plan's %.0f degree kick in %.2f s tops out %.1f to %.1f m, at least a metre over a van roof 8 m up (%.1f)" % [Tuning.active().preset, ANGLE, RAISE, worst, best, ROOF])
	var weak := LevelClimb.throw(17.5, 35.0, 0.3)
	ok(float(weak.y) + float(weak.up) * float(weak.up) / (2.0 * LevelTuning.value("g_up")) < ROOF + LevelClimb.CLEAR, "a 35 degree kick (2-2's) does not")

# ---- the running game ---------------------------------------------------------------------

func _ticks(c: int) -> void:
	for i in c:
		await physics_frame
		if player != null and is_instance_valid(player):
			run.tick(player, TICK)

func _height() -> float:
	var s := run.road.track_s(player.global_position, run.player_s)
	return player.global_position.y - run.road.frame(s, 0.0).origin.y

func _ends_in_game() -> void:
	run = LevelRun.create(_lab(1150.0))
	ok(run.problems.is_empty(), "the lab loads in the game: %s" % [run.problems])
	root.add_child(run)
	run.build()
	ok(run.find_child("Terraces", true, false) != null, "the rock steps, shelf and tunnel are built")
	var start := run.place(0)
	player = lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var poured := {}
	var inner := INF
	var rode := {}
	var ride_wreck := ""
	var guard := 0
	while guard < 120 * 9:
		await _ticks(1)
		guard += 1
		if guard % 6 != 0:
			continue
		for id: String in run.bodies:
			var body := run.body_of(id)
			if body == null:
				continue
			var at := run.place_of(body)
			if id.begins_with("pour#") and at.x > 1205.0:
				if body.is_wreck:
					poured[id] = true
				inner = minf(inner, absf(at.y))
			if id.begins_with("rider#") and at.x > 1300.0:
				var up := body.global_position.y - run.road.path.point(at.x).y
				if absf(up) < 0.6:
					rode[id] = true
				if body.is_wreck:
					ride_wreck = "%s: %s" % [id, body.wreck_reason]
	ok(not poured.is_empty(), "in the game the top terrace's trucks drive off its end and wreck (%d)" % poured.size())
	ok(inner > absf(run.def.lane_offset(-1.0)) + 1.0, "their wrecks stay behind the barrier, out of the middle terrace's lanes (nearest %.1f m out)" % inner)
	ok(not rode.is_empty() and ride_wreck == "", "the middle terrace's vans drop onto the apron and drive on unwrecked (%d; %s)" % [rode.size(), ride_wreck])
	lab.release_all()
	run.queue_free()
	await lab.ticks(2)

## The Climb Kick: the runner on the pad of a dump in L1 below the middle
## terrace, a jump pressed `k` ticks into the raise (never: k < -100).
func _kick(k: int) -> Dictionary:
	lab.release_all()
	run.place(0)
	run.begin()
	await _ticks(2)
	var truck := run.body_of("climb#0")
	var bed := DumpBed.of(truck)
	var sp := LevelDump.spec()
	var at := bed.floor_point(float(sp.length) - float(sp.pad) * 0.5) + bed.global_transform.basis.y * 0.02
	var f := -truck.global_transform.basis.z
	player = lab.spawn_player(at, atan2(-f.x, -f.z), bed.velocity_at(at))
	player.kill_height = -1000.0
	_died = false
	player.died.connect(func(why: String) -> void:
		_died = true
		_why = why)
	run.player_s = run.place_of(truck).x
	var out := {"apex": -INF, "land": ""}
	var up := INF
	var pressed := false
	var released := -1.0
	var side0 := 0.0
	var c := 0
	while c < 700:
		await _ticks(1)
		c += 1
		if _died:
			out.land = "died " + _why
			break
		var segs: Array = bed._program().get("segs", [])
		if up == INF and not segs.is_empty():
			up = float(segs[0].up)
		if up < INF and not pressed and k > -100 and run.clock >= up + float(k) * TICK - 0.0001:
			player.press_jump()
			pressed = true
		var s := run.road.track_s(player.global_position, run.player_s)
		if released < 0.0 and up < INF and run.clock > up - 1.0 and not player.on_ground:
			released = run.clock
			side0 = run.road.side_at(player.global_position, s)
		if released >= 0.0:
			var h := _height()
			out.apex = maxf(float(out.apex), h)
			var side := run.road.side_at(player.global_position, s)
			if not out.has("h7") and side0 - side >= 7.0:
				out.h7 = h
			if k > -100:
				_steer(s, side, h, not out.has("h7"))
			if player.on_ground and run.clock - released > 0.1:
				var g := player.ground
				out.land = (("van " if (g as Vehicle).has_meta("upper") else "dump ") + String((g as Node).name)) if g is Vehicle else "road"
				break
	for a: String in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(a)
	lab.release_all()
	return out

## Steer as a player does: toward the middle terrace's near lane, and along to the van roof under the feet.
## Hard left until 7 m across (the measure), then onto the lane.
func _steer(s: float, side: float, h: float, hard: bool) -> void:
	var right := run.road.path.right(s)
	var fwd := run.road.path.forward(s)
	_key("move_right", "move_left", -10.0 if hard else clampf((run.def.lane_offset(0.0) - side) * 4.0, -10.0, 10.0) - player.linear_velocity.dot(right))
	var vy := player.linear_velocity.y
	var gu := LevelTuning.value("g_up")
	var gd := LevelTuning.value("g_down")
	var t := (vy / gu + sqrt(maxf(2.0 * (h - ROOF + vy * vy / (2.0 * gu)) / gd, 0.0))) if vy > 0.0 else (sqrt(maxf(vy * vy + 2.0 * gd * maxf(h - ROOF, 0.0), 0.0)) + vy) / gd
	var my := s + player.linear_velocity.dot(fwd) * t
	var best := INF
	for v: Dictionary in run.sim.vehicles:
		if String(v.flow) == "vans":
			var roof := float(v.s) + float(v.v) * t - 0.95
			if absf(roof - my) < absf(best):
				best = roof - my
	_key("move_forward", "move_back", clampf(best * 3.0, -10.0, 10.0) if absf(best) > 0.6 else 0.0)

func _key(plus: String, minus: String, need: float) -> void:
	Input.action_release(plus)
	Input.action_release(minus)
	if need > 0.8:
		Input.action_press(plus)
	elif need < -0.8:
		Input.action_press(minus)

## On the preset the game runs with (Tuning.DEFAULT): the numbers a player meets.
func _climb_in_game() -> void:
	Tuning.pin(Tuning.of(Tuning.DEFAULT))
	_throw_numbers()
	run = LevelRun.create(_lab())
	root.add_child(run)
	run.build()
	# Ticks of the raise: the first, the last and between. Every one must clear.
	var n := roundi(RAISE * 120.0)
	var clear := 0
	var landed := 0
	var rows: Array = []
	var presses := [1, n / 6, n / 3, n / 2, 2 * n / 3, 5 * n / 6, n - 1]
	for k: int in presses:
		var r := await _kick(k)
		if float(r.get("h7", -INF)) >= ROOF + LevelClimb.CLEAR:
			clear += 1
		if String(r.land).begins_with("van"):
			landed += 1
		rows.append("%d: apex %.1f, %.1f at 7 m, %s" % [k, float(r.apex), float(r.get("h7", -1.0)), r.land])
	print("   MEASURED climb kick on %s, %.0f degrees in %.2f s (press tick of %d: apex, feet at 7 m across, landing):\n      " % [Tuning.active().preset, ANGLE, RAISE, n] + "\n      ".join(rows))
	ok(clear == presses.size(), "a jump pressed anywhere from tick 1 to %d of the raise (%.2f s) puts the feet a metre over the van roofs 7 m across (%d of %d)" % [n - 1, float(n - 2) / 120.0, clear, presses.size()])
	ok(landed >= presses.size() - 1, "and steering lands on a van of the middle terrace (%d of %d)" % [landed, presses.size()])
	var idle := await _kick(-1000)
	ok(String(idle.land).begins_with("dump"), "a rider who does not jump comes down on the dumps (%s, apex %.1f m)" % [idle.land, float(idle.apex)])
	run.queue_free()
	await lab.ticks(2)
