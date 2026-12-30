## a drum on a roof (the barrels hazard's `roof` option,
## LevelRoofDrum through LevelBarrels and LevelRoadHazards) on the roof drum
## fixture (fixtures/roof_drum.gd), the plan side: the catalog's word and the
## data check, the difficulty's warning, the window it sweeps the roof (from
## the fire plus the warning until it is off the edge), the roof's end on the
## carrying vehicle in that window and given back after it, the trace's
## window, the route search (no rider through it, no landing in it), a
## restart and a clone replaying it, the validator's finding and the map.
## Played at the shipped movement preset; nothing here runs the game.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/roof_drum.gd")
const RD := "rd"
const TANKER := "c_1#0"

func _initialize() -> void:
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_data()
	_warning()
	_window()
	_along()
	_restart()
	_routes()
	_findings()
	ok(LevelMap.draw(FIXTURE.make()).to_svg().contains("roofdrum-rd"), "the map marks the drum on the roof")
	done()

func _log(tr: LevelTrace, what: String, id := "") -> Array:
	return tr.log.filter(func(e: Dictionary) -> bool: return String(e.what) == what and (id == "" or String(e.id) == id))

func _data() -> void:
	ok(String(LevelCatalog.HAZARDS.barrels.about).contains("`roof`") and LevelCatalog.HAZARDS.barrels.params.has("roof"),
		"the catalog's barrels entry documents the roof word")
	for variant: String in ["", "along"]:
		ok(LevelBuilder.problems(FIXTURE.make(variant)).is_empty(), "variant '%s' is sound data: %s" % [variant, LevelBuilder.problems(FIXTURE.make(variant))])
	var cases := {
		"nothing": [{"roof": "nothing", "vehicle": 1}, "roof 'nothing' is not a flow or a cluster"],
		"number": [{"roof": "c", "vehicle": 5}, "cluster 'c' has no vehicle 5"],
		"roll": [{"roof": "c", "vehicle": 1, "roll": "sideways"}, "roll is \"across\" or \"along\""],
		"side": [{"roof": "c", "vehicle": 1, "side": "up"}, "side is \"left\" or \"right\""],
		"flow": [{"roof": "convoy", "vehicle": 12}, "flow 'convoy' has 10 vehicles"],
	}
	for name: String in cases:
		var b := LevelBuilder.new()
		b.level("bad-roof-drum", "Bad roof drum").world(1, 1)
		b.road().lanes(3).straight(600)
		b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
		b.finish(500)
		b.section("start").at(40)
		b.flow("convoy").lane(3).kinds(["van"]).speed(16).gaps([7]).front(175).count(10)
		b.start_on("convoy", 9)
		b.cluster("c").at(85).speed(16).add("tanker", 2)
		var hp := b.hazard("rd", "barrels").at(160).lanes([2 if name != "flow" else 3]).starts_off()
		for k: String in cases[name][0]:
			hp.param(k, cases[name][0][k])
		b.event("e").when_player_passes(100).hazard("rd", "fire")
		has_text(LevelBuilder.problems(b.build()), String(cases[name][1]), "refused: %s" % cases[name][1])
	var b2 := LevelBuilder.new()
	b2.level("bad-roof-lane", "Bad roof lane").world(1, 1)
	b2.road().lanes(3).straight(600)
	b2.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b2.finish(500)
	b2.section("start").at(40)
	b2.start_vehicle("van", 3, 16.0)
	b2.cluster("c").at(85).speed(16).add("tanker", 2)
	b2.hazard("rd", "barrels").at(160).lanes([1]).param("roof", "c").param("vehicle", 1).starts_off()
	b2.event("e").when_player_passes(100).hazard("rd", "fire")
	has_text(LevelBuilder.problems(b2.build()), "the lane of the vehicle that carries the drum", "a lane other than the vehicle's is refused")

