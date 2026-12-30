## Feedback controller. Stick, look and jump only. Recompute the landing
## intercept from the actual vehicle and the player's inherited velocity.
class_name ArenaBot
extends Node

var game: Game
var rng := RandomNumberGenerator.new()
var target := ""
var current := ""
var dwell := 0.0
var age := 0.0
var jumping := false
var doubled := false
var delay := 0.0
var log_lines: Array[String] = []

func _ready() -> void:
	game.attempt_ready.connect(_reset)

func _reset() -> void:
	current = ""
	target = ""
	Bots.release_all()

func _physics_process(dt: float) -> void:
	if jumping:
		Bots.release("jump")
		jumping = false
	if game.paused:
		return
	if game.state == Game.State.READY:
		Input.action_press("move_forward")
		return
	if game.state != Game.State.RUNNING:
		_stick(Vector3.ZERO)
		return
	var run := game.course as ArenaRun
	var p := game.player
	var camera := game.camera
	var look := InputEventMouseMotion.new()
	look.screen_relative.y = clampf((camera.pitch + 0.28) / camera.sensitivity, -20, 20)
	Input.parse_input_event(look)
	var v := p.ground as Vehicle if p.on_ground else null
	if v != null:
		var key := String(v.get_meta("arena_slot", ""))
		if key == "":
			return
		if key != current:
			current = key
			delay = rng.randf_range(0.12, 0.22)
			age = 0
			dwell = 0
			doubled = false
			log_lines.append("%.2f %s" % [run.fight.time, key])
		target = run.fight.landing(current) if run.fight.spec().get("fork", false) else run.plan.arena.after(current)
		dwell += dt
		var local := v.to_local(p.global_position)
		if dwell < delay or run.fight.wait_for_bar(run.player_s, current):
			_stick(Vector3.ZERO)
			return
		var to_lip := v.global_basis * (Vector3(0, local.y, -0.35) - local)
		if local.z < 0.1:
			_jump()
		_stick(to_lip.normalized() if local.z > 0.15 else -v.global_basis.z)
		return
	var dest := run.body_of(target)
	if dest == null:
		_stick(Vector3.ZERO)
		return
	age += dt
	if not doubled and p.linear_velocity.y < 0.4 and p.double_jump_available():
		doubled = true
		_stick(Vector3.ZERO)
		_jump()
		return
	var a := run.plan.arena
	var t := maxf(0.05, LevelReach.air_time_double(0.0) - age)
	if doubled and p.linear_velocity.y < 0:
		var drop := maxf(0, p.global_position.y - dest.global_position.y - 3.2)
		var down := -p.linear_velocity.y
		t = maxf(0.05, (sqrt(down*down + 2*p.tuning.gravity_down*drop) - down)/p.tuning.gravity_down)
	var aim := a.path.frame(dest.s + a.pace*t, dest.side) * Vector3(0, 3.2, 1.55)
	var steer := (aim - p.global_position)/t - p.linear_velocity
	steer.y = 0
	_stick(steer.normalized() if steer.length() > 0.35 else Vector3.ZERO)

func _jump() -> void:
	Bots.press("jump")
	jumping = true

func _stick(wish: Vector3) -> void:
	var local := wish.rotated(Vector3.UP, -game.camera.yaw)
	var keys := ["move_right", "move_left", "move_forward", "move_back"]
	var axes := [local.x, -local.x, -local.z, local.z]
	for i in 4:
		if axes[i] > 0.0:
			Input.action_press(keys[i], axes[i])
		else:
			Input.action_release(keys[i])

func result() -> Dictionary:
	var run := game.course as ArenaRun
	var dest := run.body_of(target)
	return {"path": log_lines, "shots": run.fight.shots, "deliveries": run.fight.deliveries, "attacks": run.fight.attacks, "absorbed": run.fight.absorbed, "stage": run.fight.stage + 1,
		"target": target, "offset": str(dest.to_local(game.player.global_position)) if dest else ""}
