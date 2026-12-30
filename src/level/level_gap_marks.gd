## How a kicker gap reads from a truck roof 150 m out, without its board
## (World 2; built with each kicker by LevelKickers.build). Looks only: no
## collision, nothing the plan reads.
##
##  - chevrons: the `w2_mark_kicker` paint on every lane it launches, three
##    deep before the kicker's foot, lit in a chase toward the lip;
##  - the lip: the `w2_kicker_lip` trim's light_edge lit amber and pulsing, an
##    amber bar along the whole lip and a striped post at each road edge with
##    an amber lamp on top, a larger dark plate behind it;
##  - the far rim: the `w2_gap_face` broken edge on each lane, a white bar
##    along the rim and a post at each edge with a cyan lamp, tall enough to
##    show over the lip from behind when the far side is lower;
##  - the landing apron: white runway bars across the road and cyan lamps
##    along both edges for APRON metres, and cyan-lamp posts at its middle and
##    its end.
## The pieces are loaded by path (Hazard.model); without the files the lit
## parts still stand.
class_name LevelGapMarks
extends RefCounted

const AMBER := Color(1.0, 0.55, 0.08)
const CYAN := Color(0.2, 0.95, 1.0)
const WHITE := Color(0.95, 0.97, 1.0)
## Metres of landing apron marked past the far rim (the validator's least apron).
const APRON := 40.0
## Metres before the kicker's foot each chevron starts.
const CHEVRONS := [6.0, 22.0, 38.0]
## Post heights: above the near road at the lip, above the landing road beyond.
const LIP_POST := 8.0
const FAR_POST := 11.0
## Metres outside the paved edge the posts stand.
const POST_OUT := 2.8
## The lit panel on top of each post, metres across and high: about 12 by 12
## pixels of a 720p picture from 150 m at the game's field of view, with its
## glow more, standing over the roofs of the trucks ahead.
const PANEL := Vector2(5.0, 5.0)
## The dark plate behind each lip panel, metres across and high.
const BACKING := Vector2(8.0, 8.0)

static var _shader: Shader = null

## A torn edge without a launch ramp. The lamps and the painted bars
## count down to the end. Keep the inside edge free for the lateral jump.
static func broken_end(road: Road, parent: Node3D, at: float, lanes: int, outer: int) -> void:
	var width := float(lanes) * LevelCatalog.LANE_WIDTH * 0.5
	var root := Node3D.new()
	root.name = "Broken_" + String(road.name)
	parent.add_child(root)
	var broken := Hazard.model("w2_deck_break_%d" % lanes)
	if broken != null:
		broken.transform = road.frame(at)
		root.add_child(broken)
	var stop := Color(1.0, 0.09, 0.015)
	for i in 5:
		var frame := road.frame(at - float(i * i) * 2.5)
		_bar(root, frame, -width, width, 0.055, 0.07, 1.2, lamp(stop, 4.0, 1.0, float(i)))
	_post(root, road.frame(at, float(outer) * (width + 1.0)), 6.0, stop, 1.2, 0.0)

