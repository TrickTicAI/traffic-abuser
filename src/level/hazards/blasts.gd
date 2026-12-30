## The exploding tanker's physical side. The plan decides when a fuel tanker
## goes off (LevelFire: a fuse of LevelCatalog.BLAST.fuse seconds from its
## strobe, started by a chain front, a hazard or its own wreck), wrecks the
## plan vehicles in reach and removes the tanker; LevelRun then calls
## LevelHazards.explode() with where it was.
##
## Warning: from the moment its fuse runs, lamps on its tank strobe faster and
## faster and throw red light around it until it goes off.
## Blast, to the maintainer's ruling (LevelCatalog.BLAST), distances level from the
## tank's centre: within 5 m the runner dies; out to 15 m the runner is thrown
## outward and up, 18 m/s at 5 m falling smoothly to 6 m/s at 15 m; a metre
## further out is a near miss. Vehicles whose body is within 8 m are wrecked
## and pushed; loose bodies (crates, cargo, containers) within 15 m are
## pushed; a fireball grows and fades on the plan clock.
extends Node3D

const NEAR := 1.0
const PUSH_NEAR := 9.0          # m/s given to vehicles and loose bodies at the centre
const FIREBALL_GROW := 0.3
const FIREBALL_HOLD := 0.9      # seconds it stays at full size and brightness before it fades
const FIREBALL_LIFE := 2.8
const COLUMN_TOP := 34.0        # metres the pillar of fire climbs to: it has to read from 150 m ahead

var run: LevelRun
var owner_hazards: LevelHazards
## Plan ids of wrecked fuel tankers whose warning is showing.
var warning_ids: Array[String] = []
## Blasts still showing: {id, at, radius, t, node}.
var fireballs: Array = []
var _flashers := {}             # plan id -> the lamp holder on that vehicle

func advance(_player: Player, _dt: float) -> void:
	warning_ids.clear()
	if run.sim != null:
		for vid: String in run.bodies:
			var body := run.body_of(vid)
			if body == null or not is_instance_valid(body):
				continue
			var kind := String(body.get_meta("plan_kind", body.kind))
			if not bool(LevelCatalog.VEHICLES.get(kind, {}).get("explodes", false)):
				continue
			var v := run.sim.find(vid)
			if v.is_empty() or not v.has("fuse_t"):
				continue
			warning_ids.append(vid)
			body.set_meta("fuse_t", float(v.fuse_t))       # the plan time it blows at, for the bot and the sound
			_flash(vid, body, run.clock - (float(v.fuse_t) - float(LevelCatalog.BLAST.fuse)))
	for vid: String in _flashers.keys():
		var holder: Variant = _flashers[vid]
		if not is_instance_valid(holder):
			_flashers.erase(vid)
		elif not warning_ids.has(vid):
			(holder as Node3D).visible = false
	_fireballs()

## Lamps on the tank, flashing 2 times a second at the wreck and 6 when it goes off
## (with Reduce flashing a gentle swell from 0.5 to 1.5 times a second).
func _flash(vid: String, body: Vehicle, since: float) -> void:
	var holder: Node3D = null
	if is_instance_valid(_flashers.get(vid, null)):
		holder = _flashers[vid]
	else:
		holder = Node3D.new()
		holder.name = "BlastWarning"
		var top := body.hull.aabb.end.y + 0.3
		for z in [body.hull.aabb.position.z + 1.0, 0.0, body.hull.aabb.end.z - 1.0]:
			var mi := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(1.6, 0.7, 1.6)
			mi.mesh = mesh
			mi.position = Vector3(0.0, top, z)
			holder.add_child(mi)
		var light := OmniLight3D.new()
		light.light_color = Hazard.LAMP_RED
		light.omni_range = 30.0
		light.position = Vector3(0.0, top + 1.0, 0.0)
		holder.add_child(light)
		body.add_child(holder)
		_flashers[vid] = holder
	holder.visible = true
	var u := maxf(since, 0.0)
	# With Reduce flashing a swell that still quickens, a quarter as fast (0.5 to 1.5 a second).
	var level := SignalPalette.pulse_cycles((2.0 * u + u * u) * 0.25) if SignalPalette.reduce_flashing \
		else (1.0 if fposmod(2.0 * u + u * u, 1.0) < 0.5 else 0.0)
	var lit := level > 0.0
	for c in holder.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = Hazard.lamp_material(Hazard.LAMP_RED, lit, level)
		elif c is OmniLight3D:
			(c as OmniLight3D).light_energy = 8.0 * level
			(c as OmniLight3D).light_color = SignalPalette.swap(Hazard.LAMP_RED)

