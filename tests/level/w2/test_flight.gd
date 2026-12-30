## Flying trucks (World 2): kickers across lanes, road gaps with a lower far
## side, and the plan's flight (LevelKickers) against physical flights in the
## running game with the real suspension (LevelFlight handles the take-off and
## the landing). On the fixture tests/level/fixtures/w2_flight.gd:
##  - the kicker is built as a road surface of its shape, with its lip trims;
##  - the plan's flights: on a small level gap every truck makes it by 2.5 m
##    or more; on a 50 m gap 4 m down a fast van makes it and slower vans,
##    flatbeds and carriers fall at least 2.5 m short; the plan simulation
##    flies them, lands the one that makes it and loses the others;
##  - each of those flights in the game: the same outcome, the middle on the
##    plan's arc within AGREE metres, and a truck that lands drives on
##    unwrecked on its four wheels;
##  - a rider standing on a truck that flies the gap is carried across on it;
##  - a jump from a truck at the lip takes the truck's climb with it.
## Reads state and counts physics ticks only.
extends "res://tests/level/check.gd"

const FIXTURE := "res://tests/level/fixtures/w2_flight.gd"
## How far the plan and the game may disagree on where a truck's middle is.
const AGREE := 1.0
## The design's margin: a flight makes a gap or misses it by at least this.
const MARGIN := 2.5
## [kicker, kind, speed, makes it]
const CASES := [
	["ka", "van", 22.0, true], ["ka", "flatbed", 17.0, true], ["ka", "carrier", 17.0, true],
	["kb", "van", 27.0, true], ["kb", "van", 20.0, false], ["kb", "flatbed", 17.0, false], ["kb", "carrier", 17.0, false],
]

var lab: Lab
var run: LevelRun

func _initialize() -> void:
	# The suite runs it on "first" (check.gd); TA_FLIGHT_PRESET=faster measures the
	# same flights on the preset the game plays (the w2/flight note's table).
	if OS.get_environment("TA_FLIGHT_PRESET") != "":
		OS.set_environment("TA_PRESET", OS.get_environment("TA_FLIGHT_PRESET"))
		pinned_preset = Tuning.pin(Tuning.of(OS.get_environment("TA_FLIGHT_PRESET")))
	await process_frame
	lab = Lab.make(self)
	run = LevelRun.create(FIXTURE)
	ok(run.problems.is_empty(), "the flight fixture loads: %s" % [run.problems])
	if not run.problems.is_empty():
		done()
		return
	root.add_child(run)
	run.build()
	run.place(0)
	run.traffic.rails_beyond = INF
	_shape()
	_marks()
	_plan()
	for c: Array in CASES:
		await _physical(String(c[0]), String(c[1]), LevelTuning.along(float(c[2])), bool(c[3]))
	await _rider()
	await _lip_jump()
	lab.release_all()
	done()

func _kicker(id: String) -> Dictionary:
	return run.def.find_road("kickers", id)

func _landing(k: Dictionary) -> Dictionary:
	return LevelKickers.landing(run.def, run.plan.path, k)

# ---- the kicker as built ---------------------------------------------------------------

func _shape() -> void:
	var kb := _kicker("kb")
	var lip := float(kb.at)
	var half := float(kb.length) * 0.5
	near(LevelKickers.height(kb, lip), 3.5, 0.001, "kicker B's lip stands 3.5 m above the road")
	near(LevelKickers.lip_slope(kb), 7.0 / float(kb.length), 0.001, "and leaves at the plain curve's slope, 2 lip / length (its length scales with the traffic, its lip does not)")
	near(LevelKickers.height(kb, lip - half), 0.875, 0.001, "half way up it is a quarter of the lip (a curve, not a wedge)")
	var body := run.get_node_or_null("Statics/Kicker_kb") as StaticBody3D
	ok(body != null and body.collision_layer == Layers.DEADLY, "it is built as road: a body on the layer wheels rest on")
	var hit := true
	for at: float in [lip - half * 1.3, lip - half * 0.5, lip - 0.5]:
		for lane: int in [1, 2, 3]:
			var p := run.road.frame(at, run.def.lane_offset(float(lane))).origin
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p + Vector3.DOWN, Layers.WHEEL_MASK)
			var r := run.get_world_3d().direct_space_state.intersect_ray(q)
			hit = hit and not r.is_empty() and absf(float((r.position as Vector3).y - p.y) - LevelKickers.height(kb, at)) < 0.06
	ok(hit, "a wheel ray meets its surface at the shape's height in every lane")
	var trims := 0
	for n in body.get_children() if body != null else []:
		trims += 1 if String(n.name).begins_with("Lip_L") else 0
	ok(trims == 3, "each lane's lip carries the w2_kicker_lip trim (or its grey stand-in): %d" % trims)
	near(float(_landing(kb).drop), 4.0, 0.01, "gap B's far side lies 4 m below the lip's road (a falling road piece under the gap)")

