## The look in the real game (main.tscn, a level loaded as a menu would):
##  - the level bot, on the real input path, still finishes a level with the
##    scenery, the night and the rain on (the look changes nothing that is
##    played; level/test_bot plays every level the same way and says so when
##    one is played without its scenery);
##  - at every moment, at Low, Medium and High, no more positional lights
##    light the scene than the quality's cap, the level's own warning lights
##    counted: through the bot's whole run, and through a camera flight along
##    each of the other two levels with their traffic and hazards running;
##  - the level's grey stand-ins have given way, a change of quality keeps
##    every solid piece, and the plain look (--look=off) has no scenery.
## Every run here is automated.
extends "res://tests/level/check.gd"

const NIGHT_PORT_RUN := "res://tests/level/fixtures/clock_in_build2.gd"
const LEVELS := ["res://levels/w1/01_clock_in.gd", "res://levels/w1/02_fast_lane.gd", "res://levels/w1/04_double_decker.gd"]
const LIMIT_TICKS := 90 * 120
const COUNT_EVERY := 4              # physics ticks between counts of the lights

func _initialize() -> void:
	await process_frame
	_light_priority()
	await _play(NIGHT_PORT_RUN, "medium")
	await _fly(LEVELS[1], "low")
	await _fly(LEVELS[2], "high")
	await _statics()
	await _world_2()
	done()

func _light_priority() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var pool := LightPool.new()
	scene.add_child(pool)
	pool.setup(2, 0, {"lamp": {"energy": 5.0}})
	pool.govern(scene)
	# A lamp 20 m ahead beats one 10 m behind. Ties keep their order.
	for z in [10.0, -220.1, -20.0, -20.0, -20.0]:
		pool.lamps.append({"at": Vector3(0, 0, z)})
	pool.update(Vector3.ZERO, Vector3.FORWARD, [], 1.0)
	ok(pool._target == [2, 3], "the nearest two forward lamps win ties in placement order")
	var warning := OmniLight3D.new()
	warning.light_cull_mask = 5
	scene.add_child(warning)
	pool.update(Vector3.ZERO, Vector3.FORWARD, [], 1.0)
	ok(warning.light_cull_mask == 5 and pool.on() == 1 and pool._target.has(2),
		"a nearby warning retains its original mask and takes one lamp's place")
	warning.position = Vector3.RIGHT * 180.0
	pool.update(Vector3.ZERO, Vector3.FORWARD, [], 1.0)
	ok(warning.light_cull_mask == 0 and pool.on() == 2, "a distant warning returns its place")
	warning.position = Vector3.ZERO
	pool.update(Vector3.ZERO, Vector3.FORWARD, [], 1.0)
	warning.free()
	pool.lamps.resize(2)
	pool.update(Vector3.ZERO, Vector3.FORWARD, [], 1.0)
	ok(pool.others == 0 and pool.on() == 1 and pool._target.has(0),
		"a freed warning releases its slot and a lamp beyond 220 m stays dark")
	scene.free()

func _game(mode := "") -> Game:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	if mode != "":
		game.look.mode = mode
	return game

func _play(path: String, quality: String) -> void:
	var name := "%s at %s" % [path.get_file().get_basename(), quality]
	var game := _game()
	await physics_frame
	game.look.set_quality(quality)
	game.load_level(path, "standard")
	var look := game.look
	var cap := look.light_cap()
	ok(look.kit == "night_port" and look.weather == "rain" and look.quality_name == quality and cap == int(WorldLook.QUALITY[quality].lights),
		"%s: World 1's look, rain, at most %d lights" % [name, cap])
	ok(look.built != null and look.dressing.placements.size() > 300 and int(look.built.stats.shapes) > 200 and look.lights.lamps.size() > 30,
		"%s: dressed with %d placements, %d collision shapes, %d lamps" % [name, look.dressing.placements.size(), int(look.built.stats.shapes), look.lights.lamps.size()])
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	var ticks := 0
	var most := 0
	var most_pool := 0
	var most_level := 0
	var counts := 0
	while ticks < LIMIT_TICKS and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		if ticks % COUNT_EVERY == 0:
			counts += 1
			most = maxi(most, LightPool.lit(game))
			most_pool = maxi(most_pool, look.lights.on())
			most_level = maxi(most_level, look.lights.others)
	var r := bot.result()
	ok(bool(r.finished), "%s: the bot finished in %.2f s (deaths %d, restarts %d)" % [name, float(r.time), int(r.deaths), int(r.restarts)])
	ok(most <= cap and look.lights.peak <= cap and counts > 500, "%s: never more than %d lights lit in %d counts (cap %d; the look's own up to %d, the level's own up to %d)" % [
		name, most, counts, cap, most_pool, most_level])
	ok(most_pool >= 1, "%s: the look did light lamps or headlights near the runner (up to %d)" % [name, most_pool])
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame

## A camera flight along the whole level (the look preview's, at twice its speed) with the
## plan, the traffic and the hazards running round it: the lights are counted all the way.
func _fly(path: String, quality: String) -> void:
	var name := "%s at %s" % [path.get_file().get_basename(), quality]
	var game := _game()
	await physics_frame
	game.look.set_quality(quality)
	game.load_level(path, "standard")
	var look := game.look
	var cap := look.light_cap()
	ok(look.built != null and look.dressing.placements.size() > 300 and cap == int(WorldLook.QUALITY[quality].lights),
		"%s: dressed with %d placements, at most %d lights" % [name, look.dressing.placements.size(), cap])
	var preview := LookPreview.new()
	preview.game = game
	preview.mode = "fly"
	preview.speed = 90.0
	preview.quit_when_done = false
	game.add_child(preview)
	var ticks := 0
	var most := 0
	var most_pool := 0
	var most_level := 0
	var counts := 0
	while ticks < LIMIT_TICKS and not preview.done:
		await physics_frame
		ticks += 1
		if ticks % COUNT_EVERY == 0:
			counts += 1
			most = maxi(most, LightPool.lit(game))
			most_pool = maxi(most_pool, look.lights.on())
			most_level = maxi(most_level, look.lights.others)
	ok(preview.done and preview.s >= (game.course as LevelRun).finish_s, "%s: the flight reached the gate (%d m)" % [name, roundi(preview.s)])
	ok(most <= cap and look.lights.peak <= cap and counts > 200 and most_pool >= 1, "%s: never more than %d lights lit in %d counts along the level (cap %d; the look's own up to %d, the level's own up to %d)" % [
		name, most, counts, cap, most_pool, most_level])
	game.queue_free()
	await physics_frame
	await physics_frame

func _statics() -> void:
	var game := _game()
	await physics_frame
	game.load_level(LEVELS[2], "standard")
	var look := game.look
	var run := game.course as LevelRun
	var statics := run.get_node("Statics")
	for prop: Dictionary in run.def.data.props:
		if prop.type == "sign":
			var beam := statics.get_node("Block_%d" % roundi(prop.at)) as StaticBody3D
			var plain_board := not look.dressing.boards.has(prop.id)
			ok(beam.visible == plain_board and (beam.collision_layer != 0) == plain_board,
				"%s only has a beam collider where the beam is drawn" % prop.id)
	var hidden := 0
	for n in statics.get_children():
		if String(n.name) == "Posts" or String(n.name).begins_with("Deck_"):
			hidden += 1 if not (n as Node3D).visible else 0
			ok(not (n as Node3D).visible, "the level's grey %s has given way to the scenery" % n.name)
	ok(hidden >= 2, "the marker posts and the grey deck were there to give way (%d)" % hidden)
	var roads := 0
	for n in run.find_children("RoadMesh", "MeshInstance3D", true, false):
		roads += 1 if (n as MeshInstance3D).material_override is ShaderMaterial else 0
	ok(roads >= 2, "the main road and the upper road have the wet road surface (%d)" % roads)
	ok(look.rain != null and look.fleet != null, "it rains and the fleet's lights are run")
	# The fleet's lights: after a few frames every vehicle is known, its brake lights dark while it cruises.
	for i in 30:
		await process_frame
	var known := look.fleet._known.size()
	var cruising_lit := 0
	for id: int in look.fleet._known:
		var e: Dictionary = look.fleet._known[id]
		for m: Node3D in e.blink_l + e.blink_r:
			cruising_lit += 1 if m.visible and not bool((e.v as Vehicle).hazard) and absf((e.v as Vehicle).lane_target - (e.v as Vehicle).lane_offset) < 0.05 else 0
	ok(known > 3 and cruising_lit == 0, "%d vehicles have their lights run; none going straight shows an indicator" % known)
	var batches := run.find_children("BodyPaint", "MeshInstance3D", true, false)
	var hidden_parts := 0
	for batch in batches:
		for part in batch.get_parent().get_children():
			if part is MeshInstance3D and (part.name.begins_with("body_") or part.name.begins_with("gear_")) and not part.visible:
				hidden_parts += 1
	ok(not batches.is_empty() and hidden_parts == 0, "rigid fleet paint is batched without hidden duplicates")
	var camera := root.get_camera_3d()
	var origin := camera.global_position - camera.global_transform.basis.z * 8.0
	PortImpact.burst(run, origin + Vector3.UP * 250.0, PortImpact.Kind.BLAST)
	ok(get_node_count_in_group("port_impacts") == 0, "distant bursts cost no draws")
	for i in PortImpact.LIMIT + 2:
		PortImpact.burst(run, origin, (i % 4) as PortImpact.Kind)
	var bursts := get_nodes_in_group("port_impacts")
	ok(bursts.size() == PortImpact.LIMIT, "concurrent bursts are bounded")
	for fx: PortImpact in bursts:
		ok(fx.multimesh.instance_count == 48 and fx.global_position.is_equal_approx(origin), "one impact mesh at the contact")
		fx._process(4.0)
	await process_frame
	ok(get_node_count_in_group("port_impacts") == 0, "all four burst types expire")
	# A change of quality: other scenery, the same solid pieces.
	var solid_before := _solid(look.dressing)
	var shapes_before := int(look.built.stats.shapes)
	var attached := 0
	var exact := true
	for body: StaticBody3D in [look.built.solid, look.built.tops, look.built.overhead]:
		for owner_id: int in body.get_shape_owners():
			var idx := body.shape_owner_get_shape_index(owner_id, 0)
			var xf := body.shape_owner_get_transform(owner_id)
			var shape := body.shape_owner_get_shape(owner_id, 0)
			exact = exact and PhysicsServer3D.body_get_shape_transform(body.get_rid(), idx).is_equal_approx(xf) \
				and PhysicsServer3D.body_get_shape(body.get_rid(), idx) == shape.get_rid()
			attached += 1
	ok(exact and attached == shapes_before, "physics has all %d static shapes at the authored transforms" % attached)
	var placed_before := look.dressing.placements.size()
	look.set_quality("low")
	ok(look.quality_name == "low" and _solid(look.dressing) == solid_before and int(look.built.stats.shapes) == shapes_before and look.dressing.placements.size() < placed_before,
		"Medium to Low: %d placements become %d, the %d solid pieces and %d collision shapes stay" % [placed_before, look.dressing.placements.size(), solid_before.size(), shapes_before])
	ok(run.find_children("Dressing", "", false, false).size() == 1, "the level holds one set of scenery after the change")
	game.queue_free()
	await physics_frame
	# The plain look: the grey world as it was, with no scenery.
	var plain := _game("off")
	await physics_frame
	plain.load_level(LEVELS[0], "standard")
	var posts := (plain.course as LevelRun).get_node("Statics/Posts") as Node3D
	ok(plain.look.kit == WorldLook.PLAIN and plain.look.built == null and plain.look.rain == null and posts.visible, "the plain look has no scenery, no rain, and the level's posts")
	plain.queue_free()
	await physics_frame
	await physics_frame

