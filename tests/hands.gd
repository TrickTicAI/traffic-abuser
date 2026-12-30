## Hands test: the first-person hands (src/hands/hands.gd).
##   - they load and mount per the guide (art/review/w1/hands.md) at fields of
##     view 70, 90 and 110, and follow the camera's speed-driven field of view
##     in the same frame; the clips mixed by Hands are the clips the imported
##     AnimationPlayer plays;
##   - in a lab world, real input and real physics lead to every state and
##     every one-shot: idle, jog, run and sprint by the speed over the surface
##     and Flow; air, reach and fall by how the leap goes; the slide; the jump,
##     the double jump, the wall kick on the wall's side, the ledge, the dash,
##     a power switched on, a pickup and a coin streak, a throw, death, the
##     finish, the story's case; and both settings;
##   - the stride: at three speeds the arms' place in the stride is the
##     player's stride clock (the one the footstep sound uses), the hand that
##     is forward alternates footfall by footfall, one swing per stride;
##   - nothing snaps: through every one of those changes, through a storm of
##     random input and through a bot's whole run, no wrist or fingertip moves
##     faster between two consecutive drawn frames than POP_SPEED;
##   - every clip of the model, sampled at 30 fps, at 70, 90 and 110 degrees:
##     no vertex is inside the HUD's crosshair box (HudLayout's centre box),
##     as authored (the screen guard off; the story's case is the one
##     exception) and as drawn (the guard on, the case included);
##   - a runner bot on the First Run: the state follows the player, the
##     sequence of clips is the one the player's recorded events call for, and
##     at every tick, at 70, 90 and 110 degrees and at the camera's own, no
##     vertex is inside the crosshair box.
## The crosshair box: 0.27 of the view's height either side of the centre
## line, from 0.38 to 0.59 of the height. The test skins the mesh itself
## (linear blend skinning of every vertex); it does not use Hands' own guard
## points.
## Nothing waits on a clock: it counts ticks, one drawn frame a tick (the suite
## runs it at 120 frames a second). The bot run and the input storm are
## automated.
extends SceneTree

const T := 1.0 / 120.0
const FOVS := [70.0, 90.0, 110.0]
## The table of what plays when, written out here rather than read from Hands.
const Moves := preload("res://tests/hand_moves.gd")
const JUMP_CLIP := {"jump": "jump", "coyote": "coyote", "slide": "slide_jump", "double": "double_jump", "wall": "wall_kick"}
var all_clips := Moves.takes(Moves.LOOPS + Moves.ACTIONS) + ["kill_switch_hold"]
var loops := Moves.takes(Moves.LOOPS) + ["kill_switch_hold"]
## The story's case, accepted as it is: its raw pose crosses the crosshair box and the guard clears it.
const RAW_EXCEPT := ["kill_switch_hold"]
const BOT_SECONDS := 30.0
## A wrist or fingertip faster than this between two drawn frames is a pop.
## The fastest authored motion and the fastest cross-fade stay well under it;
## a cut between two poses 17 cm apart or more is faster at 120 frames a
## second.
const POP_SPEED := 20.0
## And a point that jumps this much further in one drawn frame than in the
## frame before and the frame after is a pop however slow: a cut, not motion.
const POP_JUMP := 0.03
const TRACKED := ["hand_l", "hand_r", "middle_3_l", "middle_3_r"]
const JOG_STICK := 0.52              # a stick this far forward runs at 5 m/s (the input dead zone taken off)

var check := Check.new("hands")
var lab: Lab
var hands: Hands
var settings: GameSettings
var ab: Abilities
var collect: Collectibles = null
var p: Player
var events: Array = []               # [frame, kind, detail...] from the player's own signals

# The skinning model of the test (built from the mesh, independent of Hands).
var _verts := PackedVector3Array()
var _vbinds: Array = []              # per vertex: PackedInt32Array of bind indices
var _vweights: Array = []            # per vertex: PackedFloat32Array
var _clusters: Array = []            # {side, binds: Array, centre, radius, verts: Array}
var _bind_bone := PackedInt32Array()
var _bind_pose: Array[Transform3D] = []
var _worst := {"count": 0, "first": ""}
var _checks := 0

# Continuity: the fastest any tracked point moved between two drawn frames.
var _track: Hands = null             # the hands watched (null: not watching)
var _track_last: Array = []
var _track_what := ""
var _track_steps: Array = []         # the last three frames' steps of each tracked point
var _pop := {"speed": 0.0, "what": "", "jump": 0.0, "jump_what": ""}
## TA_HANDS_TRACE=1 prints every frame whose step stands out by over 15 mm, with the layers either side.
var _trace := OS.get_environment("TA_HANDS_TRACE") != ""

func _initialize() -> void:
	await process_frame
	GameSettings.path = "user://hands_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	root.size = Vector2i(1280, 720)               # the project's window (a headless run may start square)
	await process_frame
	check.ok("the view is 16:9", is_equal_approx(root.get_visible_rect().size.aspect(), 16.0 / 9.0), str(root.get_visible_rect().size))
	await _lab_tests()
	await _clip_sweep()
	_air_moves()
	await _bot_run()
	check.fact("region_checks", _checks)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	check.finish(self)

# --- Lab -----------------------------------------------------------------------------

func _lab_tests() -> void:
	lab = Lab.make(self)
	lab.floor_box(Vector3(0, 0, -300), Vector3(60, 1, 800))                  # top y = 0, x -30..30, z -700..100
	lab.floor_box(Vector3(2.0, 8, -100), Vector3(1.0, 8, 300))                # a wall, its face at x = 1.5, z -250..50
	lab.floor_box(Vector3(-2.0, 8, -100), Vector3(1.0, 8, 300))               # and one facing it, its face at x = -1.5
	lab.floor_box(Vector3(-10, 0.5, -30), Vector3(4, 0.5, 40))                # a 0.5 m ledge, its face at z = -10
	ab = Abilities.new()
	lab.add_child(ab)
	ab.equip("air_dash", "")
	settings = GameSettings.new()
	await _spawn(Vector3(-20, 0, 60))
	hands = Hands.install(lab.camera, ab)
	hands._takes._rng.seed = 77
	await lab.ticks(3)
	_build_skin_model()
	await _mount()
	_sampler_matches_player()
	await _gaits()
	await _stride()
	await _jump_fall_land()
	await _air_mix()
	await _double_jump_and_interrupts()
	await _slide()
	await _wall_kick()
	await _ledge()
	await _air_dash()
	await _pickups()
	await _thrown()
	await _finish()
	await _look_sway()
	await _storm()
	check.at_most("nothing snaps: the fastest a wrist or fingertip moved between two drawn frames, through every change above (m/s)", float(_pop.speed), POP_SPEED)
	check.at_most("nothing snaps: the most one frame's step of a wrist or fingertip stood out from the frames either side (m)", float(_pop.jump), POP_JUMP)
	check.fact("fastest_step_m_s", snappedf(float(_pop.speed), 0.01))
	check.fact("fastest_step_at", String(_pop.what))
	check.fact("largest_lone_step_m", snappedf(float(_pop.jump), 0.0001))
	check.fact("largest_lone_step_at", String(_pop.jump_what))
	_track = null
	await _settings_switches()
	_pop = {"speed": 0.0, "what": "", "jump": 0.0, "jump_what": ""}
	await _kill_switch()
	await _death()
	check.ok("the kill switch taken up and let go, and death: without a snap (%.1f m/s, %.4f m)" % [float(_pop.speed), float(_pop.jump)],
		float(_pop.speed) <= POP_SPEED and float(_pop.jump) <= POP_JUMP, "%s; %s" % [_pop.what, _pop.jump_what])
	_track = null
	lab.release_all()
	lab.free()
	await physics_frame

func _spawn(at: Vector3, velocity := Vector3.ZERO) -> void:
	lab.release_all()
	p = lab.spawn_player(at, 0.0, velocity)
	lab.camera.settings = settings
	ab.bind(p)
	events.clear()
	p.jumped.connect(func(how: String) -> void: events.append([Engine.get_physics_frames(), "jumped", how]))
	p.landed.connect(func(fs: float, _s: Object) -> void: events.append([Engine.get_physics_frames(), "landed", fs]))
	p.slide_started.connect(func(_b: float) -> void: events.append([Engine.get_physics_frames(), "slide_started"]))
	p.ledge_assisted.connect(func(_h: float) -> void: events.append([Engine.get_physics_frames(), "ledge_assisted"]))
	p.thrown.connect(func(_by: Object, _sp: float) -> void: events.append([Engine.get_physics_frames(), "thrown"]))
	_track_last.clear()                           # a new attempt starts the hands afresh: that is a cut by design
	_track_steps.clear()
	await _ticks(20)
	events.clear()

## Physics ticks; the course's part of a tick (coins and pickups) as Game does it.
func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		if collect != null and p != null:
			collect.tick(p, ab, T)
		_watch()

