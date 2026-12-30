## Dump trucks (level 2-2 Tipper, LevelDump and DumpBed): the bed's program on
## the plan clock, and the bed in the running game measured with a real
## runner (physics at 120 Hz, input through the actions):
##   - tip: the bed lifts to 30 degrees in 1.5 s after its strobe and is a
##     ramp you stand on, run up and jump from at the lip;
##   - kick: a runner standing on the pad with no input is thrown by the bed
##     stopping dead; one who presses jump during the raise goes higher. The
##     take-off speed, apex, air time and the range of press ticks that clear
##     an 8 m wall with 1 m to spare are printed as MEASURE lines (the table
##     in design notes and the level document come from them);
##   - the cab roof never moves; the plan and the game agree on the angle.
## Fixture: tests/level/fixtures/dump_lab.gd.
extends "res://tests/level/check.gd"

const LAB_LEVEL := "res://tests/level/fixtures/dump_lab.gd"
const TICK := 1.0 / 120.0
## A throw is good for the Stamp when the feet rise this high above the road (the 8 m wall and 1 m to spare).
const STAMP_FEET := 9.0

var lab: Lab
var run: LevelRun
var player: Player
var _died := false
var _preset := "first"

func _initialize() -> void:
	await process_frame
	_plan()
	lab = Lab.make(self)
	# The game is measured on two movement presets: "first" (the documents'
	# numbers) and the game's default (the one a person plays; levels 2-7 and
	# 2-8 are built on it). The MEASURE lines name the preset.
	for preset: String in ["first", Tuning.DEFAULT]:
		OS.set_environment("TA_PRESET", preset)
		pinned_preset = Tuning.pin(Tuning.of(preset))
		_preset = preset
		print("preset: %s" % pinned_preset.line())
		if run != null:
			run.queue_free()
			await physics_frame
		_open()
		await _tip()
		await _kicks()
		lab.release_all()
	done()

# ---- the plan --------------------------------------------------------------------------

func _plan() -> void:
	var def := LevelBuilder.from_script(LAB_LEVEL)
	ok(def != null and LevelBuilder.problems(def).is_empty(), "the dump lab loads: %s" % [LevelBuilder.problems(def) if def != null else "no level"])
	var plan := LevelPlan.make(def, "standard")
	var tr := plan.live_trace()
	var kicker := _program(tr, "kickers#0")
	var segs: Array = kicker.get("segs", [])
	ok(segs.size() == 2, "plan: the front kicker kicks at both lines (%d kicks)" % segs.size())
	if segs.size() < 2:
		return
	var up := float(segs[0].up)
	# Its middle starts at 75.5 m at 21 m/s: it crosses 120 m at 2.12 s, the raise starts 0.8 s later.
	near(up, (120.0 - 75.5) / 21.0 + 0.8, 0.02, "plan: the first kick's raise starts 0.8 s after the line")
	ok(LevelDump.strobing(kicker, up - 0.4) and not LevelDump.strobing(kicker, up - 0.85) and not LevelDump.strobing(kicker, up + 0.1),
		"plan: the cab strobes for the 0.8 s before the raise, not before or after")
	var raise := float(segs[0].raise)
	near(LevelDump.angle(kicker, up + raise * 0.5), 17.5, 0.01, "plan: half way up at half the raise (one steady rate)")
	near(LevelDump.angle(kicker, up + raise), 35.0, 0.01, "plan: 35 degrees at the end of the %.2f s raise" % raise)
	near(LevelDump.angle(kicker, up + raise + 1.5), 35.0, 0.01, "plan: held for 1.5 s")
	near(LevelDump.angle(kicker, up + raise + 1.5 + 2.0), 0.0, 0.01, "plan: down 2.0 s after that")
	near(LevelDump.angle(kicker, up + raise + 1.5 + 1.0), 17.5, 0.01, "plan: half way down after 1.0 s")
	var tipper := _program(tr, "tipper#0")
	var tsegs: Array = tipper.get("segs", [])
	ok(tsegs.size() == 1, "plan: the tipper tips once")
	if tsegs.size() == 1:
		var tu := float(tsegs[0].up)
		near(LevelDump.angle(tipper, tu + 1.5), 30.0, 0.01, "plan: the tip reaches 30 degrees in 1.5 s")
		near(LevelDump.angle(tipper, tu + 0.75), 15.0, 0.01, "plan: half way at 0.75 s (a slow lift)")
		ok(float(tsegs[0].down) < INF, "plan: and comes down at its lower line (at %.1f s)" % float(tsegs[0].down))
	# The trace sees a tipped bed as a ramp: its tops climb to the lip.
	var frame: Dictionary = tr.frame_at(float(tsegs[0].up) + 2.0) if tsegs.size() == 1 else {}
	var entry: Dictionary = (frame.get("by_id", {}) as Dictionary).get("tipper#0", {})
	ok(entry.has("tops") and float(entry.tops[2][2]) > 3.9 and float(entry.tops[0][2]) < 2.4,
		"plan: a tipped bed's tops step up from %.1f m at the rear to %.1f m at the front" % [float(entry.tops[0][2]) if entry.has("tops") else 0.0, float(entry.tops[2][2]) if entry.has("tops") else 0.0])
	near(LevelDump.floor_point(6.0, 30.0).y, 4.7, 0.01, "plan: the lip of a 30 degree bed is at 4.7 m")
	# Easy strobes longer; Brutal may raise faster; the launch is never weaker on Easy.
	var easy := _program(LevelPlan.make(def, "easy").live_trace(), "kickers#0")
	near(float(easy.segs[0].strobe), 1.2, 0.001, "plan: Easy strobes 1.2 s")
	near(float(easy.segs[0].raise), float(segs[0].raise), 0.001, "plan: Easy raises in the same time (the launch is the same)")

