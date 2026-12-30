## Scripted captures of the first-person hands, one short scenario per run,
## for looking at their motion and comparing two builds side by side
## (tools/capture/hands-motion.sh runs it under Xvfb with Movie Maker;
## tools/capture/hands-side-by-side.sh joins two sets).
##
##   godot --path <project> --fixed-fps 30 --write-movie x.avi \
##       --script <this file> -- --scenario=run --out=/abs/dir
##   ... -- --list            # print the scenario names and quit
##
## A scenario is a small night scene built here (a truck-roof-sized deck that
## rides over a road at 22 m/s, as a truck does, under the game's own sky and
## light, src/look), the real Player with the real PlayerCamera, Abilities and
## Hands, and the real input actions pressed by this script on counted physics
## ticks. Nothing waits on a clock and nothing is random. Where an event cannot
## happen honestly without a level (Truck Call, coins), the script emits the
## signal the hands listen to and says so in the picture's label and in the
## trace's notes.
##
## Writes <out>/<scenario>.json: lead_frames (drawn frames before the scenario
## begins, for cutting the movie), notes, events, and one entry per drawn frame:
## the player's state, the hands' clip and layers, and where each wrist is on
## the screen (x across from the centre line, y down from the top, in units of
## the view's height, as Hands.screen_outline measures).
##
## It uses only what the first version of the hands already had (current_clip,
## layers, history, skeleton), so the same file records an older checkout too.
extends SceneTree

const SCENARIOS := ["run_jog", "run", "run_sprint", "start_stop", "takeoff", "long_leap", "double_jump", "landing", "slide",
	"wall_kick", "wall_kick_left", "ledge",
	"power_air_dash", "power_slow_motion", "power_spring_heels", "power_jet_burst", "power_grapple", "power_airbag", "power_stomp",
	"power_pulse_launcher", "power_truck_call", "power_nitro", "power_shield", "power_coin_magnet", "power_freeze",
	"thrown", "death", "coins", "pickup"]
## Asked for, not made: crossing a finish gate needs a level (see the full bot run instead).
const SKIPPED := {"finish": "needs a level's finish gate; see the recorded bot run of a level"}
const RIDE := 22.0                   # m/s the decks ride over the road, along -Z
const DECK_WIDTH := 2.6
const SECOND := 120                  # physics ticks
const JOG_STICK := 0.52              # a stick this far forward runs at 5 m/s on the shipped preset

## A deck held at the ride's velocity (tests/lab.gd's sled, with a look).
class Deck extends RigidBody3D:
	var held := Vector3.ZERO
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		state.linear_velocity = held
		state.angular_velocity = Vector3.ZERO

var scenario := ""
var out := ""
var fps := 30                        # what the movie is written at (told by the shell script)
var world: Node3D
var player: Player
var camera: PlayerCamera
var hands: Node3D
var ab: Abilities
var collect: Collectibles = null
var label: Label
var ride := Vector3(0.0, 0.0, -RIDE)
var notes: Array = []
var events: Array = []
var trace: Array = []
var drawn := 0                       # frames drawn since the program started
var lead := -1                       # drawn frames before the scenario began
var hold_flow := -1                  # >= 0: the Flow level held every tick (scripted)
var _materials := {}

