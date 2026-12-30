## Asserts every row of the movement table in the design notes
## against the real controller, driven through the real input actions on small
## fixtures, once for every preset of src/tuning.gd.
##
## The numbers come from the same Tuning object the controller reads (`t`), so
## the table has one source. ROWS pins what that object must say for each
## preset, row by row: change a preset in src/tuning.gd, in the document and in
## ROWS together.
##
## Everything is counted in physics ticks and read from the game state; forward
## is -Z (yaw 0).
extends SceneTree

const T := 1.0 / 120.0

var lab: Lab
var check: Check
var p: Player
var jumps: Array[String] = []
var boosts: Array[float] = []
var ledges: Array[float] = []
var throws := 0
var landings := 0
var t: Tuning                     # the preset under test: what the controller reads

## Every tunable row of the movement table, per preset.
## run, ground acceleration, stop, Flow step, top speed at Flow 4, over-speed
## bleed, jump, gravity up and down, apex, air time, reach at Flow 0 and 4, air
## steering with and against, double jump and its least speed, slide (least
## speed, friction, end, bonus, ceiling), wall kick up and away, coyote time,
## save bounce, traffic scale, metres added to the First Run's gaps.
const ROWS := {
	"first": {"run": 10.0, "accel": 80.0, "stop": 60.0, "flow": 0.75, "top4": 13.0, "bleed": 6.0, "jump": 9.2, "g_up": 22.0, "g_down": 30.0,
		"apex": 1.92, "air": 0.78, "reach0": 7.8, "reach4": 10.1, "steer": 35.0, "steer_against": 50.0, "double": 8.5, "double_min": 6.0,
		"slide_min": 6.0, "slide_friction": 2.0, "slide_end": 3.0, "slide_bonus": 2.0, "slide_ceiling": 3.0, "kick_up": 8.5, "kick_away": 7.0,
		"coyote": 0.12, "save": 11.0, "traffic": 1.0, "gap_extra": 0.0},
	"faster": {"run": 12.5, "accel": 100.0, "stop": 75.0, "flow": 1.0, "top4": 16.5, "bleed": 7.5, "jump": 10.5, "g_up": 28.0, "g_down": 38.0,
		"apex": 1.97, "air": 0.70, "reach0": 8.7, "reach4": 11.5, "steer": 48.0, "steer_against": 68.57, "double": 9.70, "double_min": 7.5,
		"slide_min": 7.5, "slide_friction": 2.5, "slide_end": 3.75, "slide_bonus": 2.5, "slide_ceiling": 3.75, "kick_up": 9.70, "kick_away": 8.75,
		"coyote": 0.12, "save": 12.55, "traffic": 1.25, "gap_extra": 0.95},
	"fastest": {"run": 15.0, "accel": 120.0, "stop": 90.0, "flow": 1.25, "top4": 20.0, "bleed": 9.0, "jump": 11.6, "g_up": 34.0, "g_down": 46.0,
		"apex": 1.98, "air": 0.63, "reach0": 9.5, "reach4": 12.7, "steer": 60.0, "steer_against": 85.71, "double": 10.72, "double_min": 9.0,
		"slide_min": 9.0, "slide_friction": 3.0, "slide_end": 4.5, "slide_bonus": 3.0, "slide_ceiling": 4.5, "kick_up": 10.72, "kick_away": 10.5,
		"coyote": 0.12, "save": 13.87, "traffic": 1.5, "gap_extra": 1.75},
	"loose": {"run": 13.5, "accel": 108.0, "stop": 81.0, "flow": 1.75, "top4": 20.5, "bleed": 8.1, "jump": 10.5, "g_up": 21.0, "g_down": 26.0,
		"apex": 2.625, "air": 0.949, "reach0": 12.82, "reach4": 19.46, "steer": 78.0, "steer_against": 111.43, "double": 9.70, "double_min": 8.1,
		"slide_min": 8.1, "slide_friction": 2.7, "slide_end": 4.05, "slide_bonus": 2.7, "slide_ceiling": 4.05, "kick_up": 9.70, "kick_away": 9.45,
		"coyote": 0.12, "save": 12.55, "traffic": 1.25, "gap_extra": 5.06},
}

func _initialize() -> void:
	await process_frame
	check = Check.new("movement_table")
	lab = Lab.make(self)
	_presets()
	t = Tuning.pin(Tuning.of("first"))
	await _capsule_and_camera()
	for preset: String in Tuning.ORDER:
		t = Tuning.pin(Tuning.of(preset))
		check.prefix = "[%s] " % t.title()
		await _table()
	check.prefix = ""
	_no_position_writes()
	check.finish(self)

## What the tuning object says, row by row, for each preset; and that the old
## constant names answer with the numbers in use (the default preset until
## another is chosen), as do the powers' scale and the level system.
func _presets() -> void:
	check.ok("the default preset is Faster; Loose follows Fastest", Tuning.DEFAULT == "faster" and Tuning.ORDER == (["first", "faster", "fastest", "loose"] as Array[String]))
	for preset: String in Tuning.ORDER:
		var o := Tuning.of(preset)
		var said := {"run": o.run_speed, "accel": o.ground_accel(), "stop": o.stop_decel(), "flow": o.flow_speed, "top4": o.top_speed(Player.FLOW_MAX),
			"bleed": o.overspeed_bleed(), "jump": o.jump_speed, "g_up": o.gravity_up, "g_down": o.gravity_down, "apex": o.apex(), "air": o.air_time(),
			"reach0": o.reach(0), "reach4": o.reach(Player.FLOW_MAX), "steer": o.air_control, "steer_against": o.air_control_against(),
			"double": o.double_jump_speed(), "double_min": o.double_jump_min_speed(), "slide_min": o.slide_min_speed(), "slide_friction": o.slide_friction(),
			"slide_end": o.slide_end_speed(), "slide_bonus": o.slide_bonus(), "slide_ceiling": o.slide_bonus_ceiling(), "kick_up": o.wall_kick_up(),
			"kick_away": o.wall_kick_away(), "coyote": o.coyote_time, "save": o.save_bounce(), "traffic": o.traffic_scale, "gap_extra": o.gap_extra()}
		var wrong: Array[String] = []
		for row: String in ROWS[preset]:
			var want := float(ROWS[preset][row])
			# Results (apex, air time, reach, the gap) are written to the table's two or three figures.
			var slack := 0.006 * maxf(absf(want), 1.0) if row in ["apex", "air", "reach0", "reach4", "gap_extra"] else 0.006
			if absf(float(said[row]) - want) > slack:
				wrong.append("%s %.4f (table %.4f)" % [row, said[row], want])
		check.ok("preset %s: every row of its movement table (%d rows)" % [o.title(), (ROWS[preset] as Dictionary).size()], wrong.is_empty() and said.size() == (ROWS[preset] as Dictionary).size(), str(wrong))
		check.ok("preset %s: it is labelled as itself, and one changed number makes it Custom" % o.title(), o.label() == preset and _nudged(o).label() == Tuning.CUSTOM)
	Tuning.drop_shared()
	Tuning.use(null)
	var d := Tuning.of(Tuning.DEFAULT)
	check.ok("the old names (Player.RUN_SPEED, JUMP_SPEED, ...) read the numbers in use: the default preset until another is chosen",
		Player.RUN_SPEED == d.run_speed and Player.GROUND_ACCEL == d.ground_accel() and Player.STOP_DECEL == d.stop_decel() and Player.FLOW_SPEED == d.flow_speed
		and Player.OVERSPEED_BLEED == d.overspeed_bleed() and Player.JUMP_SPEED == d.jump_speed and Player.GRAVITY_RISING == d.gravity_up
		and Player.GRAVITY_FALLING == d.gravity_down and Player.COYOTE_TIME == d.coyote_time and Player.SAVE_BOUNCE == d.save_bounce()
		and Player.AIR_ACCEL == d.air_control and Player.AIR_ACCEL_AGAINST == d.air_control_against() and Player.DOUBLE_JUMP_SPEED == d.double_jump_speed()
		and Player.DOUBLE_JUMP_MIN_SPEED == d.double_jump_min_speed() and Player.SLIDE_MIN_SPEED == d.slide_min_speed() and Player.SLIDE_FRICTION == d.slide_friction()
		and Player.SLIDE_END_SPEED == d.slide_end_speed() and Player.SLIDE_BONUS == d.slide_bonus() and Player.SLIDE_BONUS_CEILING == d.slide_bonus_ceiling()
		and Player.WALL_KICK_UP == d.wall_kick_up() and Player.WALL_KICK_AWAY == d.wall_kick_away())
	check.ok("...and so do the powers' scale and the level system, with the preset's traffic scale", is_equal_approx(AbilityData.run_scale, 1.25) and is_equal_approx(LevelTuning.value("run"), 12.5)
		and is_equal_approx(LevelTuning.traffic(), 1.25) and is_equal_approx(LevelTuning.value("g_down"), 38.0), "%.2f, %s" % [AbilityData.run_scale, LevelTuning.describe()])
	var live := Tuning.pin(Tuning.of("first"))
	check.ok("another preset chosen: the old names, the powers' scale and the level system follow it", Player.RUN_SPEED == 10.0 and Player.GRAVITY_FALLING == 30.0 and Player.WALL_KICK_AWAY == 7.0
		and is_equal_approx(AbilityData.run_scale, 1.0) and LevelTuning.is_base(), LevelTuning.describe())
	live.set_value("run_speed", 17.0)
	live.set_value("traffic_scale", 1.4)
	check.ok("a slider moved: they follow that too", Player.RUN_SPEED == 17.0 and Player.GROUND_ACCEL == 136.0 and is_equal_approx(AbilityData.run_scale, 1.7)
		and is_equal_approx(LevelTuning.value("run"), 17.0) and is_equal_approx(LevelTuning.traffic(), 1.4), LevelTuning.describe())

