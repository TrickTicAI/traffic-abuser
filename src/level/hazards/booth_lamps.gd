## Booth lamps: the signals of a toll plaza, and the booths, islands and
## breakaway booms that go with them. Its lanes go green in turns on the plan
## clock (LevelQueue.lamp); the queues obey them through their flows' `queue`
## behaviour, so this node only shows the plan's state. `at` is the stop line.
##
## For each of its lanes: a lamp on the booth just past the line, a lamp bar
## `bar_height` up on the face the queue looks at, a strip on the roof at the
## far edge for whoever stands on the canopy (it shortens as the green runs
## out), and a boom `boom` metres past the line that the first vehicle of each
## green breaks through (the fault holds it down). A lane of the road it does
## not cover is a closed booth: a steady red cross.
##
## Booths, islands and booms have no collision, so no vehicle ever touches
## them; booths and islands end the attempt on touch, like the road they stand
## on. The booms are looks and a signal (`boom_broken`) for sound.
extends Hazard

signal boom_broken(lane: int)
signal lane_opened(at: Vector3)

const GREEN := Color(0.15, 1.0, 0.35)
const AMBER := Color(1.0, 0.62, 0.05)
const RED := Color(1.0, 0.12, 0.08)
const ISLAND := 0.5              # an island's width, on the line between two lanes
const BOOTH := Vector3(0.9, 2.6, 4.0)
const BOOM_HEIGHT := 1.0

## Per lane: {lane, x, covered, lamps: [MeshInstance3D], strip: MeshInstance3D, boom: Node3D, down: bool}
var booths: Array = []
var _kill: Array[AABB] = []
var _debris: Array = []          # [node, plan time it was thrown]
var _glyph_palette := -1         # SignalPalette.revision the art's glyphs were coloured for

func _build() -> void:
	var depth := float(params.boom)
	var booth_at := float(params.booth)
	var bar_y := float(params.bar_height)
	var half := LevelCatalog.LANE_WIDTH * 0.5
	var all: Array = run.def.all_lanes().filter(func(l: int) -> bool: return run.def.upper_of(l).is_empty())
	for l: int in all:
		var x := run.def.lane_offset(float(l))
		var covered := false
		for own: Variant in data.lanes:
			covered = covered or int(own) == l
		var entry := {"lane": l, "x": x, "covered": covered, "lamps": [], "strip": null, "boom": null, "down": true}
		# Modular bays let any lane release, including the centre lane.
		var bay := model("w1_toll_bay")
		bay.position = Vector3(x, bar_y - 5.0, -(depth + booth_at) * 0.5)
		add_child(bay)
		entry.signals = []
		_signals(entry, bay, "light_bar_")
		entry.strip = _lens(Vector3(2.8, 0.06, 0.7), Vector3(x, bar_y + 0.16, -depth + 0.6))
		entry.lamps.append(entry.strip)
		entry.full_scale = entry.strip.scale.x
		var gate := model("w1_toll_boom")
		gate.position = Vector3(x, 0, -depth)
		add_child(gate)
		if covered:
			entry.boom = gate.find_child("boom", true, false)
		else:
			# A closed lane must be legible even to a rider who cannot see red.
			for turn: float in [-0.7, 0.7]:
				var cross := _lens(Vector3(2.4, 0.22, 0.12), Vector3(x, bar_y - 1.2, -booth_at + 0.3))
				cross.rotation.z = turn
				cross.material_override = lamp_material(RED, true)
		booths.append(entry)
	# Each booth repeats the signal of the lane immediately to its left.
	for i in all.size() + 1:
		var x := run.def.lane_offset(float(all[0])) - half + float(i) * LevelCatalog.LANE_WIDTH
		var island := model("w1_toll_island")
		# The model's cabin is 0.95 m ahead of the island centre.
		island.position = Vector3(x, 0.0, -booth_at - 0.5 * BOOTH.z - 0.95)
		add_child(island)
		_signals(booths[maxi(i - 1, 0)], island, "light_")
		_kill.append(AABB(Vector3(x - ISLAND * 0.5, 0.0, -depth - 2.0), Vector3(ISLAND, 0.35, depth + 6.0)))
		_kill.append(AABB(Vector3(x - BOOTH.x * 0.5, 0.0, -booth_at - BOOTH.z), BOOTH))

	for entry: Dictionary in booths:
		_set_signal(entry, "red")

func _signals(entry: Dictionary, art: Node3D, prefix: String) -> void:
	var parts := {}
	for key: String in ["go", "stop", "wait"]:
		parts[key] = art.find_child(prefix + key, true, false)
	entry.signals.append(parts)

## The art's glyphs (an arrow for go, a bar for wait, a cross for stop) keep
## their own lit materials in the normal palette and take the colour-blind
## palette's go, warn and danger when that is on.
func _tint_glyphs() -> void:
	_glyph_palette = SignalPalette.revision
	var colours := {"go": GREEN, "wait": AMBER, "stop": RED}
	for entry: Dictionary in booths:
		for parts: Dictionary in entry.get("signals", []):
			for key: String in parts:
				var mi := parts[key] as MeshInstance3D
				if mi == null or mi.mesh == null:
					continue
				for i in mi.mesh.get_surface_count():             # the LED surface (toll_*_led), not the graphite matrix
					var m := mi.mesh.surface_get_material(i)
					if m != null and m.resource_name.ends_with("_led"):
						mi.set_surface_override_material(i, null if SignalPalette.mode == "normal" else lamp_material(colours[key], true))

