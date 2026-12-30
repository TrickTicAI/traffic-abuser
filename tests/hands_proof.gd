## Validate the actual Godot-imported skeleton, skin, clips and mixed poses.
## godot --headless --path . --script res://tests/hands_proof.gd
extends SceneTree

## The motion set (art/review/w1/hands.md): frames at 30 a second.
const Moves := preload("res://tests/hand_moves.gd")
const FRAMES := {
	"idle": 90, "ride": 72, "jog": 24, "run": 18, "surge1": 18, "surge2": 18, "surge3": 16, "sprint": 16,
	"jump": 12, "coyote": 13, "slide_jump": 14, "double_jump": 14, "air": 24, "reach": 24, "fall": 30,
	"land_soft": 7, "land": 10, "land_hard": 14, "slide_in": 8, "slide": 24, "catch": 8, "climb": 15,
	"wall_kick_r": 12, "wall_kick_l": 12, "wall_kick_f": 12, "ledge_assist": 10,
	"air_dash": 10, "spring_heels": 14, "jet_burst": 18, "grapple": 18, "airbag": 14, "stomp": 9,
	"bounce": 12, "nitro": 12, "slow_motion": 15, "pulse_launcher": 12, "truck_call": 18,
	"shield": 15, "coin_magnet": 16, "freeze": 15,
	"pickup": 12, "coin": 10, "streak": 14, "near_miss": 14, "checkpoint": 16,
	"thrown": 14, "save": 18, "death": 24, "finish1": 45, "finish2": 45, "finish3": 45, "kill_switch_hold": 60,
}
const CLOSED := ["land_soft", "land", "land_hard"]
const FPS := 30.0
const MODEL := "res://assets/models/hands.glb"

var check := Check.new("hands_proof")
var player: AnimationPlayer
var skeleton: Skeleton3D
var gloves: MeshInstance3D
var surfaces := []
var binds := PackedInt32Array()
var envelope := AABB()
var nearest := INF
var nearest_depth := INF
var hem_inside := -INF
var hem := []

func _initialize() -> void:
	await process_frame
	var scene := load(MODEL) as PackedScene
	if not check.ok("GLB imports as a scene", scene != null):
		check.finish(self)
		return
	var model := scene.instantiate()
	var camera := Camera3D.new()
	camera.near = .05
	camera.fov = 90.0
	root.add_child(camera)
	camera.add_child(model)
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not check.ok("one skeleton, one mesh and an AnimationPlayer", skeletons.size() == 1 and meshes.size() == 1 and player != null):
		check.finish(self)
		return
	skeleton = skeletons[0]
	gloves = meshes[0]
	check.fact("skeleton", str(model.get_path_to(skeleton)))
	check.fact("mesh", str(model.get_path_to(gloves)))
	check.ok("mesh binds to the imported skeleton", gloves.skin != null and gloves.get_node(gloves.skeleton) == skeleton)
	for side in ["l","r"]:
		for prefix in ["arm","hand","attach"]:
			check.ok("%s_%s bone" % [prefix,side], skeleton.find_bone(prefix+"_"+side) >= 0)
		for digit in ["thumb","index","middle","ring","pinky"]:
			for j in range(1,4):
				var bone := "%s_%d_%s" % [digit,j,side]
				check.ok(bone+" articulated", skeleton.find_bone(bone) >= 0)
	check.ok("eye root", skeleton.find_bone("root") >= 0)
	for i in gloves.skin.get_bind_count():
		var id := gloves.skin.get_bind_bone(i)
		if id < 0:
			id = skeleton.find_bone(gloves.skin.get_bind_name(i))
		binds.append(id)
	if not check.ok("every skin bind resolves", not binds.has(-1)):
		check.finish(self)
		return
	for surface in gloves.mesh.get_surface_count():
		var arrays := gloves.mesh.surface_get_arrays(surface)
		surfaces.append(arrays)
		# The long sleeve ends are near the base of arm_l/r. Track the last
		# 15 mm of jacket along the forearm axis, including its outer edge.
		var mask := PackedByteArray()
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var side := "_r" if v.x > 0 else "_l"
			var elbow := skeleton.get_bone_global_rest(skeleton.find_bone("arm"+side)).origin
			var wrist := skeleton.get_bone_global_rest(skeleton.find_bone("hand"+side)).origin
			mask.append(int((v-elbow).dot((wrist-elbow).normalized()) < .015))
		hem.append(mask)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MODEL.get_basename()+".json"))
	var clips := Moves.takes(Moves.LOOPS + Moves.ACTIONS) + ["kill_switch_hold"]
	var loops := Moves.takes(Moves.LOOPS) + ["kill_switch_hold"]
	check.ok("record lists exactly the authored clips", clips.size() == record.animations.size() and clips.all(func(c: String) -> bool: return record.animations.has(c)))
	check.ok("record names the loops", loops.size() == record.loops.size() and loops.all(func(c: String) -> bool: return record.loops.has(c)))
	for looping: String in record.loops:
		if player.has_animation(looping):
			player.get_animation(looping).loop_mode = Animation.LOOP_LINEAR
	for clip: String in clips:
		var frames: int = FRAMES[Hands.family(clip)]
		if not check.ok("clip "+clip, player.has_animation(clip)):
			continue
		var anim := player.get_animation(clip)
		check.close(clip+" duration", anim.length, frames/FPS, .002)
		check.ok(clip+" loop setting", anim.loop_mode == (Animation.LOOP_LINEAR if clip in loops else Animation.LOOP_NONE))
		player.play(clip, 0)
		player.advance(0)
		var path := []
		for i in range(frames+1):
			player.seek(i/FPS, true, true)
			if i % maxi(1,roundi(frames/6.0)) == 0:
				path.append(_hand())
			_sample_skin()
		print("%s hand_r positions in metres: %s" % [clip,path])
		var excursion := 0.0
		for p: Vector3 in path:
			excursion = maxf(excursion,p.distance_to(path[0]))
		check.at_least(clip+" moves a wrist",excursion,.003)
		if clip in loops or Hands.family(clip) in CLOSED:
			check.ok(clip+" joins the same pose at both ends", _matching_ends(anim))
	await _check_case()
	player.play("idle",0)
	player.advance(.75)
	player.play("run",.2)
	var trace := [_hand()]
	for dt in [.05,.05,.05,.05,.09]:
		player.advance(dt)
		trace.append(_hand())
	print("idle to run, 0.2 s cross-fade: ",trace)
	check.at_least("cross-fade moves the wrist",trace[1].distance_to(trace[4]),.012)
	check.ok("finite, body-sized skinned envelope",envelope.is_finite() and envelope.size.x > .35 and envelope.size.x < 1.8 and envelope.size.y < 1.5 and envelope.size.z < 1.5,str(envelope))
	# What is in the view never comes nearer than 0.10 m (art/blender/hands_check.py
	# holds every frame to that); out of the view an arm may swing back past the eye.
	check.at_least("everything in the view at 70, 90 and 110 degrees is at least 0.10 m in front of the eye plane",nearest_depth,.10)
	check.ok("sleeve ends remain beyond all three frame edges", hem_inside < 0 and is_finite(hem_inside),str(hem_inside))
	check.fact("nearest_eye_m",nearest)
	check.fact("nearest_depth_m",nearest_depth)
	check.fact("animated_bounds_m",str(envelope))
	camera.free()
	check.finish(self)