func _initialize() -> void:
	# Headless (a dry run of the script, no picture) draws nothing: trace on the frame instead.
	if DisplayServer.get_name() == "headless":
		process_frame.connect(_on_draw)
	else:
		RenderingServer.frame_pre_draw.connect(_on_draw)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scenario="):
			scenario = a.substr(11)
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--fps="):
			fps = int(a.substr(6))
		elif a.begins_with("--ride="):
			ride = Vector3(0.0, 0.0, -float(a.substr(7)))
		elif a == "--list":
			print("HANDS_SCENARIOS " + " ".join(PackedStringArray(SCENARIOS)))
			quit(0)
			return
	if not scenario in SCENARIOS or out == "":
		push_error("give --scenario=<one of %s> and --out=<folder>" % [", ".join(PackedStringArray(SCENARIOS))])
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	GameSettings.path = "user://hands_motion_capture.cfg"      # never a person's own settings
	Tuning.pin(Tuning.of(Tuning.DEFAULT))
	Controls.install()
	await process_frame
	world = Node3D.new()
	world.name = "World"
	root.add_child(world)
	Look.install(world, "", "", true)
	_road()
	camera = PlayerCamera.new()
	world.add_child(camera)
	camera.make_current()
	ab = Abilities.new()
	world.add_child(ab)
	hands = Hands.install(camera, ab)
	ab.used.connect(func(slot: String, id: String) -> void: _event("used", "%s:%s" % [slot, id]))
	ab.refused.connect(func(slot: String, id: String, why: String) -> void: _event("refused", "%s:%s:%s" % [slot, id, why]))
	ab.pickup_taken.connect(func(kind: String) -> void: _event("pickup_taken", kind))
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	label = Label.new()
	label.position = Vector2(12, 8)
	label.size = Vector2(1256, 20)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 4)
	layer.add_child(label)
	physics_frame.connect(_on_tick)
	await call("_s_" + scenario)
	await _ticks(2)
	_release_all()
	var f := FileAccess.open(out.path_join(scenario + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"scenario": scenario, "scripted": true, "lead_frames": maxi(lead, 0), "frames": trace.size(),
		"fps": fps, "ride_m_s": -ride.z, "notes": notes, "events": events,
		"history": hands.get("history") if "history" in hands else [], "trace": trace}))
	f.close()
	print("HANDS_MOTION %s frames=%d lead=%d" % [scenario, trace.size(), lead])
	Engine.time_scale = 1.0
	quit(0)

# --- The scene ------------------------------------------------------------------------

func _mat(colour: Color, glow := 0.0, rough := 0.75) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [colour, glow, rough]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = rough
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = colour
			m.emission_energy_multiplier = glow
		_materials[key] = m
	return _materials[key]

func _mesh(parent: Node3D, at: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = m
	parent.add_child(mi)
	mi.position = at

## The road under the ride: deadly, as in the game, with lane dashes and
## sodium lamps so the speed over it shows.
func _road() -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.DEADLY
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(60.0, 1.0, 3000.0)
	cs.shape = shape
	b.add_child(cs)
	world.add_child(b)
	b.global_position = Vector3(0.0, -0.5, -1200.0)
	_mesh(b, Vector3.ZERO, shape.size, _mat(Color(0.07, 0.075, 0.09), 0.0, 0.9))
	var dash := BoxMesh.new()
	dash.size = Vector3(0.16, 0.02, 3.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dash
	var lanes := [-8.75, -5.25, -1.75, 1.75, 5.25, 8.75]
	mm.instance_count = lanes.size() * 300
	var i := 0
	for x: float in lanes:
		for k in 300:
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(x, 0.51, 1500.0 - 9.0 * float(k))))
			i += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat(Color(0.85, 0.85, 0.8), 0.25)
	b.add_child(mmi)
	mmi.position = Vector3(0.0, 0.0, 0.0)
	# Lamps: kept outside `world`, which the game's light pool governs.
	var lamps := Node3D.new()
	lamps.name = "Lamps"
	root.add_child(lamps)
	for k in 60:
		var side := -1.0 if k % 2 == 0 else 1.0
		var z := 60.0 - 45.0 * float(k)
		_mesh(lamps, Vector3(side * 13.0, 5.5, z), Vector3(0.25, 11.0, 0.25), _mat(Color(0.2, 0.2, 0.22)))
		_mesh(lamps, Vector3(side * 11.5, 11.0, z), Vector3(3.2, 0.25, 0.5), _mat(Color(1.0, 0.62, 0.25), 6.0))
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.62, 0.25)
		l.light_energy = 5.0
		l.omni_range = 34.0
		l.shadow_enabled = false
		lamps.add_child(l)
		l.position = Vector3(side * 10.5, 10.5, z)