func _warning() -> void:
	var def: LevelDef = FIXTURE.make()
	near(float(LevelPlan.make(def, "standard").hazards[0].warn), 1.5, 0.001, "Standard keeps the written warning")
	near(float(LevelPlan.make(def, "easy").hazards[0].warn), 1.8, 0.001, "Easy widens it")
	var brutal := float(LevelPlan.make(def, "brutal").hazards[0].warn)
	ok(brutal < 1.5 and brutal >= LevelCatalog.WARN_FORCED_MOVE, "Brutal tightens it, never under 1 s: %.3f s" % brutal)

func _window() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var tr := plan.live_trace()
	var h: Dictionary = plan.hazards[0]
	ok(LevelBarrels.frame_list(LevelSim.new(plan), [h]).is_empty() and LevelBarrels.barrels(h).is_empty(), "a drum on a roof is no barrel on the road")
	var fired := _log(tr, "event", "e_rd")
	var rolls := _log(tr, "roof_drum", TANKER)
	ok(fired.size() == 1 and rolls.size() == 1, "fired once, the drum is on c's tanker: %s" % [rolls])
	if rolls.is_empty() or fired.is_empty():
		return
	var tf := float(fired[0].t)
	var e: Dictionary = rolls[0]
	var dist := LevelRoofDrum.roll_dist(h, "tanker")
	near(float(e.t0), tf + float(h.warn), 0.05, "it rolls when the warning is over (fired %.2f s)" % tf)
	near(float(e.t1) - float(e.t0), dist / LevelRoofDrum.speed(h), 0.02, "it is off the roof %.2f m later at %.1f m/s" % [dist, LevelRoofDrum.speed(h)])
	ok(dist > 1.5 and dist < 3.0, "across the tanker's width: %.2f m" % dist)
	var before: Dictionary = tr.frame_at(tf - 0.5).by_id.get(TANKER, {})
	ok(not before.is_empty() and not before.has(LevelHold.ROOF_UNTIL) and not before.has(LevelRoofDrum.KEY), "before the fire the tanker's roof is open")
	var warn: Dictionary = tr.frame_at(tf + 0.3).by_id.get(TANKER, {})
	ok(absf(float(warn.get(LevelHold.ROOF_UNTIL, INF)) - float(e.t0)) < 0.05, "fired, its roof ends at the roll, foretold by the warning (%s)" % warn.get(LevelHold.ROOF_UNTIL, "none"))
	ok(warn.has(LevelRoofDrum.KEY) and absf(float(warn[LevelRoofDrum.KEY].t1) - float(e.t1)) < 0.05, "the trace keeps the window on the tanker: %s" % [warn.get(LevelRoofDrum.KEY, {})])
	var during: Dictionary = tr.frame_at((float(e.t0) + float(e.t1)) * 0.5).by_id.get(TANKER, {})
	ok(float(during.get(LevelHold.ROOF_UNTIL, INF)) <= float(e.t0) + 0.05, "while it rolls the roof is gone")
	var after: Dictionary = tr.frame_at(float(e.t1) + 0.3).by_id.get(TANKER, {})
	ok(not after.is_empty() and not after.has(LevelHold.ROOF_UNTIL), "once it is off, the roof is given back")
	ok(_log(tr, "roof_drum_off", TANKER).size() == 1, "the plan logs it off the roof")
	ok(_log(tr, "wreck", TANKER).is_empty(), "the tanker drives on: nothing is wrecked")
	var stand := LevelRules.stand(plan, tr, TANKER, float(e.t0) - 0.8, LevelRoutes.fast(0), 3.0)
	ok(String(stand.ends).contains("its roof goes") and absf(float(stand.stand) - 0.8) < 0.1, "a rider who stands on it is lost at the roll: %s" % [stand])

func _along() -> void:
	var plan := LevelPlan.make(FIXTURE.make("along"))
	var tr := plan.live_trace()
	var rolls := _log(tr, "roof_drum", "c_2#0")
	var dist := LevelRoofDrum.roll_dist(plan.hazards[0], "van")
	ok(rolls.size() == 1 and absf(float(rolls[0].t1) - float(rolls[0].t0) - dist / LevelRoofDrum.speed(plan.hazards[0])) < 0.02 and dist > 3.0,
		"along: the drum on c's van rolls %.2f m back along its roof: %s" % [dist, rolls])

