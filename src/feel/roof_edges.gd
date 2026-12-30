## Thin glowing strips along the leading (front) and trailing (back) edge of
## every walkable top of a vehicle: cool white at the front, orange at the
## back, like head and tail lights. The back strip of a roof that is pulling
## away from you (faster than the surface you are on or left, and ahead of
## you) blinks red and grows to AWAY_GROW times its thickness, so it reads
## without colour and without the blink (Reduce flashing holds it steady);
## the colours follow the colour-blind setting (SignalPalette). Looks only:
## the strips are meshes with no collision and the hull is not touched. An edge where another top of the same vehicle
## carries on at the same height (a carrier's deck into its ramp) gets none.
class_name RoofEdges
extends Node3D

const NODE_NAME := "FeelEdges"
const LEAD_COLOUR := Color(0.85, 0.95, 1.0)
const TRAIL_COLOUR := Color(1.0, 0.45, 0.08)
const AWAY_COLOUR := Color(1.0, 0.08, 0.04)
const AWAY_SPEED := 2.0               # m/s faster than your frame counts as pulling away
const STRIP := Vector2(0.12, 0.12)    # cross-section (m): wraps the edge, half above the roof
const SAME_HEIGHT := 0.15             # a step this small between two tops is a joint, not an edge
const AWAY_GROW := 2.5                # a pulling-away strip's cross-section, times STRIP

static var _lead_material: StandardMaterial3D

var vehicle: Vehicle
var leading: Array[MeshInstance3D] = []
var trailing: Array[MeshInstance3D] = []
var pulling_away := false
var _trail_material: StandardMaterial3D

## Decorate a vehicle once (again is a no-op). Returns its strips node.
static func decorate(v: Vehicle) -> RoofEdges:
	var existing := v.get_node_or_null(NODE_NAME)
	if existing != null:
		return existing as RoofEdges
	var edges := RoofEdges.new()
	edges.name = NODE_NAME
	edges.vehicle = v
	edges._build()
	v.add_child(edges)
	return edges

static func material(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.disable_receive_shadows = true
	SignalPalette.tint(m)
	return m

func _build() -> void:
	if _lead_material == null:
		_lead_material = material(LEAD_COLOUR)
	_trail_material = material(TRAIL_COLOUR)
	var tops := vehicle.hull.tops
	for t: Dictionary in tops:
		if bool(t.get("cargo", false)):
			continue                      # strapped cargo: it leaves with a spill, and the deck's edges already frame it
		var x0 := float(t.x0)
		var x1 := float(t.x1)
		var front_z := minf(float(t.z0), float(t.z1))
		var back_z := maxf(float(t.z0), float(t.z1))
		var front_y := float(t.y0) if float(t.z0) <= float(t.z1) else float(t.y1)
		var back_y := float(t.y1) if float(t.z0) <= float(t.z1) else float(t.y0)
		if not _continues(tops, t, front_z, front_y, -1.0):
			leading.append(_strip(x0, x1, front_z, front_y, _lead_material))
		if not _continues(tops, t, back_z, back_y, 1.0):
			trailing.append(_strip(x0, x1, back_z, back_y, _trail_material))

## Another top of this hull carries on from (z, y) in `direction` (-1 toward
## the front, +1 toward the back) across some of this top's width: the edge
## is a joint, not an edge.
static func _continues(tops: Array[Dictionary], own: Dictionary, z: float, y: float, direction: float) -> bool:
	for o: Dictionary in tops:
		if o == own or bool(o.get("cargo", false)):
			continue
		if minf(float(o.x1), float(own.x1)) - maxf(float(o.x0), float(own.x0)) < 0.2:
			continue
		for pair in [[float(o.z0), float(o.y0), float(o.z1)], [float(o.z1), float(o.y1), float(o.z0)]]:
			if absf(pair[0] - z) < 0.05 and absf(pair[1] - y) < SAME_HEIGHT and (pair[2] - z) * direction > 0.0:
				return true
	return false

func _strip(x0: float, x1: float, z: float, y: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3(x1 - x0, STRIP.y, STRIP.x)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3((x0 + x1) * 0.5, y, z)
	add_child(mi)
	return mi

## Update the pulling-away blink. `frame` is the horizontal world velocity of
## the surface the player is on or last left; `feet` the player's position.
func update_pull(frame: Vector3, feet: Vector3, blink: bool) -> void:
	var away := false
	if not vehicle.is_wreck and not trailing.is_empty():
		var fwd := -vehicle.global_transform.basis.z
		var rel := (vehicle.linear_velocity - frame).dot(fwd)
		var back := vehicle.global_transform * Vector3(0.0, 0.0, vehicle.half_length)
		away = rel > AWAY_SPEED and (back - feet).dot(fwd) > 0.0
	pulling_away = away
	var c := SignalPalette.swap((AWAY_COLOUR if blink else AWAY_COLOUR.darkened(0.7)) if away else TRAIL_COLOUR)
	if _trail_material.albedo_color != c:
		_trail_material.albedo_color = c
		_trail_material.emission = c
	var grow := Vector3(1.0, AWAY_GROW, AWAY_GROW) if away else Vector3.ONE
	for mi in trailing:
		mi.scale = grow
