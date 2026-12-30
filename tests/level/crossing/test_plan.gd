## a crossing in the level data and the builder (step 1) and in
## the plan simulation (step 2). Plan only, at the shipped movement preset.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/crossing/fixtures/cross_step.gd"

func _initialize() -> void:
	_builder()
	_data_checks()
	_sim()
	_restart_and_clone()
	_loops()
	done()

# ---- step 1: the builder and the data ------------------------------------------------------

func _builder() -> void:
	var def := LevelBuilder.from_script(FIXTURE)
	ok(LevelBuilder.problems(def).is_empty(), "the crossing fixture builds clean: %s" % [LevelBuilder.problems(def)])
	var c: Dictionary = LevelCrossing.find(def, "x1")
	ok(not c.is_empty(), "b.crossing() writes road.crossings")
	near(float(c.at), LevelTuning.along(400.0), 0.001, "`at` is scaled along the road")
	ok(int(c.lanes) == 2 and is_equal_approx(float(c.warn), 2.0) and is_equal_approx(float(c.ride_out), 18.0),
		"lanes, warn and ride_out are as written (times and ride_out unscaled): %s" % [c])
	var st: Dictionary = c.flows[0]
	near(float(st.speed), LevelTuning.along(6.0), 0.001, "a stream's speed is scaled with the traffic")
	near(float(st.gaps[0]), LevelTuning.gap(6.0), 0.001, "its gaps are scaled as gaps")
	ok(is_equal_approx(float(st.first), 10.0) and is_equal_approx(float(st.every), 9.0) and int(st.count) == 2
		and String(st.from) == "left" and int(st.lane) == 2, "first, every, count, from and lane are as written")
	var text := def.to_json()
	var back := LevelDef.from_json(text)
	ok(back != null and back.to_json() == text, "a level with a crossing saves to JSON and loads back byte for byte")
	ok(back.check().is_empty(), "and the loaded data checks clean")
	var plain := sample()
	ok(not plain.data.road.has("crossings") and LevelCrossing.list(plain).is_empty() and plain.check().is_empty(),
		"data without road.crossings loads and checks clean")

	# A difficulty variant, scaled like a flow's.
	var b := LevelBuilder.new()
	_fixture().define(b)
	var sp := LevelCrossing.part(b, "x2").at(600).lanes(1)
	sp.traffic("x2_a").kinds(["flatbed"]).speed(10).first(3).on("easy", {"speed": 8.0, "every": 0.0}) \
		.traffic("x2_b").from("right").kinds(["van"]).speed(12).first(5)
	var d2 := b.build()
	var x2: Dictionary = LevelCrossing.find(d2, "x2")
	near(float(x2.flows[0].variants.easy.speed), LevelTuning.along(8.0), 0.001, ".on(easy) scales the speed like a flow's variant")
	ok((x2.flows as Array).size() == 2 and String(x2.flows[1].from) == "right", ".traffic() on a stream starts the next stream of the same crossing")
	var easy := LevelCrossing.streams(x2, "easy")
	near(float(easy[0].speed), LevelTuning.along(8.0), 0.001, "streams(easy) applies the variant")
	var dup := LevelBuilder.new()
	_fixture().define(dup)
	dup.crossing("x1").at(600)
	has_text(LevelBuilder.problems(dup.build()), "crossing id 'x1' is already used", "a crossing id used twice is reported")

func _fixture() -> Object:
	return load(FIXTURE).new()

# Problems the data check finds after `edit` changes the fixture's data.
func _problems(edit: Callable) -> Array:
	var d := LevelBuilder.from_script(FIXTURE).data.duplicate(true)
	edit.call(d)
	return Array(LevelDef.from_data(d).check())

