## Builds a level behind the loading screen (LoadingScreen) so the screen is up
## from the first frame drawn after START and its indicator keeps moving.
##
## Where the time goes (measured with TA_LOAD_TIMES=1 on a machine with no
## graphics card, software renderer): making the Game (~0.3 s the first time),
## the plan's restart formations (0.7 to 3.3 s a level), the scenery's
## placement (0.2 to 1.3 s), and on a first start with no shader cache the
## first frame that draws the level (about 23 s there, nearly all of it
## compiling the materials' pipelines).
##
## So: 1. the build runs as steps (Game.level_steps and the steps under it,
## see Steps), as many each frame as fit in BUDGET_USEC, with the 3D view off;
## 2. the level is then shown to the camera a few materials at a time
## (everything starts on render layer WARM_LAYER, which the camera does not
## draw), so each frame compiles only a few pipelines; 3. one more frame with
## everything drawn, then the screen goes and Game.finish_loading() lets the
## first input start the run. Until then Game.loading holds the world, the
## timer, the plan clock and the beat clock at zero.
##
## The number of steps and materials a frame takes is chosen from how long
## the last frame took; it never changes what is built.
class_name LevelLoader
extends RefCounted

const BUDGET_USEC := 15000             # build work per frame before the screen draws again
const WARM_LAYER := 1 << 19            # render layer 20: nothing in the game draws on it
const WARM_FAST_USEC := 50000          # a frame this short: show twice as many materials next frame
## The browser's starter pack covers this level on these difficulties
## (Extreme opens later). the browser build traces and tests it.
const START_LEVEL := "w1-01-clock-in"
const START_DIFFICULTIES := ["easy", "standard", "brutal"]

static var starter_pieces: Array = []

var tree: SceneTree
var screen: LoadingScreen
## The stage times of the last load: step name -> microseconds (summed), and
## the frames it took. Printed as a TA_LOAD line when TA_LOAD_TIMES is set.
var stages := {}
var frames := 0
var warm_frames := 0
var warm_groups := 0
var longest_frame_usec := 0
var warm_frame_usec: Array[int] = []    # each warm-up frame's time
var busy := false

var _token := 0
var _began := 0
var _last_frame := 0
var _label := ""
var _mounted := {}

func _init(p_tree: SceneTree, p_screen: LoadingScreen) -> void:
	tree = p_tree
	screen = p_screen

## Put the loading screen up now. Returns a token; a later begin() or cancel()
## makes the earlier load stop at its next frame.
func begin(code: String, title: String, line: String) -> int:
	_token += 1
	busy = true
	stages = {}
	frames = 0
	warm_frames = 0
	warm_groups = 0
	longest_frame_usec = 0
	warm_frame_usec.clear()
	_label = "%s %s" % [code, title]
	_began = Time.get_ticks_usec()
	_last_frame = _began
	screen.open(code, title, line)
	return _token

## The browser animates its own overlay while the WebGL driver is busy.
## The title and progress cross the bridge as values, never as code.
func _web_status(phase: String, message := "", done := 0, total := 0) -> void:
	if OS.has_feature("web_road"):
		JavaScriptBridge.get_interface("window").trafficLevel(phase, screen.code.text, screen.title.text, message, done, total)

func cancel() -> void:
	_web_status("")
	_token += 1
	busy = false
	if is_instance_valid(screen):
		screen.visible = false
	_view_3d(true)

func live(token: int) -> bool:
	return token == _token

## Use the opening broadcast to fill the usual scenery mesh cache. A
## skip hands uncached pieces back to the regular build immediately.
func prepare_start(token: int, broadcast: Broadcast) -> void:
	while live(token) and broadcast.visible:
		if not _mounted.has("start"):
			if _progress("start") != 100:
				await tree.process_frame
				continue
			if not WebLevel.mount_pack("start"):
				return
			_mounted["start"] = true
		var began := Time.get_ticks_usec()
		while not starter_pieces.is_empty():
			var piece: Array = starter_pieces.pop_back()
			DressKit.merged(DressKit.piece(piece[0], piece[1]))
			if Time.get_ticks_usec() - began >= BUDGET_USEC:
				break
		if starter_pieces.is_empty():
			return
		await tree.process_frame

