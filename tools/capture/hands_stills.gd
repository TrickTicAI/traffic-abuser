## Stills of the first-person hands in a real run, one per clip at its key
## moment, for looking at (tools/capture/hands-stills.sh runs it on a machine
## with no screen). The runner bot plays the course through the real input
## path, with Air Dash equipped; every clip the hands start is captured once
## (twice for the commonest) a set share into the clip. On top of the bot's
## play this script, and each picture's label says so:
##   - presses the Air Dash key in the air a few times (a real input event);
##   - throws the runner once, as a hazard does (Player.throw);
##   - at the end calls the story's set_kill_switch_held(true);
##   - poses the clips the run did not reach (wall kick, ledge assist, ...)
##     with Hands.preview, labelled "posed".
##
##   godot --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/capture/hands_stills.gd -- --out=/abs/dir [--fov=90] [--track=run] [--night] [--seconds=30]
extends SceneTree

## Share of each clip at which it is captured (its key moment).
const KEY := {"clip_test": 0.0, "idle": 0.3, "jog": 0.0, "run": 0.0, "sprint": 0.0, "jump": 0.3, "double_jump": 0.4, "air": 0.3, "reach": 0.3,
	"fall": 0.3, "land": 0.3, "slide_in": 0.6, "slide": 0.3, "wall_kick_r": 0.15, "wall_kick_l": 0.15, "wall_kick_f": 0.15, "ledge_assist": 0.1,
	"air_dash": 0.4, "slow_motion": 0.45, "pickup": 0.4, "thrown": 0.35, "death": 0.25, "finish1": 0.22, "finish2": 0.22, "finish3": 0.22, "kill_switch_hold": 0.3}
const PER_CLIP := {"jump": 2, "land": 2}