## The pose drawn last frame against the one before it: the speed of each
## tracked point, and whether its step stands out from the steps either side.
func _watch() -> void:
	if _track == null or not _track.is_visible_in_tree():
		_track_last.clear()
		_track_steps.clear()
		return
	var now := []
	var to_camera := _track.transform * _track._model_rel
	for bone: String in TRACKED:
		now.append(to_camera * _track.skeleton.get_bone_global_pose(_track.skeleton.find_bone(bone)).origin)
	if _track_last.size() != now.size():
		_track_steps.clear()
	else:
		var steps := []
		for i in now.size():
			steps.append((now[i] as Vector3).distance_to(_track_last[i]))
			var speed := float(steps[i]) / T
			if speed > float(_pop.speed):
				_pop.speed = speed
				_pop.what = "%s, %s, tick %d, %s over %s" % [_track_what, TRACKED[i], Engine.get_physics_frames(), _track.current_clip(), _track.sustained]
		_track_steps.append([steps, "%s, tick %d, %s over %s" % [_track_what, Engine.get_physics_frames() - 1, _track.current_clip(), _track.sustained],
			_layers_text(_track) if _trace else ""])
		if _track_steps.size() > 3:
			_track_steps.pop_front()
		if _track_steps.size() == 3:
			for i in now.size():
				var jump := float(_track_steps[1][0][i]) - maxf(float(_track_steps[0][0][i]), float(_track_steps[2][0][i]))
				if jump > float(_pop.jump):
					_pop.jump = jump
					_pop.jump_what = "%s, %s" % [_track_steps[1][1], TRACKED[i]]
				if jump > 0.015 and _trace:
					print("TRACE lone step %.4f m (%.4f, %.4f, %.4f) %s %s | before: %s | at: %s | after: %s" % [jump, float(_track_steps[0][0][i]), float(_track_steps[1][0][i]),
						float(_track_steps[2][0][i]), TRACKED[i], _track_steps[1][1], _track_steps[0][2], _track_steps[1][2], _track_steps[2][2]])
	_track_last = now

func _layers_text(h: Hands) -> String:
	return "%s phase %.3f guard %s pos %s %s" % [h.state, h.stride_phase(), str(h.guard_shift), str(h.position.snappedf(0.0001)),
		str(h.layers().map(func(l: Array) -> Array: return [l[0], snappedf(float(l[1]), 0.001), snappedf(float(l[2]), 0.001)]))]

func _until(cond: Callable, limit: int) -> int:
	var n := 0
	while not cond.call() and n < limit:
		await _ticks(1)
		n += 1
	return n

func _tap(action: String, held := 2) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await _ticks(held)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)

## History entries (not state changes) from `since` on.
func _started(since: int) -> Array:
	var out := []
	for e: Dictionary in hands.history:
		if int(e.frame) >= since and String(e.cause) != "state":
			out.append(e)
	return out

func _clips_since(since: int) -> Array:
	return _started(since).filter(func(e: Dictionary) -> bool: return String(e.clip) != "").map(func(e: Dictionary) -> String: return String(e.clip))

func _layer_weight(clip: String) -> float:
	var w := 0.0
	for l: Array in hands.layers():
		if Hands.family(l[0]) == clip:
			w += float(l[2])
	return w

## The state's clips now, heaviest first.
func _mix() -> Array:
	var rows := hands.layers().filter(func(l: Array) -> bool: return int(l[4]) == Hands.SUSTAINED)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) > float(b[2]))
	var result := []
	for row: Array in rows:
		var move := Hands.family(row[0])
		if not result.has(move):
			result.append(move)
	return result

# --- Mount ---------------------------------------------------------------------------

func _same_set(actual: Array, expected: Array) -> bool:
	return actual.size() == expected.size() and expected.all(func(c: String) -> bool: return actual.has(c))

func _mount() -> void:
	var model := hands.model
	check.ok("model: the GLB scene is the hands' only model, at zero rotation and scale one", model.transform == Transform3D.IDENTITY and hands.get_child_count() == 1)
	check.ok("model: Runner/Skeleton3D, its Gloves and the AnimationPlayer", model.get_node_or_null("Runner/Skeleton3D") is Skeleton3D
		and model.get_node_or_null("Runner/Skeleton3D/Gloves") is MeshInstance3D and model.get_node_or_null("AnimationPlayer") is AnimationPlayer)
	check.ok("mount: the hands are a child of the player's camera", hands.get_parent() == lab.camera)
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/hands.json"))
	var flags := true
	var whole := true
	for clip: String in record.animations:
		var a := hands.anim_player.get_animation(clip)
		flags = flags and a.loop_mode == (Animation.LOOP_LINEAR if clip in record.loops else Animation.LOOP_NONE)
		whole = whole and absf(a.length * 30.0 - roundf(a.length * 30.0)) < 0.06 and a.length > 0.1
	check.ok("loop flags set from hands.json (loops: %s)" % str(record.loops), flags and _same_set(record.loops, loops))
	check.ok("the %d clips of the motion set, each a whole number of frames at 30 a second" % all_clips.size(), _same_set(record.animations, all_clips) and whole, str(record.animations))
	var even := true
	for clip: String in Moves.takes(Moves.STRIDES):
		even = even and roundi(hands.anim_player.get_animation(clip).length * 30.0) % 2 == 0
	check.ok("the stride loops have an even number of frames (two footsteps)", even)
	var g := hands.gloves
	var dressed := g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in g.mesh.get_surface_count():
		var m := g.get_active_material(s) as ShaderMaterial
		dressed = dressed and m != null and m.shader == Hands.SHADER
	check.ok("gloves: the hands shader on every surface, no shadow cast", dressed)
	settings.hand_sway = false
	for fov: float in FOVS:
		settings.fov = fov
		await _ticks(2)
		var want := -0.20 * (tan(deg_to_rad(fov * 0.5)) - 1.0)
		check.close("mount at %d degrees: y = -0.20 (tan(fov/2) - 1) (m)" % int(fov), hands.position.y, want, 0.0005)
		check.ok("mount at %d degrees: camera at that field of view, no rotation, no other offset" % int(fov),
			is_equal_approx(lab.camera.fov, fov) and hands.basis.is_equal_approx(Basis()) and absf(hands.position.x) < 1e-6 and absf(hands.position.z) < 1e-6)
	check.close("mount: the guide's 0.060 m rise at 70 degrees", Hands.mount_offset(70.0).y, 0.060, 0.0006)
	check.close("mount: the guide's 0.086 m drop at 110 degrees", Hands.mount_offset(110.0).y, -0.086, 0.0006)
	# The speed-driven field of view: full Flow kicks the camera's field of
	# view; the hands use the camera's angle of the same frame.
	settings.fov = 90.0
	p.flow = Player.FLOW_MAX
	await _ticks(60)
	var fov_now := lab.camera.fov
	check.at_least("speed field of view: the camera's kick is on (degrees)", fov_now - 90.0, 4.0)
	check.ok("speed field of view: the hands follow the camera's angle of the frame", is_equal_approx(hands.applied_fov, fov_now), "%.3f vs %.3f" % [hands.applied_fov, fov_now])
	check.close("speed field of view: mounted for it", hands.position.y, Hands.mount_offset(fov_now).y, 0.0005)
	p.flow = 0
	settings.hand_sway = true
	await _ticks(60)

## Every clip at frames 0, 3, 6, ... as mixed by Hands (guard and sway off)
## against the imported AnimationPlayer seeking the same time.
func _sampler_matches_player() -> void:
	var ref: Node3D = (load(Hands.MODEL) as PackedScene).instantiate()
	root.add_child(ref)
	var ap := ref.get_node("AnimationPlayer") as AnimationPlayer
	var sk := ref.get_node("Runner/Skeleton3D") as Skeleton3D
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var cam := Camera3D.new()
	root.add_child(cam)
	var solo := Hands.new()
	cam.add_child(solo)
	solo.guard_enabled = false
	var worst_pos := 0.0
	var worst_rot := 0.0
	for clip: String in all_clips:
		ap.play(clip, 0.0)
		ap.advance(0.0)
		var frames := roundi(solo.anim_player.get_animation(clip).length * 30.0)
		for f in range(0, frames + 1, 3):
			var t := float(f) / 30.0
			ap.seek(t, true, true)
			solo.preview(clip, t, 90.0)
			for b in sk.get_bone_count():
				if Hands.family(clip) in Moves.OVERLAYS and not String(sk.get_bone_name(b)).ends_with("_r"):
					continue                       # a right-arm clip is shown over idle
				worst_pos = maxf(worst_pos, sk.get_bone_pose_position(b).distance_to(solo.skeleton.get_bone_pose_position(b)))
				worst_rot = maxf(worst_rot, 1.0 - absf(sk.get_bone_pose_rotation(b).dot(solo.skeleton.get_bone_pose_rotation(b))))
	check.at_most("the mixed clips are the AnimationPlayer's: bone positions (m)", worst_pos, 0.0005)
	check.at_most("the mixed clips are the AnimationPlayer's: bone rotations (1 - |q.q|)", worst_rot, 0.00005)
	cam.free()
	ref.free()

