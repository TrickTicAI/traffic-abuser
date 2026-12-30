## The builder and the level data: a script becomes data, the data survives
## JSON unchanged, and mistakes are reported in plain words.
extends "res://tests/level/check.gd"

func _init() -> void:
	var def := sample()
	ok(LevelBuilder.problems(def).is_empty(), "the sample level has no problems: %s" % [LevelBuilder.problems(def)])
	ok(def.id() == "fixture-sample" and def.lanes() == 3, "id and lanes are read back")
	near(def.road_length(), 400.0 + deg_to_rad(20.0) * 400.0 + 360.0, 0.01, "road length adds straights and arcs")
	near(def.lane_offset(1.0), -3.6, 0.001, "lane 1 of 3 is 3.6 m left of the driving line")
	ok(def.lane_at(-3.6) == 1 and def.lane_at(0.2) == 2 and def.lane_at(9.0) == 3, "a sideways offset maps back to its lane")

	# Data, not code, is the truth: JSON out, JSON in, the same bytes.
	var text := def.to_json()
	var again := LevelDef.from_json(text)
	ok(again != null and again.to_json() == text, "JSON round trip gives the same text")
	ok(again.check().is_empty(), "a loaded level passes the data checks")
	ok(JSON.stringify(again.data) == JSON.stringify(def.data), "built and loaded data are identical")
	var path := "user://level-roundtrip-%d.json" % OS.get_process_id()
	ok(def.save(path) == OK and LevelDef.load_file(path).to_json() == text, "save and load a file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	ok(LevelDef.from_json("[1, 2]") == null and LevelDef.load_file("user://no-such-level.json") == null, "bad JSON and a missing file give null")

	# What the script asked for is in the data.
	var mid := def.find("sections", "mid")
	near(float(mid.time), 18.0, 0.0001, "a section keeps its authored time")
	ok(def.find("flows", "mid.start").restart_only == true, "a checkpoint's start vehicle exists only after a restart")
	ok(def.find("flows", "start.start").restart_only == false, "the level's start vehicle is ordinary traffic")
	ok(def.data.coins.size() == 9 and def.data.coins[5].id == "c-fast.5", "coin_line makes numbered coin ids")
	ok(def.find("coins", "c-ride.1").flow == "mid" and def.find("coins", "c-ride.1").ahead == 6.5, "a riding coin keeps its vehicle and its place ahead of it")
	ok(def.find("events", "hello").trigger.type == "time" and def.find("events", "done").trigger.type == "finish", "start and finish triggers are stored")
	ok(def.find("props", "b1").type == "sign" and def.find("events", "spill").actions[2].type == "sign", "a board and the event that changes its text")
	near(float(def.data.coins[0].side), 3.6, 0.001, "a coin's lane becomes metres to the side")
	ok(def.find("hazards", "arm1").variants.easy.period == 4.0, "a difficulty variant is stored on the hazard")
	ok(def.find("flows", "start.start").behaviours[0].type == "take_exit", "behaviours chain onto the start vehicle")

	# A section without a time gets the moment a steady three-star run reaches it.
	var b := LevelBuilder.new()
	b.level("t-times", "Times")
	b.road().straight(1000)
	b.stars(40.0, 50.0, 80.0).finish(900)
	b.section("a").at(100)
	b.start_vehicle("van", 1, 20.0)
	b.flow("filled").lane(1).kinds(["van", "flatbed"]).gap(5.0).fill(200, 260)
	b.section("b").at(500)
	b.start_vehicle("van", 1, 20.0)
	var timed := b.build()
	ok(int(timed.find("flows", "filled").count) == 4 and float(timed.find("flows", "filled").front) == 260.0, "fill() counts the vehicles that fit: van, flatbed, van, flatbed in 60 m")
	near(float(timed.find("sections", "b").time), 20.0, 0.0001, "default section time is in proportion to distance")
	ok(LevelBuilder.problems(timed).is_empty(), "the small level is sound: %s" % [LevelBuilder.problems(timed)])

	# Mistakes are named where they are made.
	var bad := LevelBuilder.from_script("res://tests/level/fixtures/bad_level.gd")
	var problems := LevelBuilder.problems(bad)
	has_text(problems, "bad_level.gd:", "a problem names the script file and line")
	has_text(problems, "unknown vehicle kind 'vann'; did you mean 'van'?", "an unknown vehicle kind is caught with a suggestion")
	has_text(problems, "unknown hazard type 'low_gantree'; did you mean 'low_gantry'?", "an unknown hazard type is caught")
	has_text(problems, "lane 5 does not exist", "a lane off the road is caught")
	has_text(problems, "bad_level.gd:11: flow id 'dup' is already used", "an id used twice is caught")
	has_text(problems, "names flow 'ghost', which does not exist", "an event naming a missing flow is caught")
	has_text(problems, "star times must be in order", "star times out of order are caught")
	has_text(problems, "bad_level.gd:16: hazard 'a1': the active time 3 s must be above 0 and shorter than the period 2 s", "a hazard cycle longer than its period is caught")
	has_text(problems, "is off the road", "a hazard past the end of the road is caught")
	has_text(problems, "bad_level.gd:9: section 'start' has no start vehicle", "a section without a start vehicle is caught")
	has_text(problems, "a gap of 1 m is under the 2 m vehicles keep", "vehicles written bumper to bumper are caught")
	has_text(problems, "enters by 'nowhere', which the road does not have", "an on-ramp that does not exist is caught")
	has_text(problems, "rides on flow 'ghost', which does not exist", "a coin on a missing flow is caught")
	has_text(problems, "flow 'ahead' waits for an event, but no event spawns it", "a flow no event starts is caught")
	has_text(problems, ".every() must follow a behaviour", "a selector without a behaviour is caught")
	has_text(problems, "warning 0.3 s is under the 0.6 s", "a warning under 0.6 s is caught")
	var missing := LevelBuilder.from_script("res://tests/level/fixtures/no_such_level.gd")
	has_text(LevelBuilder.problems(missing), "not a level script", "a missing script is a problem, not a crash")

	# Hand-edited data is checked the same way.
	var edited := LevelDef.from_json(text)
	edited.data.flows[1].lane = 0.0
	edited.data.events[1].actions[0].flow = "nobody"
	edited.data.format = 1.0
	has_text(edited.check(), "lane 0 does not exist (lanes are 1 to 3, from the left)", "check() catches a bad lane in edited data")
	has_text(edited.check(), "names flow 'nobody'", "check() catches a dangling reference in edited data")
	edited.data.format = 99.0
	has_text(edited.check(), "this build reads format 1", "a newer format is refused")
	done()
