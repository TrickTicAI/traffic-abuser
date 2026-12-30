## the cluster ram, the plan side (LevelRam through
## LevelRoadHazards) on the ram fixture (fixtures/ram_road.gd): the catalog
## entry and the data check, the difficulty's warning, the lock (the cluster
## keeps the ram's pace from the fire, in its lane, through the warning), the
## push (aside: all together one lane over, then they drive on there; off:
## over the edge and gone, each roof's end set at the fire), the restart
## replaying it, the route search and the validator's findings (a vehicle in
## the push's way, a vehicle where the ram comes up), and the map's mark.
## Played at the shipped movement preset; nothing here runs the game.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/hazards3/fixtures/ram_road.gd")
const RAM := "ram"
const IDS := ["c_1#0", "c_2#0", "c_3#0"]

func _initialize() -> void:
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_data()
	_aside()
	_off()
	_restart()
	_routes()
	_findings()
	ok(LevelMap.draw(FIXTURE.make()).to_svg().contains("ram-ram"), "the map marks the ram")
	done()

func _log(tr: LevelTrace, what: String, id := "") -> Array:
	return tr.log.filter(func(e: Dictionary) -> bool: return String(e.what) == what and (id == "" or String(e.id) == id))

func _data() -> void:
	ok(LevelCatalog.HAZARDS.has("cluster_ram") and bool(LevelCatalog.HAZARDS.cluster_ram.timed) and String(LevelCatalog.HAZARDS.cluster_ram.needs) == "forced_move",
		"the catalog lists the cluster ram: a timed hazard, a forced move")
	for variant: String in ["", "off", "blocked", "alongside"]:
		ok(LevelBuilder.problems(FIXTURE.make(variant)).is_empty(), "variant '%s' is sound data" % variant)
	var b := LevelBuilder.new()
	b.level("bad-ram", "Bad ram").world(1, 1)
	b.road().lanes(3).straight(600)
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(500)
	b.section("start").at(40)
	b.start_vehicle("van", 3, 16.0)
	b.cluster("wide").at(200).add("van", 1).add("van", 2, 10)
	b.cluster("edge").at(300).add("van", 1).add("van", 1, 10)
	b.hazard("r1", "cluster_ram").at(250).lanes([1]).param("cluster", "wide").starts_off()
	b.hazard("r2", "cluster_ram").at(350).lanes([1]).param("cluster", "edge").param("side", "left").param("shove", "aside").starts_off()
	b.hazard("r3", "cluster_ram").at(350).lanes([2]).param("cluster", "nope").starts_off()
	b.hazard("r4", "cluster_ram").at(350).lanes([2]).param("cluster", "edge").param("side", "right").starts_off()
	var problems := LevelBuilder.problems(b.build())
	has_text(problems, "a ram pushes a cluster in one lane", "a cluster across two lanes is refused")
	has_text(problems, "there is no lane to the left of lane 1", "an aside push past the edge is refused (off is the word for that)")
	has_text(problems, "cluster 'nope' is not a cluster", "an unknown cluster is refused")
	has_text(problems, ".lanes([1]): the lane of cluster 'edge'", "lanes must be the cluster's lane")
	var def: LevelDef = FIXTURE.make()
	near(float(LevelPlan.make(def, "easy").hazards[0].warn), 1.8, 0.001, "Easy widens the warning")
	var brutal := float(LevelPlan.make(def, "brutal").hazards[0].warn)
	ok(brutal < 1.5 and brutal >= LevelCatalog.WARN_FORCED_MOVE, "Brutal tightens it, never under 1 s: %.3f s" % brutal)

func _aside() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var tr := plan.live_trace()
	var h: Dictionary = plan.hazards[0]
	var e := _log(tr, "ram", RAM)
	ok(e.size() == 1 and int(e[0].count) == 3, "fired, the ram comes up beside all three of cluster c: %s" % [e])
	if e.is_empty():
		return
	var tf := float(e[0].t)
	var lane2 := plan.lane_offset(2.0)
	var lane1 := plan.lane_offset(1.0)
	var mid: Dictionary = tr.frame_at(tf + float(h.warn) * 0.8)
	var r: Array = mid.get("rams", [])
	var same := IDS.all(func(id: String) -> bool: return absf(float(mid.by_id[id].side) - lane2) < 0.01 and absf(float(mid.by_id[id].v) - float(mid.by_id[IDS[0]].v)) < 0.01)
	ok(not r.is_empty() and not bool(r[0].pushing) and same, "during the warning the cluster keeps the ram's pace in its lane")
	ok(not r.is_empty() and float(r[0].side) > lane2 + 2.0 and float(r[0].s) < float(mid.by_id["c_3#0"].s) - 3.0 and float(r[0].s) + float(r[0].len) > float(mid.by_id["c_1#0"].s) + 3.0,
		"the ram is in lane 3 alongside the whole cluster: %s" % [r])
	var push: Dictionary = tr.frame_at(tf + float(h.warn) + 0.6)
	var sides := IDS.map(func(id: String) -> float: return float(push.by_id[id].side))
	ok(sides.all(func(x: float) -> bool: return absf(x - float(sides[0])) < 0.001) and float(sides[0]) < lane2 - 1.0, "then it pushes them all together to the left: %s" % [sides])
	var end: Dictionary = tr.frame_at(tf + float(h.warn) + 3.0)
	ok(IDS.all(func(id: String) -> bool: return absf(float(end.by_id[id].side) - lane1) < 0.05 and int(end.by_id[id].lane) == 1 and float(end.by_id[id].v) > 10.0 and not bool(end.by_id[id].wreck)),
		"they end in lane 1 and drive on there")
	var later: Dictionary = tr.frame_at(tf + float(h.warn) + 8.0)
	ok(IDS.all(func(id: String) -> bool: return later.by_id.has(id) and absf(float(later.by_id[id].side) - lane1) < 0.05), "and keep to lane 1 (their home lane is the new one)")
	ok(not push.by_id["c_1#0"].has(LevelHold.ROOF_UNTIL), "an aside push carries its riders: no roof end")
	ok(_log(tr, "wreck").is_empty() and _log(tr, "pileup").is_empty() and _log(tr, "overlap").is_empty(), "nothing is wrecked")