# --- The run ---------------------------------------------------------------------------

## idle, jog, run and sprint by the speed over the surface and Flow.
func _gaits() -> void:
	_track = hands
	_track_what = "standing, running, stopping"
	await _spawn(Vector3(-20, 0, 60))
	check.ok("standing: idle alone", hands.state == Hands.LOCO and hands.sustained == "idle" and hands.current_clip() == "idle" and _mix() == ["idle"], str(hands.layers()))
	lab.hold("move_forward")
	var blended := false
	for i in 90:
		await _ticks(1)
		blended = blended or _mix().size() == 2
	check.ok("setting off: the gait passes through blends of two neighbours on its way up", blended)
	check.ok("running at the run speed (%.1f m/s): run" % p.surface_speed, hands.sustained == "run" and hands.current_clip() == "run" and _mix()[0] == "run", str(hands.layers()))
	check.close("the gait at the run speed, no Flow", hands.gait, 2.0, 0.05)
	lab.release("move_forward")
	await _ticks(90)
	check.ok("stopped: back to idle alone", hands.sustained == "idle" and _mix() == ["idle"], str(hands.layers()))
	# A stick held 40 % forward jogs; full Flow sprints.
	_track_what = "jogging"
	await _spawn(Vector3(-20, 0, 60))
	Input.action_press("move_forward", JOG_STICK)
	await _ticks(150)
	check.ok("a part-way stick, %.1f m/s: the jog (over nine tenths of the mix)" % p.surface_speed, absf(p.surface_speed - 5.0) < 0.3 and hands.sustained == "jog" and _mix()[0] == "jog" and _layer_weight("jog") > 0.95, "%s gait %.2f %s" % [hands.sustained, hands.gait, str(hands.layers())])
	lab.release("move_forward")
	await _ticks(60)
	_track_what = "sprinting at full Flow"
	await _spawn(Vector3(-20, 0, 60))
	lab.hold("move_forward")
	for i in 240:
		p.flow = Player.FLOW_MAX
		await _ticks(1)
	check.ok("full Flow at %.1f m/s: sprint alone" % p.surface_speed, p.surface_speed > 15.5 and hands.sustained == "sprint" and _mix() == ["sprint"], "%s gait %.2f %s" % [hands.sustained, hands.gait, str(_mix())])
	lab.release("move_forward")
	p.flow = 0
	await _ticks(90)

## The arms' place in the stride is the player's stride clock.
func _stride() -> void:
	for row: Array in [[JOG_STICK, 0, "jog"], [1.0, 0, "run"], [1.0, Player.FLOW_MAX, "sprint"]]:   # stick, Flow, the loop
		_track_what = "the stride at %s" % row[2]
		await _spawn(Vector3(-20, 0, 60))
		Input.action_press("move_forward", float(row[0]))
		for i in 150:
			p.flow = int(row[1])
			await _ticks(1)
		var steps := p.stride.steps
		var footfalls := 0
		var wrong_side := 0
		var worst_gap := 0.0
		var swings := 0
		var last_sign := 0
		var first_step_tick := -1
		var last_step_tick := -1
		var clock := fposmod(p.stride.phase * 0.5, 1.0)   # as the hands' last frame saw it (the player's tick runs before this one's signal)
		var r := hands.skeleton.find_bone("hand_r")
		var l := hands.skeleton.find_bone("hand_l")
		for i in 360:
			p.flow = int(row[1])
			await _ticks(1)
			# How far the right wrist is ahead of the left (the view looks along -z).
			var ahead := hands.skeleton.get_bone_global_pose(l).origin.z - hands.skeleton.get_bone_global_pose(r).origin.z
			var sign_now := 1 if ahead > 0.0 else -1
			if last_sign != 0 and sign_now != last_sign and first_step_tick >= 0:
				swings += 1
			last_sign = sign_now
			worst_gap = maxf(worst_gap, absf(wrapf(hands.stride_phase() - clock, -0.5, 0.5)))
			clock = fposmod(p.stride.phase * 0.5, 1.0)
			if p.stride.steps != steps:
				steps = p.stride.steps
				footfalls += 1
				if first_step_tick < 0:
					first_step_tick = i
					swings = 0
				last_step_tick = i
				# An even footfall is the left foot: the right hand is forward. An odd one is the mirror.
				if (steps % 2 == 0) != (ahead > 0.0):
					wrong_side += 1
		var speed := p.surface_speed
		check.ok("%s at %.1f m/s: the stride loop shown is %s" % [row[2], speed, row[2]], hands.sustained == String(row[2]), "%s gait %.2f" % [hands.sustained, hands.gait])
		check.at_most("%s: the arms' place in the stride is the stride clock's (share of a stride apart)" % row[2], worst_gap, 0.005)
		check.ok("%s: at every footfall the opposite hand is the one forward (%d footfalls)" % [row[2], footfalls], footfalls >= 6 and wrong_side == 0, "%d wrong" % wrong_side)
		check.ok("%s: one swing per stride: the hands change places once between two footfalls (%d times over %d footfalls)" % [row[2], swings, footfalls],
			absi(swings - (footfalls - 1)) <= 1, "%d vs %d" % [swings, footfalls - 1])
		var per_step := float(last_step_tick - first_step_tick) * T / maxf(float(footfalls - 1), 1.0)
		check.close("%s: footfalls come at the sound bible's interval for the speed (s)" % row[2], per_step, Stride.interval(speed), 0.012)
		var loop := hands.layers().filter(func(e: Array) -> bool: return Hands.family(e[0]) == String(row[2]))
		if not loop.is_empty():
			var length := hands.anim_player.get_animation(String(row[2])).length
			check.close("%s: the loop turns once per two footsteps" % row[2], float(loop[0][3]), length / (2.0 * Stride.interval(speed)), 0.02)
		lab.release("move_forward")
		p.flow = 0
		await _ticks(60)
	check.ok("the footstep sound's interval is the stride clock's", is_equal_approx(GameSounds.step_interval(7.3), Stride.interval(7.3)) and GameSounds.STEP_POINTS == Stride.STEP_POINTS)
	# A hop in mid-stride: the clock restarts at the landing (a footfall); the arms catch up without a jump.
	_track_what = "a hop in mid-stride"
	await _spawn(Vector3(-20, 0, 60))
	lab.hold("move_forward")
	await _ticks(100)
	await _tap("jump")
	await _until(func() -> bool: return p.on_ground, 300)
	await _ticks(90)
	var seen := fposmod(p.stride.phase * 0.5, 1.0)
	await _ticks(1)
	check.at_most("after a landing the arms are back on the stride clock within 0.75 s (share of a stride apart)",
		absf(wrapf(hands.stride_phase() - seen, -0.5, 0.5)), 0.005)
	lab.release("move_forward")
	await _ticks(60)

# --- Events -----------------------------------------------------------------------------

func _jump_fall_land() -> void:
	_track_what = "a standing jump"
	await _spawn(Vector3(-20, 0, 60))
	var since := Engine.get_physics_frames()
	await _tap("jump")
	check.ok("jump: jumped(\"jump\") plays jump on its tick", _started(since).size() == 1 and _started(since)[0].clip == "jump"
		and int(_started(since)[0].frame) == int(events[0][0]), str(_started(since)))
	await _ticks(2)
	check.ok("jump: the state is the air at once", hands.state == Hands.AIR and hands.current_clip() == "jump", "%s %s" % [hands.state, hands.current_clip()])
	await _until(func() -> bool: return hands.gesture() == "", 120)
	check.ok("jump: the hands are in the air's clips after the take-off", not p.on_ground and hands.state == Hands.AIR and hands.current_clip() in Hands.AIR_CLIPS, "%s %s" % [hands.current_clip(), p.on_ground])
	await _until(func() -> bool: return p.on_ground, 200)
	var landed: Array = events.filter(func(e: Array) -> bool: return e[1] == "landed")
	var land: Array = _started(since).filter(func(e: Dictionary) -> bool: return e.clip == "land")
	check.ok("land: landed plays land on its tick", landed.size() == 1 and land.size() == 1 and int(land[0].frame) == int(landed[0][0]), str(_started(since)))
	if land.size() == 1:
		var fs := float(landed[0][2])
		check.close("land: sized by the fall speed (%.1f m/s)" % fs, float(land[0].weight),
			lerpf(Hands.LAND_MIN_WEIGHT, 1.0, clampf((fs - Hands.LAND_MIN_SPEED) / (Hands.LAND_FULL_SPEED - Hands.LAND_MIN_SPEED), 0.0, 1.0)), 0.001)
	await _ticks(3)
	var added := hands.layers().filter(func(l: Array) -> bool: return Hands.family(l[0]) == "land")
	check.ok("land: it is added to the state's clips, not played over them", added.size() == 1 and int(added[0][4]) == Hands.ADDITIVE and hands.state == Hands.LOCO, str(hands.layers()))
	await _ticks(70)
	check.ok("land: back to idle with nothing held", hands.current_clip() == "idle" and hands.gesture() == "" and _mix() == ["idle"], str(hands.layers()))
	# Running: the same jump hands back to the run.
	_track_what = "a running jump"
	lab.hold("move_forward")
	await _ticks(60)
	await _tap("jump")
	await _until(func() -> bool: return p.on_ground, 240)
	await _ticks(70)
	check.ok("land while running: back to the run", hands.current_clip() == "run" and hands.gesture() == "", hands.current_clip())
	lab.release("move_forward")
	await _ticks(60)

