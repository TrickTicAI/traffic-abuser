## the hold read from the roof (LevelHoldCue, hold_cue.gd) in the
## running game on the hold fixture (fixtures/hold_road.gd). A runner stands
## still on the start van, looking ahead with the first-person camera:
##   - reading() on every difficulty: full at 0, cool for a while, amber in
##     the last AMBER_FULL s, empty and red flashing in the signal;
##   - the ring's place beside the speed block is in no other HUD slot, the
##     middle of the view or the hands' band, at every size and UI scale the
##     HUD layout test plays;
##   - at 1 s of roof time the cue is on the start van (and on no other body),
##     cool, with the fuse ahead of the feet lit for the hold left, and its
##     late warning lamps are in the lower part of the first-person view; the
##     HUD ring shows the same share;
##   - at HOLD_TIME - 1 s it is amber and the fuse is shorter;
##   - at HOLD_TIME the plan signals, the body is warned (horn) and the cue is
##     red and flashes (both beats seen) on the plan clock;
##   - the game's beacon bar over that roof (Feel's HazardBeacon, attached here
##     as Feel does on the warning) is see-through while the runner is on it;
##   - a restart reads the same at the same plan times;
##   - Easy and Brutal signal at their own HOLD_TIME.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hold/fixtures/hold_road.gd")
const TICK := 1.0 / 120.0
const START := "start.start#0"
## What the HUD layout test plays (tests/hud_layout.gd).
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1680, 1050),
	Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(5120, 1440),
	Vector2i(1280, 800), Vector2i(1706, 720), Vector2i(1720, 720), Vector2i(2560, 720)]
const SCALES := [0.8, 1.0, 1.3]

var lab: Lab
## The ring as the game's 16:9 canvas has it (a headless window is square):
## a LevelHud in a 1280x720 SubViewport, given the run's ring's reading.
var view16: SubViewport
var ring16: LevelHoldCue.Ring

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_readings()
	_ring_place()
	lab = Lab.make(self)
	var run := _make("standard")
	var a := await _stand(run, "standard")
	_report(a, "standard")
	var b := await _stand(run, "standard, a restart")
	ok(not a.is_empty() and not b.is_empty() and a.trace == b.trace and absf(float(a.signal_t) - float(b.signal_t)) < 0.001,
		"a restart reads the same at the same plan times (%d plan steps compared; signal %.2f / %.2f s)" % [(a.trace as Array).size(), a.signal_t, b.signal_t])
	run.queue_free()
	await physics_frame
	for d: String in ["easy", "brutal"]:
		var r := _make(d)
		var m := await _stand(r, d)
		_report(m, d)
		r.queue_free()
		await physics_frame
	lab.release_all()
	done()

func _readings() -> void:
	for d: String in ["easy", "standard", "brutal"]:
		var hold := float(LevelCatalog.HOLD_TIME[d])
		var r0 := LevelHoldCue.reading(0.0, hold, {}, 0.0)
		var r1 := LevelHoldCue.reading(1.0, hold, {}, 1.0)
		var late := LevelHoldCue.reading(hold - 1.0, hold, {}, hold - 1.0)
		var end := LevelHoldCue.reading(hold, hold, {}, hold)
		ok(r0.phase == "hold" and float(r0.share) == 1.0 and r0.colour == LevelHoldCue.COOL, "%s: full and cool at 0" % d)
		near(float(r1.share), (hold - 1.0) / hold, 0.001, "%s: at 1 s the share is the hold left" % d)
		ok(r1.colour == LevelHoldCue.COOL if hold - 1.0 >= LevelHoldCue.AMBER_FROM else true, "%s: still cool at 1 s (%s)" % [d, r1.colour])
		ok(late.colour == LevelHoldCue.AMBER, "%s: amber 1 s before the hold (%s)" % [d, late.colour])
		ok(float(end.share) == 0.0, "%s: empty at the hold" % d)
		var o := {"warn_t": hold, "t": hold + LevelCatalog.LEAVE_SIGNAL}
		var s0 := LevelHoldCue.reading(hold, hold, o, hold)
		var s1 := LevelHoldCue.reading(hold, hold, o, hold + 0.2)
		var s2 := LevelHoldCue.reading(hold, hold, o, hold + LevelCatalog.LEAVE_SIGNAL)
		ok(s0.phase == "signal" and s0.colour == LevelHoldCue.RED and bool(s0.lit) and not bool(s1.lit) and float(s0.share) == 1.0 and float(s2.share) == 0.0,
			"%s: the signal is red, flashes on the plan clock and counts its %s s down" % [d, LevelCatalog.LEAVE_SIGNAL])