func _restart() -> void:
	var a := LevelPlan.make(FIXTURE.make()).live_trace()
	var b := LevelPlan.make(FIXTURE.make()).live_trace()
	var la := _log(a, "roof_drum").map(func(e: Dictionary) -> String: return "%s@%.2f-%.2f" % [e.id, float(e.t0), float(e.t1)])
	ok(la == _log(b, "roof_drum").map(func(e: Dictionary) -> String: return "%s@%.2f-%.2f" % [e.id, float(e.t0), float(e.t1)]) and not la.is_empty(), "the plan replays it identically: %s" % [la])
	var rolls := _log(a, "roof_drum")
	if rolls.is_empty():
		return
	var mid := (float(rolls[0].t0) + float(rolls[0].t1)) * 0.5
	var sim := LevelSim.new(LevelPlan.make(FIXTURE.make()))
	sim.reset()
	sim.advance_to(float(rolls[0].t0) - 0.5)
	var c := sim.clone()
	c.advance_to(mid)
	sim.advance_to(mid)
	ok(str(c.hazard_switch(RD).get(LevelRoofDrum.STATE)) == str(sim.hazard_switch(RD).get(LevelRoofDrum.STATE))
		and str(c.find(TANKER).get(LevelHold.ROOF_UNTIL)) == str(sim.find(TANKER).get(LevelHold.ROOF_UNTIL)),
		"a clone before the roll (a restart formation) sweeps the same: %s" % [sim.hazard_switch(RD).get(LevelRoofDrum.STATE)])

func _routes() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var tr := plan.live_trace()
	var res := LevelRoutes.search(tr, LevelRoutes.start_vehicle(plan, 0), 0.0, LevelRoutes.fast(0))
	ok(bool(res.finished), "a route finishes beside the drum: %s" % [res.get("end", "")])
	var rolls := _log(tr, "roof_drum", TANKER)
	if rolls.is_empty():
		return
	var t0 := float(rolls[0].t0)
	var t1 := float(rolls[0].t1)
	for tr_: Dictionary in res.get("transfers", []):
		var land := float(tr_.t) + float(tr_.air)
		ok(String(tr_.to) != TANKER or land <= t0 - LevelRoofDrum.LAND_LEAD or land >= t1, "the route never lands on the tanker in its window: %s" % [tr_])
	var b := {"id": TANKER, LevelRoofDrum.KEY: {"hz": RD, "t0": t0, "t1": t1}}
	ok(LevelRoofDrum.flight_hit({"t": t0 - 0.9}, b, {"air": 0.6}), "a landing just before the roll is refused")
	ok(LevelRoofDrum.flight_hit({"t": t0}, b, {"air": 0.2}), "a landing while it rolls is refused")
	ok(not LevelRoofDrum.flight_hit({"t": t1}, b, {"air": 0.4}), "a landing once it is off is let through")
	ok(not LevelRoofDrum.flight_hit({"t": t0 - 3.0}, b, {"air": 0.5}), "a landing well before is let through")
	ok(LevelRoadHazards.flight_hit(plan, {"t": t0}, {"id": "a", "s": 0.0, "side": 0.0, "v": 0.0}, b, {"air": 0.2}), "the route search asks it (LevelRoadHazards.flight_hit)")

func _findings() -> void:
	var good := _mine(LevelValidator.validate(FIXTURE.make(), ["standard"]))
	ok(not good.is_empty() and good.all(func(f: Dictionary) -> bool: return bool(f.ok)) and good.any(func(f: Dictionary) -> bool: return String(f.text).contains("the roof is swept")),
		"the fixture's drum finding passes and names the swept window: %s" % [good.map(func(f: Dictionary) -> String: return String(f.text))])

func _mine(report: Dictionary) -> Array:
	for r: Dictionary in report.difficulties.standard.rules:
		if String(r.id) == "traffic":
			return (r.findings as Array).filter(func(f: Dictionary) -> bool: return (f.ids as Array).has(RD))
	return []
