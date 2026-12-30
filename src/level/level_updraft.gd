## A stationary column over the road, firing once when the runner enters
## its lower part. The column and its launch volume share the road frame.
class_name LevelUpdraft
extends Node3D

const RADIUS := 1.65
const INTAKE := 7.0

var spent := false
var rise: float
var station: float

static func build(run: LevelRun, spec: Dictionary) -> LevelUpdraft:
	var vent := LevelUpdraft.new()
	vent.name = spec.id
	vent.station = spec.at
	vent.rise = spec.rise
	vent.transform = run.road.frame(vent.station, run.plan.lane_offset(spec.lane))
	run.add_child(vent)
	vent._plume()
	return vent

func advance(run: LevelRun, player: Player) -> bool:
	if spent or absf(run.player_s - station) > RADIUS + 0.5:
		return false
	var p := to_local(player.global_position)
	if p.y < 0.0 or p.y > INTAKE or Vector2(p.x, p.z).length() > RADIUS:
		return false
	spent = true
	player.updraft(sqrt(2.0 * Player.GRAVITY_RISING * rise))
	return true

func _plume() -> void:
	var jet := (load("res://assets/models/w2_jet.glb") as PackedScene).instantiate() as Node3D
	add_child(jet)
	jet.scale = Vector3(1.4, 1.0, 1.4)
	var core := jet.find_child("fx_jet", true, false) as MeshInstance3D
	core.scale = Vector3(1.55, 1.0, 1.55)
	core.material_override = _mist(false)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Turn the existing crosswind streaks upwards along the column.
	var gust := (load("res://assets/models/w2_gust_band.glb") as PackedScene).instantiate() as Node3D
	add_child(gust)
	gust.rotation.z = PI * 0.5
	gust.scale = Vector3(0.65, 0.40, 0.10)
	gust.position = Vector3(1.6, 7.8, 0)
	var streamers := _mist(true)
	for ribbon: MeshInstance3D in gust.find_children("*", "MeshInstance3D", true, false):
		ribbon.material_override = streamers
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _mist(streamers: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/level/updraft.gdshader")
	mat.set_shader_parameter("streamers", streamers)
	return mat
