## One hazard of a level, built in code from its plan entry: the physical
## parts, a warning the runner can see, and the volumes that kill or throw.
##
## The node sits on the road at the hazard's `at`, in the road's frame there:
## x is metres to the right of the driving line, y is height above the road,
## -z points along the road (the way traffic drives), so the runner arrives
## from +z. Everything that moves follows the plan clock (`run.clock`), never
## a timer of its own, so a restart and a replay put it in the same place.
##
## A type script fills in _build(), _pose() (where the moving parts are now),
## _warning() and volumes(); this base class does the rest: state from the
## plan, the touch test against the runner's capsule, near misses, and the
## materials every hazard shares (grey box, yellow-black edges, lamps).
class_name Hazard
extends Node3D

## A runner this close (metres from the capsule's surface) to a kill or throw
## volume while it is dangerous, who gets away untouched, earns a near miss.
const NEAR := 1.0
## Closer than this is a touch. A solid part stops the capsule at its surface,
## so the touch has to count a capsule resting against it.
const TOUCH := 0.04
const FLASH_HZ := 2.5
const LAMP_RED := Color(1.0, 0.25, 0.05)
const LAMP_AMBER := Color(1.0, 0.6, 0.05)
const YELLOW := Color(1.0, 0.78, 0.05)
const BLACK := Color(0.06, 0.06, 0.07)
const GREY := Color(0.46, 0.47, 0.5)

var id := ""
var type := ""
## Its plan entry (the difficulty's variant applied).
var data: Dictionary = {}
## The type's settings: the catalog's defaults with the level's values on top.
var params: Dictionary = {}
## The catalog entry of its type.
var kit: Dictionary = {}
## "off", "warn" or "active", from the plan at the current clock.
var state := "off"
## True while its warning signal is showing.
var warning := false
const PULSE_BODY := preload("res://src/level/hazards/pulse_body.gd")

var run: LevelRun
var owner_hazards: LevelHazards
## The upper road it stands on ("" for the main road) and that road's height here.
var upper_id := ""
var base_height := 0.0

var _lamp_state := -1
var _lamps: Array[MeshInstance3D] = []
var _lights: Array[OmniLight3D] = []
var _near_key := ""             # the danger the runner was last close to
var _paid := {}                 # danger keys already reported (near miss or strike)
var _struck := {}               # danger keys that already struck the runner

static var _materials := {}

func setup(p_owner: LevelHazards, p_run: LevelRun, p_data: Dictionary) -> void:
	owner_hazards = p_owner
	run = p_run
	data = p_data
	id = String(data.id)
	type = String(data.type)
	name = "Hazard_" + id
	kit = LevelCatalog.HAZARDS.get(type, {})
	params = (kit.get("params", {}) as Dictionary).duplicate()
	for k: String in data.get("params", {}):
		params[k] = data.params[k]
	transform = run.road.frame(float(data.at))
	# A hazard whose lanes are all on an upper road stands on that road's deck.
	upper_id = ""
	for l: Variant in data.lanes:
		var u := run.def.upper_of(int(l))
		if u.is_empty():
			upper_id = ""
			break
		upper_id = String(u.id)
	if upper_id != "":
		base_height = run.def.upper_road(upper_id).height(float(data.at))
		transform = transform.translated_local(Vector3(0.0, base_height, 0.0))
	_build()

## Back to what the plan says at the current clock; remove anything loose.
func reset() -> void:
	_near_key = ""
	_paid.clear()
	_struck.clear()
	_reset()
	state = _plan_state()
	_pose()
	warning = false
	_lamp_state = -1
	_show_lamps(false)

## One physics tick.
func advance(player: Player, _dt: float) -> void:
	state = _plan_state()
	_pose()
	var alive := player != null and is_instance_valid(player) and player.alive
	warning = _warning(player if alive else null)
	_show_lamps(warning)
	if alive:
		_touch(player)

## Volumes that can kill or throw right now, in road coordinates (x = side,
## y = height above the road, z = distance along the road), for the bot.
## Empty while the hazard cannot hurt.
func kill_boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	for v: Dictionary in volumes():
		if String(v.effect) != "kill" and String(v.effect) != "throw":
			continue
		var box: AABB = v.box
		var xf: Transform3D = v.xform
		var first := true
		var road_box := AABB()
		for i in 8:
			var p := road_point(xf * box.get_endpoint(i))
			if first:
				road_box = AABB(p, Vector3.ZERO)
				first = false
			else:
				road_box = road_box.expand(p)
		out.append(road_box)
	return out