func _data_checks() -> void:
	var at := LevelTuning.along(400.0)
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.pieces = [{"straight": at - 20.0}, {"arc": 10.0, "radius": 400.0}, {"straight": 900.0}]), "it lies on an arc", "a crossing on an arc")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.pieces = [{"straight": at - 20.0}, {"straight": 60.0, "rise": 2.0}, {"straight": 900.0}]), "it lies on a slope", "a crossing on a slope")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.gaps.append({"id": "g1", "from": at - 2.0, "to": at + 3.0})), "over gap 'g1'", "a crossing over a gap")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.exits.append({"id": "ex", "at": at + 60.0, "side": "right", "length": 30.0, "drop": 6.0, "cause": "exit"})), "over exit 'ex'", "a crossing on an exit lane")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.entries.append({"id": "en", "at": at + 40.0, "side": "left", "length": 60.0})), "over on-ramp 'en'", "a crossing on an on-ramp")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.ramps.append({"id": "rp", "at": at + 5.0, "lane": 1, "length": 8.0, "height": 1.4})), "over ramp 'rp'", "a crossing on a ramp")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.kickers.append({"id": "kk", "at": at + 10.0, "lanes": [1], "length": 20.0, "authored_length": 20.0, "lip": 1.2, "slope": 0.12})), "over kicker 'kk'", "a crossing on a kicker")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.upper.append({"id": "express", "side": "left", "lanes": 1, "from": at + 100.0, "to": at + 300.0, "gap": 3.6, "heights": [[at + 100.0, 6.0]]})), "over upper road 'express'", "a crossing beside an upper road")
	has_text(_problems(func(d: Dictionary) -> void:
		d.finish.at = at + 40.0), "from the finish", "a crossing within 60 m of the finish")
	has_text(_problems(func(d: Dictionary) -> void:
		d.sections[0].at = at - 30.0), "from the start of section 'start'", "a crossing within 60 m of a section start")
	has_text(_problems(func(d: Dictionary) -> void:
		d.hazards.append({"id": "pile", "type": "wreck_pile", "at": at + 1.0, "lanes": [1], "params": {}, "period": 0.0, "active": 0.0, "phase": 0.0, "warn": 1.0, "starts_on": true, "variants": {}})),
		"hazard 'pile'", "a hazard inside its footprint")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].lane = 3), "lane 3 does not exist", "a bad cross lane")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].from = "up"), "from must be", "a bad side")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].kinds = ["girder"]), "'girder' is not a vehicle that is built", "a landed prop cannot drive")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].kinds = ["vann"]), "unknown vehicle kind 'vann'", "an unknown kind")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].speed = 0.0), "speed 0 m/s", "a bad speed")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].count = 0), "count must be 1 or more", "a bad count")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].warn = 0.8), "warn 0.8 s is under", "warn under 1 s")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].ride_out = 5.0), "ride_out 5 m is outside 8 to 40 m", "ride_out under 8 m")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].ride_out = 45.0), "ride_out 45 m is outside", "ride_out over 40 m")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].every = 1.0), "shorter than the", "`every` shorter than the time a group takes to pass")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].variants = {"brutal": {"every": 1.0}}), "(on brutal)", "a variant is checked on its own difficulty")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].id = "beyond"), "its id must be its own", "a stream named like a flow")
	has_text(_problems(func(d: Dictionary) -> void:
		d.road.crossings[0].flows[0].kinds = ["fuel_tanker"]), "cannot burn or blow up", "a fuel tanker cannot cross")
	ok(_problems(func(_d: Dictionary) -> void: pass).is_empty(), "the fixture itself has none of these")

# ---- step 2: the plan simulation -----------------------------------------------------------

func _cross_of(list: Array) -> Dictionary:
	var out := {}
	for v: Dictionary in list:
		if v.has(LevelCrossing.KEY):
			out[String(v.id)] = v
	return out

## The cross entries of a list against vehicles_at at its time: "" when they agree.
func _differs(plan: LevelPlan, list: Array, t: float) -> String:
	var have := _cross_of(list)
	var want := _cross_of(LevelCrossing.vehicles_at(plan, t))
	if have.keys().size() != want.keys().size():
		return "at %.2f s: %s, not %s" % [t, have.keys(), want.keys()]
	for id: String in want:
		if not have.has(id):
			return "at %.2f s: %s is missing" % [t, id]
		for key: String in ["s", "side", "vs", "lane", "v", "kind", "xr"]:
			if str(have[id][key]) != str(want[id][key]) and not (typeof(want[id][key]) == TYPE_FLOAT and absf(float(have[id][key]) - float(want[id][key])) < 0.0001):
				return "at %.2f s: %s's %s is %s, not %s" % [t, id, key, have[id][key], want[id][key]]
	return ""

