## A movement preset is a re-validation, not a rewrite: the level files are
## written in the documents' units, the builder turns them into real numbers
## for the preset in force (LevelTuning), and the validator checks the result.
extends "res://tests/level/check.gd"

const L1 := "res://tests/level/fixtures/clock_in_build2.gd"
const L2 := "res://levels/w1/02_fast_lane.gd"

func _initialize() -> void:
	LevelTuning.reset()
	# The base preset is the player's own numbers and the documents' traffic.
	near(LevelTuning.value("run"), Player.RUN_SPEED, 0.001, "the runner's speed is the player's own (%s m/s)" % Player.RUN_SPEED)
	near(LevelTuning.value("jump"), Player.JUMP_SPEED, 0.001, "and so is the jump")
	near(LevelTuning.hop(LevelTuning.BASE), 7.76, 0.01, "the base preset's flat single jump is 7.76 m")
	near(LevelReach.air_time(0.0), LevelTuning.hop(LevelTuning.now()) / LevelTuning.value("run"), 0.001, "the reach rules use the same jump")
	ok(LevelTuning.parse("run=12.5, traffic=1.25,nonsense=3") == {"run": 12.5, "traffic": 1.25}, "TA_TUNING text is read, unknown keys dropped")

	var base := LevelBuilder.from_script(L1)
	ok(LevelBuilder.problems(base).is_empty(), "Clock In is sound at the player's own numbers")
	var base_data: Dictionary = base.data.duplicate(true)

	# A faster game: a 12.5 m/s runner, traffic a quarter faster.
	LevelTuning.use({"run": 12.5, "traffic": 1.25})
	var k := 1.25 * LevelTuning.BASE.traffic / float(base_data.tuning.traffic)
	var r := LevelTuning.hop(LevelTuning.now()) / LevelTuning.hop(base_data.tuning)
	near(LevelReach.run_speed(0), 12.5, 0.001, "the reach rules run at the preset's speed")
	var fast := LevelBuilder.from_script(L1)
	ok(LevelBuilder.problems(fast).is_empty(), "Clock In is sound at the faster preset: %s" % [LevelBuilder.problems(fast)])
	near(fast.road_length(), base.road_length() * k, 0.5, "the road is longer by the traffic scale (%.0f m, was %.0f m)" % [fast.road_length(), base.road_length()])
	near(float(fast.data.finish.at), float(base_data.finish.at) * k, 0.01, "the finish moves with it")
	near(float(fast.data.stars.par), float(base_data.stars.par), 0.001, "star times are times: not scaled")
	var by_id := {}
	for f: Dictionary in fast.data.flows:
		by_id[f.id] = f
	var was := {}
	for f: Dictionary in base_data.flows:
		was[f.id] = f
	near(float(by_id.l1_vans.speed), float(was.l1_vans.speed) * k, 0.001, "traffic is faster by the scale")
	near(float(by_id.l1_vans.gaps[0]), float(was.l1_vans.gaps[0]) * r, 0.001, "a gap grows with the single jump (x%.2f)" % r)
	ok(int(by_id.l2_decks.count) > int(was.l2_decks.count), "a filled lane has more vehicles on the longer road (%d, was %d)" % [int(by_id.l2_decks.count), int(was.l2_decks.count)])
	# The relations the level is made of hold: the first deck one gap ahead of the start van,
	# the two deck lanes half a truck-and-gap out of step.
	var deck := 14.0
	var pitch := deck + float(by_id.l2_decks.gaps[0])
	var l2_rear := float(by_id.l2_decks.front) - float(int(by_id.l2_decks.count)) * pitch + float(by_id.l2_decks.gaps[0])
	near(l2_rear, float(by_id.v0.front) + float(by_id.l2_decks.gaps[0]), 0.01, "the deck ahead of the start van is still one gap ahead of it")
	var l3_rear := float(by_id.l3_decks.front) - float(int(by_id.l3_decks.count)) * pitch + float(by_id.l3_decks.gaps[0])
	near(fposmod(l2_rear - l3_rear, pitch), pitch * 0.5, 0.01, "the two deck lanes are still half a truck-and-gap out of step")
	for h: Dictionary in fast.data.hazards:
		if String(h.id) == "g1":
			near(float(h.warn), 2.5, 0.001, "a warning is a time: not scaled")
			near(float(h.params.sight), 160.0 * k, 0.01, "how far off the beam is seen grows with the traffic's speed")
	ok(is_equal_approx(float(fast.data.tuning.run), 12.5) and is_equal_approx(float(fast.data.tuning.traffic), 1.25), "the data says which preset it was built for")
	# A setting the level file leaves to the hazard type's default is scaled like one it
	# writes: Tanker Run's chain front (24 m/s and 60 m behind in the documents' units), and
	# its Easy form, which names some settings and leaves the rest.
	var tanker := LevelBuilder.from_script("res://tests/level/fixtures/build2/07_tanker_run.gd")
	var front: Dictionary = tanker.find("hazards", "fire")
	near(float(front.params.front_speed), 24.0 * 1.25, 0.001, "a chain front's default speed grows with the traffic's")
	near(float(front.params.behind), 60.0 * 1.25, 0.001, "and so does the distance it starts behind the runner")
	var easy_front: Dictionary = LevelDef.with_variant(front, "easy")
	near(float(easy_front.params.front_speed), 22.0 * 1.25, 0.001, "its Easy form's own speed is scaled")
	ok(float(easy_front.params.front_speed) < float(front.params.front_speed), "so Easy's front is still the slower one (%.1f against %.1f m/s)" % [
		float(easy_front.params.front_speed), float(front.params.front_speed)])
	near(float(easy_front.params.arm), float(front.params.arm), 0.001, "and what the Easy form leaves alone keeps its scale")
	near(float(LevelTuning.along_defaults("roadblock").get("depth", -1.0)), -1.0, 0.001, "a default that is a size (a roadblock's depth) is not scaled")
	# A leap from a standing thing is scaled by the jump, not by the traffic.
	near(LevelTuning.flight(LevelTuning.BASE, 0.0), 10.0 * ((9.2 + 8.5) / 22.0 + sqrt(2.0 * ((9.2 * 9.2 + 8.5 * 8.5) / 44.0) / 30.0)), 0.001, "the flight with the double jump on the flat at the base preset")
	near(LevelTuning.leap(12.4, 3.85), 12.4 * LevelTuning.flight(LevelTuning.now(), 3.85) / LevelTuning.flight(LevelTuning.BASE, 3.85), 0.001, "a leap grows with the flight from that height")
	var gate := LevelBuilder.new()
	near(gate.past(1285.0, 2.6, 3.85, 12.4) * 1.25, 1285.0 * 1.25 + 2.6 + LevelTuning.leap(12.4, 3.85), 0.01, "b.past() is the place one leap past a thing of that depth, in the documents' units")
	near(gate.after(586.0, 14.0) * 1.25, 586.0 * 1.25 + 14.0, 0.01, "b.after() is the place a built thing's own size past another place: the size is not scaled")
	near(LevelTuning.along(gate.after(586.0, 8.0)) - LevelTuning.along(586.0), 8.0, 0.001, "so what is placed with it stands that many real metres past the place")

	# Checked again, not rewritten: every hard rule on Standard, both levels.
	for path: String in [L1, L2]:
		var def := LevelBuilder.from_script(path)
		var report := LevelValidator.validate(def, ["standard"])
		ok(bool(report.ok), "%s passes every hard rule on Standard at the faster preset: %s" % [def.id(), LevelValidator.summary(report)])
		ok(String(report.tuning_text).contains("12.5") and String(LevelValidator.text(report)).contains("Built and checked for"), "the report names the preset")

	# Data built for one preset is not read as another's.
	LevelTuning.reset()
	var stale := LevelDef.from_json(fast.to_json())
	var told := false
	for p: String in stale.check():
		told = told or p.contains("another movement preset")
	ok(told, "a level built for another preset says so instead of being checked with the wrong numbers")
	ok(LevelDef.from_json(base.to_json()).check().is_empty(), "the same level built for this preset reads back clean")

	# The game's movement presets (src/tuning.gd) drive all of it: choosing one
	# is all it takes for the next level built to be laid out and checked for it.
	for preset: String in ["faster", "fastest"]:
		var tune := Tuning.pin(Tuning.of(preset))
		var n := LevelTuning.now()
		ok(is_equal_approx(float(n.run), tune.run_speed) and is_equal_approx(float(n.flow_step), tune.flow_speed) and is_equal_approx(float(n.jump), tune.jump_speed)
			and is_equal_approx(float(n.double), tune.double_jump_speed()) and is_equal_approx(float(n.g_up), tune.gravity_up) and is_equal_approx(float(n.g_down), tune.gravity_down)
			and is_equal_approx(float(n.traffic), tune.traffic_scale), "preset %s: the level system has its numbers (%s)" % [tune.title(), LevelTuning.describe()])
		near(LevelTuning.hop(n), tune.reach(), 0.001, "preset %s: the flat single jump is the preset's reach" % tune.title())
		near(BotJump.G_UP, tune.gravity_up, 0.001, "preset %s: the level bot's jump arithmetic uses its gravity" % tune.title())
		var built := LevelBuilder.from_script(L1)
		var flows := {}
		for f: Dictionary in built.data.flows:
			flows[f.id] = f
		near(float(flows.l1_vans.speed), float(was.l1_vans.speed) * tune.traffic_scale, 0.001, "preset %s: Clock In's traffic is faster by its scale" % tune.title())
		near(float(flows.l1_vans.gaps[0]), float(was.l1_vans.gaps[0]) * tune.reach() / LevelTuning.hop(LevelTuning.BASE), 0.001, "preset %s: its gaps grow with the preset's jump" % tune.title())
		ok(LevelBuilder.problems(built).is_empty(), "preset %s: Clock In is sound: %s" % [tune.title(), LevelBuilder.problems(built)])
		# The validator's full run takes most of this test's time: the short form
		# (what CI runs) validates Clock In on the default preset; TA_LONG=1 adds
		# Fast Lane on Faster and Clock In on Fastest. Fast Lane's two-star time is
		# 0.3 s short for a beginner's line on Fastest (star times are recorded
		# again per preset).
		var paths: Array = ([L1, L2] if preset == "faster" else [L1]) if Check.long_form() else ([L1] if preset == Tuning.DEFAULT else [])
		for path: String in paths:
			var def := LevelBuilder.from_script(path)
			var report := LevelValidator.validate(def, ["standard"])
			ok(bool(report.ok), "preset %s: %s passes every hard rule on Standard: %s" % [tune.title(), def.id(), LevelValidator.summary(report)])
	# Placing by relation: a space a runner jumps is written as a gap from the vehicle
	# before it, and stays that gap at every preset, though places along the road move
	# apart with the traffic scale and vehicles keep their length.
	for preset: String in Tuning.PRESETS:
		Tuning.pin(Tuning.of(preset))
		var rb := LevelBuilder.new()
		rb.level("rel", "Rel").stars(30.0, 60.0, 90.0)
		rb.road().lanes(2).straight(1300)
		rb.finish(1200)
		rb.section("s1").at(40)
		rb.vehicle("v0", "van", 1, 40, 18).swerve(500, 2).speed_zone(500, 1300, 16)
		rb.start_on("v0", 0)
		rb.flow("tail").lane(1).kinds(["van"]).speed(18).gap(4).count(2).behind_of("v0", 4)
		rb.flow("a").lane(2).kinds(["van"]).speed(16).gap(4).fill_from(rb.meets("v0", "front", 500, 16, 5.0), 700)
		rb.flow("z").lane(2).kinds(["van"]).speed(16).gap(4).fill(-100, rb.meets("tail", "rear", 500, 16, 6.0))
		rb.vehicle("one", "sweeper", 2, 0, 16).ahead_of("a", 10.0).on("easy", {"shift": -2.0})
		rb.flow("b").lane(2).kinds(["van"]).speed(16).gaps([4, 5]).fill_ahead_of("one", 900, 0.0, 5.5)
		var rel := rb.build()
		ok(rb.errors.is_empty(), "preset %s: the relations are accepted: %s" % [preset, rb.errors])
		var fl := {}
		for f: Dictionary in rel.data.flows:
			fl[String(f.id)] = f
		var k2 := LevelTuning.traffic()
		near(float(fl.one.front) - 5.0 - float(fl.a.front), LevelTuning.gap(10.0), 0.001, "preset %s: .ahead_of() puts a vehicle's rear a gap ahead of a flow's front (%.2f m)" % [preset, LevelTuning.gap(10.0)])
		near(float(fl.b.front) - LevelBuilder.span(fl.b) - float(fl.one.front), LevelTuning.gap(5.5), 0.001, "preset %s: .fill_ahead_of() with a gap of its own" % preset)
		near(float(fl.v0.front) - 7.0 - float(fl.tail.front), LevelTuning.gap(4.0), 0.001, "preset %s: .behind_of() puts a flow's front a gap behind another's rear" % preset)
		near(float(LevelDef.with_variant(fl.one, "easy").front), float(fl.one.front) - LevelTuning.gap(2.0), 0.001, "preset %s: a variant's shift moves the flow by a gap from where it stands" % preset)
		# b.meets(): when the start van's middle is at 500 m (where it is merged and slowed), the
		# rear of flow a is 5 m ahead of its front, and the front of flow z 6 m behind the rear
		# of the tail's last van when that one gets there.
		var seconds := (500.0 * k2 + 3.5 - float(fl.v0.front)) / float(fl.v0.speed)
		near(float(fl.a.front) - LevelBuilder.span(fl.a) + float(fl.a.speed) * seconds - (500.0 * k2 + 3.5), LevelTuning.gap(5.0), 0.001,
			"preset %s: b.meets() front: the other lane's rear end is that gap ahead when the flow's first vehicle gets to the place" % preset)
		var tail_rear := float(fl.tail.front) - LevelBuilder.span(fl.tail)
		var later := (500.0 * k2 - 3.5 - tail_rear) / float(fl.tail.speed)
		near(500.0 * k2 - 3.5 - (float(fl.z.front) + float(fl.z.speed) * later), LevelTuning.gap(6.0), 0.001,
			"preset %s: b.meets() rear: the other lane's front is that gap behind when the flow's last vehicle gets there" % preset)
	var unplaced := LevelBuilder.new()
	unplaced.level("bad", "Bad").stars(30.0, 60.0, 90.0)
	unplaced.road().lanes(2).straight(900)
	unplaced.section("s1").at(40)
	unplaced.vehicle("lone", "van", 1, 40, 18).ahead_of("nobody", 5.0)
	has_text(unplaced.errors, "ahead_of('nobody') needs that flow declared first", "a relation to a flow that is not there is refused")
	var tune := Tuning.pin(Tuning.of("first"))
	ok(LevelTuning.is_base(), "back on the first build's numbers the level system is at its base preset")

	# In the game: a level in play is built again for new numbers when it is
	# restarted from the start (a preset or a slider changed in the pause menu).
	var game: Game = load("res://main.tscn").instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(L1, "standard")
	var built: Node = game.course
	var vans := func() -> float: return float((game.course as LevelRun).def.find("flows", "l1_vans").speed)
	var slow: float = vans.call()
	game.restart_level()
	ok(game.course == built and game.state == Game.State.READY, "in the game: a restart with the same numbers keeps the level as it was built")
	tune.apply_preset("faster")                  # what the pause menu's FEEL row does
	game.restart_level()
	await physics_frame
	ok(game.course != built and game.state == Game.State.READY and game.player.tuning.label() == "faster", "in the game: after the preset changed, a restart from the start builds the level again")
	near(vans.call(), slow * 1.25, 0.001, "in the game: the rebuilt Clock In drives at the new preset's traffic speed (%.2f m/s, was %.2f)" % [vans.call(), slow])
	game.queue_free()
	await physics_frame
	Tuning.pin(Tuning.of("first"))
	done()
