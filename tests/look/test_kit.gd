## The look's data holds together: every piece a road layer or a theme names
## is in the kit and loads (its model, or its stand-in while the model is
## missing), World 1's five themes and World 2's eleven exist, every world has
## a look (World 2's is its own: a dry dawn), the quality setting is a real
## setting and its three steps only ever scale.
extends "res://tests/level/check.gd"

const THEMES := ["port_approach", "container_yard", "viaduct_water", "toll_plaza", "bridge_approach"]

func _initialize() -> void:
	await process_frame
	for id: String in THEMES:
		ok(DressKit.THEMES.has(id) and not (DressKit.theme(id).layers as Array).is_empty(), "the theme %s exists and has layers" % id)
		ok(DressKit.world_of(id) == 1 and DressKit.road_layers(id) == DressKit.ROAD_LAYERS and not DressKit.theme(id).has("far_ground"),
			"%s is World 1's: the common road layers, the skyline card, dark water below" % id)
	# World 2's themes: each has its own road layers (a road on sand, the old deck, or none), dry ground and no city skyline.
	ok(DressKit.W2_THEMES.size() == 11, "World 2 has %d themes" % DressKit.W2_THEMES.size())
	for id: String in DressKit.W2_THEMES:
		var t := DressKit.theme(id)
		ok(DressKit.THEMES.has(id) and not (t.layers as Array).is_empty() and DressKit.world_of(id) == 2 and t.has("road")
			and String(t.get("skyline", "skyline")) == "" and t.has("far_ground"), "the World 2 theme %s exists: layers, its own road, dry ground, no skyline card" % id)
		for p: String in DressKit.pieces_in(id):
			ok(p.begins_with("w2_"), "%s places only World 2 pieces (%s)" % [id, p])
	# What a piece names (its stand-in on a shared edge, what it hangs from) is a piece too.
	for name: String in DressKit.PIECES:
		var def: Dictionary = DressKit.PIECES[name]
		for key: String in ["shared", "hangs"]:
			if def.has(key):
				ok(DressKit.PIECES.has(String(def[key])) or (key == "shared" and String(def[key]) == "none"), "%s's %s piece %s is in the kit" % [name, key, def[key]])
	var named := {}
	for p: String in DressKit.pieces_of(DressKit.ROAD_LAYERS):
		named[p] = "the road layers"
	for id: String in DressKit.THEMES:
		for p: String in DressKit.pieces_in(id):
			named[p] = id
	for p: String in ["kerb", "gantry_cantilever", "skyline"]:
		named[p] = "the placer"
	ok(named.size() >= 20, "%d pieces are named by the road layers and the themes" % named.size())
	var stand_ins: Array[String] = []
	for p: String in named:
		if not DressKit.has(p):
			ok(false, "%s (named by %s) is not in the kit" % [p, named[p]])
			continue
		for lanes: int in [2, 3, 4]:
			var info := DressKit.piece(p, lanes)
			var bounds: AABB = info.bounds
			var mesh := DressKit.merged(info) if not (info.parts as Array).is_empty() else null
			var fine := mesh != null and mesh.get_surface_count() > 0 and bounds.size.length() > 0.05
			if bool(info.solid):
				fine = fine and not (info.boxes as Array).is_empty()
			if not fine or lanes == 3:
				ok(fine, "%s for %d lanes loads: model %s%s, %d parts, %d hull boxes, %s" % [p, lanes, info.model,
					" (stand-in)" if bool(info.stand_in) else "", (info.parts as Array).size(), (info.boxes as Array).size(),
					"solid" if bool(info.solid) else "looks only"])
			if bool(info.stand_in) and not stand_ins.has(p):
				stand_ins.append(p)
	# A stand-in is honest: it is listed as missing, and only while its model file is.
	var missing := DressKit.missing_models()
	for p in stand_ins:
		ok(missing.has(p) and not ResourceLoader.exists("res://assets/models/%s.glb" % String(missing[p])), "%s is drawn as a stand-in and listed as missing (%s)" % [p, missing.get(p, "?")])
	ok(missing.is_empty() and stand_ins.is_empty(), "all scenery kit models delivered %s" % [missing])
	var stack := DressKit.piece("stack_high", 3)
	var batched := DressKit.merged(stack)
	var submitted := 0
	var triangles := 0
	for part: Dictionary in stack.parts:
		submitted += part.mesh.get_surface_count()
		triangles += part.mesh.get_faces().size() / 3
	ok(batched.get_surface_count() < submitted and triangles == stack.triangles, "port batches keep all %d triangles across %d of %d surfaces" % [triangles, batched.get_surface_count(), submitted])

	# Worlds: World 1 has its look, the other four are names that fall back to it, an unknown name too.
	var w1 := WorldLook.of("night_port")
	ok(int(w1.world) == 1 and w1.has("sky") and w1.has("fog") and w1.has("glow") and w1.has("lamp") and String(w1.weather) == "rain", "World 1's look: sky, fog, glow, lamps, rain")
	var worlds := {}
	for kit: String in WorldLook.WORLDS:
		worlds[int(WorldLook.WORLDS[kit].world)] = kit
		if WorldLook.WORLDS[kit].has("like"):
			ok(WorldLook.of(kit) == w1, "the look %s (world %d) is a stub that falls back to World 1's" % [kit, int(WorldLook.WORLDS[kit].world)])
	ok(worlds.has(1) and worlds.has(2) and worlds.has(3) and worlds.has(4) and worlds.has(5), "each of the five worlds has a named look: %s" % [worlds])
	ok(WorldLook.of("no_such_kit") == w1, "a look nobody made falls back to World 1's")
	# World 2 has its own: a dawn sky drawn by a shader, a dry road, no rain, the day's lift for hazards.
	var w2 := WorldLook.of("dry_run")
	ok(int(w2.world) == 2 and w2 != w1 and not WorldLook.WORLDS.dry_run.has("like"), "World 2's look is its own, not a stub")
	ok(load(String(w2.sky.shader)) is Shader and not (w2.sky as Dictionary).has("picture") and String(w2.weather) == "dry" and not w2.has("rain")
		and WorldLook.weather(w2, "clear") == "dry", "World 2: a sky without a picture, dry weather")
	ok(ResourceLoader.exists(String(w2.road.asphalt)) and float(w2.road.wet) == 0.0 and w2.has("lamp") and w2.has("headlight") and w2.has("hazard_glow"),
		"World 2: its own asphalt picture, a dry road, headlights and the hazards' daytime lift")
	ok(float(w2.glow.threshold) > 1.0 and float(w2.sky.energy) <= 1.0, "World 2's sky stays under the glow threshold: only lamps bloom")
	ok(String(w1.theme) == "port_approach" and String(w2.theme) == "canyon_floor" and DressKit.world_of(String(w2.theme)) == 2,
		"each made world names the theme a level gets when it names none of its own")
	ok(ResourceLoader.exists(String(w1.sky.picture)) and ResourceLoader.exists(String(w1.road.asphalt)), "the sky and asphalt pictures are in the project")
	for path: String in ["sky_night", "sky_dawn", "road_wet", "halo", "pool", "streak", "rain", "port_impact", "port_paint"]:
		ok(load("res://src/look/%s.gdshader" % path) is Shader, "the shader %s loads" % path)

	# Quality: three steps, each no less than the one below, and a setting that keeps to them.
	var q := WorldLook.QUALITY
	for key: String in ["lights", "headlights", "rain", "glow", "density", "far"]:
		ok(float(q.low[key]) <= float(q.medium[key]) and float(q.medium[key]) <= float(q.high[key]), "quality scales %s: %s, %s, %s" % [key, q.low[key], q.medium[key], q.high[key]])
	ok(int(q.high.lights) <= 16 and WorldLook.COMPATIBILITY_LIGHTS <= 8, "the light caps are small: %d at High, %d with the Compatibility renderer" % [int(q.high.lights), WorldLook.COMPATIBILITY_LIGHTS])
	var s := GameSettings.new()
	ok(String(s.look_quality) == "medium" and GameSettings.DEFAULTS.has("look_quality"), "the setting look_quality defaults to medium")
	s.set_value("look_quality", "high")
	ok(String(s.look_quality) == "high", "it takes high")
	s.set_value("look_quality", "ultra")
	ok(String(s.look_quality) == "medium", "a value that is not a quality falls back to medium")
	done()