## A truck-sized deck riding at the ride's speed: its roof top at `top_y`, from
## z_rear down to z_front (it runs toward -Z), centred on x.
func _deck(z_rear: float, z_front: float, top_y: float, x := 0.0, width := DECK_WIDTH) -> Deck:
	var length := z_rear - z_front
	var height := maxf(top_y - 0.9, 0.5)
	var d := Deck.new()
	d.mass = 6000.0
	d.gravity_scale = 0.0
	d.held = ride
	d.linear_velocity = ride
	d.can_sleep = false
	d.collision_layer = Layers.VEHICLES
	d.collision_mask = Layers.PLAYER
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	d.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, length)
	cs.shape = box
	d.add_child(cs)
	world.add_child(d)
	d.global_position = Vector3(x, top_y - height * 0.5, (z_rear + z_front) * 0.5)
	_mesh(d, Vector3.ZERO, box.size, _mat(Color(0.56, 0.58, 0.63)))
	# Panel seams across the roof, edge rails, and the orange marks at both ends.
	var seams := int(length / 2.4)
	for k in range(1, seams):
		_mesh(d, Vector3(0.0, height * 0.5 + 0.004, -length * 0.5 + 2.4 * float(k)), Vector3(width, 0.008, 0.07), _mat(Color(0.2, 0.21, 0.24)))
	for side: float in [-1.0, 1.0]:
		_mesh(d, Vector3(side * (width * 0.5 - 0.04), height * 0.5 + 0.02, 0.0), Vector3(0.08, 0.04, length), _mat(Color(0.25, 0.9, 1.0), 1.2))
	for end: float in [-1.0, 1.0]:
		_mesh(d, Vector3(0.0, height * 0.5 + 0.006, end * (length * 0.5 - 0.15)), Vector3(width, 0.012, 0.3), _mat(Color(1.0, 0.5, 0.12), 1.5))
	return d

## A solid block that is part of a deck: `top` is the centre of its top face in
## world terms at the moment it is added.
func _block(deck: Deck, top: Vector3, size: Vector3, colour: Color) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	deck.add_child(cs)
	cs.position = deck.to_local(top - Vector3(0.0, size.y * 0.5, 0.0))
	_mesh(deck, cs.position, size, _mat(colour))
	var ribs := int(size.z / 1.2)
	for k in range(1, ribs):       # ribs, so a face shows its speed past the eye
		_mesh(deck, cs.position + Vector3(0.0, 0.0, -size.z * 0.5 + 1.2 * float(k)), Vector3(size.x + 0.04, size.y + 0.02, 0.08), _mat(colour.darkened(0.45)))

## A solid of its own riding with the decks (a wall beside one): `top` is the
## centre of its top face.
func _solid(top: Vector3, size: Vector3, colour: Color) -> Deck:
	var d := Deck.new()
	d.mass = 6000.0
	d.gravity_scale = 0.0
	d.held = ride
	d.linear_velocity = ride
	d.can_sleep = false
	d.collision_layer = Layers.VEHICLES
	d.collision_mask = Layers.PLAYER
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	d.add_child(cs)
	world.add_child(d)
	d.global_position = top - Vector3(0.0, size.y * 0.5, 0.0)
	_mesh(d, Vector3.ZERO, size, _mat(colour))
	for k in range(1, int(size.z / 1.2)):       # ribs, so the face shows its speed past the eye
		_mesh(d, Vector3(0.0, 0.0, -size.z * 0.5 + 1.2 * float(k)), Vector3(size.x + 0.04, size.y + 0.02, 0.08), _mat(colour.darkened(0.45)))
	return d

func _spawn(feet: Vector3) -> void:
	_release_all()
	player = Player.new()
	world.add_child(player)
	player.global_position = feet
	player.linear_velocity = ride
	camera.attach(player, 0.0)
	ab.bind(player)
	player.jumped.connect(func(how: String) -> void: _event("jumped", how))
	player.landed.connect(func(fs: float, _s: Object) -> void: _event("landed", snappedf(fs, 0.01)))
	player.slide_started.connect(func(_b: float) -> void: _event("slide_started", ""))
	player.ledge_assisted.connect(func(h: float) -> void: _event("ledge_assisted", snappedf(h, 0.01)))
	player.thrown.connect(func(_by: Object, sp: float) -> void: _event("thrown", snappedf(sp, 0.01)))
	player.saved.connect(func(why: String) -> void: _event("saved", why))
	player.died.connect(func(why: String) -> void: _event("died", why))
	await _ticks(30)

