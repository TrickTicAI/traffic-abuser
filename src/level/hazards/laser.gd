## Laser: a beam across its lanes at a height, on in the
## rhythm of its cycle, between emitter posts beside the road ("pulse"), or
## from one post on `side`, turning across the lanes during each active time
## ("sweep"). The geometry and what it does in the plan are LevelAbove's
## (hazards/above.gd); this builds it, moves it on the plan clock and touches
## the runner. Over an upper road (.param("road", id)) it stands on that
## road's deck, its posts on the road's shoulders.
##
## Warning, for `warn` seconds before each active time: the emitter heads
## flash, an amber dashed line shows where the beam will be (for a sweep, it tracks back
## to the starting angle), and it charges (sound laser_charge); on: a bright beam with a thin
## glow around it (laser_hum). A runner it touches dies ("laser"). A vehicle
## the plan cuts (its body met the beam) shows a glowing cut where the beam
## went through, and a runner still on its roof at the cut is thrown off it:
## the cut roof is gone (LevelHold.ROOF_UNTIL in the plan).
##
## Looks: the art model hz_sweep_laser (design notes, fitted in _fit_art);
## without it stand-in boxes at the true size. Nodes: "EmitterL"/"EmitterR"
## (pulse) or "Emitter" (sweep), each a solid "Post" (0.6 x 0.6 m, foot on the
## road, `height` + `thick` + 1.2 m tall; invisible with the art); "Pivot"
## (Node3D at the beam's middle height: over the road's middle for a pulse,
## at the post for a sweep, turned about +y by the sweep angle) holding the
## beam (the art's beam_sweep, or a box), "Glow" (just outside the beam,
## faint: it reads at speed) and "Aim" (amber dashes). Nothing of the beam
## collides; the posts do (STATIC_SAFE).
extends Hazard

const BEAM := Color(1.0, 0.12, 0.2)
const AIM := Color(1.0, 0.56, 0.04)
const POST := 0.6
## The aim line is dashes (each this share of its step), the live beam one
## solid bar: warning and live differ by pattern as well as colour.
const DASH := 0.65
const HEAD := 0.9
const GLOW_SCALE := 1.25
## The art model's numbers (hz_sweep_laser): its post is 5.3 m tall, its beam
## 6.92 m long between the lens faces and 0.63 m thick, a lens face 1.04 m out
## from its post's middle.
const ART_TALL := 5.3
const LENS := 1.04
## A runner still on a cut roof is thrown off sideways and up at these speeds.
const CUT_SIDE := 5.0
const CUT_UP := 6.0

var pivot: Node3D
var beam: MeshInstance3D
var beam_glow: MeshInstance3D
var aim: Node3D
var _beam_light: OmniLight3D
## +1: the beam points right from the pivot (a sweep's post on the left), -1 left. 0 for a pulse.
var dir := 0.0
var _span := Vector2.ZERO
var _band := Vector2.ZERO
var _x0 := 0.0
var _x1 := 0.0
var _cut_thrown := {}
var _art_heads: Array[Node3D] = []
var _art_beam := false            # the beam is the art's beam_sweep
var _art_beam_palette := -1

func _build() -> void:
	_span = LevelAbove.span(run.def, data)
	_band = LevelAbove.band(data)
	var thick := _band.y - _band.x
	var mid_y := (_band.x + _band.y) * 0.5
	var left := -(run.side_edge(float(data.at), -1.0) + LevelAbove.POST_OUT)
	var right := run.side_edge(float(data.at), 1.0) + LevelAbove.POST_OUT
	if upper_id != "":
		# Over an upper road (stood on its deck, Hazard.base_height): the posts on its own shoulders.
		var sp := lane_span()
		left = sp.x - LevelAbove.POST_OUT_UPPER
		right = sp.y + LevelAbove.POST_OUT_UPPER
	var post_h := _band.y + 1.2
	pivot = Node3D.new()
	pivot.name = "Pivot"
	add_child(pivot)
	var posts: Array = []        # [name, x, art post name]
	if LevelAbove.sweeps(data):
		var px := LevelAbove.post_x(run.def, data)       # where the plan has it
		dir = 1.0 if String(LevelAbove.param(data, "side")) == "left" else -1.0
		posts.append(["Emitter", px, "post_l" if dir > 0.0 else "post_r"])
		pivot.position = Vector3(px, mid_y, 0.0)
	else:
		posts.append(["EmitterL", left, "post_l"])
		posts.append(["EmitterR", right, "post_r"])
		pivot.position = Vector3((left + right) * 0.5, mid_y, 0.0)
		# Connect the outer lanes to the lenses across an empty shoulder.
		# At an intermediate lane boundary stop at the line.
		var edge := run.def.lanes() * LevelCatalog.LANE_WIDTH * 0.5
		var outside := run.road.half_width() + LevelAbove.POST_OUT
		if upper_id != "" or (is_equal_approx(_span.x, -edge) and is_equal_approx(left, -outside)):
			_span.x = left + LENS
		if upper_id != "" or (is_equal_approx(_span.y, edge) and is_equal_approx(right, outside)):
			_span.y = right - LENS
	var art := model("hz_sweep_laser")
	for p: Array in posts:
		_emitter(String(p[0]), float(p[1]), post_h, mid_y, art == null)
	beam = box(pivot, Vector3(1.0, thick, thick), Vector3.ZERO, signal_material(BEAM, 8.0))
	beam.name = "Beam"
	if art != null:
		_fit_art(art, posts, mid_y)
	beam_glow = box(pivot, Vector3(1.0, thick * GLOW_SCALE, thick * GLOW_SCALE), Vector3.ZERO, signal_material(Color(1.0, 0.2, 0.25, 0.18), 2.0))
	beam_glow.name = "Glow"
	aim = Node3D.new()
	aim.name = "Aim"
	pivot.add_child(aim)
	var count := maxi(3, roundi((_span.y - _span.x) / 0.9))
	for i in count:
		box(aim, Vector3(DASH / count, 0.12, 0.12), Vector3((i + 0.5) / count - 0.5, 0, 0), signal_material(AIM, 3.0))
	_beam_light = glow(pivot, Vector3.ZERO, AIM, 18.0)
	_pose()