func explode(vehicle_id: String, at: Vector3, _radius := 0.0) -> void:
	var rule: Dictionary = LevelCatalog.BLAST
	var radius := float(rule.throw)
	_fireball(vehicle_id, at, radius)
	PortImpact.burst(self, at + Vector3.UP, PortImpact.Kind.BLAST)
	for p: Node in get_tree().get_nodes_in_group("player"):
		var player := p as Player
		if player == null or not player.alive:
			continue
		var d := level_distance(player.capsule_centre(), at)
		if d <= float(rule.kill):
			player.die("explosion")
			owner_hazards.struck.emit(vehicle_id, "kill")
		elif d <= radius:
			var away := _away(player.capsule_centre() - at)
			player.throw((away * 0.8 + Vector3.UP * 0.6).normalized() * LevelFire.throw_speed(d), self)
			owner_hazards.struck.emit(vehicle_id, "throw")
		elif d <= radius + NEAR:
			owner_hazards.near_miss.emit(vehicle_id)
	for n: Node in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v == null or not is_instance_valid(v) or v.is_queued_for_deletion():
			continue
		if v.has_meta("plan_id") and String(v.get_meta("plan_id")) == vehicle_id:
			continue
		var d := body_distance(v, at)
		if d > float(rule.wreck):
			continue
		v.wreck("explosion")
		_push(v, at, d, radius)
	for group in ["cargo", "hazard_loose"]:
		for n: Node in get_tree().get_nodes_in_group(group):
			var b := n as RigidBody3D
			if b == null or not is_instance_valid(b) or b.is_queued_for_deletion() or b.freeze:
				continue
			var d := level_distance(b.global_position, at)
			if d <= radius:
				_push(b, at, d, radius)

## Metres between two points, level (height left out): how every blast distance is measured.
static func level_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Level metres from a point to the nearest point of a vehicle's body (0 inside its outline).
static func body_distance(v: Vehicle, at: Vector3) -> float:
	var local := v.global_transform.affine_inverse() * at
	var box := v.hull.aabb
	return Vector2(maxf(maxf(box.position.x - local.x, local.x - box.end.x), 0.0),
		maxf(maxf(box.position.z - local.z, local.z - box.end.z), 0.0)).length()

func _push(b: RigidBody3D, at: Vector3, d: float, radius: float) -> void:
	var dir := (_away(b.global_position - at) + Vector3.UP * 0.5).normalized()
	b.apply_central_impulse(dir * b.mass * PUSH_NEAR * clampf(1.0 - d / radius, 0.2, 1.0))

static func _away(d: Vector3) -> Vector3:
	var h := Vector3(d.x, 0.0, d.z)
	return h.normalized() if h.length() > 0.01 else Vector3.FORWARD

func _fireball(vehicle_id: String, at: Vector3, radius: float) -> void:
	var node := Node3D.new()
	node.name = "Fireball"
	add_child(node)
	node.global_position = at + Vector3.UP * 2.0
	# A bright core, a wider flame shell, and a column that climbs: seen over the traffic
	# from 150 m ahead and from the lane beside it.
	var parts: Array = []
	for spec: Array in [[Color(1.0, 0.9, 0.55), 0.55, 12.0], [Color(1.0, 0.5, 0.08), 1.0, 8.0], [Color(0.95, 0.3, 0.05), 0.7, 5.0]]:
		var mi := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mi.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(spec[0] as Color, 1.0)
		mat.emission_enabled = true
		mat.emission = spec[0]
		mat.emission_energy_multiplier = float(spec[2]) * SignalPalette.burst_scale()     # lower with Reduce flashing
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = mat
		mi.scale = Vector3.ONE * float(spec[1])
		node.add_child(mi)
		parts.append([mi, mat, float(spec[1])])
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.omni_range = radius * 6.0
	light.light_energy = 12.0 * SignalPalette.burst_scale()
	light.position = Vector3(0.0, 4.0, 0.0)
	node.add_child(light)
	fireballs.append({"id": vehicle_id, "at": at, "radius": radius, "t": run.clock, "node": node, "parts": parts, "light": light})
	_fireballs()

## Grow to the size of the wreck radius, hold, then fade while a pillar of
## fire climbs out of it, on the plan clock.
func _fireballs() -> void:
	var kept: Array = []
	var full := float(LevelCatalog.BLAST.wreck)
	for f: Dictionary in fireballs:
		var node := f.node as Node3D
		var u := run.clock - float(f.t)
		if u > FIREBALL_LIFE or u < -0.001 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			continue
		var grow := minf(u / FIREBALL_GROW, 1.0)
		var fade := clampf(1.0 - (u - FIREBALL_HOLD) / (FIREBALL_LIFE - FIREBALL_HOLD), 0.0, 1.0)
		var climb := clampf(u / 1.6, 0.0, 1.0)
		var parts: Array = f.parts
		for i in parts.size():
			var mi := parts[i][0] as MeshInstance3D
			var size := lerpf(1.0, full * float(parts[i][2]), grow)
			if i == 2:
				# The pillar: from the ball up to COLUMN_TOP, and it outlasts the ball.
				var tall := lerpf(size, COLUMN_TOP * 0.5, climb)
				mi.scale = Vector3(size * 0.55, tall, size * 0.55)
				mi.position = Vector3(0.0, tall * 0.9, 0.0)
			else:
				mi.scale = Vector3.ONE * size
			(parts[i][1] as StandardMaterial3D).albedo_color.a = fade if i < 2 else sqrt(fade)
		(f.light as OmniLight3D).light_energy = 12.0 * fade * SignalPalette.burst_scale()
		kept.append(f)
	fireballs = kept

func reset() -> void:
	for f: Dictionary in fireballs:
		if is_instance_valid(f.node):
			(f.node as Node3D).free()
	fireballs.clear()
	_flashers.clear()       # their vehicles were removed with the traffic
	warning_ids.clear()
