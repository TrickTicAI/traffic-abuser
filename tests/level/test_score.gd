## The scoring rules by themselves: what pays, once, and only going forward;
## Flow; the checkpoint bank; stars, rank, bonuses, badges and dares.
extends "res://tests/level/check.gd"

func _initialize() -> void:
	var def := LevelBuilder.from_script("res://tests/level/fixtures/sample_level.gd")
	var s := LevelScore.new(def)
	var tricks: Array = []
	s.trick.connect(func(n: String, points: int, m: int) -> void: tricks.append([n, points, m]))
	s.reset()

	# Hops: 50 each, times 1 + Flow; each paid hop raises Flow.
	ok(s.landing({"hop": true, "from": "a", "to": "b", "forward": 6.0, "distance": 6.0, "air": 0.7}) == ["hop"] and s.score == 50 and s.flow == 1,
		"a hop pays 50 and raises Flow to 1")
	s.tick(1.0)
	s.landing({"hop": true, "from": "b", "to": "c", "forward": 6.0, "distance": 6.0, "air": 0.7})
	ok(s.score == 150 and s.flow == 2, "the next hop pays 50 x 2 at Flow 1 (score %d, Flow %d)" % [s.score, s.flow])
	s.tick(1.0)
	ok(s.landing({"hop": true, "from": "c", "to": "b", "forward": 2.0, "distance": 2.0, "air": 0.6}).is_empty() and s.score == 150 and s.flow == 2,
		"hopping back onto a vehicle landed on 1 s ago pays nothing")
	ok(s.landing({"hop": true, "from": "b", "to": "z", "forward": -3.0, "distance": 3.0, "air": 0.6}).is_empty() and s.score == 150,
		"a hop that lands behind its take-off point pays nothing")
	s.tick(10.0)
	ok(s.flow < 2, "Flow has dropped after 10 s without a paid trick (%d)" % s.flow)
	ok(s.landing({"hop": true, "from": "z", "to": "b", "forward": 3.0, "distance": 3.0, "air": 0.6}) == ["hop"], "after 10 s the same vehicle pays again")

	# Flow: drops one level per 3.5 s, not inside a wait zone, 0 on death.
	s.reset()
	for v in ["a", "b", "c", "d", "e", "f"]:
		s.landing({"hop": true, "from": "x", "to": v, "forward": 5.0})
	ok(s.flow == 4 and s.multiplier == 5, "Flow stops at 4 (multiplier 5)")
	s.tick(3.4)
	ok(s.flow == 4, "Flow holds for 3.4 s")
	s.tick(0.2)
	ok(s.flow == 3, "and drops one level after 3.5 s")
	for i in 100:
		s.tick(0.1, true)
	ok(s.flow == 3, "Flow does not drop inside a wait zone")
	s.tick(3.6)
	ok(s.flow == 2, "and drops again once outside it")
	s.died()
	ok(s.flow == 0 and s.deaths == 1, "a death resets Flow and is counted")

	# The other tricks, at Flow 0 so the numbers are the table's.
	s.reset()
	tricks.clear()
	s.landing({"distance": 11.5, "forward": 11.5, "air": 1.0, "from": "a", "to": ""})
	ok(tricks == [["long_jump", 120, 1]], "an 11.5 m long jump pays 100 + 10 per whole metre over 9: %s" % [tricks])
	tricks.clear()
	s.landing({"distance": 4.0, "forward": 4.0, "air": 2.0, "fall": 6.0})
	ok(tricks == [["big_air", 200, 1], ["drop", 100, 1]], "2 s of air pays 200 and a 6 m fall pays 100: %s" % [tricks])
	tricks.clear()
	s.landing({"took_off": "slide", "from": "a", "to": "a", "forward": 3.0})
	s.landing({"took_off": "slide", "from": "a", "to": "a", "forward": 3.0})
	ok(tricks.size() == 1 and tricks[0][0] == "slide_jump" and tricks[0][1] == 50, "a slide jump pays 50, once per vehicle in 10 s: %s" % [tricks])
	ok(s.flow == 1, "and raises Flow")
	s.reset()
	tricks.clear()
	s.landing({"wall": "truck", "forward": 1.0})
	s.landing({"surf": true, "forward": 1.0})
	ok(tricks.size() == 2 and tricks[0] == ["wall_kick", 75, 1] and tricks[1] == ["wreck_surf", 400, 2], "wall kick 75, then a wreck surf 200 x 2: %s" % [tricks])
	s.reset()
	ok(s.near_miss("hazard:g1:1") and not s.near_miss("hazard:g1:1") and s.near_miss("hazard:g1:2") and s.score == 300,
		"a near miss pays 150 once per hazard cycle")
	ok(s.coin("c1") and not s.coin("c1") and s.score == 325 and s.coins == ["c1"], "a coin pays 25 once")

	# The checkpoint bank.
	s.reset()
	s.coin("c1")
	s.landing({"hop": true, "from": "a", "to": "b", "forward": 5.0})
	s.tick(5.0)
	s.checkpoint("mid")
	var banked := s.score
	s.coin("c2")
	s.landing({"hop": true, "from": "b", "to": "c", "forward": 5.0})
	s.died()
	s.tick(2.0)
	s.restarted()
	ok(s.score == banked and s.coins == ["c1"] and s.flow == 0, "a restart returns score and coins to what the checkpoint banked, and Flow to 0")
	near(s.time, 7.0, 0.0001, "the timer is not put back by a restart")
	ok(s.splits.size() == 1 and s.splits[0].checkpoint == "mid" and absf(float(s.splits[0].t) - 5.0) < 0.0001, "the checkpoint's split is kept")
	ok(s.landing({"hop": true, "from": "b", "to": "c", "forward": 5.0}) == ["hop"], "the section's tricks pay again after the restart, once")
	ok(s.restarts == 1 and s.deaths == 1, "restarts and deaths are counted")

	# Stars, rank, bonuses.
	ok(s.stars_for(36.0) == 3 and s.stars_for(36.1) == 2 and s.stars_for(48.0) == 2 and s.stars_for(48.1) == 1, "stars: 3 up to the fast time, 2 up to par, 1 for a finish")
	ok(LevelScore.new(def, "easy").stars_for(10.0) == 2, "Easy gives at most 2 stars")
	ok(s.rank_for(1999) == "" and s.rank_for(2000) == "C" and s.rank_for(7000) == "A" and s.rank_for(99999) == "S", "ranks follow the level's thresholds")
	s.reset()
	var ids: Array = []
	for c: Dictionary in def.data.coins:
		ids.append(String(c.id))
	var last := String(ids.pop_back())
	for c: String in ids:
		s.coin(c)
	var run := s.finish(40.5, [last])
	ok(run.score == ids.size() * 25 + 1000 + 29 * 20, "the finish adds 1,000 for no deaths and 20 per whole second under the one-star time (%d)" % run.score)
	ok(run.stars == 2 and run.time == 40.5 and run.level == "fixture-sample" and run.difficulty == "standard", "the run record names the level, difficulty, time and stars")
	ok(run.badges.coins == true and run.badges.no_deaths == true and run.badges.dare == false, "badges: all coins (with those found before), no deaths, no dare on this level")
	ok(run.coins.size() == ids.size() and run.coins_in_level == ids.size() + 1, "it lists the coins of this run and how many the level has")
	s.reset()
	s.died()
	var second := s.finish(80.0)
	ok(second.score == 0 and second.badges.no_deaths == false and second.badges.coins == false and second.stars == 1, "a slow run with a death earns neither bonus")

	# Dares.
	var clock_in := LevelScore.new(LevelBuilder.from_script("res://tests/level/fixtures/clock_in_build2.gd"))
	clock_in.reset()
	clock_in.landing({"hop": true, "from": "a", "to": "b", "to_kind": "van", "forward": 4.0})
	ok(clock_in.dare_done(), "never-touch holds while no flatbed was landed on")
	clock_in.landing({"hop": true, "from": "b", "to": "c", "to_kind": "flatbed", "forward": 4.0})
	ok(not clock_in.dare_done(), "and is lost on the first flatbed")
	var fast_lane := LevelScore.new(LevelBuilder.from_script("res://levels/w1/02_fast_lane.gd"))
	fast_lane.reset()
	ok(fast_lane.dare_done(), "no-slide holds before any slide")
	fast_lane.used_slide()
	ok(not fast_lane.dare_done(), "and is lost by a slide")
	done()