## air, reach and fall by how the leap goes.
func _air_mix() -> void:
	# A long, fast leap: thrown up and forward at the run speed.
	_track_what = "a long leap"
	await _spawn(Vector3(-20, 30, 60), Vector3(0, 9, -12.5))
	lab.hold("move_forward")
	var seen := {}
	var order := []
	for i in 400:
		await _ticks(1)
		if p.on_ground:
			break
		var top := String(_mix()[0])
		if not seen.has(top):
			seen[top] = true
			order.append(top)
	lab.release("move_forward")
	check.ok("a long, fast leap shows air, then reach, then fall", order == ["air", "reach", "fall"], str(order))
	await _ticks(60)
	# A standing drop: no reach without speed.
	_track_what = "a standing drop"
	await _spawn(Vector3(-20, 12, 60))
	seen.clear()
	for i in 400:
		await _ticks(1)
		if p.on_ground:
			break
		seen[String(_mix()[0])] = true
	check.ok("a standing drop shows air, then fall, and never reach", seen.has("air") and seen.has("fall") and not seen.has("reach"), str(seen.keys()))
	await _ticks(60)

func _double_jump_and_interrupts() -> void:
	_track_what = "a double jump"
	await _spawn(Vector3(-20, 0, 60))
	var since := Engine.get_physics_frames()
	await _tap("jump")
	await _ticks(20)
	await _tap("jump")
	check.ok("double jump: jumped(\"double\") plays double_jump", _clips_since(since) == ["jump", "double_jump"], str(_clips_since(since)))
	await _ticks(12)
	check.ok("double jump: it took over from the jump (the jump is gone once it is in)",
		hands.gesture() == "double_jump" and _layer_weight("jump") == 0.0, str(hands.layers()))
	await _until(func() -> bool: return p.on_ground, 300)
	await _ticks(3)
	_track_what = "a jump right after a landing"
	since = Engine.get_physics_frames()
	await _tap("jump")
	check.ok("a jump right after a landing takes over from the land", _clips_since(since) == ["jump"] and hands.gesture() == "jump", str(_clips_since(since)))
	await _until(func() -> bool: return p.on_ground, 300)
	await _ticks(60)

func _slide() -> void:
	_track_what = "a slide"
	await _spawn(Vector3(-20, 0, 60))
	lab.hold("move_forward")
	await _ticks(60)
	var since := Engine.get_physics_frames()
	lab.hold("slide")
	await _until(func() -> bool: return p.sliding, 10)
	await _ticks(1)
	check.ok("slide: slide_started plays slide_in and the state is the slide", _clips_since(since) == ["slide_in"] and hands.state == Hands.SLIDE and hands.sustained == "slide", "%s %s" % [str(_clips_since(since)), hands.state])
	var held := true
	for i in 40:
		await _ticks(1)
		held = held and (not p.sliding or hands.state == Hands.SLIDE)
	check.ok("slide: held while sliding, slide alone once slide_in is over", held and hands.current_clip() == "slide" and _mix() == ["slide"], str(hands.layers()))
	_track_what = "a jump out of a slide"
	await _tap("jump")
	check.ok("slide: a jump out of it plays slide_jump", _clips_since(since).has("slide_jump") and events.any(func(e: Array) -> bool: return e[1] == "jumped" and e[2] == "slide"), str(_clips_since(since)))
	lab.release("slide")
	await _until(func() -> bool: return p.on_ground, 200)
	await _ticks(70)
	check.ok("slide: let go, back to the stride (with Flow)", hands.current_clip() in Moves.RUNS, hands.current_clip())
	lab.release("move_forward")
	await _ticks(40)

func _wall_kick() -> void:
	# The wall on the right, then the one on the left, then one straight ahead.
	for row: Array in [[1.5 - Player.RADIUS - 0.03, 0.0, "wall_kick_r", "on the right"], [-1.5 + Player.RADIUS + 0.03, 0.0, "wall_kick_l", "on the left"],
			[1.5 - Player.RADIUS - 0.03, -PI * 0.5, "wall_kick_f", "ahead"]]:
		_track_what = "a wall kick, the wall " + String(row[3])
		await _spawn(Vector3(float(row[0]), 0, 0))
		if float(row[1]) != 0.0:
			lab.look(float(row[1]))
			await _ticks(4)
		var since := Engine.get_physics_frames()
		if String(row[2]) != "wall_kick_f":
			lab.hold("move_forward")
			await _ticks(60)
			since = Engine.get_physics_frames()
		await _tap("jump")
		await _ticks(12)
		await _tap("jump")
		check.ok("wall kick: a wall %s plays %s" % [row[3], row[2]], _clips_since(since) == ["jump", String(row[2])], str(_clips_since(since)))
		lab.release("move_forward")
		await _until(func() -> bool: return p.on_ground, 300)
		await _ticks(40)

func _ledge() -> void:
	_track_what = "a ledge"
	await _spawn(Vector3(-10, 0, 0))
	var since := Engine.get_physics_frames()
	lab.hold("move_forward")
	var first := -1.0
	var whole := -1
	var reach_from := -1              # the tick the catch pose began to show, before the lift
	var held := true                  # ...and it stayed on its first frame until the lift
	var at_lift := 0.0                # its weight as the lift began
	for i in 200:
		await _ticks(1)
		var lifted := events.any(func(e: Array) -> bool: return e[1] == "ledge_assisted")
		if not lifted and _layer_weight("ledge_assist") > 0.0:
			if reach_from < 0:
				reach_from = Engine.get_physics_frames()
			at_lift = _layer_weight("ledge_assist")
			for l: Array in hands.layers():
				if Hands.family(l[0]) == "ledge_assist" and float(l[1]) != 0.0:
					held = false
		if _clips_since(since).has("ledge_assist"):
			if first == -1.0:
				first = -2.0                                # started in this tick: its first drawn frame is the next
			elif first == -2.0:
				first = _layer_weight("ledge_assist")
			if whole < 0 and _layer_weight("ledge_assist") >= 0.999:
				whole = Engine.get_physics_frames()
		if p.global_position.z < -13.0:
			break
	var clips := _clips_since(since)
	var lands := events.filter(func(e: Array) -> bool: return e[1] == "landed" and float(e[2]) >= Hands.LAND_MIN_SPEED).size()
	check.ok("ledge: ledge_assisted plays ledge_assist (then land for the step on top, if hard enough)", not clips.is_empty() and clips[0] == "ledge_assist"
		and clips.count("ledge_assist") == 1 and clips.filter(func(c: String) -> bool: return c.begins_with("land")).size() == lands and clips.size() == 1 + lands, str(clips))
	var at := int(events.filter(func(e: Array) -> bool: return e[1] == "ledge_assisted")[0][0]) if events.any(func(e: Array) -> bool: return e[1] == "ledge_assisted") else 0
	check.ok("ledge: the catch is whole within 0.06 s of the lift, while the lift lasts", first > 0.0 and whole > 0 and float(whole - at) * T <= 0.06 + 2.0 * T,
		"first %.2f, whole after %d ticks" % [first, whole - at])
	check.ok("ledge: the hands reach for the lip before the lift (the catch pose, held on its first frame, at least 0.08 s ahead and mostly in by the lift)",
		reach_from > 0 and float(at - reach_from) * T >= 0.08 and held and at_lift >= 0.5, "from %d ticks before, held %s, weight %.2f at the lift" % [at - reach_from, held, at_lift])
	await _ticks(60)
	check.ok("ledge: back to the run on top", hands.current_clip() == "run" and p.on_ground, hands.current_clip())
	lab.release("move_forward")
	await _ticks(40)
	# A ledge run at and then not taken: the reach goes back, nothing plays.
	_track_what = "a ledge approached, then left"
	await _spawn(Vector3(-10, 0, 0))
	since = Engine.get_physics_frames()
	lab.hold("move_forward")
	var reached := false
	for i in 200:
		await _ticks(1)
		if _layer_weight("ledge_assist") > 0.3:
			reached = true
			break
	lab.release("move_forward")
	lab.hold("move_back")
	await _ticks(50)
	lab.release("move_back")
	await _ticks(30)
	check.ok("ledge: a ledge run at and not taken shows the reach, then lets the hands go (no clip started, none left)",
		reached and _clips_since(since).is_empty() and _layer_weight("ledge_assist") == 0.0 and hands.gesture() == "",
		"reached %s, clips %s, weight %.2f" % [reached, str(_clips_since(since)), _layer_weight("ledge_assist")])

