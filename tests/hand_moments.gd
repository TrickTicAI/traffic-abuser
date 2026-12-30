## Deterministic signal and draw-clock coverage complementary to the live
## physics, input, full vertex and runner checks in hands.gd. No simulation
## steps elapse between the explicit draws here.
extends SceneTree

const Moves := preload("res://tests/hand_moves.gd")
const WATCH := ["hand_l", "hand_r", "middle_3_l", "middle_3_r"]

class Host extends Game:
	func _ready() -> void:
		pass

var check := Check.new("hand_moments")
var game: Host
var p: Player
var h: Hands
var score: LevelScore
var fps: int
var previous := []
var worst := 0.0
var worst_at := ""
var missed := []

func _initialize() -> void:
	await process_frame
	for rate: int in [30, 60, 120]:
		fps = rate
		_fixture()
		_loops()
		_actions()
		check.ok("%d fps including a 240 ms hitch, every action and loop rotates all three takes" % fps,
			missed.is_empty(), str(missed.slice(0, 10)))
		check.at_most("%d fps, peak wrist or fingertip speed (m/s), %s" % [fps, worst_at], worst, 20.0)
		game.free()
	check.finish(self)

func _fixture() -> void:
	previous.clear()
	missed.clear()
	worst = 0.0
	game = Host.new()
	root.add_child(game)
	var level := LevelRun.new()
	game.course = level
	game.add_child(level)
	var def := LevelDef.new()
	def.data = {"stars": {"fast": 10.0, "par": 20.0}}
	score = LevelScore.new(def, "standard")
	level.score = score
	p = Player.new()
	game.add_child(p)
	p.on_ground = true
	game.camera = PlayerCamera.new()
	game.camera.player = p
	game.add_child(game.camera)
	game.abilities = Abilities.new()
	game.add_child(game.abilities)
	h = Hands.install(game.camera, game.abilities)
	h._takes._rng.seed = 77
	h._rest_state()

func _draw(hitch := false) -> void:
	var dt := 0.24 if hitch else 1.0 / fps
	p.stride.advance(p.on_ground, p.sliding, p.surface_speed, dt)
	h._process(dt)
	var now := []
	for bone: String in WATCH:
		var point := h.transform * h._model_rel * h.skeleton.get_bone_global_pose(h.skeleton.find_bone(bone)).origin
		if not previous.is_empty():
			var speed := point.distance_to(previous[now.size()]) / minf(dt, 1.0 / 30.0)
			if speed > worst:
				worst = speed
				worst_at = h.current_clip() + " " + bone
		now.append(point)
	previous = now

func _loops() -> void:
	for move: String in ["idle", "ride", "jog"] + Moves.RUNS + ["slide", "air", "reach", "fall"]:
		p.ground_velocity = Vector3.FORWARD * 22 if move == "ride" else Vector3.ZERO
		p.flow = maxi(0, Moves.RUNS.find(move))
		p.surface_speed = 0.0 if move in ["idle", "ride", "air"] else p.tuning.run_speed
		if move == "jog":
			p.surface_speed *= 0.4
		p.sliding = move == "slide"
		p.on_ground = move not in ["air", "reach", "fall"]
		p.air_time = 1.0 if not p.on_ground else 0.0
		p.linear_velocity = Vector3.DOWN * 28 if move == "fall" else Vector3.ZERO
		var takes := []
		var last_time := -1.0
		var wrapped := false
		var duration := (h._clips[move] as Animation).length
		for i in range(ceili((1.0 + duration * 4) * fps)):
			_draw(i == fps + 2)
			if i < fps:
				continue
			var best := 0.0
			var take := ""
			var time := 0.0
			for layer: Array in h.layers():
				if layer[2] > best:
					take = layer[0]
					best = layer[2]
					time = layer[1]
			if Hands.family(take) != move:
				missed.append([move, take])
				break
			if last_time - time > duration * 0.5:
				wrapped = true
			last_time = time
			# During a crossfade the outgoing take still dominates the first frames.
			if best > 0.95 and time >= 0.16 and (wrapped or takes.is_empty()):
				takes.append(take)
				wrapped = false
		_verify(move, takes)

func _verify(move: String, takes: Array) -> void:
	var unique := {}
	for i in takes.size():
		if i > 0 and takes[i] == takes[i - 1]:
			missed.append(["repeat", move, takes])
		unique[takes[i]] = true
	if unique.size() != 3 or not Moves.takes([move]).all(func(c: String) -> bool: return unique.has(c)):
		missed.append([move, takes])

func _actions() -> void:
	p.on_ground = true
	p.linear_velocity = Vector3.ZERO
	p.air_time = 0.0
	for move: String in Moves.ACTIONS:
		var takes := []
		for i in 4:
			if move == "death":
				p.alive = true
				h._rest_state()
				previous.clear()
			_fire(move)
			_draw(i == 1)
			var take := ""
			for layer: Array in h.layers():
				if Hands.family(layer[0]) == move and layer[2] > 0.0:
					take = layer[0]
			if take == "":
				missed.append([move, h.layers()])
				break
			takes.append(take)
			for f in ceili(fps * 0.42):
				_draw()
			if move == "catch":
				check.ok("grip held until release at %d fps" % fps, h.gesture() == "catch")
				p.face_released.emit("let go")
			if move == "death":
				p.alive = true
				h._rest_state()
				previous.clear()
		_verify(move, takes)

func _fire(move: String) -> void:
	match move:
		"jump", "coyote": p.jumped.emit(move)
		"slide_jump": p.jumped.emit("slide")
		"double_jump": p.jumped.emit("double")
		"land_soft": p.landed.emit(4.0, null)
		"land": p.landed.emit(11.0, null)
		"land_hard": p.landed.emit(22.0, null)
		"slide_in": p.slide_started.emit(1.0)
		"catch": p.face_caught.emit(null)
		"climb", "wall_kick_l", "wall_kick_r", "wall_kick_f":
			p.last_takeoff = "climb" if move == "climb" else "wall"
			p._wall_normal = Vector3.RIGHT if move == "wall_kick_l" else (Vector3.LEFT if move == "wall_kick_r" else Vector3.BACK)
			p.jumped.emit("wall")
		"ledge_assist": p.ledge_assisted.emit(0.5)
		"bounce": p.stomped.emit(null, 30.0)
		"pickup": game.abilities.pickup_taken.emit("nitro")
		"coin", "streak":
			h._clock += 2.0
			for i in (3 if move == "streak" else 1):
				game.abilities.sound.emit("coin.take")
		"near_miss": score.near_miss(str(score.score))
		"checkpoint": game.checkpoint_reached.emit(1, 5.0)
		"thrown": p.thrown.emit(null, 10.0)
		"save": p.saved.emit("road")
		"death":
			p.alive = false
			p.died.emit("road")
		"finish1", "finish2", "finish3":
			score.time = {"finish1": 21.0, "finish2": 15.0, "finish3": 9.0}[move]
			game.finished.emit(score.time, INF)
		_:
			game.abilities.used.emit("test", move)
			if move == "airbag":
				p.saved.emit("road")
