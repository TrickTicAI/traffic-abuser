## Smoke test: the real main scene loads every track, traffic cruises in its
## lanes without wrecking itself, and a player who touches nothing rides the
## start vehicle.
extends SceneTree

func _initialize() -> void:
	await process_frame
	var check := Check.new("smoke")
	check.ok("physics rate is 120 Hz", Engine.physics_ticks_per_second == 120, str(Engine.physics_ticks_per_second))
	check.ok("physics engine is Jolt", String(ProjectSettings.get_setting("physics/3d/physics_engine")) == "Jolt Physics")
	check.ok("physics interpolation is on", bool(ProjectSettings.get_setting("physics/common/physics_interpolation")))
	check.ok("desktop renderer is Forward+", String(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "forward_plus")
	check.ok("web renderer is Compatibility", String(ProjectSettings.get_setting("rendering/renderer/rendering_method.web")) == "gl_compatibility")
	var names := ["player", "vehicles", "wrecks_and_cargo", "static_safe", "deadly", "hazards", "triggers", "pickups"]
	for i in names.size():
		check.ok("collision layer %d is named %s" % [i + 1, names[i]], String(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % (i + 1))) == names[i])
	var game: Game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	for id in Tracks.IDS:
		game.load_track(id)
		game.set_bot("idle")
		for i in 600:
			await physics_frame
		var start: Vehicle = game.start_vehicle
		var wrecks := 0
		var worst_side := 0.0
		for v in game.traffic.vehicles:
			if v.is_wreck:
				wrecks += 1
				print("  wreck: %s (%s) at s=%.0f" % [v.name, v.wreck_reason, v.s])
			else:
				worst_side = maxf(worst_side, absf(v.side - v.lane_offset))
		check.ok("track %s: attempt started" % id, game.state == Game.State.RUNNING, Game.State.keys()[game.state])
		check.ok("track %s: player alive, riding the start vehicle" % id, game.player.alive and game.player.ground == start)
		check.at_most("track %s: vehicles hold their lanes (m)" % id, worst_side, 0.3)
		check.fact("track_%s_wrecks_after_5s" % id, wrecks)
	check.finish(self)
