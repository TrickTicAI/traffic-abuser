## rolling barrels, the plan side (LevelBarrels through
## LevelRoadHazards) on the barrels fixture (fixtures/barrels_road.gd): the
## catalog entry and the data check, the difficulty's warning, the timeline
## (they stand lit for the warning, then roll head-on), what they do to the
## traffic (an oil drum or a crate wrecks the vehicle it meets and the drivers
## behind stop; an explosive drum blows up there with the tanker's blast), the
## rider's roof end foretold, the restart replaying it, the route search and
## the validator's findings (a hit during the warning), and the map's mark.
## Played at the shipped movement preset; nothing here runs the game.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/barrels_road.gd")
const BZ := "bz"

func _initialize() -> void:
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_data()
	_warning()
	_roll()
	_boom()
	_restart()
	_routes()
	_findings()
	ok(LevelMap.draw(FIXTURE.make()).to_svg().contains("barrels-bz"), "the map marks the barrels")
	done()

func _log(tr: LevelTrace, what: String, id := "") -> Array:
	return tr.log.filter(func(e: Dictionary) -> bool: return String(e.what) == what and (id == "" or String(e.id) == id))

func _data() -> void:
	ok(LevelCatalog.HAZARDS.has("barrels") and bool(LevelCatalog.HAZARDS.barrels.timed) and String(LevelCatalog.HAZARDS.barrels.needs) == "forced_move",
		"the catalog lists the barrels: a timed hazard, a forced move")
	for variant: String in ["", "boom", "early"]:
		ok(LevelBuilder.problems(FIXTURE.make(variant)).is_empty(), "variant '%s' is sound data" % variant)
	var b := LevelBuilder.new()
	b.level("bad-barrels", "Bad barrels").world(1, 1)
	b.road().lanes(4).straight(600)
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(500)
	b.section("start").at(40)
	b.start_vehicle("van", 3, 16.0)
	b.hazard("bz", "barrels").at(300).lanes([1, 2, 3, 4]).param("count", 5).param("kinds", ["oil", "fish"]).param("to", 400).starts_off()
	b.event("e").when_player_passes(100).hazard("bz", "fire")
	var problems := LevelBuilder.problems(b.build())
	has_text(problems, "one to three lanes, not 4", "four lanes are refused")
	has_text(problems, "count is 1 to 4 barrels a lane, not 5", "five a lane are refused")
	has_text(problems, "kind 'fish' is not one of", "an unknown kind is refused")
	has_text(problems, "down the road from at", "a `to` past `at` is refused")

func _warning() -> void:
	var def: LevelDef = FIXTURE.make()
	near(float(LevelPlan.make(def, "standard").hazards[0].warn), 1.5, 0.001, "Standard keeps the written warning")
	near(float(LevelPlan.make(def, "easy").hazards[0].warn), 1.8, 0.001, "Easy widens it")
	var brutal := float(LevelPlan.make(def, "brutal").hazards[0].warn)
	ok(brutal < 1.5 and brutal >= LevelCatalog.WARN_FORCED_MOVE, "Brutal tightens it, never under 1 s: %.3f s" % brutal)

func _roll() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var tr := plan.live_trace()
	var h: Dictionary = plan.hazards[0]
	var tf := float(_log(tr, "event", "e_bz")[0].t)
	var f0: Dictionary = tr.frame_at(tf + 0.5)
	var list: Array = f0.get("barrels", [])
	ok(list.size() == 3 and list.all(func(x: Dictionary) -> bool: return not bool(x.rolling)), "three barrels stand during the warning: %d" % list.size())
	var gap := float(LevelBarrels.param(h, "gap"))
	ok(list.size() == 3 and absf(float(list[0].s) - float(h.at)) < 0.01 and absf(float(list[2].s) - float(h.at) - 2.0 * gap) < 0.01,
		"from `at` up the road, `gap` apart: %s" % [list.map(func(x: Dictionary) -> float: return snappedf(float(x.s), 0.1))])
	ok(list.map(func(x: Dictionary) -> String: return String(x.kind)) == ["oil", "crate", "oil"], "kinds cycle barrel by barrel")
	var f1: Dictionary = tr.frame_at(tf + float(h.warn) + 1.0)
	var l1: Array = f1.get("barrels", [])
	ok(not l1.is_empty() and bool(l1[0].rolling) and absf(float(l1[0].s) - (float(h.at) - LevelBarrels.roll_speed(h))) < 0.15,
		"then they roll head-on at `approach` (%.2f m/s)" % LevelBarrels.roll_speed(h))
	var hits := _log(tr, "barrel")
	ok(hits.size() == 3 and hits.all(func(e: Dictionary) -> bool: return String(e.id) == "c_1#0" and not bool(e.early)),
		"all three meet c_1 (the first and its wreck), after the warning: %s" % [hits.map(func(e: Dictionary) -> String: return "%s %s" % [e.kind, e.id])])
	var w := _log(tr, "wreck", "c_1#0")
	ok(w.size() == 1 and String(w[0].why).begins_with("hit by a rolling oil drum of bz") and absf(float(w[0].t) - float(hits[0].t)) < 0.01, "the oil drum wrecks c_1: %s" % [w])
	ok(_log(tr, "pileup").is_empty() and _log(tr, "wreck", "c_2#0").is_empty() and _log(tr, "wreck", "c_3#0").is_empty(), "the drivers behind stop for its hazard lights: no pile-up")
	var t_hit := float(hits[0].t)
	var before := tr.frame_at(t_hit - 1.0).by_id.get("c_1#0", {}) as Dictionary
	var until := float(before.get(LevelHold.ROOF_UNTIL, INF))
	ok(until <= t_hit + 0.05 and until > t_hit - 1.0, "c_1's roof end is foretold a second ahead (%.2f s for the hit at %.2f s)" % [until, t_hit])
	ok(_log(tr, "barrel").all(func(e: Dictionary) -> bool: return tr.frame_at(float(e.t) + 0.2).get("barrels", []).all(func(x: Dictionary) -> bool: return int(x.n) != int(e.n))),
		"a barrel that met something is off the road")