static func _nudged(o: Tuning) -> Tuning:
	var c := Tuning.of(o.preset)
	c.set_value("run_speed", o.run_speed + 0.25)
	return c

## The table against the controller, for the preset in `t`.
func _table() -> void:
	await _running()
	await _flow_and_overspeed()
	await _jump_and_gravity()
	await _reach_on_a_moving_roof()
	await _higher_roof()
	await _coyote_and_buffer()
	await _air_steering()
	await _double_jump()
	await _slide()
	await _slide_bonus()
	await _one_press_one_action()
	await _wall_kick()
	await _ledge_assist()
	await _landing()
	await _thrown()
	await _ceiling_and_surfaces()
	await _slopes()
	await _difficulty_hooks()

# --- helpers --------------------------------------------------------------

func _floor() -> void:
	lab.floor_box(Vector3(0, 0, -300), Vector3(60, 1, 800))      # top at y = 0, z from -700 to 100

func _spawn(feet := Vector3.ZERO, velocity := Vector3.ZERO) -> void:
	p = lab.spawn_player(feet, 0.0, velocity)
	jumps.clear()
	boosts.clear()
	ledges.clear()
	throws = 0
	landings = 0
	p.jumped.connect(func(how: String) -> void: jumps.append(how))
	p.slide_started.connect(func(b: float) -> void: boosts.append(b))
	p.ledge_assisted.connect(func(h: float) -> void: ledges.append(h))
	p.thrown.connect(func(_by: Object, _s: float) -> void: throws += 1)
	p.landed.connect(func(_f: float, _s: Object) -> void: landings += 1)

## Stand: let the spawned player find the ground.
func _settle() -> void:
	await lab.ticks(8)
	landings = 0

func _run_up(ticks := 150) -> void:
	lab.hold("move_forward")
	await lab.ticks(ticks)

func _press(action: String, pressed := true) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _tap(action: String) -> void:
	_press(action)
	await lab.ticks(2)
	_press(action, false)

## Speed along forward (-Z), relative to a frame.
func _fwd(frame := Vector3.ZERO) -> float:
	return -(p.linear_velocity.z - frame.z)

func _until(cond: Callable, limit := 600) -> int:
	var n := 0
	while not cond.call() and n < limit:
		await physics_frame
		n += 1
	return n

## Wait (a few ticks) for the next take-off of kind `how`; returns the
## velocity commanded on that tick.
func _await_jump(how: String, limit := 4) -> Vector3:
	var before := jumps.size()
	for i in limit:
		await physics_frame
		if jumps.size() > before and jumps[-1] == how:
			return p.linear_velocity
	return Vector3.INF

func _done() -> void:
	lab.release_all()
	_press("jump", false)
	await lab.clear()

# --- what a difficulty may change (Easy) ------------------------------------

func _difficulty_hooks() -> void:
	lab.floor_box(Vector3(0, 0, 10), Vector3(20, 1, 40))             # ends at z = -10
	lab.floor_box(Vector3(0, -40, -300), Vector3(60, 1, 800))
	_spawn(Vector3(0, 0, 8))
	p.coyote_time = 0.18
	await _settle()
	lab.hold("move_forward")
	await _until(func() -> bool: return not p.on_ground)
	await lab.ticks(16)
	await _tap("jump")
	await lab.ticks(2)
	check.ok("Player.coyote_time 0.18 s (Easy): a jump 0.142 s after the edge is a coyote jump, not the double", jumps == ["coyote"], str(jumps))
	await _done()
	# A free save: the first deadly touch bounces, the second kills.
	lab.floor_box(Vector3(0, 0, 0), Vector3(60, 1, 60), Layers.DEADLY)
	_spawn(Vector3(0, 3, 0))
	p.free_saves = 1
	var saves: Array[String] = []
	p.saved.connect(func(why: String) -> void: saves.append(why))
	await _until(func() -> bool: return not saves.is_empty(), 240)
	await lab.ticks(2)
	check.ok("a free save: the first deadly touch bounces up at %.2f m/s instead of killing, with the double jump back" % t.save_bounce(),
		saves == ["road"] and p.alive and p.free_saves == 0 and absf(p.linear_velocity.y - t.save_bounce()) < 1.0 and not p.on_ground and p.double_jump_available(),
		"%s, alive %s, vy %.1f" % [str(saves), str(p.alive), p.linear_velocity.y])
	await _until(func() -> bool: return not p.alive, 600)
	check.ok("...and the next deadly touch kills", not p.alive and p.death_reason == "road" and saves.size() == 1, p.death_reason)
	await _done()
	# A fall out of the world is not a touch: no save.
	_floor()
	_spawn()
	p.free_saves = 1
	await _settle()
	p.kill_height = 5.0
	await lab.ticks(3)
	check.ok("a fall out of the world is not saved", not p.alive and p.death_reason == "fell" and p.free_saves == 1 and saves.size() == 1, p.death_reason)
	await _done()

