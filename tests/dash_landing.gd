## Build 5, Faster. W stays down through the jump, Air Dash and next two
## presses. A final extra press must do nothing. Draw at 30, 60 and 120 fps
## with the same input at 120 Hz physics.
extends SceneTree

var check := Check.new("dash_landing")
var lab: EdgeLab

func _initialize() -> void:
	await process_frame
	lab = EdgeLab.make(self, "faster")
	lab.game.automated = true
	lab.game.loadout_override = {"ability": "air_dash"}
	await physics_frame
	await _cross("full roof", 18.0, 0, "jump")
	await _cross("short front edge", 14.6, 0, "coyote")
	await _cross("rear lip", 20.0, 0, "jump")
	await _cross("next lane", 19.4, 24, "jump")
	await _cross("press during lift", 19.0, 32, "buffered")
	# One degree separates a brief landing from an assist that misses the top.
	await _cross("across the corner", 19.0, 33, "coyote")
	await _cross("past the side", 19.0, 34, "")
	await _cross("double already spent", 28.4, 0, "jump", true)
	await _cross("double spent, no roof", 50.0, 0, "", true)
	lab.release_keys()
	lab.game.queue_free()
	await process_frame
	await physics_frame
	check.finish(self)

func _cross(label: String, distance: float, angle: int, takeoff: String, spent := false) -> void:
	check.prefix = label + ": "
	await lab.load_road([
		EdgeLab.vehicle("van", 1, 300.0, 25.0),
		EdgeLab.vehicle("van", 1 if angle == 0 else 2, 300.0 + distance, 25.0),
	])
	var p := lab.game.player
	var target: Vehicle = lab.game.traffic.vehicles[1]
	lab.key("forward", true)
	for tick in 120:
		await physics_frame
		if lab.to_edge("front", lab.mine.tops()[0]) <= 0.45:
			break
	check.ok("running on the first van", p.ground == lab.mine and p.surface_speed > 12.0)
	lab.landings.clear()

	# An earlier double extends the approach by about a third of a second.
	var press := 132 if spent else 96
	if takeoff == "buffered":
		press = 88
	var presses := [0, press, press + 28, press + 48]
	if spent:
		presses.append(28)
	var grounded := 0
	var speeds := []
	for tick in press + 68:
		if tick == 28:
			lab.look(-deg_to_rad(angle))
		if tick == 68:
			lab.look(0.0)
		if tick == 36:
			check.ok("dash starts midair", not p.on_ground and lab.jumps.has("jump"))
		if tick == press:
			check.ok("alive for the next press", p.alive)
		lab.key("ability", tick >= 36 and tick < 44)
		if tick in presses:
			lab.key("jump", true)
		elif tick - 8 in presses:
			lab.key("jump", false)
		Input.flush_buffered_events()
		await physics_frame
		if p.on_ground and p.ground == target:
			grounded += 1
		if lab.jumps.size() > speeds.size():
			speeds.append(p.linear_velocity.y)

	var record := {"ground_ticks": grounded, "landings": lab.landings.size(), "ledges": lab.ledges,
		"jumps": lab.jumps.duplicate(), "up_mps": speeds}
	check.fact(label, record)
	check.ok("one Air Dash", lab.game.abilities.uses.get("air_dash", 0) == 1)
	var expected := ["jump", "double"] if spent else ["jump"]
	if angle != 0:
		check.ok("caught the rear lip", lab.ledges == 1)
	if takeoff.is_empty():
		check.ok("no landing", grounded == 0 and lab.landings.is_empty(), str(record))
	else:
		check.ok("landed once on the second van", lab.landings.size() == 1 and lab.landings[0][0] == target, str(record))
		if takeoff == "buffered":
			check.ok("jump on the landing tick", grounded == 0)
		elif takeoff == "coyote":
			check.ok("brief roof contact", grounded > 0 and grounded <= 4)
		else:
			check.ok("ran on the roof", grounded > 0)
		expected.append("coyote" if takeoff == "coyote" else "jump")
	if not spent or not takeoff.is_empty():
		expected.append("double")
	if check.ok("take-offs %s, then no third jump" % str(expected), lab.jumps == expected and not p.double_jump_available(), str(record)):
		for i in expected.size():
			var up := p.tuning.double_jump_speed() if expected[i] == "double" else p.tuning.jump_speed
			check.close("%s lift (m/s)" % expected[i], speeds[i], up, 0.3)