## Godot reads the menus and intro from the boot pack. The browser
## copies the other packs to its temporary filesystem as they arrive:
## "start" holds what 1-1 Clock In needs on the difficulties a first play
## offers (the browser build), "road" the rest of the shared and World 1
## files and "desert" World 2's. Every other level needs start and road.
func await_road(token: int, desert := false, level := "", p_difficulty := "") -> bool:
	if not OS.has_feature("web_road"):
		return true
	var packs := ["start"]
	if level != START_LEVEL or p_difficulty not in START_DIFFICULTIES:
		packs.append("road")
	if desert:
		packs.append("desert")
	if not await _await_packs(token, packs):
		return false
	# A road that has already arrived costs nothing to open now.
	if not _mounted.has("road") and _progress("road") == 100:
		if not WebLevel.mount_pack("road"):
			_web_status("error", "Could not open the road download")
			return false
		_mounted["road"] = true
	_web_status("build", "Building the level")
	await drawn()
	return live(token)

static func _progress(pack: String) -> int:
	return int(JavaScriptBridge.eval("window.trafficPacks.%s ?? -1" % pack, true))

## Mount the packs in order as they arrive. Progress is weighed by size.
func _await_packs(token: int, packs: Array) -> bool:
	var sizes := {}
	var total := 0
	for pack: String in packs:
		if not _mounted.has(pack):
			JavaScriptBridge.eval("window.requestTrafficPack('%s')" % pack, true)
		sizes[pack] = maxi(1, int(JavaScriptBridge.eval("window.trafficPackSizes.%s ?? 1" % pack, true)))
		total += sizes[pack]
	var label := "Dry Run" if "desert" in packs else "road"
	var previous := -1
	while live(token):
		var done := 0.0
		var ready := true
		for pack: String in packs:
			var progress := 100 if _mounted.has(pack) else _progress(pack)
			if progress < 0:
				_web_status("error", "Download interrupted")
				return false
			if progress == 100 and ready and not _mounted.has(pack):
				_web_status("build", "Opening the " + label + " download")
				await drawn()
				if not live(token):
					return false
				if not WebLevel.mount_pack(pack):
					_web_status("error", "Could not open the " + label + " download")
					return false
				_mounted[pack] = true
			ready = ready and _mounted.has(pack)
			done += progress * sizes[pack]
		if ready:
			screen.status.text = "BUILDING THE LEVEL     ·     ESC  BACK"
			return true
		var percent := mini(99, int(done / total))
		if previous != percent:
			_web_status("download", "Downloading " + label, percent, 100)
			previous = percent
		await drawn()
	return false

## Wait until a frame has been drawn (with no display: one whole frame).
func drawn() -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await tree.process_frame
	frames += 1
	var now := Time.get_ticks_usec()
	longest_frame_usec = maxi(longest_frame_usec, now - _last_frame)
	_last_frame = now

## Time one piece of work under `name` (for the stage report).
func timed(name: String, work: Callable) -> Variant:
	var t := Time.get_ticks_usec()
	var out: Variant = work.call()
	stages[name] = int(stages.get(name, 0)) + Time.get_ticks_usec() - t
	return out

## Run `steps` a few per frame with the 3D view off. Returns false when the
## load was cancelled on the way.
func build(token: int, steps: Array) -> bool:
	_view_3d(false)
	var q := Steps.new(steps)
	while not q.is_done():
		var start := Time.get_ticks_usec()
		while not q.is_done():
			var name := q.peek()
			var t := Time.get_ticks_usec()
			q.next()
			stages[name] = int(stages.get(name, 0)) + Time.get_ticks_usec() - t
			if Time.get_ticks_usec() - start >= BUDGET_USEC:
				break
		await drawn()
		if not live(token):
			return false
	return true

