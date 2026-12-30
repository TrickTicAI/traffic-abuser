## Things beside and over the road at regular spacing, so speed can be read
## against them: lamp posts every 30 m, short reflector posts every 7.5 m,
## bold lane dashes every 9 m, and a sign frame over the road every 240 m.
## Looks only: boxes drawn through MultiMesh, no bodies, nothing to touch.
## The sign frames stand 9 m clear (a gantry that can be hit is 4.4 m) and
## none is built within 80 m of a gantry of the track.
class_name Roadside
extends Node3D

const LAMP_EVERY := 30.0
const POST_EVERY := 7.5
const DASH_EVERY := 9.0
const DASH_LENGTH := 3.0
const SIGN_EVERY := 240.0
const SIGN_CLEAR := 9.0
const SIGN_KEEP_FROM_GANTRY := 80.0

## Counts, for tests.
var lamps := 0
var posts := 0
var dashes := 0
var signs := 0

static func build(parent: Node3D, road: Road, track: Dictionary) -> Roadside:
	var r := Roadside.new()
	r.name = "Roadside"
	parent.add_child(r)
	r._build(road, track)
	return r

func _build(road: Road, track: Dictionary) -> void:
	var from := road.from_s
	var to := road.to_s
	var left := road.left_edge()
	var right := road.right_edge()
	var steel := Color(0.34, 0.36, 0.4)
	# Lamp posts: a pole, an arm over the road, a lit head.
	var poles: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var s := ceilf(from / LAMP_EVERY) * LAMP_EVERY
	while s <= to:
		for side: float in [-1.0, 1.0]:
			var x := left - 2.4 if side < 0.0 else right + 2.4
			var f := road.frame(s, x)
			poles.append(f * Transform3D(Basis().scaled(Vector3(0.22, 8.0, 0.22)), Vector3(0.0, 4.0, 0.0)))
			arms.append(f * Transform3D(Basis().scaled(Vector3(2.6, 0.14, 0.14)), Vector3(-side * 1.3, 7.9, 0.0)))
			heads.append(f * Transform3D(Basis().scaled(Vector3(0.9, 0.16, 0.36)), Vector3(-side * 2.4, 7.78, 0.0)))
		s += LAMP_EVERY
	lamps = poles.size()
	_many("LampPoles", poles, steel)
	_many("LampArms", arms, steel)
	_many("LampHeads", heads, Color(1.0, 0.86, 0.55), 2.2)
	# Reflector posts close to the road's edge.
	var stakes: Array[Transform3D] = []
	var eyes: Array[Transform3D] = []
	s = ceilf(from / POST_EVERY) * POST_EVERY
	while s <= to:
		for side: float in [-1.0, 1.0]:
			var x := left - 0.7 if side < 0.0 else right + 0.7
			var f := road.frame(s, x)
			stakes.append(f * Transform3D(Basis().scaled(Vector3(0.12, 1.0, 0.12)), Vector3(0.0, 0.5, 0.0)))
			eyes.append(f * Transform3D(Basis().scaled(Vector3(0.14, 0.2, 0.14)), Vector3(0.0, 0.86, 0.0)))
		s += POST_EVERY
	posts = stakes.size()
	_many("Posts", stakes, Color(0.92, 0.92, 0.9))
	_many("PostReflectors", eyes, Color(1.0, 0.45, 0.1), 1.6)
	# Bold dashes on the lane lines.
	var marks: Array[Transform3D] = []
	s = ceilf(from / DASH_EVERY) * DASH_EVERY
	while s <= to:
		if road.has_surface(s) and road.has_surface(s + DASH_LENGTH):
			for k in range(1, road.lanes):
				var x := (float(k) - float(road.lanes) * 0.5) * Road.LANE_WIDTH
				marks.append(road.frame(s + DASH_LENGTH * 0.5, x) * Transform3D(Basis().scaled(Vector3(0.3, 0.02, DASH_LENGTH)), Vector3(0.0, 0.02, 0.0)))
		s += DASH_EVERY
	dashes = marks.size()
	_many("LaneDashes", marks, Color(0.95, 0.95, 0.9), 0.35)
	# Sign frames over the road.
	var gantries: Array[float] = []
	for p: Dictionary in track.get("props", []):
		if String(p.kind) == "gantry":
			gantries.append(float(p.s))
	var legs: Array[Transform3D] = []
	var beams: Array[Transform3D] = []
	var boards: Array[Transform3D] = []
	var width := right - left + 3.0
	var mid := (left + right) * 0.5
	s = ceilf((from + 60.0) / SIGN_EVERY) * SIGN_EVERY
	while s <= to:
		var clear := true
		for g in gantries:
			clear = clear and absf(g - s) >= SIGN_KEEP_FROM_GANTRY
		if clear:
			var f := road.frame(s, mid)
			for side: float in [-1.0, 1.0]:
				legs.append(f * Transform3D(Basis().scaled(Vector3(0.3, SIGN_CLEAR + 1.6, 0.3)), Vector3(side * width * 0.5, (SIGN_CLEAR + 1.6) * 0.5, 0.0)))
			beams.append(f * Transform3D(Basis().scaled(Vector3(width, 0.3, 0.3)), Vector3(0.0, SIGN_CLEAR + 1.45, 0.0)))
			for k in road.lanes:
				var x := road.lane_offset(k) - mid
				boards.append(f * Transform3D(Basis().scaled(Vector3(2.6, 1.3, 0.1)), Vector3(x, SIGN_CLEAR + 0.65, 0.16)))
		s += SIGN_EVERY
	signs = beams.size()
	_many("SignLegs", legs, steel)
	_many("SignBeams", beams, steel)
	_many("SignBoards", boards, Color(0.08, 0.36, 0.2), 0.25)

## One MultiMesh of unit boxes, each placed and sized by its transform.
func _many(p_name: String, transforms: Array[Transform3D], color: Color, glow := 0.0) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	var mi := MultiMeshInstance3D.new()
	mi.name = p_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