# ---- the plan ------------------------------------------------------------------------------

## How a gap reads from far off (LevelGapMarks): lit posts at the lip and the far
## rim at both road edges, standing over the trucks, lit chevrons before the foot,
## the lip trim's light edge lit, and lamps along the landing apron.
func _marks() -> void:
	for id: String in ["ka", "kb"]:
		var m := run.find_child("GapMarks_" + id, true, false) as Node3D
		ok(m != null, "kicker %s has its gap marks" % id)
		if m == null:
			continue
		var k := _kicker(id)
		var land := _landing(k)
		var lit := 0
		var tall_lip := 0
		var tall_far := 0
		var lip_y := run.road.path.point(float(k.at)).y
		for mi: Node in m.find_children("*", "MeshInstance3D", true, false):
			var g := mi as MeshInstance3D
			if g.material_override is ShaderMaterial:
				lit += 1
				var top := g.global_position.y - lip_y
				var s_at := run.road.path.nearest_s(g.global_position)
				if top > 8.0 and absf(s_at - float(k.at)) < 3.0:
					tall_lip += 1
				if top > 4.0 and absf(s_at - float(land.at)) < 3.0:
					tall_far += 1
		var edge := 0
		var kick := run.find_child("Kicker_" + id, true, false)
		for mi: Node in kick.find_children("light_*", "MeshInstance3D", true, false):
			edge += 1 if (mi as MeshInstance3D).material_override is ShaderMaterial else 0
		ok(tall_lip == 2 and tall_far == 2 and edge >= 1 and lit >= 20,
			"kicker %s reads from afar: a lit panel over each road edge at the lip (%d) and the far rim (%d), the lip trim lit (%d), %d lit parts in all" % [id, tall_lip, tall_far, edge, lit])

func _plan() -> void:
	for c: Array in CASES:
		var k := _kicker(String(c[0]))
		var land := _landing(k)
		var f := LevelKickers.flight(k, String(c[1]), LevelTuning.along(float(c[2])), float(land.drop), float(land.at))
		var good: bool = bool(f.clears) == bool(c[3]) and absf(float(f.margin)) >= MARGIN
		ok(good, "plan: a %s at %.0f m/s off kicker %s %s by %.1f m (%.2f s in the air)" % [c[1], float(c[2]), c[0],
			"makes it" if bool(f.clears) else "falls short", absf(float(f.margin)), float(f.air)])
	# The plan simulation flies the fixture's flows over gap B.
	var plan := LevelPlan.make(run.def, "standard")
	var sim := LevelSim.new(plan)
	sim.follow_reference = false
	sim.reset()
	sim.player_s = plan.finish_at - 5.0
	sim.advance_to(0.2)
	var top := -INF
	var flying := false
	while sim.time < 12.0:
		sim.step(LevelPlan.DT)
		var fast := sim.find("fast#0")
		if not fast.is_empty() and fast.has("fly"):
			flying = true
			top = maxf(top, float(fast.y))
	var what := {}
	for e: Dictionary in sim.log:
		if ["launch", "landed", "gone"].has(String(e.what)):
			what["%s %s" % [e.what, e.id]] = true
	ok(flying and top > 6.0, "the plan flies the fast van high over gap B (its middle %.1f m over the road)" % top)
	ok(what.has("landed fast#0") and not what.has("gone fast#0"), "the plan lands the fast van on the far side: %s" % [what.keys()])
	ok(what.has("gone slow#0") and what.has("gone long#0") and what.has("gone long#1"), "and loses the slower van, the flatbed and the carrier into the gap")

