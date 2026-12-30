## Pins every number of the powers, tools and pickups (src/abilities/
## ability_data.gd, and the design's "Progression") against the real ability
## system on the real controller, pressed through the real input actions, the
## way tests/movement_table.gd pins the movement table. Change a number in the
## data file, in the document and here together.
##
## Everything is counted in physics ticks and read from the game state;
## forward is -Z (yaw 0). Truck Call needs a road and traffic, so it runs in
## the real game on fixture track A.
extends SceneTree

const T := 1.0 / 120.0

## A real vehicle body held at a set velocity.
class Puppet extends Vehicle:
	var held := Vector3.ZERO
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		state.linear_velocity = held
		state.angular_velocity = Vector3.ZERO

## Something a Pulse shot trips.
class Switch extends Area3D:
	var hits := 0
	func pulse_hit(_at: Vector3, _direction: Vector3) -> void:
		hits += 1

## A hazard that can be frozen.
class Stopper extends Node:
	var frozen := false
	func set_frozen(on: bool) -> void:
		frozen = on

var lab: Lab
var check: Check
var p: Player
var ab: Abilities
var used: Array[String] = []
var refused: Array[String] = []
var sounds: Array[String] = []
var used_frame := 0
var ready_frame := 0
var frames_drawn := 0

func _initialize() -> void:
	await process_frame
	check = Check.new("abilities")
	Tuning.pin(Tuning.of("first"))      # the powers' numbers below are the first build's (AbilityData.run_scale 1.0)
	lab = Lab.make(self)
	process_frame.connect(func() -> void: frames_drawn += 1)
	_data()
	await _air_dash()
	await _spring_heels()
	await _jet_burst()
	await _grapple()
	await _slow_motion()
	await _pulse_launcher()
	await _stomp()
	await _airbag()
	await _pickups()
	await _cues_and_sounds()
	await _tricks()
	lab.queue_free()
	await physics_frame
	await _truck_call()
	_no_position_writes()
	Engine.time_scale = 1.0
	check.finish(self)

# --- helpers --------------------------------------------------------------

func _floor(layer := Layers.STATIC_SAFE) -> void:
	lab.floor_box(Vector3(0, 0, -300), Vector3(60, 1, 800), layer)

func _spawn(feet: Vector3, velocity: Vector3, power: String, tool: String) -> void:
	p = lab.spawn_player(feet, 0.0, velocity)
	ab = Abilities.new()
	lab.add_child(ab)
	ab.equip(power, tool)
	ab.bind(p)
	used.clear()
	refused.clear()
	sounds.clear()
	ab.used.connect(func(_slot: String, id: String) -> void:
		used.append(id)
		used_frame = Engine.get_physics_frames())
	ab.refused.connect(func(_slot: String, _id: String, why: String) -> void: refused.append(why))
	ab.became_ready.connect(func(_slot: String, _id: String) -> void: ready_frame = Engine.get_physics_frames())
	ab.sound.connect(func(event: String) -> void: sounds.append(event))

func _press(action: String, pressed := true) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)

## Press an action through the input path. True when the ability system used
## something for it; false when it refused or did not answer.
func _use(action: String) -> bool:
	var n := used.size()
	var r := refused.size()
	_press(action)
	for i in 8:
		await physics_frame
		if used.size() > n or refused.size() > r:
			break
	_press(action, false)
	return used.size() > n

func _until(cond: Callable, limit := 600) -> int:
	var n := 0
	while not cond.call() and n < limit:
		await physics_frame
		n += 1
	return n

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

## Turn the view to look at a point.
func _aim(at: Vector3) -> void:
	var d := (at - ab.eye()).normalized()
	lab.look(atan2(-d.x, -d.z))
	lab.camera.pitch = asin(d.y)
	p.pitch = lab.camera.pitch

## Ticks from the last use until the slot came off its cooldown.
func _cooldown_ticks(limit: int) -> int:
	ready_frame = 0
	await _until(func() -> bool: return ready_frame > 0, limit)
	return ready_frame - used_frame

func _done() -> void:
	lab.release_all()
	for a in ["jump", "ability", "tool", "fire", "use_pickup"]:
		_press(a, false)
	Engine.time_scale = 1.0
	await lab.clear()

func _puppet(kind: String, at: Vector3, velocity := Vector3.ZERO) -> Puppet:
	var v := Puppet.new()
	v.build(kind)
	v.gravity_scale = 0.0
	v.held = velocity
	lab.add_child(v)
	v.global_position = at
	v.linear_velocity = velocity
	v.reset_physics_interpolation()
	return v

func _crate(at: Vector3, floating := false) -> RigidBody3D:
	var c := RigidBody3D.new()
	c.mass = 150.0
	c.gravity_scale = 0.0 if floating else 1.0
	c.collision_layer = Layers.WRECKS
	c.collision_mask = Layers.VEHICLE_MASK
	c.add_to_group("cargo")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 1.3
	cs.shape = box
	c.add_child(cs)
	lab.add_child(c)
	c.global_position = at
	return c

# --- the data file ------------------------------------------------------------