## Show the built level to the camera a few materials at a time, behind the
## screen, so no single frame compiles them all. Returns false when cancelled.
func warm(token: int, game: Node) -> bool:
	var started := Time.get_ticks_usec()
	if OS.has_feature("web"):
		var ready := await _warm_web(token, game)
		stages["warm-up"] = Time.get_ticks_usec() - started
		return ready
	var groups := {}                   # material key -> [[GeometryInstance3D, its layers], ...]
	var order: Array[String] = []
	for n in game.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.layers & WARM_LAYER:
			continue
		var key := _key(g)
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		(groups[key] as Array).append([g, g.layers])
		g.layers = WARM_LAYER
	var cameras: Array = []
	for c in game.find_children("*", "Camera3D", true, false):
		cameras.append([c, (c as Camera3D).cull_mask])
		(c as Camera3D).cull_mask &= ~WARM_LAYER
	warm_groups = order.size()
	_view_3d(true)
	var per_frame := 1
	var i := 0
	var ok := true
	while true:
		var t := Time.get_ticks_usec()
		await drawn()
		warm_frames += 1
		warm_frame_usec.append(Time.get_ticks_usec() - t)
		if not live(token) or not is_instance_valid(game):
			ok = false
			break
		if i >= order.size():
			break
		per_frame = mini(per_frame * 2, 64) if Time.get_ticks_usec() - t < WARM_FAST_USEC else 1
		for k in per_frame:
			if i >= order.size():
				break
			for pair: Array in groups[order[i]]:
				if is_instance_valid(pair[0]):
					(pair[0] as GeometryInstance3D).layers = int(pair[1])
			i += 1
	# Whatever happened, every node gets its own layers back.
	for key in order:
		for pair: Array in groups[key]:
			if is_instance_valid(pair[0]):
				(pair[0] as GeometryInstance3D).layers = int(pair[1])
	for pair: Array in cameras:
		if is_instance_valid(pair[0]):
			(pair[0] as Camera3D).cull_mask = int(pair[1])
	stages["warm-up"] = int(stages.get("warm-up", 0)) + Time.get_ticks_usec() - started
	return ok

## WebGL links programs synchronously on the browser thread. Show just
## the sky and a small batch of material samples per frame. Turning on the
## whole level during this loop would draw the traffic and road each time.
func _warm_web(token: int, game: Node) -> bool:
	var camera := game.get_viewport().get_camera_3d()
	if camera == null:
		_view_3d(true)
		await drawn()
		return live(token) and is_instance_valid(game)
	var samples := _web_samples(game, camera)
	var mask := camera.cull_mask
	camera.cull_mask = WARM_LAYER
	var parts := samples.get_children()
	warm_groups = parts.size()
	_view_3d(true)
	var cursor := 0
	var count := 4
	var ok := true
	_web_status("graphics", "Preparing graphics", 0, warm_groups)
	await drawn()
	while cursor < parts.size():
		if not live(token) or not is_instance_valid(samples):
			ok = false
			break
		var started := Time.get_ticks_usec()
		var end := mini(cursor + count, parts.size())
		for i in range(cursor, end):
			(parts[i] as GeometryInstance3D).layers = WARM_LAYER
		await drawn()
		warm_frames += 1
		var elapsed := Time.get_ticks_usec() - started
		warm_frame_usec.append(elapsed)
		if not live(token) or not is_instance_valid(samples):
			ok = false
			break
		for i in range(cursor, end):
			(parts[i] as GeometryInstance3D).visible = false
		cursor = end
		_web_status("graphics", "Preparing graphics", cursor, warm_groups)
		# Use bigger batches once the browser has cached the programs.
		if elapsed < WARM_FAST_USEC:
			count = mini(count * 2, 12)
		else:
			count = maxi(count / 2, 2)
	if is_instance_valid(camera):
		camera.cull_mask = mask
	if is_instance_valid(samples):
		samples.free()
	if not ok:
		return false
	_web_status("start", "Starting the run", warm_groups, warm_groups)
	screen.status.text = "STARTING THE RUN"
	await drawn()
	return live(token) and is_instance_valid(game)