func _air_dash() -> void:
	_track_what = "an air dash"
	await _spawn(Vector3(-20, 0, 60))
	var since := Engine.get_physics_frames()
	await _tap("jump")
	await _ticks(10)
	await _tap("ability")
	check.ok("air dash: Abilities.used(\"ability\", \"air_dash\") plays air_dash", _clips_since(since) == ["jump", "air_dash"] and ab.uses.get("air_dash", 0) == 1, str(_clips_since(since)))
	await _until(func() -> bool: return hands.gesture() == "", 120)
	check.ok("air dash: the hands are back in the air's clips while still in the air", not p.on_ground and hands.current_clip() in Hands.AIR_CLIPS, hands.current_clip())
	await _until(func() -> bool: return p.on_ground, 300)
	await _ticks(30)
	# Every power's gesture: what Abilities.used says, by the table.
	_track_what = "every power's gesture"
	var wrong := []
	for id: String in Moves.POWERS:
		since = Engine.get_physics_frames()
		ab.used.emit("test", id)
		await _ticks(2)
		var got := _clips_since(since)
		if got != [id]:
			wrong.append("%s: %s" % [id, str(got)])
		var kind := -1
		for l: Array in hands.layers():
			if Hands.family(l[0]) == id and int(l[4]) != Hands.SUSTAINED:
				kind = int(l[4])
		var want := Hands.OVERLAY if id in Moves.OVERLAYS else Hands.ONE_SHOT
		if kind != want:
			wrong.append("%s: kind %d" % [id, kind])
		await _ticks(50)
	check.ok("every power, tool and pickup use plays its gesture (the signal emitted by the test): %s" % str(Moves.POWERS), wrong.is_empty(), str(wrong))
	await _ticks(30)

func _pickups() -> void:
	_track_what = "a pickup while running"
	collect = Collectibles.new()
	lab.add_child(collect)
	collect.add_pickup("nitro_1", "nitro", Vector3(10, 1.0, 70))
	collect.add_pickup("nitro_2", "nitro", Vector3(10, 1.0, -30))
	collect.restart(true)
	await _spawn(Vector3(10, 0, 80))
	var since := Engine.get_physics_frames()
	lab.hold("move_forward")
	await _until(func() -> bool: return ab.pickup != "", 300)
	await _ticks(3)
	check.ok("pickup: Abilities.pickup_taken plays pickup, over the run", _clips_since(since) == ["pickup"] and hands.current_clip() == "pickup" and hands.state == Hands.LOCO, str(_clips_since(since)))
	var overlay := hands.layers().filter(func(l: Array) -> bool: return Hands.family(l[0]) == "pickup")
	check.ok("pickup: on the right arm alone, the stride going on under it", not overlay.is_empty() and int(overlay[-1][4]) == Hands.OVERLAY and Hands.family(hands.layers()[0][0]) in Moves.STRIDES, str(hands.layers()))
	ab.pickup = ""                                # use the slot up, so the next pickup is taken
	# Coins are a level's (LevelCoins); each one taken is the ability system's
	# "coin.take" event, which is what the hands listen to.
	_track_what = "a coin streak"
	for i in 3:
		ab.sound.emit("coin.take")
		await _ticks(20)
	await _ticks(1)
	var streak := _started(since).filter(func(e: Dictionary) -> bool: return e.cause == "coin_streak")
	check.ok("coin streak: three coins within a second pump once", streak.size() == 1 and streak[0].clip == "streak", str(_started(since)))
	await _ticks(240)
	ab.sound.emit("coin.take")
	await _ticks(2)
	check.ok("a single coin flicks the fingers", _clips_since(since).back() == "coin")
	_track_what = "a jump during a pickup"
	var at := Engine.get_physics_frames()
	await _until(func() -> bool: return ab.pickup != "", 800)
	await _ticks(4)
	await _tap("jump")
	await _ticks(1)
	check.ok("pickup: a jump takes over from it", _clips_since(at) == ["pickup", "jump"] and hands.gesture() == "jump", str(_clips_since(at)))
	lab.release("move_forward")
	await _until(func() -> bool: return p.on_ground, 300)
	collect.queue_free()
	collect = null
	ab.pickup = ""
	await _ticks(30)

func _thrown() -> void:
	_track_what = "a throw"
	await _spawn(Vector3(-20, 0, 60))
	var since := Engine.get_physics_frames()
	var block := lab.sled(Vector3(-28, 3.2, 60), Vector3(2, 3, 6), Vector3(12, 0, 0), 6000.0)
	await _until(func() -> bool: return events.any(func(e: Array) -> bool: return e[1] == "thrown"), 200)
	await _ticks(1)
	check.ok("thrown: a block hitting the runner plays thrown", _clips_since(since) == ["thrown"], str(_clips_since(since)))
	await _until(func() -> bool: return p.on_ground and hands.gesture() == "", 300)
	block.queue_free()
	await _ticks(30)

## The game's `finished` is heard from the camera's parent. The lab is not a
## Game, so the test says it.
func _finish() -> void:
	_track_what = "the finish"
	await _spawn(Vector3(-20, 0, 60))
	lab.hold("move_forward")
	await _ticks(60)
	var since := Engine.get_physics_frames()
	hands._on_finished(12.0, INF)
	await _ticks(8)
	check.ok("finish: the game's finished plays finish1 on an unscored run", _clips_since(since) == ["finish1"] and hands.current_clip() == "finish1" and hands.state == Hands.LOCO, str(_clips_since(since)))
	lab.release("move_forward")
	await _until(func() -> bool: return hands.gesture() == "", 400)
	await _ticks(30)
	check.ok("finish: and hands back to idle", hands.current_clip() == "idle", hands.current_clip())

func _look_sway() -> void:
	_track_what = "a look turn"
	await _spawn(Vector3(-20, 0, 60))
	var ev := InputEventMouseMotion.new()
	ev.screen_relative = Vector2(120, 0)
	ev.relative = ev.screen_relative
	Input.parse_input_event(ev)
	await _ticks(3)
	var turned := hands.basis.get_euler()
	check.ok("look sway: a turn to the right leaves the hands trailing left", turned.y > 0.005, str(turned))
	await _ticks(90)
	check.at_most("look sway: and they settle back (rad)", hands.basis.get_euler().length(), 0.002)

	# A sudden look followed by an extended hitch. Advance the visual
	# spring directly, independently of the host's actual frame rate.
	hands._last_yaw += 0.6
	var bounded := true
	for i in 90:
		hands._update_life(0.25 if i == 0 else 1.0 / 15.0)
		bounded = bounded and hands._lag.is_finite() and hands._lag.length() <= Hands.LAG_MAX + 0.00001
	check.ok("a hitch and sustained low frame rate keep the hands in view and settle", bounded and hands._lag.length() < 0.001)

## A storm of input: keys pressed and let go at random moments for a minute of
## game time (a fixed seed). Whatever it leads to, nothing snaps. Automated.
func _storm() -> void:
	_track_what = "the input storm"
	await _spawn(Vector3(-20, 0, 60))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261207
	var held := {}
	var started := hands.history.size()
	var jump_up := -1                             # the tick a tapped jump is let go
	for i in 7200:
		if rng.randf() < 0.03:
			var action: String = ["move_forward", "move_forward", "slide", "ability", "move_left", "move_right"][rng.randi_range(0, 5)]
			var ev := InputEventAction.new()          # through the event path, as a key is
			ev.action = action
			ev.pressed = not held.has(action)
			Input.parse_input_event(ev)
			if held.has(action):
				held.erase(action)
			else:
				held[action] = true
		# Jumps are taps: three ticks down, at any moment (on a roof, in the air, in a slide, in a dash).
		if jump_up < 0 and rng.randf() < 0.012:
			var down := InputEventAction.new()
			down.action = "jump"
			down.pressed = true
			Input.parse_input_event(down)
			jump_up = i + 3
		elif i == jump_up:
			var let_go := InputEventAction.new()
			let_go.action = "jump"
			let_go.pressed = false
			Input.parse_input_event(let_go)
			jump_up = -1
		if i % 720 == 360:
			ab.pickup_taken.emit("nitro")
		if rng.randf() < 0.002:
			ab.sound.emit("coin.take")
			ab.sound.emit("coin.take")
			ab.sound.emit("coin.take")
		if rng.randf() < 0.001:
			p.throw(Vector3(rng.randf_range(-4.0, 4.0), 3.0, rng.randf_range(-4.0, 4.0)), null)
		# Keep it on the floor's long axis: turn round near its ends.
		if p.global_position.z < -600.0 or p.global_position.z > 60.0 or absf(p.global_position.x + 15.0) > 12.0 or not p.alive:
			for a: String in held:
				var up := InputEventAction.new()
				up.action = a
				up.pressed = false
				Input.parse_input_event(up)
			held.clear()
			await _spawn(Vector3(-20, 0, 40))
		_track_what = "the input storm (%s)" % str(held.keys())
		await _ticks(1)
	for a: String in held:
		var up := InputEventAction.new()
		up.action = a
		up.pressed = false
		Input.parse_input_event(up)
	lab.release_all()
	var kinds := {}
	for k in range(started, hands.history.size()):
		var e: Dictionary = hands.history[k]
		if String(e.clip) != "" and String(e.cause) != "state":
			kinds[String(e.clip)] = int(kinds.get(String(e.clip), 0)) + 1
	check.ok("input storm (automated, seeded): it reached take-offs, double jumps, landings, slides, dashes, throws and pickups",
		["jump", "double_jump", "land", "slide_in", "air_dash", "thrown", "pickup", "coin", "streak"].all(func(c: String) -> bool: return kinds.has(c)), str(kinds))
	check.fact("storm_clips", kinds)
	await _until(func() -> bool: return p.on_ground, 400)
	await _ticks(60)