func _data() -> void:
	var d := AbilityData.POWERS
	check.ok("data: Air Dash +12 m/s, 4 s", is_equal_approx(d.air_dash.speed, 12.0) and is_equal_approx(d.air_dash.cooldown, 4.0))
	check.ok("data: Spring Heels 16 m/s up, 7 s", is_equal_approx(d.spring_heels.up, 16.0) and is_equal_approx(d.spring_heels.cooldown, 7.0))
	check.ok("data: Jet Burst 1.4 s of lift, 10 s", is_equal_approx(d.jet_burst.seconds, 1.4) and is_equal_approx(d.jet_burst.cooldown, 10.0))
	check.ok("data: Grapple within 45 m, 8 s", is_equal_approx(d.grapple.range, 45.0) and is_equal_approx(d.grapple.cooldown, 8.0))
	var t := AbilityData.TOOLS
	check.ok("data: Slow Motion 2.5 game seconds at 45 %, 14 s", is_equal_approx(t.slow_motion.seconds, 2.5) and is_equal_approx(t.slow_motion.scale, 0.45) and is_equal_approx(t.slow_motion.cooldown, 14.0))
	check.ok("data: Pulse Launcher 3 shots, 6 s each", int(t.pulse_launcher.charges) == 3 and is_equal_approx(t.pulse_launcher.recharge, 6.0))
	check.ok("data: Stomp bounces you 12 m/s up, 9 s", is_equal_approx(t.stomp.bounce, 12.0) and is_equal_approx(t.stomp.cooldown, 9.0))
	check.ok("data: Airbag 20 s, Truck Call 25 s", is_equal_approx(t.airbag.cooldown, 20.0) and is_equal_approx(t.truck_call.cooldown, 25.0))
	check.ok("data: a bounced vehicle stays under the 4 m/s that wrecks it", float(t.stomp.vehicle_bounce) < Vehicle.WRECK_DELTA_V - 1.0)
	var k := AbilityData.PICKUPS
	check.ok("data: Nitro +11 m/s, Shield 6 s, Coin Magnet 10 s, Freeze 3 s",
		is_equal_approx(k.nitro.speed, 11.0) and is_equal_approx(k.shield.seconds, 6.0) and is_equal_approx(k.coin_magnet.seconds, 10.0) and is_equal_approx(k.freeze.seconds, 3.0))
	check.ok("data: owned from the start: Air Dash and Slow Motion, and they are the starting loadout",
		AbilityData.START_ITEMS == ["air_dash", "slow_motion"] and AbilityData.START_LOADOUT == {"ability": "air_dash", "tool": "slow_motion"})
	check.ok("data: four powers, five tools, four pickups", d.size() == 4 and t.size() == 5 and k.size() == 4)
	# A faster movement preset may scale what follows the run speed; nothing else.
	AbilityData.run_scale = 1.25
	var dash := AbilityData.tuned("air_dash")
	var heels := AbilityData.tuned("spring_heels")
	AbilityData.run_scale = 1.0
	check.ok("data: at run scale 1.25 the dash adds 15 m/s, with the same cooldown; Spring Heels is the same", is_equal_approx(dash.speed, 15.0) and is_equal_approx(dash.cooldown, 4.0) and heels == d.spring_heels)
	check.ok("data: at run scale 1 every number is as written", AbilityData.tuned("air_dash") == d.air_dash and AbilityData.tuned("nitro") == k.nitro)

# --- powers ---------------------------------------------------------------------

func _air_dash() -> void:
	_floor()
	# In the air with speed a roof gave, looking 34 degrees left and steeply up.
	_spawn(Vector3(0, 60, 0), Vector3(3, 4, -8), "air_dash", "slow_motion")
	var dir := Vector3(0.0, 1.0, -1.0).normalized().rotated(Vector3.UP, 0.6)
	_aim(ab.eye() + dir * 10.0)
	await lab.ticks(4)
	var before := p.linear_velocity
	var f0 := Engine.get_physics_frames()
	var fired := await _use("ability")
	var n := Engine.get_physics_frames() - f0
	var dv := p.linear_velocity - before + Vector3.UP * Player.GRAVITY_RISING * T * float(n)
	check.ok("Air Dash: Shift fires it", fired and used == ["air_dash"], str(used))
	check.close("Air Dash: diagonal aim adds 12 m/s to the inherited velocity", (dv - dir * 12.0).length(), 0.0, 0.01)
	check.close("Air Dash: the camera's dash kick shows for 0.35 s", p.powers.boost_time, 0.35 - T * float(Engine.get_physics_frames() - used_frame), 0.01)
	var h1 := _flat(p.linear_velocity)
	fired = await _use("ability")
	check.ok("Air Dash: a second press inside the cooldown does nothing", not fired and refused == ["cooling"] and _flat(p.linear_velocity).is_equal_approx(h1), str(refused))
	await lab.ticks(40)
	check.close("Air Dash: no decay in the air (speed kept for 0.4 s more)", _flat(p.linear_velocity).length(), h1.length(), 0.001)
	check.ok("Air Dash: 4 s cooldown (480 ticks from the press to ready)", absi(await _cooldown_ticks(600) - 480) <= 1, str(ready_frame - used_frame))
	fired = await _use("ability")
	check.ok("Air Dash: and then it fires again", fired and used.size() == 2)
	await _done()
	# At full upward aim a falling runner can recover. Looking down spends
	# the same burst on a dive. Both still carry their original roof speed.
	for angle: float in [PlayerCamera.PITCH_LIMIT, -PI / 4.0]:
		_spawn(Vector3(0, 60, 0), Vector3(3, -2, -8), "air_dash", "slow_motion")
		var aim := Vector3(0, sin(angle), -cos(angle))
		_aim(ab.eye() + aim * 10.0)
		await lab.ticks(4)
		before = p.linear_velocity
		await _use("ability")
		check.close("Air Dash: aimed horizontal change at %d degrees" % roundi(rad_to_deg(angle)),
				_flat(p.linear_velocity - before - aim * 12.0).length(), 0.0, 0.01)
		check.ok("Air Dash: full up reverses a fall, down accelerates it",
				p.linear_velocity.y > 7.0 if angle > 0.0 else p.linear_velocity.y < -10.0, str(p.linear_velocity))
		await _done()
	# On a surface: the dash is over-speed, and bleeds like any other.
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "air_dash", "slow_motion")
	lab.hold("move_forward")
	await lab.ticks(60)
	await _use("ability")
	var v0 := -p.linear_velocity.z
	check.close("Air Dash on a roof: 10 + 12 = 22 m/s", v0 + Player.OVERSPEED_BLEED * T * float(Engine.get_physics_frames() - used_frame), 22.0, 0.15)
	await lab.ticks(60)
	check.close("Air Dash on a roof: held forward, the extra bleeds at the table's 6 m/s²", v0 + p.linear_velocity.z, 3.0, 0.1)
	check.ok("Air Dash on a roof: still on it", p.on_ground)
	await _done()

