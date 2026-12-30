## Build-time results for the browser. Save only data. The run still owns
## the road, current plan, physics bodies and every mutable attempt.
class_name WebLevel
extends RefCounted

## A supplemental pack does not replace the boot pack's UID cache.
## Register the textures embedded in the exported models before loading
## their scenes. Read only the small import records, never texture bytes.
static func mount_pack(pack: String) -> bool:
	if not ProjectSettings.load_resource_pack("/%s.pck" % pack, false):
		return false
	var root := "res://assets/models/"
	for file in DirAccess.get_files_at(root):
		if not file.ends_with(".import"):
			continue
		var path := root + file.trim_suffix(".import")
		if path.get_extension() not in ["png", "jpg", "webp"]:
			continue
		var record := ConfigFile.new()
		if record.load(root + file) != OK:
			return false
		var uid := ResourceUID.text_to_id(record.get_value("remap", "uid", ""))
		if uid != ResourceUID.INVALID_ID and not ResourceUID.has_id(uid):
			ResourceUID.add_id(uid, path)
	return true

## Individual screws, lights and markings on the hazards and gap models
## should not cost hundreds of draws at the far end of the road. Range
## follows the size of the detail, independent of collision and simulation.
static func detail_ranges(root: Node3D) -> void:
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or part.visibility_range_end > 0.0:
			continue
		var bounds := part.global_transform * part.get_aabb()
		var span := bounds.size[bounds.size.max_axis_index()]
		if span < 20.0:
			part.visibility_range_end = maxf(200.0, span * 30.0)
			part.visibility_range_end_margin = 10.0

static func path(run: LevelRun) -> String:
	return "res://levels/%s-%s.webbin" % [run.id, run.difficulty]

static func read(run: LevelRun) -> Dictionary:
	var file := FileAccess.open(path(run), FileAccess.READ)
	if file == null:
		return {}
	# Keep only this level's data expanded in WebAssembly memory.
	var size := file.get_32()
	var packed := file.get_buffer(file.get_length() - file.get_position())
	var data: Dictionary = bytes_to_var(packed.decompress(size, FileAccess.COMPRESSION_ZSTD))
	# Tuning can rebuild a level with different numbers. Fall back to the
	# original generators whenever the baked definition no longer matches.
	if data.key != key(run):
		return {}
	return data

static func key(run: LevelRun) -> Array:
	return [run.def.data.hash(), run.plan.hazards.hash(), run.difficulty]

## The same state a fresh attempt copies. The plan and its lookup tables
## come from the running level, never from a serialized object.
static func checkpoint(sim: LevelSim) -> Dictionary:
	var state := {}
	for field: Dictionary in sim.get_property_list():
		if field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and field.name not in ["plan", "_ramps", "_entries", "_exits", "_gaps", "incidents"]:
			state[field.name] = sim.get(field.name)
	return state

static func restore(plan: LevelPlan, state: Dictionary) -> LevelSim:
	var sim := LevelSim.new(plan)
	for field: String in state:
		sim.set(field, state[field])
	return sim

static func scenery(d: Dressing) -> Dictionary:
	return {"placements": d.placements, "lamps": d.lamps, "boards": d.boards, "grounds": d.grounds,
		"stretches": d.stretches, "from_s": d.from_s, "to_s": d.to_s, "default_theme": d._default_theme}

static func apply_scenery(d: Dressing, data: Dictionary) -> void:
	d.stretches = data.stretches
	d.from_s = data.from_s
	d.to_s = data.to_s
	d._default_theme = data.default_theme
	d.placements.assign(data.placements)
	d.lamps.assign(data.lamps)
	d.boards = data.boards
	d.grounds.assign(data.grounds)
