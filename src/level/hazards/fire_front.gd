## The chain front (hazard type `fire_front`): a wall of fire across every lane
## that runs up the road behind the runner. The plan owns it (LevelFire): where
## its line is, which vehicles it has caught and which fuel tankers it has set
## off. This node shows it and kills the runner it touches: the `depth` metres
## behind the line, from the road up to `height`.
##
## The node itself stays at the hazard's `at`; the fire is a child placed in the
## world at the line every tick, on the plan clock.
extends Hazard

const TONGUES := 9
const FLAME := Color(1.0, 0.42, 0.06)
const CORE := Color(1.0, 0.82, 0.3)

var depth := 15.0
var height := 4.5
var fire: Node3D
## Distance along the road of the front's line now; NAN while there is none.
var line_s := NAN
var _half := 8.0
var _tongues: Array[MeshInstance3D] = []
var _glow: OmniLight3D
var _far: OmniLight3D
## The sky goes orange while the fire burns: the scene's own environment,
## tinted by how near the front is, and put back when there is no fire.
const SKY_FIRE := Color(0.62, 0.24, 0.07)
const AMBIENT_FIRE := Color(1.0, 0.6, 0.38)
const HEAT_NEAR := 40.0          # metres behind the runner at which the sky is at its reddest
const HEAT_FAR := 320.0
var heat := 0.0                  # 0: no fire; 1: the front is on the runner's heels
var _env: Environment
var _sky0 := Color.BLACK
var _ambient0 := Color.BLACK
var _fog0 := Color.BLACK
## Embers the fire throws up the road, past the runner: seen looking ahead.
var _embers: CPUParticles3D

func _build() -> void:
	depth = float(params.depth)
	height = float(params.height)
	_half = maxf(run.side_edge(float(data.at), -1.0), run.side_edge(float(data.at), 1.0)) + 1.0
	fire = Node3D.new()
	fire.name = "Fire"
	fire.top_level = true
	add_child(fire)
	# The burning stretch on the road, and a bright lip at the line itself.
	box(fire, Vector3(_half * 2.0, 0.3, depth), Vector3(0.0, 0.15, depth * 0.5), _flame_material(FLAME, 0.85, 5.0))
	box(fire, Vector3(_half * 2.0, 0.9, 0.8), Vector3(0.0, 0.45, 0.4), _flame_material(CORE, 0.95, 9.0))
	# Tongues of flame across the road: they stand taller than any roof, so the wall is
	# seen over the traffic from far ahead.
	for i in TONGUES:
		var x := lerpf(-_half + 1.0, _half - 1.0, float(i) / float(TONGUES - 1))
		for row in 3:
			var mi := MeshInstance3D.new()
			var mesh := PrismMesh.new()
			mesh.size = Vector3(2.6, 1.0, 2.2)
			mi.mesh = mesh
			mi.material_override = _flame_material(CORE if row == 0 else FLAME, 0.8 - 0.15 * float(row), 7.0 - 1.5 * float(row))
			mi.set_meta("x", x + (0.9 if row == 1 else 0.0))
			mi.set_meta("z", 1.2 + float(row) * depth * 0.4)
			mi.set_meta("seed", float(i) * 1.7 + float(row) * 0.6)
			fire.add_child(mi)
			_tongues.append(mi)
	_glow = OmniLight3D.new()
	_glow.light_color = FLAME
	_glow.omni_range = 60.0
	_glow.light_energy = 6.0
	_glow.position = Vector3(0.0, 6.0, depth * 0.4)
	fire.add_child(_glow)
	_far = OmniLight3D.new()
	_far.light_color = FLAME
	_far.omni_range = 140.0
	_far.light_energy = 3.0
	_far.position = Vector3(0.0, 14.0, depth)
	fire.add_child(_far)
	fire.visible = false
	_embers = CPUParticles3D.new()
	_embers.name = "Embers"
	_embers.top_level = true
	_embers.amount = 90
	_embers.lifetime = 1.6
	_embers.local_coords = false
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.emission_box_extents = Vector3(_half, 3.0, 4.0)
	_embers.direction = Vector3(0.0, 0.25, -1.0)
	_embers.spread = 12.0
	_embers.gravity = Vector3(0.0, 1.5, 0.0)
	_embers.initial_velocity_min = 42.0
	_embers.initial_velocity_max = 60.0
	var spark := BoxMesh.new()
	spark.size = Vector3(0.12, 0.12, 0.5)
	spark.material = _flame_material(CORE, 1.0, 8.0)
	_embers.mesh = spark
	_embers.emitting = false
	add_child(_embers)

func _exit_tree() -> void:
	_tint(0.0)

## Tint the scene's sky and ambient light by `amount` (0 puts them back).
func _tint(amount: float) -> void:
	if _env == null:
		if amount <= 0.0 or not is_inside_tree() or get_world_3d() == null or get_world_3d().environment == null:
			return
		_env = get_world_3d().environment
		_sky0 = _env.background_color
		_ambient0 = _env.ambient_light_color
		_fog0 = _env.fog_light_color
	_env.background_color = _sky0.lerp(SKY_FIRE, amount)
	_env.ambient_light_color = _ambient0.lerp(AMBIENT_FIRE, amount * 0.8)
	_env.fog_light_color = _fog0.lerp(SKY_FIRE, amount)          # the fog colours the far sky

static func _flame_material(color: Color, alpha: float, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _pose() -> void:
	line_s = LevelFire.front_at(run.sim, id, run.clock) if run.sim != null else NAN
	if fire == null:
		return
	fire.visible = not is_nan(line_s)
	if is_nan(line_s):
		heat = 0.0
		_tint(0.0)
		_embers.emitting = false
		return
	fire.global_transform = run.road.frame(line_s)
	# How near it is: the sky reddens and the embers thicken as it closes.
	var behind := run.player_s - line_s
	heat = clampf(1.0 - (behind - HEAT_NEAR) / (HEAT_FAR - HEAT_NEAR), 0.35, 1.0)
	_tint(heat)
	_embers.emitting = behind < 160.0
	_embers.global_transform = run.road.frame(run.player_s - 18.0).translated_local(Vector3(0.0, 3.0, 0.0))
	var t := run.clock
	for mi in _tongues:
		var k := float(mi.get_meta("seed"))
		var tall := height + 2.5 + 2.5 * sin(t * 9.0 + k * 2.3) + 1.2 * sin(t * 17.0 + k)
		mi.scale = Vector3(1.0, tall, 1.0)
		mi.position = Vector3(float(mi.get_meta("x")) + 0.3 * sin(t * 6.0 + k), tall * 0.5, float(mi.get_meta("z")))
	_glow.light_energy = 6.0 + 2.0 * sin(t * 13.0)

## How far behind the runner the line is (metres; negative: it has passed them). INF while there is none.
func behind_runner() -> float:
	return INF if is_nan(line_s) else run.player_s - line_s

## Metres per second the line moves at.
func speed() -> float:
	return float(params.front_speed)

func _warning(_player: Player) -> bool:
	return not is_nan(line_s)

func _danger_key() -> String:
	return "front"

func volumes() -> Array:
	if is_nan(line_s):
		return []
	return [{"xform": run.road.frame(line_s), "effect": "kill", "reason": "fire", "key": "front",
		"box": AABB(Vector3(-_half, -0.5, 0.0), Vector3(_half * 2.0, height + 0.5, depth))}]

## In road coordinates: the burning stretch behind the line.
func kill_boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	if not is_nan(line_s):
		out.append(AABB(Vector3(-_half, 0.0, line_s - depth), Vector3(_half * 2.0, height, depth)))
	return out
