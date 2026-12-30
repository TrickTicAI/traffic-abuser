## the level bot plays the crossing-and-bend fixture
## (fixtures/cross_and_bend.gd) in the real dressed game, at the movement
## preset the game ships with. Shared by test_bot.gd (the plan and Standard
## on three seeds) and test_bot_restarts.gd (Standard from each checkpoint,
## Easy and Brutal).
##
## A run is one automated run of main.tscn, the level loaded as a menu would,
## the bot pressing only input actions, until it finishes, stops or
## LIMIT_SECONDS pass. While it plays, every physics tick notes what the
## runner stands on, the slider's body (its slide_wide() and whether it is
## ever a wreck) and every other body that becomes a wreck. Counted in
## physics ticks; nothing waits on a clock.
##
## Each run must finish under the two-star time, labelled automated, never
## stall and never die; stand on a cross van's roof at least RIDE_MIN s
## before it leaves it (a run from cp2, past the crossing, has no crossing to
## ride); ride the named slider (outer lane) and be off it before its slide;
## and see the slider leave the road: told to slide, gone from the plan and
## from the bodies, and nobody a wreck; and the same for the van ahead of it
## in the outer lane (LEADER), which slides early in the bend: the slider's
## own signal starts at least ORDER_GAP s after the van ahead has slid. And,
## in the dressed game, nothing of the cross road (its deck, edge pieces or
## the main road's barrier ends) lies past the marked line (past_line()).
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/crossing/fixtures/cross_and_bend.gd"
const CROSS := "x1_l#"
## The flatbed in the outer lane that signals and slides wide at the bend.
const SLIDER := "outer#0"
## The van ahead of it in the outer lane that slides wide about a second earlier.
const LEADER := "lead#0"
## Seconds the runner stands on a cross roof before it steps off.
const RIDE_MIN := 0.7
## The slider's own signal starts at least this long after the van ahead slid.
const ORDER_GAP := 0.8
## Safety net per run (game seconds); a run from the start finishes in about 43.
const LIMIT_SECONDS := 75.0
const TICK := 1.0 / 120.0

## What every run must show. `crosses`: false for a run that starts past the crossing.
func judge(r: Dictionary, label: String, crosses := true) -> void:
	var st: Dictionary = r.get("stall", {})
	ok(bool(r.automated), "%s: the run is labelled automated" % label)
	ok(not bool(r.stalled), "%s: the bot never stalls%s" % [label, "" if st.is_empty() else ": it stood at %.0f m on %s" % [float(st.get("s", 0.0)), st.get("on", "?")]])
	ok(bool(r.finished) and float(r.time) < float(r.par), "%s: finished %s in %.2f s (two-star par %.1f)" % [label, r.finished, float(r.time), float(r.par)])
	ok(int(r.deaths) == 0, "%s: never dead (deaths %d; first: %s)" % [label, int(r.deaths), r.first_death])
	var w: Dictionary = r.watch
	if crosses:
		var rides: Array = w.rides
		var short: Array = rides.filter(func(x: Dictionary) -> bool: return float(x.stood) < RIDE_MIN)
		ok(not rides.is_empty() and short.is_empty(),
			"%s: it rides a cross van, standing on its roof at least %.1f s before it leaves it: %s" % [label, RIDE_MIN, rides])
	ok(bool(w.on_slider), "%s: it rides the slider %s in the outer lane" % [label, SLIDER])
	ok(int(w.slides) >= 1 and not bool(w.on_after_slide) and float(w.off_before) > 0.0,
		"%s: it is off the slider before its slide (slides seen %d; left it %.2f s before; on it after the slide: %s)" % [
			label, int(w.slides), float(w.off_before), w.on_after_slide])
	ok(bool(w.gone) and bool(w.body_gone) and not bool(w.slider_wreck) and (w.wrecks as Array).is_empty(),
		"%s: the slider leaves the road (gone from the plan %s, from the bodies %s), never a wreck (%s), and nobody else wrecks: %s" % [
			label, w.gone, w.body_gone, w.slider_wreck, w.wrecks])
	var order := float(w.order)
	ok(order >= ORDER_GAP, "%s: the van ahead slides first: the slider's own signal starts %.2f s after the van ahead slid (at least %.1f)" % [label, order, ORDER_GAP])
	ok((w.past_line as Array).is_empty(), "%s: nothing of the cross road's dress lies past the marked line: %s" % [label, w.past_line])
	var ld: Dictionary = w.leader
	ok(int(ld.slides) >= 1 and bool(ld.gone) and bool(ld.body_gone) and not bool(ld.wreck),
		"%s: the van ahead (%s) slides too (%d), is gone from the plan %s and from the bodies %s, never a wreck (%s)" % [
			label, LEADER, int(ld.slides), ld.gone, ld.body_gone, ld.wreck])