func _spring_heels() -> void:
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "spring_heels", "slow_motion")
	lab.hold("move_forward")
	await lab.ticks(60)
	var fired := await _use("ability")
	var top := p.linear_velocity.y + Player.GRAVITY_RISING * T * (float(Engine.get_physics_frames() - used_frame) - 0.5)
	check.ok("Spring Heels: Shift fires it from a roof", fired and not p.on_ground)
	check.close("Spring Heels: 16 m/s up", top, 16.0, 0.05)
	check.close("Spring Heels: the run's 10 m/s is kept", -p.linear_velocity.z, 10.0, 0.1)
	lab.release("move_forward")
	var apex := [0.0]
	await _until(func() -> bool:
		apex[0] = maxf(apex[0], p.global_position.y)
		return p.on_ground, 400)
	check.near("Spring Heels: apex 5.82 m (16² / 44)", apex[0], 5.82, 0.02)
	check.ok("Spring Heels: 7 s cooldown (840 ticks)", absi(await _cooldown_ticks(900) - 840) <= 1, str(ready_frame - used_frame))
	await _done()
	_floor()
	_spawn(Vector3(0, 60, 0), Vector3(0, -12, -6), "spring_heels", "slow_motion")
	await lab.ticks(4)
	await _use("ability")
	check.close("Spring Heels in the air: a 12 m/s fall becomes 16 m/s up", p.linear_velocity.y + Player.GRAVITY_RISING * T * float(Engine.get_physics_frames() - used_frame), 16.0, 0.05)
	check.ok("Spring Heels in the air: the double jump is still in hand, the 6 m/s forward kept", p.double_jump_available() and absf(p.linear_velocity.z + 6.0) < 0.01)
	await _done()

func _jet_burst() -> void:
	_floor()
	_spawn(Vector3(0, 80, 0), Vector3(0, -6, -10), "jet_burst", "slow_motion")
	await lab.ticks(4)
	await _use("ability")
	var vys: Array[float] = []
	var thrust_ticks := 0
	for i in 260:
		vys.append(p.linear_velocity.y)
		if p.powers.lift_time > 0.0:
			thrust_ticks = i + 1
		await physics_frame
	var after := Engine.get_physics_frames() - 260 - used_frame       # ticks of thrust already run when the record began
	check.near("Jet Burst: the thrust is 30 m/s² (a fall turned in 10 ticks)", (vys[10] - vys[0]) / (10.0 * T), 30.0, 0.01)
	check.close("Jet Burst: it holds a 3 m/s rise", vys[80], 3.0, 0.001)
	check.ok("Jet Burst: 1.4 s of lift (168 ticks)", absi(thrust_ticks + after - 168) <= 1, str(thrust_ticks + after))
	check.close("Jet Burst: then gravity is back (22 m/s² rising)", (vys[thrust_ticks + 2] - vys[thrust_ticks + 8]) / (6.0 * T), 22.0, 0.3)
	check.close("Jet Burst: the 10 m/s forward is untouched", -p.linear_velocity.z, 10.0, 0.001)
	check.ok("Jet Burst: 10 s cooldown (1,200 ticks)", absi(await _cooldown_ticks(1300) - 1200) <= 1, str(ready_frame - used_frame))
	await _done()
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "jet_burst", "slow_motion")
	await lab.ticks(10)
	await _use("ability")
	await _until(func() -> bool: return p.powers.lift_time <= 0.0, 300)
	check.ok("Jet Burst from a roof: it lifts off and climbs about 4 m in its 1.4 s", p.global_position.y > 3.6 and p.global_position.y < 4.3 and not p.on_ground, "%.2f m" % p.global_position.y)
	await _done()