## A post beside the road (solid, scenery: Hazard.SCENERY_SOLID) with its emitter head at the beam's middle
## height; with the art model only the collision, its look hidden.
func _emitter(p_name: String, x: float, post_h: float, mid_y: float, stand_in: bool) -> void:
	var e := Node3D.new()
	e.name = p_name
	e.position = Vector3(x, 0.0, 0.0)
	add_child(e)
	var post := solid(e, Vector3(POST, post_h, POST), Vector3(0.0, post_h * 0.5, 0.0), SCENERY_SOLID, "Post")
	if not stand_in:
		(post.get_node("Look") as Node3D).visible = false
		return
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, mid_y, 0.0)
	e.add_child(head)
	box(head, Vector3.ONE * HEAD, Vector3.ZERO, flat_material(BLACK))
	lamp(head, Vector3(0.0, 0.0, HEAD * 0.5 + 0.05), 0.55)            # the lens, toward the runner
	lamp(head, Vector3(0.0, HEAD * 0.5 + 0.35, 0.0), 0.6, LAMP_AMBER)  # the charge lamp on top

## The art (design notes): post_l/post_r moved to the
## posts' places (a sweep keeps one and hides the other), heads at the beam's
## middle height (a post taller than the art's 5.3 m is stretched, its head
## kept square), beam_sweep (6.92 m between the lens faces, 0.63 m thick)
## moved into the pivot and scaled to the beam; light_charge_* flash amber
## while it charges, light_emitter_* red with the warning lamps.
func _fit_art(art: Node3D, posts: Array, mid_y: float) -> void:
	art.name = "Art"
	add_child(art)
	var used := {}
	for p: Array in posts:
		used[String(p[2])] = float(p[1])
	for side: String in ["l", "r"]:
		var post := art.find_child("post_" + side, true, false) as Node3D
		if post == null:
			continue
		if not used.has("post_" + side):
			post.visible = false
			continue
		post.position.x = float(used["post_" + side])
		var stretch := maxf(1.0, (mid_y + 1.0) / ART_TALL)
		post.scale.y = stretch
		var head := post.find_child("head_" + side, true, false) as Node3D
		if head != null:
			head.position.y = mid_y / stretch
			head.scale.y = 1.0 / stretch
			_art_heads.append(head)
		for part: String in ["light_charge_", "light_emitter_"]:
			var mi := post.find_child(part + side, true, false) as MeshInstance3D
			if mi != null:
				mi.set_meta("color", LAMP_AMBER if part == "light_charge_" else BEAM)
				_lamps.append(mi)
	var art_beam := art.find_child("beam_sweep", true, false) as MeshInstance3D
	if art_beam != null:
		art_beam.get_parent().remove_child(art_beam)
		art_beam.owner = null
		pivot.add_child(art_beam)
		beam.queue_free()
		beam = art_beam
		_art_beam = true

## The art's beam keeps its own material in the normal palette and takes the
## palette's danger colour in a colour-blind one.
func _tint_art_beam() -> void:
	if _art_beam and beam != null:
		beam.material_override = null if SignalPalette.mode == "normal" else signal_material(BEAM, 8.0)

func _reset() -> void:
	_cut_thrown.clear()

