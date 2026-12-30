## The geometry of 2-6 Devil's Draft (tests/level/fixtures/w2_gorge.gd), in the
## plan and in the running game:
##  - G1: the L1 vans (26 m/s) and the L2 trucks (22 m/s) clear the gap off the
##    kicker by 2.5 m or more; L3 has no kicker and its trucks go into the gap;
##    L3 has trucks of its own beyond G1;
##  - the gorge: the L1 trucks fly off their kicker and fall short (gone); the
##    L2 and L3 trucks drive on over the causeway; the ledge lies 8 m down,
##    5 m nearer on Easy and 5 m further on Brutal;
##  - the game: the causeway is solid under L2-L3 at road height, L1 is open
##    down to the gorge floor, the ledge's top is 8 m down;
##  - the Leap, measured in the game: a runner leaving an L1 van on the gorge
##    kicker, running forward, jumping k ticks from the lip: with the tailwind
##    the jumps that land on the ledge (the window, in ticks), without it none;
##    with the double jump at the top and no wind, the ones that land.
## Reads state and counts physics ticks only.
extends "res://tests/level/check.gd"

const LEVEL := "res://tests/level/fixtures/w2_gorge.gd"
const Level := preload(LEVEL)
const DT := 1.0 / 120.0
const MAKE := 2.5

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
	_variants()
	run = LevelRun.create(LEVEL)
	ok(run.problems.is_empty(), "2-6 loads: %s" % [run.problems])
	if not run.problems.is_empty():
		done()
		return
	plan = run.plan
	_plan()
	root.add_child(run)
	run.build()
	run.place(0)
	await physics_frame
	_game_geometry()
	await _leap()
	lab.release_all()
	done()

# ---- the plan --------------------------------------------------------------------------------

func _launches(kicker: String) -> Array:
	var out: Array = []
	for e: Dictionary in plan.restart_trace(0).log:
		if String(e.what) == "launch" and String(e.why).contains("kicker %s " % kicker):
			out.append(e)
	return out

## The flow of a vehicle id ("l1#12" -> "l1").
static func _flow(id: String) -> String:
	return id.get_slice("#", 0)

func _plan() -> void:
	var tr := plan.restart_trace(0)
	var g1 := _launches("k_g1")
	var worst := {"l1": INF, "l2": INF}
	var bad := []
	for e: Dictionary in g1:
		var why := String(e.why)
		var f := _flow(String(e.id))
		var by := float(why.get_slice(" by ", 1).get_slice(" m", 0))
		if not why.contains("lands"):
			bad.append(e.id)
			by = -by
		if worst.has(f):
			worst[f] = minf(float(worst[f]), by)
	ok(g1.size() >= 10 and bad.is_empty(), "plan: every truck off the G1 kicker lands (%d launches; short: %s)" % [g1.size(), bad])
	ok(float(worst.l1) >= MAKE and float(worst.l2) >= MAKE, "plan: G1: L1 makes it by %.1f m or more, L2 by %.1f m (need %.1f)" % [float(worst.l1), float(worst.l2), MAKE])
	var fell := {}
	var gone := {}
	for e: Dictionary in tr.log:
		if String(e.what) != "gone":
			continue
		var why := String(e.why)
		var f := _flow(String(e.id))
		if why.contains("gap g1"):
			fell[f] = int(fell.get(f, 0)) + 1
		elif why.contains("gorge"):
			gone[f] = int(gone.get(f, 0)) + 1
	ok(int(fell.get("l3", 0)) >= 3 and fell.keys().all(func(f: String) -> bool: return f == "l3" or f == "s1"),
		"plan: only L3's trucks go into G1 (%s)" % [fell])
	ok(int(gone.get("l1", 0)) >= 5 and gone.keys().all(func(f: String) -> bool: return f == "l1"),
		"plan: L1's trucks fall into the gorge, no other lane's (%s)" % [gone])
	var gorge := _launches("k_gorge")
	var shortest := INF
	var lands := []
	for e: Dictionary in gorge:
		if not String(e.why).contains("falls short"):
			lands.append(e.id)
		shortest = minf(shortest, float(String(e.why).get_slice(" by ", 1).get_slice(" m", 0)))
	ok(not gorge.is_empty() and lands.is_empty(), "plan: L1's trucks launch off the gorge kicker (%d), every one short by %.0f m or more (landing: %s)" % [gorge.size(), shortest, lands])
	# L2 and L3 over the causeway: vehicles of theirs beyond the gorge's end.
	var across := {}
	for fr: Dictionary in tr.frames:
		for v: Dictionary in fr.vehicles:
			if float(v.s) > LevelTuning.along(1300.0) and float(v.s) < LevelTuning.along(1330.0) and not bool(v.wreck) and float(v.get("y", 0.0)) > -2.0:
				(across.get_or_add(int(v.lane), {}) as Dictionary)[v.id] = true
	var counts := {}
	for l: int in across:
		counts[l] = (across[l] as Dictionary).size()
	ok(int(counts.get(2, 0)) > 0 and int(counts.get(3, 0)) > 0 and not counts.has(1),
		"plan: trucks of L2 and L3 drive over the causeway to the gorge's far end, none of L1: %s" % [counts])
	# L3 beyond G1: trucks of its own.
	var beyond := 0
	for v: Dictionary in tr.frames[0].vehicles:
		if String(v.id).begins_with("l3r") and int(v.lane) == 3 and float(v.s) > LevelTuning.along(430.0):
			beyond += 1
	ok(beyond >= 20, "plan: L3 has trucks of its own beyond G1 (%d)" % beyond)
	var ledge := _ledge(plan)
	var lip := LevelTuning.along(1180.0)
	near(float(ledge.s) - 35.0 - lip, Level.ledge_after(), 0.01, "plan: the ledge starts %.1f m past the gorge's lip (70 m on \"first\")" % (float(ledge.s) - 35.0 - lip))

