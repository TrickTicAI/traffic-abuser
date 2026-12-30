extends RefCounted

static func drain(tree: SceneTree, game: Game) -> void:
	# The last landing can still be in the audio mixer after a fast retry.
	game.feel.process_mode = Node.PROCESS_MODE_DISABLED
	game.feel.audio.stop_all()
	game.queue_free()
	var mixes := 0
	var last := AudioServer.get_time_since_last_mix()
	var limit := Time.get_ticks_msec() + 2000
	while mixes < 3 and Time.get_ticks_msec() < limit:
		await tree.process_frame
		var now := AudioServer.get_time_since_last_mix()
		if now < last:
			mixes += 1
		last = now
	await tree.process_frame
	await tree.process_frame
