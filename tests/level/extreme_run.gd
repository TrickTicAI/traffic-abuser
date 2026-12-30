## One level per process. Record a first pass, play back the inputs on a
## fresh scene without a bot, and require two more independent clean runs.
extends "res://tests/level/check.gd"

const ACTIONS := ["move_forward", "move_back", "move_left", "move_right", "slide"]

class Recorder extends LevelBot:
	var frames := []
	var events := []

	func _ready() -> void:
		super()
		control_event.connect(_record_event)

	func _record_event(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			events.append([event.relative, event.screen_relative])
		elif event is InputEventAction:
			events.append(event.pressed)

	func _physics_process(dt: float) -> void:
		super(dt)
		var keys := []
		for action: String in ACTIONS:
			if Input.is_action_pressed(action):
				keys.append(action)
		frames.append([keys, events])
		events = []

class Playback extends Node:
	var frames := []
	var index := 0

	func _physics_process(_dt: float) -> void:
		if index >= frames.size():
			return
		var frame: Array = frames[index]
		for action: String in ACTIONS:
			var down: bool = action in frame[0]
			if down != Input.is_action_pressed(action):
				if down:
					Input.action_press(action)
				else:
					Input.action_release(action)
		for control: Variant in frame[1]:
			if control is Array:
				var motion := InputEventMouseMotion.new()
				motion.relative = control[0]
				motion.screen_relative = control[1]
				Input.parse_input_event(motion)
			else:
				var jump := InputEventAction.new()
				jump.action = "jump"
				jump.pressed = control
				Input.parse_input_event(jump)
		index += 1

var tape_file := ""

func _initialize() -> void:
	await process_frame
	OS.set_environment("TA_PRESET", Tuning.DEFAULT)
	pinned_preset = Tuning.pin(Tuning.of(Tuning.DEFAULT))
	var args := OS.get_cmdline_user_args()
	var path := args[0]
	var def := LevelBuilder.from_script(path)
	var checks := args[1].split(",")
	tape_file = args[2]
	if "validate" in checks:
		var report := LevelValidator.validate(def, LevelCatalog.DIFFICULTIES if def.data.index == LevelCatalog.AFTER_HOURS else ["extreme"])
		ok(report.ok, LevelValidator.summary(report))
		if not report.ok:
			print(LevelRules.text(LevelRules.facts(LevelValidator.Run.new(LevelPlan.make(def, "standard" if def.data.index == LevelCatalog.AFTER_HOURS else "extreme")))))
	if "standard" in checks:
		await play(path, 1, "standard")
	for s in [1, 2, 3]:
		if str(s) in checks:
			await play(path, s)
	if "replay" in checks:
		await play(path, 0)
	done()

func play(path: String, seed_value: int, difficulty := "extreme") -> void:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	game.automated = true
	game.loadout_override = Progress.START_LOADOUT
	root.add_child(game)
	await physics_frame
	game.load_level(path, difficulty)
	var run := game.course as LevelRun
	if run.id != LevelBuilder.from_script(path).data.id or run.difficulty != difficulty:
		ok(false, "refuse fallback level or difficulty for " + path)
		game.queue_free()
		return
	if difficulty == LevelCatalog.EXTREME:
		ok(Engine.physics_ticks_per_second == 140 and is_equal_approx(Engine.time_scale, run.plan.pace), "Extreme clock")
	var bot: Recorder
	if seed_value == 0:
		var player := Playback.new()
		player.frames = FileAccess.open(tape_file, FileAccess.READ).get_var()
		game.add_child(player)
	else:
		bot = Recorder.new()
		bot.game = game
		bot.rng.seed = seed_value
		bot.max_restarts = 0
		game.bot = bot
		game.add_child(bot)
	var ticks := 0
	while ticks < 120 * 100 and game.state != Game.State.FINISHED and game.state != Game.State.DEAD:
		await physics_frame
		ticks += 1
		if bot != null and bot.stopped:
			break
	var label := "inputs only" if bot == null else "bot %d" % seed_value
	var success := game.state == Game.State.FINISHED and game.run_time <= run.plan.par
	ok(success and game.look.built != null, "%s %s %s automated %.3f / %.1f s at %.1f m %s" % [
			run.id, difficulty, label, game.run_time, run.plan.par, game.player_s, game.outcome])
	if bot != null:
		if seed_value == 1 and difficulty == "extreme" and success:
			FileAccess.open(tape_file, FileAccess.WRITE).store_var(bot.frames)
		print("LOG ", JSON.stringify(bot.log))
		bot.release_all()
	for action: String in ACTIONS + ["jump"]:
		Input.action_release(action)
	game.queue_free()
	await process_frame
	await physics_frame
	ok(Engine.physics_ticks_per_second == 120 and is_equal_approx(Engine.time_scale, 1.0), "restored clock")
