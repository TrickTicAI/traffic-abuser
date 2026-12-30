## A collapse wave (hazard type `collapse_wave`): the game's side of
## LevelCollapse. The road from the hazard's `at` to its `to` is a gap in the
## road (LevelRun.build), and each segment over it is a solid slab on the
## road's own layer, so trucks drive on it and the runner dies touching it as
## on any road. Everything follows the plan's hazard clock: a restart puts every
## segment back the way the plan has it.
##
## A segment `warn` seconds before it drops: its crack shows (fx_crack), dust
## pours off it (fx_dust), it sags `sag` metres and creaks. At the drop its
## body lets go (what stands on it falls by the physics) and its look falls
## away, tilting, with a crash. The art is `model` (assets/models/<model>.glb:
## origin at road centre on the upstream joint, the deck 40 m toward -z with
## its top at y 0, children fx_crack and fx_dust hidden at rest); without the
## file a grey slab of the same footprint stands in, with a glowing crack and
## a dust emitter. Piers stand under each joint and stay.
##
## The direction marker: direction_marker() says where the wave's edge is and
## how soon it reaches the runner, for a marker on the screen's edge.
extends Hazard

const SLAB := 1.2               # metres thick, below the road's top
const PIER := 26.0              # how far the piers go down
const ASPHALT := Color(0.2, 0.2, 0.22)
const CRACK := Color(1.0, 0.45, 0.1)
const FALL_G := 9.8
const SHOW_FALL := 5.0          # seconds a dropped segment's look is shown falling

var segments: Array = []        # [{span, root, look, body, shape, crack, dust, state, art}]
var _sounded := {}              # segment index -> "crack" / "drop" already played this attempt

func _build() -> void:
	# The segments are as wide as the hazard's lanes (to the road's edge for an
	# outer lane); the rest of the road over the gap is a deck that stays.
	var road_l := run.road.left_edge() - 0.4
	var road_r := run.road.right_edge() + 0.4
	var left := INF
	var right := -INF
	for l: Variant in data.lanes:
		left = minf(left, run.def.lane_offset(float(l)) - LevelCatalog.LANE_WIDTH * 0.5)
		right = maxf(right, run.def.lane_offset(float(l)) + LevelCatalog.LANE_WIDTH * 0.5)
	if left <= run.def.lane_offset(1.0) - LevelCatalog.LANE_WIDTH * 0.5 + 0.01:
		left = road_l
	if right >= run.def.lane_offset(float(run.plan.lanes)) + LevelCatalog.LANE_WIDTH * 0.5 - 0.01:
		right = road_r
	var width := right - left
	var mid := (left + right) * 0.5
	for sp: Dictionary in LevelCollapse.spans(data):
		var keep_len := float(sp.a1) - float(sp.a0)
		for part: Array in [[road_l, left], [right, road_r]]:
			if float(part[1]) - float(part[0]) < 0.05:
				continue
			var fixed := StaticBody3D.new()
			fixed.name = "Deck%d_%s" % [int(sp.k), "l" if float(part[0]) == road_l else "r"]
			fixed.collision_layer = Layers.DEADLY
			fixed.collision_mask = 0
			fixed.top_level = true
			fixed.transform = run.road.frame(float(sp.a0))
			var fcs := CollisionShape3D.new()
			var fshape := BoxShape3D.new()
			fshape.size = Vector3(float(part[1]) - float(part[0]), SLAB, keep_len)
			fcs.shape = fshape
			fcs.position = Vector3((float(part[0]) + float(part[1])) * 0.5, -SLAB * 0.5, -keep_len * 0.5)
			fixed.add_child(fcs)
			add_child(fixed)
			_stand_in(fixed, (float(part[0]) + float(part[1])) * 0.5, float(part[1]) - float(part[0]), keep_len)
		var length := float(sp.a1) - float(sp.a0)
		var root := Node3D.new()
		root.name = "Segment%d" % int(sp.k)
		root.top_level = true
		root.transform = run.road.frame(float(sp.a0))       # (top level: in the world's frame)
		add_child(root)
		var body := StaticBody3D.new()
		body.name = "Deck"
		body.collision_layer = Layers.DEADLY
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(width, SLAB, length)
		cs.shape = shape
		cs.position = Vector3(mid, -SLAB * 0.5, -length * 0.5)
		body.add_child(cs)
		root.add_child(body)
		var look := Node3D.new()
		look.name = "Look"
		root.add_child(look)
		var art := Hazard.model(String(params.model))
		var crack: Node3D = null
		var dust: Node3D = null
		if art != null:
			art.scale = Vector3(1.0, 1.0, length / 40.0) if absf(length - 40.0) > 0.5 else Vector3.ONE
			look.add_child(art)
			crack = art.find_child("fx_crack", true, false) as Node3D
			dust = art.find_child("fx_dust", true, false) as Node3D
		else:
			_stand_in(look, mid, width, length)
		if crack == null:
			crack = _crack(look, mid, width, length)
		if dust == null:
			dust = _dust(look, mid, width, length)
		crack.visible = false
		if dust is CPUParticles3D:
			(dust as CPUParticles3D).emitting = false
		else:
			dust.visible = false
		# The pier under the upstream joint (it stays when the segment goes).
		if int(sp.k) > 0:
			var pier := Node3D.new()
			pier.name = "Pier%d" % int(sp.k)
			pier.top_level = true
			pier.transform = run.road.frame(float(sp.a0))
			add_child(pier)
			for x: float in [left + 1.5, mid, right - 1.5]:
				box(pier, Vector3(1.4, PIER, 1.4), Vector3(x, -SLAB - PIER * 0.5, 0.0), flat_material(GREY.darkened(0.25)))
			box(pier, Vector3(width, 1.0, 1.6), Vector3(mid, -SLAB - 0.5, 0.0), flat_material(GREY.darkened(0.15)))
		segments.append({"span": sp, "root": root, "look": look, "body": body, "shape": cs, "crack": crack, "dust": dust,
			"state": "", "home": root.transform, "art": art != null})