# ---- physical flights ----------------------------------------------------------------------

func _physical(kicker_id: String, kind: String, speed: float, makes: bool) -> void:
	var k := _kicker(kicker_id)
	var land := _landing(k)
	var f := LevelKickers.flight(k, kind, speed, float(land.drop), float(land.at))
	var lip_y := run.road.path.point(float(k.at)).y
	var land_y := run.road.path.point(float(land.at)).y
	var lane := 2 if kind == "van" else 3
	var v := run.traffic.spawn(kind, lane - 1, float(k.at) - 70.0, speed)
	v.cruise_speed = speed
	var probe_s := float(f.leave_s) + 10.0
	var probe_dy := NAN
	var cross_s := NAN
	var after := -1
	var ticks := 0
	var fell := false
	var landed_at := NAN
	var clouds_before := _clouds()
	var dust_y := NAN
	while ticks < 120 * 14 and is_instance_valid(v):
		await physics_frame
		ticks += 1
		var y := v.global_position.y
		if is_nan(probe_dy) and v.s >= probe_s:
			probe_dy = (y - lip_y) - LevelKickers.flight_height(f, v.s - float(f.leave_s))
		if is_nan(cross_s) and v.s > float(f.leave_s) and v.linear_velocity.y < 0.0 and y - land_y <= 1.2:
			cross_s = v.s
		if is_nan(landed_at) and v.s > float(land.at) and v.wheels_down > 0 and y - land_y < 0.5:
			landed_at = v.s
			after = ticks + 240
		if is_nan(dust_y) and _clouds().any(func(c: LevelDust) -> bool: return not clouds_before.has(c)):
			dust_y = y
		if y < land_y - 9.0:
			fell = true
			break
		if after > 0 and ticks >= after:
			break
	var plan_cross := _plan_cross(f, float(land.drop) - 1.2)
	var name := "%s at %.0f m/s off kicker %s" % [kind, speed, kicker_id]
	ok(absf(probe_dy) <= 0.3, "game: the %s's middle is on the plan's arc 10 m after take-off (%.2f m off)" % [name, probe_dy])
	if makes:
		var alive := is_instance_valid(v)
		ok(alive and not fell and not is_nan(landed_at), "game: the %s lands on the far side (wheels down at %.1f m; the gap ends at %.0f m)" % [name, landed_at, float(land.at)])
		ok(absf(cross_s - plan_cross) <= AGREE, "game: it comes down where the plan says (1.2 m over the landing at %.1f m; plan %.1f m)" % [cross_s, plan_cross])
		ok(alive and not v.is_wreck and v.wheels_down == 4 and v.speed > speed * 0.8,
			"game: two seconds later it drives on, unwrecked, on four wheels at %.1f m/s (%s)" % [v.speed if alive else 0.0, v.wreck_reason if alive and v.is_wreck else "not wrecked"])
		ok(_clouds().filter(func(c: LevelDust) -> bool: return not clouds_before.has(c)).is_empty(), "game: and throws up no dust")
	else:
		ok(fell, "game: the %s falls short into the gap (plan: %.1f m short)" % [name, -float(f.margin)])
		var new: Array = _clouds().filter(func(c: LevelDust) -> bool: return not clouds_before.has(c))
		ok(new.size() == 1 and (new[0] as LevelDust).global_position.distance_to(v.global_position if is_instance_valid(v) else (new[0] as LevelDust).global_position) < 20.0,
			"game: and one cloud of dust rises out of the gap where it came down, for a runner behind the lip to see (%d)" % new.size())
		var left := 0
		while left < 120 * 5 and is_instance_valid(v) and not v.is_queued_for_deletion():
			await physics_frame
			left += 1
		ok(not is_instance_valid(v) or v.is_queued_for_deletion(),
			"game: %.0f m under the far rim it is taken away (and gone from the plan, so nothing brings it back on the far road)" % LevelFlight.GONE_UNDER)
		ok(not is_nan(dust_y) and dust_y <= land_y - LevelFlight.DUST_UNDER + 0.01,
			"game: the dust shows only once the truck is %.0f m under the far rim, out of a roof's sight (at %.1f m under)" % [LevelFlight.DUST_UNDER, land_y - dust_y])
	if is_instance_valid(v):
		run.traffic.remove(v)
	for c in get_nodes_in_group("cargo"):
		c.queue_free()
	await physics_frame