func _settings_switches() -> void:
	await _spawn(Vector3(-20, 0, 60))
	lab.hold("move_forward")
	var moved := 0.0
	for i in 60:
		await _ticks(1)
		moved = maxf(moved, (hands.position - Hands.mount_offset(lab.camera.fov)).length())
	check.at_least("hand sway on: setting off, the lean moves the hands off the mount (m)", moved, 0.003)
	check.at_most("hand sway on: and it is a small layer (m)", moved, Hands.ACCEL_PUSH_MAX * 1.1 + Hands.SUPPORT_MAX)
	# No bob: at a steady run the two hands' mount does not move with the footsteps.
	await _ticks(120)
	var steady := 0.0
	var steps := p.stride.steps
	for i in 120:
		await _ticks(1)
		steady = maxf(steady, (hands.position - Hands.mount_offset(lab.camera.fov)).length())
	check.ok("no bob: over %d footsteps of a steady run the hands' mount stays put (%.4f m)" % [p.stride.steps - steps, steady], p.stride.steps - steps >= 2 and steady < 0.0015)
	settings.hand_sway = false
	var off := 0.0
	for i in 40:
		await _ticks(1)
		off = maxf(off, (hands.position - Hands.mount_offset(lab.camera.fov)).length() + (hands.basis.get_euler()).length())
	check.at_most("hand sway off: the hands stay on the mount", off, 0.000001)
	var seen := fposmod(p.stride.phase * 0.5, 1.0)
	await _ticks(1)
	check.ok("hand sway off: the clips still play (the run, on the stride clock)", hands.current_clip() == "run" and absf(wrapf(hands.stride_phase() - seen, -0.5, 0.5)) < 0.005, "%s %.4f %.4f" % [hands.current_clip(), hands.stride_phase(), seen])
	settings.hand_sway = true
	settings.hands = false
	await _ticks(2)
	check.ok("hands off: hidden", not hands.visible and not hands.is_visible_in_tree())
	var since := Engine.get_physics_frames()
	await _tap("jump")
	await _ticks(2)
	check.ok("hands off: nothing is mixed or started", _clips_since(since).is_empty())
	settings.hands = true
	await _ticks(2)
	check.ok("hands on: shown again", hands.is_visible_in_tree())
	lab.release("move_forward")
	await _until(func() -> bool: return p.on_ground, 300)
	# Saved with the other settings.
	var file := "user://hands_test_saved.cfg"
	var a := GameSettings.new()
	check.ok("settings: hands and hand sway on by default", a.hands and a.hand_sway)
	a.set_value("hands", false)
	a.set_value("hand_sway", false)
	a.save_to(file)
	var b := GameSettings.new()
	b.load_from(file)
	check.ok("settings: hands and hand sway are saved and loaded", not b.hands and not b.hand_sway)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func _kill_switch() -> void:
	_track = hands
	_track_what = "the kill switch held and released"
	await _spawn(Vector3(-20, 0, 60))
	hands.set_kill_switch_held(true)
	await _ticks(40)
	var socket := hands.case_socket
	check.ok("kill switch: held, kill_switch_hold plays alone", hands.current_clip() == "kill_switch_hold" and hands.state == Hands.CASE and _mix() == ["kill_switch_hold"], str(hands.layers()))
	check.ok("kill switch: the case hangs from the attach_r socket", socket != null and socket.visible and socket.bone_name == &"attach_r" and socket.get_child_count() == 1)
	var since := Engine.get_physics_frames()
	await _tap("jump")
	check.ok("kill switch: nothing else plays while it is held", _clips_since(since).is_empty() and hands.current_clip() == "kill_switch_hold")
	await _until(func() -> bool: return p.on_ground, 300)
	hands.set_kill_switch_held(false)
	await _ticks(40)
	check.ok("kill switch: released, back to idle and the case is gone", hands.current_clip() == "idle" and not socket.visible)

func _death() -> void:
	_track = hands
	_track_what = "death"
	await _spawn(Vector3(-20, 0, 60))
	lab.hold("move_forward")
	await _ticks(60)
	var since := Engine.get_physics_frames()
	p.die("road", true)
	await _ticks(3)
	check.ok("death: died plays death, and the state is dead", _clips_since(since) == ["death"] and hands.state == Hands.DEAD, "%s %s" % [str(_clips_since(since)), hands.state])
	var at := Engine.get_physics_frames()
	await _tap("jump")
	p.thrown.emit(null, 9.0)
	await _ticks(2)
	check.ok("death: nothing starts on a dead runner", _clips_since(at).is_empty(), str(_started(at)))
	await _ticks(120)
	check.ok("death: the clip is held on its last frame", _mix() == ["death"] and is_equal_approx(float(hands.layers()[0][1]), hands.anim_player.get_animation("death").length), str(hands.layers()))
	check.at_most("death: the hands sink out of the view (m)", hands.procedural.y, -0.4)
	check.ok("death: no part of a hand is left in the view", _all_below_view(), "")
	_watch()
	_track = null
	lab.release_all()
	await _spawn(Vector3(-20, 0, 60))
	await _ticks(2)
	check.close("a new attempt: the hands are back", hands.procedural.y, 0.0, 0.02)
	check.ok("a new attempt: idle, nothing held", hands.state == Hands.LOCO and hands.current_clip() == "idle" and hands.gesture() == "")

## Is every hull point of the outline below the bottom of the view?
func _all_below_view() -> bool:
	for hull: PackedVector2Array in hands.screen_outline():
		for q: Vector2 in hull:
			if q.y < 1.0:
				return false
	return true

# --- Screen region ------------------------------------------------------------------------

## A dash plays under each trick. Check the actual hand bones, including
## the fingers, at key beats and guard every skinned vertex at every tick.
func _air_moves() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var before: int = _worst.count
	for move: String in LevelScore.MOVES:
		var h := Hands.install(cam)
		h._on_jumped("jump")
		h.perform(move)
		_track = h
		_track_what = move
		var rig := h.skeleton
		var right := rig.find_bone("hand_r")
		var left := rig.find_bone("hand_l")
		var r: Array[Transform3D] = []
		var l: Array[Transform3D] = []
		for tick in 96:
			if tick == 20:
				h._on_used("ability", "air_dash")
			h._physics_process(T)
			h._process(T)
			for fov: float in FOVS:
				h.apply(fov)
				_region(h, cam, fov, "%s tick %d at %d degrees" % [move, tick, int(fov)])
			h.apply(90.0)
			_watch()
			r.append(rig.get_bone_global_pose(right))
			l.append(rig.get_bone_global_pose(left))
			if move == "punch" and tick in [23, 35, 47]:
				var curled := true
				for digit: String in ["index", "middle", "ring", "pinky"]:
					var id := rig.find_bone(digit + "_2_r")
					var bend := rig.get_bone_pose_rotation(id).angle_to(rig.get_bone_rest(id).basis.get_rotation_quaternion())
					curled = curled and bend > deg_to_rad(65)
				var thumb := r[tick].affine_inverse() * rig.get_bone_global_pose(rig.find_bone("thumb_3_r"))
				check.ok("punch fist closed and thumb across fingers at tick %d" % tick, curled and thumb.basis.y.x > 0.8)
		match move:
			"punch":
				check.ok("punch pulls back, turns over, extends and recoils", r[23].origin.z - r[35].origin.z > 0.16 and
					r[23].basis.z.dot(r[35].basis.z) < 0.5 and r[63].origin.z - r[35].origin.z > 0.14)
			"spin":
				check.ok("spin orbits in opposite phases", l[23].origin.y > r[23].origin.y + 0.18 and
					r[55].origin.y > l[55].origin.y + 0.18 and r[39].origin.x > r[11].origin.x + 0.1)
			"tuck":
				check.ok("tuck crosses at staggered depths and unfolds", r[39].origin.x < 0 and l[39].origin.x > 0 and
					r[39].origin.z - l[39].origin.z > 0.08 and r[71].origin.x > 0.22)
			"wave":
				check.ok("wave rocks the raised left hand twice", l[23].basis.y.x < -0.2 and l[35].basis.y.x > 0.4 and
					l[47].basis.y.x < -0.2 and l[59].basis.y.x > 0.4 and l[35].origin.y > -0.1)
		check.ok(move + " releases into the underlying pose", h._air_move == "")
		h.perform(move)
		for tick in 100:
			if tick == roundi(LevelTricks.BEAT / T):
				h.perform(move)
			h._physics_process(T)
			h._process(T)
			for fov: float in FOVS:
				h.apply(fov)
				_region(h, cam, fov, "repeat %s tick %d at %d degrees" % [move, tick, int(fov)])
			h.apply(90.0)
			_watch()
		_track = null
		_watch()
		h.free()
	check.ok("air tricks stay out of the crosshair box", _worst.count == before, str(_worst.first))
	check.ok("no wrist or fingertip pops during tricks", _pop.speed <= POP_SPEED and _pop.jump <= POP_JUMP, str(_pop))
	cam.free()