## The grey slab: deck, lane lines and yellow-black edges, the trestle's
## cross beams under it.
func _stand_in(look: Node3D, mid: float, width: float, length: float) -> void:
	box(look, Vector3(width, SLAB, length - 0.3), Vector3(mid, -SLAB * 0.5, -length * 0.5), flat_material(ASPHALT))
	for x: float in [mid - width * 0.5 + 0.1, mid + width * 0.5 - 0.1]:
		box(look, Vector3(0.2, 0.25, length - 0.3), Vector3(x, 0.12, -length * 0.5), stripe_material())
	var lanes := run.plan.lanes
	for i in range(1, lanes):
		var x := run.def.lane_offset(float(i)) + LevelCatalog.LANE_WIDTH * 0.5
		if absf(x - mid) > width * 0.5 - 0.3:
			continue
		box(look, Vector3(0.15, 0.02, length - 0.3), Vector3(x, 0.012, -length * 0.5), flat_material(Color(0.85, 0.85, 0.8)))
	for z: float in [0.25, 0.75]:
		box(look, Vector3(width - 1.0, 1.6, 0.8), Vector3(mid, -SLAB - 0.8, -length * z), flat_material(GREY.darkened(0.3)))

## A glowing zigzag across the deck: the crack (stand-in for fx_crack).
func _crack(look: Node3D, mid: float, width: float, length: float) -> Node3D:
	var crack := Node3D.new()
	crack.name = "fx_crack"
	look.add_child(crack)
	var n := 7
	for i in n:
		var x0 := mid - width * 0.5 + width * float(i) / float(n)
		var z := -length * (0.08 if i % 2 == 0 else 0.03)
		var piece := box(crack, Vector3(width / float(n) + 0.3, 0.06, 0.35), Vector3(x0 + width / float(n) * 0.5, 0.03, z), flat_material(CRACK, 6.0))
		piece.rotation.y = 0.35 if i % 2 == 0 else -0.35
	# And down the far joint, where it will break off.
	box(crack, Vector3(width, 0.06, 0.3), Vector3(mid, 0.03, -length + 0.2), flat_material(CRACK, 6.0))
	return crack

