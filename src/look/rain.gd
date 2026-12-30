## Rain round the camera: one mesh of streaks drawn by rain.gdshader, which
## moves and wraps them itself. Costs one draw call whatever the count.
class_name Rain
extends MeshInstance3D

const BOX := Vector3(30.0, 16.0, 30.0)
const SLANT := 0.3

var fall := Vector3(2.0, -19.0, 1.0)
var _material: ShaderMaterial
var _last := Vector3.INF
var _velocity := Vector3.ZERO

static func make(count: int, spec: Dictionary) -> Rain:
	var r := Rain.new()
	r.name = "Rain"
	r.fall = spec.get("fall", r.fall)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for i in count:
		var p := Vector3(rng.randf() * BOX.x, rng.randf() * BOX.y, rng.randf() * BOX.z)
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			verts.append(p)
			uvs.append(c)
		index.append_array([i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	r.mesh = mesh
	r._material = ShaderMaterial.new()
	r._material.shader = load("res://src/look/rain.gdshader")
	r._material.set_shader_parameter("box", BOX)
	r._material.set_shader_parameter("fall", r.fall)
	r._material.set_shader_parameter("apparent", r.fall)
	r._material.set_shader_parameter("colour", spec.get("colour", Color(0.62, 0.7, 0.86, 0.3)))
	r.material_override = _own(r._material)
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader puts the streaks round the camera wherever that is: never cull the mesh.
	r.custom_aabb = AABB(Vector3.ONE * -1.0e6, Vector3.ONE * 2.0e6)
	return r

static func _own(m: ShaderMaterial) -> ShaderMaterial:
	m.render_priority = 2
	return m

## Tell the rain how the camera moves, so the streaks slant and lengthen with speed.
func follow(camera_at: Vector3, dt: float) -> void:
	if _last != Vector3.INF and dt > 0.0:
		var v := (camera_at - _last) / dt
		if v.length() < 150.0:            # a cut (a restart, a new camera) is not a speed
			_velocity = _velocity.lerp(v, clampf(dt * 8.0, 0.0, 1.0))
	_last = camera_at
	# Only part of the camera's speed goes into the slant: at full speed the rain would lie flat across the view.
	_material.set_shader_parameter("apparent", fall - _velocity * SLANT)