## A plan vehicle's bed program at the end of a trace.
func _program(tr: LevelTrace, id: String) -> Dictionary:
	# (The trace's entries carry angles, not programs: the program is on the sim's vehicle.)
	var best := {}
	var s2 := LevelSim.new(tr.plan)
	s2.reset()
	while s2.time < 45.0:
		s2.step(LevelPlan.DT)
		var v := s2.find(id)
		if not v.is_empty() and v.has("bed"):
			best = v.bed
	return best

# ---- the game -------------------------------------------------------------------------

func _open() -> void:
	run = LevelRun.create(LAB_LEVEL)
	ok(run.problems.is_empty(), "the dump lab runs: %s" % [run.problems])
	root.add_child(run)
	run.build()

func _restart() -> void:
	lab.release_all()
	run.place(0)
	run.begin()

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		if player != null and is_instance_valid(player):
			run.tick(player, TICK)

func _truck(id: String) -> Vehicle:
	return run.body_of(id)

## The runner on a bed `r` metres from its hinge, moving with it, facing along the truck.
func _on_bed(bed: DumpBed, r: float) -> void:
	var at := bed.floor_point(r) + bed.global_transform.basis.y * 0.02
	var fwd := -bed.truck.global_transform.basis.z
	player = lab.spawn_player(at, atan2(-fwd.x, -fwd.z), bed.velocity_at(at))
	player.kill_height = -1000.0
	_died = false
	player.died.connect(func(_r: String) -> void: _died = true)
	run.player_s = run.place_of(bed.truck).x

## Height of the feet above the road under them.
func _height() -> float:
	var s := run.road.track_s(player.global_position, run.player_s)
	return player.global_position.y - run.road.frame(s, 0.0).origin.y