# --- rows -----------------------------------------------------------------

func _capsule_and_camera() -> void:
	_floor()
	_spawn()
	await _settle()
	var shape := (p.get_node("Capsule") as CollisionShape3D).shape as CapsuleShape3D
	check.ok("capsule: radius 0.34 m, height 1.8 m", is_equal_approx(shape.radius, 0.34) and is_equal_approx(shape.height, 1.8) and is_equal_approx(p.capsule_height(), 1.8))
	check.close("capsule: eye height 1.62 m", p.eye_height(), 1.62, 0.0001)
	check.close("the camera sits at the eye", lab.camera.global_position.y - p.global_position.y, 1.62, 0.02)
	check.ok("physics rate: 120 Hz", Engine.physics_ticks_per_second == 120)
	check.ok("physics rate: interpolation on", physics_interpolation and bool(ProjectSettings.get_setting("physics/common/physics_interpolation")))
	var before := lab.camera.yaw
	var tick := Engine.get_physics_frames()
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(100.0, 0.0)
	ev.screen_relative = ev.relative
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	check.ok("mouse look is applied on the input event itself, with no physics tick in between", lab.camera.yaw != before and Engine.get_physics_frames() == tick)
	check.close("mouse look: 100 counts turn 0.22 rad at sensitivity 1", absf(angle_difference(before, lab.camera.yaw)), 0.22, 0.001)
	await process_frame
	await process_frame
	check.close("the camera is turned and placed on the next drawn frame", angle_difference(lab.camera.global_rotation.y, lab.camera.yaw), 0.0, 0.001)
	check.ok("the camera takes no physics interpolation of its own", lab.camera.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF)
	lab.look(0.0)
	await _done()

func _running() -> void:
	_floor()
	_spawn()
	await lab.ticks(40)
	lab.hold("move_forward")
	await lab.ticks(6)
	var run := t.run_speed
	var start_accel := t.ground_accel() * (1.0 if t.preset == "first" else 0.6)
	check.close("first strides %.0f m/s²: %.2f m/s after 6 ticks" % [start_accel, start_accel * 6.0 * T], _fwd(), start_accel * 6.0 * T, 0.12)
	await lab.ticks(114)
	check.near("run top speed %.1f m/s" % run, _fwd(), run, 0.01)
	lab.release("move_forward")
	await lab.ticks(10)
	check.close("stop with no input %.0f m/s²: %.2f m/s left after 10 ticks" % [t.stop_decel(), run - t.stop_decel() * 10.0 * T], _fwd(), run - t.stop_decel() * 10.0 * T, 0.15)
	await lab.ticks(20)
	check.close("stop with no input: to a standstill", lab.hspeed(), 0.0, 0.001)
	await _run_up(60)
	lab.release("move_forward")
	lab.hold("move_back")
	await lab.ticks(15)
	check.close("reversing uses the same ground acceleration: from +%.1f to 0 in 15 ticks" % run, _fwd(), 0.0, 0.3)
	await lab.ticks(15)
	check.close("reversing: and on to -%.1f in 15 more" % run, _fwd(), -run, 0.3)
	lab.release("move_back")
	await lab.ticks(40)
	lab.hold("move_forward")
	lab.hold("move_right")
	await lab.ticks(60)
	check.near("diagonal input is normalised: %.1f m/s, not %.1f" % [run, run * sqrt(2.0)], lab.hspeed(), run, 0.01)
	await _done()

func _flow_and_overspeed() -> void:
	_floor()
	_spawn()
	await _settle()
	p.flow = 4
	await _run_up(150)
	check.near("Flow speed bonus: %.2f m/s at Flow 4" % t.top_speed(4), _fwd(), t.top_speed(4), 0.01)
	p.flow = 1
	await lab.ticks(100)
	check.near("Flow speed bonus: %.2f m/s at Flow 1 (+%.2f per level)" % [t.top_speed(1), t.flow_speed], _fwd(), t.top_speed(1), 0.01)
	await _done()
	_floor()
	_spawn(Vector3.ZERO, Vector3(0, 0, -(t.run_speed + 6.0)))
	lab.hold("move_forward")
	await lab.ticks(20)
	var v0 := _fwd()
	await lab.ticks(60)
	check.close("over-speed on a surface bleeds at %.1f m/s²: %.2f m/s lost in 60 ticks" % [t.overspeed_bleed(), t.overspeed_bleed() * 0.5], v0 - _fwd(), t.overspeed_bleed() * 0.5, 0.1)
	check.at_least("over-speed: bleeding, not braking (still above top speed)", _fwd(), t.run_speed)
	await _done()

## One jump from standing, with the key held for `hold_ticks`.
func _measure_jump(hold_ticks: int) -> Dictionary:
	var y0 := p.global_position.y
	var ys: Array[float] = []
	var vys: Array[float] = []
	_press("jump")
	for i in 150:
		await physics_frame
		if i + 1 == hold_ticks:
			_press("jump", false)
		ys.append(p.global_position.y - y0)
		vys.append(p.linear_velocity.y)
	_press("jump", false)
	var out := {"apex": 0.0, "air_ticks": 0, "launch": 0.0, "g_rise": 0.0, "g_fall": 0.0}
	for i in ys.size():
		out.apex = maxf(out.apex, ys[i])
		if ys[i] > 0.004:
			out.air_ticks += 1
		if out.launch == 0.0 and vys[i] > 5.0:
			out.launch = vys[i] + t.gravity_up * T * 0.5      # the first tick carries half a tick of gravity
		if i > 0 and vys[i] > 1.0 and vys[i - 1] > vys[i] and out.g_rise == 0.0 and vys[i - 1] < t.jump_speed - 0.2:
			out.g_rise = (vys[i - 1] - vys[i]) / T
		if i > 0 and vys[i - 1] < -2.0 and ys[i] > 0.4 and out.g_fall == 0.0:
			out.g_fall = (vys[i - 1] - vys[i]) / T
	return out

func _jump_and_gravity() -> void:
	_floor()
	_spawn()
	await _settle()
	var tap := await _measure_jump(1)
	check.close("jump: %.1f m/s up" % t.jump_speed, tap.launch, t.jump_speed, 0.01)
	check.near("jump result: apex %.2f m" % t.apex(), tap.apex, t.apex(), 0.01)
	check.close("jump result: air time %.2f s on the flat" % t.air_time(), float(tap.air_ticks) * T, t.air_time(), 0.02)
	check.close("gravity: %.0f m/s² rising" % t.gravity_up, tap.g_rise, t.gravity_up, 0.05)
	check.close("gravity: %.0f m/s² falling" % t.gravity_down, tap.g_fall, t.gravity_down, 0.05)
	var held := await _measure_jump(140)
	check.close("jump: a tap goes as high as a held key (always full height)", tap.apex, held.apex, 0.002)
	check.ok("jump: a held key does not jump again on landing", jumps == ["jump", "jump"], str(jumps))
	await _done()
	_floor()
	_spawn(Vector3(0, 80, 0))
	var fastest := 0.0
	for i in 420:
		await physics_frame
		fastest = maxf(fastest, -p.linear_velocity.y)
		if p.on_ground:
			break
	check.close("gravity: fall speed capped at 45 m/s", fastest, 45.0, 0.01)
	await lab.ticks(4)
	check.ok("a 45 m/s landing stands on the floor", p.on_ground and p.alive and absf(p.global_position.y) < 0.03, "y %.3f" % p.global_position.y)
	await _done()