func _grapple() -> void:
	_floor()
	var sled := lab.sled(Vector3(0, 3, -30), Vector3(4, 3, 10), Vector3(0, 0, -15))
	sled.set_meta("tops", [{"name": "top", "x0": -2.0, "x1": 2.0, "z0": -5.0, "z1": 5.0, "y0": 1.5, "y1": 1.5}])
	_spawn(Vector3.ZERO, Vector3.ZERO, "grapple", "slow_motion")
	var ends: Array[String] = []
	p.pull_ended.connect(func(why: String) -> void: ends.append(why))
	await lab.ticks(10)
	_aim(sled.global_position + Vector3(0, 0.5, 5.0))            # its back face
	var from := sled.global_position.distance_to(p.global_position)
	var fired := await _use("ability")
	check.ok("Grapple: Shift hooks a moving body %.0f m away (within 45 m)" % from, fired and p.powers.pulling)
	var fastest := 0.0
	var arrive_speed := INF
	for i in 400:
		await physics_frame
		var rel := (p.linear_velocity - sled.held).length()
		if p.powers.pulling:
			fastest = maxf(fastest, rel)
			arrive_speed = rel
		elif p.on_ground:
			break
	check.near("Grapple: reeled in at 24 m/s relative to what was hooked", fastest, 24.0, 0.03)
	check.ok("Grapple: the line lets go on arrival", ends == ["arrived"], str(ends))
	check.at_most("Grapple: ...by then eased to about 6 m/s (m/s)", arrive_speed, 8.0)
	check.ok("Grapple: and you land on what you hooked", p.on_ground and p.ground == sled and p.alive, "ground %s" % str(p.ground))
	check.ok("Grapple: 8 s cooldown (960 ticks)", absi(await _cooldown_ticks(1000) - 960) <= 1, str(ready_frame - used_frame))
	await _done()
	# Too far, and the road: no anchor, and the cooldown is not spent.
	_floor(Layers.DEADLY)
	lab.floor_box(Vector3(0, 0.2, 0), Vector3(3, 0.2, 3))
	var far := lab.floor_box(Vector3(0, 8, -52), Vector3(6, 6, 2))
	_spawn(Vector3(0, 0.2, 0), Vector3.ZERO, "grapple", "slow_motion")
	await lab.ticks(10)
	_aim(far.global_position)
	var fired_far := await _use("ability")
	_aim(Vector3(0, 0, -12))
	var fired_road := await _use("ability")
	check.ok("Grapple: nothing to hook beyond 45 m, and the road is no anchor; neither spends the cooldown",
		not fired_far and not fired_road and refused == ["no anchor", "no anchor"] and is_zero_approx(ab.cooldown.ability), str(refused))
	await _done()
	# Jump lets go, and that is all the press does.
	_floor()
	var wall := lab.floor_box(Vector3(0, 12, -40), Vector3(8, 12, 2))
	_spawn(Vector3.ZERO, Vector3.ZERO, "grapple", "slow_motion")
	ends.clear()
	p.pull_ended.connect(func(why: String) -> void: ends.append(why))
	var jumps: Array[String] = []
	p.jumped.connect(func(how: String) -> void: jumps.append(how))
	await lab.ticks(10)
	_aim(wall.global_position + Vector3(0, -3, 1))
	await _use("ability")
	await lab.ticks(30)
	var on_line := p.powers.pulling
	_press("jump")
	await lab.ticks(3)
	_press("jump", false)
	check.ok("Grapple: jump lets go of the line, and spends nothing else", on_line and ends == ["let go"] and jumps.is_empty() and p.double_jump_available(), "%s %s" % [str(ends), str(jumps)])
	await _done()

# --- tools ----------------------------------------------------------------------

func _slow_motion() -> void:
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "air_dash", "slow_motion")
	await lab.ticks(10)
	var fired := await _use("tool")
	check.ok("Slow Motion: the right mouse button starts it", fired and ab.active("slow_motion"))
	check.close("Slow Motion: the world runs at 45 %", Engine.time_scale, 0.45, 0.0001)
	check.ok("Slow Motion: 54 physics ticks a real second, each still 1/120 of a game second", Engine.physics_ticks_per_second == 54 and is_equal_approx(get_root().get_physics_process_delta_time(), T), "%d ticks, %.6f s" % [Engine.physics_ticks_per_second, get_root().get_physics_process_delta_time()])
	var drawn := frames_drawn
	var ticks := await _until(func() -> bool: return not ab.active("slow_motion"), 400)
	var total := Engine.get_physics_frames() - used_frame
	check.ok("Slow Motion: 2.5 game seconds (300 ticks)", absi(total - 300) <= 1, str(total))
	check.near("Slow Motion: those ticks took 1 / 0.45 as many drawn frames", float(frames_drawn - drawn) / float(ticks), 1.0 / 0.45, 0.03)
	check.ok("Slow Motion: then the world is back at full speed, 120 ticks a second", is_equal_approx(Engine.time_scale, 1.0) and Engine.physics_ticks_per_second == 120, "%.2f, %d" % [Engine.time_scale, Engine.physics_ticks_per_second])
	check.ok("Slow Motion: 14 s cooldown from the press (1,680 ticks)", absi(await _cooldown_ticks(1500) - 1680) <= 1, str(ready_frame - used_frame))
	await _use("tool")
	ab.set_world_paused(true)
	var paused_scale := Engine.time_scale
	ab.set_world_paused(false)
	check.ok("Slow Motion: a pause gives the clock back and a resume takes it again", is_equal_approx(paused_scale, 1.0) and is_equal_approx(Engine.time_scale, 0.45))
	ab.reset()
	check.ok("Slow Motion: a restart ends it", is_equal_approx(Engine.time_scale, 1.0) and not ab.active("slow_motion"))
	await _done()