func _tip() -> void:
	_restart()
	await _ticks(2)
	var truck := _truck("tipper#0")
	ok(truck != null and DumpBed.of(truck) != null, "game: the tipper has a bed body")
	if truck == null:
		return
	var bed := DumpBed.of(truck)
	# Stand on its low end (near the hinge) and ride it up.
	_on_bed(bed, 1.2)
	var n := 0
	while bed.deg < 29.99 and n < 1200:
		await _ticks(1)
		n += 1
	near(bed.deg, 30.0, 0.01, "game: the tipper's bed is up at 30 degrees after %.2f s" % run.clock)
	var pitch := rad_to_deg((-truck.global_transform.basis.z).signed_angle_to(-bed.global_transform.basis.z, truck.global_transform.basis.x))
	near(pitch, 30.0, 0.3, "game: the bed body is turned 30 degrees on the truck")
	await _ticks(60)
	var r0 := -(bed.global_transform.affine_inverse() * player.global_position).z
	await _ticks(60)
	var r1 := -(bed.global_transform.affine_inverse() * player.global_position).z
	ok(player.on_ground and player.ground == bed and absf(r1 - r0) < 0.2,
		"game: a runner stands still on the 30 degree bed (on the bed: %s, moved %.2f m along it in 0.5 s)" % [player.ground == bed, absf(r1 - r0)])
	# Run up it and jump at the lip.
	lab.hold("move_forward")
	var took := {}
	var apex := -INF
	n = 0
	while n < 240:
		await _ticks(1)
		n += 1
		if took.is_empty() and player.on_ground and player.ground == bed and -(bed.global_transform.affine_inverse() * player.global_position).z >= 5.3:
			player.press_jump()
			took = {"tick": n}
		elif not took.is_empty() and not took.has("vy") and not player.on_ground:
			var rel := player.linear_velocity - truck.linear_velocity
			took.vy = rel.y
			took.along = rel.dot(-truck.global_transform.basis.z)
			took.h = _height()
		if took.has("vy"):
			apex = maxf(apex, _height())
			if player.on_ground or player.linear_velocity.y < -8.0:
				break
	lab.release_all()
	ok(took.has("vy"), "game: the runner ran up the bed and jumped at the lip")
	if took.has("vy"):
		print("MEASURE [%s] " % _preset + "tip: run up a 30 deg bed and jump at the lip: take-off %.2f m, %.2f m/s up and %.2f m/s forward relative to the truck, apex %.2f m above the road" % [float(took.h), float(took.vy), float(took.along), apex])
		var jump := float(pinned_preset.jump_speed)
		ok(float(took.vy) > jump + 0.4, "game [%s]: running up the slope adds its climb to the jump (%.2f m/s up, a flat jump is %.1f)" % [_preset, float(took.vy), jump])

## Kicks: one run standing, then one run per press tick through the raise.
func _kicks() -> void:
	var stand := await _kick(-1000)
	ok(not stand.is_empty() and bool(stand.thrown), "game: standing on the pad with no input, the kick throws the runner")
	if stand.is_empty() or not bool(stand.thrown):
		return
	print("MEASURE [%s] " % _preset + "kick standing (no jump): pad speed at the stop %.2f m/s; take-off %.2f m/s up, %.2f m/s back along the truck; leaves at %.2f m; apex %.2f m above the road %.2f s after; back down to 4 m after %.2f s; raise %.2f s" % [
		float(stand.pad_speed), float(stand.vy), -float(stand.along), float(stand.h0), float(stand.apex), float(stand.t_apex), float(stand.air), float(stand.raise)])
	var speed := Vector2(float(stand.vy), float(stand.along)).length()
	near(speed, 10.0, 1.0, "game: a kick carries about 10 m/s on take-off without a jump (%.2f m/s up, %.2f m/s back)" % [float(stand.vy), -float(stand.along)])
	ok(float(stand.apex) < 8.0, "game: without a jump the throw does not clear an 8 m wall (apex %.2f m)" % float(stand.apex))
	ok(not bool(stand.died), "game: a kick throws, it never kills")
	near(float(stand.cab_moved), 0.0, 0.02, "game: the cab roof does not move while the bed kicks (%.3f m)" % float(stand.cab_moved))
	near(float(stand.angle_err), 0.0, 0.3, "game: the bed body's angle is the plan's at every tick of the kick (worst %.3f deg)" % float(stand.angle_err))
	var raise_ticks := int(round(float(stand.raise) / TICK))
	var works: Array = []
	var rows: Array = []
	for k in range(-12, raise_ticks + 7, 3):
		var r := await _kick(k)
		if r.is_empty():
			continue
		var good := bool(r.thrown) and float(r.apex) >= STAMP_FEET and not bool(r.died)
		rows.append("%d:%s %.1fup %.1fm" % [k, "ok" if good else "--", float(r.vy), float(r.apex)])
		if good:
			works.append(k)
	print("MEASURE [%s] " % _preset + "kick with a jump pressed k ticks after the raise starts (raise %d ticks): %s" % [raise_ticks, ", ".join(rows)])
	var first := int(works.min()) if not works.is_empty() else 0
	var last := int(works.max()) if not works.is_empty() else -1
	print("MEASURE [%s] " % _preset + "kick window (feet above %.1f m): press from tick %d to tick %d of the raise (%d ticks, %.2f s, sampled every 3 ticks)" % [STAMP_FEET, first, last, last - first + 1, float(last - first + 1) * TICK])
	ok(last - first + 1 >= 24, "game: a range of press ticks clears an 8 m wall with 1 m to spare, never one exact tick (%d to %d)" % [first, last])
	var best := await _kick(raise_ticks - 3)
	if not best.is_empty():
		print("MEASURE [%s] " % _preset + "kick with a jump %d ticks into the raise: take-off %.2f m/s up, %.2f m/s back; apex %.2f m above the road %.2f s after; back down to 4 m after %.2f s" % [
			raise_ticks - 3, float(best.vy), -float(best.along), float(best.apex), float(best.t_apex), float(best.air)])