func _reach_on_a_moving_roof() -> void:
	for flow: int in [0, 4]:
		var roof_v := Vector3(3.0, 0.0, -20.0)
		var roof := lab.sled(Vector3(0, 3, -20), Vector3(4, 1, 90), roof_v)
		_spawn(Vector3(0, 3, 15), roof_v)
		await _settle()
		p.flow = flow
		await _run_up(150)
		var top := t.top_speed(flow)
		check.near("on a roof moving 20 m/s: %.2f m/s relative to it (Flow %d)" % [top, flow], _fwd(roof_v), top, 0.01)
		_press("jump")
		var v := await _await_jump("jump")
		var from := p.global_position - roof.global_position
		var ticks := await _until(func() -> bool: return p.on_ground, 200)
		var to := p.global_position - roof.global_position
		_press("jump", false)
		check.close("take-off keeps the roof's world velocity plus your own (Flow %d): forward" % flow, -v.z, 20.0 + top, 0.1)
		check.close("take-off keeps the roof's world velocity (Flow %d): its sideways 3 m/s too" % flow, v.x, 3.0, 0.05)
		check.near("jump result: reach relative to the roof you left, %.1f m at %.2f m/s" % [t.reach(flow), top], from.z - to.z, t.reach(flow), 0.03)
		check.close("jump result: the same %.2f s on a moving roof (Flow %d)" % [t.air_time(), flow], float(ticks) * T, t.air_time(), 0.03)
		await _done()

func _higher_roof() -> void:
	lab.floor_box(Vector3(0, 0, 10), Vector3(20, 1, 40))
	lab.floor_box(Vector3(0, 1.8, -24.6), Vector3(20, 1.8, 40))        # a roof 1.8 m higher, its edge at z = -4.6
	_spawn(Vector3(0, 0, 14))
	await _settle()
	lab.hold("move_forward")
	await _until(func() -> bool: return p.global_position.z <= 0.0)
	_press("jump")
	await _await_jump("jump")
	var from := p.global_position
	var ticks := await _until(func() -> bool: return p.on_ground, 200)
	_press("jump", false)
	check.close("reach: a roof 1.8 m higher is met earlier, after %.2f s" % t.air_time(1.8), float(ticks) * T, t.air_time(1.8), 0.03)
	check.near("reach: ...and %.1f m away at base speed" % (t.run_speed * t.air_time(1.8)), from.z - p.global_position.z, t.run_speed * t.air_time(1.8), 0.04)
	await lab.ticks(3)
	check.close("reach: standing on the higher roof", p.global_position.y, 1.8, 0.03)
	await _done()

func _coyote_and_buffer() -> void:
	var edge_ticks := int(floor(t.coyote_time / T))
	for case: Array in [[edge_ticks - 2, "coyote"], [edge_ticks + 3, "double"]]:
		lab.floor_box(Vector3(0, 0, 10), Vector3(20, 1, 40))             # ends at z = -10
		lab.floor_box(Vector3(0, -40, -300), Vector3(60, 1, 800))
		_spawn(Vector3(0, 0, 8))
		await _settle()
		lab.hold("move_forward")
		await _until(func() -> bool: return not p.on_ground)
		await lab.ticks(int(case[0]) - 1)
		await _tap("jump")
		await lab.ticks(2)
		check.ok("coyote time %.2f s: jump pressed %.3f s after running off an edge is a %s jump" % [t.coyote_time, float(case[0]) * T, case[1]], jumps == [case[1]], str(jumps))
		await _done()
	# The buffer: with the double jump spent, an early press can only become a landing jump.
	var landing_tick := -1
	for lead: int in [0, 15, 21]:
		_floor()
		_spawn()
		await _settle()
		var third := landing_tick - lead if lead > 0 else -1
		var landed_at := -1
		_press("jump")
		for tick in range(1, 400):
			await physics_frame
			if tick == 1 or tick == 21 or tick == third + 1:
				_press("jump", false)
			if tick == 20 or tick == third:
				_press("jump")
			if landings > 0 and landed_at < 0:
				landed_at = tick
			if landed_at > 0 and tick > landed_at + 12:
				break
		if lead == 0:
			landing_tick = landed_at
			check.ok("double jump: a second press in the air", jumps == ["jump", "double"], str(jumps))
		elif lead == 15:
			check.ok("jump buffer 0.15 s: pressed 0.125 s before landing, it jumps on landing", jumps == ["jump", "double", "jump"], str(jumps))
		else:
			check.ok("jump buffer 0.15 s: pressed 0.175 s before landing, it is forgotten", jumps == ["jump", "double"], str(jumps))
		await _done()

func _air_steering() -> void:
	_floor()
	_spawn()
	await _settle()
	await _tap("jump")
	await lab.ticks(8)
	lab.hold("move_forward")
	await lab.ticks(12)
	check.close("air steering %.0f m/s²: %.2f m/s gained in 12 ticks" % [t.air_control, t.air_control * 0.1], _fwd(), t.air_control * 0.1, 0.11 + t.air_control * T * 0.5)
	await _done()
	_floor()
	_spawn()
	await _settle()
	await _run_up(60)
	await _tap("jump")
	lab.release("move_forward")
	await lab.ticks(30)
	check.close("no air drag: %.1f m/s kept through the air with no input" % t.run_speed, _fwd(), t.run_speed, 0.001)
	lab.hold("move_back")
	await lab.ticks(12)
	check.close("air steering against your own motion %.1f m/s²: %.2f m/s lost in 12 ticks" % [t.air_control_against(), t.air_control_against() * 0.1], t.run_speed - _fwd(), t.air_control_against() * 0.1, 0.15 + t.air_control_against() * T * 0.5)
	await _done()
	_floor()
	_spawn(Vector3(0, 40, 0))
	lab.hold("move_forward")
	var fastest := 0.0
	for i in 150:
		await physics_frame
		fastest = maxf(fastest, lab.hspeed())
	check.close("air steering stops at top speed", fastest, t.run_speed, 0.01)
	await _done()
	_floor()
	var over := t.run_speed + 4.0
	_spawn(Vector3(0, 40, 0), Vector3(0, 0, -over))
	lab.hold("move_forward")
	await lab.ticks(40)
	check.close("speed above top speed is not removed by steering with it", lab.hspeed(), over, 0.001)
	lab.release("move_forward")
	lab.hold("move_right")
	await lab.ticks(30)
	check.close("...nor by steering across it", lab.hspeed(), over, 0.01)
	check.at_least("...which turns it instead", p.linear_velocity.x, 2.0)
	await _done()

