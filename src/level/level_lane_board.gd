## A level's lane board (b.board(id, at, text, over, go_lanes)): World 2's dispatch
## board (`w2_board_3`, loaded by path) across the road at the board's distance,
## drawn SCALE times its modelled size (its truss 21 m up, high over the roofs,
## its posts still inside a canyon wall 8 m out). Over each lane the level
## names a lit cyan arrow, over every other lane a lit red cross, each head
## grown HEAD times more, about a lane wide, so it reads from a roof 150 m out;
## the board's text goes on the message board. Without the model the level's
## own board stays. Looks only.
class_name LevelLaneBoard
extends RefCounted

const GO := Color(0.2, 0.95, 1.0)
const STOP := Color(1.0, 0.16, 0.1)
const SCALE := 1.5                 # the whole board
const HEAD := 2.0                  # each lane head, again
const TEXT := Color(1.0, 0.75, 0.2)

## Builds the board for sign prop `p` (which has "lanes"); `label` is the
## level's text label for it, moved onto the board. Returns the board or null.
static func build(run: LevelRun, statics: Node3D, p: Dictionary, label: Label3D) -> Node3D:
	var board := Hazard.model("w2_board_%d" % run.plan.lanes)
	if board == null:
		return null
	board.name = "LaneBoard_" + String(p.id)
	board.transform = run.road.frame(float(p.at)) * Transform3D(Basis().scaled(Vector3.ONE * SCALE), Vector3.ZERO)
	statics.add_child(board)
	var go: Array = p.lanes
	for n in range(1, run.plan.lanes + 1):
		var open := go.has(n) or go.has(float(n))
		for kind: String in ["arrow", "cross"]:
			var head := board.find_child("light_%s_%d" % [kind, n], true, false) as MeshInstance3D
			if head == null:
				continue
			var shown := (kind == "arrow") == open
			head.visible = shown
			if not shown:
				continue
			# Grown about its own middle, so it still hangs over its lane.
			var mid := head.transform * head.get_aabb().get_center()
			head.transform = Transform3D(Basis().scaled(Vector3.ONE * HEAD), mid - mid * HEAD) * head.transform
			head.material_override = LevelGapMarks.lamp(GO if open else STOP, 4.0, 1.0 if open else 0.0, 0.0)
	# The level's beam and its text: the text goes on the message board.
	var block := statics.get_node_or_null("Block_%d" % roundi(float(p.at)))
	if block is StaticBody3D:
		# The old beam has moved up to the truss. Leave no invisible obstacle.
		(block as StaticBody3D).collision_layer = 0
		for c in block.get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).visible = false
	var face := board.find_child("light_board", true, false) as MeshInstance3D
	if face != null and label != null:
		var box := face.get_aabb()
		var xf := board.global_transform if board.is_inside_tree() else board.transform
		label.transform = (xf * face.transform * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-8.0)), box.get_center() + Vector3(0.0, 0.0, box.size.z * 0.5 + 0.05))).orthonormalized()
		label.pixel_size = box.size.x * SCALE * 0.92 / (maxf(float(label.text.length()), 1.0) * 55.0)
		label.modulate = TEXT
		face.material_override = Hazard.flat_material(Color(0.03, 0.035, 0.045))
	return board