## Dust pouring off the segment's edges (stand-in for fx_dust).
func _dust(look: Node3D, mid: float, width: float, length: float) -> Node3D:
	var p := CPUParticles3D.new()
	p.name = "fx_dust"
	p.amount = 140
	p.lifetime = 1.6
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(width * 0.5, 0.3, length * 0.5)
	p.position = Vector3(mid, -SLAB, -length * 0.5)
	p.direction = Vector3(0.0, -1.0, 0.0)
	p.spread = 35.0
	p.gravity = Vector3(0.0, -6.0, 0.0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 4.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var puff := BoxMesh.new()
	puff.size = Vector3(0.6, 0.6, 0.6)
	puff.material = flat_material(Color(0.72, 0.64, 0.52))
	p.mesh = puff
	look.add_child(p)
	return p

func _reset() -> void:
	_sounded.clear()
	for seg: Dictionary in segments:
		seg.state = ""

func _pose() -> void:
	if run.sim == null:
		return
	var now := run.hazard_clock
	var warn := float(data.warn)
	var sag := float(params.sag)
	for i in segments.size():
		var seg: Dictionary = segments[i]
		var t := LevelCollapse.drop_time(run.sim, data, seg.span)
		var u := now - t if not is_nan(t) else -INF
		var st := "whole"
		if u >= 0.0:
			st = "down"
		elif u >= -warn:
			st = "cracking"
		var root := seg.root as Node3D
		var home: Transform3D = seg.home
		match st:
			"whole":
				root.global_transform = home
			"cracking":
				# Sags as it cracks: all of it by the drop.
				var k := clampf((u + warn) / warn, 0.0, 1.0)
				root.global_transform = home.translated_local(Vector3(0.0, -sag * k, 0.0))
			"down":
				var drop := 0.5 * FALL_G * u * u
				var tilt := minf(u * 0.6, 1.1) * (1.0 if i % 2 == 0 else -1.0)
				var length := float(seg.span.a1) - float(seg.span.a0)
				root.global_transform = home.translated_local(Vector3(0.0, -sag - drop, -length * 0.5)) \
					* Transform3D(Basis(Vector3.RIGHT, tilt * 0.5) * Basis(Vector3.BACK, tilt * 0.3), Vector3.ZERO) \
					.translated_local(Vector3(0.0, 0.0, length * 0.5))
		(seg.look as Node3D).visible = st != "down" or u < SHOW_FALL
		(seg.crack as Node3D).visible = st == "cracking" or (st == "down" and u < 1.0)
		var dust: Node3D = seg.dust
		if dust is CPUParticles3D:
			(dust as CPUParticles3D).emitting = st == "cracking" or (st == "down" and u < 1.5)
		else:
			dust.visible = st == "cracking" or (st == "down" and u < 1.5)
		var shape := seg.shape as CollisionShape3D
		if shape.disabled != (st == "down"):
			shape.set_deferred("disabled", st == "down")
		if st != String(seg.state):
			_sound(i, st)
			seg.state = st

## The wave is loud: a creak and crack as each segment starts to go, a crash as it drops.
func _sound(i: int, st: String) -> void:
	if st == "whole" or String(_sounded.get(i, "")) == st:
		return
	_sounded[i] = st
	var a := Audio.shared()
	if a == null:
		return
	var seg: Dictionary = segments[i]
	var at := (seg.home as Transform3D) * Vector3(0.0, 0.0, -(float(seg.span.a1) - float(seg.span.a0)) * 0.5)
	if st == "cracking":
		a.play("ramp_rumble", {"at": at})
		a.play("debris", {"at": at})
	else:
		a.play("crash_large", {"at": at})
		a.play("impact_container", {"at": at})

func _warning(_player: Player) -> bool:
	return state == "warn" or state == "active"

func _danger_key() -> String:
	return "wave"

## For a marker at the screen's edge: where the wave's edge is now (the far
## end of the last segment that is cracking or down; a world point on the
## road), and seconds until it is under the runner at their current place
## (INF when it never gets there or has stopped). Empty while there is no wave.
func direction_marker() -> Dictionary:
	if run.sim == null or state == "off":
		return {}
	var now := run.hazard_clock
	var edge := NAN
	var reach := INF
	for seg: Dictionary in segments:
		var t := LevelCollapse.drop_time(run.sim, data, seg.span)
		if is_nan(t):
			return {}
		if now >= t - float(data.warn):
			edge = float(seg.span.a1)
		if run.player_s >= float(seg.span.a0) and run.player_s < float(seg.span.a1):
			reach = maxf(t - now, 0.0)
	if is_nan(edge):
		return {}
	return {"at": run.road.path.point(edge), "s": edge, "in": reach}

## The segments that have dropped, as holes in road coordinates (for the bot and the map).
func holes() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if run.sim == null:
		return out
	for sp: Dictionary in LevelCollapse.dropped(run.sim, data, run.hazard_clock):
		out.append(Vector2(float(sp.a0), float(sp.a1)))
	return out