## The dust clouds in the run now (LevelDust, thrown by trucks that fall short).
func _clouds() -> Array:
	return run.get_children().filter(func(c: Node) -> bool: return c is LevelDust)

## Where the plan's middle passes `level` metres below the lip's road on the way down.
func _plan_cross(f: Dictionary, level: float) -> float:
	var lo := float(f.leave_s)
	var hi := float(f.touch_s) + 5.0
	for i in 40:
		var mid := (lo + hi) * 0.5
		if LevelKickers.flight_height(f, mid - float(f.leave_s)) > -level:
			lo = mid
		else:
			hi = mid
	return lo

# ---- a rider ---------------------------------------------------------------------------------

func _rider() -> void:
	var k := _kicker("kb")
	var land := _landing(k)
	var v := run.traffic.spawn("van", 0, float(k.at) - 120.0, LevelTuning.along(27.0))
	v.cruise_speed = LevelTuning.along(27.0)
	await physics_frame
	var player := lab.spawn_player(v.global_transform * (v.stand_point() + Vector3.UP * 0.02), 0.0, v.linear_velocity)
	player.kill_height = -1000.0
	var ticks := 0
	var in_air := 0
	var held := 0
	var after := -1
	while ticks < 120 * 12 and is_instance_valid(v) and player.alive:
		await physics_frame
		ticks += 1
		if v.wheels_down == 0:
			in_air += 1
			held += 1 if player.ground == v else 0
		if after < 0 and v.s > float(land.at) + 10.0 and v.wheels_down == 4:
			after = ticks + 240
		if after > 0 and ticks >= after:
			break
	ok(in_air > 120, "the rider's van was in the air for %.2f s" % (in_air / 120.0))
	ok(held >= in_air - 2, "a rider standing on a flying truck is pressed onto it: on its roof %d of %d ticks in the air" % [held, in_air])
	ok(player.alive and player.ground == v and is_instance_valid(v) and not v.is_wreck,
		"and is carried across gap B on it: alive and on its roof after the landing (van %s)" % ("wrecked" if is_instance_valid(v) and v.is_wreck else "fine"))
	lab.release_all()
	if is_instance_valid(v):
		run.traffic.remove(v)
	await physics_frame

# ---- the lip jump ------------------------------------------------------------------------------

func _lip_jump() -> void:
	var k := _kicker("kb")
	var v := run.traffic.spawn("van", 0, float(k.at) - 120.0, LevelTuning.along(27.0))
	v.cruise_speed = LevelTuning.along(27.0)
	await physics_frame
	var player := lab.spawn_player(v.global_transform * (v.stand_point() + Vector3.UP * 0.02), 0.0, v.linear_velocity)
	player.kill_height = -1000.0
	var ticks := 0
	var van_vy := NAN
	var rider_vy := NAN
	var pressed := false
	while ticks < 120 * 8 and is_instance_valid(v) and player.alive:
		await physics_frame
		ticks += 1
		if not pressed and v.s - v.hull.rear_z >= float(k.at) - 0.3:
			player.press_jump()
			pressed = true
			van_vy = v.linear_velocity.y
		elif pressed and not player.on_ground and is_nan(rider_vy):
			rider_vy = player.linear_velocity.y
			break
	var expect := van_vy + Player.JUMP_SPEED - Player.GRAVITY_RISING / 120.0 * 1.5
	ok(not is_nan(rider_vy) and absf(rider_vy - expect) < 0.5,
		"a jump at the lip takes the truck's climb with it: %.2f m/s up (the van %.2f + the jump %.1f)" % [rider_vy, van_vy, Player.JUMP_SPEED])
	lab.release_all()
	if is_instance_valid(v):
		run.traffic.remove(v)
	await physics_frame
