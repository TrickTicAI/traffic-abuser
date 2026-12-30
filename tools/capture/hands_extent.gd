## Where the first-person hands are on screen, for the HUD layout
## (src/hud_layout.gd, HANDS_*). Two ways to look:
##
##   sweep  every clip of the model, every 1/30 s, posed alone with the screen
##          guard on (Hands.preview), at the fields of view given (--fov=90,104)
##   bot    a runner bot playing a level in the real game: the hands as drawn,
##          every frame, at the camera's own field of view, with the sway, the
##          speed carry and every gesture the run calls for (automated)
##
##   godot --headless --path . --script res://tools/capture/hands_extent.gd -- sweep --fov=90
##   godot --headless --fixed-fps 30 --path . --script res://tools/capture/hands_extent.gd -- bot res://levels/w1/01_clock_in.gd
##
## With --hud it also checks every frame's hands against the HUD's slots
## (src/hud_layout.gd) on the game's canvas sizes (1280x720, 1280x800,
## 1706x720, 2560x720) at UI scale 0.8, 1.0 and 1.3: each bone's screen box
## against the speed block, the tiles, the effects and the call-outs, and
## prints how many frames each was crossed in, by which clip, and how deep.
##
## Prints, for each 0.05-wide column (in units of the view's height, measured
## across from the screen centre), the highest point the hands reach, as a
## fraction of the height from the top: the highest of all, and in the bot run
## also the 99th and 90th percentile of the frames.
extends SceneTree

const BINS := 40                     # columns from -1.0 to +1.0 height units
const BIN := 0.05

var _tops: Array = []                # per column: every frame's highest point (bot) or the highest (sweep)
var _inner: Array = []               # per row: every frame's nearest approach to the centre line
var _hud := false
var _label := ""                     # what the hands play now (the clip, or the bot's last gesture)
var _hits := {}                      # "element" -> {frames, clips: {clip: n}, depth}
var _frames := 0
const HUD_SIZES := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1706, 720), Vector2(2560, 720)]
const HUD_SCALES := [0.8, 1.0, 1.3]
const HUD_SLOTS := ["speed", "tiles", "effects", "callouts", "clock", "score"]
const ROWS := 25                     # rows of 0.02 from 0.5 to 1.0 of the height

func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var opts := {}
	var words: Array[String] = []
	for a in args:
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else ""
		else:
			words.append(a)
	_hud = opts.has("hud")
	for b in BINS:
		_tops.append([])
	for r in ROWS:
		_inner.append([])
	if words.is_empty() or words[0] == "sweep":
		await _sweep(Array(String(opts.get("fov", "90")).split(",")).map(func(x: String) -> float: return float(x)))
	else:
		await _bot(words[1] if words.size() > 1 else "res://levels/w1/01_clock_in.gd", float(opts.get("seconds", "60")))
	_report()
	quit()

func _sweep(fovs: Array) -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var h := Hands.new()
	cam.add_child(h)
	await process_frame
	for clip: String in h.anim_player.get_animation_list():
		for f in roundi(h.anim_player.get_animation(clip).length * 30.0) + 1:
			for fov: float in fovs:
				cam.fov = fov
				h.preview(clip, float(f) / 30.0, fov)
				_label = "%s@%d" % [clip, int(fov)]
				_measure(h, cam)

func _bot(path: String, seconds: float) -> void:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(path, "standard")
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	var frames := int(seconds * 30.0)
	for i in frames:
		await process_frame
		if game.hands != null and game.hands.visible and game.player != null and game.player.alive:
			_label = game.hands.sustained
			for l: Array in game.hands.layers():
				if int(l[4]) != 0 and float(l[2]) > 0.05:          # a one-shot or overlay with some weight
					_label = String(l[0])
			_measure(game.hands, game.camera)
		if bot.stopped or game.state == Game.State.FINISHED:
			break
	print("bot run (automated): ", JSON.stringify(game.result()))