func _double_jump() -> void:
	# The run part turns to the held direction.
	_floor()
	_spawn()
	await _settle()
	await _run_up(60)
	await _tap("jump")
	await lab.ticks(20)
	lab.release("move_forward")
	lab.hold("move_left")
	_press("jump")
	var v := await _await_jump("double")
	_press("jump", false)
	var run := t.run_speed
	check.close("double jump: vertical speed set to %.2f m/s" % t.double_jump_speed(), v.y + t.gravity_up * T * 0.5, t.double_jump_speed(), 0.01)
	check.close("double jump with a direction held: the run speed turns to it", -v.x, run, 0.01)
	check.close("double jump with a direction held: nothing left along the old heading", v.z, 0.0, 0.01)
	await lab.ticks(5)
	_press("jump")
	await lab.ticks(3)
	_press("jump", false)
	check.ok("double jump: once per air time", jumps == ["jump", "double"], str(jumps))
	await _done()
	# No direction held: the horizontal speed is left alone.
	_floor()
	_spawn()
	await _settle()
	await _run_up(60)
	await _tap("jump")
	lab.release("move_forward")
	await lab.ticks(20)
	_press("jump")
	v = await _await_jump("double")
	_press("jump", false)
	check.ok("double jump with no direction held: horizontal speed unchanged", absf(v.z + run) < 0.001 and absf(v.x) < 0.001, str(v))
	await _done()
	# Speed above top speed keeps its old direction.
	_floor()
	_spawn(Vector3(0, 40, 0), Vector3(0, 0, -(run + 4.0)))
	await lab.ticks(3)
	lab.hold("move_left")
	_press("jump")
	v = await _await_jump("double")
	_press("jump", false)
	check.close("double jump at %.1f m/s: the run part (%.1f) turns to the held direction" % [run + 4.0, run], -v.x, run, 0.35 * run / 10.0)
	check.close("double jump at %.1f m/s: the 4 m/s above top speed keeps its old direction" % (run + 4.0), -v.z, 4.0, 0.35 * run / 10.0)
	await _done()
	# From a slow start it is at least 6 m/s.
	_floor()
	_spawn()
	await _settle()
	await _tap("jump")
	await lab.ticks(20)
	lab.hold("move_forward")
	_press("jump")
	v = await _await_jump("double")
	_press("jump", false)
	check.ok("double jump from a standstill: at least %.1f m/s the held way" % t.double_jump_min_speed(), -v.z >= t.double_jump_min_speed() and -v.z <= t.double_jump_min_speed() + 0.4 + t.air_control * T, "%.3f" % -v.z)
	await _done()

func _slide() -> void:
	_floor()
	_spawn()
	await _settle()
	await _run_up(60)
	lab.release("move_forward")
	lab.hold("slide")
	await lab.ticks(2)
	check.ok("slide: starts at %.1f m/s or more with the key held" % t.slide_min_speed(), p.sliding)
	check.close("slide: capsule height 1.0 m", p.capsule_height(), 1.0, 0.001)
	check.close("slide: eye height 0.9 m", p.eye_height(), 0.9, 0.001)
	var v0 := _fwd()
	check.close("slide bonus: +%.1f m/s" % t.slide_bonus(), v0, t.run_speed + t.slide_bonus(), 0.1)
	await lab.ticks(60)
	check.close("slide: friction %.1f m/s² and no over-speed bleed: %.2f m/s lost in 60 ticks" % [t.slide_friction(), t.slide_friction() * 0.5], v0 - _fwd(), t.slide_friction() * 0.5, 0.03)
	var speed := lab.hspeed()
	lab.hold("move_left")
	await lab.ticks(6)
	check.close("slide: steering 25 %% of ground acceleration: %.2f m/s sideways in 6 ticks" % (t.ground_accel() * 0.25 * 6.0 * T), -p.linear_velocity.x, t.ground_accel() * 0.25 * 6.0 * T, 0.12)
	check.close("slide: steering turns, it adds no speed", lab.hspeed(), speed - t.slide_friction() * 6.0 * T, 0.02)
	await _done()
	_floor()
	_spawn()
	await _settle()
	lab.hold("move_forward")
	await lab.ticks(8)
	lab.hold("slide")
	await lab.ticks(1)
	check.ok("slide: does not start below %.1f m/s (%.1f here)" % [t.slide_min_speed(), t.ground_accel() * 8.0 * T], not p.sliding)
	lab.release("slide")
	await lab.ticks(3)
	lab.release("move_forward")
	lab.hold("slide")
	await lab.ticks(2)
	check.ok("slide: starts at %.1f m/s" % (t.ground_accel() * 11.0 * T), p.sliding)
	var last := 0.0
	for i in 600:
		await physics_frame
		if not p.sliding:
			break
		last = lab.hspeed()
	check.ok("slide: ends below %.2f m/s" % t.slide_end_speed(), not p.sliding and last < t.slide_end_speed() + 0.05 and last > t.slide_end_speed() - 0.1, "%.3f" % last)
	await lab.ticks(10)
	check.close("slide: standing again once it ends", p.capsule_height(), 1.8, 0.001)
	await _done()
	# Under a low beam (clearance 1.2 m): early, letting go under it, and started at the last moment.
	for case: String in ["early", "release", "late"]:
		_floor()
		var beam := lab.floor_box(Vector3(0, 2.2, -30), Vector3(8, 1.0, 6))      # from z = -27 to -33
		_spawn()
		await _settle()
		lab.hold("move_forward")
		var worst := 0.0
		var eye_closest := INF
		var stood_under := false
		var slide_from := -26.3 if case == "late" else -18.0
		for i in 700:
			await physics_frame
			var z := p.global_position.z
			if z <= slide_from and z > -29.0:
				lab.hold("slide")
			if z <= -29.0 and case == "release":
				lab.release("slide")
			if z < -36.0:
				lab.release("slide")
			if z < -27.4 and z > -32.6 and not p.crouched:
				stood_under = true
			worst = maxf(worst, Lab.depth_inside(p, beam))
			eye_closest = minf(eye_closest, Lab.body_sdf(beam, beam.global_transform.affine_inverse() * lab.camera.global_position))
			if z < -40.0:
				break
		var what: String = {"early": "a slide under a 1.2 m beam", "release": "letting go of slide under a 1.2 m beam", "late": "a slide started 0.3 m before a 1.2 m beam"}[case]
		check.ok("%s: comes out the far side alive" % what, p.global_position.z < -40.0 and p.alive, "z %.2f" % p.global_position.z)
		check.ok("%s: stays low until there is headroom" % what, not stood_under)
		check.at_most("%s: never inside the beam (m)" % what, worst, 0.02)
		check.at_least("%s: the eye stays clear of the beam (m; the near plane is 0.05)" % what, eye_closest, 0.1)
		check.close("%s: stands up after it" % what, p.capsule_height(), 1.8, 0.001)
		await _done()

