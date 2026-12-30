## World 1 records, playback and the minimum wallet. Synthetic scores here,
## actual driving and calibration in the bot slots and economy_runs.gd.
extends "res://tests/level/check.gd"

var path := "user://replay-%d.json" % OS.get_process_id()

func _initialize() -> void:
	await process_frame
	var save := Progress.open(path)
	var levels := LevelList.new()
	var count := 0
	for e in levels.all():
		if e.world != 1:
			continue
		count += 1
		var def := levels.load(e.id)
		var score := LevelScore.new(def)
		ok(e.coins == 20, "%s offers 20 coins" % e.name)
		ok(score.rank_for(0) == "C" and score.rank_for(e.ranks.b) == "B" and score.rank_for(e.ranks.a) == "A"
			and score.rank_for(e.ranks.s) == "S", "%s ranks C through S" % e.name)
		var earlier := []
		var dare: Dictionary = def.data.dare
		for c: Dictionary in def.data.coins:
			if c.id == dare.what or c.id.begins_with(dare.what + ".") or dare.id == "coin-count":
				score.coin(c.id)
			else:
				earlier.append(c.id)
		var record := score.finish(e.stars.fast, earlier)
		ok(record.badges == {"coins": true, "no_deaths": true, "dare": true}, "%s completes its own line and the collection" % e.name)
		score.reset()
		score.died()
		score.used_slide()
		record = score.finish(e.stars.one_star)
		ok(record.badges == {"coins": false, "no_deaths": false, "dare": false}, "no free badges on " + e.name)
		if count <= 3:
			var paid := save.record_run(record)
			ok(paid.coins_gained == (800 if count == 3 else 50), "one-star clear %d with no pickups" % count)
			ok(save.record_run(record).coins_gained == 0, "no repeat payout")
	ok(count == 9, "eight Night Shift levels and Black Tide")
	ok(save.coins() == 900 and AbilityShop.buy(save, "spring_heels") == "", "three different safe clears buy Spring Heels")
	DirAccess.remove_absolute(path)
	# Actual Linux export handover c8a1ea5, bot save from Build 3.
	DirAccess.copy_absolute("res://tests/level/fixtures/build3-progress.json", path)
	save = Progress.open(path)
	var id := "w1-01-clock-in"
	var old := save.level(id, "standard")
	ok(old.finished and old.best_score == 12000 and old.rank == "S" and old.stars == 3 and save.coins() == 500,
		"Build 3 rank from saved points, no extra payout")
	var slower := {"level": id, "difficulty": "standard", "world": 1, "time": 41.0, "score": 12100,
		"rank": "S", "splits": [{"checkpoint": "quayside", "t": 8.0}], "coins": ["bend"]}
	ok(save.record_run(slower).coins_gained == 0, "Build 3 coin stays paid")
	var rec := save.level(id, "standard")
	ok(rec.best_splits.quayside == 8.0 and rec.splits[0].t > 9.0 and rec.best_time == old.best_time and rec.best_score == 12100,
		"slower finish improves a checkpoint record and score independently")
	save.record_attempt(id, "standard", true, [{"checkpoint": "quayside", "t": 7.5}])
	save.save()
	save = Progress.open(path)
	ok(save.level(id, "standard").best_splits.quayside == 7.5, "failed attempt can set a split")
	var replay := LevelGhost.new()
	root.add_child(replay)
	slower.time = 32.0
	slower.ghost = [[10, 2, 0, 3.1], [14, 4, 0, -3.1], [80, 4, 0, 0]]
	save.record_run(slower)
	replay.rewind(Progress.open(path), id, "standard")
	replay.seek(0.15, Vector3.ZERO, GameSettings.new().ghost)
	ok(replay.visible and replay.global_position.is_equal_approx(Vector3(12, 3, 0)) and absf(replay.rotation.y) > 3,
		"default on, interpolates position and the short turn across pi")
	replay.seek(0.15, Vector3.ZERO, false)
	ok(not replay.visible, "setting hides it")
	replay.seek(0.25, Vector3.ZERO, true)
	ok(not replay.visible, "no streak through a checkpoint teleport")
	replay.seek(32.0, Vector3.ZERO, true)
	ok(not replay.visible, "stops at finish")
	replay.rewind(save, id, "easy")
	replay.seek(0.15, Vector3.ZERO, true)
	ok(not replay.visible, "no cross-difficulty replay")
	replay.free()
	DirAccess.remove_absolute(save.ghost_path(id, "standard"))
	DirAccess.remove_absolute(save.ghost_folder())
	DirAccess.remove_absolute(path)
	done()