# --- Stepping, input, the trace ------------------------------------------------------------

func _on_tick() -> void:
	if player == null or not is_instance_valid(player):
		return
	if hold_flow >= 0 and player.alive:
		player.flow = hold_flow
	if collect != null:
		collect.tick(player, ab, 1.0 / 120.0)

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame

func _until(cond: Callable, limit: int) -> int:
	var n := 0
	while not cond.call() and n < limit:
		await physics_frame
		n += 1
	return n

func _tap(action: String, held := 2) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await _ticks(held)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)

func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "slide"]:
		Input.action_release(a)

func _event(kind: String, detail: Variant) -> void:
	events.append({"frame": maxi(drawn - maxi(lead, 0), 0), "tick": Engine.get_physics_frames(), "kind": kind, "detail": detail})

## The scenario begins here: frames drawn from now on are its picture and trace.
func _begin(what: String) -> void:
	lead = drawn
	events.clear()
	label.text = "%s   |   %s   |   scripted capture (lab scene, real player and input)" % [scenario, what]

func _note(text: String) -> void:
	notes.append(text)
	label.text += "   |   " + text

func _on_draw() -> void:
	drawn += 1
	if lead < 0 or player == null or not is_instance_valid(player) or hands == null:
		return
	var e := {"frame": trace.size(), "t": float(Engine.get_physics_frames()) / 120.0, "on_ground": player.on_ground, "sliding": player.sliding,
		"alive": player.alive, "surface_speed": snappedf(player.surface_speed, 0.001), "flow": player.flow,
		"air_time": snappedf(player.air_time, 0.001), "vy": snappedf(player.linear_velocity.y, 0.001), "fov": snappedf(camera.fov, 0.01),
		"clip": String(hands.call("current_clip")) if hands.has_method("current_clip") else "",
		"layers": hands.call("layers") if hands.has_method("layers") else []}
	if "sustained" in hands:
		e["sustained"] = String(hands.get("sustained"))
	if "stride" in player:
		var stride: Variant = player.get("stride")
		if stride is Object and "phase" in (stride as Object):
			e["stride_phase"] = snappedf(float((stride as Object).get("phase")), 0.0001)
	var skeleton := hands.get("skeleton") as Skeleton3D
	if skeleton != null and hands.is_visible_in_tree():
		var t := tan(deg_to_rad(camera.fov * 0.5))
		var to_cam := camera.global_transform.affine_inverse() * skeleton.global_transform
		for side: String in ["l", "r"]:
			var bone := skeleton.find_bone("hand_" + side)
			if bone < 0:
				continue
			var p := to_cam * skeleton.get_bone_global_pose(bone).origin
			var depth := maxf(-p.z, 0.001)
			e["wrist_" + side] = [snappedf(p.x / (depth * t) * 0.5, 0.0001), snappedf((1.0 - p.y / (depth * t)) * 0.5, 0.0001), snappedf(-p.z, 0.0001)]
	trace.append(e)

## Hold forward for `ticks`.
func _run(ticks: int, stick := 1.0) -> void:
	Input.action_press("move_forward", stick)
	await _ticks(ticks)

func _land(limit := 6 * SECOND) -> void:
	await _ticks(4)
	await _until(func() -> bool: return player.on_ground or not player.alive, limit)

## Airborne and at the top of the jump.
func _apex() -> void:
	await _until(func() -> bool: return not player.on_ground, SECOND / 2)
	await _until(func() -> bool: return player.linear_velocity.y < 1.5 or player.on_ground, 2 * SECOND)