## One kick of the front kicker with the runner on its pad centre; jump
## pressed `k` ticks after the raise starts (-1000: never). Returns what the
## throw did ({} when the kick never came).
func _kick(k: int) -> Dictionary:
	_restart()
	await _ticks(2)
	var truck := _truck("kickers#0")
	var bed := DumpBed.of(truck)
	if bed == null:
		ok(false, "game: the front kicker has a bed body")
		return {}
	var sp := LevelDump.spec()
	var r_pad := float(sp.length) - float(sp.pad) * 0.5
	_on_bed(bed, r_pad)
	var cab0 := (truck.global_transform.affine_inverse() * (truck.global_transform * Vector3(0, 3.1, -3.0))).y
	var out := {"thrown": false, "died": false, "cab_moved": 0.0, "angle_err": 0.0, "apex": -INF}
	var up := INF
	var released := -1.0
	var pressed := false
	var n := 0
	while n < 900:
		await _ticks(1)
		n += 1
		if _died:
			out.died = true
			break
		var prog := bed._program()
		var segs: Array = prog.get("segs", [])
		if up == INF and not segs.is_empty():
			up = float(segs[0].up)
			out.raise = float(segs[0].raise)
		var pitch := rad_to_deg((-truck.global_transform.basis.z).signed_angle_to(-bed.global_transform.basis.z, truck.global_transform.basis.x))
		# The body is where the last physics step put it: the plan's angle one tick ago.
		out.angle_err = maxf(float(out.angle_err), absf(pitch - LevelDump.angle(prog, run.clock - TICK)))
		var cab := truck.global_transform * Vector3(0, 3.1, -3.0)
		out.cab_moved = maxf(float(out.cab_moved), absf((truck.global_transform.affine_inverse() * cab).y - cab0))
		if up < INF and not pressed and k > -1000 and run.clock >= up + float(k) * TICK - 0.0001:
			player.press_jump()
			pressed = true
		if released < 0.0 and up < INF and run.clock > up - 1.0 and not player.on_ground:
			released = run.clock
			var rel := player.linear_velocity - truck.linear_velocity
			out.thrown = true
			out.vy = rel.y
			out.along = rel.dot(-truck.global_transform.basis.z)
			out.h0 = _height()
			out.pad_speed = LevelDump.pad_speed(prog, up + float(out.raise) * 0.5, r_pad)
			out.t0 = run.clock
		if released >= 0.0:
			var h := _height()
			if h > float(out.apex):
				out.apex = h
				out.t_apex = run.clock - released
			if player.linear_velocity.y < 0.0 and h <= 4.0:
				out.air = run.clock - released
				break
	if released < 0.0:
		out.thrown = false
	return out
