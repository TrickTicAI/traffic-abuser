## Wrecking ball: a ball on a chain from a crane's boom over
## its lanes. Between active times it is held at one side; in each active time
## it swings across its lanes one or more times, reversing each pass. Where it
## is comes from LevelAbove.ball_pose on the plan clock, so a restart puts it
## in the same place; what it does to the traffic is the plan's (LevelSim
## knocks a vehicle it meets one lane over, or off the road, through
## LevelAbove), this only shows it and touches the runner.
##
## Warning, for `warn` seconds before each swing and while it swings: the
## boom's lamp (light_boom) and the ring on the ball (light_impact_ring)
## flash, and its shadow lies dark on the road under the ball (on the roof of
## a vehicle passing under it). A runner it meets is thrown hard the way it
## swings ("wrecking ball").
##
## Over an upper road (.param("road", id)) the node stands on that road's
## deck (Hazard.base_height): the crane, lamps and shadow are there, its mast
## outside the road away from the main road, a pier under the mast's foot
## down to the ground.
##
## Looks: the art model hz_wrecking_ball (design notes: origin the chain's
## top, `swing` turns about local Z), scaled to the chain (LevelAbove.BALL_*),
## turned half round when its mast would stand on the road. Without it,
## stand-in boxes: "Boom" (mast and jib) and "Pivot" holding "Chain" and "Ball".
## The held weight is solid. The swinging weight throws on sphere contact.
extends Hazard

const THROW_SIDE := 14.0        # m/s the ball adds along its swing
const THROW_UP := 7.0
const SHADOW_LIFT := 0.03

var g: Dictionary = {}
var swing: Node3D
## The art is turned 180 degrees about Y (its mast on the right of the pivot).
var turned := false
var shadow: MeshInstance3D
var _ring_light: OmniLight3D
var _held: StaticBody3D
var ball_now := Vector3.ZERO     # x, y of the centre, the way it moves

func _build() -> void:
	g = LevelAbove.ball_geo(run.def, data)
	var px := float(g.px)
	var py := float(g.py)
	var k := float(g.scale)
	var mast := LevelAbove.BALL_MAST * k
	turned = px - mast > -(run.side_edge(float(data.at), -1.0) + 1.0)        # the mast on the left would stand on the road
	if upper_id != "":
		turned = run.def.upper_road(upper_id).side_sign > 0.0        # over an upper road: the mast outside it, away from the main road
	var art := model("hz_wrecking_ball")
	if art != null:
		art.name = "Art"
		art.position = Vector3(px, py, 0.0)
		art.scale = Vector3.ONE * k
		art.rotation.y = PI if turned else 0.0
		add_child(art)
		swing = art.find_child("swing", true, false) as Node3D
		for part: Array in [["light_boom", LAMP_RED], ["light_impact_ring", LAMP_AMBER]]:
			var mi := art.find_child(String(part[0]), true, false) as MeshInstance3D
			if mi != null:
				mi.set_meta("color", part[1])
				_lamps.append(mi)
	if swing == null:
		_stand_in(px, py, mast)
	if base_height > 0.3:
		# The mast's foot is off the deck: a pier under it down to the main road's level and on below.
		var foot := px + (mast if turned else -mast)
		var pier := model("w1_pier_2")
		pier.name = "Pier"
		# The cap starts 1.94 m below deck datum. Seat it under the outer foot.
		pier.position = Vector3(foot, 1.94, 0.0)
		pier.scale.x = 0.35
		add_child(pier)
	var sphere := SphereShape3D.new()
	sphere.radius = float(g.r)
	_held = passive_body(self, sphere)
	shadow = MeshInstance3D.new()
	shadow.name = "Shadow"
	var disc := CylinderMesh.new()
	disc.top_radius = float(g.r) * 1.1
	disc.bottom_radius = float(g.r) * 1.1
	disc.height = 0.02
	shadow.mesh = disc
	shadow.material_override = flat_material(Color(0.0, 0.0, 0.0, 0.55))
	add_child(shadow)
	_ring_light = glow(self, Vector3.ZERO, LAMP_AMBER, 16.0)
	_pose()

