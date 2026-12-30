## Scoring in the running game: a real hop pays and raises the player's Flow,
## a coin over the gap is taken in flight, a checkpoint banks, a restart
## returns to the bank, and a finish is recorded and saved. Reads state only.
extends "res://tests/level/check.gd"

const TICK := 1.0 / 120.0
const SAVE := "user://test_play_progress.json"

var run: LevelRun
var lab: Lab
var player: Player

func _initialize() -> void:
	await process_frame
	lab = Lab.make(self)
	run = LevelRun.create("res://tests/level/fixtures/play_level.gd")
	ok(run.problems.is_empty(), "the play fixture loads: %s" % [run.problems])
	_wipe()
	run.progress = Progress.open(SAVE)
	root.add_child(run)
	run.build()
	var recorded: Array = []
	var attempts: Array = []
	run.run_recorded.connect(func(r: Dictionary, res: Dictionary) -> void: recorded.append([r, res]))
	run.attempt_recorded.connect(func(level: String, difficulty: String, died: bool) -> void: attempts.append([level, difficulty, died]))

	var start := run.place(0)
	_stand_on(start)
	ok(run.coins.nodes.size() == 2 and run.hud.coins_text == "COINS 0/2" and run.hud.score_box.coins == "0/2", "the level's coins exist and the HUD's score block counts them: %s" % run.hud.coins_text)
	run.begin()
	await _ticks(14)
	ok(run.hud.line_text == "Spectator: One hop. Do not fall." and (run.boards.b1 as Label3D).text == "GO",
		"the start event's narrator line and board text show: %s" % run.hud.line_text)

	# One real hop to the van ahead, through the input actions.
	lab.hold("move_forward")
	await _ticks(15)
	await lab.tap("jump", 2)
	var guard := 0
	while guard < 30 or (not player.on_ground and guard < 400):
		await _ticks(1)
		guard += 1
	lab.release_all()
	await _ticks(20)
	var ahead := run.bodies.get("row#3", null) as Vehicle
	ok(player.alive and player.ground == ahead, "the runner hopped onto the van ahead")
	ok(int(run.score.counts.get("hop", 0)) == 1 and run.score.flow == 1 and player.flow == 1, "the hop was paid once and Flow is 1 on the score and on the player")
	ok(run.score.coins == ["c-gap"], "the coin over the gap was taken in flight: %s" % [run.score.coins])
	ok(run.score.score == 50 + 25 or run.score.score == 50 + 50, "50 for the hop and 25 for the coin, times the multiplier of that moment: %d" % run.score.score)
	ok(run.hud.score_text == str(run.score.score) and run.hud.flow_text.begins_with("FLOW #---"), "the HUD shows them: %s, %s" % [run.hud.score_text, run.hud.flow_text])
	ok(run.hud.trick_text != "", "and names the last trick: %s" % run.hud.trick_text)
	ok(not (run.coins.nodes["c-gap"] as Node3D).visible, "the taken coin is gone from the world")
	ok(run.ghost.size() >= 5 and (run.ghost[0] as Array).size() == 4, "the run records ghost samples: %d" % run.ghost.size())

	# The checkpoint banks; a coin taken after it comes back on a restart.
	var banked := run.score.score
	_teleport(run.road.frame(205.0, run.def.lane_offset(2)).origin + Vector3(0.0, 9.0, 0.0))
	await _ticks(2)
	ok(run.restart_section == 1 and run.score.splits.size() == 1, "the checkpoint is reached and its split recorded")
	_teleport((run.coins.places["c-fixed"] as Vector3) - Vector3(0.0, 0.9, 0.0))
	await _ticks(2)
	ok(run.score.coins.has("c-fixed") and run.score.score > banked, "a fixed coin is taken by touching it")
	player.die("test")
	await _ticks(2)
	var again := run.place(run.restart_section)
	_stand_on(again)
	await _ticks(3)
	ok(run.score.score == banked and run.score.coins == ["c-gap"] and run.score.flow == 0 and player.flow == 0, "the restart returns score and coins to the bank and Flow to 0")
	ok((run.coins.nodes["c-fixed"] as Node3D).visible, "the coin taken after the checkpoint is back in the world")
	ok(run.score.deaths == 1 and run.score.restarts == 1, "the death and the restart are counted")
	var time_before := run.score.time
	await _ticks(60)
	near(run.score.time, time_before + 0.5, 0.02, "the attempt timer runs on after a restart")

	# The finish: recorded, saved, announced.
	_teleport(run.road.frame(561.0, 0.0).origin + Vector3(0.0, 12.0, 0.0))
	await _ticks(2)
	ok(recorded.size() == 1, "a finish is announced once")
	var record: Dictionary = recorded[0][0]
	var result: Dictionary = recorded[0][1]
	ok(record.level == "fixture-play" and record.stars == 3 and record.deaths == 1 and record.badges.no_deaths == false and record.badges.dare == true,
		"the run record: 3 stars by time, one death, the no-slide dare kept")
	ok(record.coins == ["c-gap"] and record.splits.size() == 1 and (record.ghost.samples as Array).size() > 10 and record.automated == false,
		"it carries the coins, the split and the ghost")
	ok(result.get("new_best_time", false) == true and int(result.get("coins_gained", 0)) >= 25, "the save took it: %s" % [result])
	var saved := Progress.open(SAVE).level("fixture-play", "standard")
	ok(saved.finished == true and saved.stars == 3 and absf(float(saved.best_time) - float(record.time)) < 0.001, "and a fresh read of the save file has the finish")
	ok(run.hud.result_text.contains("SCORE") and run.hud.result_text.contains("NEW BEST TIME"), "the HUD's result line: %s" % run.hud.result_text)

	# A level restart closes an unfinished attempt.
	_stand_on(run.place(0))
	run.begin()
	await _ticks(10)
	player.die("test")
	await _ticks(2)
	_stand_on(run.place(0))
	ok(attempts == [["fixture-play", "standard", true]], "an attempt left without a finish is recorded with its death: %s" % [attempts])
	ok(run.score.score == 0 and run.score.deaths == 0 and run.score.coins.is_empty() and run.ghost.is_empty(), "a level restart starts a clean attempt")
	lab.release_all()
	_wipe()
	done()

func _stand_on(v: Vehicle) -> void:
	_teleport(v.global_transform * (v.stand_point() + Vector3.UP * 0.01), v.linear_velocity)

## A fresh player body at a place: the test's stand-in for getting there.
func _teleport(feet: Vector3, velocity := Vector3.ZERO) -> void:
	if player != null and is_instance_valid(player):
		player.free()
	player = lab.spawn_player(feet, 0.0, velocity)
	player.kill_height = -1000.0

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		run.tick(player, TICK)

func _wipe() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	for f in dir.get_files():
		if f.begins_with("test_play_progress"):
			dir.remove(f)
	if dir.dir_exists("test_play_progress_ghosts"):
		var g := DirAccess.open("user://test_play_progress_ghosts")
		for f in g.get_files():
			g.remove(f)
		dir.remove("test_play_progress_ghosts")