func _pulse_launcher() -> void:
	_floor()
	var crate := _crate(Vector3(0, 1.6, -12), true)        # hanging in the air: nothing but the shot moves it
	var heavy := lab.sled(Vector3(6, 3, -20), Vector3(3, 3, 3), Vector3.ZERO)
	var switch := Switch.new()
	switch.collision_layer = Layers.TRIGGERS
	switch.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	switch.add_child(cs)
	lab.add_child(switch)
	switch.global_position = Vector3(-6, 3, -20)
	var beyond := _crate(Vector3(8, 0.65, -75))
	_spawn(Vector3.ZERO, Vector3.ZERO, "air_dash", "pulse_launcher")
	var hit: Array = []
	ab.pulse_hit.connect(func(target: Object, _at: Vector3) -> void: hit.append(target))
	await lab.ticks(40)
	check.ok("Pulse Launcher: three shots in hand", ab.charges == 3 and ab.cue("tool").max_charges == 3)
	_aim(crate.global_position)
	var fired := await _use("fire")
	var first_shot := used_frame
	var speed := crate.linear_velocity.length()
	check.ok("Pulse Launcher: the left mouse button fires", fired and ab.charges == 2)
	check.close("Pulse Launcher: a 150 kg crate is knocked away at 4 m/s (600 N·s)", speed, 4.0, 0.3)
	check.ok("Pulse Launcher: knocked along the shot", crate.linear_velocity.z < -3.0, str(crate.linear_velocity))
	check.ok("Pulse Launcher: a shot fired standing still pays no trick", ab.tricks.paid.is_empty())
	_aim(switch.global_position)
	await _use("tool")
	check.ok("Pulse Launcher: the right mouse button fires too; a switch is tripped", switch.hits == 1 and ab.charges == 1)
	_aim(heavy.global_position)
	await _use("fire")
	check.ok("Pulse Launcher: a heavy body is hit and not moved", hit.size() == 3 and hit[2] == heavy and heavy.linear_velocity.length() < 0.01 and ab.charges == 0)
	fired = await _use("fire")
	check.ok("Pulse Launcher: no fourth shot", not fired and refused == ["empty"] and ab.cue("tool").state == "spent")
	var back: Array[int] = []
	var have := 0
	for i in 2200:
		await physics_frame
		if ab.charges > have:
			have = ab.charges
			back.append(Engine.get_physics_frames() - first_shot)
	check.ok("Pulse Launcher: the shots come back one at a time, 6 s each (720, 1,440, 2,160 ticks after the first shot)",
		back.size() == 3 and absi(back[0] - 720) <= 1 and absi(back[1] - 1440) <= 1 and absi(back[2] - 2160) <= 1, str(back))
	_aim(beyond.global_position)
	await _use("fire")
	check.ok("Pulse Launcher: reaches 60 m, not 75", hit.size() == 3 and beyond.linear_velocity.length() < 0.01, str(hit.size()))
	# Moving up the road, a hit pays the trick; the same target does not pay twice.
	var second := _crate(Vector3(3, 0.65, -40))
	await lab.ticks(60)
	lab.hold("move_forward")
	await lab.ticks(20)
	_aim(second.global_position)
	await _use("fire")
	_aim(second.global_position)
	await _use("fire")
	lab.release("move_forward")
	check.ok("Pulse Launcher: a hit while running forward pays PULSE HIT (75) once per target",
		ab.tricks.paid.size() == 1 and ab.tricks.paid[0].name == "pulse_hit" and int(ab.tricks.paid[0].points) == 75, str(ab.tricks.paid))
	await _done()
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "air_dash", "slow_motion")
	await lab.ticks(10)
	var fired_other := await _use("fire")
	check.ok("the left mouse button does nothing with another tool equipped", not fired_other and refused.is_empty() and used.is_empty())
	await _done()

func _stomp() -> void:
	_floor()
	var van := Vehicle.create("van")
	lab.add_child(van)
	van.global_position = Vector3(0, 0.05, 0)
	var near := Vehicle.create("van")
	lab.add_child(near)
	near.global_position = Vector3(6.5, 0.05, 0)
	var far := Vehicle.create("van")
	lab.add_child(far)
	far.global_position = Vector3(-8, 0.05, -45)
	await lab.ticks(120)
	_spawn(van.global_transform * van.stand_point() + Vector3.UP * 0.02, Vector3.ZERO, "air_dash", "stomp")
	await lab.ticks(20)
	var on_roof := await _use("tool")
	check.ok("Stomp: on a surface it does nothing and spends nothing", not on_roof and refused == ["on a surface"] and is_zero_approx(ab.cooldown.tool), str(refused))
	var stomps: Array = []
	ab.stomp_landed.connect(func(surface: Object, bounced: Array) -> void: stomps.append([surface, bounced, Engine.get_physics_frames()]))
	_press("jump")
	await lab.ticks(2)
	_press("jump", false)
	await _until(func() -> bool: return p.linear_velocity.y < 1.0 and not p.on_ground, 120)
	var fired := await _use("tool")
	var dive := p.linear_velocity.y
	check.ok("Stomp: in the air the right mouse button dives", fired and p.powers.diving)
	check.at_most("Stomp: straight down at 30 m/s at once (m/s)", dive, -30.0)
	var up := [0.0]
	var van_up := [0.0]
	var near_up := [0.0]
	var far_up := [0.0]
	await _until(func() -> bool:
		if not stomps.is_empty():
			up[0] = maxf(up[0], p.linear_velocity.y)
			van_up[0] = maxf(van_up[0], van.linear_velocity.y)
			near_up[0] = maxf(near_up[0], near.linear_velocity.y)
			far_up[0] = maxf(far_up[0], far.linear_velocity.y)
		return not stomps.is_empty() and Engine.get_physics_frames() - int(stomps[0][2]) > 12, 240)
	check.ok("Stomp: the landing is on the van", stomps.size() == 1 and stomps[0][0] == van, str(stomps.size()))
	check.close("Stomp: it bounces you 12 m/s up", up[0] + Player.GRAVITY_RISING * T * 0.5, 12.0, 0.05)
	check.ok("Stomp: the van under you and the one beside it hop at about 2.5 m/s; one 45 m away does not",
		van_up[0] > 1.5 and van_up[0] < 2.8 and near_up[0] > 1.5 and near_up[0] < 2.8 and far_up[0] < 0.3, "%.2f %.2f %.2f" % [van_up[0], near_up[0], far_up[0]])
	check.ok("Stomp: the landing pays STOMP (100)", ab.tricks.paid.size() == 1 and ab.tricks.paid[0].name == "stomp" and int(ab.tricks.paid[0].points) == 100, str(ab.tricks.paid))
	await _until(func() -> bool: return p.on_ground, 400)
	await lab.ticks(60)
	check.ok("Stomp: nobody is wrecked by it, and you are back on the roof", not van.is_wreck and not near.is_wreck and p.alive and p.ground == van, "%s %s" % [van.wreck_reason, near.wreck_reason])
	check.ok("Stomp: 9 s cooldown (1,080 ticks)", absi(await _cooldown_ticks(1100) - 1080) <= 1, str(ready_frame - used_frame))
	await _done()
	# Deadly ground is deadly, dive or not.
	_floor(Layers.DEADLY)
	_spawn(Vector3(0, 8, 0), Vector3.ZERO, "air_dash", "stomp")
	await lab.ticks(4)
	await _use("tool")
	await lab.ticks(60)
	check.ok("Stomp: a dive onto the road still ends the attempt", not p.alive and p.death_reason == "road", p.death_reason)
	await _done()

