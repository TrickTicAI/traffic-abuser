## Approach a marked tanker with the input-only runner, then stop either on
## or outside the mark. Both cases stay on the very same moving tanker.
extends SceneTree

var check := Check.new("infinite/drops")

func _initialize() -> void:
	await process_frame
	for inside in [true, false]:
		await _ride(inside, "endless", 11, 1, 2)
		await _ride(inside, "redline", 20, 2, 1)
	check.finish(self)

func _ride(inside: bool, mode: String, value: int, kit: int, index: int) -> void:
	check.prefix = mode + (" inside " if inside else " outside ")
	var game := Game.new()
	game.hosted = true
	game.automated = true
	root.add_child(game)
	var run := InfiniteRun.new(mode, value, [kit])
	game.load_course(run)
	game.set_bot("runner")
	var target := game.traffic.vehicles[index]
	var drop: InfiniteDrop
	var boarded := false
	var distance := INF
	for i in 900:
		await physics_frame
		if game.state == Game.State.DEAD:
			break
		if not is_instance_valid(drop):
			for child in target.get_children():
				if child is InfiniteDrop:
					drop = child
					check.ok("marked before boarding", game.player.ground != target and drop.elapsed == 0.0)
		if game.player.ground != target or not is_instance_valid(drop):
			continue
		if not boarded:
			boarded = true
			game.bot.set_physics_process(false)
			Bots.release_all()
		var feet := drop.to_local(game.player.global_position)
		distance = Vector2(feet.x, feet.z).length()
		if inside and feet.z > 0.8:
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		if drop.elapsed >= drop.duration:
			break
	check.ok("stopped on the marked truck", boarded and is_finite(distance) and (distance <= InfiniteDrop.RADIUS) == inside, str(distance))
	if inside:
		check.ok("direct hit ends the run once", game.outcome == ("rockfall" if kit == 2 else "cargo drop") and game.deaths == 1, game.outcome)
	else:
		check.ok("clear of the mark survives impact on the same truck", game.player.ground == target and game.deaths == 0 and is_instance_valid(drop) and drop.elapsed >= drop.duration)
	Bots.release_all()
	game.feel.audio.stop_all()
	game.queue_free()
	await process_frame
	await process_frame
