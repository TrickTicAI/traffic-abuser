## A gust band (LevelWind): sand streaming across the road, or along it for a
## tailwind, from `at` to `to` over its lanes. While it blows, a runner in the
## air inside it is pushed at `push` m/s² through the player's own
## PowerMotion.push (never a throw: steering stays the runner's); a runner on a
## roof is not. With a cycle its sand curtain rises `warn` seconds before each
## blow (the two lowest sand layers) and the band is clear in the calm.
##
## Looks: the `w2_gust_band` model by path (24 x 8 x 30 m, +x is the wind at
## rest; its `fx_sand_0..3` layers slide with the wind), or a plain sand-streak
## stand-in when the file is missing; a sand-coloured strip on the road so the
## band reads from 300 m; `w2_windsock` masts beside it (their socks point
## where it blows and droop in the calm); a `w2_dust_devil` standing off the
## upwind shoulder of a crosswind band. Nothing here can be touched.
extends Hazard

const SAND := Color(0.88, 0.66, 0.38)
const LAYERS := 4
const STREAKS := 9                 # per layer, stand-in
const STREAK_SPEED := 14.0         # m/s the stand-in's sand travels
const MODEL_SEG := 30.0            # the model's length along the road (z), across for a tailwind
const MODEL_WIDE := 24.0
const SOCK_HEIGHT := 6.0

var band: Dictionary = {}
var length := 30.0
var _wind := Vector3.RIGHT          # the wind in this node's frame
var _layers: Array = []             # per layer: [Node3D, ...]
var _streaks: Array = []            # stand-in streaks: [node, layer, axis offset, travel span, speed, start]
var _socks: Array[Node3D] = []
var _devil: Node3D = null
var _strip: MeshInstance3D = null
var _sand_mat: StandardMaterial3D

func _build() -> void:
	band = LevelWind.band(run.def, data)
	length = float(band.to) - float(band.from)
	var d: Vector2 = band.dir
	_wind = Vector3(d.y, 0.0, -d.x)
	for i in LAYERS:
		_layers.append([])
	_sand_mat = _sand(0.55)
	var art_ok := _place_art()
	if not art_ok:
		_stand_in()
	_ground_strip()
	_place_socks()
	if absf(d.y) > 0.5:
		_place_devil()

## The band's middle across the road and its width.
func _mid() -> float:
	return (float(band.lo) + float(band.hi)) * 0.5

func _width() -> float:
	return float(band.hi) - float(band.lo)

## The model, once per 30 m of band (stretched to fit); false when the file is missing.
func _place_art() -> bool:
	var first := model("w2_gust_band")
	if first == null:
		return false
	var forward := absf((band.dir as Vector2).x) > 0.5
	var n := maxi(1, roundi(length / (MODEL_WIDE if forward else MODEL_SEG)))
	var seg := length / float(n)
	for i in n:
		var art := first if i == 0 else model("w2_gust_band")
		art.name = "Band_%d" % i
		var yaw := 0.0
		var sc := Vector3.ONE
		if forward:
			yaw = deg_to_rad(90.0)            # its +x runs along the road (-z here)
			sc = Vector3(seg / MODEL_WIDE, 1.0, (_width() + 2.0) / MODEL_SEG)
		else:
			yaw = 0.0 if (band.dir as Vector2).y > 0.0 else PI
			sc = Vector3((_width() + 2.0) / MODEL_WIDE, 1.0, seg / MODEL_SEG)
		art.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(sc), Vector3(_mid(), 0.0, -seg * (float(i) + 0.5)))
		add_child(art)
		for k in LAYERS:
			var part := art.find_child("fx_sand_%d" % k, true, false) as Node3D
			if part != null:
				part.set_meta("rest", part.position)
				(_layers[k] as Array).append(part)
	return true

## The plain sand-streak stand-in: four layers of thin streaks drifting with the wind.
func _stand_in() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(data.id))
	var forward := absf((band.dir as Vector2).x) > 0.5
	var travel := length if forward else _width() + 4.0
	var spread := _width() if forward else length
	for k in LAYERS:
		for j in STREAKS:
			var streak := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(rng.randf_range(3.0, 6.0), 0.1 + 0.05 * float(k), 0.3)
			streak.mesh = mesh
			streak.material_override = _sand_mat
			streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var holder := Node3D.new()
			holder.name = "Sand_%d_%d" % [k, j]
			add_child(holder)
			holder.add_child(streak)
			# The streak's long side along the wind.
			holder.basis = Basis(Vector3.UP, atan2(-_wind.z, _wind.x))
			var y := 0.4 + 1.8 * float(k) + rng.randf_range(0.0, 1.2)
			var across := rng.randf_range(0.0, spread)
			var start := Vector3(_mid() - travel * 0.5, y, -across) if not forward else Vector3(float(band.lo) + across, y, 0.0)
			holder.position = start
			_streaks.append([holder, k, start, travel, STREAK_SPEED * rng.randf_range(0.8, 1.2), rng.randf_range(0.0, travel)])
			(_layers[k] as Array).append(holder)

## A sand-coloured strip on the road over the band: what reads from far off.
func _ground_strip() -> void:
	_strip = MeshInstance3D.new()
	_strip.name = "SandStrip"
	var plane := PlaneMesh.new()
	plane.size = Vector2(_width(), length)
	_strip.mesh = plane
	_strip.material_override = _sand(0.32)
	_strip.position = Vector3(_mid(), 0.03, -length * 0.5)
	_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_strip)

