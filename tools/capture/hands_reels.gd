## Move index for review. Run with --fixed-fps 30 --write-movie reels.avi
## --script res://tools/capture/hands_reels.gd -- --index=/absolute/path.json
## The frame ranges for cutting the reel are [first, end), in movie frames.
## A pose study, not a playthrough. Only the full-run films use live input.
extends SceneTree

const FPS := 30
const LEAD := 9
const TAIL := 9
const AMBER := Color("ff984d")

var hands: Hands
var title: Label
var marker: Label
var bar: ColorRect
var frame := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0].trim_prefix("--index=")
	# Wait for the tree before disabling live playback. Otherwise entering the
	# tree enables _process again, overwriting every preview with idle.
	await process_frame
	var camera := Camera3D.new()
	camera.fov = 90.0
	root.add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("455569")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dee7ff")
	env.ambient_light_energy = 0.85
	camera.environment = env
	_light(Vector3(-40, 25, 0), Color("fff0d6"), 2.1)
	_light(Vector3(-15, -150, 0), Color("adcfff"), 2.8)
	hands = Hands.install(camera)
	hands.set_process(false)
	hands.set_physics_process(false)
	var hud := CanvasLayer.new()
	root.add_child(hud)
	var size := Vector2(root.get_visible_rect().size)
	title = _label(hud, 25, Vector2(32, 22))
	marker = _label(hud, 18, Vector2(size.x - 159, 28))
	marker.modulate = AMBER
	bar = ColorRect.new()
	bar.color = AMBER
	hud.add_child(bar)
	var aim := _label(hud, 18, Vector2.ZERO)
	aim.text = "+"
	aim.size = size
	aim.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	aim.modulate.a = 0.6
	var ranges := {}
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Hands.RECORD))
	for move: String in record.animations:
		if move != Hands.family(move) or move == "kill_switch_hold" or (args.size() > 1 and move not in args):
			continue
		var start := frame
		title.text = {
			"run": "Flow 0", "surge1": "Flow 1", "surge2": "Flow 2", "surge3": "Flow 3", "sprint": "Flow 4",
			"wall_kick_l": "Wall kick · left", "wall_kick_r": "Wall kick · right", "wall_kick_f": "Wall kick · front",
			"coyote": "Late takeoff", "finish1": "One star", "finish2": "Two stars", "finish3": "Three stars",
		}.get(move, move.capitalize())
		for i in 3:
			var clip := move + String(["", "_b", "_c"][i])
			var frames := roundi(hands.anim_player.get_animation(clip).length * FPS)
			var loop: bool = clip in record.loops
			# Keep short gestures visible at half speed. Play quick cycles twice.
			var duration := frames * (2 if frames < 30 else 1)
			marker.text = "TAKE  %d / 3" % (i + 1)
			for f in LEAD + duration + TAIL:
				var time := clampi(f - LEAD, 0, duration)
				var sample := float(time % frames) if loop else float(time) * frames / duration
				hands.preview(clip, float(sample) / FPS, 90.0)
				bar.size = Vector2(size.x * (float(i) + float(time) / duration) / 3.0, 4)
				await process_frame
				if hands._preview != clip:
					push_error("Live playback replaced preview " + clip)
					quit(1)
					return
				frame += 1
		ranges[move] = [start, frame]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(ranges))
	file.close()
	quit()

func _label(hud: CanvasLayer, font_size: int, at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	hud.add_child(label)
	return label

func _light(angles: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.rotation_degrees = angles
	root.add_child(light)
