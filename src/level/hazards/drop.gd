## Drop: a crane holds a heavy load over its lanes and lets it
## fall so it lands exactly as the plan turns the hazard active (fired by an
## event, or each active time of a cycle). Its pieces (LevelAbove.drop_pieces):
## a 12 m container per lane, or one girder across all its lanes. What it does
## to the traffic is the plan's (LevelSim through LevelAbove: whatever is under
## it is crushed and gone, the landed load stays as a stopped prop the lane
## behind stops for); this shows it, kills a runner it falls on ("crushed")
## and builds the landed load's body (safe to stand on).
##
## Warning, for `warn` seconds before the landing: the crane's beacons and the
## spreader's release lamp flash, the load sways, a shadow on the road under
## each piece darkens as it comes (sound falling_whistle). It falls the last
## FALL_TIME seconds, accelerating from the release height. During the fall
## contact follows the visible load. At impact it crushes whoever is below.
##
## Looks: the art (design notes) hz_container_drop_rig (a crane beside the
## road: origin under the load, mast 7.4 m to its side, put beyond the near
## road edge and turned half round for a load right of the middle; `trolley`
## over the piece, `spreader` raised so the load hangs HANG up), hz_container
## and hz_falling_girder (stretched across the lanes). The over-road crane
## uses the yellow yard portal with its trolley above the load.
extends Hazard

## The load's underside while it hangs, and the seconds it takes to fall from there (a slam: quicker than free fall).
const HANG := 4.8
const FALL_TIME := 0.54
## The taller yard portal has room for a visible lowering stroke.
const PORTAL_HIGH := 10.5
const PORTAL_RELEASE := 6.4
const PORTAL_MAST := 10.55
## Hold the impact through the plan step that clears the crushed vehicles.
const KILL_AFTER := 0.1
## Seconds after the landing that its body becomes solid (the plan has taken what it crushed away by then).
const SOLID_AFTER := 0.12
## Rig dimensions in metres, including the gap between the spreader and its load.
const ART_GAP := 0.11
const ART_MAST := 7.4
const ART_CONTAINER := 6.1
const ART_GIRDER := 7.2

var girder := false
var portal := false
var pieces: Array = []
## One load per piece (one for a girder): {node, x, width, tall, spreader, falls}.
var loads: Array = []
var landed: Array[StaticBody3D] = []
var shadows: Array[MeshInstance3D] = []
var fall_time := 0.0
var _landed_now := false
var _drop_t := INF                # the landing time of the drop under way (INF: none)

func _build() -> void:
	girder = String(LevelAbove.param(data, "object")) == "girder"
	portal = String(LevelAbove.param(data, "crane")) == "over"
	pieces = LevelAbove.drop_pieces(run.def, data)
	fall_time = FALL_TIME
	var tall := LevelAbove.GIRDER_TALL if girder else LevelAbove.CONTAINER_TALL
	var groups: Array = []       # [x, width]
	if girder:
		var sp := LevelAbove.span(run.def, data)
		groups.append([(sp.x + sp.y) * 0.5, sp.y - sp.x])
	else:
		for p: Dictionary in pieces:
			groups.append([float(p.x), LevelAbove.CONTAINER_WIDTH])
	for gp: Array in groups:
		var x := float(gp[0])
		var width := float(gp[1])
		var load := {"x": x, "width": width, "tall": tall, "spreader": null, "falls": null}
		load.node = _load_look(self, width)
		_crane(load)
		loads.append(load)
		var body := StaticBody3D.new()
		body.name = "Landed%d" % landed.size()
		body.collision_layer = Layers.WRECKS
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(width, tall, LevelAbove.GIRDER_DEPTH if girder else LevelAbove.CONTAINER_LENGTH)
		cs.shape = shape
		cs.position = Vector3(0.0, tall * 0.5, 0.0)
		cs.disabled = true
		body.add_child(cs)
		_load_look(body, width)
		body.position = Vector3(x, 0.0, 0.0)
		body.visible = false
		add_child(body)
		landed.append(body)
		var sh := box(self, Vector3(width + 0.4, 0.02, (LevelAbove.GIRDER_DEPTH if girder else LevelAbove.CONTAINER_LENGTH) + 0.4), Vector3(x, 0.03, 0.0),
			flat_material(Color(0.0, 0.0, 0.0, 0.6)))
		sh.name = "Shadow"
		shadows.append(sh)
		light_bar(self, Vector3(x, 0.05, (LevelAbove.GIRDER_DEPTH if girder else LevelAbove.CONTAINER_LENGTH) * 0.5 + 0.3), Vector3(width, 0.06, 0.25))
	glow(self, Vector3(0.0, 6.0, 0.0), LAMP_RED, 24.0)
	_pose()