## (side, height, distance along the road) of a world point near this hazard.
func road_point(world: Vector3) -> Vector3:
	var s := run.road.track_s(world, float(data.at))
	return Vector3(run.road.side_at(world, s), world.y - run.road.path.point(s).y, s)

# ---- for the type scripts ---------------------------------------------------------

func _build() -> void:
	pass

## Remove what was spawned since the last reset.
func _reset() -> void:
	pass

## Put the moving parts where the clock says.
func _pose() -> void:
	pass

func _warning(_player: Player) -> bool:
	return state == "warn" or state == "active"

## What can hurt right now: dictionaries with `xform` (Transform3D, world,
## no scale; `bounce` m/s instead of `throw` for something fixed across the
## road: the runner leaves it going back at that speed, with `up` m/s upward;
## `again` seconds after which a throw may strike again), `box` (AABB in that frame), `effect` ("kill", "throw", "near":
## the physics does any pushing and only a close pass counts here, "block":
## solid, never hurts, a close pass while airborne is a near miss), `reason`
## (for die()), `throw` (Vector3 velocity change, for "throw") and optionally
## `key` (one strike and one near miss per key; the current cycle by default).
func volumes() -> Array:
	return []

func _plan_state() -> String:
	if run.sim == null:
		return "off"
	return run.sim.hazard_state(data, run.clock)

## The windows in which the plan makes this hazard dangerous near `t` (on the
## hazards' clock, `run.hazard_clock`, which a Freeze holds still):
## [start, length, key] for each firing by an event and for this, the last
## and the next turn of its cycle.
func windows(t: float) -> Array:
	var out: Array = []
	if run.sim == null:
		return out
	var sw: Dictionary = run.sim.hazard_switch(id)
	var fires: Array = sw.get("fires", [])
	var warn := float(data.warn)
	var active_for := float(data.active) if float(data.active) > 0.0 else 1.0
	for i in fires.size():
		out.append([float(fires[i]) + warn, active_for, "f%d" % i])
	var period := float(data.period)
	if bool(sw.get("on", false)) and period > 0.0:
		var n := floori((t - float(data.phase)) / period)
		for k in [n - 1, n, n + 1]:
			if k >= 0:
				out.append([float(data.phase) + float(k) * period, float(data.active), "c%d" % k])
	return out

## The window containing time t, or an empty array.
func window_at(t: float) -> Array:
	for w: Array in windows(t):
		if t >= float(w[0]) and t < float(w[0]) + float(w[1]):
			return w
	return []

func _danger_key() -> String:
	var w := window_at(run.hazard_clock)
	return String(w[2]) if not w.is_empty() else "always"

## Metres from the capsule to the box, or to a drum inscribed in it.
static func capsule_distance(player: Player, xform: Transform3D, box: AABB, drum := false, cutoff := INF) -> float:
	var inv := xform.affine_inverse()
	var feet := player.global_position
	var r := Player.RADIUS
	var a := inv * (feet + Vector3.UP * r)
	var b := inv * (feet + Vector3.UP * (player.capsule_height() - r))
	# Distance to a solid can fall by at most the distance travelled.
	# No point on this segment can be closer than the midpoint distance
	# minus half its length. Callers without a cutoff get the exact result.
	if cutoff < INF and _point_distance((a + b) * 0.5, box, drum) > cutoff + r + a.distance_to(b) * 0.5:
		return INF
	# The distance from a point moving along a segment to the solid is convex: a
	# ternary search finds its least value.
	var lo := 0.0
	var hi := 1.0
	for i in 24:
		var m1 := lo + (hi - lo) / 3.0
		var m2 := hi - (hi - lo) / 3.0
		if _point_distance(a.lerp(b, m1), box, drum) <= _point_distance(a.lerp(b, m2), box, drum):
			hi = m2
		else:
			lo = m1
	return _point_distance(a.lerp(b, (lo + hi) * 0.5), box, drum) - r