func _sim() -> void:
	var def := LevelBuilder.from_script(FIXTURE)
	var plan := LevelPlan.make(def, "standard")
	var sim := LevelSim.new(plan)
	sim.reset()
	var bad := _differs(plan, sim.vehicles, sim.time)
	var seen := 0
	var max_seen := 0
	while sim.time < 40.0 and bad == "":
		sim.step(LevelPlan.DT)
		bad = _differs(plan, sim.vehicles, sim.time)
		seen = _cross_of(sim.vehicles).size()
		max_seen = maxi(max_seen, seen)
	ok(bad == "", "after every step the sim holds exactly vehicles_at(plan, time) for the cross entries %s" % bad)
	ok(max_seen >= 2, "the cross vans are in the plan (up to %d at once)" % max_seen)
	var spawned := {}
	var gone := {}
	for e: Dictionary in sim.log:
		if String(e.id).begins_with("x1_a#"):
			if e.what == "spawn":
				spawned[String(e.id)] = float(e.t)
			elif e.what == "gone":
				gone[String(e.id)] = e
			elif ["wreck", "overlap", "pileup", "removed"].has(String(e.what)):
				ok(false, "a cross van is never %s: %s" % [e.what, e])
	ok(spawned.has("x1_a#0") and spawned.has("x1_a#1") and spawned.has("x1_a#2"), "each cross van is logged \"spawn\" when it comes in: %s" % [spawned.keys()])
	ok(gone.has("x1_a#0") and String(gone["x1_a#0"].why) == "left the map on x1", "and \"gone\", left the map on x1, at the marked line: %s" % [gone.get("x1_a#0", {})])
	var st: Dictionary = LevelCrossing.find(def, "x1").flows[0]
	var c := LevelCrossing.find(def, "x1")
	var t_gone := LevelCrossing.arrival(st, 0, 0) + (LevelCrossing.exit_u(def, c) + LevelCrossing.main_half(def)) / float(st.speed)
	near(float(gone.get("x1_a#0", {"t": -1.0}).t), t_gone, LevelPlan.DT + 0.001, "it leaves when its front reaches the line")
	var t_in := LevelCrossing.arrival(st, 0, 0) - float(c.ride_out) / float(st.speed)
	near(float(spawned.get("x1_a#0", -1.0)), t_in, LevelPlan.DT + 0.001, "it comes in when its front is ride_out short of the main road's near edge")

	var trace := plan.live_trace()
	var frame := trace.frame_at(LevelCrossing.arrival(st, 0, 0))
	var x: Dictionary = frame.by_id.get("x1_a#0", {})
	ok(String(x.get("xr", "")) == "x1" and is_equal_approx(float(x.get("vs", 0.0)), float(st.speed)), "the trace copies `xr` and `vs`: %s" % [x])
	ok(int(x.get("lane", -1)) == 0 and not bool(x.get("off", true)) and float(x.get("v", 1.0)) == 0.0, "a cross entry has lane 0, off false, v 0")
	var main: Dictionary = trace.frames[0].by_id.get("start.start#0", {})
	ok(sim._where({"id": "a", LevelCrossing.KEY: "x1", "off": false}) == "x:x1" and sim._where({"id": "b", "off": false}) == "",
		"a cross vehicle is on a road piece of its own (_where), never a main vehicle's leader")
	var no_trouble := true
	for e: Dictionary in trace.log:
		if ["overlap", "pileup"].has(String(e.what)):
			no_trouble = false
			ok(false, "nothing in the plan runs into anything: %s" % [e])
	ok(no_trouble, "the fixture's plan has no overlap or pile-up")
	# The start van stops for the traffic stop short of the crossing, and the cross vans pass in front of it.
	var held: Dictionary = trace.frame_at(LevelCrossing.arrival(st, 0, 0)).by_id.get("start.start#0", {})
	ok(not held.is_empty() and float(held.v) < 0.1 and float(held.s) < LevelCrossing.lane_s(c, 1) - 4.0,
		"the start van stands at the traffic stop short of the crossing when the first cross van comes: %s" % [held])
	ok(not main.is_empty(), "the start van is in the first frame")

