## The five best times per level and difficulty, where the player sees them:
## the level select's detail panel lists them for the chosen difficulty
## (fastest first, none before a finish) and the results screen shows them
## beside the splits with this run's place marked NEW (and nothing marked
## when the run is not among them). Every World 1 and World 2 level's detail
## panel and a results screen with the most a finish can show fit the
## 1280x720 canvas with no text cut. On a scratch save; nothing waits on a clock.
extends SceneTree

const SAVE := "user://test-best-times-progress.json"

var check := Check.new("ui/best_times")
var lab := UiLab.new()

func _initialize() -> void:
	await process_frame
	lab.tree = self
	root.size = Vector2i(1280, 720)
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var p := Progress.open(SAVE)
	var data := UiData.open(SAVE)
	var shown: Array = data.world_levels(1) + data.world_levels(2)
	# Six finishes (the slowest drops out) on every level, long times (the widest text), every difficulty.
	for e: Dictionary in shown:
		for d: String in UiData.DIFFICULTY_IDS:
			for t: float in [119.97, 118.42, 117.5, 116.03, 115.99, 114.61]:
				p.record_run({"level": e.id, "world": int(e.world), "index": int(e.index), "difficulty": d, "time": t - (10.0 if d == "easy" else 0.0),
					"score": 148705, "stars": 1, "rank": "S", "coins": [], "badges": {"coins": true, "no_deaths": true, "dare": true}})
	# Level 1-1 on Rush Hour only once: its list has one time.
	p.data.levels.erase(String(shown[0].id))
	p.record_run({"level": shown[0].id, "world": 1, "index": 1, "difficulty": "standard", "time": 61.25, "stars": 1})
	p.save()
	data = UiData.open(SAVE)
	await _level_select(data, shown)
	await _results()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	check.finish(self)

func _level_select(data: UiData, shown: Array) -> void:
	var ls := LevelSelect.new()
	root.add_child(ls)
	ls.refresh(data, String(shown[1].id), "standard")
	await lab.frames(3)
	check.ok("level select: the detail panel lists the five best on the chosen difficulty, fastest first",
		ls._d_top.visible and ls._d_top.text == "Best times  1:54.61 · 1:55.99 · 1:56.03 · 1:57.50 · 1:58.42" and ls._d_top.get_line_count() == 1, ls._d_top.text)
	ls.set_difficulty("easy")
	await lab.frames(2)
	check.ok("level select: another difficulty shows its own list", ls._d_top.text == "Best times  1:44.61 · 1:45.99 · 1:46.03 · 1:47.50 · 1:48.42", ls._d_top.text)
	ls.set_difficulty("standard")
	ls._show_detail(0)
	await lab.frames(2)
	check.ok("level select: one finish, one time", ls._d_top.text == "Best times  1:01.25", ls._d_top.text)
	ls.set_difficulty("brutal")
	ls._show_detail(0)
	await lab.frames(2)
	check.ok("level select: none before a finish on that difficulty", not ls._d_top.visible and ls._d_top.text == "", ls._d_top.text)
	ls.set_difficulty("standard")
	var bad: Array[String] = []
	for world in [1, 2]:
		ls._choose_world(world, false)
		for i in ls.card_ids.size():
			if ls.card_ids[i] == "":
				continue
			ls._show_detail(i)
			await lab.frames(2)
			var out := lab.outside_screen(ls)
			var cut := lab.clipped_labels(ls)
			if not out.is_empty() or not cut.is_empty():
				bad.append("%s: %s" % [ls.card_ids[i], ", ".join(out + cut).left(160)])
	check.ok("level select: every World 1 and 2 level's detail with its five best fits 1280x720, no text cut", bad.is_empty(), "; ".join(bad.slice(0, 3)))
	ls.queue_free()
	await lab.frames(1)

func _results() -> void:
	var r := ResultsScreen.new()
	root.add_child(r)
	var splits := []
	var best := {}
	for i in 5:
		splits.append({"checkpoint": "cp%d" % i, "t": 21.37 * (i + 1)})
		best["cp%d" % i] = 21.0 * (i + 1)
	var s := {"level_title": "Double Decker", "level_code": "1-4", "difficulty_title": "Rush Hour", "preset": "Custom",
		"time": 116.03, "best_before": 115.99, "stars": 2, "max_stars": 3, "star_times": {2: 120.0, 3: 100.0},
		"score": 148705, "rank": "S", "next_rank": {"rank": "S", "points": 1200}, "new_best_time": false, "new_best_score": true,
		"splits": splits, "best_splits": best, "badges": {"coins": true, "no_deaths": false, "dare": true}, "dare": "Finish without a double jump",
		"coins_run": 17, "coins_in_level": 20, "coins_gained": 350, "wallet": 12450,
		"top_times": [114.61, 115.99, 116.03, 117.5, 118.42], "top_index": 2,
		"next_title": "1-5 Toll", "news": ["World 2, Dry Run, is open.", "You can buy Airbag now (1,500 coins)."]}
	r.show_results(s)
	await lab.frames(3)
	check.ok("results: the five best beside the splits, this run's place marked NEW",
		r.top_text() == "1 1:54.61 | 2 1:55.99 | 3 1:56.03 NEW | 4 1:57.50 | 5 1:58.42", r.top_text())
	check.ok("results: ...and in the screen's text", "Five best: " in r.text())
	var out := lab.outside_screen(r)
	var cut := lab.clipped_labels(r)
	check.ok("results with five checkpoints, the five best, badges and two lines of news fit 1280x720, no text cut", out.is_empty() and cut.is_empty(), ", ".join(out + cut).left(300))
	s.time = 130.0
	s.top_index = -1
	r.show_results(s)
	await lab.frames(2)
	check.ok("results: a run not among the five marks none", not ("NEW" in r.top_text()) and r.top_text().begins_with("1 1:54.61"), r.top_text())
	s.top_times = [130.0]
	s.top_index = 0
	r.show_results(s)
	await lab.frames(2)
	check.ok("results: a first finish is the only one, marked", r.top_text() == "1 2:10.00 NEW", r.top_text())
	s.practice = true
	r.show_results(s)
	await lab.frames(2)
	check.ok("results: the practice run shows no list", not r._top.visible)
	r.queue_free()
	await lab.frames(1)