func _ledge(p: LevelPlan) -> Dictionary:
	for v: Dictionary in p.restart_trace(0).frames[0].vehicles:
		if String(v.kind) == "ledge":
			return v
	return {}

func _variants() -> void:
	for d: Array in [["easy", -5.0], ["brutal", 5.0]]:
		var r := LevelRun.create(LEVEL, String(d[0]))
		var l := _ledge(r.plan)
		near(float(l.get("s", 0.0)) - 35.0 - LevelTuning.along(1180.0), Level.ledge_after(float(d[1])), 0.01, "plan: on %s the ledge starts %.1f m past the lip" % [d[0], Level.ledge_after(float(d[1]))])
		r.free()

# ---- the game --------------------------------------------------------------------------------

## The first body a ray straight down at (s, side) hits from 5 m up: [height above the road, body name].
func _down(s: float, side: float) -> Array:
	var top := run.road.frame(s, side).origin
	var q := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 5.0, top + Vector3.DOWN * 60.0, Layers.DEADLY | Layers.STATIC_SAFE)
	var hit := run.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return [-INF, ""]
	return [(hit.position as Vector3).y - top.y, String((hit.collider as Node).name)]

func _game_geometry() -> void:
	var s := LevelTuning.along(1220.0)
	var l2 := _down(s, plan.lane_offset(2.0))
	var l3 := _down(s, plan.lane_offset(3.0))
	var l1 := _down(s, plan.lane_offset(1.0))
	ok(absf(float(l2[0])) < 0.05 and absf(float(l3[0])) < 0.05 and String(l2[1]) == "Causeway",
		"game: at 1,220 m the causeway is under L2 and L3 at road height (%s, %s)" % [l2, l3])
	ok(float(l1[0]) < -30.0, "game: L1 is open down to the gorge floor (%s)" % [l1])
	var ledge := _down(LevelTuning.along(1180.0) + Level.ledge_after() + 35.0, plan.lane_offset(1.0))
	near(float(ledge[0]), -8.0, 0.1, "game: the ledge's top is 8 m down (%s)" % [ledge])

# ---- the Leap --------------------------------------------------------------------------------