func _ring_place() -> void:
	var bad: Array[String] = []
	var slots := ["clock", "score", "subtitle", "banner", "notice", "speed", "callouts", "tiles", "effects", "cue_left", "cue_right", "centre", "hands"]
	for size: Vector2i in SIZES:
		for s: float in SCALES:
			var f := HudLayout.frame(Vector2(size), s)
			var at := LevelHoldCue.ring_rect(f)
			var tag := "%dx%d at %.1f" % [size.x, size.y, s]
			if at.size.x < LevelHoldCue.RING_MIN * float(f.r) - 0.01:
				bad.append("%s: no room (%s)" % [tag, at])
				continue
			if not Rect2(Vector2.ZERO, Vector2(size)).encloses(at):
				bad.append("%s: off the screen" % tag)
			for k: String in slots:
				if (f[k] as Rect2).intersects(at):
					bad.append("%s: in %s" % [tag, k])
	ok(bad.is_empty(), "the HUD ring has its own place beside the speed block at %d sizes and %d UI scales: %s" % [SIZES.size(), SCALES.size(), "; ".join(bad.slice(0, 6))])

func _make(difficulty: String) -> LevelRun:
	var run := LevelRun.create(FIXTURE.make(""), difficulty)
	ok(run.problems.is_empty(), "%s: the fixture loads: %s" % [difficulty, run.problems])
	root.add_child(run)
	run.build()
	return run

## Stand a runner on the start van, looking ahead, until the signal has flashed a while.
func _stand(run: LevelRun, where: String) -> Dictionary:
	await physics_frame
	var start := run.place(0)
	if start == null:
		ok(false, "%s: a start vehicle" % where)
		return {}
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var hold := LevelHold.hold_time(run.plan)
	var m := {"hold": hold, "signal_t": NAN, "one": {}, "late": {}, "signal": {}, "beats": {}, "warned": false, "elsewhere": [], "trace": []}
	var body := run.body_of(START)
	body.warned.connect(func(_v: Vehicle) -> void: m.warned = true)
	body.warned.connect(func(w: Vehicle) -> void: HazardBeacon.attach(w, null))       # as the game's Feel does
	var steps := -1
	var ticks := 0
	while ticks < 120 * 12:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		var v := run.sim.find(START)
		if v.is_empty() or not is_instance_valid(body):
			break
		var deck := LevelHoldCue.deck_of(body)
		var roof := float(v.get(LevelHold.ROOF, 0.0))
		if int(run.sim.time / LevelPlan.DT + 0.5) != steps and deck != null:
			steps = int(run.sim.time / LevelPlan.DT + 0.5)
			(m.trace as Array).append([snappedf(run.sim.time, 0.01), snappedf(float(deck.reading.share), 0.001), deck.reading.colour, deck.reading.lit])
		for vid: String in run.bodies:
			var o := run.body_of(vid)
			if vid != START and o != null and LevelHoldCue.deck_of(o) != null and not (m.elsewhere as Array).has(vid):
				(m.elsewhere as Array).append(vid)
		if not v.has(LevelHold.ORDER):
			if roof >= 1.0 - 0.001 and (m.one as Dictionary).is_empty():
				m.one = _look(run, body, deck, roof)
			if roof >= hold - 1.0 - 0.001 and (m.late as Dictionary).is_empty():
				m.late = _look(run, body, deck, roof)
		else:
			if (m.signal as Dictionary).is_empty():
				m.signal_t = run.sim.time
				m.signal = _look(run, body, deck, roof)
			if deck != null:
				m.beats[bool(deck.reading.lit)] = true
			var beacon := body.get_node_or_null("HazardBeacon")
			if beacon != null and run.sim.time >= float(m.signal_t) + 0.2:
				for n: Node in beacon.get_children():
					if n is GeometryInstance3D:
						m.beacon_seen = true
						m.beacon_clear = bool(m.get("beacon_clear", true)) and (n as GeometryInstance3D).transparency == 1.0
			if run.sim.time >= float(m.signal_t) + 1.0:
				break
	print("CUE %s: %s" % [where, {"one": m.one, "late": m.late, "signal": m.signal, "beats": m.beats, "elsewhere": m.elsewhere}])
	player.queue_free()
	return m

