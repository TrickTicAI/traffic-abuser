## Closed road variant of LevelRun. No finish plane and no campaign writes.
class_name ArenaRun
extends LevelRun

# Keep the station used by Vehicle's bend lookahead on the baked circle.
class RingRoad extends Road:
	func track_s(world: Vector3, guess: float) -> float:
		return fposmod(super.track_s(world, guess), path.length)

var fight: ArenaFight
var view: ArenaView
var _heading := 0.0
var threats: Array[ArenaStrike] = []

func build_steps(game: Node = null) -> Array:
	_game = game
	if game is Game:
		(game as Game).attempt_ready.connect(_face_bend)
	return [_build_loop]

func _face_bend() -> void:
	if _game.course == self:
		var camera: PlayerCamera = _game.camera
		camera.yaw += 0.22
		camera.pitch = -0.18
		_player.yaw = camera.yaw
		view.update_world(fight.spec().start)

func _build_loop() -> void:
	road = RingRoad.new()
	add_child(road)
	road.side_lanes = _strip_list()
	road.side_half = STRIP_WIDTH * 0.5
	road.side_shoulder = Dressing.STRIP_OUT
	road.setup(plan.path, plan.lanes, [], 0, plan.path.length)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.setup(road)
	score = LevelScore.new(def, difficulty)
	view = ArenaView.new()
	add_child(view)
	view.build(self)

func prepare_player(player: Player) -> void:
	_player = player
	_difficulty_on(player)

func _on_saved(_reason: String) -> void:
	view.notice("SAVED")

func place(section: int) -> Vehicle:
	restart_section = section
	threats.clear()
	fight = ArenaFight.new(plan.arena, section)
	traffic.clear()
	bodies.clear()
	view.reset()
	for key: String in plan.arena.roofs:
		_spawn(key)
	var start: Vehicle = bodies[fight.spec().start]
	player_s = start.s
	_heading = plan.path.heading(start.s)
	return start

func _spawn(key: String) -> void:
	var slot: Dictionary = plan.arena.roofs[key]
	var v := traffic.spawn(slot.kind, slot.lane, plan.arena.position(key, fight.time), _speed(slot.side))
	v.blind = true
	v.set_meta("arena_slot", key)
	bodies[key] = v
	view.decorate(v, key)

## Outer lanes cover more metres in a lap. Correct small suspension and
## steering losses with the driver's throttle. Never set a moving transform.
func _speed(side: float) -> float:
	return plan.arena.pace * (1.0 + side / plan.arena.radius)

func _drive() -> void:
	for key: String in plan.arena.roofs:
		if fight.gone.has(key):
			if fight.time >= fight.gone[key]:
				fight.gone.erase(key)
				_spawn(key)
			continue
		var v := body_of(key)
		if not v or v.is_wreck:
			_depart(key)
			continue
		var half := plan.path.length * 0.5
		var error := wrapf(plan.arena.position(key, fight.time) - v.s, -half, half)
		v.cruise_speed = _speed(v.lane_offset) + clampf(error * 1.6, -3, 3)
		if fight.leaving.has(key):
			v.warn()
			if fight.time >= fight.leaving[key]:
				_depart(key)

func _depart(key: String) -> void:
	if fight.gone.has(key):
		return
	fight.gone[key] = fight.time + plan.path.length / plan.arena.pace * 0.6
	fight.stood.erase(key)
	fight.leaving.erase(key)
	var v := body_of(key)
	bodies.erase(key)
	if is_instance_valid(v):
		v.remove_meta("arena_slot")
		var side := v.lane_offset
		if plan.arena.forks.has(key):
			side = -float(plan.arena.roofs[plan.arena.forks[key]].side)
		v.slide_wide(-1 if side < 0 else 1)
	view.strip(key)

func begin() -> void:
	# Arena time advances only in Game's running tick. There is no
	# campaign attempt to open on the prototype.
	pass

func tick(player: Player, dt: float) -> void:
	if fight.won() or not player.alive:
		return
	player_s = _game.player_s
	# In an orbit the forward axis turns continuously. Keep mouse offsets
	# relative to that axis, including through the seam and on a retry.
	var heading := plan.path.heading(player_s)
	var camera: PlayerCamera = _game.camera
	camera.yaw = wrapf(camera.yaw + angle_difference(_heading, heading), -PI, PI)
	player.yaw = camera.yaw
	_heading = heading
	var carrier := player.ground as Vehicle if player.on_ground else null
	var key := String(carrier.get_meta("arena_slot", "")) if carrier != null else ""
	var before := fight.attack
	fight.advance(dt, key, player_s)
	if before != fight.attack:
		view.sound("hazard_warn")
	_drive()
	_update_threats()
	var hit := fight.contact(threats, player.global_position, player.capsule_height())
	if hit != "":
		view.impact(hit == "blocked")
		if hit != "blocked":
			view.update_world(key)
			failed.emit(hit)
			return
	if key != "" and bodies.has(key):
		var count := fight.cargo
		var shots := fight.land(key)
		if shots > 0:
			if fight.attack == "":
				threats.clear()
			view.volley(carrier, shots)
			if fight.stage != restart_section:
				restart_section = fight.stage
				checkpoint_reached.emit(restart_section, _game.run_time)
			if fight.won():
				finished.emit(_game.run_time)
		elif fight.cargo != count:
			view.sound("coin")
			view.notice("SHELL +1    /    REACH BLUE")
	view.update_world(key)

## The vehicle lean pivot is at z=0. Centre markers and attacks on the
## usable roof behind the cab instead, sharing its actual hull limits.
static func roof_centre(v: Vehicle) -> Vector3:
	var top: Dictionary = v.hull.tops[0]
	return Vector3(0, float(top.y0), (float(top.z0) + float(top.z1)) * 0.5)

func _update_threats() -> void:
	threats.clear()
	if fight.attack == "":
		return
	var age := fight.time - fight.due
	if age > float(ArenaStrike.LIFE[fight.attack]):
		# Forks reopen after the strike. For a chase attack, only remove
		# unoccupied, distant trucks when the shield didn't stop the hit.
		if not fight.spec().get("fork", false) and not fight.contacted:
			for key in fight.marked:
				var v := body_of(key)
				if v and _player.ground != v and v.global_position.distance_to(_player.global_position) > 8:
					_depart(key)
		fight.strike()
		return
	if fight.attack == "pulse":
		threats.append(ArenaStrike.wave(road.path, fight.wave_s(), road.half_width() * 2, age))
		return
	for key in fight.marked:
		var v := body_of(key)
		if v:
			var roof := v.global_transform.translated_local(roof_centre(v))
			threats.append(ArenaStrike.on_roof(fight.attack, roof, age))
