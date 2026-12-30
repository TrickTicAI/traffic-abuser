## Retaining wall: concrete panels beside the lanes, close enough to kick off
## (World 2, 2-4 Narrows). Each panel is PANEL metres long with a JOINT
## metres dark gap before the next, `height` tall, its face `offset` metres
## outside the outer edge of the lanes it bounds (LevelPanels has the
## layout). A panel is a static body marked as scenery (Hazard.SCENERY_SOLID):
## the player's own wall kick takes its face like any upright face (7 m/s
## back, 8.5 up, along-speed kept, the 0.15 s jump buffer), one kick per panel
## face; its face never kills and never throws; its top, far out of reach,
## kills like any scenery's. The art is w2_panel (origin on the road-side face at road level,
## upstream end; face in x = 0, z 0..-8, body toward +x; mirrored for the
## left side; `light_chevron` shown when `chevrons`, up to `chevrons_to`) when the file
## exists, else a grey stand-in of the same footprint with a yellow kick
## chevron painted on it.
extends Hazard

const THICK := 0.6
const CONCRETE := Color(0.58, 0.56, 0.52)
const JOINT_DARK := Color(0.12, 0.11, 0.1)
const CHEVRON := Color(1.0, 0.78, 0.05)
## The art panel's length (w2_panel, 8 m).
const ART_LENGTH := 8.0

## Panel bodies, front to back, for tests and the bot: {body, s0, s1, face, dir}.
var panels: Array = []

func _build() -> void:
	var inv := transform.affine_inverse()
	var art_path := "res://assets/models/w2_panel.glb"
	var art: PackedScene = load(art_path) as PackedScene if ResourceLoader.exists(art_path) else null
	var shape := BoxShape3D.new()
	var length := float(params.get("panel", LevelPanels.PANEL))
	var height := float(params.get("height", 30.0))
	shape.size = Vector3(THICK, height, length)
	var looks: Array[Transform3D] = []
	var marks: Array[Transform3D] = []
	for p: Dictionary in LevelPanels.layout(run.plan, data):
		var mid := (float(p.s0) + float(p.s1)) * 0.5
		var dir := float(p.dir)            # +1: the face looks right (a wall on the left)
		var xf: Transform3D = inv * run.road.frame(mid, float(p.face))
		var body := StaticBody3D.new()
		body.name = "Panel_%s_%d" % ["L" if dir > 0.0 else "R", int(p.n)]
		body.collision_layer = SCENERY_SOLID
		body.collision_mask = 0
		body.transform = xf
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = Vector3(-dir * THICK * 0.5, height * 0.5, 0.0)
		body.add_child(cs)
		add_child(body)
		body.set_meta("panel", true)
		panels.append({"body": body, "s0": float(p.s0), "s1": float(p.s1), "face": float(p.face), "dir": dir})
		if art != null:
			# The art (w2_panel): face in x = 0 from z 0 to -8, its body toward +x. Its
			# origin is the upstream end of the face, half a panel back from the middle;
			# mirrored for a wall on the left, whose body is toward -x. A panel longer
			# than the art (`panel` above ART_LENGTH: one face, one kick) is tiled with it.
			var tiles := maxi(1, ceili(float(p.s1 - p.s0) / ART_LENGTH - 0.01))
			var stretch := float(p.s1 - p.s0) / (ART_LENGTH * float(tiles))
			for k in tiles:
				var inst := art.instantiate() as Node3D
				inst.position = Vector3(0.0, 0.0, float(p.s1 - p.s0) * 0.5 - float(k) * ART_LENGTH * stretch)
				inst.scale = Vector3(-1.0 if dir > 0.0 else 1.0, 1.0, stretch)
				var lamp := inst.find_child("light_chevron", true, false) as Node3D
				if lamp != null:
					lamp.visible = _chevron(float(p.s0) + float(k) * ART_LENGTH * stretch)
				body.add_child(inst)
		else:
			looks.append(xf * Transform3D(Basis.IDENTITY, Vector3(-dir * THICK * 0.5, height * 0.5, 0.0)))
			if _chevron(float(p.s0)):
				for k in 2:
					var tilt := (0.6 if k == 0 else -0.6)
					marks.append(xf * Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(dir * 0.02, 4.6, (1.0 if k == 0 else -1.0) * 1.1)))
	if art == null:
		_multi("PanelLook", looks, Vector3(THICK, height, length), flat_material(CONCRETE))
		_multi("Chevrons", marks, Vector3(0.04, 0.5, 2.6), flat_material(CHEVRON, 0.35))
		# The dark joints: a strip of shadow at the foot of each gap reads as the seam.
		var joints: Array[Transform3D] = []
		for p: Dictionary in LevelPanels.layout(run.plan, data):
			var js := float(p.s1) + LevelPanels.JOINT * 0.5
			if js < float(LevelPanels.span(data).y):
				joints.append(inv * run.road.frame(js, float(p.face) - float(p.dir) * THICK * 0.5) * Transform3D(Basis.IDENTITY, Vector3(0.0, height * 0.5, 0.0)))
		_multi("Joints", joints, Vector3(THICK * 0.8, height, LevelPanels.JOINT), flat_material(JOINT_DARK))

## Kick chevrons on the panel (or art tile) that starts at s: `chevrons`, and only
## before `chevrons_to` when that is set (a long panel, plain past where a kick helps).
func _chevron(s: float) -> bool:
	var to := float(params.get("chevrons_to", 0.0))
	return bool(params.get("chevrons", true)) and (to <= 0.0 or s < to)

func _multi(p_name: String, xfs: Array[Transform3D], size: Vector3, material: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := BoxMesh.new()
	mesh.size = size
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = p_name
	mmi.multimesh = mm
	mmi.material_override = material
	add_child(mmi)

## The panel body at distance s on one side (-1 left, +1 right), or null.
func panel_at(s: float, side_sign: float) -> StaticBody3D:
	for p: Dictionary in panels:
		if s >= float(p.s0) and s <= float(p.s1) and signf(-float(p.dir)) == signf(side_sign):
			return p.body
	return null

func _warning(_player: Player) -> bool:
	return false
