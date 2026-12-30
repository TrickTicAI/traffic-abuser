## The broken bridge of 2-5 Bridge Out and the relay between flying trucks,
## measured in the running game (tests/level/fixtures/w2_bridge.gd):
##  - the plan's flights: L1 carriers at 30 m/s make the 80 m gap (far side
##    20 m lower) by 2.5 m or more, L2 vans at 25 and L3 flatbeds and carriers
##    at 21 fall at least 2.5 m short;
##  - the same flights with the real suspension: a carrier lands on the apron
##    unwrecked on four wheels with its rider on its upper deck; the others fall;
##  - THE RELAY (decision 2): a carrier in L1 and a van in L2 leave the lip
##    LAG seconds apart, a runner stands on the van and jumps at one take-off
##    tick, steering toward the carrier's upper deck. The ticks that land
##    them on the deck (and keep them there through the carrier's landing)
##    are the relay window. RELAY_FIRST and RELAY_LAST are the measured first
##    and last working take-off, in seconds after the runner passes the lip;
##    the suite checks them and one step outside each end.
##    TA_RELAY_SWEEP=1 sweeps every SWEEP_STEP from SWEEP_FROM to SWEEP_TO and
##    prints the window (the measurement itself; it takes a few minutes).
##    TA_RELAY_PRESET=faster runs it on another movement preset (the suite
##    keeps "first", the documents' units).
## Reads state and counts physics ticks only.
extends "res://tests/level/check.gd"

const FIXTURE := "res://tests/level/fixtures/w2_bridge.gd"
const MARGIN := 2.5
## Seconds the L2 van reaches the lip after the L1 carrier (phase-locked convoys, 1.2 s periods).
const LAG := 0.3
const RUNNER := 30.0
const VAN := 25.0
## The measured relay window (seconds after the runner on the van passes the lip; ticks / 120).
const RELAY_FIRST := -0.75
const RELAY_LAST := 0.7
## The same on the default preset (Tuning.DEFAULT: jump 10.5, gravity 28/38, traffic x1.25).
const DEFAULT_FIRST := -0.75
const DEFAULT_LAST := 0.35
const STEP := 0.05
## Ticks of running along the van's roof before the take-off (from about its middle).
const RUN_UP := 30
const SWEEP_FROM := -1.0
const SWEEP_TO := 1.2
const SWEEP_STEP := 0.05

var lab: Lab
var run: LevelRun
var lip := 0.0

func _initialize() -> void:
	if OS.get_environment("TA_RELAY_PRESET") != "":
		OS.set_environment("TA_PRESET", OS.get_environment("TA_RELAY_PRESET"))
		pinned_preset = Tuning.pin(Tuning.of(OS.get_environment("TA_RELAY_PRESET")))
		print("preset: %s" % pinned_preset.line())
	await process_frame
	lab = Lab.make(self)
	if not _build():
		done()
		return
	if OS.get_environment("TA_RELAY_PATH") != "":
		print(await relay(float(OS.get_environment("TA_RELAY_PATH"))))
		lab.release_all()
		done()
		return
	if OS.get_environment("TA_RELAY_SWEEP") != "":
		await _sweep()
		lab.release_all()
		done()
		return
	_plan()
	for c: Array in [["carrier", 0, RUNNER, true], ["van", 1, VAN, false], ["flatbed", 2, 21.0, false], ["carrier", 2, 21.0, false]]:
		await _physical(String(c[0]), int(c[1]), LevelTuning.along(float(c[2])), bool(c[3]))
	var first := await relay(RELAY_FIRST)
	var last := await relay(RELAY_LAST)
	var before := await relay(RELAY_FIRST - STEP)
	var after := await relay(RELAY_LAST + STEP)
	ok(bool(first.ok) and bool(last.ok), "the relay works at the first (%.2f s) and the last (%.2f s) measured take-off after the lip: %s / %s" % [RELAY_FIRST, RELAY_LAST, first.what, last.what])
	ok(not bool(before.ok) and not bool(after.ok), "and not one step outside the window (%.2f s: %s; %.2f s: %s)" % [RELAY_FIRST - STEP, before.what, RELAY_LAST + STEP, after.what])
	ok(RELAY_LAST - RELAY_FIRST >= 0.4 - 0.001, "the relay window is %.2f s wide, at least 0.4 s (decision 2)" % (RELAY_LAST - RELAY_FIRST))
	# The same window on the preset the game runs with (the level's phase is
	# worked out for it): its ends only.
	lab.release_all()
	OS.set_environment("TA_PRESET", Tuning.DEFAULT)
	pinned_preset = Tuning.pin(Tuning.of(Tuning.DEFAULT))
	run.queue_free()
	await physics_frame
	if _build():
		first = await relay(DEFAULT_FIRST)
		last = await relay(DEFAULT_LAST)
		before = await relay(DEFAULT_FIRST - STEP)
		after = await relay(DEFAULT_LAST + STEP)
		ok(bool(first.ok) and bool(last.ok) and not bool(before.ok) and not bool(after.ok),
			"on the %s preset the relay works from %.2f to %.2f s and not one step outside (%s / %s; %s / %s)" % [
				Tuning.DEFAULT, DEFAULT_FIRST, DEFAULT_LAST, first.land_at, last.land_at, before.land_at, after.land_at])
		ok(DEFAULT_LAST - DEFAULT_FIRST >= 0.4 - 0.001, "the %s preset's window is %.2f s wide, at least 0.4 s" % [Tuning.DEFAULT, DEFAULT_LAST - DEFAULT_FIRST])
	lab.release_all()
	done()