## Every clip, every 1/30 s, at 70, 90 and 110 degrees, posed alone.
func _clip_sweep() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var solo := Hands.new()
	cam.add_child(solo)
	var before: int = _worst.count
	var n := 0
	var outer_ok := true
	for clip: String in all_clips:
		var frames := roundi(solo.anim_player.get_animation(clip).length * 30.0)
		for f in frames + 1:
			for fov: float in FOVS:
				solo.preview(clip, float(f) / 30.0, fov)
				_region(solo, cam, fov, "%s frame %d at %d degrees" % [clip, f, int(fov)], true)
				n += 1
	check.ok("as drawn: every clip at 30 fps, at 70, 90 and 110 degrees (%d poses): no vertex of the hands is inside the HUD's crosshair box" % n, _worst.count == before, String(_worst.first))
	# As authored: with the guard off, nothing is inside the HUD's crosshair box.
	solo.guard_enabled = false
	var inside := []
	var poses := 0
	for clip: String in all_clips:
		var frames := roundi(solo.anim_player.get_animation(clip).length * 30.0)
		for f in frames + 1:
			var hit := {}
			for fov: float in FOVS:
				solo.preview(clip, float(f) / 30.0, fov)
				poses += 1
				if _intrusion(solo, cam, fov, false) >= 0:
					hit[fov] = true
			if not hit.is_empty() and not (clip in RAW_EXCEPT) and inside.size() < 6:
				inside.append("%s frame %d at %s degrees" % [clip, f, str(hit.keys())])
			if not hit.is_empty() and clip in RAW_EXCEPT:
				check.fact("raw_exception_" + clip, true)
	check.ok("as authored (the guard off): no clip puts a vertex inside the HUD's crosshair box at 70, 90 or 110 degrees (%d poses; %s excepted)" % [poses, str(RAW_EXCEPT)], inside.is_empty(), str(inside))
	cam.free()

## Count a pose with a vertex inside the crosshair box.
func _region(h: Hands, cam: Camera3D, fov: float, what: String, _unused := false) -> void:
	_checks += 1
	var inside := _intrusion(h, cam, fov, true)
	if inside >= 0:
		_worst.count += 1
		if String(_worst.first) == "":
			_worst.first = "%s hand: %s" % ["left" if inside == 0 else "right", what]

## Test both the authors' raw aim box and the wider in-game column that
## protects the roof marker and both double-jump wings at maximum UI scale.
func _intrusion(h: Hands, cam: Camera3D, fov: float, drawn: bool) -> int:
	var t := tan(deg_to_rad(fov * 0.5))
	var skel := cam.global_transform.affine_inverse() * h.skeleton.global_transform
	var m: Array[Transform3D] = []
	m.resize(_bind_bone.size())
	for i in _bind_bone.size():
		m[i] = skel * h.skeleton.get_bone_global_pose(_bind_bone[i]) * _bind_pose[i]
	# The crosshair box as four planes through the eye (camera space, the
	# view along -z): inside is n.p > 0 for all four.
	var extra := (HudLayout.CUE.x + HudLayout.CUE_GAP) * HudLayout.SCALE_MAX / HudLayout.REF_HEIGHT
	var half := 2.0 * (HudLayout.CENTRE_HALF_WIDTH + (extra if drawn else 0.0)) * t
	var top := 0.0 if drawn else HudLayout.CENTRE_TOP
	var bottom := HudLayout.HANDS_TOP if drawn else HudLayout.CENTRE_BOTTOM
	var planes: Array[Vector3] = [Vector3(1, 0, -half), Vector3(-1, 0, -half),
		Vector3(0, -1, -(1.0 - 2.0 * top) * t), Vector3(0, 1, (1.0 - 2.0 * bottom) * t)]
	return _inside(m, planes)

## The side (0 left, 1 right) of a vertex inside all the planes, or -1.
## Clusters whose bounding spheres are wholly outside one plane are skipped.
func _inside(m: Array[Transform3D], planes: Array[Vector3]) -> int:
	for c: Dictionary in _clusters:
		var maybe := true
		for n: Vector3 in planes:
			var some := false
			for b: int in c.binds:
				if n.dot(m[b] * (c.centre as Vector3)) + float(c.radius) * n.length() > 0.0:
					some = true
					break
			if not some:
				maybe = false
				break
		if not maybe:
			continue
		for v: int in c.verts:
			var q := _skin(v, m)
			if q.z < -0.01 and planes.all(func(n: Vector3) -> bool: return n.dot(q) > 0.0):
				return int(c.side)
	return -1

func _skin(v: int, m: Array[Transform3D]) -> Vector3:
	var binds: PackedInt32Array = _vbinds[v]
	var weights: PackedFloat32Array = _vweights[v]
	var out := Vector3.ZERO
	for k in binds.size():
		out += weights[k] * (m[binds[k]] * _verts[v])
	return out

## Every distinct vertex with its binds and weights; clusters of them by hand
## and bind set within 3 cm cells, each with a bounding sphere in mesh space.
func _build_skin_model() -> void:
	var g := hands.gloves
	var sk := hands.skeleton
	var skin := g.skin
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = sk.find_bone(String(skin.get_bind_name(i)))
		_bind_bone.append(bone)
		_bind_pose.append(skin.get_bind_pose(i))
	var arm_l := sk.find_bone("arm_l")
	var arm_r := sk.find_bone("arm_r")
	var seen := {}
	var cells := {}
	for s in g.mesh.get_surface_count():
		var arrays := g.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := bones.size() / verts.size()
		for i in verts.size():
			var b := PackedInt32Array()
			var w := PackedFloat32Array()
			var top := -1
			for k in stride:
				if weights[i * stride + k] > 0.0:
					b.append(bones[i * stride + k])
					w.append(weights[i * stride + k])
					if top < 0 or w[-1] > w[top]:
						top = b.size() - 1
			var key := "%s|%s" % [verts[i], b]
			if seen.has(key):
				continue
			seen[key] = true
			var bone := _bind_bone[b[top]]
			var side := -1
			while bone >= 0 and side < 0:
				side = 0 if bone == arm_l else (1 if bone == arm_r else -1)
				bone = sk.get_bone_parent(bone)
			var sorted := b.duplicate()
			sorted.sort()
			var cell := Vector3i((verts[i] / 0.03).floor())
			var ckey := "%d|%s|%s" % [side, sorted, cell]
			if not cells.has(ckey):
				cells[ckey] = {"side": side, "binds": Array(sorted), "verts": []}
			(cells[ckey].verts as Array).append(_verts.size())
			_verts.append(verts[i])
			_vbinds.append(b)
			_vweights.append(w)
	var unassigned := 0
	for ckey: String in cells:
		var c: Dictionary = cells[ckey]
		var box := AABB(_verts[c.verts[0]], Vector3.ZERO)
		for v: int in c.verts:
			box = box.expand(_verts[v])
		c.centre = box.get_center()
		var r := 0.0
		for v: int in c.verts:
			r = maxf(r, _verts[v].distance_to(c.centre))
		c.radius = r + 0.0001
		if int(c.side) < 0:
			unassigned += (c.verts as Array).size()
		_clusters.append(c)
	check.ok("skin model: every vertex belongs to the left or the right arm", unassigned == 0 and _verts.size() > 3000 and not _clusters.is_empty(), "%d without" % unassigned)
	check.fact("distinct_vertices", _verts.size())
	check.fact("clusters", _clusters.size())