## The highest point per column of this frame's pose.
func _measure(h: Hands, cam: Camera3D) -> void:
	var aspect := 16.0 / 9.0
	var t := tan(deg_to_rad(cam.fov * 0.5))
	var skel := cam.global_transform.affine_inverse() * h.skeleton.global_transform
	var top := []
	top.resize(BINS)
	top.fill(INF)
	var inner := []
	inner.resize(ROWS)
	inner.fill(INF)
	_frames += 1
	for i in h._bind_bone.size():
		var bone: int = h._bind_bone[i]
		if bone < 0 or h._side[bone] < 0:
			continue
		var m: Transform3D = skel * h.skeleton.get_bone_global_pose(bone) * h._bind_pose[i]
		for v: Vector3 in h._sentinels[i]:
			var p := m * v
			if -p.z < 0.01:
				continue
			var x := p.x / (-p.z * t * aspect) * aspect * 0.5       # height units across from the centre
			var y := (1.0 - p.y / (-p.z * t)) * 0.5                 # from the top, height units
			var b := int(floor((x + 1.0) / BIN))
			if b >= 0 and b < BINS:
				top[b] = minf(float(top[b]), y)
			var r := int(floor((y - 0.5) / 0.02))
			if r >= 0 and r < ROWS:
				inner[r] = minf(float(inner[r]), absf(x))
	if _hud:
		_check_hud(h.screen_outline(cam))
	for b in BINS:
		if is_finite(float(top[b])):
			(_tops[b] as Array).append(float(top[b]))
	for r in ROWS:
		(_inner[r] as Array).append(float(inner[r]))

## Which HUD slots this frame's bones cross: each bone's outline
## (Hands.screen_outline: the convex hull of its sentinel points, in height
## units) against each slot. The depth
## is the smaller side of the overlap's bounding box, in height units.
func _check_hud(hulls: Array[PackedVector2Array]) -> void:
	var crossed := {}
	for size: Vector2 in HUD_SIZES:
		for sc: float in HUD_SCALES:
			var f := HudLayout.frame(size, sc)
			for slot: String in HUD_SLOTS:
				var area: Rect2 = f[slot]
				var poly := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
				for hull in hulls:
					var px := PackedVector2Array()
					for q in hull:
						px.append(Vector2(size.x * 0.5 + q.x * size.y, q.y * size.y))
					for o: PackedVector2Array in Geometry2D.intersect_polygons(px, poly):
						var ob := Rect2(o[0], Vector2.ZERO)
						for q in o:
							ob = ob.expand(q)
						var depth := minf(ob.size.x, ob.size.y) / size.y
						var key := "%s at %dx%d x%.1f" % [slot, int(size.x), int(size.y), sc]
						crossed[key] = maxf(float(crossed.get(key, 0.0)), depth)
	for key: String in crossed:
		var e: Dictionary = _hits.get(key, {"frames": 0, "clips": {}, "depth": 0.0})
		e.frames = int(e.frames) + 1
		e.clips[_label] = int(e.clips.get(_label, 0)) + 1
		e.depth = maxf(float(e.depth), float(crossed[key]))
		_hits[key] = e

func _report() -> void:
	if _hud:
		print("HUD: frames measured %d" % _frames)
		var keys := _hits.keys()
		keys.sort()
		for key: String in keys:
			var e: Dictionary = _hits[key]
			print("HUD_CROSS %s: %d frames, deepest %.3f H, clips %s" % [key, int(e.frames), float(e.depth), JSON.stringify(e.clips)])
		if keys.is_empty():
			print("HUD_CROSS none")
	print("row (from the top)   nearest to the centre line: closest | 1st percentile | 10th percentile (height units)")
	for r in ROWS:
		var row: Array = _inner[r]
		row.sort()
		var n := row.size()
		if n > 0:
			print("ROW %.2f..%.2f   %.3f | %.3f | %.3f" % [0.5 + 0.02 * r, 0.52 + 0.02 * r, float(row[0]), float(row[int(n * 0.01)]), float(row[int(n * 0.10)])])
	print("column (height units from the centre)   highest | 99th percentile | 90th percentile (from the top)   frames")
	for b in BINS:
		var col: Array = _tops[b]
		col.sort()
		var n := col.size()
		if n == 0:
			print("COL %+.2f..%+.2f   clear" % [-1.0 + BIN * b, -1.0 + BIN * (b + 1)])
			continue
		print("COL %+.2f..%+.2f   %.3f | %.3f | %.3f   %d" % [-1.0 + BIN * b, -1.0 + BIN * (b + 1), float(col[0]), float(col[int(n * 0.01)]), float(col[int(n * 0.10)]), n])
