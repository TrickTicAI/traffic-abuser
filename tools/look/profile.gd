## Test-only autoload for a private Linux profile pack. See profile.sh.
## Record controls after the solver has run, then play them at the same
## physics rate without spending CPU on path search. The game still
## processes every input, collision, event, physics tick and draw.
extends Node

var game: Game
var bot: LevelBot
var tape: Array = []
var tick := 0
var intervals := PackedInt64Array()
var last := 0
var gpu := PackedFloat32Array()
var draws := 0

var mode := OS.get_environment("TA_PORT_PROFILE")
var path := ""
var offscreen := OS.get_environment("TA_OFFSCREEN") == "1"

func _ready() -> void:
	process_physics_priority = 1
	process_priority = 100
	if offscreen and mode == "replay":
		RenderingServer.render_loop_enabled = false
	get_tree().node_added.connect(_added)

func _added(node: Node) -> void:
	if node is Game:
		game = node
		game.ready.connect(_start)

func _start() -> void:
	get_tree().node_added.disconnect(_added)
	bot = game.bot as LevelBot
	path = "user://%s.inputs" % game.course.id
	if mode == "replay":
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			get_tree().quit(1)
			return
		tape = file.get_var()
		bot.set_physics_process(false)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	game.tree_exiting.connect(_report)

func _physics_process(_dt: float) -> void:
	if not is_instance_valid(bot):
		return
	if mode == "record":
		var yaw := game.road.path.heading(game.player_s)
		if bot._w != null and bot._w.me.has("heading"):
			yaw = bot._w.me.heading
		tape.append([bot._held.duplicate(), yaw, bot._sliding, bot._jump_up])
	elif mode == "replay" and tick < tape.size():
		var row: Array = tape[tick]
		bot._set_keys(row[0])
		bot._look(row[1])
		if bool(row[2]) != bot._sliding:
			bot._sliding = row[2]
			if bot._sliding:
				Input.action_press("slide")
			else:
				Input.action_release("slide")
		if bool(row[3]) != bot._jump_up:
			bot._send_jump(row[3])
	tick += 1

func _process(dt: float) -> void:
	if offscreen and mode == "replay":
		# Render the complete viewport without copying each frame back to Xvfb.
		RenderingServer.force_draw(false, dt)
	if not is_instance_valid(game) or game.state != Game.State.RUNNING or mode == "record":
		last = 0
		return
	var now := Time.get_ticks_usec()
	if last > 0:
		intervals.append(now - last)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
		draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	last = now

func _report() -> void:
	if mode == "record":
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_var(tape)
		return
	var n := intervals.size()
	if n == 0:
		return
	var total := 0
	var late := 0
	# Every overlapping second of simulated play, including the slowest.
	# Fixed ticks determine the window size. Elapsed time is wall time.
	var window_us := 0
	var slowest_us := 0
	var slow_windows := 0
	for i in n:
		var us := intervals[i]
		total += us
		window_us += us
		if i >= 60:
			window_us -= intervals[i - 60]
		if i >= 59:
			slowest_us = maxi(slowest_us, window_us)
			if window_us > 1000000:
				slow_windows += 1
		if us > 1000000.0 / 60.0:
			late += 1
	intervals.sort()
	gpu.sort()
	print("TA_PROFILE " + JSON.stringify({
		"device": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"level": game.course.id, "finish": game.state == Game.State.FINISHED, "mode": mode, "present": not offscreen,
		"size": str(get_viewport().size), "quality": game.look.quality_name, "frames": n, "over_budget": late,
		"slowest_60_ms": slowest_us / 1000.0, "over_budget_windows": slow_windows,
		"fps": snappedf(n * 1000000.0 / total, 0.1), "draw_calls": roundi(float(draws) / n),
		"p95_ms": intervals[floori(n * 0.95)] / 1000.0, "p99_ms": intervals[floori(n * 0.99)] / 1000.0,
		"worst_ms": intervals[-1] / 1000.0, "gpu_p95_ms": snappedf(gpu[floori(n * 0.95)], 0.01)}))