func _build() -> bool:
	run = LevelRun.create(FIXTURE)
	ok(run.problems.is_empty(), "the bridge fixture loads: %s" % [run.problems])
	if not run.problems.is_empty():
		return false
	root.add_child(run)
	run.build()
	run.place(0)
	run.traffic.rails_beyond = INF
	lip = float(_kicker().at)
	return true

func _kicker() -> Dictionary:
	return run.def.find_road("kickers", "deck_end")

func _landing() -> Dictionary:
	return LevelKickers.landing(run.def, run.plan.path, _kicker())

# ---- the plan's flights ---------------------------------------------------------------------

func _plan() -> void:
	var land := _landing()
	near(float(land.drop), 20.0, 0.01, "the far side lies 20 m below the lip's road")
	for c: Array in [["carrier", RUNNER, true], ["van", VAN, false], ["flatbed", 21.0, false], ["carrier", 21.0, false]]:
		var f := LevelKickers.flight(_kicker(), String(c[0]), LevelTuning.along(float(c[1])), float(land.drop), float(land.at))
		ok(bool(f.clears) == bool(c[2]) and absf(float(f.margin)) >= MARGIN, "plan: a %s at %.0f m/s %s the gap by %.1f m (%.2f s in the air)" % [
			c[0], float(c[1]), "makes" if bool(f.clears) else "falls short of", absf(float(f.margin)), float(f.air)])

# ---- physical flights ------------------------------------------------------------------------

func _physical(kind: String, lane_index: int, speed: float, makes: bool) -> void:
	var land := _landing()
	var land_y := run.road.path.point(float(land.at)).y
	var v := run.traffic.spawn(kind, lane_index, lip - 140.0, speed)
	v.cruise_speed = speed
	var rider: Player = null
	if makes:
		await physics_frame
		rider = lab.spawn_player(v.global_transform * (v.stand_point() + Vector3.UP * 0.02), 0.0, v.linear_velocity)
		rider.kill_height = -1000.0
	var ticks := 0
	var fell := false
	var after := -1
	var lip_speed := NAN
	while ticks < 120 * 14 and is_instance_valid(v):
		await physics_frame
		ticks += 1
		if is_nan(lip_speed) and v.s + LevelKickers.nose(kind) >= lip:
			lip_speed = v.speed
		if v.global_position.y < land_y - 5.0:
			fell = true
			break
		if after < 0 and v.s > float(land.at) + 10.0 and v.wheels_down == 4:
			after = ticks + 240
		if after > 0 and ticks >= after:
			break
	var name := "%s at %.0f m/s (%.1f m/s at the lip)" % [kind, speed, lip_speed]
	if makes:
		var fine := is_instance_valid(v) and not v.is_wreck and v.wheels_down == 4 and not fell
		ok(fine, "game: a %s lands on the apron and drives on unwrecked on four wheels (%s)" % [name, v.wreck_reason if is_instance_valid(v) and v.is_wreck else "not wrecked"])
		ok(rider != null and rider.alive and rider.ground == v, "game: its rider is carried across on its upper deck")
		lab.release_all()
	else:
		ok(fell, "game: a %s falls short into the gorge" % name)
	if is_instance_valid(v):
		run.traffic.remove(v)
	await physics_frame

