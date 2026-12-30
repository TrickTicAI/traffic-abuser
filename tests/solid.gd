## Regression cases for camera and player contact. Use actual key presses
## off a moving campaign truck, then keep watching through the death screen.
extends SceneTree

var check := Check.new("solid")

func _initialize() -> void:
	await process_frame
	await _slide(0.0)
	await _slide(30.0)
	await _scenery()
	await _off_road()
	check.finish(self)

func _slide(speed: float) -> void:
	check.prefix = "Roof speed %.0f " % speed
	var lab := Lab.make(self)
	var velocity := Vector3.FORWARD * speed
	lab.sled(Vector3.ZERO, Vector3(10, 1, 160), velocity)
	var beam := lab.floor_box(Vector3(0, 2.01, -42), Vector3(10, 1, 24), Layers.HAZARDS)
	var p := lab.spawn_player(Vector3(0, 0.01, 0), 0.0, velocity)
	p.flow = Player.FLOW_MAX
	var cam := lab.camera
	cam.settings.fov = GameSettings.FOV_MAX
	cam.settings.speed_effects = GameSettings.EFFECTS_MAX
	lab.hold("move_forward")
	var clearance := INF
	var worst := 0.0
	var near_distance := INF
	var slid := false
	cam.pitch = 0.45
	for i in 560:
		await physics_frame
		if p.global_position.z < -28.8 and not slid:
			lab.hold("slide")
			slid = true
			cam.add_shake(0.8)
		if p.global_position.z < -35.0:
			lab.release("slide")
		if p.global_position.z < -58.0:
			break
		var xf := beam.global_transform.affine_inverse()
		clearance = minf(clearance, Lab.body_sdf(beam, xf * cam.global_position))
		worst = maxf(worst, Lab.depth_inside(p, beam))
		for x: float in [0.0, 1.0]:
			var corner := cam.project_position(Vector2(x, 0.0) * root.get_visible_rect().size, cam.near)
			near_distance = minf(near_distance, Lab.body_sdf(beam, xf * corner))
	check.ok("A late slide clears the beam, releasing underneath stays low until clear", p.global_position.z < -57.0 and not p.crouched and worst < 0.04, "z %.3f depth %.4f" % [p.global_position.z, worst])
	check.at_least("Sliding eye clearance", clearance, 0.09)
	check.at_least("Widest view and shake keep the near plane outside the beam", near_distance, 0.0)
	await lab.clear()
	lab.free()

func _off_road() -> void:
	var lab := EdgeLab.make(self, Tuning.DEFAULT)
	var game := lab.game
	game.automated = true
	game.loadout_override = {"ability": "air_dash"}
	for level: String in ["w1/01_clock_in", "w2/01_dust_off"]:
		check.prefix = level + " "
		game.load_level("res://levels/" + level + ".gd", "standard")
		await lab.ticks(4)
		_ground(game)
		lab.key("right", true)
		await lab.ticks(11)
		lab.key("jump", true)
		lab.key("slide", true)
		await lab.ticks(9)
		lab.key("jump", false)
		lab.key("ability", true)
		await lab.ticks(8)
		lab.key("ability", false)
		for i in 350:
			await physics_frame
			if game.state == Game.State.DEAD:
				break
		lab.release_keys()
		var feet := game.player.global_position
		check.ok("Air Dash used in the jump", game.abilities.uses.get("air_dash", 0) == 1)
		check.ok("Falling off the truck ends the attempt beyond the paving", game.state == Game.State.DEAD and feet.x > game.road.right_edge(), "%s at %s" % [game.outcome, feet])
		if level.begins_with("w2"):
			check.ok("Sand stops the player at its visible surface", game.outcome == "road" and absf(feet.y + 0.6) < 0.06)
		var eye := game.camera.global_position
		await lab.ticks(360)
		check.at_least("Waiting to retry never takes the camera through the ground", game.camera.global_position.y, eye.y - 0.6)
		game.restart_level()
		await lab.ticks(5)
		check.ok("Retry follows the new runner", game.player.alive and game.camera.global_position.distance_to(game.player.global_position + Vector3.UP * Player.EYE_HEIGHT) < 0.1)
	game.queue_free()
	await process_frame
	await physics_frame

func _ground(game: Game) -> void:
	# A strip extruded past a bend's centre folds back across the road.
	# A down-facing triangle is a hole from above, including for contact.
	var mesh := game.look.built.get_node("NearGround") as MeshInstance3D
	var faces := mesh.mesh.get_faces()
	var inverted := 0
	for i in range(0, faces.size(), 3):
		if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).y >= 0.0:
			inverted += 1
	check.ok("Terrain faces up around bends", not faces.is_empty() and inverted == 0, "%d inverted" % inverted)

func _scenery() -> void:
	check.prefix = "Scenery "
	var lab := Lab.make(self)
	# Use actual scenery and hulls in clear space so another building or
	# container cannot catch the player first.
	var built := DressingBuild.new()
	built.dressing = Dressing.new()
	for item: Array in [["block_low", 0.0], ["crane_rtg", 50.0], ["retaining_wall", 100.0]]:
		var info := DressKit.piece(item[0])
		built.dressing.placements.append({"piece": item[0], "lanes": 3, "solid": info.solid,
			"xform": Transform3D(Basis(), Vector3.RIGHT * float(item[1]))})
	built._collide()
	lab.add_child(built)
	# The left side of the middle building is x=-4.8, with an alley beside it.
	var p := lab.spawn_player(Vector3(-10, 13, 0), -PI / 2.0, Vector3.RIGHT * 25.0)
	await lab.ticks(42)
	check.close("Dash into the middle building stops at its facade", p.global_position.x, -4.8 - Player.RADIUS, 0.15)
	p = lab.spawn_player(Vector3(-10, 13, 8.7), -PI / 2.0, Vector3.RIGHT * 25.0)
	await lab.ticks(42)
	check.at_least("The alley stays open", p.global_position.x, -3.0)
	p = lab.spawn_player(Vector3(0, 19, 0))
	await lab.ticks(48)
	check.ok("The actual roof kills on contact", not p.alive and p.death_reason == "road" and p.global_position.y > 17.7, str(p.global_position))
	p = lab.spawn_player(Vector3(35, 10, 0), -PI / 2.0, Vector3.RIGHT * 25.0)
	await lab.ticks(26)
	check.at_most("The crane cross tie stops a dash", p.global_position.x, 39.0)
	p = lab.spawn_player(Vector3(95, -4, 0), -PI / 2.0, Vector3.RIGHT * 25.0)
	await lab.ticks(36)
	check.close("The retaining wall stops a fall back under the road", p.global_position.x, 100.0 - Player.RADIUS, 0.04)
	await lab.clear()
	lab.free()
