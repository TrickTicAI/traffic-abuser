## One bounded draw per impact. All particles share a mesh. Velocity, delay
## and colour variation are derived from the instance number in the shader.
class_name PortImpact
extends MultiMeshInstance3D

enum Kind { DROP, WRECK, BLAST, CUT }
const LIMIT := 10
const LIFE := [1.2, 3.8, 2.6, 0.65]

static var _particles: MultiMesh
var age := 0.0
var lifetime := 0.0

static func burst(parent: Node3D, at: Vector3, kind: Kind) -> void:
	if not parent.is_inside_tree():
		return
	var camera := parent.get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_squared_to(at) > 170.0 * 170.0:
		return
	var tree := parent.get_tree()
	if tree.get_node_count_in_group("port_impacts") >= LIMIT:
		return
	if _particles == null:
		_particles = MultiMesh.new()
		_particles.transform_format = MultiMesh.TRANSFORM_3D
		_particles.mesh = QuadMesh.new()
		_particles.instance_count = 48
		for i in _particles.instance_count:
			_particles.set_instance_transform(i, Transform3D.IDENTITY)
	var fx := PortImpact.new()
	fx.name = "PortImpact"
	fx.multimesh = _particles
	fx.custom_aabb = AABB(Vector3(-14, -5, -14), Vector3(28, 25, 28))
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.lifetime = LIFE[kind]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/look/port_impact.gdshader")
	mat.set_shader_parameter("kind", kind)
	fx.material_override = mat
	fx.top_level = true
	fx.position = at
	parent.add_child(fx)
	fx.add_to_group("port_impacts")

func _process(dt: float) -> void:
	age += dt
	if age >= lifetime:
		queue_free()
	else:
		(material_override as ShaderMaterial).set_shader_parameter("age", age)