func _airbag() -> void:
	_floor(Layers.DEADLY)
	_spawn(Vector3(0, 3, 0), Vector3.ZERO, "air_dash", "airbag")
	var saves: Array[String] = []
	p.saved.connect(func(why: String) -> void: saves.append(why))
	check.ok("Airbag: armed, and no button to press", ab.cue("tool").state == "armed")
	await _until(func() -> bool: return not saves.is_empty(), 240)
	await physics_frame
	check.ok("Airbag: the first deadly touch bounces you (the game's 11 m/s save bounce) instead of killing",
		saves == ["road"] and p.alive and absf(p.linear_velocity.y - Player.SAVE_BOUNCE) < 1.0 and used == ["airbag"], "%s vy %.1f" % [str(saves), p.linear_velocity.y])
	check.close("Airbag: 20 s to recharge", float(ab.cooldown.tool), 20.0, 0.05)
	await _until(func() -> bool: return not p.alive, 600)
	check.ok("Airbag: the next touch, before it has recharged, kills", not p.alive and saves.size() == 1 and ab.cue("tool").state == "cooling")
	check.ok("Airbag: armed again 2,400 ticks after it went off", absi(await _cooldown_ticks(2500) - 2400) <= 1 and ab.cue("tool").state == "armed", str(ready_frame - used_frame))
	await _done()
	# Truck Call with no road to put a van on (the rest of it is in _truck_call).
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "air_dash", "truck_call")
	await lab.ticks(10)
	var called := await _use("tool")
	check.ok("Truck Call: with nowhere to put a van it is refused, and that costs nothing", not called and refused == ["no room"] and is_zero_approx(ab.cooldown.tool) and ab.cue("tool").state == "ready", str(refused))
	await _done()

# --- pickups ----------------------------------------------------------------------

func _pickups() -> void:
	_floor()
	_spawn(Vector3(0, 60, 0), Vector3(1, -12, -5), "air_dash", "slow_motion")       # falling before and after: one gravity to take out
	lab.look(0.3)
	lab.camera.pitch = 0.5
	p.pitch = 0.5
	await lab.ticks(4)
	var empty := await _use("use_pickup")
	check.ok("pickup slot: Q with nothing in it does nothing", not empty and refused == ["empty"])
	check.ok("pickup slot: it takes one pickup, and no second while it is full", ab.give_pickup("nitro") and not ab.give_pickup("shield") and ab.pickup == "nitro")
	var v0 := p.linear_velocity
	var f0 := Engine.get_physics_frames()
	var fired := await _use("use_pickup")
	var dv := p.linear_velocity - v0 + Vector3.UP * Player.GRAVITY_FALLING * T * float(Engine.get_physics_frames() - f0)
	var view := Basis.from_euler(Vector3(0.5, 0.3, 0.0), EULER_ORDER_YXZ) * Vector3.FORWARD
	check.ok("Nitro: Q uses it and empties the slot", fired and ab.pickup == "" and used == ["nitro"])
	check.near("Nitro: +11 m/s toward the view", dv.dot(view), 11.0, 0.005)
	check.close("Nitro: ...its pitch included, nothing sideways", (dv - view * dv.dot(view)).length(), 0.0, 0.02)
	await _done()
	# Shield: 6 s, and one hazard throw or one deadly touch.
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "air_dash", "slow_motion")
	var blocks: Array[String] = []
	ab.blocked.connect(func(id: String, what: String) -> void: blocks.append(id + ":" + what))
	await lab.ticks(10)
	ab.give_pickup("shield")
	await _use("use_pickup")
	var started := used_frame
	p.throw(Vector3(9, 6, 0))
	await lab.ticks(3)
	check.ok("Shield: it blocks one hazard throw", blocks == ["shield:throw"] and p.on_ground and lab.hspeed() < 0.01 and not ab.active("shield"), str(blocks))
	p.throw(Vector3(9, 6, 0))
	await lab.ticks(3)
	check.ok("Shield: ...and only one", blocks.size() == 1 and not p.on_ground and p.thrown_time > 0.0)
	await _done()
	_floor(Layers.DEADLY)
	_spawn(Vector3(0, 3, 0), Vector3.ZERO, "air_dash", "slow_motion")
	var saves: Array[String] = []
	p.saved.connect(func(why: String) -> void: saves.append(why))
	ab.give_pickup("shield")
	await _use("use_pickup")
	await _until(func() -> bool: return not saves.is_empty(), 240)
	check.ok("Shield: or one deadly touch, which bounces you", saves == ["road"] and p.alive and not ab.active("shield"))
	await _done()
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "air_dash", "slow_motion")
	await lab.ticks(10)
	ab.give_pickup("shield")
	await _use("use_pickup")
	started = used_frame
	await _until(func() -> bool: return not ab.active("shield"), 800)
	check.ok("Shield: unused, it lasts 6 s (720 ticks)", absi(Engine.get_physics_frames() - started - 720) <= 1, str(Engine.get_physics_frames() - started))
	ab.give_pickup("coin_magnet")
	await _use("use_pickup")
	started = used_frame
	await _until(func() -> bool: return not ab.active("coin_magnet"), 1300)
	check.ok("Coin Magnet: 10 s (1,200 ticks)", absi(Engine.get_physics_frames() - started - 1200) <= 1, str(Engine.get_physics_frames() - started))
	var stopper := Stopper.new()
	stopper.add_to_group("hazards")
	lab.add_child(stopper)
	ab.give_pickup("freeze")
	await _use("use_pickup")
	started = used_frame
	var frozen := ab.hazards_frozen and stopper.frozen
	await _until(func() -> bool: return not ab.hazards_frozen, 500)
	check.ok("Freeze: hazards stop for 3 s (360 ticks), then run again", frozen and not stopper.frozen and absi(Engine.get_physics_frames() - started - 360) <= 1, str(Engine.get_physics_frames() - started))
	await _done()