## One automated run in the dressed game, optionally restarted at checkpoint `checkpoint`.
func play(difficulty: String, seed_value: int, checkpoint := "") -> Dictionary:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(FIXTURE, difficulty)
	if checkpoint != "":
		var section := LevelBotRun.section_index(game, checkpoint)
		ok(section > 0, "the fixture has the checkpoint %s on %s" % [checkpoint, difficulty])
		await LevelBotRun.place_at(self, game, section)
	var bot := LevelBotRun.make_bot(game, seed_value, LevelBot.FAST)
	bot.max_restarts = 3
	var w := {"rides": [], "on_slider": false, "slides": 0, "off_before": -1.0, "on_after_slide": false,
		"gone": false, "body_gone": false, "slider_wreck": false, "wrecks": [],
		"leader": {"slides": 0, "gone": false, "body_gone": false, "wreck": false}, "order": -INF, "past_line": []}
	var lead_body: Vehicle = null
	var cross_id := ""
	var cross_ticks := 0
	# Ticks, kept in a dictionary as the slide's handler changes them (a lambda
	# captures locals by value): now, the last one on the slider, the slide's.
	var k := {"now": 0, "slider_last": -1, "slid": -1, "warned": -1, "lead_slid": -1}
	w.past_line = past_line(game.course as LevelRun)
	var body: Vehicle = null
	var limit := int(LIMIT_SECONDS * 120.0)
	var ticks := 0
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		k.now = ticks
		var run := game.course as LevelRun
		if run == null:
			continue
		var on := ""
		if game.player != null and is_instance_valid(game.player) and game.player.on_ground:
			on = bot._ground_key().get_slice("/", 0)
		# Standing on a cross roof: how long, until the runner leaves it.
		if on.begins_with(CROSS) and on == cross_id:
			cross_ticks += 1
		elif on.begins_with(CROSS):
			cross_id = on
			cross_ticks = 1
		elif cross_id != "" and on != "":
			(w.rides as Array).append({"van": cross_id, "stood": snappedf(float(cross_ticks) * TICK, 0.01), "then": on})
			cross_id = ""
		if on == SLIDER:
			w.on_slider = true
			k.slider_last = ticks
			if int(k.slid) >= 0:
				w.on_after_slide = true
		var b := run.body_of(SLIDER)
		if b != null and b != body:
			body = b
			body.warned.connect(func(_v: Vehicle) -> void: k.warned = int(k.now))
			body.slid.connect(func(_v: Vehicle) -> void:
				w.slides = int(w.slides) + 1
				k.slid = int(k.now)
				w.off_before = float(int(k.now) - int(k.slider_last)) * TICK if int(k.slider_last) >= 0 else -1.0)
		if body != null and is_instance_valid(body):
			w.slider_wreck = bool(w.slider_wreck) or body.is_wreck
		for vid: String in run.bodies:
			var o := run.body_of(vid)
			if o != null and o.is_wreck and vid != SLIDER and vid != LEADER and not (w.wrecks as Array).has(vid):
				(w.wrecks as Array).append(vid)
		if int(k.slid) >= 0:
			w.gone = bool(w.gone) or run.sim.find(SLIDER).is_empty()
			w.body_gone = bool(w.body_gone) or run.body_of(SLIDER) == null
		# The van ahead: told to slide, then gone, never a wreck.
		var ld: Dictionary = w.leader
		var lb := run.body_of(LEADER)
		if lb != null and lb != lead_body:
			lead_body = lb
			lead_body.slid.connect(func(_v: Vehicle) -> void:
				ld.slides = int(ld.slides) + 1
				k.lead_slid = int(k.now))
		if lead_body != null and is_instance_valid(lead_body):
			ld.wreck = bool(ld.wreck) or lead_body.is_wreck
		if int(ld.slides) >= 1:
			ld.gone = bool(ld.gone) or run.sim.find(LEADER).is_empty()
			ld.body_gone = bool(ld.body_gone) or run.body_of(LEADER) == null
	if int(k.warned) >= 0 and int(k.lead_slid) >= 0:
		w.order = float(int(k.warned) - int(k.lead_slid)) * TICK
	var r := bot.result()
	r.log = bot.log
	r.watch = w
	print("  run %s seed %d%s: finished %s in %.2f s, deaths %d, stalled %s, transfers %d; %s" % [difficulty, seed_value,
		" from " + checkpoint if checkpoint != "" else "", r.finished, float(r.time), int(r.deaths), r.stalled, int(r.transfers), w])
	for e: Dictionary in bot.log:
		if ["takeoff", "landed", "death", "stall", "missed"].has(String(e.what)):
			print("    %s" % JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	return r

## Every piece of the cross road's dress (LevelCrossRun's CrossDress: decks,
## edge pieces, the main road's barrier ends) that lies past a marked line
## over the lanes that end there.
static func past_line(run: LevelRun) -> Array:
	var out: Array = []
	if run == null or run.cross == null:
		return out
	var dress := run.cross.find_child("CrossDress", false, false)
	if dress == null:
		return ["no CrossDress (the look did not dress the cross road)"]
	var half := LevelCrossing.main_half(run.def)
	for c: Dictionary in LevelCrossing.list(run.def):
		var end := half + float(c.get("ride_out", LevelCrossing.DEFAULT_RIDE_OUT))
		for sigma: float in [-1.0, 1.0]:
			var lo := INF
			var hi := -INF
			for lane in range(1, int(c.lanes) + 1):
				if LevelCrossRun._reach(c, lane, sigma) < LevelCrossRun.APPROACH:
					var span := LevelCrossRun._lane_span(c, lane)
					lo = minf(lo, span.x)
					hi = maxf(hi, span.y)
			if lo == INF:
				continue
			for mi: Node in dress.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				var box := LevelCrossRun.local_box(run, c, m.global_transform, m.get_aabb())
				var a: Vector3 = box[0]
				var b: Vector3 = box[1]
				var beyond := b.x > end + 1.0 if sigma > 0.0 else a.x < -(end + 1.0)
				if beyond and b.z > lo and a.z < hi:
					out.append("%s (%.1f..%.1f m across)" % [m.name, a.x, b.x])
	return out