## One long deck, the runner near its rear.
func _one_deck(length := 140.0, top := 4.0, width := DECK_WIDTH) -> Deck:
	var d := _deck(10.0, 10.0 - length, top, 0.0, width)
	await _spawn(Vector3(0.0, top, 6.0))
	return d

# --- Scenarios --------------------------------------------------------------------------------

## `stick`: how far forward the stick is held (1 is a key). The tuning stays
## the shipped preset's, so a part-way stick is a jog on it, not a slower run.
func _steady(seconds: float, what: String, stick := 1.0, flow := -1) -> void:
	await _one_deck(170.0)
	hold_flow = flow
	await _run(SECOND, stick)
	_begin(what)
	if stick < 1.0:
		_note("the stick held %d %% forward by the script" % roundi(stick * 100.0))
	if flow >= 0:
		_note("Flow held at %d by the script" % flow)
	await _run(int(seconds * SECOND), stick)

func _s_run_jog() -> void:
	await _steady(4.0, "a jog, about 5 m/s on the roof", JOG_STICK)

func _s_run() -> void:
	await _steady(3.5, "running, 12.5 m/s on the roof")

func _s_run_sprint() -> void:
	await _steady(3.5, "flat out, 16.5 m/s on the roof", 1.0, Player.FLOW_MAX)

func _s_start_stop() -> void:
	await _one_deck()
	_begin("stand 1 s, run 2 s, stop")
	await _ticks(SECOND)
	await _run(2 * SECOND)
	_release_all()
	await _ticks(int(1.5 * SECOND))

func _s_takeoff() -> void:
	await _one_deck()
	await _run(SECOND / 2)
	_begin("run, one jump, land, run on")
	await _run(int(0.8 * SECOND))
	await _tap("jump")
	await _land()
	await _run(SECOND)

func _s_long_leap() -> void:
	_deck(10.0, -40.0, 5.0)
	_deck(-49.0, -160.0, 2.5)
	await _spawn(Vector3(0.0, 5.0, 6.0))
	var first := _first_deck()
	await _run(1)
	await _until(func() -> bool: return player.global_position.z - first.global_position.z < -25.0 + 11.0, 4 * SECOND)
	_begin("a long leap: 9 m across to a roof 2.5 m lower")
	await _until(func() -> bool: return player.global_position.z - first.global_position.z < -25.0 + 0.5, 4 * SECOND)
	await _tap("jump")
	await _land()
	await _run(SECOND)

func _first_deck() -> Deck:
	for c in world.get_children():
		if c is Deck:
			return c as Deck
	return null

func _s_double_jump() -> void:
	await _one_deck()
	await _run(SECOND / 2)
	_begin("run, jump, second jump at the top, land")
	await _run(int(0.7 * SECOND))
	await _tap("jump")
	await _apex()
	await _tap("jump")
	await _land()
	await _run(SECOND)

func _s_landing() -> void:
	_deck(10.0, -30.0, 7.0)
	_deck(-30.5, -160.0, 2.0)
	await _spawn(Vector3(0.0, 7.0, 6.0))
	var first := _first_deck()
	await _run(1)
	await _until(func() -> bool: return player.global_position.z - first.global_position.z < -20.0 + 9.0, 4 * SECOND)
	_begin("running off a roof onto one 5 m lower: a hard landing")
	await _until(func() -> bool: return not player.on_ground, 3 * SECOND)
	await _land()
	await _run(int(1.2 * SECOND))

func _s_slide() -> void:
	await _one_deck()
	await _run(SECOND / 2)
	_begin("run, slide for 1.2 s, run on")
	await _run(int(0.8 * SECOND))
	Input.action_press("slide")
	await _ticks(int(1.2 * SECOND))
	Input.action_release("slide")
	await _run(SECOND)

