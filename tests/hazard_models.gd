## Contracts between the World 1 hazard controllers and their imported models.
extends SceneTree

const LAMPS := {
	"hz_ram": ["light_face_strip", "light_beacon_l", "light_beacon_r"],
	"hz_oil_drum": ["light_rim_l", "light_rim_r"],
	"hz_explosive_drum": ["light_rim_l", "light_rim_r"],
	"hz_cargo_crate": ["light_corner_l", "light_corner_r"],
	"hz_bulldozer": ["light_blade_strip", "light_head_l", "light_head_r", "light_beacon"],
	"hz_sweep_laser": ["light_emitter_l", "light_emitter_r", "light_charge_l", "light_charge_r", "beam_sweep"],
	"hz_wrecking_ball": ["light_boom", "light_impact_ring"],
	"hz_container_drop_rig": ["light_beacon_l", "light_beacon_r", "light_release"],
	"hz_falling_girder": ["light_end_l", "light_end_r"],
}

var check := Check.new("hazard_models")

func _initialize() -> void:
	await process_frame
	for model_name: String in LAMPS:
		check.prefix = model_name + " / "
		var model := Hazard.model(model_name)
		if not check.ok("instantiates through the hazard loader", model != null):
			continue
		root.add_child(model)
		for part: String in LAMPS[model_name]:
			var mesh := model.find_child(part, true, false) as MeshInstance3D
			if check.ok(part + " is a switchable mesh", mesh != null and mesh.mesh != null):
				var material := mesh.get_active_material(0) as BaseMaterial3D
				check.ok(part + " emits in the dark", material != null and material.emission_enabled)
		model.free()
	check.finish(self)
