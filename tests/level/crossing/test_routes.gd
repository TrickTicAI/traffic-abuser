## the route search through a crossing. The fixture's
## only way over is a cross van used as a stepping stone; with other timing
## there is none; a runner who stays on a cross van is carried off the map; a
## jump across a cross lane with a van coming is hit. Plan only, at the
## shipped movement preset.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/crossing/fixtures/cross_step.gd"

func _initialize() -> void:
	_stepping_stone()
	_timing()
	_carried_off()
	_flight()
	done()

func _plan(edit := Callable()) -> LevelPlan:
	var def := LevelBuilder.from_script(FIXTURE)
	if edit.is_valid():
		var d := def.data.duplicate(true)
		edit.call(d)
		def = LevelDef.from_data(d)
	return LevelPlan.make(def, "standard")

func _uses_cross(res: Dictionary) -> bool:
	for tr: Dictionary in res.transfers:
		if String(tr.to).begins_with("x1_a#"):
			return true
	return false

func _stepping_stone() -> void:
	var plan := _plan()
	var trace := plan.live_trace()
	var start := LevelRoutes.start_vehicle(plan, 0)
	# A runner kept to lane 1 (the beginner's lane list, with the double jump this
	# crossing needs) may still use the cross vans: they are in no lane of the list.
	var kept := LevelRoutes.beginner([1])
	kept.double = true
	kept.name = "lane 1 only, with the double jump"
	for runner: Dictionary in [LevelRoutes.safe(), LevelRoutes.fast(1), kept]:
		var res := LevelRoutes.search(trace, start, 0.0, runner)
		print("  %s: %s, %s, %s" % [runner.name, "finished at %.1f s" % float(res.finish_t) if bool(res.finished) else "not finished", res.transfers, res.end])
		ok(bool(res.finished) and _uses_cross(res), "%s: the route over the crossing steps on a cross van" % runner.name)
	# Without the cross traffic there is no way over: the cross van is needed.
	var bare := _plan(func(d: Dictionary) -> void: d.road.crossings = [])
	var none := LevelRoutes.search(bare.live_trace(), start, 0.0, LevelRoutes.fast(1))
	ok(not bool(none.finished), "with the crossing's traffic taken out, even the fast runner finds no way over (%s)" % none.end)

func _timing() -> void:
	var start := ""
	# The cross vans come only after the van beyond has driven off.
	var late := _plan(func(d: Dictionary) -> void: d.road.crossings[0].flows[0].first = 40.0)
	start = LevelRoutes.start_vehicle(late, 0)
	var res := LevelRoutes.search(late.live_trace(), start, 0.0, LevelRoutes.fast(1))
	ok(not bool(res.finished), "cross vans that come after the van beyond has gone give no way over: %s" % res.end)
	# Cross vans too fast to land on from the held van.
	var fast := _plan(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].speed = 40.0
		d.road.crossings[0].flows[0].every = 0.0)
	var res2 := LevelRoutes.search(fast.live_trace(), start, 0.0, LevelRoutes.safe())
	ok(not bool(res2.finished), "cross vans at 40 m/s give the safe runner no way over: %s" % res2.end)

func _carried_off() -> void:
	var plan := _plan()
	var trace := plan.live_trace()
	var st: Dictionary = LevelCrossing.find(plan.def, "x1").flows[0]
	var t_on := LevelCrossing.arrival(st, 0, 0)
	var res := LevelRoutes.search(trace, "x1_a#0", t_on, LevelRoutes.idle(0))
	ok(not bool(res.finished) and String(res.end).contains("left the map on x1"),
		"a runner who stays on a cross van is lost when it leaves the map: %s" % res.end)
	var one := LevelRoutes.search(trace, "x1_a#1", t_on, LevelRoutes.idle(0))
	ok(String(one.end).contains("x1_a#1: left the map on x1"), "the reason names the van and the crossing: %s" % one.end)

