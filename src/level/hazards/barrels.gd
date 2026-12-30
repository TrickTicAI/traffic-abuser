## Barrels and loose cargo in the game: each barrel of the
## hazard posed on the plan clock from LevelBarrels (hazards/barrels_plan.gd).
## Fired, they stand from `at` up the road with their lamps flashing and a
## chevron mark lit on the road ahead of each lane's first one, for the
## warning; then they roll and bounce head-on down their lanes. A rolling
## barrel kills a runner who touches it; while they stand a close pass is a
## near miss. Where the plan has a barrel meet a vehicle, the barrel is gone:
## an oil drum or a crate is smashed (the plan wrecks the vehicle, LevelRun
## wrecks its body; a rider on it is thrown here), an explosive drum blows up
## (the plan logs "explode", LevelRun hands it to blasts.gd: the fireball, the
## throw, the bodies in reach).
##
## The look is the models of design notes (contract w1/hazard-models-road):
## node "Barrel_<n>" (n the plan's barrel number) has its origin at the
## barrel's centre; a drum's long axis is X, across the road, and it rolls
## about it; a crate tumbles about X the same way. Its "Model" child holds
## hz_oil_drum, hz_explosive_drum or hz_cargo_crate; their light_rim_l/r and
## light_corner_l/r flash as the warning. Without a model, stand-in boxes of
## the same size and lamp names. "Mark_<lane>" holds a lane's chevrons.
##
## A drum on a roof (.param("roof", ...), LevelRoofDrum): node "RoofDrum"
## rides the carrying vehicle's body, the road model at LevelRoofDrum.SCALE
## turned to roll the plan's way, held by "Strap" (yellow bands) until the
## fire. Fired, the strap is gone, the rim lamps flash, the strap's anchor
## lamps on the roof ("Anchors") and "Glow" burn steady (so every frame shows
## it) and the drum rocks for the warning; then it rolls over the roof (a kill while on it),
## falls off the far side and lies on the road a moment (harmless).
extends Hazard

const B := preload("res://src/level/hazards/barrels_plan.gd")
const COLORS := {"oil": Color(0.2, 0.3, 0.45), "explosive": Color(0.85, 0.15, 0.1), "crate": Color(0.62, 0.45, 0.25)}
const LAMPS := {"oil": ["light_rim_l", "light_rim_r"], "explosive": ["light_rim_l", "light_rim_r"], "crate": ["light_corner_l", "light_corner_r"]}
const MARK_LEN := 30.0
const MARK_EVERY := 6.0
## A rider on a vehicle a barrel meets: the throw (m/s up the road, up).
const THROW_ALONG := 4.0
const THROW_UP := 6.0

## {n, lane, kind, side, s0, node}
var items: Array = []
var _seen_log := 0
## A drum on a roof: its node, the carrying vehicle's plan id, its strap.
var roof_drum: Node3D = null
var roof_vid := ""
var _strap: Node3D = null
var _cargo: CollisionShape3D
var _anchors: Node3D = null
var _roof_glow: OmniLight3D = null
## While it is rolling on the roof (for the kill volume).
var _on_roof := false
const ROCK_HZ := 3.0
const ROCK_DEG := 9.0
const GRAVITY := 9.8

func _build() -> void:
	if LevelRoofDrum.on_roof(data):
		_build_roof()
		return
	for b: Dictionary in B.barrels(data):
		var node := _make_barrel("Barrel_%d" % int(b.n), String(b.kind))
		var it := b.duplicate()
		it.side = run.def.lane_offset(float(b.lane))
		it.node = node
		items.append(it)
	for l: Variant in data.lanes:
		_make_mark(int(l))
	_pose()

