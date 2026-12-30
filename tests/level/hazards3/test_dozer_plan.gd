## the bulldozer, the plan side (LevelBulldozer through
## LevelRoadHazards) on the dozer fixture (fixtures/dozer_road.gd): the
## catalog entry and the data check, the difficulty's warning, the plan's
## timeline (it stands lit for the warning, then drives head-on), the drivers
## in its lane stopping short of it, each shove (aside: along with the blade,
## never through it, then a wreck in the next lane; off: gone over the edge,
## its roof gone at contact and foretold before), the restart replaying it,
## the route search and the validator's findings (a shove during the warning,
## a shove across another vehicle), and the map's mark. Played at the shipped
## movement preset; nothing here runs the game.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/dozer_road.gd")
const DZ := "dz"

func _initialize() -> void:
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_data()
	_warning()
	_aside()
	_off()
	_two()
	_restart()
	_routes()
	_findings()
	_map()
	done()

func _data() -> void:
	ok(LevelCatalog.HAZARDS.has("bulldozer") and bool(LevelCatalog.HAZARDS.bulldozer.timed) and String(LevelCatalog.HAZARDS.bulldozer.needs) == "forced_move",
		"the catalog lists the bulldozer: a timed hazard, a forced move")
	for variant: String in ["", "off", "two", "early", "blocked"]:
		var def: LevelDef = FIXTURE.make(variant)
		ok(LevelBuilder.problems(def).is_empty(), "variant '%s' is sound data: %s" % [variant, LevelBuilder.problems(def)])
	var b := LevelBuilder.new()
	b.level("bad-dozer", "Bad dozer").world(1, 1)
	b.road().lanes(3).straight(600)
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(500)
	b.section("start").at(40)
	b.start_vehicle("van", 3, 16.0)
	b.hazard("dz", "bulldozer").at(300).lanes([1, 2, 3]).param("shove", "sideways").param("side", "up").param("to", 400).starts_off()
	b.event("e").when_player_passes(100).hazard("dz", "fire")
	var problems := LevelBuilder.problems(b.build())
	has_text(problems, "one or two lanes, not 3", "three lanes are refused")
	has_text(problems, "shove is \"off\" or \"aside\"", "an unknown shove is refused")
	has_text(problems, "side is \"out\", \"left\" or \"right\"", "an unknown side is refused")
	has_text(problems, "down the road from at", "a `to` past `at` is refused")

func _warning() -> void:
	var def: LevelDef = FIXTURE.make()
	var w := {}
	for diff: String in LevelCatalog.DIFFICULTIES:
		w[diff] = float(LevelPlan.make(def, diff).hazards[0].warn)
	near(float(w.standard), 1.5, 0.001, "Standard keeps the written warning (1.5 s)")
	near(float(w.easy), 1.8, 0.001, "Easy widens it (x1.2): %.2f s" % float(w.easy))
	ok(float(w.brutal) < 1.5 and float(w.brutal) >= LevelCatalog.WARN_FORCED_MOVE, "Brutal tightens it, never under 1 s: %.3f s" % float(w.brutal))
	var plan := LevelPlan.make(def)
	near(float(plan.hazards[0].active), LevelBulldozer.drive_time(plan.hazards[0]), 0.001, "its active time is its drive (%.1f s)" % float(plan.hazards[0].active))

## The live plan of a variant, and the first and last log times of a kind for an id.
func _log(tr: LevelTrace, what: String, id := "") -> Array:
	return tr.log.filter(func(e: Dictionary) -> bool: return String(e.what) == what and (id == "" or String(e.id) == id))

