## Warnings for the road's own features (LevelRun.build makes the gap in the
## road and the grey ramp wedge; these are the signs and lights on them).
##
## A gap: reflective chevron boards on both shoulders 60, 40 and 20 m
## before it, red lamps on posts at its near edge that flash on the plan clock, a red
## light strip across the road along the near edge and a white one along the
## far edge. A ramp: amber light strips along both edges of its slope and
## across its lip. All of it is looks only: no collision.
extends Node3D

const CHEVRONS := [60.0, 40.0, 20.0]

var run: LevelRun
## One entry per feature: {kind: "gap" or "ramp", id, s (where its danger starts), node}.
var marks: Array = []
var _lamps: Array[MeshInstance3D] = []
var _lamp_state := -1

func build(p_run: LevelRun) -> void:
	run = p_run
	name = "RoadMarks"
	for g: Dictionary in run.def.data.road.gaps:
		_gap(g)
	for r: Dictionary in run.def.data.road.ramps:
		_ramp(r)

func _gap(g: Dictionary) -> void:
	var from := float(g.from)
	var to := float(g.to)
	var holder := Node3D.new()
	holder.name = "Gap_" + String(g.id)
	add_child(holder)
	var hw := run.road.half_width()
	for back: float in CHEVRONS:
		for sx in [-1.0, 1.0]:
			var f := run.road.frame(from - back, sx * (hw + 0.9))
			var board := Node3D.new()
			board.transform = f
			holder.add_child(board)
			var sign := Hazard.model("w1_sign_chevron")
			sign.rotation.y = PI if sx < 0.0 else 0.0
			board.add_child(sign)
	for sx in [-1.0, 1.0]:
		var post := Hazard.model("w1_beacon_post")
		post.transform = run.road.frame(from - 0.5, sx * (hw + 0.6))
		holder.add_child(post)
		_lamps.append(post.find_child("light_beacon", true, false))
	var near := Node3D.new()
	near.transform = run.road.frame(from)
	holder.add_child(near)
	Hazard.box(near, Vector3(hw * 2.0, 0.05, 0.3), Vector3(0.0, 0.03, 0.15), Hazard.lamp_material(Hazard.LAMP_RED, true))
	var light := OmniLight3D.new()
	light.light_color = Hazard.LAMP_RED
	light.omni_range = hw * 2.0
	light.light_energy = 2.0
	light.position = Vector3(0.0, 2.0, 1.0)
	near.add_child(light)
	var far := Node3D.new()
	far.transform = run.road.frame(to)
	holder.add_child(far)
	Hazard.box(far, Vector3(hw * 2.0, 0.05, 0.3), Vector3(0.0, 0.03, -0.15), Hazard.flat_material(Color(0.9, 0.95, 1.0), 4.0))
	marks.append({"kind": "gap", "id": String(g.id), "s": from, "node": holder})

func _ramp(r: Dictionary) -> void:
	var length := float(r.length)
	var height := float(r.height)
	var holder := Node3D.new()
	holder.name = "Ramp_" + String(r.id)
	holder.transform = run.road.frame(float(r.at) - length, run.def.lane_offset(float(r.lane)))
	add_child(holder)
	var hw := (LevelCatalog.LANE_WIDTH - 0.2) * 0.5
	var slope := Vector3(0.0, height, -length)
	var mat := Hazard.lamp_material(Hazard.LAMP_AMBER, true)
	for x in [-hw, hw]:
		var strip := Hazard.box(holder, Vector3(0.12, 0.08, slope.length()), Vector3(x, height * 0.5 + 0.05, -length * 0.5), mat)
		strip.rotation.x = atan2(height, length)
	Hazard.box(holder, Vector3(hw * 2.0, 0.1, 0.12), Vector3(0.0, height + 0.06, -length + 0.06), mat)
	for x in [-hw, hw]:
		_lamp(holder, Vector3(x, height + 0.35, -length), 0.35)
	marks.append({"kind": "ramp", "id": String(r.id), "s": float(r.at) - length, "node": holder})

func _lamp(parent: Node3D, at: Vector3, size: float) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	_lamps.append(mi)

## The gap lamps flash on the plan clock, always: a gap is always there.
func advance() -> void:
	var level := SignalPalette.pulse(run.clock, Hazard.FLASH_HZ)       # a gentle swell with Reduce flashing
	# Assigning an unchanged material still costs the renderer: change the
	# lamps only when their brightness step or the colour-blind palette changes.
	var next := roundi(snappedf(level, 0.05) * 20.0) + 32 * SignalPalette.revision
	if _lamp_state == next:
		return
	_lamp_state = next
	for mi in _lamps:
		mi.material_override = Hazard.lamp_material(Hazard.LAMP_RED, level > 0.0, level)
