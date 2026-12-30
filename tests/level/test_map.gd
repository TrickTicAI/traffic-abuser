## The level map: it is drawn from the level data alone, holds a marked
## element for everything the level names, picks moments that include every
## checkpoint, and the command fails cleanly on a level it cannot read.
extends "res://tests/level/check.gd"

const LONG := "res://tests/level/fixtures/map_long_curved.gd"
const HAZARDS := "res://tests/level/fixtures/map_short_hazards.gd"

func _init() -> void:
	var def := sample()
	var map := LevelMap.draw(def)
	var svg := map.to_svg()
	ok(map.no_traffic == "", "the sample's traffic is simulated and drawn")
	ok(svg.begins_with("<svg") and svg.ends_with("</svg>\n"), "the map is one SVG document")
	ok(not svg.contains("<text"), "text is drawn as outlines, so the PNG shows it too")
	_has_ids(def, svg, "sample")

	# The same level twice, and from its JSON, gives the same picture.
	ok(LevelMap.draw(sample()).to_svg() == svg, "drawing is repeatable")
	ok(LevelMap.draw(LevelDef.from_json(def.to_json())).to_svg() == svg, "a level from JSON draws the same as from its script")

	# Moments: start and finish, every checkpoint from its restart, 6 to 12 in time order.
	_check_moments(map, "sample, standard")
	var long_def := LevelBuilder.from_script(LONG)
	ok(LevelBuilder.problems(long_def).is_empty(), "the long fixture is sound: %s" % [LevelBuilder.problems(long_def)])
	for diff: String in ["easy", "standard", "brutal"]:
		var lm := LevelMap.draw(long_def, diff)
		_check_moments(lm, "long fixture, %s" % diff)
		if diff == "standard":
			_has_ids(long_def, lm.to_svg(), "long fixture")
	ok(LevelMap.draw(long_def, "easy").moments.any(func(mo: Dictionary) -> bool: return int(mo.restart) == 1),
		"on Easy the easy-only checkpoint gets its restart picture")
	var hz_def := LevelBuilder.from_script(HAZARDS)
	ok(LevelBuilder.problems(hz_def).is_empty(), "the hazard fixture is sound: %s" % [LevelBuilder.problems(hz_def)])
	var hz := LevelMap.draw(hz_def)
	_check_moments(hz, "hazard fixture")
	var hz_svg := hz.to_svg()
	_has_ids(hz_def, hz_svg, "hazard fixture")
	for h: Dictionary in hz_def.data.hazards:
		var reached := hz.moments.any(func(mo: Dictionary) -> bool: return (mo.hazards as Array).has(h.id) or hz_svg.contains('id="snapshot-%d-hazard-%s"' % [int(mo.number), h.id]))
		ok(reached, "hazard '%s' is in at least one moment picture" % h.id)
	ok(hz_svg.contains('id="gap-jump"') and hz_svg.contains('id="ramp-kicker"'), "the gap and the ramp are drawn")

	# A level with data problems is still drawn, with the problems on it.
	var bad := LevelBuilder.from_script("res://tests/level/fixtures/bad_level.gd")
	ok(LevelMap.cannot_draw(bad) == "", "a level with data problems can still be drawn")
	var bad_map := LevelMap.draw(bad)
	ok(bad_map.no_traffic != "" and bad_map.to_svg().contains('id="problems"'), "its problems are on the map and the traffic is left out: %s" % bad_map.no_traffic)
	var empty := LevelDef.from_data(LevelDef.empty())
	ok(LevelMap.cannot_draw(empty) != "", "a level without a road cannot be drawn: %s" % LevelMap.cannot_draw(empty))

	_command()
	done()

## Every section, flow, hazard, event, coin and the finish has a marked element.
func _has_ids(def: LevelDef, svg: String, what: String) -> void:
	var missing: Array[String] = []
	for s: Dictionary in def.data.sections:
		_need(svg, "section-" + MapSvg.safe_id(String(s.id)), missing)
	for f: Dictionary in def.data.flows:
		_need(svg, "flow-" + MapSvg.safe_id(String(f.id)), missing)
	for h: Dictionary in def.data.hazards:
		_need(svg, "hazard-" + MapSvg.safe_id(String(h.id)), missing)
	for e: Dictionary in def.data.events:
		_need(svg, "event-" + MapSvg.safe_id(String(e.id)), missing)
	for c: Dictionary in def.data.coins:
		_need(svg, "coin-" + MapSvg.safe_id(String(c.id)), missing)
	_need(svg, "finish", missing)
	ok(missing.is_empty(), "%s: the SVG marks every section, flow, hazard, event, coin and the finish (missing: %s)" % [what, missing])
	# Vehicles: every flow that drives on the run's stretch of road while a
	# three-star run is on it has its vehicles' lines on the chart.
	var plan := LevelPlan.make(def)
	var seen := {}
	for fr: Dictionary in plan.live_trace().frames:
		if float(fr.t) > plan.fast:
			break
		for v: Dictionary in fr.vehicles:
			if not seen.has(v.flow) and float(v.s) >= plan.start_at and float(v.s) <= plan.finish_at:
				seen[String(v.flow)] = String(v.id)
	var lost: Array[String] = []
	for flow: String in seen:
		var vid := "vehicle-" + MapSvg.safe_id(String(seen[flow]).replace("#", "-"))
		if not svg.contains('id="%s' % vid):
			lost.append(vid)
	ok(lost.is_empty(), "%s: every flow's vehicles have lines on the chart (missing: %s)" % [what, lost])