func _boom() -> void:
	var plan := LevelPlan.make(FIXTURE.make("boom"))
	var tr := plan.live_trace()
	var ex := _log(tr, "explode", "bz.0")
	ok(ex.size() == 1 and absf(float(ex[0].side) - plan.lane_offset(1.0)) < 0.01, "the explosive drum blows up in lane 1 where it meets c_1: %s" % [ex])
	if ex.is_empty():
		return
	var f: Dictionary = tr.frame_at(float(ex[0].t))
	ok((f.get("blasts", []) as Array).any(func(b: Dictionary) -> bool: return String(b.id) == "bz.0"), "the trace's frame holds the blast (the route search's kill and throw)")
	var w := _log(tr, "wreck", "c_1#0")
	ok(w.size() == 1 and String(w[0].why) == "explosion of bz.0", "the blast wrecks c_1: %s" % [w])
	ok(_log(tr, "wreck").all(func(e: Dictionary) -> bool: return not String(e.id).begins_with("convoy")), "nothing in the runner's lane 4 is in its reach")

func _restart() -> void:
	var a := LevelPlan.make(FIXTURE.make()).live_trace()
	var b := LevelPlan.make(FIXTURE.make()).live_trace()
	var la := _log(a, "barrel").map(func(e: Dictionary) -> String: return "%s@%.2f" % [e.id, float(e.t)])
	ok(la == _log(b, "barrel").map(func(e: Dictionary) -> String: return "%s@%.2f" % [e.id, float(e.t)]) and not la.is_empty(), "the plan replays the barrels identically: %s" % [la])
	var sim := LevelSim.new(LevelPlan.make(FIXTURE.make()))
	sim.reset()
	sim.advance_to(10.5)
	var c := sim.clone()
	c.advance_to(14.0)
	sim.advance_to(14.0)
	ok(c.log.size() == sim.log.size() and str(c.hazard_switch(BZ).get(LevelBarrels.STATE)) == str(sim.hazard_switch(BZ).get(LevelBarrels.STATE)),
		"a clone mid-roll (a restart formation) meets the same: %s" % [sim.hazard_switch(BZ).get(LevelBarrels.STATE)])

func _routes() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var tr := plan.live_trace()
	var res := LevelRoutes.search(tr, LevelRoutes.start_vehicle(plan, 0), 0.0, LevelRoutes.fast(0))
	ok(bool(res.finished), "a route finishes beside the barrels: %s" % [res.get("end", "")])
	var frame := {"t": 0.0, "barrels": [{"id": BZ, "n": 0, "kind": "oil", "lane": 2, "side": plan.lane_offset(2.0), "s": 100.0, "vs": -9.0, "rolling": true, "top": 2.4}]}
	var a := {"id": "a", "s": 90.0, "side": plan.lane_offset(1.0), "v": 0.0}
	var b := {"id": "b", "s": 110.0, "side": plan.lane_offset(3.0), "v": 0.0}
	var w := {"air": 0.6, "pa": 4.0, "pb": 14.0, "la": 0.0, "lb": plan.lane_offset(3.0) - plan.lane_offset(1.0), "from_top": [0.0, 0.0, 0.3], "needs": "jump"}
	ok(LevelBarrels.flight_hit(frame, a, b, w), "a low flight across its lane through a rolling barrel is refused")
	w.from_top = [0.0, 0.0, 3.0]
	ok(not LevelBarrels.flight_hit(frame, a, b, w), "one from a roof clears it")

func _findings() -> void:
	var good := _mine(LevelValidator.validate(FIXTURE.make(), ["standard"]))
	ok(not good.is_empty() and good.all(func(f: Dictionary) -> bool: return bool(f.ok)), "the fixture's barrel findings pass: %s" % [good.map(func(f: Dictionary) -> String: return String(f.text))])
	var early := _mine(LevelValidator.validate(FIXTURE.make("early"), ["standard"]))
	ok(early.any(func(f: Dictionary) -> bool: return not bool(f.ok) and String(f.text).contains("while it still shows its warning")),
		"fired with the cluster at the barrels, a hit during the warning is refused: %s" % [early.map(func(f: Dictionary) -> String: return String(f.text))])

func _mine(report: Dictionary) -> Array:
	for r: Dictionary in report.difficulties.standard.rules:
		if String(r.id) == "traffic":
			return (r.findings as Array).filter(func(f: Dictionary) -> bool: return (f.ids as Array).has(BZ))
	return []
