## Real-input measurement on six equal-height carriers. The road, the spacing and
## the 25 m/s traffic are identical for both runs. --preset=NAME --film plays
## just that convoy under Godot Movie Maker, through the normal player camera.
extends SceneTree

const T := 1.0 / 120.0
const HOPS := 5
var check := Check.new("roof_chain")

func _initialize() -> void:
	await process_frame
	var presets := ["faster", "loose"]
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--preset="):
			presets = [a.trim_prefix("--preset=")]
	for preset: String in presets:
		check.prefix = preset + ": "
		var measures := await _convoy(preset)
		if not args.has("--film"):
			await _steering_and_catch(measures)
		check.fact(preset, measures)
	check.finish(self)

func _convoy(preset: String) -> Dictionary:
	var lab := EdgeLab.make(self, preset)
	var game := lab.game
	game.automated = true
	var fleet := []
	for i in HOPS + 1:
		fleet.append(EdgeLab.vehicle("carrier", 1, 300.0 + 20.25 * i, 25.0))
	await lab.load_road(fleet)
	var p := game.player
	var vehicles := game.traffic.vehicles
	game.camera.pitch = deg_to_rad(-12.0)
	var m := {}
	var chain_speed := []
	lab.key("forward", true)
	for hop in HOPS:
		var source: Vehicle = vehicles[hop]
		var target: Vehicle = vehicles[hop + 1]
		var front := float(source.tops()[0].z0)
		for tick in 240:
			if lab.local(source).z <= front + 0.55 or not p.alive:
				break
			await physics_frame
		if not check.ok("take off from roof %d" % (hop + 1), p.alive and p.ground == source):
			break
		lab.key("jump", true)
		for tick in 8:
			await physics_frame
			if not p.on_ground:
				break
		lab.key("jump", false)
		var launch := p.global_position
		var roof_at_launch := source.global_position
		var takeoff_speed := -p.linear_velocity.z
		var peak := launch.y
		var ticks := 0
		while ticks < 240 and p.alive and not p.on_ground:
			await physics_frame
			ticks += 1
			peak = maxf(peak, p.global_position.y)
		if not check.ok("land on roof %d with Flow %d" % [hop + 2, mini(hop + 1, Player.FLOW_MAX)],
				p.alive and p.ground == target and p.flow == mini(hop + 1, Player.FLOW_MAX)):
			break
		if hop == 0:
			m.roof_speed = -source.linear_velocity.z
			m.apex_m = peak - launch.y
			m.air_s = ticks * T
			m.world_m = launch.z - p.global_position.z
			m.relative_m = float(m.world_m) - (roof_at_launch.z - source.global_position.z)
			m.takeoff_mps = takeoff_speed
			m.landed_mps = -p.linear_velocity.z
		# Give the ground integrator four ticks to accelerate to the earned Flow.
		await lab.ticks(4)
		chain_speed.append(-p.linear_velocity.z)
	m.chain_mps = chain_speed
	check.ok("five ordinary jumps, five distinct roof transfers", p.stats.hops == HOPS and lab.jumps.count("jump") == HOPS and lab.jumps.size() == HOPS)
	if chain_speed.size() == HOPS:
		check.close("speed after the third hop", chain_speed[2], 25.0 + p.tuning.top_speed(3), 0.2)
		check.close("the fifth hop holds the four-hop cap", chain_speed[4], chain_speed[3], 0.2)
	lab.release_keys()
	game.queue_free()
	await process_frame
	await physics_frame
	return m

func _steering_and_catch(m: Dictionary) -> void:
	var lab := Lab.make(self)
	# No roof drift in this frame. Start at full running speed, reverse at the
	# apex and measure the first backward tick.
	lab.floor_box(Vector3.ZERO, Vector3(30, 1, 100))
	var p := lab.spawn_player(Vector3.ZERO)
	var run := p.tuning.run_speed
	lab.hold("move_forward")
	await lab.ticks(40)
	await lab.tap("jump")
	for tick in 180:
		await physics_frame
		if p.linear_velocity.y <= 0.0:
			break
	lab.release("move_forward")
	lab.hold("move_back")
	for tick in range(1, 181):
		await physics_frame
		if p.on_ground:
			break
		if p.linear_velocity.z > 0.0:
			m.reverse_s = tick * T
			break
	check.ok("reverses before landing after the apex", m.has("reverse_s"))
	# A full reversal takes longer. Start on the first airborne tick so both
	# presets have time to reach full backward speed before touching down.
	lab.release_all()
	p = lab.spawn_player(Vector3.ZERO)
	lab.hold("move_forward")
	await lab.ticks(40)
	await lab.tap("jump")
	lab.release("move_forward")
	lab.hold("move_back")
	for tick in range(1, 181):
		await physics_frame
		if p.on_ground:
			break
		if p.linear_velocity.z >= run - 0.01:
			m.full_reverse_s = tick * T
			break
	check.ok("can fully reverse a running jump before landing", m.has("full_reverse_s"))
	# Hands-off landing from a full run. Sample six ticks (50 ms) after contact.
	lab.release_all()
	p = lab.spawn_player(Vector3.ZERO)
	lab.hold("move_forward")
	await lab.ticks(40)
	await lab.tap("jump")
	lab.release("move_forward")
	for tick in 240:
		await physics_frame
		if p.on_ground:
			break
	check.ok("neutral landing on the floor", p.on_ground and p.alive)
	await lab.ticks(6)
	m.neutral_mps = lab.hspeed()
	m.neutral_fraction = lab.hspeed() / run
	lab.release_all()
	lab.free()
	await physics_frame
