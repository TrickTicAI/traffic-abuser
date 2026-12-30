## A boulder (hazard type `falling_object`): the game's side of LevelRocks.
## The plan decides when each boulder lands, on what, what it wrecks and what
## stays; this node shows it on the plan clock and does to the runner what the
## plan says a runner there suffers.
##
## From the release (the hazard's `warn` before an impact): a lit red ring and
## a shadow on the target (on a latched vehicle's roof, moving with it), and
## the rock shaking in a puff of dust at the cliff's edge for `rattle`
## seconds; then it falls (the rest of the warning) onto the target, leading
## a moving one so it meets the roof. At the impact a runner touching the rock
## dies, one within LevelRocks.THROW metres of the impact point is thrown
## (9 m/s out, 5 up), and the vehicle it hits is wrecked. Rocks the plan keeps
## (a chute's rock in its lane, a latched rock on its wreck, the Big One
## rolling across) are solid and deadly to touch.
##
## Model `w2_boulder` by path (design notes: 3.0 m across, origin at the
## centre; x1.5 for the Big One), or a grey sphere of the same size.
##
## Read from a roof (the ring lies flat and is thin at a distance): the ring is
## thick and pulses, a red light column stands over the target from the
## release, and the impact throws a dust cloud that hangs for DUST_TIME. Where
## the rock comes from hangs the release net (`w2_rock_net`, its warning lamp
## lit while it drops). A rolling boulder rings every lane it will cross, each
## ring lit while the rock is on its way to that lane.
extends Hazard

const ROCK_GREY := Color(0.5, 0.42, 0.36)
const SHADOW := Color(0.05, 0.03, 0.02, 0.55)
const DUST := Color(0.72, 0.58, 0.42, 0.45)
const RING_WIDTH := 0.6
const SHAKE := 0.18
## The light column over a target: its height (m) and radius (m).
const COLUMN := 14.0
const COLUMN_R := 0.22
## The ring's pulse: how much it grows (fraction) and how fast (rad/s).
const PULSE := 0.2
const PULSE_RATE := 11.0
## The impact's dust: how long it hangs (s) and how wide it grows (radii).
const DUST_TIME := 1.6
const DUST_GROW := 3.5
## The release net hangs this far beyond the release point (m) toward the cliff.
const NET_BACK := 3.6

var r := 1.5
var aim := "chute"
## Drops showing now, by window key: {rock, ring, shadow, dust, release (Vector3), impact}.
var drops := {}
## Impact keys whose impact has been dealt with.
var _done := {}
## Plan rock id -> the solid rock the plan keeps (a chute's, a latched one on its wreck, a rolling one).
var _kept := {}
## Dust clouds of impacts: [{node, t0}].
var _clouds: Array = []
## A chute's fixed release net (built on the first pose), and its warning lamp part.
var _net: Node3D = null
var _net_lamp: Node3D = null
## A rolling boulder's lane rings (lane -> ring), shown from its release.
var _lane_rings := {}

func _build() -> void:
	r = LevelRocks.radius(data)
	aim = LevelRocks.aim(data)

## The art rock, or a grey sphere `r` in radius; origin at its centre.
func _rock_look(parent: Node3D) -> Node3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	var art := model("w2_boulder")
	if art != null:
		art.scale = Vector3.ONE * (r / 1.5)
		holder.add_child(art)
	else:
		var mi := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = r
		mesh.height = r * 2.0
		mesh.radial_segments = 12
		mesh.rings = 6
		mi.mesh = mesh
		mi.material_override = flat_material(ROCK_GREY)
		holder.add_child(mi)
	return holder