## Windsocks: on the upwind shoulder at both ends of a crosswind band, and a
## row along the left rim of a tailwind.
func _place_socks() -> void:
	var forward := absf((band.dir as Vector2).x) > 0.5
	var spots: Array[Vector3] = []
	if forward:
		var x := -(run.side_edge(float(data.at), -1.0, 4.0) + 1.5)
		var n := maxi(2, roundi(length / 10.0) + 1)
		for i in n:
			spots.append(Vector3(x, 0.0, -length * float(i) / float(n - 1)))
	else:
		var upwind := -signf((band.dir as Vector2).y)
		var x := upwind * (run.side_edge(float(data.at), upwind, 4.0) + 1.5)
		spots.append(Vector3(x, 0.0, 0.0))
		spots.append(Vector3(x, 0.0, -length))
	for i in spots.size():
		var sock := model("w2_windsock")
		if sock == null:
			sock = _stand_in_sock()
		sock.name = "Windsock_%d" % i
		sock.position = spots[i]
		add_child(sock)
		_socks.append(sock)

func _stand_in_sock() -> Node3D:
	var holder := Node3D.new()
	box(holder, Vector3(0.12, SOCK_HEIGHT, 0.12), Vector3(0.0, SOCK_HEIGHT * 0.5, 0.0), flat_material(GREY))
	var sock := Node3D.new()
	sock.name = "sock"
	sock.position = Vector3(0.0, SOCK_HEIGHT, 0.0)
	holder.add_child(sock)
	for i in 4:
		var ring := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.42 - 0.07 * float(i)
		cyl.bottom_radius = 0.42 - 0.07 * float(i + 1)
		cyl.height = 0.6
		ring.mesh = cyl
		ring.material_override = flat_material(Color(1.0, 0.45, 0.1) if i % 2 == 0 else Color(0.95, 0.95, 0.9), 0.6)
		ring.rotation = Vector3(-PI * 0.5, 0.0, 0.0)          # its axis along -z: the tail points down-wind at rest
		ring.position = Vector3(0.0, 0.0, -0.3 - 0.6 * float(i))
		sock.add_child(ring)
	return holder

## A dust devil off the upwind shoulder, half way along the band: what throws it.
func _place_devil() -> void:
	var upwind := -signf((band.dir as Vector2).y)
	var x := upwind * (run.side_edge(float(data.at), upwind, 8.0) + 16.0)
	_devil = model("w2_dust_devil")
	if _devil == null:
		_devil = Node3D.new()
		var mat := _sand(0.35)
		for i in 3:
			var part := Node3D.new()
			part.name = "fx_devil_%d" % i
			var mi := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.bottom_radius = 1.5 + 1.5 * float(i)
			cyl.top_radius = 3.0 + 1.5 * float(i)
			cyl.height = 10.0
			cyl.radial_segments = 7
			mi.mesh = cyl
			mi.material_override = mat
			mi.position = Vector3(0.6 * float(i), 5.0 + 10.0 * float(i), 0.0)
			part.add_child(mi)
			_devil.add_child(part)
	_devil.name = "DustDevil"
	_devil.position = Vector3(x, 0.0, -length * 0.5)
	add_child(_devil)

func _sand(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(SAND.r, SAND.g, SAND.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true             # the band's sand reads through a dust pocket (and from 300 m)
	return m

# ---- the clock --------------------------------------------------------------------------------

## On the hazards' clock: always blowing without a cycle; with one, the curtain
## (`warn`) and the blow (`active`).
func _plan_state() -> String:
	if run.sim == null or not bool(run.sim.hazard_switch(id).get("on", true)):
		return "off"
	return LevelWind.state(data, run.hazard_clock)

func _warning(_player: Player) -> bool:
	return state != "off"

func _pose() -> void:
	var t := run.clock
	# Layers shown: all while it blows, the lowest two as the curtain, none in the calm.
	var shown := LAYERS if state == "active" else (2 if state == "warn" else 0)
	for k in LAYERS:
		for n: Node3D in _layers[k]:
			n.visible = k < shown
			if n.has_meta("rest"):
				var rest: Vector3 = n.get_meta("rest")
				n.position = rest + Vector3(fposmod(t * (5.0 + float(k)) + 0.9 * float(k), 4.0) - 2.0, 0.0, 0.0)
	for s: Array in _streaks:
		var node: Node3D = s[0]
		var start: Vector3 = s[2]
		var u := fposmod(float(s[5]) + t * float(s[4]), float(s[3]))
		node.position = start + _wind * u
	if _strip != null:
		_strip.transparency = 0.0 if state == "active" else (0.4 if state == "warn" else 0.75)
	for sock: Node3D in _socks:
		var part := sock.find_child("sock", true, false) as Node3D
		if part == null:
			continue
		var yaw := atan2(-_wind.x, -_wind.z) + 0.15 * sin(t * 7.0 + sock.position.z)
		var droop := 0.0 if state == "active" else (0.5 if state == "warn" else 1.2)
		part.rotation = Vector3(-droop, yaw, 0.0)
	if _devil != null:
		for i in 3:
			var part := _devil.find_child("fx_devil_%d" % i, true, false) as Node3D
			if part != null:
				part.rotation.y = t * (2.0 + 0.7 * float(i)) * (1.0 if i % 2 == 0 else -1.0)

# ---- the push ---------------------------------------------------------------------------------

func advance(player: Player, dt: float) -> void:
	super.advance(player, dt)
	if state != "active" or player == null or not is_instance_valid(player) or not player.alive or player.on_ground:
		return
	var p := road_point(player.global_position)
	if not LevelWind.inside(band, Vector2(p.z, p.x)):
		return
	var path := run.road.path
	var d: Vector2 = band.dir
	var world := path.forward(p.z) * d.x + path.right(p.z) * d.y
	world.y = 0.0
	player.powers.push(world.normalized() * float(band.push) * dt)