## A jump along the main road over the crossing, with a cross van coming across under it.
func _flight() -> void:
	var speed := LevelReach.run_speed(1)
	var a := {"id": "a", "flow": "a", "k": 0, "kind": "van", "s": 0.0, "side": 0.0, "lane": 1, "v": 0.0, "wreck": false, "off": false}
	var b := {"id": "b", "flow": "b", "k": 0, "kind": "van", "s": 12.0, "side": 0.0, "lane": 1, "v": 0.0, "wreck": false, "off": false}
	var w := LevelReach.transfer(a, b, speed, true, 1.0, 0.1)
	ok(bool(w.ok), "a van roof to the next one 12 m on: %s" % [w])
	var air := float(w.air)
	# Where the flight is half way, a cross van arrives then.
	var mid_s := (float(a.s) + float(w.pa) + float(b.s) + float(w.pb)) * 0.5
	var vs := 10.0
	var x := {"id": "x", "flow": "x", "k": 0, "kind": "van", "s": mid_s, "side": -vs * air * 0.5, "lane": 0, "v": 0.0, "vs": vs,
		"wreck": false, "off": false, LevelCrossing.KEY: "xq"}
	var frame := {"t": 0.0, "vehicles": [a, b, x]}
	# Only a jump low enough is hit: the van's hull top against the flight's height at the middle.
	var top := maxf(3.2, LevelReach.hull_top("van"))
	var y_mid := 3.2 + LevelReach.arc_height(air * 0.5, String(w.needs) == "double jump")
	var expect_hit := y_mid < top
	ok(LevelCrossing.flight_hit(frame, a, b, w) == ("x" if expect_hit else ""),
		"a cross van that is under the middle of the flight when the runner is there: %s (flight %.2f m up there, van %.2f m)" % [LevelCrossing.flight_hit(frame, a, b, w), y_mid, top])
	# The same van passing just before the take-off is no trouble.
	x.side = 8.0
	ok(LevelCrossing.flight_hit(frame, a, b, w) == "", "the same van already past the flight's line is no trouble")
	# Low over a cross lane early in the flight: a sweeper's roof (2.2 m) to the next one.
	var low_a := {"id": "d", "flow": "d", "k": 0, "kind": "sweeper", "s": 0.0, "side": 0.0, "lane": 1, "v": 0.0, "wreck": false, "off": false}
	var low_b := {"id": "e", "flow": "e", "k": 0, "kind": "sweeper", "s": 11.0, "side": 0.0, "lane": 1, "v": 0.0, "wreck": false, "off": false}
	var wl := LevelReach.transfer(low_a, low_b, speed, true, 1.0, 0.1)
	ok(bool(wl.ok), "a sweeper's roof to the next one 11 m on: %s" % [wl])
	if not bool(wl.ok):
		return
	var airl := float(wl.air)
	var y0 := float(wl.from_top[2])
	var dbl := String(wl.needs) == "double jump"
	var f_low := -1.0
	for k in range(2, 16):
		var f := float(k) / 32.0
		if y0 + LevelReach.arc_height(airl * f, dbl) < top - 0.3:
			f_low = f
	ok(f_low > 0.0, "the flight is below a van's roof for its first part (to %.2f of it)" % f_low)
	var at_s := lerpf(float(low_a.s) + float(wl.pa), float(low_a.s) + float(wl.pb), f_low)
	var xl := {"id": "y", "flow": "y", "k": 0, "kind": "van", "s": at_s, "side": -vs * airl * f_low, "lane": 0, "v": 0.0, "vs": vs,
		"wreck": false, "off": false, LevelCrossing.KEY: "xq"}
	ok(LevelCrossing.flight_hit({"t": 0.0, "vehicles": [low_a, low_b, xl]}, low_a, low_b, wl) == "y",
		"a cross van that comes through where the flight is still low is hit (%.2f of the way)" % f_low)
	xl.side = 30.0
	ok(LevelCrossing.flight_hit({"t": 0.0, "vehicles": [low_a, low_b, xl]}, low_a, low_b, wl) == "", "and not when it is far off to the side")