# --- what the HUD and the audio hear ----------------------------------------------

func _cues_and_sounds() -> void:
	_floor()
	_spawn(Vector3.ZERO, Vector3.ZERO, "air_dash", "slow_motion")
	var layer := CanvasLayer.new()
	lab.add_child(layer)
	var hud := AbilityHud.new()
	hud.abilities = ab
	layer.add_child(hud)
	await lab.ticks(10)
	await process_frame
	check.ok("HUD cue: a power that can be fired shows ready", ab.cue("ability").state == "ready" and hud.tiles.ability.state == "ready" and hud.tiles.ability.title == "Air Dash")
	check.ok("HUD cue: an empty pickup slot shows empty", hud.tiles.pickup.state == "empty")
	await _use("ability")
	await _use("ability")
	await process_frame
	await process_frame
	var cue := ab.cue("ability")
	check.ok("HUD cue: fired, it shows cooling with the seconds left of 4", cue.state == "cooling" and float(cue.left) > 3.8 and float(cue.left) < 4.0 and is_equal_approx(cue.total, 4.0) and hud.tiles.ability.state == "cooling", str(cue))
	await _use("tool")
	ab.give_pickup("freeze")
	await process_frame
	await process_frame
	await process_frame
	check.ok("HUD cue: a running tool shows active; a held pickup shows ready", hud.tiles.tool.state == "active" and hud.tiles.pickup.state == "ready" and hud.tiles.pickup.id == "freeze", str(hud.tiles))
	check.ok("HUD cue: the running effect and its seconds are named", hud.effects_text.begins_with("SLOW MOTION "), hud.effects_text)
	await _cooldown_ticks(600)
	check.ok("HUD cue: back to ready when the cooldown is over", ab.cue("ability").state == "ready")
	for event: String in ["power.air_dash", "refused", "tool.slow_motion", "pickup.take.freeze", "ready.ability"]:
		check.ok("sound hook: '%s' was announced" % event, sounds.has(event), str(sounds))
	await _done()

# --- scoring hooks ------------------------------------------------------------------

func _tricks() -> void:
	_floor()
	var vel := Vector3(0, 0, -20)
	var a := _puppet("van", Vector3(0, 0, 0), vel)
	var b := _puppet("van", Vector3(0, 0, -9.35), vel)
	var c := _puppet("van", Vector3(0, 0, -18.25), vel)
	_spawn(a.global_transform * Vector3(0, 3.21, 0.5), vel, "air_dash", "stomp")
	var names: Array[String] = []
	ab.tricks.trick.connect(func(n: String, points: int, _what: String, title: String) -> void: names.append("%s %d %s" % [n, points, title]))
	await lab.ticks(20)
	# 1. A jump and a dash forward onto the next van.
	await _dash_hop(0.0)
	check.ok("tricks: a hop made with the dash pays DASH HOP (50) on its landing", names == ["power_hop 50 DASH HOP"] and p.ground == b, "%s on %s" % [str(names), str(p.ground)])
	# 2. Back to the van behind: not forward, so nothing.
	await _cooldown_ticks(600)
	await _dash_hop(PI)
	check.ok("tricks: the same hop made backward pays nothing", names.size() == 1 and p.ground == a, "%s on %s" % [str(names), str(p.ground)])
	# 3. Forward again onto the van that paid 8 s ago: nothing yet.
	await _cooldown_ticks(600)
	await _dash_hop(0.0)
	check.ok("tricks: a vehicle that paid less than 10 s ago does not pay again", names.size() == 1 and p.ground == b, "%s on %s" % [str(names), str(p.ground)])
	# 4. On to a third van: a new encounter.
	await _cooldown_ticks(600)
	await _dash_hop(0.0)
	check.ok("tricks: the next vehicle does", names.size() == 2 and p.ground == c, "%s on %s" % [str(names), str(p.ground)])
	check.ok("tricks: the points carry the Flow multiplier in the hook's own total", ab.tricks.points == 50 + 50 * int(ab.tricks.paid[1].multiplier) and int(ab.tricks.paid[1].multiplier) >= 1, str(ab.tricks.points))
	# A plain hop pays no power trick.
	await _done()
	_floor()
	a = _puppet("van", Vector3(0, 0, 0), vel)
	b = _puppet("van", Vector3(0, 0, -7.5), vel)
	_spawn(a.global_transform * Vector3(0, 3.21, 1.5), vel, "air_dash", "stomp")
	await lab.ticks(20)
	lab.hold("move_forward")
	await lab.ticks(12)
	_press("jump")
	await lab.ticks(2)
	_press("jump", false)
	lab.release("move_forward")
	await _until(func() -> bool: return p.on_ground and p.ground == b, 200)
	check.ok("tricks: a hop without the power pays no power trick", ab.tricks.paid.is_empty() and p.ground == b, str(ab.tricks.paid))
	await _done()

## Stand, jump straight up, dash along `yaw`, land. (8.9 m over the roofs.)
func _dash_hop(yaw: float) -> void:
	lab.look(yaw)
	var was := p.ground
	_press("jump")
	await lab.ticks(2)
	_press("jump", false)
	await lab.ticks(3)
	await _use("ability")
	await _until(func() -> bool: return p.on_ground and p.ground != was, 200)
	await lab.ticks(30)

# --- Truck Call, in the real game ---------------------------------------------------