func _check_case() -> void:
	player.play("kill_switch_hold",0)
	player.advance(0)
	var socket := BoneAttachment3D.new()
	skeleton.add_child(socket)
	socket.bone_name = "attach_r"
	var packed := load("res://assets/models/kill_switch.glb") as PackedScene
	var prop := packed.instantiate() as Node3D
	socket.add_child(prop)
	var grip := skeleton.get_bone_global_pose(socket.bone_idx)
	# Source handle centerline is 0.223 m above the case origin, gripped
	# 44 mm off center. Orient the control face toward the eye.
	var facing := Basis(Vector3.FORWARD,deg_to_rad(12))*Basis(Vector3.RIGHT,deg_to_rad(-10))*Basis(Vector3.UP,PI)
	var handle := Vector3(-.044,.223,0)
	var resting := Transform3D(facing,grip.origin-facing*handle)
	prop.transform = grip.affine_inverse()*resting
	print("Right palm to case: ",prop.transform)
	var worst := 0.0
	for i in range(7):
		player.seek(i/3.0,true,true)
		await process_frame
		var palm := skeleton.global_transform*skeleton.get_bone_global_pose(socket.bone_idx)
		worst = maxf(worst,(prop.global_transform*handle).distance_to(palm.origin))
	check.close("real case handle follows the palm through the hold loop",worst,0.0,.001)
	socket.free()

func _hand() -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("hand_r")).origin

## The importer can remove a constant channel. Inspect the endpoints of each
## retained channel directly, without allowing a looping seek to wrap to zero.
func _matching_ends(anim: Animation) -> bool:
	for t in anim.get_track_count():
		var last := anim.track_get_key_count(t)-1
		if last < 1:
			continue
		var a: Variant = anim.track_get_key_value(t,0)
		var b: Variant = anim.track_get_key_value(t,last)
		if a is Quaternion:
			if absf(a.dot(b)) < .9999:
				return false
		elif a is Vector3 and a.distance_to(b) > .0008:
			return false
	return true

## Reconstruct deformed positions from the imported joint palette and inverse
## binds. A MeshInstance AABB alone is its static rest box in headless mode.
func _sample_skin() -> void:
	var transforms: Array[Transform3D] = []
	for i in binds.size():
		transforms.append(skeleton.global_transform * skeleton.get_bone_global_pose(binds[i]) * gloves.skin.get_bind_pose(i))
	for surface in surfaces.size():
		var arrays: Array = surfaces[surface]
		var mask: PackedByteArray = hem[surface]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := joints.size()/vertices.size()
		for i in vertices.size():
			var p := Vector3.ZERO
			for k in stride:
				var slot := i*stride+k
				if weights[slot] > 0:
					p += weights[slot]*(transforms[joints[slot]]*vertices[i])
			for fov in [70.0,90.0,110.0]:
				var tangent := tan(deg_to_rad(fov*.5))
				var mounted := p + Vector3.UP*(-.20*(tangent-1))
				if mask[i]:
					var ndc := Vector2(mounted.x/(16.0/9.0),mounted.y)/(-mounted.z*tangent)
					hem_inside = maxf(hem_inside,minf(1-absf(ndc.x),1-absf(ndc.y)))
				envelope = AABB(mounted,Vector3.ZERO) if nearest == INF else envelope.expand(mounted)
				nearest = minf(nearest,mounted.length())
				var seen := Vector2(mounted.x/(16.0/9.0),mounted.y)/(-mounted.z*tangent) if mounted.z < -.001 else Vector2(9,9)
				if absf(seen.x) < 1.0 and absf(seen.y) < 1.0:
					nearest_depth = minf(nearest_depth,-mounted.z)