## The marks of kicker `k` under `parent`.
static func build(road: Road, def: LevelDef, parent: Node3D, k: Dictionary, lo: float, hi: float, lanes: Array) -> void:
	var root := Node3D.new()
	root.name = "GapMarks_" + String(k.id)
	parent.add_child(root)
	var at := float(k.at)
	var lip := LevelKickers.height(k, at)
	var far := at
	for g: Dictionary in def.data.road.gaps:
		if absf(float(g.from) - at) <= 2.5:
			far = float(g.to)
	var foot := at - float(k.length)
	# Chevrons on the road before the foot, each lane, chasing toward the lip.
	for i in CHEVRONS.size():
		for l: int in lanes:
			var x := def.lane_offset(float(l))
			var mark := Hazard.model("w2_mark_kicker")
			if mark == null:
				mark = Node3D.new()
				Hazard.box(mark, Vector3(2.4, 0.02, 3.0), Vector3(0.0, 0.0, -1.5), null)
			mark.name = "Chevron_%d_L%d" % [i, l]
			mark.transform = road.frame(foot - float(CHEVRONS[i]), x) * Transform3D(Basis(), Vector3(0.0, 0.03, 0.0))
			_light_all(mark, AMBER, 2.2, 1.0, -float(i) * 1.6)
			root.add_child(mark)
	# The lip: the trims' edges, a bar across, a post at each edge.
	for trim: Node in parent.find_children("Lip_L*", "", true, false):
		if trim.get_parent() != null and String(trim.get_parent().name) == "Kicker_" + String(k.id):
			for mi: Node in trim.find_children("light_*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = lamp(AMBER, 5.0, 1.2, 0.0)
	var lf := road.frame(at)
	_bar(root, lf, lo, hi, lip + 0.08, 0.18, 0.3, lamp(AMBER, 4.0, 1.2, 0.0))
	for x: float in [lo - POST_OUT, hi + POST_OUT]:
		var p := _post(root, road.frame(at, x), LIP_POST + lip, AMBER, 1.2, 0.0)
		# A dark plate behind the amber panel, larger than it: dawn haze washes amber
		# toward the sky's colour at distance, and the plate keeps its edge.
		Hazard.box(p, Vector3(BACKING.x, BACKING.y, 0.2), Vector3(0.0, LIP_POST + lip + PANEL.y * 0.5, -0.35), Hazard.flat_material(Color(0.04, 0.04, 0.05)))
	if far <= at + 0.5:
		return
	# The far rim: the broken edge on each lane, a bar along it, a post at each edge.
	var ff := road.frame(far)
	for l: int in lanes:
		var face := Hazard.model("w2_gap_face")
		if face != null:
			face.name = "GapFace_L%d" % l
			face.transform = road.frame(far, def.lane_offset(float(l))) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
			root.add_child(face)
	_bar(root, ff, lo, hi, 0.06, 0.14, 0.5, lamp(WHITE, 3.0, 0.0, 0.0))
	# The landing apron: runway bars across, lamps along both edges, posts.
	var n := int(APRON / 8.0)
	for i in range(1, n + 1):
		_bar(root, road.frame(far + 8.0 * float(i) - 4.0), lo + 0.4, hi - 0.4, 0.02, 0.02, 0.8, lamp(WHITE, 1.2, 0.0, 0.0))
	var studs := int(APRON / 5.0)
	for i in studs + 1:
		for x: float in [lo + 0.2, hi - 0.2]:
			Hazard.box(root, Vector3(0.35, 0.35, 0.35), road.frame(far + 5.0 * float(i), x) * Vector3(0.0, 0.2, 0.0),
				lamp(CYAN, 4.0, 1.2, float(i) * 0.7))
	for along: float in [0.0, APRON * 0.5, APRON]:
		for x: float in [lo - POST_OUT, hi + POST_OUT]:
			_post(root, road.frame(far + along, x), FAR_POST, CYAN, 1.2, along * 0.05)

## The pulsing lamp material (gap_lamp.gdshader); `rate` 0 is steady. Its
## colour follows the colour-blind setting (SignalPalette.tint).
static func lamp(color: Color, energy: float, rate: float, phase: float) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://src/level/gap_lamp.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("rate", rate)
	m.set_shader_parameter("phase", phase)
	m.set_shader_parameter("low", 0.45)
	SignalPalette.tint(m)          # the colour-blind palette and a shallower pulse with Reduce flashing
	return m

## A bar across the road from `lo` to `hi`, `up` metres above the surface at `f`.
static func _bar(root: Node3D, f: Transform3D, lo: float, hi: float, up: float, tall: float, deep: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(hi - lo, tall, deep)
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = f * Transform3D(Basis(), Vector3((lo + hi) * 0.5, up + tall * 0.5, 0.0))
	root.add_child(mi)

## A striped post `tall` metres high standing at `f`, with a lit panel on top
## that faces along the road both ways.
static func _post(root: Node3D, f: Transform3D, tall: float, color: Color, rate: float, phase: float) -> Node3D:
	var p := Node3D.new()
	p.transform = Transform3D(Basis(Vector3.UP, f.basis.get_euler().y), f.origin)
	root.add_child(p)
	Hazard.box(p, Vector3(0.6, tall, 0.6), Vector3(0.0, tall * 0.5, 0.0), Hazard.stripe_material())
	Hazard.box(p, Vector3(PANEL.x, PANEL.y, 0.2), Vector3(0.0, tall + PANEL.y * 0.5, 0.0), lamp(color, 4.0, rate, phase))
	# A dark band across the panel's middle, so it reads as a marker and not a street lamp.
	Hazard.box(p, Vector3(PANEL.x + 0.02, PANEL.y * 0.22, 0.22), Vector3(0.0, tall + PANEL.y * 0.5, 0.0), Hazard.flat_material(Color(0.05, 0.05, 0.06)))
	return p

## Every mesh of a painted piece drawn as a pulsing lamp.
static func _light_all(piece: Node3D, color: Color, energy: float, rate: float, phase: float) -> void:
	var meshes := piece.find_children("*", "MeshInstance3D", true, false)
	if piece is MeshInstance3D:
		meshes.append(piece)
	for mi: Node in meshes:
		(mi as MeshInstance3D).material_override = lamp(color, energy, rate, phase)