func _slide_bonus() -> void:
	_floor()
	_spawn()
	await _settle()
	await _run_up(60)
	lab.hold("slide")
	await lab.ticks(3)
	await _tap("jump")
	var fastest := 0.0
	landings = 0
	for i in 200:
		await physics_frame
		fastest = maxf(fastest, lab.hspeed())
		if landings > 0:
			break
	await lab.ticks(3)
	var bonus := t.slide_bonus()
	check.ok("slide bonus: the slide took it, the jump out of it adds nothing more", fastest <= t.run_speed + bonus + 0.01 and jumps == ["slide"], "%.3f %s" % [fastest, str(jumps)])
	check.ok("slide bonus: landing straight into a slide does not pay again", boosts.size() == 2 and boosts[0] > bonus - 0.1 and boosts[1] == 0.0, str(boosts))
	lab.release("slide")
	await lab.ticks(30)
	lab.hold("slide")
	await lab.ticks(2)
	check.ok("slide bonus: re-armed after a stable landing (0.2 s on a surface, not sliding)", boosts.size() == 3 and boosts[2] > bonus - 0.1, str(boosts))
	lab.release("slide")
	await lab.ticks(40)
	lab.hold("slide")
	await lab.ticks(2)
	check.ok("slide bonus: not re-armed without leaving the ground", boosts.size() == 4 and boosts[3] == 0.0, str(boosts))
	await _done()
	_floor()
	var ceiling := t.run_speed + t.slide_bonus_ceiling()
	_spawn(Vector3.ZERO, Vector3(0, 0, -(ceiling - 0.5)))
	lab.hold("move_forward")
	lab.hold("slide")
	fastest = 0.0
	for i in 12:
		await physics_frame
		fastest = maxf(fastest, lab.hspeed())
	check.ok("slide bonus: never past top speed + %.2f m/s" % t.slide_bonus_ceiling(), p.sliding and fastest <= ceiling + 0.001 and fastest > ceiling - 0.1, "%.3f" % fastest)
	await _done()

func _one_press_one_action() -> void:
	# Dry run: when does a plain jump land?
	_floor()
	_spawn()
	await _settle()
	_press("jump")
	var landing_tick := 0
	for tick in range(1, 200):
		await physics_frame
		if tick == 2:
			_press("jump", false)
		if landings > 0:
			landing_tick = tick
			break
	await _done()
	# A press 0.1 s before landing is a landing jump; the double jump stays in hand.
	_floor()
	_spawn()
	await _settle()
	_press("jump")
	for tick in range(1, landing_tick + 12):
		await physics_frame
		if tick == 2 or tick == landing_tick - 10:
			_press("jump", false)
		if tick == landing_tick - 12:
			_press("jump")
	check.ok("one press, one action: pressed 0.1 s before landing it is the landing jump, not the double jump", jumps == ["jump", "jump"] and p.double_jump_available(), str(jumps))
	await _done()
	# High above the ground the same press is the double jump, at once, and only once however long it is held.
	_floor()
	_spawn()
	await _settle()
	await _tap("jump")
	await lab.ticks(28)
	_press("jump")
	var v := await _await_jump("double", 2)
	await lab.ticks(40)
	_press("jump", false)
	check.ok("one press, one action: far from a landing it is the double jump on the next tick", v.is_finite())
	check.ok("one press, one action: a held key buys nothing more", jumps == ["jump", "double"], str(jumps))
	await _done()

func _wall_kick() -> void:
	# A wall along the right-hand side; its face at x = 1.5.
	_floor()
	lab.floor_box(Vector3(2.0, 8, -100), Vector3(1.0, 8, 300))
	_spawn(Vector3(1.5 - Player.RADIUS - 0.03, 0, 0))
	await _settle()
	await _run_up(60)
	await _tap("jump")
	await lab.ticks(13)
	_press("jump")
	var v := await _await_jump("wall")
	_press("jump", false)
	check.ok("wall kick: jump pressed in the air at a wall", jumps == ["jump", "wall"], str(jumps))
	check.close("wall kick: %.2f m/s up" % t.wall_kick_up(), v.y + t.gravity_up * T * 0.5, t.wall_kick_up(), 0.01)
	check.close("wall kick: %.2f m/s away from the face" % t.wall_kick_away(), -v.x, t.wall_kick_away(), 0.3)
	check.close("wall kick: the speed along the face is kept", -v.z, t.run_speed, 0.3)
	check.ok("wall kick: with the run held along the face it is a kick away, not a climb", p.last_takeoff == "wall", p.last_takeoff)
	check.ok("one press, one action: the wall kick did not spend the double jump", p.double_jump_available())
	# Spend the double jump, come back to the same face: nothing left to buy.
	await lab.ticks(3)
	await _tap("jump")
	lab.hold("move_right")
	await _until(func() -> bool: return p.global_position.x >= 1.5 - Player.RADIUS - 0.05 or p.on_ground, 200)
	var touching := not p.on_ground
	await _tap("jump")
	await lab.ticks(2)
	check.ok("wall kick: once per face per air time", touching and jumps == ["jump", "wall", "double"], "%s touching %s" % [str(jumps), touching])
	lab.release("move_right")
	await _until(func() -> bool: return p.on_ground, 300)
	await lab.ticks(40)
	await _tap("jump")
	await lab.ticks(10)
	lab.hold("move_right")
	await _until(func() -> bool: return p.global_position.x >= 1.5 - Player.RADIUS - 0.05 or p.on_ground, 200)
	await _tap("jump")
	await lab.ticks(2)
	check.ok("wall kick: the same face is good again in the next air time", jumps.size() == 5 and jumps[-1] == "wall", str(jumps))
	await _done()
	# A moving face gives its own velocity too.
	var roof_v := Vector3(0, 0, -20)
	lab.sled(Vector3(-0.8, 1, -40), Vector3(4.4, 1, 200), roof_v)
	lab.sled(Vector3(2.0, 9, -40), Vector3(1.0, 9, 200), roof_v)
	_spawn(Vector3(1.5 - Player.RADIUS - 0.03, 1, 20), roof_v)
	await _settle()
	await _run_up(60)
	await _tap("jump")
	await lab.ticks(13)
	_press("jump")
	v = await _await_jump("wall")
	_press("jump", false)
	check.close("wall kick off a moving face: its 20 m/s is added", -v.z, 20.0 + t.run_speed, 0.3)
	check.close("wall kick off a moving face: %.2f m/s away" % t.wall_kick_away(), -v.x, t.wall_kick_away(), 0.3)
	await _done()
	# A vehicle's back is a kick surface; its front is not.
	for front: bool in [false, true]:
		_floor()
		var van := Vehicle.create("van")
		lab.add_child(van)
		van.global_transform = Transform3D(Basis(Vector3.UP, PI if front else 0.0), Vector3(0, 0, -6))
		van.reset_physics_interpolation()
		_spawn(Vector3(0, 0, -6.0 + 3.53 + Player.RADIUS + 0.2))      # 0.2 m from its bumper (or its back doors)
		await lab.ticks(40)
		await _tap("jump")
		lab.hold("move_forward")
		await lab.ticks(14)
		await _tap("jump")
		await lab.ticks(2)
		if front:
			check.ok("wall kick: not off the front of a vehicle (the press is the double jump)", jumps == ["jump", "double"], str(jumps))
		else:
			check.ok("wall kick: off the back of a vehicle", jumps == ["jump", "wall"], str(jumps))
		await _done()