# ---- the relay ---------------------------------------------------------------------------------

## Jump from a flying L2 van to the flying L1 carrier `at` seconds after the
## runner passes the lip (negative: before). {ok, what, lag}.
func relay(at: float, use_double := false) -> Dictionary:
	var land := _landing()
	var land_y := run.road.path.point(float(land.at)).y
	var run_up := 4.0
	var carrier := run.traffic.spawn("carrier", 0, lip - LevelKickers.nose("carrier") - LevelTuning.along(RUNNER) * run_up, LevelTuning.along(RUNNER))
	carrier.cruise_speed = LevelTuning.along(RUNNER)
	var van := run.traffic.spawn("van", 1, lip - LevelKickers.nose("van") - LevelTuning.along(VAN) * (run_up + _lag()), LevelTuning.along(VAN))
	van.cruise_speed = LevelTuning.along(VAN)
	await physics_frame
	var player := lab.spawn_player(van.global_transform * (van.stand_point() + Vector3.UP * 0.02), 0.0, van.linear_velocity)
	player.kill_height = -1000.0
	var heading := run.road.path.heading(lip)
	lab.look(heading)
	var press := int(roundf(at * 120.0))
	var ticks := 0
	var carrier_lip := -1
	var van_lip := -1
	var own_lip := -1
	var jumped := false
	var landed := false
	var res := {"ok": false, "what": "did not jump", "lag": NAN, "pass_at": "", "land_at": "", "flying": false, "upper": false}
	var after := -1
	var deck_top := 3.8
	var passed := false
	while ticks < 120 * 12 and is_instance_valid(carrier) and is_instance_valid(van) and player.alive:
		await physics_frame
		ticks += 1
		if not is_instance_valid(carrier) or not is_instance_valid(van):
			res.what = "a truck fell out of the world at tick %d (%s)" % [ticks, "the carrier" if not is_instance_valid(carrier) else "the van"]
			break
		var ps := run.road.track_s(player.global_position, van.s)
		if carrier_lip < 0 and carrier.s + LevelKickers.nose("carrier") >= lip:
			carrier_lip = ticks
		if van_lip < 0 and van.s + LevelKickers.nose("van") >= lip:
			van_lip = ticks
		if own_lip < 0 and ps >= lip:
			own_lip = ticks
		# The tick the runner will pass the lip, while it is still ahead.
		var to_lip := own_lip if own_lip >= 0 else ticks + int(ceilf((lip - ps) / maxf(van.speed, 1.0) * 120.0))
		if not jumped and ticks >= to_lip + press - RUN_UP:
			# A short run toward the carrier along the van's roof, then the jump.
			_steer(player, carrier, deck_top)
		if not jumped and ticks >= to_lip + press:
			player.press_jump()
			jumped = true
			continue
		if jumped and not player.on_ground:
			_steer(player, carrier, deck_top, use_double)
			if OS.get_environment("TA_RELAY_PATH") != "" and ticks % 6 == 0:
				# Where the relay passes (for the level's coins): metres past the lip, right of the driving line, over the road.
				print("RELAY PATH %.1f m past the lip, %.2f m across, %.2f m over the road" % [ps - lip, run.road.side_at(player.global_position, ps), player.global_position.y - run.road.path.point(ps).y])
			var local := carrier.global_transform.affine_inverse() * player.global_position
			if not passed and local.y < deck_top and player.linear_velocity.y < 0.0:
				passed = true
				res.pass_at = "at deck height: %.1f m across, %.1f m along the deck (deck -9.0..3.5), carrier %s" % [local.x, local.z, "flying" if carrier.wheels_down == 0 else "on wheels"]
		elif jumped:
			lab.release_all()
			if player.ground == carrier and not landed:
				landed = true
				var spot := carrier.global_transform.affine_inverse() * player.global_position
				res.flying = carrier.wheels_down == 0
				res.upper = spot.y > deck_top - 0.15 and spot.z < 3.5
				res.land_at = "landed %.1f m %s, %.1f m up (%s), the carrier %s" % [absf(spot.z), "ahead of its middle" if spot.z < 0.0 else "behind its middle",
					spot.y, "upper deck" if bool(res.upper) else "rear step or ramp", "flying" if bool(res.flying) else "on its wheels"]
		if player.global_position.y < land_y - 5.0:
			res.what = "fell into the gorge"
			break
		if jumped and player.on_ground and player.ground != carrier and player.ground != van and ticks > to_lip + press + 12:
			res.what = "landed on %s" % (player.ground.name if player.ground != null else "nothing")
			break
		if landed and after < 0 and carrier.s > float(land.at) + 10.0 and carrier.wheels_down == 4:
			after = ticks + 120
		if after > 0 and ticks >= after:
			break
	res.lag = float(van_lip - carrier_lip) / 120.0
	if landed and player.alive and is_instance_valid(carrier) and player.ground == carrier and after > 0:
		res.ok = bool(res.flying) and bool(res.upper) and not carrier.is_wreck
		res.what = "on the carrier after its landing"
	elif landed and res.what == "did not jump":
		res.what = "on the deck, then lost it"
	elif jumped and res.what == "did not jump":
		res.what = "missed the deck"
	lab.release_all()
	for v: Vehicle in [carrier, van]:
		if is_instance_valid(v):
			run.traffic.remove(v)
	for c in get_nodes_in_group("cargo"):
		c.queue_free()
	await physics_frame
	await physics_frame
	return res