func _make_barrel(node_name: String, kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	add_child(root)
	var look := Node3D.new()
	look.name = "Model"
	root.add_child(look)
	var art := model(String(B.KINDS[kind]))
	if art != null:
		look.add_child(art)
		for part: String in LAMPS[kind]:
			var mi := art.find_child(part, true, false) as MeshInstance3D
			if mi != null:
				var c := LAMP_RED if kind == "explosive" else LAMP_AMBER
				mi.set_meta("color", c)
				mi.material_override = lamp_material(c, false)
				_lamps.append(mi)
	else:
		var sz := B.size_of(kind)
		if kind == "crate":
			box(look, Vector3(sz.y, sz.z, sz.x) * 2.0 * Vector3(1.0, 0.5, 1.0), Vector3.ZERO, flat_material(COLORS[kind])).name = "body_crate"
			for x: float in [-0.78, 0.78]:
				lamp(look, Vector3(x, 0.58, 0.85), 0.16, LAMP_AMBER).name = "light_corner_l" if x < 0.0 else "light_corner_r"
		else:
			var mi := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = B.DRUM_R
			mesh.bottom_radius = B.DRUM_R
			mesh.height = B.DRUM_HALF_W * 2.0
			mi.mesh = mesh
			mi.rotation.z = PI * 0.5       # its long axis across the road (X)
			mi.material_override = flat_material(COLORS[kind])
			mi.name = "body_drum"
			look.add_child(mi)
			var c := LAMP_RED if kind == "explosive" else LAMP_AMBER
			for x: float in [-0.93, 0.93]:
				light_bar(look, Vector3(x, 0.0, 0.0), Vector3(0.06, B.DRUM_R * 1.9, B.DRUM_R * 1.9), c).name = "light_rim_l" if x < 0.0 else "light_rim_r"
	return root

func _make_mark(lane: int) -> void:
	var mark := Node3D.new()
	mark.name = "Mark_%d" % lane
	add_child(mark)
	var z := 3.0
	while z <= MARK_LEN:
		for sgn: float in [-1.0, 1.0]:
			var bar := light_bar(mark, Vector3(sgn * 0.75, 0.03, z), Vector3(1.6, 0.04, 0.35), LAMP_AMBER)
			bar.rotation.y = sgn * deg_to_rad(35.0)
		z += MARK_EVERY
	mark.set_meta("lane", lane)

func _reset() -> void:
	_seen_log = 0

func _tf() -> float:
	return B.fired_at(run.sim, data) if run != null and run.sim != null else NAN

func _pose() -> void:
	if run == null or run.sim == null:
		return
	if roof_drum != null:
		_pose_roof()
		return
	var tf := _tf()
	var ht := run.hazard_clock
	var dist := B.rolled(data, tf, ht) if not is_nan(tf) else 0.0
	for it: Dictionary in items:
		var node: Node3D = it.node
		var s := B.pos(data, it, tf, ht)
		var hit := B.hit_of(run.sim, data, int(it.n))
		var shown := not is_nan(s) and (hit.is_empty() or run.sim.time < float(hit.t))
		node.visible = shown
		if not shown or not node.is_inside_tree():
			continue
		var sz := B.size_of(String(it.kind))
		var xf := run.road.frame(s, float(it.side))
		var radius := sz.z * 0.5
		xf.origin += xf.basis.y * (radius + B.lift(data, dist + float(it.k) * 1.3))
		xf.basis = xf.basis * Basis(Vector3.RIGHT, dist / maxf(radius, 0.3))
		node.global_transform = xf
	for c: Node in get_children():
		if c.has_meta("lane"):
			var lane := int(c.get_meta("lane"))
			var first := NAN
			for it: Dictionary in items:
				if int(it.lane) == lane and int(it.k) == 0:
					first = B.pos(data, it, tf, ht)
			(c as Node3D).visible = state == "warn" and not is_nan(first)
			if (c as Node3D).visible and (c as Node3D).is_inside_tree():
				(c as Node3D).global_transform = run.road.frame(first, run.def.lane_offset(float(lane)))

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	if run.sim == null:
		return
	while _seen_log < run.sim.log.size():
		var e: Dictionary = run.sim.log[_seen_log]
		_seen_log += 1
		if String(e.what) != "barrel" or String(e.get("hazard", "")) != id:
			continue
		var body := run.body_of(String(e.id))
		var audio := Audio.shared()
		if audio != null and body != null and String(e.kind) != "explosive":
			audio.play("crash_medium", {"follow": body, "owner": body})
		if body != null and player != null and is_instance_valid(player) and player.alive and player.on_ground and player.ground == body:
			player.throw(run.road.path.forward(body.s) * THROW_ALONG + Vector3.UP * THROW_UP, self)
			owner_hazards.struck.emit(id, "throw")

func _warning(_player: Player) -> bool:
	if roof_drum != null:
		return _warning_roof()
	return state == "warn" or state == "active"

## Each barrel on the road: kill while it rolls, a close pass while it stands.
## A drum on a roof: kill while it rolls on the roof, a close pass while it rocks.
func volumes() -> Array:
	if state != "warn" and state != "active":
		return []
	if roof_drum != null:
		return _roof_volumes()
	var effect := "kill" if state == "active" else "near"
	var out: Array = []
	for it: Dictionary in items:
		var node: Node3D = it.node
		if not node.visible:
			continue
		var sz := B.size_of(String(it.kind))
		# Centred on the barrel, upright to the road (not turned with its roll).
		var xf := Transform3D(run.road.frame(run.road.track_s(node.global_position, float(data.at)), float(it.side)).basis, node.global_position)
		out.append({"xform": xf, "box": AABB(Vector3(-sz.y, -sz.z * 0.5, -sz.x), Vector3(sz.y * 2.0, sz.z, sz.x * 2.0)), "effect": effect,
			"reason": "crushed", "key": "bz%d" % int(it.n)})
	return out

# ---- the bot ------------------------------------------------------------------------------------

## Each barrel on the road as an entry like BotWorld.cars that the bot flies
## round and never lands on (LevelRoadHazards.bot_cars).
func bot_cars(world: BotWorld) -> Array:
	var out: Array = []
	if state != "warn" and state != "active" or roof_drum != null:
		return out          # a drum on a roof: the bot reads the roof's end (ROOF_UNTIL) instead
	var tf := _tf()
	var vel := Vector2(-B.roll_speed(data) if state == "active" else 0.0, 0.0)
	for it: Dictionary in items:
		if not (it.node as Node3D).visible:
			continue
		var s := B.pos(data, it, tf, run.hazard_clock)
		if is_nan(s):
			continue
		var sz := B.size_of(String(it.kind))
		var top := world.road.path.point(s).y + sz.z + B.bounce(data)
		var cid := "hz:%s.%d" % [id, int(it.n)]
		var spot := {"id": cid, "i": 0, "name": "body", "a0": s - sz.x, "a1": s + sz.x, "b0": float(it.side) - sz.y, "b1": float(it.side) + sz.y,
			"sc": s, "yc": top, "slope": 0.0, "vy": 0.0, "vel": vel, "top": top}
		out.append({"id": cid, "body": null, "kind": "barrel", "static": true, "ground": self,
			"shapes": {"spots": [], "reach": [[0]]}, "s": s, "d": float(it.side), "vel": vel, "vy": 0.0, "half": sz.x,
			"wreck": true, "leaving": true, "exit_at": INF, "doom_in": 0.0, "caution": true, "flying": false, "changing": false,
			"short_at": INF, "spots": [spot], "fixture": true, "go_in": INF, "go_accel": 3.0})
	return out

# ---- a drum on a roof ---------------------------------------------------------------------------

func _build_roof() -> void:
	roof_vid = LevelRoofDrum.vehicle_id(run.def, data)
	var kind := LevelRoofDrum.kind_of(data)
	roof_drum = _make_barrel("RoofDrum", kind)
	var look := roof_drum.get_node("Model") as Node3D
	look.scale = Vector3.ONE * LevelRoofDrum.SCALE
	# The model's long axis is X; across a roof it lies along the road to roll sideways.
	if not LevelRoofDrum.along(data):
		look.rotation.y = PI * 0.5
	var r := LevelRoofDrum.radius()
	var hw := LevelRoofDrum.half_width()
	_strap = Node3D.new()
	_strap.name = "Strap"
	look.get_parent().add_child(_strap)
	var band := flat_material(YELLOW, 0.4)
	for k: float in [-0.5, 0.5]:
		# A band round the drum and down to the roof each side, a third of the way in from each end.
		var at := k * hw
		var along_x := Vector3(at, 0.0, 0.0) if LevelRoofDrum.along(data) else Vector3(0.0, 0.0, at)
		var size := Vector3(0.12, 0.08, r * 2.6) if LevelRoofDrum.along(data) else Vector3(r * 2.6, 0.08, 0.12)
		box(_strap, size, along_x + Vector3(0.0, r + 0.04, 0.0), band).name = "band_top"
		for sgn: float in [-1.0, 1.0]:
			var side_size := Vector3(0.12, r * 1.1, 0.06) if LevelRoofDrum.along(data) else Vector3(0.06, r * 1.1, 0.12)
			var off := Vector3(0.0, -r * 0.45, sgn * (r + 0.05)) if LevelRoofDrum.along(data) else Vector3(sgn * (r + 0.05), -r * 0.45, 0.0)
			box(_strap, side_size, along_x + off, band).name = "band_side"
	_roof_glow = glow(roof_drum, Vector3(0.0, r + 0.8, 0.0), LAMP_AMBER, 12.0)
	_roof_glow.name = "Glow"
	_lights.erase(_roof_glow)          # steady from the snap, not flashing
	roof_drum.visible = false
	# Where the strap was tied down: a lamp each side of the drum on the roof, flashing from the snap.
	_anchors = Node3D.new()
	_anchors.name = "Anchors"
	add_child(_anchors)
	for sgn: float in [-1.0, 1.0]:
		var at := Vector3(sgn * (r + 0.15), 0.12, 0.0) if not LevelRoofDrum.along(data) else Vector3(0.0, 0.12, sgn * (r + 0.15))
		for k: float in [-0.5, 0.5]:
			var off := Vector3(0.0, 0.0, k * hw) if not LevelRoofDrum.along(data) else Vector3(k * hw, 0.0, 0.0)
			var mi := lamp(_anchors, at + off, 0.28, LAMP_AMBER)
			mi.name = "anchor_lamp"
			_lamps.erase(mi)          # steady from the snap, not flashing
			mi.material_override = lamp_material(LAMP_AMBER, true)
	_anchors.visible = false

## Seconds since the roll began (negative before; NAN unfired).
func _roll_u() -> float:
	var tf := _tf()
	return NAN if is_nan(tf) else run.hazard_clock - tf - float(data.warn)

func _pose_roof() -> void:
	_on_roof = false
	var body := run.body_of(roof_vid)
	var u := _roll_u()
	var gone := not is_nan(u) and u > LevelRoofDrum.FALL + 6.0
	if body == null or not is_instance_valid(body) or (body.is_wreck and is_nan(u)) or gone:
		_unstrap()
		roof_drum.visible = false
		_anchors.visible = false
		return
	var r := LevelRoofDrum.radius()
	# A loaded and an empty flatbed share a model. Follow the plan's
	# actual roof, otherwise the drum rolls invisibly inside the crates.
	var vehicle := run.sim.find(roof_vid)
	var kind := String(vehicle.get("kind", body.kind))
	var st: Dictionary = run.sim.hazard_switch(id).get(LevelRoofDrum.STATE, {})
	kind = String(st.get("kind", kind))
	var start := LevelRoofDrum.start_of(data, kind)
	var way := LevelRoofDrum.way(data)
	var dist := LevelRoofDrum.roll_dist(data, kind)
	var spin_axis := Vector3.RIGHT if LevelRoofDrum.along(data) else Vector3.BACK
	var local := Transform3D.IDENTITY
	var top := _roof_height(body, start, kind)
	_strap.visible = is_nan(u)
	_anchors.visible = not is_nan(u) and u < 0.0
	_roof_glow.light_color = LAMP_AMBER
	_roof_glow.light_energy = 4.0 if _anchors.visible else 0.0
	if _anchors.visible and _anchors.is_inside_tree():
		_anchors.global_transform = body.global_transform * Transform3D(Basis.IDENTITY, Vector3(start.x, top, start.z))
	if is_nan(u) or u < 0.0:
		local.origin = Vector3(start.x, top + r, start.z)
		_secure(body, local.origin)
		if not is_nan(u):
			# The warning: it rocks on the roof, harder as the roll nears.
			var w := clampf(1.0 + u / maxf(float(data.warn), 0.1), 0.3, 1.0)
			local.basis = Basis(spin_axis, deg_to_rad(ROCK_DEG) * w * sin(run.hazard_clock * TAU * ROCK_HZ) * (1.0 if LevelRoofDrum.dir_of(data) > 0.0 else -1.0))
	else:
		_unstrap()
		var speed := LevelRoofDrum.speed(data)
		var d := speed * u
		var p := start + way * minf(d, dist)
		var y := _roof_height(body, p, kind) if d <= dist else top
		if d <= dist:
			_on_roof = true
			_roof_glow.light_color = LAMP_RED
			_roof_glow.light_energy = 5.0
			local.origin = Vector3(p.x, maxf(y, start.y) + r, p.z)
		else:
			# Off the edge: it keeps its speed outward and falls to the road, then lies there.
			var f := (d - dist) / speed
			var fall_y := top + r - 0.5 * GRAVITY * f * f
			var out := p + way * speed * f
			local.origin = Vector3(out.x, maxf(fall_y, r), out.z)
			if fall_y < r and f > LevelRoofDrum.FALL:
				roof_drum.visible = false
				return
		var roll_sign := 1.0 if LevelRoofDrum.along(data) else -LevelRoofDrum.dir_of(data)
		local.basis = Basis(spin_axis, roll_sign * d / r)
	roof_drum.visible = true
	if roof_drum.is_inside_tree():
		roof_drum.global_transform = body.global_transform * local

## While strapped or rocking the drum is safe, solid cargo. Attach it
## to the truck itself so a fast roof cannot run through a standing body.
func _secure(body: Vehicle, at: Vector3) -> void:
	if is_instance_valid(_cargo) and _cargo.get_parent() == body:
		if not _cargo.position.is_equal_approx(at):
			_cargo.position = at
		return
	_unstrap()
	var drum := CylinderShape3D.new()
	drum.radius = LevelRoofDrum.radius()
	drum.height = LevelRoofDrum.half_width() * 2.0
	_cargo = CollisionShape3D.new()
	_cargo.name = "DrumCargo"
	_cargo.shape = drum
	_cargo.rotation = Vector3(0.0, 0.0, PI * 0.5) if LevelRoofDrum.along(data) else Vector3(PI * 0.5, 0.0, 0.0)
	_cargo.position = at
	body.add_child(_cargo)

func _unstrap() -> void:
	if is_instance_valid(_cargo):
		_cargo.disabled = true
		_cargo.queue_free()
	_cargo = null

## The roof's height under a point of the vehicle frame, the catalog's top where the hull has none.
func _roof_height(body: Vehicle, p: Vector3, kind: String) -> float:
	var y := body.hull.top_height(p.x, p.z, not body.cargo_shapes.is_empty()) if body.hull != null else -INF
	return y if not is_inf(y) else float(LevelRoofDrum.roof_of(kind).top)

func _roof_volumes() -> Array:
	if roof_drum == null or not roof_drum.visible:
		return []
	var u := _roll_u()
	var rocking := not is_nan(u) and u < 0.0
	if not rocking and not _on_roof:
		return []
	var r := LevelRoofDrum.radius()
	var hw := LevelRoofDrum.half_width()
	var xf := Transform3D(run.body_of(roof_vid).global_transform.basis.orthonormalized(), roof_drum.global_position)
	if not LevelRoofDrum.along(data):
		xf.basis = xf.basis * Basis(Vector3.UP, PI * 0.5)
	var half := Vector3(hw, r, r)
	return [{"xform": xf, "box": AABB(-half, half * 2.0), "drum": true, "effect": "near" if rocking else "kill", "reason": "crushed", "key": "roofdrum"}]

func _warning_roof() -> bool:
	return state == "warn" or _on_roof
