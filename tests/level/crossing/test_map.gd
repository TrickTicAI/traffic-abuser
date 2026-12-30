## a crossing on the level map (MapCross): the band
## across the straightened road with its lanes and marked lines, a moment
## with the cross traffic on the main road and the signal's state then, and
## each cross vehicle drawn turned with its arrow. Writes the fixture's map
## to build/test/crossing-map/ to look at. Plan only, at the shipped preset.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := "res://tests/level/crossing/fixtures/cross_step.gd"

func _initialize() -> void:
	var def := LevelBuilder.from_script(FIXTURE)
	var map := LevelMap.draw(def)
	var svg := map.to_svg()
	ok(map.no_traffic == "", "the fixture's traffic is drawn")
	ok(svg.contains('id="crossing-x1"'), "the crossing is a band across the straightened road")
	ok(svg.contains('id="crossing-x1-line-left"') and svg.contains('id="crossing-x1-line-right"'), "with its marked line at both ends")
	ok(svg.contains('id="crossing-x1-lamps-left"') and svg.contains('id="crossing-x1-lamps-right"'), "and the signal's lamps on both sides")
	var mo := {}
	for m: Dictionary in map.moments:
		for title: String in m.titles:
			if title.begins_with("Crossing 'x1'"):
				mo = m
	ok(not mo.is_empty(), "a moment shows the crossing with its traffic on the main road: %s" % [map.moments.map(func(m: Dictionary) -> String: return "%s %s" % [m.t, m.titles])])
	if not mo.is_empty():
		var n := int(mo.number)
		ok(svg.contains('id="snapshot-%d-crossing-x1"' % n), "that picture has the crossing's band")
		ok(svg.contains('id="snapshot-%d-crossing-x1-lamps-left-on"' % n), "with the lamps for traffic from the left lit then")
		ok(svg.contains('id="snapshot-%d-vehicle-x1_a-' % n), "and a cross van in it, drawn turned")
		var st: Dictionary = LevelCrossing.find(def, "x1").flows[0]
		var t := float(mo.t)
		var on := false
		for g in range(0, 10):
			var u := LevelCrossing.front_u(def, st, g, 0, t)
			on = on or (u > -LevelCrossing.main_half(def) and u < LevelCrossing.main_half(def) + 7.0)
		ok(on, "at that moment a cross van is on the main road (%.1f s)" % t)
	# Lamps dark at the start, before any group is due.
	ok(svg.contains('-lamps-left-off"'), "a picture with no cross traffic due shows the lamps dark")
	ok(LevelMap.draw(LevelBuilder.from_script(FIXTURE)).to_svg() == svg, "drawing a crossing is repeatable")
	ok(LevelMap.draw(LevelDef.from_json(def.to_json())).to_svg() == svg, "and the same from the level's JSON")
	var out := ProjectSettings.globalize_path("res://build/test/crossing-map")
	DirAccess.make_dir_recursive_absolute(out)
	var written := map.save(out)
	ok(written.size() >= 1, "the map is written: %s" % [written])
	done()
