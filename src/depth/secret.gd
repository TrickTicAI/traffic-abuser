## A violet coin riding a narrow outside line. It is separate from money,
## badges and magnet targets. The route search uses the same local coordinates.
class_name RoofSecret
extends Node3D

# flow, kind, roof index, right, forward (metres from vehicle centre)
const SPOTS := {
	"w1-01-clock-in": ["elbow_2", "carrier", 2, 0.95, -8.2],
	"w1-02-fast-lane": ["inspection_2", "van", 0, 0.92, -2.7],
	"w1-03-spill": ["load_crew_2", "flatbed", 0, 0.96, -6.1],
	"w1-04-double-decker": ["boarding_1", "carrier", 2, -0.96, -8.3],
	"w1-05-toll": ["audit", "van", 0, 0.95, -2.6],
	"w1-06-contraflow": ["work_van", "van", 0, 0.94, -2.5],
	"w1-07-tanker-run": ["drain_crew", "carrier", 2, -0.93, -8.4],
	"w1-08-last-exit": ["cradle", "carrier", 2, 0.95, -8.3],
	"w1-09-black-tide": ["sealed", "carrier", 2, 0.96, -8.3],
	"w2-01-dust-off": ["drill", "van", 0, 0.91, -2.9],
	"w2-02-tipper": ["scoop", "carrier", 2, -0.97, -8.1],
	"w2-03-rockfall": ["target", "van", 0, 0.93, -2.4],
	"w2-04-narrows": ["slot", "carrier", 2, -0.95, -8.3],
	"w2-05-bridge-out": ["crack", "van", 0, 0.95, -2.8],
	"w2-06-devils-draft": ["sand", "carrier", 2, 0.92, -8.5],
	"w2-07-terraces": ["rim", "van", 0, -0.91, -2.6],
	"w2-08-dam-run": ["stop", "van", 0, -0.92, -2.8],
	"w2-09-freefall": ["edge", "carrier", 2, -0.96, -8.3],
}

static func spot(level: String) -> Dictionary:
	if not SPOTS.has(level):
		return {}
	var a: Array = SPOTS[level]
	var top: Array = LevelCatalog.VEHICLES[a[1]].tops[a[2]]
	return {"id": a[0] + "#0", "kind": a[1], "top": a[2], "x": a[3], "z": a[4], "height": top[2]}

var goal: Dictionary
var token: Node3D

func _init(level: String) -> void:
	goal = spot(level)
	visible = false
	if goal.is_empty():
		return
	token = Collectible.make_visual(load(LevelCoins.MODEL))
	token.scale *= 1.35
	for mesh: MeshInstance3D in token.find_children("*", "MeshInstance3D", true, false):
		var violet := StandardMaterial3D.new()
		violet.albedo_color = Color("b345ff")
		violet.emission_enabled = true
		violet.emission = Color("ba39ff")
		violet.emission_energy_multiplier = 2.5
		mesh.material_override = violet
	add_child(token)

func update(run: LevelRun, player: Player, dt: float) -> bool:
	visible = false
	if goal.is_empty():
		return false
	var body := run.body_of(goal.id)
	if not is_instance_valid(body) or body.is_wreck:
		return false
	var foot := Vector3(goal.x, goal.height, -goal.z)
	global_position = body.global_transform * (foot + Vector3.UP * 0.95)
	visible = global_position.distance_squared_to(player.global_position) < 38.0 * 38.0
	token.rotate_y(dt * 3.4)
	var delta := body.to_local(player.global_position) - foot
	return player.alive and player.on_ground and player.ground == body and absf(delta.x) < 0.52 \
		and absf(delta.z) < 1.1 and absf(delta.y) < 0.45