func _ledge_assist() -> void:
	for case: Array in [[0.5, true], [0.62, false]]:
		var h: float = case[0]
		_floor()
		lab.floor_box(Vector3(0, h, -30), Vector3(20, h, 40))            # its face at z = -10
		_spawn()
		await _settle()
		lab.hold("move_forward")
		var hit_tick := -1
		var up_tick := -1
		for tick in 260:
			await physics_frame
			if not ledges.is_empty() and hit_tick < 0:
				hit_tick = tick
			if hit_tick >= 0 and up_tick < 0 and p.global_position.y >= h - 0.005:
				up_tick = tick
			if p.global_position.z < -13.0:
				break
		if case[1]:
			check.ok("ledge assist: an edge 0.5 m above the feet is climbed while holding toward it", ledges.size() == 1 and p.global_position.z < -13.0 and p.on_ground, "ledges %s z %.2f" % [str(ledges), p.global_position.z])
			check.at_most("ledge assist: on top within 0.12 s", float(up_tick - hit_tick) * T, 0.12 + T)
			check.at_least("ledge assist: horizontal speed kept", _fwd(), t.run_speed - 0.5)
		else:
			check.ok("ledge assist: an edge 0.62 m above the feet is a wall", ledges.is_empty() and p.global_position.z > -10.0 and p.global_position.y < 0.1, "z %.2f y %.2f" % [p.global_position.z, p.global_position.y])
		await _done()
	# A kerb is crossed by moving into it, even in a slide with no direction held.
	_floor()
	lab.floor_box(Vector3(0, 0.11, -28), Vector3(20, 0.11, 40))           # its face at z = -8
	_spawn()
	await _settle()
	await _run_up(60)
	lab.release("move_forward")
	lab.hold("slide")
	var before := 0.0
	var slowest := INF
	for i in 200:
		await physics_frame
		if p.global_position.z > -7.0:
			before = _fwd()
		else:
			slowest = minf(slowest, _fwd())
		if p.global_position.z < -11.0:
			break
	check.ok("kerb: a 0.11 m step is crossed in a slide without a direction held", p.global_position.z < -11.0 and absf(p.global_position.y - 0.11) < 0.03 and ledges.size() == 1, "z %.2f y %.3f" % [p.global_position.z, p.global_position.y])
	check.at_least("kerb: ...keeping the slide's speed (m/s, %.2f before it)" % before, slowest, before - 0.5)
	await _done()

func _landing() -> void:
	# From a static bridge down onto a roof moving 5 m/s the same way.
	var roof_v := Vector3(0, 0, -5)
	var roof := lab.sled(Vector3(0, 0, -20), Vector3(20, 1, 160), roof_v)
	lab.floor_box(Vector3(0, 1.5, 20), Vector3(2, 0.5, 40))               # the bridge, ending at z = 0
	_spawn(Vector3(0, 1.5, 12))
	await _settle()
	lab.hold("move_forward")
	await _until(func() -> bool: return p.global_position.z <= 0.6)
	await _tap("jump")
	landings = 0
	var dip := 0.0
	await _until(func() -> bool: return landings > 0, 300)
	check.ok("landing: on the moving roof", p.ground == roof and p.alive)
	var at_landing := p.surface_speed
	check.close("landing: velocity becomes relative to the new surface (%.1f world on a 5 m/s roof is %.1f)" % [t.run_speed, t.run_speed - 5.0], at_landing, t.run_speed - 5.0, t.ground_accel() * T + 0.05)
	await lab.ticks(2)
	check.at_least("landing: no stun, the next ticks already accelerate", p.surface_speed, at_landing + 1.0)
	for i in 30:
		await physics_frame
		dip = maxf(dip, lab.camera.dip)
	check.close("landing: %.1f m/s on the new roof, %.1f in the world" % [t.run_speed, t.run_speed + 5.0], _fwd(), t.run_speed + 5.0, 0.15)
	check.ok("landing: camera dips 0.08 to 0.20 m by fall speed", dip >= 0.08 and dip <= 0.20, "%.3f at %.1f m/s" % [dip, p.fall_speed])
	await _done()
	# A touchdown with no key held stops within about 0.8 m; a held direction or slide keeps the run.
	for case: Array in [["none", 0], ["none", 4], ["move_forward", 0], ["slide", 0]]:
		_floor()
		_spawn()
		await _settle()
		p.flow = int(case[1])
		await _run_up(90)
		await _tap("jump")
		lab.release("move_forward")
		await lab.ticks(10)
		if case[0] != "none":
			lab.hold(case[0])
		landings = 0
		await _until(func() -> bool: return landings > 0, 300)
		var from := p.global_position
		await lab.ticks(40)
		var rolled := from.distance_to(p.global_position)
		if case[0] == "none" and t.preset == "loose":
			var speed := t.top_speed(int(case[1]))
			check.close("neutral Loose landing coasts for a moment", lab.hspeed(), maxf(0.0, speed - 41 * T * t.run_speed / 0.4), 0.35)
		elif case[0] == "none":
			check.ok("touchdown with no key held (%.2f m/s): stopped within about 0.8 m" % t.top_speed(int(case[1])), lab.hspeed() < 0.001 and rolled <= 0.8 + t.top_speed(int(case[1])) * T + 0.07, "%.3f m" % rolled)
		else:
			check.at_least("touchdown holding %s: the run is kept (m/s)" % case[0], lab.hspeed(), t.run_speed - 1.0)
		await _done()

func _thrown() -> void:
	_floor()
	_spawn()
	await _settle()
	p.throw(Vector3(8, 0, 0))
	await lab.ticks(1)
	check.close("thrown: you take the impulse", p.linear_velocity.x, 8.0, 0.01)
	check.ok("thrown: for 0.3 s", throws == 1 and p.thrown_time > 0.28 and p.thrown_time <= 0.3)
	lab.hold("move_left")
	await lab.ticks(12)
	check.close("thrown: air steering is 40 %% (%.2f m/s against the motion in 12 ticks, not %.2f)" % [t.air_control_against() * 0.04, t.air_control_against() * 0.1], 8.0 - p.linear_velocity.x, t.air_control_against() * 0.04, 0.1)
	lab.release("move_left")
	await lab.ticks(50)
	check.close("thrown: the ground has you again afterwards", lab.hspeed(), 0.0, 0.001)
	await _done()
	_floor()
	_spawn()
	await _settle()
	var body := lab.sled(Vector3(-8, 3.2, 0), Vector3(2, 3, 6), Vector3(12, 0, 0), 6000.0)
	await _until(func() -> bool: return throws > 0, 200)
	await lab.ticks(3)
	check.ok("thrown by a moving body: at its speed, alive", throws == 1 and p.alive and p.linear_velocity.x >= 11.0, "%.2f m/s" % p.linear_velocity.x)
	check.at_most("thrown by a moving body: never inside it (m)", Lab.depth_inside(p, body), 0.02)
	await _done()