## World 2 in the real game: the sampler road loads with the dawn look (dry, no rain, the
## dry road surface, its own scenery), and a flight along it never lights more than the cap.
func _world_2() -> void:
	var game := _game()
	await physics_frame
	game.look.set_quality("medium")
	game.load_level("res://tests/look/w2_sampler.gd", "standard")
	var look := game.look
	var cap := look.light_cap()
	ok(look.kit == "dry_run" and look.weather == "dry" and look.rain == null and int(look.world.world) == 2,
		"World 2's sampler: the dry_run look, dry, no rain")
	ok(look.environment.background_mode == Environment.BG_SKY and look.environment.fog_enabled and look.sky_light.visible
		and look.sky_light.light_energy > 1.0, "a sky, haze and a sun")
	var dry := 0
	for n in (game.course as LevelRun).find_children("RoadMesh", "MeshInstance3D", true, false):
		var m := (n as MeshInstance3D).material_override as ShaderMaterial
		dry += 1 if m != null and float(m.get_shader_parameter("wet")) == 0.0 else 0
	ok(dry >= 1, "the road has World 2's dry surface (%d)" % dry)
	ok(look.built != null and look.dressing.placements.size() > 300 and look.lights.lamps.is_empty(),
		"dressed with %d placements and no lamp posts" % look.dressing.placements.size())
	var preview := LookPreview.new()
	preview.game = game
	preview.mode = "fly"
	preview.speed = 180.0
	preview.quit_when_done = false
	game.add_child(preview)
	var ticks := 0
	var most := 0
	var counts := 0
	while ticks < LIMIT_TICKS and not preview.done:
		await physics_frame
		ticks += 1
		if ticks % COUNT_EVERY == 0:
			counts += 1
			most = maxi(most, LightPool.lit(game))
	ok(preview.done and most <= cap and look.lights.peak <= cap and counts > 100, "the flight reached the gate with never more than %d lights lit (cap %d, %d counts)" % [most, cap, counts])
	game.queue_free()
	await physics_frame
	await physics_frame

static func _solid(d: Dressing) -> PackedStringArray:
	var out := PackedStringArray()
	for line in d.signature().split("\n"):
		if line.contains(" solid "):
			out.append(line)
	return out
