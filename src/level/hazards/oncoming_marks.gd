## What stands on the road where a level's oncoming traffic crashes
## (LevelOncoming does the crashes themselves, on the plan and in the game):
##
##   head_on     the cone line between the oncoming lane and yours, 70 m each
##               way, with the crossover: a gap in it at `at`, an amber lamp
##               on a post at each end of the gap. A shoulder arrow shows the
##               jink, red road chevrons mark the invaded lane. Lamps flash from the
##               moment the level fires the hazard.
##   wreck_pile  red flares on the road behind the wrecks, one every 20 m back
##               to `sight` metres before them, and a red glow over the pile.
##   broadside   nothing: the truck is the hazard.
##
## Nothing here can be touched.
extends Hazard

const CONE := Color(1.0, 0.42, 0.05)
const CONE_EVERY := 5.0
const LINE_REACH := 70.0
const GAP_HALF := 6.0
const FLARE_EVERY := 20.0

func _build() -> void:
	match type:
		"head_on":
			_cone_line()
		"wreck_pile":
			_flares()

## A point of the road `along` metres up it and `side` metres right of its line, in this node's frame.
func _at(along: float, side: float, up := 0.0) -> Vector3:
	return transform.affine_inverse() * (run.road.frame(float(data.at) + along, side) * Vector3(0.0, up, 0.0))

func _cone_line() -> void:
	var from := int(data.lanes[0])
	var to := int(params.to_lane)
	var side := (run.def.lane_offset(float(from)) + run.def.lane_offset(float(to))) * 0.5
	# Keep the trailer outside the travelled lanes. Only one of the
	# three overlapping LED patterns on its face may be visible.
	var dir := signf(float(to - from))
	var board := model("w1_arrow_board")
	board.transform = transform.affine_inverse() * run.road.frame(float(data.at) - 27.0, -dir * (run.road.half_width() + 1.6))
	board.find_child("light_bar", true, false).visible = false
	board.find_child("light_arrow_left", true, false).visible = dir < 0
	board.find_child("light_arrow_right", true, false).visible = dir > 0
	add_child(board)
	var marks := model("w1_mark_chevron_red")
	var lane := run.def.lane_offset(float(to))
	marks.transform = transform.affine_inverse() * run.road.frame(float(data.at) - 10.0, lane)
	marks.translate_object_local(Vector3.UP * 0.035)
	add_child(marks)
	var along := -LINE_REACH
	while along <= LINE_REACH:
		if absf(along) >= GAP_HALF:
			var cone := model("w1_cone")
			cone.position = _at(along, side)
			add_child(cone)
		along += CONE_EVERY
	for end: float in [-GAP_HALF, GAP_HALF]:
		var post := model("w1_beacon_post")
		post.position = _at(end, side)
		add_child(post)
		var lens := post.find_child("light_beacon", true, false) as MeshInstance3D
		lens.set_meta("color", LAMP_AMBER)
		_lamps.append(lens)
	glow(self, _at(0.0, side, 2.6), LAMP_AMBER, 12.0)

func _flares() -> void:
	var side := run.def.lane_offset(float(int(data.lanes[0])))
	var back := -FLARE_EVERY * 1.5
	while back >= -float(params.sight):
		for x: float in [-1.2, 1.2]:
			box(self, Vector3(0.18, 0.12, 0.5), _at(back, side + x, 0.06), flat_material(LAMP_RED, 6.0))
		back -= FLARE_EVERY
	lamp(self, _at(-22.0, side, 0.6), 0.5, LAMP_RED)
	glow(self, _at(-12.0, side, 3.0), LAMP_RED, 18.0)

## The crossover's lamps flash once the level has fired it; the flares' lamp whenever the runner is near.
func _warning(_player: Player) -> bool:
	if type == "head_on":
		return run.sim != null and not (run.sim.hazard_switch(id).fires as Array).is_empty()
	return type == "wreck_pile" and absf(ahead_of_runner()) < float(params.sight) + 40.0