func _stand_in(px: float, py: float, mast: float) -> void:
	var side := 1.0 if turned else -1.0
	var boom := Node3D.new()
	boom.name = "Boom"
	add_child(boom)
	grey_box(boom, Vector3(1.0, py + 0.6, 1.0), Vector3(px + side * mast, (py + 0.6) * 0.5, 0.0))
	grey_box(boom, Vector3(mast + 1.0, 0.8, 0.8), Vector3(px + side * mast * 0.5, py + 0.4, 0.0))
	lamp(boom, Vector3(px, py + 1.1, 0.0), 0.8)
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	pivot.position = Vector3(px, py, 0.0)
	add_child(pivot)
	var chain := float(g.chain)
	box(pivot, Vector3(0.25, chain, 0.25), Vector3(0.0, -chain * 0.5, 0.0), flat_material(BLACK)).name = "Chain"
	var ball := MeshInstance3D.new()
	ball.name = "Ball"
	var sphere := SphereMesh.new()
	sphere.radius = float(g.r)
	sphere.height = float(g.r) * 2.0
	ball.mesh = sphere
	ball.position = Vector3(0.0, -chain, 0.0)
	ball.material_override = flat_material(Color(0.18, 0.18, 0.2))
	pivot.add_child(ball)
	lamp(ball, Vector3(0.0, float(g.r) * 0.9, 0.0), 0.5, LAMP_AMBER)
	swing = pivot
	turned = false          # the stand-in's pivot is not turned

## The swing angle the plan has now.
func _pose() -> void:
	if swing == null:
		return
	ball_now = LevelAbove.ball_pose(run.def, data, run.hazard_clock)       # held at a side between swings
	var theta := asin(clampf((ball_now.x - float(g.px)) / float(g.chain), -1.0, 1.0))
	swing.rotation.z = -theta if turned else theta
	var y := ball_now.y - base_height        # the centre above this node's deck
	_held.position = Vector3(ball_now.x, y, 0.0)
	# Light the moving weight and the roof it is about to strike.
	_ring_light.position = _held.position + Vector3.BACK * (float(g.r) + 0.4)
	_ring_light.light_color = LAMP_RED if state == "active" else LAMP_AMBER
	_held.collision_layer = 0 if state == "active" else Layers.RUNNER_ONLY
	shadow.position = Vector3(ball_now.x, _under(y) + SHADOW_LIFT, 0.0)
	var low := clampf(1.0 - (y - float(g.r) - shadow.position.y) / float(g.py), 0.2, 1.0)
	shadow.scale = Vector3.ONE * (0.6 + 0.6 * low)

## Height above this node's deck of what lies under the ball: the highest
## roof of a plan vehicle under it (below the ball's top), else the deck.
func _under(ball_y: float) -> float:
	var out := 0.0
	if run.sim == null:
		return out
	var r := float(g.r)
	for v: Dictionary in run.sim.vehicles:
		if v.has("gone") or bool(v.get("off", false)) or v.has(LevelCrossing.KEY):
			continue
		var spec: Dictionary = LevelCatalog.VEHICLES[String(v.kind)]
		if absf(float(v.side) - ball_now.x) > float(spec.width) * 0.5 + r * 0.5 or absf(float(v.s) - float(data.at)) > float(v.half) + r * 0.5:
			continue
		var roof := LevelAbove.deck(v) + float(spec.top) - base_height
		if roof > out and roof < ball_y + r:
			out = roof
	return out

func _danger_key() -> String:
	return LevelAbove.swing_key(data, run.hazard_clock)

func volumes() -> Array:
	if state != "active":
		return []
	var r := float(g.r)
	var xf := global_transform * Transform3D(Basis(), Vector3(ball_now.x, ball_now.y - base_height, 0.0))
	var side := global_transform.basis.x * ball_now.z
	return [{"xform": Transform3D(global_transform.basis, xf.origin), "effect": "throw", "reason": "wrecking ball",
		"throw": side * THROW_SIDE + Vector3.UP * THROW_UP,
		"box": AABB(-Vector3.ONE * r, Vector3.ONE * r * 2.0)}]

## Use the sphere the plan and the swinging art share. The box is only
## the bound for the bot. Its corners miss, its full equator can hit.
func _distance(player: Player, v: Dictionary) -> float:
	var centre: Vector3 = v.xform.origin
	var foot := player.global_position
	foot.y = clampf(centre.y, foot.y + Player.RADIUS, foot.y + player.capsule_height() - Player.RADIUS)
	return foot.distance_to(centre) - float(g.r) - Player.RADIUS
