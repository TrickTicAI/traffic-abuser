## reach to, from and between cross roofs
## (LevelCrossing.transfer, which LevelReach.transfer hands such pairs to).
## Plan only, at the shipped movement preset.
extends "res://tests/level/crossing/check.gd"

const C := {"id": "xq", "at": 100.0, "lanes": 2, "warn": 2.0, "ride_out": 18.0, "flows": []}

func _initialize() -> void:
	_turned()
	_cases()
	_against_brute_force()
	done()

func _main(id: String, kind: String, s: float, side: float, v: float) -> Dictionary:
	return {"id": id, "flow": id, "k": 0, "kind": kind, "s": s, "side": side, "lane": 1, "v": v, "wreck": false, "off": false}

## A cross vehicle of kind `kind` with its middle at (s, side), driving across at `vs`.
func _cross(id: String, kind: String, s: float, side: float, vs: float) -> Dictionary:
	return {"id": id, "flow": id, "k": 0, "kind": kind, "s": s, "side": side, "lane": 0, "v": 0.0, "vs": vs,
		"wreck": false, "off": false, LevelCrossing.KEY: "xq"}

func _turned() -> void:
	var fb := _cross("f", "flatbed", 50.0, 0.0, 8.0)
	var r := LevelCrossing.rects(fb)
	var spec: Dictionary = LevelCatalog.VEHICLES.flatbed
	var deck: Dictionary = r[0]
	near(float(deck.l0), float(spec.tops[0][0]), 0.001, "a cross flatbed driving right: its deck starts at its rear, on the left")
	near(float(deck.l1), float(spec.tops[0][1]), 0.001, "and runs toward its front, on the right")
	near(float(deck.s1) - float(deck.s0), float(spec.tops[0][3]), 0.001, "its width lies along the main road")
	var cab: Dictionary = r[1]
	ok(float(cab.l0) > float(deck.l1) - 0.01, "its cab is ahead of the deck the way it drives")
	var back := LevelCrossing.rects(_cross("g", "flatbed", 50.0, 0.0, -8.0))
	ok(float(back[1].l1) < float(back[0].l0) + 0.01, "driving left, the cab is on the left")
	var e := LevelCrossing.entry(C, {"id": "q", "lane": 1, "from": "right", "kinds": ["van"], "speed": 9.0, "gaps": [5.0], "count": 1, "first": 0.0}, 0, 0, 3.0)
	ok(float(e.vs) < 0.0 and is_equal_approx(float(e.side), 0.5),
		"a stream from the right drives left (vs %s); 3 m past the centre line its middle is half a van behind its front (side %s)" % [e.vs, e.side])

func _cases() -> void:
	var speed := LevelReach.run_speed(1)
	# Main roof to a cross roof that drives into the runner's lane.
	var van := _main("m", "van", 0.0, 0.0, 0.0)
	var x := _cross("x", "van", 6.5, -6.0, 9.0)
	var w := LevelReach.transfer(van, x, speed, false, 1.0, 0.1)
	ok(bool(w.ok), "a standing van's roof to a cross van coming across ahead of it: %s" % [w])
	ok(w.has("to_index") and w.has("pa") and w.has("lb"), "the result has LevelReach.transfer's shape (to_index, pa, pb, la, lb)")
	var same := LevelCrossing.transfer(van, x, speed, false, 1.0, 0.1)
	ok(str(same) == str(w), "LevelReach.transfer hands a pair with a cross roof to LevelCrossing.transfer")
	# Cross roof to main roof, both ways round.
	var back := LevelReach.transfer(x, van, speed, true, 1.0, 0.1)
	ok(bool(back.ok), "and back from the cross roof to the van: %s" % [back])
	# The cross roof has gone past: out of reach whichever way the runner jumps.
	var gone := _cross("x2", "van", 6.5, 30.0, 9.0)
	ok(not bool(LevelReach.transfer(van, gone, speed, true).ok), "a cross van 30 m to the side and driving away is out of reach")
	# From a fast truck the cross roof must be where the runner comes down, at that moment.
	var truck := _main("t", "van", 0.0, 0.0, 22.0)
	var still := _cross("y", "van", 12.0, 0.0, 0.01)
	var wt := LevelReach.transfer(truck, still, speed, false, 1.0, 0.1)
	var land_s := float(truck.s) + float(wt.get("pb", 0.0)) + float(truck.v) * float(wt.get("air", 0.0))
	ok(bool(wt.ok) and land_s >= float(still.s) - 1.25 and land_s <= float(still.s) + 1.25,
		"from a truck at 22 m/s onto a cross roof 12 m ahead, the landing is on the roof at the landing moment (%.2f m): %s" % [land_s, wt])
	var faster := _main("t2", "van", 0.0, 0.0, 30.0)
	var passed := _cross("y2", "van", 3.0, 0.0, 0.01)
	ok(not bool(LevelReach.transfer(faster, passed, speed, true, 1.0, 0.1).ok),
		"from a truck at 30 m/s a cross roof only 3 m ahead is far behind by the time the runner comes down: out of reach")
	# Cross roof to cross roof: the same lane (the next van of a group) and the other lane, coming the other way.
	var lead := _cross("a", "van", 10.0, 2.0, 9.0)
	var next := _cross("b", "van", 10.0, 2.0 - 7.0 - 5.0, 9.0)
	ok(bool(LevelReach.transfer(next, lead, speed, false, 1.0, 0.1).ok), "the next van of the same cross lane, 5 m behind: a single jump")
	var other := _cross("c", "van", 13.6, 4.0, -9.0)
	var wo := LevelReach.transfer(lead, other, speed, true, 1.0, 0.1)
	ok(bool(wo.ok), "a cross van in the other cross lane, coming the other way: %s" % [wo])
	ok(is_equal_approx(float(wo.air), LevelReach.air_time(0.0)) or is_equal_approx(float(wo.air), LevelReach.air_time_double(0.0)),
		"between two tops of one height the air time is LevelReach's")
	# Heights: from a flatbed's deck (1.4 m) up to a van's roof (3.2 m).
	var deck := _main("d", "flatbed", -20.0, 0.0, 0.0)
	var up := _cross("u", "van", -11.0, 0.0, 0.5)
	var wu := LevelReach.transfer(deck, up, speed, true, 1.0, 0.1, 0)
	ok(bool(wu.ok), "from a flatbed's deck up to a cross van's roof: %s" % [wu])
	near(float(wu.get("air", 0.0)), LevelReach.air_time(float(wu.to_top[2]) - 1.4), 0.001, "a jump up from a deck to a cross roof takes the air time of that rise")