## In the air: steer toward the middle of the carrier's upper deck, where it
## will be when the runner comes down to it.
func _steer(player: Player, carrier: Vehicle, deck_top: float, use_double := false) -> void:
	var deck := carrier.global_transform * Vector3(0.0, deck_top, -2.75)
	var cv := carrier.linear_velocity
	var g_deck := 0.0 if carrier.wheels_down > 0 else LevelSim.VEHICLE_GRAVITY
	var p := player.global_position
	var vy := player.linear_velocity.y
	# When the feet come down to the deck: small steps of both falls.
	var t := 0.0
	var y := p.y
	var yd := deck.y
	var vd := cv.y
	var meet := 1.5
	for i in 360:
		t += 1.0 / 120.0
		vy -= (Player.GRAVITY_RISING if vy > 0.0 else Player.GRAVITY_FALLING) / 120.0
		y += vy / 120.0
		vd -= g_deck / 120.0
		yd += vd / 120.0
		if vy < vd and y <= yd:
			meet = t
			break
	var found := meet < 1.5 or t < 2.99
	meet = maxf(meet, 0.1)
	var at := deck + Vector3(cv.x, 0.0, cv.z) * meet
	var want := Vector3(at.x - p.x, 0.0, at.z - p.z) / meet
	var now := Vector3(player.linear_velocity.x, 0.0, player.linear_velocity.z)
	var e := want - now
	# The double jump at the top of the jump, when the single one cannot get there.
	if use_double and player.double_jump_available() and player.linear_velocity.y <= 0.5 \
			and (not found or (want - player.air_frame).length() > player.top_speed() * 0.95):
		player.press_jump()
	if e.length() < 0.15:
		lab.release("move_forward")
		return
	lab.look(atan2(-e.x, -e.z))
	lab.hold("move_forward")

func _lag() -> float:
	return float(OS.get_environment("TA_RELAY_LAG")) if OS.get_environment("TA_RELAY_LAG") != "" else LAG

## The measurement: every take-off from SWEEP_FROM to SWEEP_TO, printed.
func _sweep() -> void:
	var first := INF
	var last := -INF
	var t := SWEEP_FROM
	while t <= SWEEP_TO + 0.001:
		var r := await relay(t, OS.get_environment("TA_RELAY_SWEEP") == "double")
		print("RELAY %.2f s after the lip: %s (%s; lag %.3f s) %s" % [t, "LANDS" if bool(r.ok) else "misses", r.what, float(r.lag), r.land_at])
		if bool(r.ok):
			first = minf(first, t)
			last = maxf(last, t)
		t += SWEEP_STEP
	print("RELAY WINDOW %.2f to %.2f s after the runner's own lip (lag %.2f s)" % [first, last, _lag()])
	ok(last > first, "a relay window exists")