func _restart_and_clone() -> void:
	var def := LevelBuilder.from_script(FIXTURE)
	var plan := LevelPlan.make(def, "standard")
	var sim := LevelSim.new(plan)
	sim.reset()
	sim.advance_to(5.0)
	var copy := sim.clone()
	var same := ""
	for n in 30:
		sim.step(LevelPlan.DT)
		copy.step(LevelPlan.DT)
		if same == "":
			same = _differs(plan, copy.vehicles, copy.time)
	ok(same == "" and _cross_of(copy.vehicles).keys() == _cross_of(sim.vehicles).keys(), "a clone's cross traffic runs on just as the plan says %s" % same)
	for section in [1]:
		var f := LevelSim.new(plan)
		f.formation(section)
		var bad := _differs(plan, f.vehicles, f.time)
		ok(bad == "", "a restart formation at section %d holds the cross traffic of its time %s" % [section, bad])
		var t := float(plan.sections[section].time)
		var count := _cross_of(f.vehicles).size()
		f.advance_to(t + 3.0)
		ok(_differs(plan, f.vehicles, f.time) == "", "and runs on from there (%d cross vans at the restart)" % count)
	# Any time is right: a formation half-way through a group.
	var st: Dictionary = LevelCrossing.find(def, "x1").flows[0]
	var mid := LevelSim.new(plan)
	mid.reset()
	mid.advance_to(LevelCrossing.arrival(st, 1, 0) + 0.5)
	ok(_cross_of(mid.vehicles).has("x1_a#2"), "group 1's first van is on the crossing half a second after its arrival")

## The loops that look for a vehicle in a lane do not take a cross vehicle for one of the main road's.
func _loops() -> void:
	var def := LevelBuilder.from_script(FIXTURE)
	var plan := LevelPlan.make(def, "standard")
	var sim := LevelSim.new(plan)
	sim.reset()
	var c := LevelCrossing.find(def, "x1")
	var cross := LevelCrossing.entry(c, c.flows[0], 0, 0, 0.0)
	cross.side = plan.lane_offset(1.0)        # right over main lane 1
	var main := {"id": "m#0", "flow": "m", "k": 0, "kind": "van", "s": float(cross.s) - 10.0, "side": plan.lane_offset(1.0), "lane": 1, "home": 1,
		"v": 10.0, "base_speed": 10.0, "cruise": 10.0, "half": 3.5, "wreck": false, "wreck_t": -1.0, "why": "", "keep": 2.4, "off": false}
	sim.vehicles = [cross, main]
	ok(LevelQueue._leader(sim, 1).is_empty(), "a queue's driver does not take a cross vehicle for the one ahead")
	ok(LevelTaper._ahead(sim, main, 1).is_empty(), "nor does a driver at a taper")
	ok(LevelIncidents.ahead_of(sim, 1).is_empty(), "nor the incidents' drivers (a traffic stop, a parked flow)")
	main.s = float(cross.s) + 6.0
	sim.vehicles = [main, cross]
	ok(not LevelTaper._tailed(sim, main), "a cross vehicle is not traffic tailing a merger")
	# A fuel tanker that blows beside the crossing does not wreck the cross traffic, which keeps to its clock.
	var tanker := {"id": "t#0", "flow": "t", "k": 0, "kind": "fuel_tanker", "s": float(cross.s) + 3.0, "side": plan.lane_offset(2.0), "lane": 2, "home": 2,
		"v": 0.0, "base_speed": 0.0, "cruise": 0.0, "half": 6.5, "wreck": true, "wreck_t": 0.0, "why": "", "keep": 2.4, "off": false, "fuse_t": sim.time}
	sim.vehicles = [tanker, cross]
	LevelFire._blasts(sim)
	ok(not bool(cross.wreck), "a blast beside the crossing does not wreck a cross vehicle")