## A ceiling cancels upward speed (it does not kill, it does not throw), and a
## surface profile changes only the sustained brake and the slide's friction.
func _ceiling_and_surfaces() -> void:
	_floor()
	var slab := lab.floor_box(Vector3(0, 4.0, 0), Vector3(8, 1.0, 8))        # underside 3.0 m up: 1.2 m above the head
	_spawn()
	await _settle()
	_press("jump")
	var ys: Array[float] = []
	var vys: Array[float] = []
	var deep := 0.0
	for i in 70:
		await physics_frame
		if i == 1:
			_press("jump", false)
		ys.append(p.global_position.y)
		vys.append(p.linear_velocity.y)
		deep = maxf(deep, Lab.depth_inside(p, slab))
	var top := ys.find(ys.max())
	check.close("a ceiling 1.2 m above the head stops the jump there (feet height, m)", ys[top], 1.2, 0.03)
	check.ok("a ceiling cancels upward speed: falling from the next ticks on, not held against it", vys[top + 2] <= 0.0 and ys[top + 12] < ys[top] - 0.1, "%.2f m/s two ticks later, %.3f m lower after 0.1 s" % [vys[top + 2], ys[top] - ys[top + 12]])
	check.ok("a ceiling is not a throw, a crush or a death", p.alive and throws == 0 and deep <= 0.02 and p.on_ground, "depth %.3f" % deep)
	await _done()
	# The same stop and slide on an ordinary floor and on an "ice" profile.
	var stop := {}
	var slide_loss := {}
	var catch := {}
	for icy: bool in [false, true]:
		var floor := lab.floor_box(Vector3(0, 0, -300), Vector3(60, 1, 800))
		if icy:
			floor.set_meta("surface", {"brake": 0.15, "slide_friction": 0.2})
		_spawn()
		await _settle()
		await _run_up(60)
		lab.release("move_forward")
		var from := p.global_position.z
		await lab.ticks(180)
		stop[icy] = from - p.global_position.z
		await _run_up(60)
		check.near("surface profile%s: top speed is %.1f m/s all the same" % [" (ice)" if icy else "", t.run_speed], _fwd(), t.run_speed, 0.01)
		lab.release("move_forward")
		lab.hold("slide")
		await lab.ticks(3)
		var v0 := _fwd()
		await lab.ticks(60)
		slide_loss[icy] = v0 - _fwd()
		lab.release("slide")
		await lab.ticks(200)
		await _run_up(60)
		await _tap("jump")
		lab.release("move_forward")
		landings = 0
		await _until(func() -> bool: return landings > 0, 300)
		from = p.global_position.z
		await lab.ticks(60)
		catch[icy] = from - p.global_position.z
		await _done()
	var stop_m := t.run_speed * t.run_speed / (2.0 * t.stop_decel())
	check.close("surface profile: the no-input stop from %.1f m/s takes %.2f m on an ordinary floor" % [t.run_speed, stop_m], stop[false], stop_m, 0.12 * t.run_speed / 10.0)
	check.close("surface profile: ...and %.1f m on ice (brake 0.15)" % (stop_m / 0.15), stop[true], stop_m / 0.15, 0.4 * t.run_speed / 10.0)
	check.close("surface profile: a slide loses %.2f m/s in 0.5 s on an ordinary floor" % (t.slide_friction() * 0.5), slide_loss[false], t.slide_friction() * 0.5, 0.03)
	check.close("surface profile: ...and %.2f m/s on ice (slide friction 0.2)" % (t.slide_friction() * 0.1), slide_loss[true], t.slide_friction() * 0.1, 0.02)
	if t.preset == "loose":
		check.close("neutral Loose landing coasts on either surface", catch[false], t.run_speed * 0.2, 0.25)
		check.close("ice gives the same Loose landing", catch[true], catch[false], 0.05)
	else:
		check.ok("surface profile: the no-input touchdown catch is the same on both (within 0.95 m)", catch[false] <= 0.95 and catch[true] <= 0.95 and absf(float(catch[false]) - float(catch[true])) < 0.05, "%.2f m and %.2f m" % [catch[false], catch[true]])

func _ramp(deg: float) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.STATIC_SAFE
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 0.5, 60)
	cs.shape = box
	b.add_child(cs)
	lab.add_child(b)
	var basis := Basis(Vector3.RIGHT, deg_to_rad(deg))
	b.global_transform = Transform3D(basis, -basis.z * 30.0 - basis.y * 0.25)       # its low edge at the origin, rising toward -Z

func _slopes() -> void:
	check.fact("steepest_slope_deg", snappedf(rad_to_deg(acos(Player.WALKABLE_NORMAL_Y)), 0.1))
	# The ramp is 60 m long: start high enough up it that the measured stretch fits at any run speed.
	for deg: float in [30.0, 40.0, 50.0]:
		lab.floor_box(Vector3(0, 0, 15), Vector3(20, 1, 30))
		_ramp(deg)
		_spawn(Vector3(0, 0, 8))
		await _settle()
		lab.hold("move_forward")
		if deg > 45.0:
			var highest := 0.0
			var stood := false
			for i in 480:
				await physics_frame
				highest = maxf(highest, p.global_position.y)
				stood = stood or (p.on_ground and p.global_position.y > 0.3)
			check.ok("slopes: %.0f° is too steep to stand on or run up (the limit is 45°)" % deg, not stood and highest < 1.6 and p.global_position.y < 1.0, "highest %.2f, ends at %.2f" % [highest, p.global_position.y])
			await _done()
			continue
		var climbed := await _until(func() -> bool: return p.global_position.y > 1.0, 360) < 360
		await lab.ticks(20)
		var a := p.global_position
		await lab.ticks(30)
		var b := p.global_position
		check.ok("slopes: on a %.0f° slope you stay on the ground" % deg, climbed and p.on_ground)
		var run := t.run_speed
		check.close("slopes: run speed along a %.0f° slope is still %.1f m/s" % [deg, run], a.distance_to(b) / (30.0 * T), run, 0.15)
		check.close("slopes: ...so the climb is %.2f m/s" % (run * sin(deg_to_rad(deg))), (b.y - a.y) / (30.0 * T), run * sin(deg_to_rad(deg)), 0.15)
		_press("jump")
		var v := await _await_jump("jump")
		_press("jump", false)
		check.close("take-off from a %.0f° slope keeps the climb: %.1f m/s up" % [deg, t.jump_speed + run * sin(deg_to_rad(deg))], v.y + t.gravity_up * T * 0.5, t.jump_speed + run * sin(deg_to_rad(deg)), 0.25)
		await _done()

## No movement state sets the position or switches collision off: the only
## thing the controller writes is a velocity. (The stress test checks the same
## at run time; this reads the source.)
func _no_position_writes() -> void:
	var text := FileAccess.get_file_as_string("res://src/player.gd")
	var bad: Array[String] = []
	var in_init := false
	var patterns := ["global_position =", "global_transform =", "state.transform =", ".origin =", "global_position +=", "position +=",
		"move_and_collide", "move_and_slide", "set_global_position", "collision_layer =", "collision_mask =", ".disabled =", "set_collision_", "freeze =", "custom_integrator = false"]
	for raw in text.split("\n"):
		var line := raw.split("#")[0].strip_edges()
		if line.begins_with("func "):
			in_init = line.begins_with("func _init(") or line.begins_with("func _ready(")
		if in_init or line == "":
			continue
		for pat: String in patterns:
			if line.contains(pat):
				bad.append(line)
		if line.contains("position =") or line.contains("transform ="):
			# The capsule's own shape moves down when crouching, and a shape query is aimed; nothing else.
			if not (line.begins_with("_shape_node.position.y =") or line.begins_with("_stand_query.transform =") or line.begins_with("_room_query.transform =")):
				bad.append(line)
	check.ok("no movement state sets the position or skips collision (source of src/player.gd)", bad.is_empty(), str(bad))
	check.ok("the controller's output is a velocity", text.contains("state.linear_velocity = v"))