func _wall(side: float) -> void:
	_deck(10.0, -150.0, 4.0, -side * 3.5, 12.0)
	_solid(Vector3(side * 4.25, 12.0, -70.0), Vector3(3.5, 12.0, 170.0), Color(0.3, 0.34, 0.42))
	await _spawn(Vector3(side * (2.5 - Player.RADIUS - 0.03), 4.0, 6.0))
	await _run(SECOND / 2)
	_begin("a wall on the %s: run, jump, kick off it, land" % ("right" if side > 0.0 else "left"))
	await _run(int(0.6 * SECOND))
	await _tap("jump")
	await _ticks(12)
	await _tap("jump")
	await _land()
	await _run(int(0.8 * SECOND))

func _s_wall_kick() -> void:
	await _wall(1.0)

func _s_wall_kick_left() -> void:
	await _wall(-1.0)

func _s_ledge() -> void:
	var deck := _deck(10.0, -150.0, 4.0)
	_block(deck, Vector3(0.0, 4.5, -85.0), Vector3(DECK_WIDTH, 0.5, 130.0), Color(0.42, 0.3, 0.24))
	await _spawn(Vector3(0.0, 4.0, 6.0))
	await _run(1)
	await _until(func() -> bool: return player.global_position.z - deck.global_position.z < 70.0 - 20.0 + 9.0, 4 * SECOND)
	_begin("running into a 0.5 m ledge: caught and lifted over")
	await _until(func() -> bool: return events.any(func(e: Dictionary) -> bool: return e.kind == "ledge_assisted"), 3 * SECOND)
	await _run(int(1.2 * SECOND))

func _s_power_air_dash() -> void:
	ab.equip("air_dash", "")
	await _one_deck()
	await _run(SECOND / 2)
	_begin("Air Dash: jump, Shift in the air")
	await _run(int(0.6 * SECOND))
	await _tap("jump")
	await _ticks(14)
	await _tap("ability")
	await _land()
	await _run(int(0.8 * SECOND))

func _s_power_slow_motion() -> void:
	ab.equip("", "slow_motion")
	await _one_deck()
	await _run(SECOND / 2)
	_begin("Slow Motion: the tool pressed while running (the world then runs at 0.45)")
	await _run(int(0.8 * SECOND))
	await _tap("tool")
	await _run(int(1.2 * SECOND))

func _s_power_spring_heels() -> void:
	ab.equip("spring_heels", "")
	await _one_deck()
	await _run(SECOND / 2)
	_begin("Spring Heels: Shift on the roof")
	await _run(int(0.8 * SECOND))
	await _tap("ability")
	await _land()
	await _run(int(0.8 * SECOND))

func _s_power_jet_burst() -> void:
	ab.equip("jet_burst", "")
	await _one_deck(220.0)
	await _run(SECOND / 2)
	_begin("Jet Burst: jump, Shift at the top")
	await _run(int(0.6 * SECOND))
	await _tap("jump")
	await _apex()
	await _tap("ability")
	await _land()
	await _run(int(0.8 * SECOND))

func _s_power_grapple() -> void:
	ab.equip("grapple", "")
	_deck(10.0, -40.0, 4.0)
	_deck(-56.0, -200.0, 4.0)
	await _spawn(Vector3(0.0, 4.0, 6.0))
	var first := _first_deck()
	await _run(1)
	await _until(func() -> bool: return player.global_position.z - first.global_position.z < -25.0 + 16.0, 4 * SECOND)
	_begin("Grapple: Shift looking at the roof beyond a 16 m gap")
	_note("the look (4 degrees down, onto the far roof) is set by the script")
	await _until(func() -> bool: return player.global_position.z - first.global_position.z < -25.0 + 6.0, 4 * SECOND)
	camera.pitch = -0.07
	player.pitch = -0.07
	await _ticks(6)
	await _tap("ability")
	await _ticks(SECOND / 4)
	camera.pitch = 0.0
	player.pitch = 0.0
	await _land()
	await _run(int(0.8 * SECOND))

func _s_power_airbag() -> void:
	ab.equip("", "airbag")
	await _one_deck()
	await _run(SECOND / 2)
	_begin("Airbag: a deadly touch bounces the runner")
	_note("the deadly touch is scripted (Player.die, as a hazard calls it)")
	await _run(int(0.8 * SECOND))
	player.die("hazard")
	await _land()
	await _run(int(0.8 * SECOND))