static func _point_distance(p: Vector3, box: AABB, drum: bool) -> float:
	if drum:
		# A finite cylinder along local X. A jumping runner may clear
		# the curved rim even when still inside the enclosing box.
		var offset := p - box.get_center()
		var end := maxf(absf(offset.x) - box.size.x * 0.5, 0.0)
		var side := maxf(Vector2(offset.y, offset.z).length() - box.size.y * 0.5, 0.0)
		return Vector2(end, side).length()
	var q := p.clamp(box.position, box.end)
	var d := p.distance_to(q)
	if d > 0.0:
		return d
	# Inside: minus the distance to the nearest face.
	var inside := minf(minf(p.x - box.position.x, box.end.x - p.x), minf(minf(p.y - box.position.y, box.end.y - p.y), minf(p.z - box.position.z, box.end.z - p.z)))
	return -inside

## A held obstacle can be stood on or jumped without taking the active
## hit. Only the runner interacts with this shape: the plan owns traffic.
static func passive_body(parent: Node3D, shape: Shape3D, at := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "SafeContact"
	body.collision_layer = 0
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = at
	body.add_child(cs)
	parent.add_child(body)
	return body

func _distance(player: Player, v: Dictionary) -> float:
	return capsule_distance(player, v.xform, v.box, v.get("drum", false), NEAR)

## Touches strike, close passes are near misses (once per danger key).
func _touch(player: Player) -> void:
	var near_now := ""
	for v: Dictionary in volumes():
		var d := _distance(player, v)
		if d > NEAR:
			continue
		var effect := String(v.effect)
		var key := String(v.key) if v.has("key") else _danger_key()
		if effect == "block":
			if d > TOUCH and not player.on_ground:
				near_now = key
			continue
		if d <= TOUCH and effect != "near":
			_strike(player, v, key)
			if not player.alive:
				return
			continue
		if not _struck.has(key):
			near_now = key
	if _near_key != "" and _near_key != near_now:
		_pay_near_miss(_near_key)
	_near_key = near_now

func _strike(player: Player, v: Dictionary, key: String) -> void:
	_paid[key] = true
	if _near_key == key:
		_near_key = ""
	match String(v.effect):
		"kill":
			player.die(String(v.get("reason", type)))
			if not player.alive:
				_contact_flash(player, v)
			owner_hazards.struck.emit(id, "kill")
		"throw":
			# Once per danger, or again after `again` seconds for a volume with no collision of its own.
			if _struck.has(key) and (not v.has("again") or run.clock - float(_struck[key]) < float(v.again)):
				return
			_struck[key] = run.clock
			var change: Vector3 = v.get("throw", Vector3.UP * 6.0)
			if v.has("bounce"):
				# Something fixed across the way: whatever speed the runner met it at, they leave it going back.
				var back := global_transform.basis.z
				change = back * (maxf(-player.linear_velocity.dot(back), 0.0) + float(v.bounce)) + Vector3.UP * float(v.get("up", 4.0))
			player.throw(change, self)
			_contact_flash(player, v)
			owner_hazards.struck.emit(id, "throw")

func _contact_flash(player: Player, v: Dictionary) -> void:
	if type not in ["wrecking_ball", "bulldozer", "barrels", "laser", "cluster_ram"]:
		return
	var xf: Transform3D = v.xform
	var box: AABB = v.box
	var chest := player.global_position + Vector3.UP * player.capsule_height() * 0.5
	var contact := (xf.affine_inverse() * chest).clamp(box.position, box.end)
	PortImpact.burst(self, xf * contact, PortImpact.Kind.CUT)

func _pay_near_miss(key: String) -> void:
	if _paid.has(key):
		return
	_paid[key] = true
	owner_hazards.near_miss.emit(id)

## The x range (local) the hazard's lanes cover, from the left edge of its
## leftmost lane to the right edge of its rightmost.
func lane_span() -> Vector2:
	var x0 := INF
	var x1 := -INF
	for l: Variant in data.lanes:
		var c := run.def.lane_offset(float(l))
		x0 = minf(x0, c - LevelCatalog.LANE_WIDTH * 0.5)
		x1 = maxf(x1, c + LevelCatalog.LANE_WIDTH * 0.5)
	return Vector2(x0, x1)

## Metres from the runner to this hazard along the road (positive: still ahead).
func ahead_of_runner() -> float:
	return float(data.at) - run.player_s

## Whether a blinking lamp is lit now (steady with Reduce flashing: SignalPalette.blink).
func flash_on(rate := FLASH_HZ) -> bool:
	return SignalPalette.blink(run.clock, rate)

# ---- looks -----------------------------------------------------------------------

## A lamp: an emissive block that reads at a distance, lit while warning.
func lamp(parent: Node3D, at: Vector3, size: float, color := LAMP_RED) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	mi.mesh = mesh
	mi.position = at
	mi.set_meta("color", color)
	mi.material_override = lamp_material(color, false)
	parent.add_child(mi)
	_lamps.append(mi)
	return mi

## A lit bar (any box size), flashing with the lamps: a beam's whole edge.
func light_bar(parent: Node3D, at: Vector3, size: Vector3, color := LAMP_RED) -> MeshInstance3D:
	var mi := lamp(parent, at, 1.0, color)
	(mi.mesh as BoxMesh).size = size
	return mi

## A light that throws the warning colour on the surroundings.
func glow(parent: Node3D, at: Vector3, color := LAMP_RED, reach := 14.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.set_meta("color", color)
	l.set_meta("palette", SignalPalette.revision)
	l.light_color = SignalPalette.swap(color)
	l.omni_range = reach
	l.light_energy = 0.0
	parent.add_child(l)
	_lights.append(l)
	return l

## Lamps flash while the warning shows and sit dark otherwise.
## The hazard's warning lamps (the meshes that flash), for whoever must keep
## them in sight: the scenery placement, the light budget.
func lamps() -> Array[MeshInstance3D]:
	return _lamps

func _show_lamps(on: bool) -> void:
	# Flash during the countdown. A live hazard keeps a
	# steady red edge even at the dimmest point of the warning cycle.
	var live := on and state == "active" and type in ["wrecking_ball", "bulldozer", "barrels", "cluster_ram", "laser"]
	# How bright the flash is now: 1 or 0, or with Reduce flashing a gentle swell (SignalPalette.pulse).
	var level := 1.0 if live else SignalPalette.pulse(run.clock, FLASH_HZ)
	var lit := on and level > 0.0
	# Assigning an unchanged material still invalidates the renderer's
	# instance data. Change the whole group only when the flash, its
	# brightness step or the colour-blind palette changes.
	var next := int(lit) + 2 * int(live) + 4 * roundi(snappedf(level, 0.05) * 20.0) + 128 * SignalPalette.revision
	if _lamp_state == next:
		return
	_lamp_state = next
	for mi in _lamps:
		mi.material_override = lamp_material(LAMP_RED if live else mi.get_meta("color"), lit, level)
	for l in _lights:
		l.light_energy = 3.0 * level if lit else 0.0
		if int(l.get_meta("palette", -1)) != SignalPalette.revision:     # the colour-blind setting changed
			l.set_meta("palette", SignalPalette.revision)
			l.light_color = SignalPalette.swap(l.get_meta("color", l.light_color))

## A lamp's material: lit (at `level` of full brightness, in steps of 0.05) or
## dark, in the colour-blind palette when that is on (SignalPalette.tint).
static func lamp_material(color: Color, lit: bool, level := 1.0) -> StandardMaterial3D:
	var q := snappedf(clampf(level, 0.0, 1.0), 0.05) if lit else 0.0
	var key := "lamp%s%s" % [color.to_html(), lit] + ("" if not lit or q >= 1.0 else "%.2f" % q)
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = (color if q >= 1.0 else color.darkened((1.0 - q) * 0.6)) if lit else color.darkened(0.6)
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 6.0 * q if lit else 0.15
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if lit else BaseMaterial3D.SHADING_MODE_PER_PIXEL
		SignalPalette.tint(m)
		_materials[key] = m
	return _materials[key]

## A glowing flat colour that is a signal (a beam, an aim line, a cut): like
## flat_material, in the colour-blind palette when that is on.
static func signal_material(color: Color, glow_energy := 0.0) -> StandardMaterial3D:
	var key := "signal%s%.2f" % [color.to_html(), glow_energy]
	if not _materials.has(key):
		var m := flat_material(color, glow_energy).duplicate() as StandardMaterial3D
		SignalPalette.tint(m)
		_materials[key] = m
	return _materials[key]

static func flat_material(color: Color, glow_energy := 0.0) -> StandardMaterial3D:
	var key := "flat%s%.2f" % [color.to_html(), glow_energy]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.8
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow_energy > 0.0:
			m.emission_enabled = true
			m.emission = Color(color, 1.0)
			m.emission_energy_multiplier = glow_energy
		_materials[key] = m
	return _materials[key]

## Yellow and black diagonal stripes, 0.5 m a pair, in world space.
static func stripe_material() -> StandardMaterial3D:
	if not _materials.has("stripes"):
		var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
		for y in 32:
			for x in 32:
				img.set_pixel(x, y, YELLOW if ((x + y) / 16) % 2 == 0 else BLACK)
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 2.0
		m.emission_enabled = true
		m.emission = YELLOW
		m.emission_energy_multiplier = 0.08
		_materials["stripes"] = m
	return _materials["stripes"]

static func box(parent: Node3D, size: Vector3, center: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = center
	mi.material_override = material
	parent.add_child(mi)
	return mi

## The grey box look: a grey block with yellow-black bands on the four edges
## that run along its longest side.
static func grey_box(parent: Node3D, size: Vector3, center: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.position = center
	holder.set_meta("stand_in", "grey_box")
	parent.add_child(holder)
	box(holder, size, Vector3.ZERO, flat_material(GREY))
	var band := 0.16
	var axis := 0
	if size.y > size[axis]:
		axis = 1
	if size.z > size[axis]:
		axis = 2
	var others := [0, 1, 2]
	others.erase(axis)
	for sa in [-1.0, 1.0]:
		for sb in [-1.0, 1.0]:
			var bsize := Vector3.ONE * band
			bsize[axis] = size[axis] + 0.02
			var c := Vector3.ZERO
			c[others[0]] = sa * (size[others[0]] * 0.5 - band * 0.5 + 0.01)
			c[others[1]] = sb * (size[others[1]] * 0.5 - band * 0.5 + 0.01)
			box(holder, bsize, c, stripe_material())
	return holder

## The layers of a level's solid that stands beside or across the road and
## is not a place to stand (a tower, a post, a girder, a barrier, a retaining
## panel): marked as scenery the way the look marks its own (Layers.SCENERY,
## with STATIC_SAFE so it stays solid for everything that masks that). For
## the runner its side is a wall to kick off and its top kills like the road.
## (A roadblock's wall and a toll canopy are places to stand: STATIC_SAFE.)
const SCENERY_SOLID := Layers.STATIC_SAFE | Layers.SCENERY

## A solid box on `layer`, with its look (child "Look"). `center` is in the parent's frame.
static func solid(parent: Node3D, size: Vector3, center: Vector3, layer: int, p_name: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = p_name
	b.collision_layer = layer
	b.collision_mask = 0
	b.position = center
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	b.add_child(cs)
	parent.add_child(b)
	grey_box(b, size, Vector3.ZERO).name = "Look"
	return b

## A Pulse shot hit a part of this hazard made with takes_pulses(). A type
## that a shot trips (a switch, a drone) overrides this.
func pulsed(_at: Vector3, _direction: Vector3) -> void:
	pass

## Make a solid part of this hazard something a Pulse shot trips: the shot
## then calls pulsed() and pays the Pulse hit. Only for parts that react; a
## beam that ignores the shot must not take it.
func takes_pulses(body: StaticBody3D) -> void:
	body.set_script(PULSE_BODY)
	body.set("hazard", self)

## The art model when its file exists (assets/models/<name>.glb), else null.
static func model(model_name: String) -> Node3D:
	var path := "res://assets/models/%s.glb" % model_name
	if not ResourceLoader.exists(path):
		return null
	var prop := (load(path) as PackedScene).instantiate()
	# Standalone road signs bypass the scenery batch. Without the additive
	# falloff the glow cards hide the arrow and beacon faces.
	if model_name in ["w1_arrow_board", "w1_beacon_post"]:
		var halo := prop.find_child("fx_glow", true, false) as MeshInstance3D
		halo.material_override = DressKit._material_for("fx_glow", halo.get_active_material(0))
	return prop

## A text that faces the camera, for placeholders and labels.
static func label(parent: Node3D, text: String, at: Vector3) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = at
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.02
	l.modulate = YELLOW
	parent.add_child(l)
	return l