func _need(svg: String, id: String, missing: Array[String]) -> void:
	if not svg.contains('id="%s"' % id):
		missing.append(id)

func _check_moments(map: LevelMap, what: String) -> void:
	var mos := map.moments
	ok(mos.size() >= 6 and mos.size() <= 12, "%s: %d moments, 6 to 12" % [what, mos.size()])
	var ordered := true
	for i in range(1, mos.size()):
		ordered = ordered and float(mos[i].t) >= float(mos[i - 1].t)
	ok(ordered, "%s: moments are in time order" % what)
	ok(not mos.is_empty() and float(mos[0].t) == 0.0 and int(mos[0].restart) < 0, "%s: the first moment is the start" % what)
	ok(mos.any(func(mo: Dictionary) -> bool: return is_equal_approx(float(mo.t), map.plan.fast) and int(mo.restart) < 0),
		"%s: the finish at the three-star time is a moment" % what)
	for i in map.plan.checkpoints:
		if i == 0:
			continue
		var sec: Dictionary = map.plan.sections[i]
		ok(mos.any(func(mo: Dictionary) -> bool: return int(mo.restart) == i and is_equal_approx(float(mo.t), float(sec.time))),
			"%s: checkpoint '%s' has a moment drawn from its restart" % [what, sec.id])
	var svg := map.to_svg()
	ok(svg.contains('id="snapshot-%d"' % mos.size()) and not svg.contains('id="snapshot-%d"' % (mos.size() + 1)), "%s: one picture per moment" % what)

## The command, run as a person would: it writes the PNG and SVG, and it
## fails with a plain message and exit code 1 on a file it cannot read.
func _command() -> void:
	var godot := OS.get_executable_path()
	var project := ProjectSettings.globalize_path("res://")
	var out_dir := ProjectSettings.globalize_path("user://map-test-%d" % OS.get_process_id())
	var level := ProjectSettings.globalize_path(HAZARDS)
	var output: Array = []
	var code := OS.execute(godot, ["--headless", "--path", project, "--script", "res://tools/level/map.gd", "--",
		"--level=" + level, "--out=" + out_dir], output, true)
	var text := "\n".join(output)
	var png := out_dir.path_join("fixture-map-hazards.map.png")
	var svg_path := out_dir.path_join("fixture-map-hazards.map.svg")
	ok(code == 0 and text.contains(png) and text.contains(svg_path), "the command writes and prints the PNG and SVG (exit %d)" % code)
	var img := Image.load_from_file(png)
	ok(img != null and img.get_width() == 1600 and img.get_height() > 1500 and img.get_height() < 20000,
		"the PNG is 1600 px wide and as tall as needed: %s" % [img.get_size() if img != null else "none"])
	ok(FileAccess.get_file_as_string(svg_path).contains('id="finish"'), "the saved SVG is the map")
	for f in [png, svg_path]:
		DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(out_dir)

	output.clear()
	code = OS.execute(godot, ["--headless", "--path", project, "--script", "res://tools/level/map.gd", "--",
		"--level=" + project.path_join("tests/level/fixtures/no_such_level.gd"), "--out=" + out_dir], output, true)
	text = "\n".join(output)
	ok(code == 1 and text.contains("cannot read the level: no file at"), "a missing level file ends with exit 1 and a plain message (exit %d)" % code)
	ok(not DirAccess.dir_exists_absolute(out_dir), "nothing is written for a missing level")
	output.clear()
	code = OS.execute(godot, ["--headless", "--path", project, "--script", "res://tools/level/map.gd", "--",
		"--level=" + level], output, true)
	ok(code == 2 and "\n".join(output).contains("usage:"), "missing arguments print the usage (exit %d)" % code)