# --- Bot run on the First Run --------------------------------------------------------

func _bot_run() -> void:
	var game: Game = load("res://main.tscn").instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	var gh := game.hands
	gh._takes._rng.seed = 177
	check.ok("game: Hands installed under the game's camera, listening to its abilities", gh != null and gh.get_parent() == game.camera and gh.abilities == game.abilities)
	_rec.clear()
	_coin_times.clear()
	_bound.clear()
	_game = game
	game.attempt_ready.connect(_bot_bind)
	game.checkpoint_reached.connect(func(_i: int, _s: float) -> void: _rec.append([Engine.get_physics_frames(), "checkpoint_reached", "checkpoint"]))
	game.finished.connect(func(_s: float, _b: float) -> void: _rec.append([Engine.get_physics_frames(), "finished", "finish1"]))
	game.abilities.used.connect(func(slot: String, id: String) -> void: _rec.append([Engine.get_physics_frames(), "used:%s:%s" % [slot, id], id]))
	game.abilities.pickup_taken.connect(func(kind: String) -> void: _rec.append([Engine.get_physics_frames(), "pickup_taken:" + kind, "pickup"]))
	game.abilities.sound.connect(_bot_sound)
	game.load_track("run")
	_bot_bind()
	var rec := _rec
	var start := Engine.get_physics_frames()
	game.set_bot("runner")
	var before: int = _worst.count
	var state_bad := []
	var ticks := int(BOT_SECONDS / T)
	var shown := true
	var snap := {}
	var pop_before := float(_pop.speed)
	_pop.speed = 0.0
	_pop.jump = 0.0
	_track = gh
	_track_last.clear()
	var on_clock := 0
	var off_clock := 0
	for i in ticks:
		await physics_frame
		var pl := game.player
		# The pose drawn last frame: how far it moved, then the region at the
		# camera's own angle, then at the three.
		_track_what = "bot tick %d" % i
		if snap.is_empty() or snap.player != pl:
			_track_last.clear()                     # a new attempt starts the hands afresh
			_track_steps.clear()
		_watch()
		_region(gh, game.camera, gh.applied_fov, "bot tick %d at the camera's %.1f degrees" % [i, gh.applied_fov])
		var own := gh.applied_fov
		for fov: float in FOVS:
			gh.apply(fov)
			_region(gh, game.camera, fov, "bot tick %d at %d degrees" % [i, int(fov)])
		gh.apply(own)
		shown = shown and gh.is_visible_in_tree()
		# The player's tick runs before this signal (Jolt's flush calls
		# _integrate_forces first), so the hands drawn last frame saw the state
		# of the last snapshot.
		if not snap.is_empty() and bool(snap.alive) and snap.player == pl:
			var want := ""
			if snap.sliding:
				want = Hands.SLIDE
			elif snap.on_ground:
				want = Hands.LOCO
			elif float(snap.air) >= Hands.AIR_AFTER:
				want = Hands.AIR
			if want != "" and gh.state != want and state_bad.size() < 5:
				state_bad.append("tick %d: %s for %s" % [i, gh.state, want])
			# A second of steady running: the arms are on the stride clock.
			if int(snap.run_ticks) >= 120:
				if absf(wrapf(gh.stride_phase() - float(snap.phase), -0.5, 0.5)) < 0.005:
					on_clock += 1
				else:
					off_clock += 1
		if pl != null:
			var running: bool = pl.alive and pl.stride.striding
			snap = {"player": pl, "alive": pl.alive, "sliding": pl.sliding, "on_ground": pl.on_ground, "speed": pl.surface_speed, "air": pl.air_time,
				"phase": fposmod(pl.stride.phase * 0.5, 1.0), "run_ticks": (int(snap.get("run_ticks", 0)) + 1) if running and snap.get("player") == pl else 0}
		if game.state == Game.State.FINISHED:
			break
	var result := game.result()
	print("bot run: ", JSON.stringify(result))
	check.ok("bot run: the runner bot played (automated) and the hands were shown throughout", bool(result.automated) and shown and float(result.s) > 150.0, "s %.0f" % float(result.s))
	check.ok("bot run: every tick, at the camera's angle and at 70, 90 and 110 degrees, no vertex of the hands is inside the HUD's crosshair box", _worst.count == before, String(_worst.first))
	check.ok("bot run: the state follows the player (on a surface, sliding, in the air)", state_bad.is_empty(), str(state_bad))
	check.ok("bot run: after a second of steady running the arms are on the stride clock (%d ticks)" % on_clock, off_clock == 0, "%d ticks off it" % off_clock)
	check.at_most("bot run: nothing snaps: the fastest a wrist or fingertip moved between two drawn frames (m/s)", float(_pop.speed), POP_SPEED)
	check.at_most("bot run: nothing snaps: the most one frame's step stood out from the frames either side (m)", float(_pop.jump), POP_JUMP)
	check.fact("bot_largest_lone_step_m", snappedf(float(_pop.jump), 0.0001))
	check.fact("bot_largest_lone_step_at", String(_pop.jump_what))
	check.fact("bot_fastest_step_m_s", snappedf(float(_pop.speed), 0.01))
	check.fact("bot_fastest_step_at", String(_pop.what))
	_pop.speed = maxf(float(_pop.speed), pop_before)
	_track = null
	# The clips against the player's recorded events, in order.
	var got := []
	for e: Dictionary in gh.history:
		if int(e.frame) >= start and String(e.cause) != "state":
			got.append(e)
	var mismatch := []
	var kinds := {}
	if got.size() != rec.size():
		mismatch.append("%d events, %d hand entries" % [rec.size(), got.size()])
	for i in mini(got.size(), rec.size()):
		var e: Dictionary = got[i]
		var r: Array = rec[i]
		var ok: bool = int(e.frame) == int(r[0]) and String(e.cause) == String(r[1])
		if String(r[2]) == "":
			ok = ok and String(e.clip) == ""
		elif String(e.clip) == "":
			ok = false
		elif String(r[2]) == "wall_kick":
			ok = ok and String(e.clip) in ["wall_kick_r", "wall_kick_l", "wall_kick_f"]
		else:
			ok = ok and String(e.clip) == String(r[2])
		if ok and String(e.clip) != "":
			kinds[String(e.clip)] = int(kinds.get(String(e.clip), 0)) + 1
		if not ok and mismatch.size() < 5:
			mismatch.append("%s vs %s" % [str(e), str(r)])
	check.ok("bot run: the sequence of clips is the one the recorded events call for (%d events)" % rec.size(), mismatch.is_empty() and rec.size() >= 10, str(mismatch))
	check.fact("bot_clips", kinds)
	check.fact("bot_events", rec.size())
	game.set_bot("")
	game.queue_free()
	await physics_frame

var _rec := []                       # [frame, cause, expected clip or ""] from the bot run's own listeners
var _coin_times: Array[float] = []
var _bound := {}
var _game: Game

func _bot_bind() -> void:
	var pl := _game.player
	if pl == null or _bound.has(pl.get_instance_id()):
		return
	_bound[pl.get_instance_id()] = true
	pl.jumped.connect(func(how: String) -> void: _rec.append([Engine.get_physics_frames(), "jumped:" + how, JUMP_CLIP[how]]))
	pl.landed.connect(func(fs: float, _s: Object) -> void: _rec.append([Engine.get_physics_frames(), "landed", "land_hard" if fs >= 15.0 else ("land" if fs >= 6.0 else ("land_soft" if fs >= 2.0 or _game.hands.state == Hands.AIR else ""))]))
	pl.slide_started.connect(func(_b: float) -> void: _rec.append([Engine.get_physics_frames(), "slide_started", "slide_in"]))
	pl.ledge_assisted.connect(func(h: float) -> void: _rec.append([Engine.get_physics_frames(), "ledge_assisted", "ledge_assist" if h > Player.KERB_HEIGHT else ""]))
	pl.thrown.connect(func(_by: Object, _sp: float) -> void: _rec.append([Engine.get_physics_frames(), "thrown", "thrown" if pl.alive else ""]))
	pl.saved.connect(func(_r: String) -> void: _rec.append([Engine.get_physics_frames(), "saved", "save"]))
	pl.died.connect(func(_r: String) -> void: _rec.append([Engine.get_physics_frames(), "died", "death"]))

## Three coins within a second: a coin streak (the rule written out here).
func _bot_sound(e: String) -> void:
	if e != "coin.take":
		return
	var now := float(Engine.get_physics_frames()) * T
	_coin_times.append(now)
	while not _coin_times.is_empty() and now - _coin_times[0] > 1.0 + 0.5 * T:
		_coin_times.pop_front()
	if _coin_times.size() >= 3:
		_coin_times.clear()
		_rec.append([Engine.get_physics_frames(), "coin_streak", "streak"])
	else:
		_rec.append([Engine.get_physics_frames(), "coin", "coin"])