## The rectangles' answer against a brute-force search of take-off and landing
## points on a grid: whenever some pair of points works, the answer is ok, and
## when the answer is ok its own points work.
func _against_brute_force() -> void:
	var speed := LevelReach.run_speed(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 30
	var kinds := ["van", "flatbed", "sweeper"]
	var disagree := 0
	var wrong_points := 0
	var oks := 0
	var cases := 160
	for n in cases:
		var a: Dictionary
		var b: Dictionary
		var ka: String = kinds[rng.randi() % kinds.size()]
		var kb: String = kinds[rng.randi() % kinds.size()]
		match n % 3:
			0:
				a = _main("a", ka, 0.0, 0.0, rng.randf_range(0.0, 22.0))
				b = _cross("b", kb, rng.randf_range(-6.0, 22.0), rng.randf_range(-16.0, 16.0), rng.randf_range(-12.0, 12.0))
			1:
				a = _cross("a", ka, 0.0, rng.randf_range(-6.0, 6.0), rng.randf_range(-12.0, 12.0))
				b = _main("b", kb, rng.randf_range(-10.0, 22.0), rng.randf_range(-8.0, 8.0), rng.randf_range(0.0, 22.0))
			_:
				a = _cross("a", ka, 0.0, rng.randf_range(-6.0, 6.0), rng.randf_range(-12.0, 12.0))
				b = _cross("b", kb, (0.0 if rng.randi() % 2 == 0 else 3.6), rng.randf_range(-16.0, 16.0), rng.randf_range(-12.0, 12.0))
		var w := LevelCrossing.transfer(a, b, speed, true, 1.0, 0.3)
		var brute := _brute(a, b, speed, 0.3)
		if bool(w.ok):
			oks += 1
			if not _points_work(a, b, w, speed, 0.3):
				wrong_points += 1
		if brute and not bool(w.ok):
			disagree += 1
			print("  brute force finds a way the rectangles miss: a %s b %s" % [a, b])
	ok(disagree == 0, "no case where a grid of take-off and landing points finds a way and transfer() does not (%d of %d cases)" % [disagree, cases])
	ok(wrong_points == 0 and oks >= 20, "every ok answer's own take-off and landing points are on the roofs and within reach (%d ok)" % oks)

func _brute(a: Dictionary, b: Dictionary, speed: float, edge: float) -> bool:
	var dv := LevelCrossing.velocity(b) - LevelCrossing.velocity(a)
	for ta: Dictionary in LevelCrossing.rects(a):
		for tb: Dictionary in LevelCrossing.rects(b):
			for use_double: bool in [false, true]:
				var rise := float(tb.h) - float(ta.h)
				var air := LevelReach.air_time_double(rise) if use_double else LevelReach.air_time(rise)
				if air < 0.0:
					continue
				var reach := speed * air
				for i in 7:
					for j in 7:
						var p := Vector2(lerpf(float(ta.s0) + edge, float(ta.s1) - edge, i / 6.0), lerpf(float(ta.l0) + edge, float(ta.l1) - edge, j / 6.0))
						for k in 7:
							for m in 7:
								var q := Vector2(lerpf(float(tb.s0) + edge, float(tb.s1) - edge, k / 6.0), lerpf(float(tb.l0) + edge, float(tb.l1) - edge, m / 6.0)) + dv * air
								if p.distance_to(q) <= reach - 0.01:
									return true
	return false

func _points_work(a: Dictionary, b: Dictionary, w: Dictionary, speed: float, edge: float) -> bool:
	var air := float(w.air)
	var take := Vector2(float(a.s) + float(w.pa), float(a.side) + float(w.la))
	var land_in_a := Vector2(float(a.s) + float(w.pb), float(a.side) + float(w.lb))
	if take.distance_to(land_in_a) > speed * air + 0.01:
		return false
	var va := LevelCrossing.velocity(a)
	var land := land_in_a + va * air          # on the ground
	var on_a := false
	for ta: Dictionary in LevelCrossing.rects(a):
		on_a = on_a or (take.x >= float(ta.s0) + edge - 0.01 and take.x <= float(ta.s1) - edge + 0.01 and take.y >= float(ta.l0) + edge - 0.01 and take.y <= float(ta.l1) - edge + 0.01)
	var tb: Dictionary = LevelCrossing.rects(b)[int(w.to_index)]
	var vb := LevelCrossing.velocity(b)
	var on_b := land.x >= float(tb.s0) + vb.x * air + edge - 0.01 and land.x <= float(tb.s1) + vb.x * air - edge + 0.01 \
		and land.y >= float(tb.l0) + vb.y * air + edge - 0.01 and land.y <= float(tb.l1) + vb.y * air - edge + 0.01
	return on_a and on_b