## The load's look, its origin under the middle of its underside.
func _load_look(parent: Node3D, width: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Load"
	parent.add_child(holder)
	var art := model("hz_falling_girder" if girder else "hz_container")
	if art != null:
		if girder:
			art.scale = Vector3(width / ART_GIRDER, 1.0, 1.0)
			art.position = Vector3(0.0, LevelAbove.GIRDER_TALL * 0.5, 0.0)       # the girder's pivot is its middle
		else:
			art.rotation.y = PI * 0.5          # the art is along x: turn it along the road
			art.scale = Vector3(LevelAbove.CONTAINER_LENGTH / ART_CONTAINER, 1.0, 1.0)
		if parent == self:
			var lamps := ["light_end_l", "light_end_r"] if girder else ["light_clearance_l", "light_clearance_r"]
			for part: String in lamps:
				var mi := art.find_child(part, true, false) as MeshInstance3D
				if mi != null:
					mi.set_meta("color", LAMP_AMBER)
					_lamps.append(mi)
		holder.add_child(art)
	elif girder:
		grey_box(holder, Vector3(width, LevelAbove.GIRDER_TALL, LevelAbove.GIRDER_DEPTH), Vector3(0.0, LevelAbove.GIRDER_TALL * 0.5, 0.0))
	else:
		grey_box(holder, Vector3(LevelAbove.CONTAINER_WIDTH, LevelAbove.CONTAINER_TALL, LevelAbove.CONTAINER_LENGTH), Vector3(0.0, LevelAbove.CONTAINER_TALL * 0.5, 0.0))
	return holder

## The side rig has its own winding gear. The portal hangs from higher up.
func _crane(load: Dictionary) -> void:
	var x := float(load.x)
	var left := x <= 0.0
	if portal:
		_portal(load)
		return
	var rig := model("hz_container_drop_rig")
	if rig != null:
		rig.name = "Crane"
		var edge := run.side_edge(float(data.at), -1.0 if left else 1.0) + 1.2
		var mast_x := -edge if left else edge
		var origin := mast_x + ART_MAST if left else mast_x - ART_MAST
		rig.position = Vector3(origin, 0.0, 0.0)
		rig.rotation.y = 0.0 if left else PI
		add_child(rig)
		var trolley := rig.find_child("trolley", true, false) as Node3D
		if trolley != null:
			trolley.position.x = (x - origin) * (1.0 if left else -1.0)
			load.spreader = trolley.find_child("spreader", true, false)
			load.falls = trolley.find_child("falls", true, false)
		for part: Array in [["light_beacon_l", LAMP_RED], ["light_beacon_r", LAMP_RED], ["light_release", LAMP_AMBER]]:
			var mi := rig.find_child(String(part[0]), true, false) as MeshInstance3D
			if mi != null:
				mi.set_meta("color", part[1])
				_lamps.append(mi)
		return

func _portal(load: Dictionary) -> void:
	var rig := get_node_or_null("Crane") as Node3D
	var trolley: Node3D
	if rig == null:
		rig = model("w1_crane_rtg")
		# The mast must clear the adjoining pier too. Keep the hoists
		# and loads in road metres when stretching the portal.
		for lane in run.def.all_lanes():
			if not run.def.upper_of(lane).is_empty() and run.def.lane_height(lane, float(data.at)) > 0.0:
				var edge := absf(run.def.lane_offset(lane)) + LevelCatalog.LANE_WIDTH * 0.5
				rig.scale.x = maxf(rig.scale.x, (edge + 3.0) / PORTAL_MAST)
		rig.name = "Crane"
		add_child(rig)
		# Use the model's actual leg, sill and wheel hulls. Bake the
		# longer span into the points, keeping the physics body unscaled.
		var legs := StaticBody3D.new()
		legs.name = "PortalLegs"
		legs.collision_layer = SCENERY_SOLID
		legs.collision_mask = 0
		add_child(legs)
		for part: Dictionary in Hull.of("w1_crane_rtg").shapes:
			var points := PackedVector3Array()
			for corner: Vector3 in part.corners:
				points.append(rig.transform * corner)
			var convex := ConvexPolygonShape3D.new()
			convex.points = points
			var shape := CollisionShape3D.new()
			shape.shape = convex
			legs.add_child(shape)
		trolley = rig.find_child("trolley", true, false)
		for side: String in ["l", "r"]:
			var lens := rig.find_child("light_beacon_" + side, true, false) as MeshInstance3D
			lens.set_meta("color", LAMP_AMBER)
			_lamps.append(lens)
	else:
		trolley = rig.find_child("trolley", true, false).duplicate()
		rig.add_child(trolley)
	# The port carriages are 4.96 m wide. Fit adjacent ones between
	# lane lines without squeezing the spreaders that grip the loads.
	var width_scale := 0.7 if not girder and pieces.size() > 1 else 1.0
	trolley.scale.x = width_scale / rig.scale.x
	trolley.position.x = float(load.x) / rig.scale.x
	load.spreader = trolley.find_child("spreader", true, false)
	load.falls = trolley.find_child("hoist_lines", true, false)
	load.spreader.scale.x = 1.0 / width_scale
	load.falls.scale.x = 1.0 / width_scale
	for part: String in ["light_cab", "light_sensor"]:
		var lamp_mesh := trolley.find_child(part, true, false) as MeshInstance3D
		if lamp_mesh != null:
			lamp_mesh.set_meta("color", LAMP_AMBER)
			_lamps.append(lamp_mesh)

func _reset() -> void:
	_landed_now = false
	_pose()

## The landing time of the drop that hangs or falls now (INF when none), and
## whether one has landed by now (the plan's prop is there, or a window began).
func _times() -> Array:
	var next := INF
	var down := false
	var clock := run.hazard_clock
	for w: Array in windows(clock):
		var land := float(w[0])
		if land <= clock:
			down = true
		elif land < next:
			next = land
	if not down and run.sim != null and not pieces.is_empty():
		down = not run.sim.find("%s.%d" % [id, int(pieces[0].lane)]).is_empty()
	return [next, down]

func _pose() -> void:
	if loads.is_empty():
		return
	var tm := _times()
	var next := float(tm[0])
	var down := bool(tm[1])
	var clock := run.hazard_clock
	var u := next - clock            # seconds to the landing
	_drop_t = next if u <= float(data.warn) + 0.001 else INF
	var charge := clampf(1.0 - (u - fall_time) / maxf(float(data.warn) - fall_time, 0.01), 0.0, 1.0)
	var release := PORTAL_RELEASE if portal else HANG
	var high := PORTAL_HIGH if portal else HANG
	var hoist := lerpf(high, release, smoothstep(0.0, 1.0, charge))
	if down and _drop_t == INF:
		hoist = lerpf(release, high, smoothstep(0.0, 1.6, clock - _last_landing(clock)))
	var fall := clampf(1.0 - u / fall_time, 0.0, 1.0)
	var y := hoist * (1.0 - fall * fall)
	var sway := 0.045 * sin(PI * charge) * sin(clock * 5.0)
	var hanging := not down or _drop_t < INF
	for i in loads.size():
		var load: Dictionary = loads[i]
		var node := load.node as Node3D
		node.visible = hanging
		node.position = Vector3(float(load.x), y, 0.0)
		node.rotation.z = sway
		var spreader := load.spreader as Node3D
		if spreader != null:
			var trolley := spreader.get_parent() as Node3D
			spreader.position.y = hoist + float(load.tall) + (0.0 if portal else ART_GAP) - trolley.position.y
			spreader.rotation.z = sway
			var falls := load.falls as Node3D
			if falls != null:
				if portal:
					falls.scale.y = (falls.position.y - spreader.position.y - 0.7) / 1.37
				else:
					falls.scale.y = maxf((-spreader.position.y - 0.31) / 1.69, 0.05)
		var solid_now := down and clock >= _last_landing(clock) + SOLID_AFTER
		landed[i].visible = down
		(landed[i].get_child(0) as CollisionShape3D).disabled = not solid_now
	if down and not _landed_now and clock - _last_landing(clock) < 0.1:
		for body in landed:
			PortImpact.burst(self, body.global_position + Vector3.UP * 0.3, PortImpact.Kind.DROP)
	_landed_now = down
	for sh in shadows:
		sh.visible = _drop_t < INF
		(sh.mesh as BoxMesh).size.y = 0.02
		sh.material_override = flat_material(Color(0.0, 0.0, 0.0, snappedf(0.25 + 0.5 * charge, 0.05)))

func _last_landing(clock: float) -> float:
	var best := -INF
	for w: Array in windows(clock):
		if float(w[0]) <= clock:
			best = maxf(best, float(w[0]))
	return best if best > -INF else -INF

func _warning(_player: Player) -> bool:
	return _drop_t < INF

## The falling load and the landed prop share the same footprint.
func volumes() -> Array:
	var out: Array = []
	var clock := run.hazard_clock
	var land := _drop_t if _drop_t < INF else _last_landing(clock)
	if land == -INF or clock < land - fall_time or clock > land + KILL_AFTER:
		return out
	var depth := LevelAbove.GIRDER_DEPTH if girder else LevelAbove.CONTAINER_LENGTH
	for load: Dictionary in loads:
		var bottom := (load.node as Node3D).position.y if clock < land else 0.0
		out.append({"xform": global_transform, "effect": "kill", "reason": "crushed", "key": "drop%.2f" % land,
			"box": AABB(Vector3(float(load.x) - float(load.width) * 0.5, bottom, -depth * 0.5), Vector3(float(load.width), float(load.tall), depth))})
	return out

## A thin girder can already be below a van's roof by the time the rider
## reaches it. The vehicle under those feet is being crushed too. Only
## grounded riders share that contact, so jumping above a load stays safe.
func _distance(player: Player, v: Dictionary) -> float:
	var bounds: AABB = v.box
	if player.on_ground and player.ground is Vehicle and not player.ground.has_meta("upper"):
		bounds.end.y = maxf(bounds.end.y, HANG)
	return capsule_distance(player, v.xform, bounds)
