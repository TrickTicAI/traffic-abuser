## the cluster word (LevelCluster). On a straight road with two
## small clusters (fixtures/cluster_road.gd): the word's data (each vehicle a
## flow "<id>_<n>" of one carrying its cluster, placed `back` behind the
## front, the cluster's speed), behaviour words on the last vehicle and on
## all of them with .only/.every, a difficulty variant, b.start_on on a
## cluster's vehicle, JSON round trip, the data check (2 to 6 vehicles, none
## on another), and the plan driving each vehicle as a flow. Data and plan
## only, at the shipped movement preset.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/sideways/fixtures/cluster_road.gd")

func _initialize() -> void:
	var def: LevelDef = FIXTURE.make()
	ok(LevelBuilder.problems(def).is_empty(), "the cluster fixture builds clean: %s" % [LevelBuilder.problems(def)])
	_data(def)
	_words()
	_checks()
	_plan(def)
	done()

func _data(def: LevelDef) -> void:
	var ids := LevelCluster.members(def, "c1")
	ok(ids == ["c1_1", "c1_2", "c1_3", "c1_4"], "cluster c1's vehicles are flows c1_1 to c1_4: %s" % [ids])
	var at := LevelTuning.along(70.0)
	var f3 := def.find("flows", "c1_3")
	ok(String(f3.get("cluster", "")) == "c1" and int(f3.get("cluster_n", 0)) == 3 and int(f3.count) == 1 and int(f3.lane) == 2 and f3.kinds == ["flatbed"],
		"each is one vehicle carrying its cluster and number, in its lane, of its kind: %s" % [f3])
	near(float(f3.front), at - LevelTuning.gap(22.0), 0.001, "its front is `back` (a gap) behind the cluster's front")
	near(float(def.find("flows", "c1_1").front), at, 0.001, "vehicle 1 with back 0 is at the cluster's front")
	near(float(f3.speed), LevelTuning.along(18.0), 0.001, "every vehicle drives at the cluster's speed")
	var c2 := def.find("flows", "c2_3")
	near(float(c2.front), LevelTuning.along(200.0) - LevelTuning.gap(16.0), 0.001, ".at() after the vehicles moves all of them")
	near(float(c2.speed), LevelTuning.along(18.0), 0.001, ".speed() before the vehicles holds for them")
	near(float(def.find("flows", "c1_2").variants.easy.speed), LevelTuning.along(16.0), 0.001, ".on(\"easy\", {speed}) is every vehicle's easy variant")
	near(float(c2.variants.brutal.front), float(c2.front) + LevelTuning.gap(6.0), 0.001, ".on(\"brutal\", {shift}) moves every vehicle by the shift")
	var start: Dictionary = def.data.sections[0].start
	ok(String(start.flow) == "c1_1" and int(start.index) == 0, "b.start_on(\"c1\", 1) starts on vehicle 1's flow: %s" % [start])
	var list := LevelCluster.list(def)
	ok(list.size() == 2 and (list[1].flows as Array).size() == 3, "LevelCluster.list gives each cluster and its flows")
	var text := def.to_json()
	var back := LevelDef.from_json(text)
	ok(back != null and back.to_json() == text and back.check().is_empty(), "a level with clusters saves to JSON, loads back byte for byte and checks clean")
	var plan := LevelPlan.make(def, "easy")
	near(float(plan.flows.filter(func(f: Dictionary) -> bool: return String(f.id) == "c1_4")[0].speed), LevelTuning.along(16.0), 0.001, "the easy plan has the cluster's easy speed")

func _words() -> void:
	var def: LevelDef = FIXTURE.make("words")
	ok(LevelBuilder.problems(def).is_empty(), "the words variant builds clean: %s" % [LevelBuilder.problems(def)])
	var types := func(id: String) -> Array:
		return (def.find("flows", id).behaviours as Array).map(func(b: Dictionary) -> String: return String(b.type))
	ok(types.call("c1_4") == ["wreck_at"] and types.call("c1_1") == [], "a word after .add() goes to the vehicle last added: c1_4 %s, c1_1 %s" % [types.call("c1_4"), types.call("c1_1")])
	ok(types.call("c2_1") == ["wreck_at"] and types.call("c2_3") == ["wreck_at"], ".all_vehicles() then .only([1, 3]) keeps it on 1 and 3")
	ok(types.call("c2_2") == ["slide_wide"], "and .every(2, 1) keeps the next word on vehicle 2 alone: %s" % [types.call("c2_2")])
	ok(not (def.find("flows", "c2_1").behaviours[0] as Dictionary).has("only"), "the selection is by vehicle, not a selector on its one-vehicle flow")

func _checks() -> void:
	has_text(LevelBuilder.problems(FIXTURE.make("one")), "cluster 'solo' has 1 vehicle: a cluster is 2 to 6", "a cluster of one is refused")
	has_text(LevelBuilder.problems(FIXTURE.make("seven")), "cluster 'big' has 7 vehicles", "a cluster of seven is refused")
	has_text(LevelBuilder.problems(FIXTURE.make("pile")), "vehicles 1 and 2 are both in lane 2", "two vehicles of a cluster on one another are refused")
	var b := LevelBuilder.new()
	b.cluster("early")
	has_text(b.errors, "comes before any section", "a cluster before any section is refused")

func _plan(def: LevelDef) -> void:
	var plan := LevelPlan.make(def)
	var live := plan.live_trace()
	var f0: Dictionary = live.frame_at(0.0)
	var seen := 0
	for v: Dictionary in f0.vehicles:
		if String(v.flow).begins_with("c1_") or String(v.flow).begins_with("c2_"):
			seen += 1
	ok(seen == 7, "the plan has all seven cluster vehicles at the start (%d)" % seen)
	var lost := 0
	for e: Dictionary in live.log:
		if ["overlap", "pileup", "wreck"].has(String(e.what)):
			lost += 1
	ok(lost == 0, "they drive the level without a wreck or overlap (%d)" % lost)
	var v3: Dictionary = live.frame_at(10.0).by_id.get("c1_3#0", {})
	ok(not v3.is_empty() and absf(float(v3.side) - plan.lane_offset(2.0)) < 0.01, "vehicle c1_3 is in its lane at 10 s")
