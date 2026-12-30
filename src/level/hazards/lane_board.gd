## A lane diagram over the road (hazard type `lane_board`): the Dry Run
## dispatch board (`w2_board_3`, or a grey truss without the art) with one
## sign over each lane, read from a roof well before the choice it announces:
## an arrow straight on ("go"), an arrow up and over ("up": a way over
## something, a ramp), or a red cross ("shut"). `signs` lists one word per
## lane, lane 1 first. It does nothing to anyone; its lamps light while the
## runner is within `sight` metres before it.
extends Hazard

## The signs' height over the road (m), their size (m) and the bar's thickness.
const SIGN_Y := 13.0
const SIGN := 2.6
const BAR := 0.42
const GO := Color(0.25, 1.0, 0.45)
const UP := Color(1.0, 0.75, 0.1)
const SHUT := Color(1.0, 0.15, 0.05)

var _signs: Array[MeshInstance3D] = []

func _build() -> void:
	var art := model("w2_board_3")
	if art != null:
		add_child(art)
	else:
		var w := float(run.plan.lanes) * LevelCatalog.LANE_WIDTH + 3.0
		grey_box(self, Vector3(w, 1.6, 0.4), Vector3(0.0, SIGN_Y, 0.0))
		for side in [-1.0, 1.0]:
			grey_box(self, Vector3(0.5, SIGN_Y, 0.5), Vector3(side * w * 0.5, SIGN_Y * 0.5, 0.0))
	var words: Array = params.get("signs", [])
	for l in range(1, run.plan.lanes + 1):
		var word := String(words[l - 1]) if l - 1 < words.size() else ""
		var x := run.def.lane_offset(float(l))
		var at := Vector3(x, SIGN_Y, 0.6)
		match word:
			"go":
				_arrow(at, 0.0, GO)
			"up":
				_arrow(at, 0.0, UP)
				_bar(at + Vector3(0.0, -SIGN * 0.62, 0.0), Vector2(SIGN * 0.9, BAR), 0.0, UP)     # the step it goes up
			"shut":
				_bar(at, Vector2(SIGN * 1.2, BAR), PI * 0.25, SHUT)
				_bar(at, Vector2(SIGN * 1.2, BAR), -PI * 0.25, SHUT)

## An arrow pointing up the board (straight on along the road), `turn` rad off upright.
func _arrow(at: Vector3, turn: float, color: Color) -> void:
	_bar(at + Vector3(0.0, -SIGN * 0.12, 0.0), Vector2(BAR, SIGN * 0.75), turn, color)
	_bar(at + Vector3(-SIGN * 0.17, SIGN * 0.2, 0.0), Vector2(BAR, SIGN * 0.5), turn - PI * 0.25, color)
	_bar(at + Vector3(SIGN * 0.17, SIGN * 0.2, 0.0), Vector2(BAR, SIGN * 0.5), turn + PI * 0.25, color)

func _bar(at: Vector3, size: Vector2, turn: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, size.y, 0.12)
	mi.mesh = mesh
	mi.position = at
	mi.rotation = Vector3(0.0, 0.0, turn)
	mi.set_meta("color", color)
	mi.material_override = lamp_material(color, false)
	add_child(mi)
	_signs.append(mi)

func _pose() -> void:
	var lit := ahead_of_runner() > -5.0 and ahead_of_runner() < float(params.sight)
	for mi in _signs:
		mi.material_override = lamp_material(mi.get_meta("color") as Color, lit)

func _warning(_player: Player) -> bool:
	return false