func _set_signal(entry: Dictionary, light: String) -> void:
	if entry.get("shown", "") == light:
		return
	entry.shown = light
	for parts: Dictionary in entry.signals:
		parts.go.visible = light == "green"
		parts.stop.visible = light == "red"
		parts.wait.visible = light == "amber"

func _lens(size: Vector3, at: Vector3) -> MeshInstance3D:
	var mi := FleetLights.lens(at, size, lamp_material(RED, false))
	add_child(mi)
	return mi

func _reset() -> void:
	for d: Array in _debris:
		if is_instance_valid(d[0]):
			(d[0] as Node).queue_free()
	_debris.clear()
	for b: Dictionary in booths:
		b.erase("previous_light")
		b.down = true
		if b.boom != null:
			(b.boom as Node3D).visible = true

## "green", "amber" or "red" for a lane right now ("red" for a closed booth).
## On the plan clock, not the hazards' clock: the lamps are traffic control
## and the queues obey them, and traffic is not held by a Freeze.
func lamp_of(lane: int) -> String:
	return LevelQueue.lamp(data, lane, run.clock)

func _warning(_player: Player) -> bool:
	return false

func _pose() -> void:
	if _glyph_palette != SignalPalette.revision:
		_tint_glyphs()
	for b: Dictionary in booths:
		if not bool(b.covered):
			continue
		var lane := int(b.lane)
		var light := lamp_of(lane)
		# Only the actual transition, never a checkpoint restored on green.
		if light == "green" and b.get("previous_light", light) != light:
			lane_opened.emit(to_global(Vector3(b.x, params.bar_height, -float(params.booth))))
		b.previous_light = light
		_set_signal(b, light)
		var color := GREEN if light == "green" else (AMBER if light == "amber" else RED)
		for mi: MeshInstance3D in b.lamps:
			mi.material_override = lamp_material(color, true)
		# The roof strip is a countdown: full at the start of a green, gone at its end.
		var share := LevelQueue.green_left(data, lane, run.clock) / maxf(float(data.active), 0.01) if light == "green" else 1.0
		(b.strip as MeshInstance3D).scale.x = float(b.full_scale) * clampf(share, 0.08, 1.0)
		_boom(b, light)

## The boom of a lane: down until a vehicle drives through it, back down once
## the lamp is red and nothing stands in its place.
func _boom(b: Dictionary, light: String) -> void:
	var at := float(data.at) + float(params.boom)
	var through := false
	var moving := false
	for vid: String in run.bodies:
		var body := run.body_of(vid)
		if body == null or body.has_meta("fixture") or absf(body.side - float(b.x)) > LevelCatalog.LANE_WIDTH * 0.5:
			continue
		if body.s + body.half_length >= at and body.s - body.half_length <= at:
			through = true
			moving = moving or body.speed > 0.5
	if bool(b.down) and through and moving:
		b.down = false
		(b.boom as Node3D).visible = false
		_throw_debris(b)
		boom_broken.emit(int(b.lane))
	elif not bool(b.down) and not through and light == "red":
		b.down = true
		(b.boom as Node3D).visible = true
	for i in range(_debris.size() - 1, -1, -1):
		if run.clock - float(_debris[i][1]) > 4.0 or not is_instance_valid(_debris[i][0]):
			if is_instance_valid(_debris[i][0]):
				(_debris[i][0] as Node).queue_free()
			_debris.remove_at(i)

## The broken boom: a few striped pieces thrown up over the canopy's edge (so
## the break is seen from the queue's side and from the roof) and out to the
## shoulders. They touch nothing but the road, so no vehicle and no runner
## ever meets one.
func _throw_debris(b: Dictionary) -> void:
	var out := signf(float(b.x)) if absf(float(b.x)) > 0.1 else 1.0
	for i in 4:
		var piece := RigidBody3D.new()
		piece.collision_layer = 0
		piece.collision_mask = Layers.DEADLY
		piece.mass = 4.0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.85, 0.24, 0.2)
		cs.shape = shape
		piece.add_child(cs)
		box(piece, shape.size, Vector3.ZERO, stripe_material())
		add_child(piece)
		piece.position = Vector3(float(b.x) + (float(i) - 1.5) * 0.8, BOOM_HEIGHT, -float(params.boom))
		var world := global_transform.basis
		piece.linear_velocity = world * Vector3(out * (2.5 + float(i)), 10.0 + float(i % 2) * 2.0, -10.0 - float(i))
		piece.angular_velocity = Vector3(3.0 + float(i), 7.0, 2.0 * float(i))
		piece.reset_physics_interpolation()
		_debris.append([piece, run.clock])

func volumes() -> Array:
	var out: Array = []
	for i in _kill.size():
		out.append({"xform": global_transform, "box": _kill[i], "effect": "kill", "reason": "road", "key": "booth%d" % i})
	return out