var out := ""
var fov := 90.0
var track := "run"
var night := false
var seconds := 30.0
var game: Game
var hands: Hands
var label: Label
var taken := {}                      # clip -> pictures taken
var queue: Array = []                # [frame due, clip, how]
var count := 0
var notes: Array = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--fov="):
			fov = float(a.substr(6))
		elif a.begins_with("--track="):
			track = a.substr(8)
		elif a.begins_with("--seconds="):
			seconds = float(a.substr(10))
		elif a == "--night":
			night = true
	if out == "":
		push_error("give --out=<folder>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	game = load("res://main.tscn").instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	hands = game.hands
	game.loadout_override = {"ability": "air_dash", "tool": "slow_motion"}
	game.load_track(track)
	game.set_bot("runner")
	game.feel.settings.fov = fov
	if night:
		_night()
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	label = Label.new()
	label.position = Vector2(12, 10)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 5)
	layer.add_child(label)
	var seen := 0
	var frames := int(seconds * 30.0)
	var dashes := [6.0, 13.0, 21.0]
	var thrown_at := 9.5
	for i in frames:
		await process_frame
		var t := float(i) / 30.0
		var p := game.player
		# A bot's run gets the default settings when it starts (Feel); the
		# field of view of this pass goes on whatever settings the camera has.
		if not is_equal_approx(float(game.camera.settings.fov), fov):
			game.camera.settings.fov = fov
		# Air Dash: pressed in the air, as a player would.
		if not dashes.is_empty() and t >= float(dashes[0]) and p != null and not p.on_ground and p.air_time > 0.15:
			dashes.pop_front()
			_press("ability")
		if thrown_at > 0.0 and t >= thrown_at and p != null and p.on_ground:
			thrown_at = -1.0
			p.throw(Vector3(5.0, 3.0, 0.0), null)
			notes.append("throw scripted at %.1f s" % t)
		# New clips in the hands' history: capture each at its key moment.
		while seen < hands.history.size():
			var e: Dictionary = hands.history[seen]
			seen += 1
			var clip := String(e.clip)
			if clip == "" or int(taken.get(clip, 0)) >= int(PER_CLIP.get(clip, 1)):
				continue
			if queue.any(func(q: Array) -> bool: return q[1] == clip):
				continue
			var length := hands.anim_player.get_animation(clip).length
			var due := i + maxi(1, roundi(length * float(KEY.get(clip, 0.4)) * 30.0))
			var how := "%s (%s)" % [clip, String(e.cause)]
			if String(e.cause) == "used:ability:air_dash":
				how += ", key pressed by the capture script"
			elif String(e.cause) == "thrown":
				how += ", throw scripted"
			queue.append([due, clip, how])
		for q: Array in queue.duplicate():
			if i >= int(q[0]):
				queue.erase(q)
				# Find the take actually showing. Skip interrupted gestures.
				var showing := ""
				var weight := 0.0
				for part: Array in hands.layers():
					if Hands.family(part[0]) == q[1] and part[2] > weight:
						showing = part[0]
						weight = part[2]
				if showing != "" and not taken.has(showing):
					await _shot(showing, String(q[2]) + ", real run · " + showing)
		if game.state == Game.State.FINISHED:
			break
	# The story's call.
	hands.set_kill_switch_held(true)
	for i in 24:
		await process_frame
	await _shot("kill_switch_hold", "kill_switch_hold (set_kill_switch_held(true) called by the capture script), real run")
	hands.set_kill_switch_held(false)
	# What the run did not reach: posed on the live view.
	hands.set_process(false)
	for clip: String in hands._clips:
		if taken.has(clip):
			continue
		var length := hands.anim_player.get_animation(clip).length
		hands.preview(clip, length * float(KEY.get(Hands.family(clip), 0.4)), game.camera.fov)
		await _shot(clip, clip + " POSED with Hands.preview (not reached in this run)")
	# Clipping: a wall 0.30 m ahead of the eye (nearer than the capsule lets
	# any solid come) across the lower view. The hands must stay in front.
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(3.0, 1.2, 0.05)
	wall.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.52, 0.48)
	wall.material_override = mat
	game.camera.add_child(wall)
	wall.position = Vector3(0.0, -0.45, -0.30)
	hands.preview("idle", 0.5, game.camera.fov)
	await _shot("clip_test", "clip test: a wall 0.30 m ahead of the eye over the lower view, hands idle")
	hands.preview("thrown", 0.15, game.camera.fov)
	await _shot("clip_test", "clip test: a wall 0.30 m ahead of the eye, hands thrown (palms forward)")
	wall.queue_free()
	var f := FileAccess.open(out.path_join("events.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"fov": fov, "track": track, "night": night, "notes": notes, "result": game.result(),
		"history": hands.history}, "  "))
	f.close()
	print("hands stills: %d pictures in %s" % [count, out])
	quit(0)

func _shot(clip: String, how: String) -> void:
	count += 1
	taken[clip] = int(taken.get(clip, 0)) + 1
	label.text = "%s   |   %d° field of view%s   |   runner bot, automated" % [how, int(round(game.camera.fov)), ", night test light" if night else ""]
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out.path_join("%02d-%s-%d.png" % [count, clip, int(taken[clip])]))

func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)

## A stand-in night (the look pass brings the real one): a dark sky and
## ambient, the sun down to a glow, sodium street light from above.
func _night() -> void:
	for we: WorldEnvironment in game.find_children("*", "WorldEnvironment", true, false):
		var env := we.environment
		env.background_color = Color(0.02, 0.025, 0.05)
		env.ambient_light_color = Color(0.25, 0.28, 0.4)
		env.ambient_light_energy = 0.12
		env.fog_light_color = Color(0.03, 0.035, 0.06)
	for sun: DirectionalLight3D in game.find_children("*", "DirectionalLight3D", true, false):
		sun.light_energy = 0.06
	var street := OmniLight3D.new()
	street.light_color = Color(1.0, 0.62, 0.25)
	street.light_energy = 2.0
	street.omni_range = 18.0
	game.camera.add_child(street)
	street.position = Vector3(3.0, 6.0, -6.0)
	notes.append("night: stand-in environment and one sodium light carried along above and ahead")