## What the cue and the ring show now, and how many lamps the camera sees low in the view.
func _look(run: LevelRun, body: Vehicle, deck: LevelHoldCue.Deck, roof: float) -> Dictionary:
	if deck == null:
		return {"deck": false, "roof": roof}
	var ring := run.hud.get_node_or_null(LevelHoldCue.RING_NAME) as LevelHoldCue.Ring if run.hud != null else null
	if view16 == null:
		view16 = SubViewport.new()
		view16.disable_3d = true
		view16.size = Vector2i(1280, 720)
		root.add_child(view16)
		var level := LevelHud.new()
		view16.add_child(level)
		ring16 = LevelHoldCue.Ring.new()
		level.add_child(ring16)
	if ring != null:
		ring16.reading = ring.reading
		ring16.relayout()
	var cam: Camera3D = lab.camera
	var view := cam.get_viewport().get_visible_rect().size
	var low := 0
	for l in deck.lamps():
		if not l.visible or cam.is_position_behind(l.global_position):
			continue
		var p := cam.unproject_position(l.global_position)
		if p.x >= 0.0 and p.x <= view.x and p.y >= view.y * 0.5 and p.y <= view.y:
			low += 1
	var c := deck.counts()
	return {"deck": true, "roof": snappedf(roof, 0.01), "phase": deck.reading.phase, "share": float(deck.reading.share), "colour": deck.reading.colour,
		"lit": deck.reading.lit, "front": c.front, "visible": deck.visible, "ahead": c.rails_ahead, "ahead_lit": c.rails_ahead_lit, "low_in_view": low,
		"ring": ring != null and ring16.showing(), "ring_at": ring16.get_global_rect(), "ring_share": float(ring.reading.get("share", -1.0)) if ring != null else -1.0, "on_body": deck.get_parent() == body}

func _report(m: Dictionary, d: String) -> void:
	if m.is_empty():
		return
	var hold := float(m.hold)
	near(hold, float(LevelCatalog.HOLD_TIME[d]), 0.001, "%s: the hold is %s s" % [d, LevelCatalog.HOLD_TIME[d]])
	var one: Dictionary = m.one
	var late: Dictionary = m.late
	var sig: Dictionary = m.signal
	ok(bool(one.get("deck", false)) and bool(one.on_body), "%s: at 1 s of roof the cue is on the van the runner stands on" % d)
	if bool(one.get("deck", false)):
		ok(one.phase == "hold" and near_share(float(one.share), (hold - float(one.roof)) / hold), "%s: at 1 s it counts the hold (share %.3f at roof %.2f s)" % [d, one.share, one.roof])
		ok(one.colour == LevelHoldCue.COOL or hold - 1.0 < LevelHoldCue.AMBER_FROM, "%s: cool light at 1 s (%s)" % [d, one.colour])
		ok(one.visible == (hold - float(one.roof) <= LevelHoldCue.AMBER_FROM), "%s: no deck overlay before the warning window" % d)
		ok(int(one.ahead) > 0 and absf(float(one.ahead_lit) / float(one.ahead) - float(one.share)) <= 1.0 / float(one.ahead) + 0.2,
			"%s: the fuse ahead of the feet is lit for the hold left (%d of %d lamps, share %.2f)" % [d, one.ahead_lit, one.ahead, one.share])
		ok(late.visible and int(late.front) >= 3 and int(late.low_in_view) >= 4, "%s: %d cue lamps are in the lower half of the first-person view looking ahead" % [d, late.low_in_view])
		ok(bool(one.ring) and (one.ring_at as Rect2).position.distance_to(LevelHoldCue.ring_rect(HudLayout.frame(Vector2(1280, 720), 1.0)).position) < 1.0 and absf(float(one.ring_share) - float(one.share)) < 0.001, "%s: the HUD ring shows the same share (%.3f) beside the speed block at 1280x720 (%s)" % [d, one.ring_share, one.ring_at])
	ok(bool(late.get("deck", false)) and _amber(late.colour) and float(late.share) < float(one.get("share", 1.0)) and int(late.ahead_lit) < int(one.get("ahead_lit", 0)) + 1,
		"%s: at HOLD_TIME - 1 s it is amber and the fuse shorter (share %s, %s lamps ahead lit)" % [d, late.get("share"), late.get("ahead_lit")])
	near(float(m.signal_t), hold, 0.15, "%s: the signal at HOLD_TIME (plan %.2f s)" % [d, m.signal_t])
	ok(bool(sig.get("deck", false)) and sig.visible and sig.phase == "signal" and sig.colour == LevelHoldCue.RED and bool(m.warned),
		"%s: in the signal the cue is red and the horn sounds (warned %s)" % [d, m.warned])
	ok((m.beats as Dictionary).has(true) and (m.beats as Dictionary).has(false), "%s: the signal flashes (lit and dark beats seen)" % d)
	ok((m.elsewhere as Array).is_empty(), "%s: no other body carries a cue: %s" % [d, m.elsewhere])
	ok(bool(m.get("beacon_seen", false)) and bool(m.get("beacon_clear", false)), "%s: the game's beacon bar over the roof the runner stands on is see-through (it would cover the deck)" % d)

func _amber(c: Color) -> bool:
	var a := LevelHoldCue.AMBER
	return absf(c.r - a.r) + absf(c.g - a.g) + absf(c.b - a.b) < 0.02

func near_share(a: float, b: float) -> bool:
	return absf(a - b) < 0.03