func _truck_call() -> void:
	var game: Game = load("res://main.tscn").instantiate()
	game.hosted = true
	game.loadout_override = {"ability": "air_dash", "tool": "truck_call"}
	root.add_child(game)
	await physics_frame
	game.load_track("a")
	await physics_frame
	var called: Array = []
	game.abilities.van_called.connect(func(v: Vehicle) -> void: called.append(v))
	var whys: Array[String] = []
	game.abilities.refused.connect(func(_slot: String, _id: String, why: String) -> void: whys.append(why))
	_press("tool")
	for i in 4:
		await physics_frame
	_press("tool", false)
	check.ok("Truck Call: nothing before the run has started", called.is_empty() and game.state == Game.State.READY)
	_press("slide")
	for i in 3:
		await physics_frame
	_press("slide", false)
	for i in 120:
		await physics_frame
	var ride := game.start_vehicle
	# The convoy is dense: the press is refused, and costs nothing, until a
	# lane has room for a van.
	var presses := 0
	var others: Array = []
	while called.is_empty() and presses < 80:
		others = game.traffic.vehicles.duplicate()
		_press("tool")
		for i in 4:
			await physics_frame
		_press("tool", false)
		for i in 4:
			await physics_frame
		presses += 1
	check.ok("Truck Call: the right mouse button calls a van", called.size() == 1 and game.abilities.uses.get("truck_call", 0) == 1, "%d presses %s" % [presses, str(whys.slice(0, 3))])
	check.ok("Truck Call: every press before that was refused for want of room, and cost nothing", whys.count("no room") == presses - 1 and not whys.has("cooling"), "%d presses, %d refused" % [presses, whys.size()])
	check.fact("truck_call_presses_until_room", presses)
	if called.size() == 1:
		var van: Vehicle = called[0]
		var ahead := van.s - game.player_s
		check.ok("Truck Call: 24 m ahead of you along the road, or as near that as there is room (18 to 36 m)", ahead > 16.5 and ahead < 37.5, "%.1f m" % ahead)
		check.ok("Truck Call: it appears above the road and falls", van.global_position.y > 1.0 and van.kind == "van", "%.2f" % van.global_position.y)
		check.close("Truck Call: at the speed of your ride (18 m/s here)", van.linear_velocity.length(), ride.speed, 1.5)
		var room := INF
		for o: Vehicle in others:
			if is_instance_valid(o) and absf(o.side - van.side) < 1.0:
				room = minf(room, absf(o.s - van.s) - o.half_length - van.half_length)
		check.at_least("Truck Call: 2 m of free road beyond both its bumpers (m)", room, 1.5)
		for i in 360:
			await physics_frame
		check.ok("Truck Call: it lands on its wheels and drives on, no wreck", not van.is_wreck and van.wheels_down == 4 and van.speed > 10.0 and absf(van.global_position.y) < 0.3,
			"wreck '%s' wheels %d speed %.1f y %.2f" % [van.wreck_reason, van.wheels_down, van.speed, van.global_position.y])
		check.close("Truck Call: 25 s cooldown", float(game.abilities.cooldown.tool), 25.0 - 364.0 * T, 0.1)
		_press("tool")
		for i in 4:
			await physics_frame
		_press("tool", false)
		check.ok("Truck Call: no second van inside the cooldown", called.size() == 1 and whys.has("cooling"), str(whys))
	# Slow Motion does not outlive the attempt it was used in.
	game.loadout_override = {"ability": "air_dash", "tool": "slow_motion"}
	game.restart_level()
	await physics_frame
	_press("slide")
	for i in 3:
		await physics_frame
	_press("slide", false)
	for i in 30:
		await physics_frame
	_press("tool")
	for i in 4:
		await physics_frame
	_press("tool", false)
	var slowed := game.abilities.active("slow_motion") and is_equal_approx(Engine.time_scale, 0.45)
	var before := game.run_time
	for i in 60:
		await physics_frame
	check.ok("Slow Motion in a run: the timer counts game time (60 ticks are 0.5 s on the clock)", slowed and absf(game.run_time - before - 0.5) < 0.001, "%.4f" % (game.run_time - before))
	game.player.die("test", true)
	for i in 3:
		await physics_frame
	check.ok("Slow Motion in a run: a death gives the world its clock back", game.state == Game.State.DEAD and is_equal_approx(Engine.time_scale, 1.0) and Engine.physics_ticks_per_second == 120 and not game.abilities.active("slow_motion"), "%.2f" % Engine.time_scale)
	game.queue_free()
	await physics_frame

## The ability system asks the body for velocity changes and nothing else: no
## file under src/abilities writes the player's position or its collision.
func _no_position_writes() -> void:
	var bad: Array[String] = []
	for file: String in ["abilities.gd", "ability_tricks.gd", "ability_data.gd", "power_motion.gd"]:
		var text := FileAccess.get_file_as_string("res://src/abilities/" + file)
		check.ok("source %s is readable" % file, not text.is_empty())
		for raw in text.split("\n"):
			var line := raw.split("#")[0].strip_edges()
			for pat: String in ["player.global_position =", "player.position =", "player.global_transform =", "player.transform =", "player.linear_velocity =", "player.collision_layer", "player.collision_mask",
					"move_and_collide", "move_and_slide", "player.freeze", ".disabled =", ".origin =", "set_axis_velocity", "apply_impulse(" if file == "power_motion.gd" else "player.apply"]:
				if line.contains(pat):
					bad.append(file + ": " + line)
	check.ok("no power writes the player's position, velocity or collision (source of src/abilities)", bad.is_empty(), str(bad))
	var controller := FileAccess.get_file_as_string("res://src/player.gd")
	check.ok("the powers' motion is inside the controller's one integrator", controller.contains("v = powers.motion(self, v, dt)") and controller.contains("state.linear_velocity = v"))
	var motion := FileAccess.get_file_as_string("res://src/abilities/power_motion.gd")
	check.ok("the powers' motion file holds no body at all: it returns a velocity", not motion.contains("global_position =") and not motion.contains("transform =") and not motion.contains("linear_velocity ="))