static func _web_samples(game: Node, camera: Camera3D) -> Node3D:
	var samples := Node3D.new()
	camera.add_child(samples)
	samples.position = Vector3(0, 0, -0.45)
	var sign := Label3D.new()
	sign.pixel_size = 0.00025
	sign.text = "A"
	samples.add_child(sign)
	var lit := Hazard.lamp_material(Hazard.LAMP_RED, true)
	# A crash or a new signal can create these after the initial scene.
	var impact := ShaderMaterial.new()
	impact.shader = preload("res://src/look/port_impact.gdshader")
	var pulse := LevelGapMarks.lamp(Hazard.LAMP_AMBER, 1.0, 1.0, 0.0)
	var variants := {}
	for material: Material in [lit, impact, pulse, Hazard.stripe_material()]:
		variants[_shader_of(material)] = material
	# Instancing selects a different vertex shader. Warm it separately so
	# the first view does not have to compile every roadside object at once.
	var instanced := {}
	var seen := {}
	for node in game.find_children("*", "GeometryInstance3D", true, false):
		var g := node as GeometryInstance3D
		var mesh: Mesh
		if g is MeshInstance3D:
			mesh = g.mesh
		elif g is MultiMeshInstance3D and g.multimesh != null:
			mesh = g.multimesh.mesh
		if mesh == null:
			continue
		var group := instanced if g is MultiMeshInstance3D else variants
		for i in mesh.get_surface_count():
			var mat := g.material_override
			if mat == null:
				mat = g.get_active_material(i) if g is MeshInstance3D else mesh.surface_get_material(i)
			if mat is BaseMaterial3D or mat is ShaderMaterial:
				if not seen.has(mat):
					seen[mat] = _shader_of(mat)
				group[seen[mat]] = mat
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.008
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = box
	batch.instance_count = 1
	batch.set_instance_transform(0, Transform3D.IDENTITY)
	for use_batch in [false, true]:
		var materials := instanced if use_batch else variants
		for material: Material in materials.values():
			var sample: GeometryInstance3D
			if use_batch:
				var multi := MultiMeshInstance3D.new()
				multi.multimesh = batch
				sample = multi
			else:
				var single := MeshInstance3D.new()
				single.mesh = box
				sample = single
			sample.material_override = material
			sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var index := samples.get_child_count()
			sample.position = Vector3(index % 12, floori(index / 12.0), 0) * 0.013
			samples.add_child(sample)
	return samples

## The level is on screen: the screen goes. Prints times on the web or when asked.
func finish() -> void:
	_web_status("")
	busy = false
	screen.visible = false
	_view_3d(true)
	if OS.has_feature("web") or OS.has_environment("TA_LOAD_TIMES"):
		var ms := {}
		for k: String in stages:
			ms[k] = snappedf(float(stages[k]) / 1000.0, 0.1)
		var camera := tree.root.get_camera_3d()
		print("TA_LOAD " + JSON.stringify({"what": "level", "level": _label,
			"camera_far": camera.far if camera != null else 0.0, "render_scale": tree.root.scaling_3d_scale,
			"total_ms": snappedf(float(Time.get_ticks_usec() - _began) / 1000.0, 0.1),
			"frames": frames, "warm_frames": warm_frames, "warm_groups": warm_groups,
			"longest_frame_ms": snappedf(float(longest_frame_usec) / 1000.0, 0.1), "stages_ms": ms,
			"warm_frame_ms": warm_frame_usec.map(func(u: int) -> int: return u / 1000)}))

func _view_3d(on: bool) -> void:
	if tree != null and tree.root != null:
		tree.root.disable_3d = not on

## What decides a pipeline, near enough: the kind of node and the shader of
## each surface (a shader material's shader, or a standard material's features).
## A rough key only changes how the warm-up is cut into frames.
static func _key(g: GeometryInstance3D) -> String:
	var parts: Array[String] = [g.get_class()]
	if g.material_override != null:
		parts.append(_shader_of(g.material_override))
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	if mesh != null and g.material_override == null:
		for s in mesh.get_surface_count():
			parts.append(_shader_of(mesh.surface_get_material(s)))
	return "|".join(parts)

static func _shader_of(m: Material) -> String:
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return "shader:%d" % (sh.get_instance_id() if sh != null else 0)
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return "std:%d%d%d%d%d%d%d%d%d%d%d" % [b.transparency, b.shading_mode, b.cull_mode, b.billboard_mode, int(b.albedo_texture != null),
			int(b.emission_enabled), int(b.normal_enabled), int(b.vertex_color_use_as_albedo), int(b.no_depth_test), int(b.texture_filter), int(b.uv1_triplanar)]
	return "-" if m == null else m.get_class()
