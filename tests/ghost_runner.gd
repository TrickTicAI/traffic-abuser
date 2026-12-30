## Best-run playback from a real Progress file with synthetic 10 Hz samples.
extends "res://tests/level/check.gd"

const LEVEL := "w1-01-clock-in"
const FAR := Vector3(10, 0, 0)

func _initialize() -> void:
	await process_frame
	var path := "user://ghost-runner-%d.json" % OS.get_process_id()
	var save := Progress.open(path)
	var replay := LevelGhost.new()
	root.add_child(replay)
	replay.rewind(null, LEVEL, "standard")
	ok(not replay.visible and replay.get_child_count() == 0, "no model before a best run")
	var samples := []
	for i in range(1, 9):
		samples.append([0, 3, -4 * i, 0])
	samples.append_array([[0, 3.8, -36, 0], [0, 4.3, -40, 0], [0, 3, 0, 0]])
	save.record_run({"level": LEVEL, "difficulty": "standard", "time": 1.2, "ghost": samples})
	replay.rewind(Progress.open(path), LEVEL, "standard")
	replay.seek(0.05, FAR, true)
	ok(not replay.visible, "hidden before the first sample")
	replay.seek(0.15, FAR, true)
	ok(replay.visible and replay.global_position.is_equal_approx(Vector3(0, 3, -6)), "recorded feet at 40 m/s")
	var parts := replay.find_children("*", "MeshInstance3D", true, false)
	var visual_only := replay.find_children("*", "CollisionObject3D", true, false).is_empty()
	var imported := not parts.is_empty()
	for part: MeshInstance3D in parts:
		visual_only = visual_only and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		imported = imported and part.mesh is ArrayMesh and part.material_override is ShaderMaterial
	ok(visual_only and imported, "imported shaded meshes, no shadows, bodies or triggers")
	var hood := replay.find_child("Hood", true, false) as MeshInstance3D
	var arm := replay.find_child("ShoulderL", true, false) as Node3D
	var leg := replay.find_child("ThighL", true, false) as Node3D
	var knee := replay.find_child("KneeL", true, false) as Node3D
	var foot := replay.find_child("ShoeL", true, false) as Node3D
	ok(hood != null and arm != null and leg != null and knee != null and foot != null, "hood and articulated limbs")
	if failures == 0:
		var ink := hood.material_override as ShaderMaterial
		var peak := float(ink.get_shader_parameter("fade"))
		var center := replay.global_position
		replay.seek(0.15, center + Vector3.RIGHT * 1.7, true)
		var faded := float(ink.get_shader_parameter("fade"))
		ok(replay.visible and faded > 0 and faded < peak, "partly fades before overlap")
		replay.seek(0.15, center, true)
		ok(not replay.visible, "fully invisible on the player")
		replay.seek(0.25, FAR, true)
		var pose := foot.global_transform
		ok(leg.rotation.x < 0 and arm.rotation.x > 0, "arm drives forward opposite the leg")
		replay.seek(0.50, FAR, true)
		ok(leg.rotation.x > 0.6 and arm.rotation.x < 0 and knee.rotation.x < -0.5, "knee drives up on the next step")
		replay.seek(0.95, FAR, true)
		ok(leg.rotation.x > 1.0 and knee.rotation.x < -1.0, "tucked leg in flight")
		replay.seek(0.25, FAR, true)
		ok(foot.global_transform.is_equal_approx(pose), "same pose when seeking backwards")
		replay.seek(1.05, FAR, true)
		ok(not replay.visible, "no streak across a respawn")
		replay.rewind(save, LEVEL, "standard")
		ok(replay.get_child_count() == 1 and not replay.visible, "restart reuses a single hidden runner")
		replay.seek(0.25, FAR, false)
		ok(not replay.visible, "setting hides the model")
		replay.seek(1.2, FAR, true)
		ok(not replay.visible, "stops on finish")
	replay.free()
	DirAccess.remove_absolute(save.ghost_path(LEVEL, "standard"))
	DirAccess.remove_absolute(save.ghost_folder())
	DirAccess.remove_absolute(path)
	done()