func _off() -> void:
	var plan := LevelPlan.make(FIXTURE.make("off"))
	var tr := plan.live_trace()
	var e := _log(tr, "ram", RAM)
	ok(e.size() == 1, "off: the ram comes up beside the cluster")
	if e.is_empty():
		return
	for id: String in IDS:
		var gone := _log(tr, "gone", id)
		ok(gone.size() == 1 and String(gone[0].why) == "pushed off the road by ram", "%s is pushed off the left edge: %s" % [id, gone])
		var at_fire := tr.frame_at(float(e[0].t) + 0.1).by_id.get(id, {}) as Dictionary
		var until := float(at_fire.get(LevelHold.ROOF_UNTIL, INF))
		ok(not gone.is_empty() and until <= float(gone[0].t) and until >= float(e[0].t) + float(plan.hazards[0].warn),
			"%s's roof end is set at the fire, after the warning, before it goes (%.2f s; fired %.2f s, gone %.2f s)" % [id, until, float(e[0].t), float(gone[0].t) if not gone.is_empty() else NAN])

func _restart() -> void:
	var a := LevelPlan.make(FIXTURE.make("off")).live_trace()
	var b := LevelPlan.make(FIXTURE.make("off")).live_trace()
	var la := _log(a, "gone").map(func(e: Dictionary) -> String: return "%s@%.2f" % [e.id, float(e.t)])
	ok(la == _log(b, "gone").map(func(e: Dictionary) -> String: return "%s@%.2f" % [e.id, float(e.t)]) and not la.is_empty(), "the plan replays the ram identically: %s" % [la])
	var sim := LevelSim.new(LevelPlan.make(FIXTURE.make()))
	sim.reset()
	sim.advance_to(8.0)
	var c := sim.clone()
	c.advance_to(12.0)
	sim.advance_to(12.0)
	ok(IDS.all(func(id: String) -> bool: return absf(float(c.find(id).side) - float(sim.find(id).side)) < 0.001 and absf(float(c.find(id).s) - float(sim.find(id).s)) < 0.001),
		"a clone mid-push (a restart formation) runs on the same")

func _routes() -> void:
	var plan := LevelPlan.make(FIXTURE.make())
	var tr := plan.live_trace()
	var res := LevelRoutes.search(tr, LevelRoutes.start_vehicle(plan, 0), 0.0, LevelRoutes.fast(0))
	ok(bool(res.finished), "a route finishes beside the ram: %s" % [res.get("end", "")])
	var bad: Array = res.transfers.filter(func(t: Dictionary) -> bool:
		var at: Dictionary = tr.frame_at(float(t.t) + float(t.air)).by_id.get(String(t.to), {})
		return at.has(LevelRam.KEY) and not (at[LevelRam.KEY] as Dictionary).has("done") and float(at[LevelRam.KEY].t0) - 0.2 < float(t.t) + float(t.air) + 0.5 and float(at[LevelRam.KEY].t1) > float(t.t) + float(t.air) - 0.2)
	ok(bad.is_empty(), "no landing on a roof while the ram pushes it: %s" % [bad])
	var frame := {"t": 0.0, "rams": [{"id": RAM, "s": 95.0, "side": plan.lane_offset(2.0), "vs": 0.0, "len": 30.0, "pushing": true}]}
	var a := {"id": "a", "s": 100.0, "side": plan.lane_offset(1.0), "v": 0.0}
	var b := {"id": "b", "s": 110.0, "side": plan.lane_offset(3.0), "v": 0.0}
	var w := {"air": 0.6, "pa": 2.0, "pb": 8.0, "la": 0.0, "lb": plan.lane_offset(3.0) - plan.lane_offset(1.0), "from_top": [0.0, 0.0, 0.5], "needs": "jump"}
	ok(LevelRam.flight_hit(frame, a, b, w), "a low flight across the ram is refused")

func _findings() -> void:
	var good := _mine(FIXTURE.make())
	ok(not good.is_empty() and good.all(func(f: Dictionary) -> bool: return bool(f.ok)), "the fixture's ram findings pass: %s" % [good.map(func(f: Dictionary) -> String: return String(f.text))])
	var blocked := _mine(FIXTURE.make("blocked"))
	ok(blocked.any(func(f: Dictionary) -> bool: return not bool(f.ok) and String(f.text).contains("into beside#0")), "a push into a van in lane 1 is refused: %s" % [blocked.map(func(f: Dictionary) -> String: return String(f.text))])
	var along := _mine(FIXTURE.make("alongside"))
	ok(along.any(func(f: Dictionary) -> bool: return not bool(f.ok) and String(f.text).contains("comes up where beside#0 drives")), "a ram coming up onto a van is refused: %s" % [along.map(func(f: Dictionary) -> String: return String(f.text))])

func _mine(def: LevelDef) -> Array:
	for r: Dictionary in LevelValidator.validate(def, ["standard"]).difficulties.standard.rules:
		if String(r.id) == "traffic":
			return (r.findings as Array).filter(func(f: Dictionary) -> bool: return (f.ids as Array).has(RAM))
	return []