func _aside() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var tr := plan.live_trace()
	var h: Dictionary = plan.hazards[0]
	var fire: Array = _log(tr, "event", "e_dz")
	ok(fire.size() == 1, "the event fires the bulldozer once")
	var tf := float(fire[0].t)
	ok(String(tr.frame_at(tf + 0.5).hazards[DZ]) == "warn" and String(tr.frame_at(tf + float(h.warn) + 0.3).hazards[DZ]) == "active",
		"it warns for its warning, then is active (driving)")
	var f0: Dictionary = tr.frame_at(tf + 0.5)
	var dz: Array = f0.get("dozers", [])
	ok(dz.size() == 1 and absf(float(dz[0].b) - float(h.at)) < 0.01 and not bool(dz[0].moving), "while it warns it stands with its blade at `at`: %s" % [dz])
	var f1: Dictionary = tr.frame_at(tf + float(h.warn) + 2.0)
	var dz1: Array = f1.get("dozers", [])
	ok(dz1.size() == 1 and absf(float(dz1[0].b) - (float(h.at) - 2.0 * LevelBulldozer.approach(h))) < 0.15 and bool(dz1[0].moving),
		"then its blade comes down the road at `approach` (%.2f m/s): %s" % [LevelBulldozer.approach(h), dz1])
	var stops := _log(tr, "stops")
	var shoves := _log(tr, "shove")
	ok(stops.size() == 3 and shoves.size() == 3, "the cluster's three vehicles stop for it and are shoved: %d stops, %d shoves" % [stops.size(), shoves.size()])
	for e: Dictionary in shoves:
		ok(String(e.mode) == "aside" and not bool(e.early) and not bool(e.rammed) and float(e.t) > tf + float(h.warn),
			"%s: shoved aside after the warning, not rammed (met it at %.2f m/s at %.1f s)" % [e.id, float(e.speed), float(e.t)])
	ok(_log(tr, "shove").filter(func(e: Dictionary) -> bool: return String(e.id).begins_with("convoy") or String(e.id).begins_with("start")).is_empty(),
		"nothing in the runner's lane is touched")
	# Along with the blade, never through it; then a wreck standing in lane 1.
	var worst := -INF
	for frame: Dictionary in tr.frames:
		var list: Array = frame.get("dozers", [])
		if list.is_empty():
			continue
		for v: Dictionary in frame.vehicles:
			if not String(v.id).begins_with("c_"):
				continue
			if absf(float(v.side) - plan.lane_offset(2.0)) < (LevelBulldozer.WIDTH + 2.6) * 0.5:
				worst = maxf(worst, float(v.s) + float(LevelCatalog.VEHICLES[String(v.kind)].length) * 0.5 - float(list[0].b))
	ok(worst <= LevelBulldozer.CONTACT + 0.05, "no shoved body is ever into the blade while it is in the bulldozer's lane (deepest %.2f m)" % worst)
	var end := tr.frames[-1] as Dictionary
	for n in [1, 2, 3]:
		var v: Dictionary = end.by_id.get("c_%d#0" % n, {})
		ok(not v.is_empty() and bool(v.wreck) and absf(float(v.side) - plan.lane_offset(1.0)) < 0.05 and absf(float(v.v)) < 0.01,
			"c_%d stands as a wreck in lane 1: side %.2f, v %.2f" % [n, float(v.get("side", NAN)), float(v.get("v", NAN))])
	var c1 := tr.frame_at(float(shoves[0].t) + 0.2).by_id.get(String(shoves[0].id), {}) as Dictionary
	ok(c1.has(LevelBulldozer.KEY) and not c1.has(LevelHold.ROOF_UNTIL), "a vehicle shoved aside after a stop carries its rider: no roof end")
	var before := tr.frame_at(float(shoves[0].t) - 0.5).by_id.get(String(shoves[0].id), {}) as Dictionary
	ok(before.has(LevelBulldozer.NEXT), "the coming shove's window is foretold before it: %s" % [before.get(LevelBulldozer.NEXT)])

func _off() -> void:
	var plan := LevelPlan.make(FIXTURE.make("off"))
	var tr := plan.live_trace()
	var shoves := _log(tr, "shove")
	ok(shoves.size() == 3, "off: the three are shoved (%d)" % shoves.size())
	for e: Dictionary in shoves:
		ok(String(e.mode) == "off" and not bool(e.early), "%s: off the road, after the warning" % e.id)
		var gone := _log(tr, "gone", String(e.id))
		ok(gone.size() == 1 and String(gone[0].why).begins_with("shoved off the road by dz"), "%s is gone over the left edge: %s" % [e.id, gone])
		var before := tr.frame_at(float(e.t) - 1.0).by_id.get(String(e.id), {}) as Dictionary
		var until := float(before.get(LevelHold.ROOF_UNTIL, INF))
		ok(until <= float(e.t) + 0.05 and until > float(e.t) - 1.5, "%s: its roof end is foretold a second before (%.2f s for the shove at %.2f s)" % [e.id, until, float(e.t)])

func _two() -> void:
	var plan := LevelPlan.make(FIXTURE.make("two"))
	var tr := plan.live_trace()
	var modes := {}
	for e: Dictionary in _log(tr, "shove"):
		modes[String(e.id).get_slice("#", 0)] = String(e.mode)
	ok(modes.size() == 6, "two bulldozers shove all six: %s" % [modes])
	ok(modes.get("c_1") == "off" and modes.get("c_4") == "aside", "lane 1's go off the left edge (no lane there), lane 2's aside into lane 3: %s" % [modes])
	var end := tr.frames[-1] as Dictionary
	var c4: Dictionary = end.by_id.get("c_4#0", {})
	ok(not c4.is_empty() and absf(float(c4.side) - plan.lane_offset(3.0)) < 0.05, "c_4 stands in lane 3")