func _pose() -> void:
	if pivot == null:
		return
	var on := state == "active"
	var warn := state == "warn"
	var charge := _charge() if warn else 0.0
	if dir != 0.0:
		# The dashed sight scans back to the firing angle. Hold that
		# aim for the final third so the first contact is predictable.
		var arc := deg_to_rad(float(LevelAbove.param(data, "arc")))
		var t := run.hazard_clock - float(data.phase)
		var nxt := maxi(0, floori(t / maxf(float(data.period), 0.01)) + 1)
		var start := dir * arc * (1.0 if posmod(nxt, 2) == 0 else -1.0)
		if on:
			pivot.rotation.y = dir * LevelAbove.sweep_angle(data, run.hazard_clock)
		elif nxt == 0:
			pivot.rotation.y = lerpf(-start, start, smoothstep(0.0, 0.65, charge))
		else:
			pivot.rotation.y = start
	for head in _art_heads:
		head.rotation.y = pivot.rotation.y          # a sweep's head turns with its beam
	_fit_beam()
	_beam_light.position = beam.position + Vector3.UP * 0.5
	_beam_light.light_color = SignalPalette.swap(BEAM if on else AIM)
	if _art_beam_palette != SignalPalette.revision:
		_art_beam_palette = SignalPalette.revision
		_tint_art_beam()
	beam.visible = on
	beam_glow.visible = on
	# Only an unbroken red beam cuts. The amber sight pulses as it charges.
	aim.visible = warn
	if warn:
		var u := charge
		var pulse := 1.0 + u * 0.6 + (0.0 if SignalPalette.reduce_flashing else 0.28 * sin(TAU * (2.0 * u + u * u)))
		aim.scale = Vector3(_x1 - _x0, pulse, pulse)

## Clip to the lanes the plan actually cuts. Measured along a turned
## beam, their span grows by 1/cos(angle). Use the same endpoints for
## the sight, imported mantle, halo and touch box, even on a partial gate.
func _fit_beam() -> void:
	var across := cos(pivot.rotation.y)
	_x0 = (_span.x - pivot.position.x) / across
	_x1 = (_span.y - pivot.position.x) / across
	if dir > 0.0:
		_x0 = LENS
	elif dir < 0.0:
		_x1 = -LENS
	var thick := _band.y - _band.x
	beam.position = Vector3((_x0 + _x1) * 0.5, 0.0, 0.0)
	beam.scale = Vector3(_x1 - _x0, thick, thick) / beam.mesh.get_aabb().size
	beam_glow.position = beam.position
	beam_glow.scale.x = _x1 - _x0
	aim.position = beam.position

## 0 at the start of the warning, 1 as the beam comes on.
func _charge() -> float:
	var to := INF
	for w: Array in windows(run.hazard_clock):
		if float(w[0]) >= run.hazard_clock:
			to = minf(to, float(w[0]) - run.hazard_clock)
	return clampf(1.0 - to / maxf(float(data.warn), 0.01), 0.0, 1.0)

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	_cuts(player)

## Vehicles the plan cut: a lit cut where the beam went through, and a runner
## still on the roof at the cut thrown off.
func _cuts(player: Player) -> void:
	if run.sim == null:
		return
	var why := "cut by laser %s" % id
	for v: Dictionary in run.sim.vehicles:
		if String(v.get("doom_why", "")) != why or run.sim.time < float(v.doom_t):
			continue
		var body := run.body_of(String(v.id))
		if body == null or not is_instance_valid(body):
			continue
		if not body.has_meta("laser_cut"):
			body.set_meta("laser_cut", id)
			var aabb := body.hull.aabb
			var y := clampf((_band.x + _band.y) * 0.5, aabb.position.y + 0.1, aabb.end.y - 0.05)
			# Mark only the flanks. A solid glowing slab across the hull
			# would pass through a low deck rider's camera at the cut.
			var cut := Node3D.new()
			cut.name = "LaserCut"
			cut.position = Vector3(aabb.get_center().x, y, aabb.get_center().z)
			body.add_child(cut)
			var material := flat_material(Color(1.0, 0.35, 0.1), 4.0)
			for side: float in [-1.0, 1.0]:
				box(cut, Vector3(0.04, 0.12, aabb.size.z), Vector3(side * aabb.size.x * 0.5, 0, 0), material)
			PortImpact.burst(self, cut.global_position - body.global_basis.z * aabb.size.z * 0.5, PortImpact.Kind.CUT)
		if player != null and is_instance_valid(player) and player.alive and player.on_ground and player.ground == body \
				and not _cut_thrown.has(String(v.id)):
			_cut_thrown[String(v.id)] = true
			var side := body.global_transform.basis.x * (1.0 if fposmod(float(v.side), 2.0) < 1.0 else -1.0)
			player.throw(side * CUT_SIDE + Vector3.UP * CUT_UP, self)
			owner_hazards.struck.emit(id, "throw")

func volumes() -> Array:
	if state != "active":
		return []
	var thick := _band.y - _band.x
	return [{"xform": pivot.global_transform, "effect": "kill", "reason": "laser",
		"box": AABB(Vector3(_x0, -thick * 0.5, -thick * 0.5), Vector3(_x1 - _x0, thick, thick))}]