func _s_power_stomp() -> void:
	ab.equip("", "stomp")
	await _one_deck()
	await _run(SECOND / 2)
	_begin("Stomp: jump, the tool at the top, the landing bounces")
	await _run(int(0.6 * SECOND))
	await _tap("jump")
	await _apex()
	await _tap("tool")
	await _land()
	await _land()
	await _run(int(0.8 * SECOND))

func _s_power_pulse_launcher() -> void:
	ab.equip("", "pulse_launcher")
	await _one_deck()
	await _run(SECOND / 2)
	_begin("Pulse Launcher: two shots while running")
	await _run(int(0.8 * SECOND))
	await _tap("fire")
	await _run(int(0.9 * SECOND))
	await _tap("fire")
	await _run(int(0.9 * SECOND))

func _s_power_truck_call() -> void:
	ab.equip("", "truck_call")
	await _one_deck()
	await _run(SECOND / 2)
	_begin("Truck Call")
	_note("EMITTED: Truck Call needs a level's road and traffic, so Abilities.used(tool, truck_call) is emitted by the script")
	await _run(int(0.8 * SECOND))
	ab.used.emit("tool", "truck_call")
	await _run(int(1.2 * SECOND))

func _pickup_use(kind: String, title: String) -> void:
	ab.equip("", "")
	await _one_deck(200.0)
	ab.pickup = kind
	await _run(SECOND / 2)
	_begin("%s: Q while running" % title)
	_note("the pickup slot was filled by the script")
	await _run(int(0.8 * SECOND))
	await _tap("use_pickup")
	await _run(int(1.3 * SECOND))

func _s_power_nitro() -> void:
	await _pickup_use("nitro", "Nitro")

func _s_power_shield() -> void:
	await _pickup_use("shield", "Shield")

func _s_power_coin_magnet() -> void:
	await _pickup_use("coin_magnet", "Coin Magnet")

func _s_power_freeze() -> void:
	await _pickup_use("freeze", "Freeze")

func _s_thrown() -> void:
	await _one_deck(140.0, 4.0, 9.0)
	await _run(SECOND / 2)
	_begin("thrown while running")
	_note("the throw is scripted (Player.throw, as a hazard calls it)")
	await _run(int(0.8 * SECOND))
	player.throw(Vector3(4.0, 5.0, 0.0), null)
	await _land()
	await _run(int(0.8 * SECOND))

func _s_death() -> void:
	_deck(10.0, -18.0, 4.0)
	await _spawn(Vector3(0.0, 4.0, 6.0))
	var first := _first_deck()
	await _run(1)
	await _until(func() -> bool: return player.global_position.z - first.global_position.z < -14.0 + 9.0, 4 * SECOND)
	_begin("running off the last roof onto the road: death")
	await _until(func() -> bool: return not player.alive, 4 * SECOND)
	_release_all()
	await _ticks(int(1.5 * SECOND))

func _s_coins() -> void:
	await _one_deck()
	await _run(SECOND / 2)
	_begin("three coins within a second")
	_note("EMITTED: coins are a level's, so the ability system's coin.take event is emitted three times by the script")
	await _run(int(0.6 * SECOND))
	for i in 3:
		ab.sound.emit("coin.take")
		_event("coin.take", i)
		await _run(20)
	await _run(int(1.2 * SECOND))

func _s_pickup() -> void:
	ab.equip("", "")
	var deck: Deck = await _one_deck()
	collect = Collectibles.new()
	world.add_child(collect)
	# One metre above the roof, 20 m ahead of the runner, riding with the deck.
	var place := func() -> Vector3: return Vector3(deck.global_position.x, 5.0, deck.global_position.z + 46.0)
	collect.add_pickup("nitro_1", "nitro", place.call(), place)
	collect.restart(true)
	await _run(SECOND / 4)
	_begin("running through a pickup (Nitro) on the roof")
	await _until(func() -> bool: return ab.pickup != "", 4 * SECOND)
	await _run(int(1.2 * SECOND))