func _restart() -> void:
	var a := LevelPlan.make(FIXTURE.make()).live_trace()
	var b := LevelPlan.make(FIXTURE.make()).live_trace()
	var la := _log(a, "shove").map(func(e: Dictionary) -> String: return "%s@%.2f" % [e.id, float(e.t)])
	var lb := _log(b, "shove").map(func(e: Dictionary) -> String: return "%s@%.2f" % [e.id, float(e.t)])
	ok(la == lb and not la.is_empty(), "the plan replays the bulldozer identically: %s" % [la])
	var plan := LevelPlan.make(FIXTURE.make())
	var sim := LevelSim.new(plan)
	sim.reset()
	sim.advance_to(12.0)
	var c := sim.clone()
	c.advance_to(20.0)
	sim.advance_to(20.0)
	var same := true
	for v: Dictionary in sim.vehicles:
		var o := c.find(String(v.id))
		same = same and not o.is_empty() and absf(float(o.s) - float(v.s)) < 0.001 and absf(float(o.side) - float(v.side)) < 0.001
	ok(same, "a clone of the plan mid-shove (a restart formation) runs on the same")

func _routes() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var tr := plan.live_trace()
	var res := LevelRoutes.search(tr, LevelRoutes.start_vehicle(plan, 0), 0.0, LevelRoutes.fast(0))
	ok(bool(res.finished), "a route finishes beside the bulldozer: %s" % [res.get("end", "")])
	var bad: Array = []
	for t: Dictionary in res.transfers:
		var land := float(t.t) + float(t.air)
		var to := String(t.to)
		var at: Dictionary = tr.frame_at(land).by_id.get(to, {})
		if at.has(LevelBulldozer.KEY):
			var w: Dictionary = at[LevelBulldozer.KEY]
			if float(w.t0) < land + 0.5 and float(w.t1) > land - 0.2:
				bad.append(to)
	ok(bad.is_empty(), "no landing on a roof while a shove moves it: %s" % [bad])
	# A flight through the bulldozer while it drives is refused.
	var frame := {"t": 0.0, "dozers": [{"id": DZ, "lane": 2, "side": plan.lane_offset(2.0), "b": 100.0, "vb": -8.0, "moving": true}]}
	var a := {"id": "a", "s": 90.0, "side": plan.lane_offset(1.0), "v": 0.0}
	var b := {"id": "b", "s": 110.0, "side": plan.lane_offset(3.0), "v": 0.0}
	var w := {"air": 0.6, "pa": 4.0, "pb": 14.0, "la": 0.0, "lb": plan.lane_offset(3.0) - plan.lane_offset(1.0), "from_top": [0.0, 0.0, 1.4], "needs": "jump"}
	ok(LevelBulldozer.flight_hit(plan, frame, a, b, w), "a low jump across its lane through it is refused")
	(frame.dozers[0] as Dictionary).moving = false
	ok(not LevelBulldozer.flight_hit(plan, frame, a, b, w), "while it stands lit (the warning) it does not kill, so the route search lets it be")

func _findings() -> void:
	var good := LevelValidator.validate(FIXTURE.make(), ["standard"])
	var mine := _mine(good, "standard")
	ok(not mine.is_empty() and mine.all(func(f: Dictionary) -> bool: return bool(f.ok)), "the fixture's bulldozer findings pass: %s" % [mine.map(func(f: Dictionary) -> String: return String(f.text))])
	var warn := _rule(good, "standard", "actionable_warning")
	ok(warn.any(func(f: Dictionary) -> bool: return String(f.text).contains("'dz'") and bool(f.ok)), "rule 3 holds its 1.5 s warning against the 1 s rule")
	var early := _mine(LevelValidator.validate(FIXTURE.make("early"), ["standard"]), "standard")
	ok(early.any(func(f: Dictionary) -> bool: return not bool(f.ok) and String(f.text).contains("while it still shows its warning")),
		"fired with the cluster too close, the shove during the warning is refused: %s" % [early.map(func(f: Dictionary) -> String: return String(f.text))])
	var blocked := _mine(LevelValidator.validate(FIXTURE.make("blocked"), ["standard"]), "standard")
	ok(blocked.any(func(f: Dictionary) -> bool: return not bool(f.ok) and String(f.text).contains("across beside#0")),
		"a shove aside across a vehicle in the next lane is refused: %s" % [blocked.map(func(f: Dictionary) -> String: return String(f.text))])

func _rule(report: Dictionary, diff: String, id: String) -> Array:
	for r: Dictionary in report.difficulties[diff].rules:
		if String(r.id) == id:
			return r.findings
	return []

func _mine(report: Dictionary, diff: String) -> Array:
	return _rule(report, diff, "traffic").filter(func(f: Dictionary) -> bool: return (f.ids as Array).has(DZ))

func _map() -> void:
	var m := LevelMap.draw(FIXTURE.make())
	ok(m.to_svg().contains("bulldozer-dz"), "the map marks the bulldozer")