## A van of L1 at the gorge kicker: its middle's height above the road and its
## climb rate at road distance s, and its speed along the road.
func _van_at(s: float) -> Vector3:
	var k := run.def.find_road("kickers", "k_gorge")
	var land := LevelKickers.landing(run.def, plan.path, k)
	var f := LevelKickers.flight(k, "van", LevelTuning.along(26.0), float(land.drop), float(land.at))
	var ax := LevelKickers.axles("van")
	if s - float(f.leave_s) < 0.0:
		var hr := LevelKickers.height(k, s - ax.y)
		var hf := LevelKickers.height(k, minf(s + ax.x, float(k.at)))
		var climb := float(f.speed) * (LevelKickers.slope(k, s - ax.y) + LevelKickers.slope(k, minf(s + ax.x, float(k.at)))) * 0.5
		return Vector3(hr + (hf - hr) * ax.y / (ax.x + ax.y), climb, float(f.speed))
	var t := (s - float(f.leave_s)) / float(f.speed)
	return Vector3(LevelKickers.flight_height(f, s - float(f.leave_s)), float(f.vy) - LevelSim.VEHICLE_GRAVITY * t, float(f.speed))

## A runner jumping off an L1 van's roof, running forward at run speed,
## `k` ticks after the van's front axle crosses the lip (negative: before);
## `double` uses the double jump at the top. Returns where the feet came to
## rest: {s, y (above the road), ledge (on it)}.
func _jump_off(k: int, wind: bool, double: bool) -> Dictionary:
	await lab.clear()
	var kk := run.def.find_road("kickers", "k_gorge")
	var lip := float(kk.at) - LevelKickers.axles("van").x
	var van := _van_at(lip)
	var s := lip + float(van.z) * DT * float(k)
	van = _van_at(s)
	var roof := float(LevelCatalog.VEHICLES.van.top)
	var f := run.road.frame(s, plan.lane_offset(1.0))
	var p := lab.spawn_player(f.origin + Vector3.UP * (van.x + roof + 0.05), 0.0)
	p.kill_height = run.road.path.point(s).y - 12.0
	p.on_ground = false
	var fwd := run.road.path.forward(s)
	p.linear_velocity = fwd * (van.z + Player.RUN_SPEED) + Vector3.UP * (van.y + Player.JUMP_SPEED)
	lab.hold("move_forward")
	var tail := run.hazards.call("hazard", "tail") as Node3D
	tail.set_process(false)
	var used := false
	var peak := -INF
	var ticks := 0
	while ticks < 600 and p.alive:
		await physics_frame
		ticks += 1
		run.sim.time += DT
		if wind:
			tail.call("advance", p, DT)
		if double and not used and p.linear_velocity.y <= 0.0:
			p.press_jump()
			used = true
		if p.on_ground and ticks > 3:
			break
		if p.global_position.y < p.kill_height:
			break
	lab.release_all()
	var at := run.road.track_s(p.global_position, s)
	return {"s": at, "y": p.global_position.y - run.road.path.point(at).y,
		"ledge": p.on_ground and p.ground is LevelFixture}

func _leap() -> void:
	var window: Array[int] = []
	var calm: Array[int] = []
	var doubles: Array[int] = []
	var notes := []
	for k in range(-30, 31, 3):
		var w: Dictionary = await _jump_off(k, true, false)
		var c: Dictionary = await _jump_off(k, false, false)
		var d2: Dictionary = await _jump_off(k, false, true)
		if bool(w.ledge):
			window.append(k)
		if bool(c.ledge):
			calm.append(k)
		if bool(d2.ledge):
			doubles.append(k)
		notes.append("%d: wind %.0f%s calm %.0f%s double %.0f%s" % [k, float(w.s), "L" if bool(w.ledge) else "", float(c.s), "L" if bool(c.ledge) else "",
			float(d2.s), "L" if bool(d2.ledge) else ""])
	print("LEAP ", "; ".join(notes))
	ok(window.size() >= 3, "game: the Leap with the tailwind lands on the ledge when jumping %s ticks from the lip (every 3rd tick tried, -30..30)" % [window])
	ok(calm.is_empty(), "game: without the wind no jump reaches the ledge (%s)" % [calm])
	ok(not doubles.is_empty(), "game: without the wind the double jump at the top makes it (%s)" % [doubles])
