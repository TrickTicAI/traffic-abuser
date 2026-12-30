extends SceneTree

var c := Check.new("freestyle")
var lab: Lab
var run: LevelRun

func _initialize() -> void:
	await process_frame
	Tuning.pin(Tuning.of("first"))
	lab = Lab.make(self)
	run = LevelRun.create("res://tests/level/fixtures/play_level.gd")
	root.add_child(run)
	run.build()
	var path := "user://freestyle-%d.json" % OS.get_process_id()
	run.progress = Progress.open(path)
	var plain := await flight("")
	for move: String in LevelScore.MOVES:
		if move == "wave":
			run.progress.data.career.air = 10
		var with_move := await flight(move)
		var error := 0.0
		for i in mini(plain.size(), with_move.size()):
			error = maxf(error, plain[i].distance_to(with_move[i]))
		c.ok(move + " follows the unmodified flight through touchdown", with_move.size() == plain.size() and error < 0.0001, "%.7f m" % error)
		c.ok(move + " pays twice on landing", int(run.score.freestyle.moves.get(move, 0)) == 2, str(run.score.freestyle))
	await flight("miss")
	c.ok("death discards pending trick", run.score.freestyle.points == 0 and run.tricks._moves.is_empty() and run.tricks._queued == "")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	c.finish(self)

func flight(move: String) -> Array:
	await lab.clear()
	await lab.ticks(3)
	var start := run.place(0)
	var p := lab.spawn_player(start.to_global(start.stand_point() + Vector3.UP * 0.01), 0, start.linear_velocity)
	run.prepare_player(p)
	run.begin()
	var trace := []
	for i in 200:
		if i == 14:
			lab.hold("move_forward")
		if i in [29, 31]:
			var ev := InputEventAction.new()
			ev.action = "jump"
			ev.pressed = i == 29
			Input.parse_input_event(ev)
		if i in [46, 50, 56, 60] and move != "":
			var ev := InputEventAction.new()
			ev.action = "punch" if move == "miss" else move
			ev.pressed = i in [46, 56]
			Input.parse_input_event(ev)
		if i == 60 and move != "":
			c.ok("buffered the second tap", run.tricks._queued == ("punch" if move == "miss" else move))
			if move == "miss":
				p.die("test", true)
				lab.release_all()
				return trace
			c.ok("received " + move, run.tricks._moves == [move])
			c.ok(move + " unbanked in air", run.score.freestyle.points == 0 and not p.on_ground)
		await physics_frame
		run.tick(p, Lab.TICK)
		trace.append(p.global_position)
		if i > 60 and p.on_ground:
			break
	lab.release_all()
	return trace
