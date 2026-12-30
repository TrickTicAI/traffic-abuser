extends SceneTree

var c := Check.new("career_daily")
var path := "user://career-%d.json" % OS.get_process_id()
var list := LevelList.new()

func _initialize() -> void:
	var levels := list.all()
	var p := Progress.open(path)
	var events := []
	p.career_news.connect(func(titles: Array) -> void: events.append_array(titles))
	var board := Challenge.daily(levels, 20000)
	c.ok("same UTC day across saves", board == Challenge.daily(levels.duplicate(true), 20000))
	var pool := {}
	for day in range(20000, 20000 + levels.size()):
		pool[Challenge.daily(levels, day).level] = true
	c.ok("rotation visits every campaign course and respects After Hours locks", pool.size() == 16 and not pool.has("w1-09-black-tide") and not pool.has("w2-09-freefall"))
	var blocked := levels.duplicate(true)
	for e: Dictionary in blocked:
		if e.id == board.level:
			e.problems = ["held"]
	c.ok("held stages excluded", Challenge.daily(blocked, 20000).level != board.level)
	var run := {"level": board.level, "world": 1, "difficulty": "standard", "time": 60.0,
		"score": 250, "rank": "C", "stars": 2, "splits": [{"checkpoint": "a", "t": 20.0}]}
	p.record_run(run)
	c.ok("first finish grants title and emits news", Career.title(p) == "Clocked In" and events == ["Clocked In"])
	var original := p.level(board.level, "standard")
	run.time = 45.0
	run.score = 12000
	run.stars = 3
	run.splits[0].t = 13.0
	run.challenge = board
	p.record_run(run)
	run.time = 49.0
	p.record_run(run)
	c.ok("top times belong to the challenge", Challenge.record(p, board, board.level, "standard").top_times == [45.0, 49.0])
	c.ok("daily best and one credit per date", Challenge.record(p, board, board.level, "standard").best_time == 45.0 and Challenge.streak(p, 20000) == 1)
	for day in [20001, 20002, 20003]:
		run.challenge = Challenge.daily(levels, day)
		run.level = run.challenge.level
		p.record_run(run)
	c.ok("consecutive streak", Challenge.streak(p, 20003) == 4)
	c.ok("missed date clears current streak", Challenge.streak(p, 20005) == 0)
	run.challenge = Challenge.daily(levels, 20005)
	run.level = run.challenge.level
	p.record_run(run)
	c.ok("streak restarted", Challenge.streak(Progress.open(path), 20005) == 1)
	for mode: String in Challenge.MODES:
		run.challenge = {"mode": mode}
		run.level = board.level
		p.record_run(run)
		var rec := Challenge.record(p, run.challenge, board.level, "standard")
		c.ok("independent " + mode + " best", rec.best_time == 49.0 and rec.best_splits.a == 13.0)
	c.ok("time score stars splits attempts unchanged", Progress.open(path).level(board.level, "standard") == original)
	c.ok("custom modifiers locked", not Challenge.unlocked(p))
	for e in levels:
		if e.world == 1:
			p.record_run({"level": e.id, "world": 1, "difficulty": "easy", "time": 55.0, "stars": 1})
	c.ok("world unlock", Challenge.unlocked(Progress.open(path)))
	c.ok("secret grants a title once", Career.collect(p, board.level) == ["Side Hustle"] and Career.collect(p, board.level).is_empty())
	for i in 9:
		Career.tricks(p, ["spin"], false, false)
	c.ok("wave still locked at nine", not Career.wave_open(p))
	var earned := Career.tricks(p, ["punch", "punch", "spin"], true, true)
	c.ok("a chain crossing ten unlocks Wave once", earned.count("Wave trick unlocked") == 1 and p.data.career.punch == 2 and p.data.career.chain == 1)
	var read := Progress.open(path)
	c.ok("saved unlock and progress", Career.wave_open(read) and read.data.career.secret == 1 and read.data.career.variety == 1)
	p.record_run({"level": "w1-09-black-tide", "world": 1, "index": 9, "difficulty": "extreme", "time": 60.0, "deaths": 1})
	var bonus: Dictionary = Progress.open(path).data.career
	c.ok("extreme and bonus progress", bonus.extreme == 1 and bonus.after_hours == 1 and bonus.extreme_clean == 0)
	p.record_run({"level": "w1-01-clock-in", "world": 1, "index": 1, "difficulty": "extreme", "time": 50.0, "deaths": 0})
	c.ok("clean Extreme title", Progress.open(path).data.titles.get("extreme_clean/1") == "Razor Sharp")
	var ids := {}
	for goal: Array in Career.GOALS:
		ids[Career.id(goal)] = goal[3]
	c.ok("distinct goals and rewards", ids.size() == Career.GOALS.size() and ids.size() >= 30)
	DirAccess.remove_absolute(path)
	c.finish(self)