func _disc(radius_m: float, color: Color, glow_energy := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius_m
	mesh.bottom_radius = radius_m
	mesh.height = 0.04
	mesh.radial_segments = 24
	mi.mesh = mesh
	mi.material_override = flat_material(color, glow_energy)
	add_child(mi)
	return mi

func _ring_mesh() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = r + 0.4
	torus.outer_radius = r + 0.4 + RING_WIDTH
	mi.mesh = torus
	mi.scale = Vector3(1.0, 0.5, 1.0)
	mi.material_override = lamp_material(LAMP_RED, true)
	add_child(mi)
	return mi

## A thin red light column standing on a target, seen over the roofs.
func _column() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = COLUMN_R * 0.4
	mesh.bottom_radius = COLUMN_R
	mesh.height = COLUMN
	mesh.radial_segments = 8
	mi.mesh = mesh
	mi.material_override = lamp_material(LAMP_RED, true)
	add_child(mi)
	return mi

## The release net over a release point (world), or null without the art.
func _net_at(release: Vector3) -> Node3D:
	var art := model("w2_rock_net")
	if art == null:
		return null
	add_child(art)
	var right := run.road.path.right(run.road.track_s(release, float(data.at)))
	# The art's road side is -x: turn it so its x is the road's right, the stones over the release.
	art.global_transform = Transform3D(Basis(right, _up(), right.cross(_up())), release + right * NET_BACK + _up() * r)
	return art

func _net_lamp_of(net: Node3D) -> Node3D:
	return net.find_child("light_warn", true, false) as Node3D if net != null else null

## The dust an impact throws up at `at` (world): it grows and hangs, then goes.
func _cloud(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 1.2
	mesh.radial_segments = 12
	mesh.rings = 4
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = DUST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	add_child(mi)
	mi.global_position = at
	_clouds.append({"node": mi, "t0": run.clock})

func _pose_clouds() -> void:
	var kept: Array = []
	for c: Dictionary in _clouds:
		var mi := c.node as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var u := (run.clock - float(c.t0)) / DUST_TIME
		if u >= 1.0 or u < 0.0:
			mi.queue_free()
			continue
		var k := 1.0 + (DUST_GROW - 1.0) * sqrt(u)
		mi.scale = Vector3(k, 0.6 + 0.6 * u, k)
		(mi.material_override as StandardMaterial3D).albedo_color = Color(DUST, DUST.a * (1.0 - u))
		kept.append(c)
	_clouds = kept

func _reset() -> void:
	for d: Dictionary in drops.values():
		_free_drop(d)
	drops.clear()
	for n: Variant in _kept.values():
		if is_instance_valid(n):
			(n as Node).free()
	_kept.clear()
	_done.clear()
	for c: Dictionary in _clouds:
		if is_instance_valid(c.node):
			(c.node as Node).free()
	_clouds.clear()
	for n: Variant in _lane_rings.values():
		if is_instance_valid(n):
			(n as Node).free()
	_lane_rings.clear()
	# An impact before the restart's moment has happened: the plan holds what it left.
	for w: Array in windows(run.hazard_clock):
		if float(w[0]) <= run.hazard_clock:
			_done[String(w[2])] = true

func _free_drop(d: Dictionary) -> void:
	for k: String in ["rock", "ring", "shadow", "dust", "column", "net"]:
		if is_instance_valid(d.get(k)):
			(d[k] as Node).free()

# ---- where things are ---------------------------------------------------------------

func _road_point(s: float, side: float) -> Vector3:
	return run.road.frame(s, side).origin

func _up() -> Vector3:
	return global_transform.basis.y

## The plan vehicle a latched boulder targets ({} when gone).
func _target_plan() -> Dictionary:
	return run.sim.find(LevelRocks.target(run.sim, data)) if run.sim != null else {}

## Where the boulder lands if it landed now: the top of its target in world space.
func _target_point() -> Vector3:
	match aim:
		"latched":
			var vid := LevelRocks.target(run.sim, data)
			var body := run.body_of(vid)
			if body != null:
				return body.global_transform * Vector3(0.0, body.hull.aabb.end.y, 0.0)
			var v := _target_plan()
			if not v.is_empty():
				return _road_point(float(v.s), float(v.side)) + _up() * float(LevelCatalog.VEHICLES[String(v.kind)].top)
		"rolling":
			return _road_point(float(data.at), run.def.lane_offset(float(run.plan.lanes)) + LevelRocks.SHOULDER)
	return _road_point(float(data.at), run.def.lane_offset(float(data.lanes[0])))

## Where the target will be at the impact, by its speed now (a latched boulder
## leads its vehicle): road distance and side.
func _predicted(t_left: float) -> Vector2:
	if aim == "latched":
		var vid := LevelRocks.target(run.sim, data)
		var body := run.body_of(vid)
		if body != null:
			var place := run.place_of(body)
			return Vector2(place.x + body.speed * t_left, place.y)
		var v := _target_plan()
		if not v.is_empty():
			return Vector2(float(v.s) + float(v.v) * t_left, float(v.side))
	var p := run.road.track_s(_target_point(), float(data.at))
	return Vector2(p, run.road.side_at(_target_point(), p))

## The drops showing now: [impact time, key] with the impact still ahead (within the warning).
func _pending() -> Array:
	var out: Array = []
	var now := run.hazard_clock
	for w: Array in windows(now):
		var t := float(w[0])
		if not _done.has(String(w[2])) and t > now - 0.0001 and t - float(data.warn) <= now:
			out.append([t, String(w[2])])
	return out

# ---- every tick ---------------------------------------------------------------------

func _pose() -> void:
	if run.sim == null:
		return
	var now := run.hazard_clock
	var showing := {}
	var warn := float(data.warn)
	var rattle := LevelRocks.rattle(data)
	var fall := maxf(warn - rattle, 0.01)
	for p: Array in _pending():
		var key := String(p[1])
		showing[key] = true
		if not drops.has(key):
			# The release: the rock appears at the cliff above where the target will be.
			var aim_at := _predicted(float(p[0]) - now)
			var release := _road_point(aim_at.x, run.def.lane_offset(float(run.plan.lanes)) + LevelRocks.CLIFF_SIDE) + _up() * LevelRocks.CLIFF_HEIGHT
			drops[key] = {"rock": _rock_look(self), "ring": _ring_mesh(), "shadow": _disc(r, SHADOW), "dust": _disc(r * 1.6, DUST), "release": release,
				"column": _column() if aim != "rolling" else null, "net": _net_at(release) if aim == "latched" else null}
		var d: Dictionary = drops[key]
		var since := now - (float(p[0]) - warn)
		var target := _target_point()
		var rock := d.rock as Node3D
		var dust := d.dust as Node3D
		if since < rattle:
			var shake := Vector3(sin(since * 53.0), absf(sin(since * 37.0)), cos(since * 47.0)) * SHAKE
			rock.global_position = (d.release as Vector3) + shake
			dust.visible = true
			dust.global_position = (d.release as Vector3) + _up() * (r * 0.2 + 0.4 * fposmod(since * 3.0, 1.0))
		else:
			var u := clampf((since - rattle) / fall, 0.0, 1.0)
			var rel: Vector3 = d.release
			var flat := rel.lerp(target, u)
			var drop_y := lerpf(rel.y, target.y + r, u * u)
			rock.global_position = Vector3(flat.x, drop_y, flat.z)
			rock.rotate_x(0.08)
			dust.visible = false
		var lit := flash_on(3.0 + 3.0 * clampf(since / warn, 0.0, 1.0))
		var ring := d.ring as MeshInstance3D
		ring.global_position = target + _up() * 0.12
		ring.material_override = lamp_material(LAMP_RED, lit)
		var pulse := 1.0 + PULSE * (0.5 + 0.5 * sin(since * PULSE_RATE))
		ring.scale = Vector3(pulse, 0.5, pulse)
		var column := d.get("column") as MeshInstance3D
		if is_instance_valid(column):
			column.global_position = target + _up() * (COLUMN * 0.5 + 0.1)
			column.material_override = lamp_material(LAMP_RED, lit or since > warn - 1.0)
			column.visible = since < warn - 0.05
		var net := d.get("net") as Node3D
		if is_instance_valid(net):
			var nl := _net_lamp_of(net)
			if nl != null:
				nl.visible = lit
		var shadow := d.shadow as Node3D
		shadow.global_position = target + _up() * 0.05
		var grow := clampf(since / warn, 0.0, 1.0)
		shadow.scale = Vector3(0.35 + 0.65 * grow, 1.0, 0.35 + 0.65 * grow)
	for key: String in drops.keys():
		if not showing.has(key):
			_free_drop(drops[key])
			drops.erase(key)
	_pose_net(not drops.is_empty())
	_pose_lane_rings()
	_pose_clouds()
	_pose_kept()

## A chute's net on the cliff over its lane point: always there, its lamp flashing while a rock drops.
func _pose_net(dropping: bool) -> void:
	if aim != "chute":
		return
	if _net == null:
		var release := _road_point(float(data.at), run.def.lane_offset(float(run.plan.lanes)) + LevelRocks.CLIFF_SIDE) + _up() * LevelRocks.CLIFF_HEIGHT
		_net = _net_at(release)
		_net_lamp = _net_lamp_of(_net)
		if _net == null:
			_net = Node3D.new()      # no art: nothing to show, and no second try
			add_child(_net)
	if _net_lamp != null:
		_net_lamp.visible = dropping and flash_on()

## A rolling boulder: from its release, a ring on every lane at its line, lit
## from the release until the rock has rolled past that lane.
func _pose_lane_rings() -> void:
	if aim != "rolling":
		return
	var live := not drops.is_empty()
	var side_now := INF
	for rr: Dictionary in run.sim.rocks.rolling:
		if String(rr.hazard) == id:
			var at := LevelRocks.rolling_at(run.sim, String(rr.id), run.hazard_clock)
			if not at.is_empty():
				live = true
				side_now = float(at[1])
	for l in range(1, run.plan.lanes + 1):
		var c := run.def.lane_offset(float(l))
		var on := live and c < side_now + r
		if on and not _lane_rings.has(l):
			var ring := _ring_mesh()
			ring.global_position = _road_point(float(data.at), c) + _up() * 0.12
			_lane_rings[l] = ring
		if _lane_rings.has(l):
			var ring := _lane_rings[l] as MeshInstance3D
			if not on:
				ring.queue_free()
				_lane_rings.erase(l)
			else:
				ring.material_override = lamp_material(LAMP_RED, flash_on(6.0))
				var pulse := 1.0 + PULSE * (0.5 + 0.5 * sin(run.clock * PULSE_RATE))
				ring.scale = Vector3(pulse, 0.5, pulse)

## The rocks the plan keeps: each one solid where the plan has it.
func _pose_kept() -> void:
	var want := {}
	for v: Dictionary in run.sim.vehicles:
		if v.has("gone"):
			continue
		if String(v.get("hazard", "")) == id and String(v.kind) == "boulder":
			want[String(v.id)] = _road_point(float(v.s), float(v.side)) + _up() * r
		elif String(v.get("rock", "")) == id:
			var body := run.body_of(String(v.id))
			var top := body.global_transform * Vector3(0.0, body.hull.aabb.end.y + r * 0.7, 0.0) if body != null \
				else _road_point(float(v.s), float(v.side)) + _up() * (float(LevelCatalog.VEHICLES[String(v.kind)].top) + r * 0.7)
			want["on:" + String(v.id)] = top
	for rr: Dictionary in run.sim.rocks.rolling:
		if String(rr.hazard) != id:
			continue
		var at := LevelRocks.rolling_at(run.sim, String(rr.id), run.hazard_clock)
		if not at.is_empty():
			want[String(rr.id)] = _road_point(float(at[0]), float(at[1])) + _up() * r
	for rid: String in _kept.keys():
		if not want.has(rid):
			if is_instance_valid(_kept[rid]):
				(_kept[rid] as Node).queue_free()
			_kept.erase(rid)
	for rid: String in want:
		if not _kept.has(rid) or not is_instance_valid(_kept[rid]):
			_kept[rid] = _solid_rock(rid)
			if rid.begins_with("on:"):
				# A rock riding its wreck does not push it about (it is moved onto it every tick);
				# the wreck under it kills by the plan (LevelRocks.kills) and by volumes().
				(_kept[rid] as StaticBody3D).collision_layer = 0
		var body := _kept[rid] as Node3D
		var before := body.global_position
		body.global_position = want[rid]
		if aim == "rolling":
			# It rolls: turn about the road's direction by the distance it moved.
			var moved := (body.global_position - before).length()
			if moved < 2.0:
				body.rotate(global_transform.basis.z, moved / r)

func _solid_rock(rid: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Rock_" + rid.replace(".", "_").replace("#", "_").replace(":", "_")
	body.collision_layer = Layers.HAZARDS
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = r
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	_rock_look(body)
	return body

func _warning(_player: Player) -> bool:
	return not drops.is_empty()

## The wrecks this boulder hit are knocked off the road's edge as the plan has
## it (LevelRocks._slide): their bodies are driven sideways at the plan's rate,
## braking along the road as a plan wreck does, and handed back (gone) once over
## the edge.
func _push_wrecks(dt: float) -> void:
	var why := "hit by boulder %s" % id
	for v: Dictionary in run.sim.vehicles:
		if not v.has("shove") or v.has("gone") or not String(v.get("why", "")).begins_with(why):
			continue
		var body := run.body_of(String(v.id))
		if body == null or not body.is_wreck:
			continue
		# Through the edge posts and kerb of the scenery: its hull touches nothing but
		# vehicles now (its wheels still stand on the road until it is over the edge).
		body.collision_mask = Layers.VEHICLE_BODIES | Layers.PLAYER
		var right := run.road.path.right(body.s)
		var fwd := run.road.path.forward(body.s)
		var off := float(v.shove) - body.side
		if absf(off) < 0.3:
			run._release(v, body)
			v.gone = "knocked off the road"
			continue
		var along := maxf(body.linear_velocity.dot(fwd) - LevelSim.BRAKE * dt, 0.0)
		var up := body.linear_velocity.dot(_up())
		body.linear_velocity = fwd * along + right * signf(off) * LevelRocks.SHOVE_RATE + _up() * minf(up, 0.0)

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	if run.sim == null:
		return
	_push_wrecks(dt)
	var now := run.hazard_clock
	for w: Array in windows(now):
		var key := String(w[2])
		if _done.has(key) or float(w[0]) > now:
			continue
		_done[key] = true
		if now - float(w[0]) < 0.5:
			_cloud(_target_point() + _up() * r * 0.5)
			_impact(player)

## The moment it lands: the runner, and the vehicle under it.
func _impact(player: Player) -> void:
	# The vehicle it hits is wrecked by the plan on its next step (LevelRocks), which the game
	# follows (and _push_wrecks slides it to the shoulder the plan sends it to).
	var at := _target_point()
	var audio := Audio.shared()
	if audio != null:
		audio.play("impact_rock", {"at": at})
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	var centre := player.capsule_centre()
	var away := centre - at
	away -= _up() * away.dot(_up())
	var d := (centre - (at + _up() * r)).length()
	if d <= r + Player.RADIUS + 0.2:
		player.die("boulder")
		owner_hazards.struck.emit(id, "kill")
	elif away.length() <= LevelRocks.THROW:
		var out := away.normalized() if away.length() > 0.1 else -global_transform.basis.z
		player.throw(out * LevelRocks.THROW_OUT + _up() * LevelRocks.THROW_UP, self)
		owner_hazards.struck.emit(id, "throw")

## What kills now: the falling rocks and the rocks the plan keeps.
func volumes() -> Array:
	var out: Array = []
	var half := Vector3.ONE * r * 0.85
	for key: String in drops:
		var rock := (drops[key] as Dictionary).rock as Node3D
		if is_instance_valid(rock):
			out.append({"xform": Transform3D(Basis(), rock.global_position), "effect": "kill", "reason": "boulder", "key": key,
				"box": AABB(-half, half * 2.0)})
	for rid: String in _kept:
		var body := _kept[rid] as Node3D
		if is_instance_valid(body):
			out.append({"xform": Transform3D(Basis(), body.global_position), "effect": "kill", "reason": "boulder", "key": rid,
				"box": AABB(-half, half * 2.0)})
	return out

## For the bot: where each boulder will come down and when (BotWorld.drops):
## {id, a0, a1 (road distance), lo, hi (side), t (seconds from now)}. A
## rolling one lists each lane it will cross, at the time it gets there.
func bot_drops() -> Array:
	var out: Array = []
	var now := run.hazard_clock
	var reach := LevelRocks.THROW - 1.3
	for p: Array in _pending():
		var t := float(p[0]) - now
		if aim == "rolling":
			_rolling_lanes(out, float(data.at), run.def.lane_offset(float(run.plan.lanes)) + LevelRocks.SHOULDER, t)
			continue
		var at := _predicted(t)
		out.append({"id": id, "a0": at.x - reach, "a1": at.x + reach, "lo": at.y - reach, "hi": at.y + reach, "t": t})
	for rr: Dictionary in run.sim.rocks.rolling:
		if String(rr.hazard) == id:
			var at := LevelRocks.rolling_at(run.sim, String(rr.id), now)
			if not at.is_empty():
				_rolling_lanes(out, float(at[0]), float(at[1]), 0.0)
	return out

func _rolling_lanes(out: Array, s: float, side: float, t0: float) -> void:
	var speed := float(LevelRocks.param(data, "roll"))
	for l in range(1, run.plan.lanes + 1):
		var c := run.def.lane_offset(float(l))
		if c > side + r:
			continue
		var t := t0 + maxf(side - c, 0.0) / speed
		out.append({"id": id, "a0": s - r - 1.0, "a1": s + r + 1.0, "lo": c - LevelCatalog.LANE_WIDTH * 0.5, "hi": c + LevelCatalog.LANE_WIDTH * 0.5, "t": t})
