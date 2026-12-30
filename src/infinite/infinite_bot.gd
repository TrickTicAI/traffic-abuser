## Closed-loop player for recordings and endurance tests. Only touches
## input actions and mouse motion. No powers, retries or physics writes.
class_name InfiniteBot
extends Node

var game: Game
var target: Vehicle
var hops := 0
var _jump := false
var _from_id := 0
var _air := 0.0
var _log: Array = []

func result() -> Dictionary:
	var run := game.course as InfiniteRun
	return {"distance": run.distance, "points": run.points(), "peak": run.peak, "hops": hops, "last": _log}

func _physics_process(dt: float) -> void:
	if _jump:
		Bots.release("jump")
		_jump = false
	if game.state == Game.State.READY:
		Input.action_press("move_forward")
		return
	if game.state != Game.State.RUNNING or game.paused:
		Bots.release_all()
		return
	var p := game.player
	var road := game.road
	var at := game.player_s
	var yaw := road.path.heading(at + 15.0)
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(-angle_difference(game.camera.yaw, yaw), game.camera.pitch + 0.24).limit_length(2.5 * dt) / game.camera.sensitivity
	motion.relative = motion.screen_relative
	Input.parse_input_event(motion)
	if p.on_ground and p.ground is Vehicle:
		var here := p.ground as Vehicle
		_air = 0.0
		var roof := InfinitePlan.landing(here.get_meta("plan_kind"))
		var end := here.s + float(roof[1])
		var offset := here.side - road.side_at(p.global_position, at)
		_move(road.path.forward(at) + road.path.right(at) * clampf(offset * 0.45, -0.4, 0.4))
		if end - at > 1.15 or _from_id == here.get_instance_id():
			return
		target = null
		for other in game.traffic.vehicles:
			if other == here or other.is_wreck or other.sliding or other.get_meta("doomed", false) or other.s < end:
				continue
			if target == null or other.s < target.s:
				target = other
		if target != null:
			_from_id = here.get_instance_id()
			_press_jump()
			hops += 1
			_log.append("%.2f %s>%s %.1f/%.1f" % [game.run_time, here.kind, target.kind, target.s - at, target.side - here.side])
			if _log.size() > 3:
				_log.pop_front()
		return
	if not is_instance_valid(target):
		return
	_air += dt
	if p.double_jump_available() and _air >= 0.36:
		_move(Vector3.ZERO)
		_press_jump()
		return
	# Lead the actual moving roof around the curve. Recompute the time
	# left from vertical velocity after the second jump.
	var top := InfinitePlan.landing(target.get_meta("plan_kind"))
	var left := LevelReach.air_time_double(float(top[2]) - 3.8) - _air
	if not p.double_jump_available():
		var vy := p.linear_velocity.y
		var up := maxf(0.0, vy) / p.tuning.gravity_up
		var fall := minf(0.0, vy)
		var height := p.global_position.y + up * vy * 0.5 - float(top[2])
		left = up + (fall + sqrt(maxf(0, fall * fall + 2.0 * p.tuning.gravity_down * height))) / p.tuning.gravity_down
	left = maxf(left, 0.04)
	var ahead := target.s + target.speed * left + float(top[0]) + 2.25
	var want := road.frame(ahead, target.side).origin
	var delta := (want - p.global_position) / left - p.linear_velocity
	delta.y = 0.0
	_move(delta if delta.length() > 0.38 else Vector3.ZERO)

func _press_jump() -> void:
	Bots.press("jump")
	_jump = true

func _move(dir: Vector3) -> void:
	var local := dir.normalized().rotated(Vector3.UP, -game.camera.yaw)
	for key: String in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(key)
	if absf(local.x) > 0.001:
		Input.action_press("move_right" if local.x > 0.0 else "move_left", absf(local.x))
	if absf(local.z) > 0.001:
		Input.action_press("move_back" if local.z > 0.0 else "move_forward", absf(local.z))
