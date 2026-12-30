## Both an overhead lane diagram and a text sign over a raised side road.
extends "res://tests/level/check.gd"

func _initialize() -> void:
	await process_frame
	var run := LevelRun.create("res://levels/w2/01_dust_off.gd")
	root.add_child(run)
	run.build()
	var sign: Dictionary = run.def.data.props.filter(func(p: Dictionary) -> bool: return p.id == "b_escape").front()
	var side: Dictionary = run.def.data.props.filter(func(p: Dictionary) -> bool: return p.id == "b_return").front()
	ok(sign.lanes.size() == 1 and int(sign.lanes.front()) == 3 and is_zero_approx(float(sign.side)), "The main sign points to the escape lane")
	ok(side.side > 0.0 and side.height > 14.0, "The second sign follows the ridge height at the sign")
	var block := run.get_node("Statics/Block_%d" % roundi(sign.at)) as StaticBody3D
	var board := run.get_node_or_null("Statics/LaneBoard_b_escape")
	if ResourceLoader.exists("res://assets/models/w2_board_3.glb"):
		ok(board != null and block.collision_layer == 0, "No hidden beam at the old sign height")
		for lane in range(1, 4):
			var arrow := board.find_child("light_arrow_%d" % lane, true, false) as MeshInstance3D
			var cross := board.find_child("light_cross_%d" % lane, true, false) as MeshInstance3D
			ok(arrow != null and cross != null and arrow.visible == (lane == 3) and cross.visible != arrow.visible,
				"Only the open lane has an arrow, lane %d" % lane)
	else:
		ok(block != null and run.boards.b_escape.text == sign.text, "Grey-box board still carries the message")
	run.queue_free()
	await process_frame
	done()
