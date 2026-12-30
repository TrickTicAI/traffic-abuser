## Models test: every model built by the rebuild's own Blender
## workshop (art/blender/models, recorded in assets/models/<name>.json) loads
## as a scene, its hull file loads through Hull, the named parts the game
## needs exist (moving parts at their pivots, lamps, beams, effects), and the
## hull encloses the drawn model within the design's tolerances: no solid mesh
## vertex more than 0.15 m outside the hull and every walkable top within
## 0.10 m of the drawn surface under it. The Blender-side check (art/blender/
## hullcheck.py, also stored in each record) adds hull overreach and hollow
## space; this test requires its verdict to be a pass.
extends SceneTree

const MODELS := "res://assets/models/"
const SOURCE := "art/blender/models/"
const SIDE := 0.15
const TOP := 0.10
const SLACK := 0.01   # import rounding

## Every model the card delivers and the nodes the game finds by name.
const REQUIRED := {
	"van": ["light_sensor", "light_brake_l", "light_brake_r"],
	"carrier": ["light_sensor", "light_brake_l", "light_brake_r"],
	"tanker": ["light_sensor", "light_brake_l", "light_brake_r"],
	"flatbed": ["light_sensor", "light_brake_l", "light_brake_r"],
	"crate": [],
	"hz_ram": ["light_face_strip", "light_sensor"],
	"w1_kerb": ["light_strip"],
	"w1_cross_gantry": ["light_strip_left", "light_strip_right"],
	"dump": ["light_sensor", "light_brake_l", "light_brake_r", "light_head_l", "light_head_r",
		"bed", "ram_outer", "ram_inner", "light_pad", "light_strobe", "light_climb"],
	"double": ["trailer_1", "trailer_2", "light_sensor", "light_brake_l", "light_brake_r"],
	"bus": ["light_sensor", "light_brake_l", "light_brake_r", "light_head_l", "light_head_r"],
	"crane_truck": ["light_sensor", "light_brake_l", "light_brake_r", "light_rail_l", "light_rail_r"],
	"ramp": ["light_sensor", "light_brake_l", "light_brake_r", "light_head_l", "light_head_r"],
	"boost": ["light_sensor", "light_brake_l", "light_brake_r", "light_boost_pad"],
	"hz_gantry_arm": ["arm", "light_arm_strip", "light_beacon", "light_sensor"],
	"hz_roadblock": [],
	"hz_roadblock_wall_2": ["light_beacon_1", "light_beacon_2", "light_beacon_3", "light_beacon_4", "light_beacon_5", "light_beacon_6",
		"fx_glow_1", "fx_glow_6", "light_edge_l", "light_edge_r", "light_sensor"],
	"hz_roadblock_post": ["light_gap"],
	"hz_container": [],
	"hz_container_marker": ["fx_marker_rect", "fx_marker_ring"],
	"hz_bridge_leaf": ["leaf"],
	"hz_crusher": ["plate", "ram_rods", "light_plate", "fx_floor_marker"],
	"hz_hook": ["swing", "light_hook_ring", "light_beam_strip"],
	"hz_laser_gate": ["pylon_l", "pylon_r", "beam_low", "beam_mid", "beam_high"],
	"hz_flame_jet": ["fx_flame", "fx_pilot", "light_warning"],
	"hz_magnet_crane": ["trolley", "magnet", "light_magnet_ring", "fx_grab_cone"],
	"hz_drone": ["rotor_0", "rotor_1", "rotor_2", "rotor_3", "light_sensor", "light_muzzle", "beam_target"],
	"coin": ["fx_ring"],
	"pickup_nitro": ["fx_ring"],
	"pickup_shield": ["fx_ring"],
	"pickup_magnet": ["fx_ring"],
	"pickup_freeze": ["fx_ring"],
	"checkpoint_pad": ["light_ring", "fx_beacon"],
	"finish_gate": ["fx_curtain"],
	"kill_switch": ["light_button"],
	# the World 1 scenery kit (art/scenery.md).
	"w1_lamp": ["light_lamp", "fx_glow", "beam_cone"],
	"w1_lamp_double": ["light_lamp_l", "light_lamp_r", "fx_glow_l", "fx_glow_r", "beam_cone_l", "beam_cone_r"],
	"w1_gantry_3": ["light_board", "light_beacon_l", "light_beacon_r", "light_lane1_go", "light_lane1_stop", "light_lane1_left", "light_lane1_right", "light_lane2_go", "light_lane2_stop", "light_lane2_left", "light_lane2_right", "light_lane3_go", "light_lane3_stop", "light_lane3_left", "light_lane3_right"],
	"w1_gantry_4": ["light_board", "light_beacon_l", "light_beacon_r", "light_lane1_go", "light_lane1_stop", "light_lane1_left", "light_lane1_right", "light_lane2_go", "light_lane2_stop", "light_lane2_left", "light_lane2_right", "light_lane3_go", "light_lane3_stop", "light_lane3_left", "light_lane3_right", "light_lane4_go", "light_lane4_stop", "light_lane4_left", "light_lane4_right"],
	"w1_gantry_cantilever": ["light_board", "light_flash_l", "light_flash_r"],
	"w1_low_beam": ["light_strip", "light_flash_l", "light_flash_r"],
	"w1_low_beam_end": [],
	"w1_sign_chevron": ["light_strip"],
	"w1_sign_exit": ["light_flash_l", "light_flash_r"],
	"w1_container_20": ["light_strip_l", "light_strip_r"],
	"w1_container_40": ["light_strip_l", "light_strip_r"],
	"w1_stack_low": ["light_strip_l", "light_strip_r", "light_marker_upper_1"],
	"w1_stack_step": ["light_strip_l", "light_strip_r", "light_marker_bay_1_tier_1"],
	"w1_stack_high": ["light_strip_l", "light_strip_r", "light_flood", "fx_glow_flood"],
	"w1_stack_roadblock_3": ["light_beacon_l", "light_beacon_r", "fx_glow_beacon_l", "fx_glow_beacon_r"],
	"w1_mark_ahead": [],
	"w1_mark_left": [],
	"w1_mark_right": [],
	"w1_mark_merge_left": [],
	"w1_mark_merge_right": [],
	"w1_mark_gore": [],
	"w1_mark_hatch": [],
	"w1_mark_stop": [],
	"w1_mark_bars": [],
	"w1_mark_edge": [],
	"w1_mark_x": [],
	"w1_mark_chevron_red": ["light_strip"],
	"w1_mark_studs": ["light_stud"],
	"w1_tower_a": ["light_windows", "light_crown", "light_beacon_mast"],
	"w1_tower_b": ["light_windows", "light_beacon_roof"],
	"w1_tower_c": ["light_windows", "light_beacon_roof"],
	"w1_block_low": ["light_windows"],
	"w1_skyline_card": ["light_skyline"],
	"w1_ship": ["light_windows", "light_strip_deck", "light_strip_waterline", "light_beacon_masthead"],
	"w1_tank_farm": ["light_lamp_1", "light_strip_1", "light_beacon_1", "light_rack"],
	"w1_toll_bay": ["light_fascia", "fx_glow_fascia", "light_bar_go", "light_bar_stop", "light_bar_wait", "light_edge_front", "light_edge_back", "light_down_1"],
	"w1_toll_island": ["light_booth", "light_go", "light_stop", "light_wait", "light_marker"],
	"w1_toll_end": ["light_fascia", "fx_glow_fascia", "light_edge_front", "light_edge_back"],
	"w1_toll_boom": ["boom", "light_boom"],
	"w1_deck_edge": ["light_strip"],
	"w1_barrier": ["light_strip_l", "light_strip_r"],
	"w1_barrier_end": ["light_strip_l", "light_strip_r", "light_marker"],
	"w1_span_2": ["light_marker_l", "light_marker_r"],
	"w1_span_3": ["light_marker_l", "light_marker_r"],
	"w1_span_4": ["light_marker_l", "light_marker_r"],
	"w1_pier_2": ["light_marker_l", "light_marker_r"],
	"w1_pier_3": ["light_marker_l", "light_marker_r"],
	"w1_pier_4": ["light_marker_l", "light_marker_r"],
	"w1_retaining_wall": ["light_strip"],
	"w1_joint": [],
	"w1_joint_edge": [],
	"hands": [],
	"w1_crane_sts": ["boom", "trolley", "spreader", "hoist_lines", "light_beacon_apex", "light_beacon_tip", "light_beacon_back", "fx_glow_apex", "light_cab", "light_flood_boom_1", "light_flood_portal_l", "light_sensor"],
	"w1_crane_rtg": ["trolley", "spreader", "hoist_lines", "light_beacon_l", "light_beacon_r", "fx_glow_l", "fx_glow_r", "light_cab", "light_flood_front_1", "light_flood_rear_1", "light_sensor"],
	"w1_crane_far": ["light_beacon_apex", "light_beacon_tip", "light_beacon_back", "fx_glow_apex"],
	"w1_crane_far_up": ["light_beacon_apex", "light_beacon_tip", "light_beacon_back", "fx_glow_apex"],
	"w1_noise_wall": ["light_strip", "light_cap"],
	"w1_fence": ["light_marker", "fx_glow_1", "fx_glow_2"],
	"w1_fence_gate": ["gate", "light_flash", "fx_glow"],
	"w1_guard_rail": ["light_marker"],
	"w1_guard_rail_end": ["light_marker"],
	"w1_port_gate_3": ["arm_1", "arm_2", "light_arm_1", "light_arm_2", "fx_glow_arm_1", "fx_glow_arm_2", "light_band",
		"light_edge_l", "light_edge_r", "light_cabin", "light_beacon_l", "light_beacon_r", "fx_glow_l", "fx_glow_r",
		"light_down_1", "light_down_2", "light_down_3"],
	"w1_warehouse_bay": ["light_door", "light_plate", "fx_glow", "fx_door_wash"],
	"w1_warehouse_end": ["light_door", "fx_glow"],
	"w1_control_tower": ["radar", "light_cab", "light_beacon", "light_strip", "light_stair", "fx_glow"],
	"w1_floodlight_mast": ["light_flood", "light_beacon", "fx_glow", "fx_glow_beacon", "beam_cone"],
	"w1_lift_tower": ["light_count_0", "light_count_1", "light_count_2", "light_count_3", "light_count_4",
		"fx_count_0", "fx_count_1", "fx_count_2", "fx_count_3", "fx_count_4", "light_flash", "light_beacon", "fx_glow"],
	"w1_lift_leaf": ["leaf", "light_tip", "light_chord_l", "light_chord_r"],
	"w1_lift_hinge": ["light_flash"],
	"w1_lift_span": ["light_chord_l", "light_chord_r"],
	"w1_lift_gate": ["light_board", "light_frame", "light_side_l", "light_side_r", "light_chevron_l", "light_chevron_r", "fx_glow"],
	"w1_lift_boom": ["boom", "light_boom", "light_flash_l", "light_flash_r"],
	"w1_lift_boom_broken": ["boom", "light_boom", "light_flash_l", "light_flash_r"],
	"w1_cone": ["light_band"],
	"w1_cone_row": ["light_band", "body_cone_1", "body_cone_2", "body_cone_3", "body_cone_4"],
	"w1_cone_taper": ["light_band"],
	"w1_delineator": ["light_marker"],
	"w1_barrel": ["light_flash", "fx_glow"],
	"w1_bollard": ["light_marker"],
	"w1_guard_hoop": [],
	"w1_block": [],
	"w1_block_beacon": ["light_beacon", "fx_glow"],
	"w1_water_barrier": ["light_marker_1", "light_marker_2", "light_marker_3", "fx_glow_1", "fx_glow_2", "fx_glow_3"],
	"w1_crash_cushion": ["light_flash_l", "light_flash_r", "fx_glow_l", "fx_glow_r"],
	"w1_arrow_board": ["light_arrow_left", "light_arrow_right", "light_bar", "fx_glow"],
	"w1_beacon_post": ["beacon", "light_beacon", "fx_glow"],
	"w1_railing": ["light_marker"],
	"w1_toll_plaza_3": ["boom_1", "boom_3", "light_boom_1", "light_boom_3", "light_booth_1", "light_booth_2", "light_booth_3",
		"light_go_1", "light_go_2", "light_go_3", "light_stop_1", "light_stop_2", "light_stop_3",
		"light_bar_go_1", "light_bar_go_2", "light_bar_go_3", "light_bar_stop_1", "light_bar_stop_2", "light_bar_stop_3",
		"light_fascia_1", "light_fascia_2", "light_fascia_3", "light_edge_front_1", "light_edge_back_1"],
	# World 2's mechanic pieces and the dry_run kit (art/scenery.md, second part).
	"w2_leaf": ["light_pad", "light_edge", "light_sensor", "light_beacon_l", "light_beacon_r"],
	"w2_pier": ["light_stop_l", "light_stop_r", "light_go_l", "light_go_r", "light_strip_l", "light_strip_r",
		"light_beacon_l", "light_beacon_r"],
	"w2_crest_block": ["fx_crack", "fx_dust"],
	"w2_stop_lamp": ["light_stop", "light_go", "light_sensor"],
	"w2_jet": ["fx_glow", "fx_jet", "fx_spray"],
	"w2_mark_wait": [],
	"w2_kicker_lip": ["light_edge"],
	"w2_mark_kicker": ["light_chevron"],
	"w2_gap_face": [],
	"w2_trestle_span": ["fx_crack", "fx_dust"],
	"w2_ledge": [],
	"w2_deck_break_3": [],
	"w2_deck_break_2": [],
	"w2_slab_fallen": [],
	"w2_board_2": ["light_board", "light_arrow_1", "light_arrow_2", "light_cross_1", "light_cross_2",
		"light_beacon_l", "light_beacon_r"],
	"w2_board_3": ["light_board", "light_arrow_1", "light_arrow_2", "light_arrow_3",
		"light_cross_1", "light_cross_2", "light_cross_3", "light_beacon_l", "light_beacon_r"],
	"w2_board_4": ["light_board", "light_arrow_1", "light_arrow_2", "light_arrow_3", "light_arrow_4",
		"light_cross_1", "light_cross_2", "light_cross_3", "light_cross_4", "light_beacon_l", "light_beacon_r"],
	"w2_board_side": ["light_board", "light_flash_l", "light_flash_r"],
	"w2_climb_sign": ["light_arrow", "light_lamp", "fx_glow"],
	"w2_sign_blank_a": [],
	"w2_sign_blank_b": [],
	"w2_sign_chevron": ["light_strip"],
	"w2_shell_van": ["half_l", "half_r"],
	"w2_shell_container": ["half_l", "half_r"],
	"w2_gust_band": ["fx_sand_0", "fx_sand_1", "fx_sand_2", "fx_sand_3"],
	"w2_dust_devil": ["fx_devil_0", "fx_devil_1", "fx_devil_2"],
	"w2_windsock": ["sock"],
	"w2_panel": ["light_chevron"],
	"w2_panel_joint": [],
	"w2_panel_end": [],
	"w2_rubble_wall_3": ["light_arch", "light_beacon_l", "light_beacon_r"],
	"w2_rock_pile_a": [],
	"w2_rock_pile_b": [],
	"w2_boulder": [],
	"w2_boulder_ring": ["fx_ring", "fx_disc"],
	"w2_rock_net": ["jaw", "light_warn", "light_sensor", "fx_glow"],
	"w2_dam_face": ["fx_water_1", "fx_water_2", "fx_water_3", "fx_water_4"],
	"w2_dam_tower": [],
	"w2_water": [],
	"w2_crusher": ["light_beacon", "light_sensor"],
	"w2_conveyor": [],
	"w2_silo": [],
	"w2_stockpile": [],
	"w2_quarry_bench": [],
	"w2_tank": [],
	"w2_shed": [],
	"w2_wall_a": [],
	"w2_wall_b": [],
	"w2_wall_c": [],
	"w2_wall_low": [],
	"w2_wall_top": [],
	"w2_rock_step": [],
	"w2_cut_wall": [],
	"w2_talus": [],
	"w2_spire": [],
	"w2_gate_pillar": [],
	"w2_tunnel_portal_2": [],
	"w2_tunnel_portal_3": [],
	"w2_deck_edge": ["light_strip"],
	"w2_guard_rail": ["light_strip"],
	"w2_guard_rail_end": [],
	"w2_span_2": [],
	"w2_span_3": [],
	"w2_span_4": [],
	"w2_bent_2": [],
	"w2_bent_3": [],
	"w2_bent_4": [],
	"w2_sand_drift_a": [],
	"w2_sand_drift_b": [],
	"w2_mesa_a": [],
	"w2_mesa_b": [],
	"w2_butte": [],
	"w2_rim_far": [],
	"w2_power_pole": [],
	"w2_power_pole_lean": [],
	"w2_power_wire": [],
	"w2_scrub_a": [],
	"w2_scrub_b": [],
	"w2_scrub_c": [],
	"w2_rocks_small": [],
	"w2_fence": [],
}

var check := Check.new("models")

func _initialize() -> void:
	await process_frame
	var found := 0
	for file in DirAccess.get_files_at(MODELS):
		if not file.ends_with(".json") or file.ends_with(".hull.json"):
			continue
		var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MODELS + file))
		if not String(record.get("source", "")).begins_with(SOURCE):
			continue  # the first game's models
		found += 1
		_check_model(file.get_basename(), record)
	check.fact("models", found)
	var missing: Array[String] = []
	for name: String in REQUIRED:
		if not FileAccess.file_exists(MODELS + name + ".glb"):
			missing.append(name)
	check.ok("every model of the card is delivered", missing.is_empty(), str(missing))
	check.finish(self)

func _check_model(name: String, record: Dictionary) -> void:
	var scene: PackedScene = load(MODELS + name + ".glb")
	if not check.ok("%s: GLB loads" % name, scene != null):
		return
	var model := scene.instantiate() as Node3D
	root.add_child(model)
	var hull_path := MODELS + name + ".hull.json"
	if not check.ok("%s: hull file exists" % name, FileAccess.file_exists(hull_path)):
		model.free()
		return
	var hull := Hull.of(name)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(hull_path))
	var report: Dictionary = record.get("hull_check", {})
	if hull.shapes.is_empty():
		# A pickup has a volume instead; scenery nothing can touch (a road
		# marking, a far backdrop) says so with kit.no_collision(reason).
		check.ok("%s: no solid hull, so a pickup volume or a no_collision reason" % name,
			data.get("volumes", []).size() > 0 or String(data.get("no_collision", "")) != "")
	else:
		check.ok("%s: Blender hull check passed" % name, bool(report.get("ok", false)), JSON.stringify(report).left(300))
	var inverse := model.global_transform.affine_inverse()
	# Named parts the game finds.
	var wanted: Array = REQUIRED.get(name, [])
	for part: String in wanted:
		check.ok("%s: has part %s" % [name, part], model.find_child(part, true, false) != null)
	for part: String in data.get("parts", {}):
		var node := model.find_child(part, true, false) as Node3D
		if check.ok("%s: moving part %s exists" % [name, part], node != null):
			var pivot := Vector3(data.parts[part].pivot[0], data.parts[part].pivot[1], data.parts[part].pivot[2])
			check.close("%s: %s origin is its pivot (m)" % [name, part], (inverse * node.global_position).distance_to(pivot), 0.0, 0.01)
	# An animated model (the hands) lists its clips in its record; each must
	# be in the imported scene's AnimationPlayer under that name.
	var clips: Array = record.get("animations", [])
	if not clips.is_empty():
		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if check.ok("%s: has an AnimationPlayer" % name, player != null):
			for clip: String in clips:
				check.ok("%s: has animation %s" % [name, clip], player.has_animation(clip))
	if hull.shapes.is_empty():
		model.free()
		return
	# Solid mesh against the hull, and the triangles for the top rays.
	# kit.out_of_reach: a tall set piece (a crane) has no hull above this height.
	var ceiling := float((data.get("out_of_reach", {}) as Dictionary).get("above_y", INF))
	var worst := 0.0
	var worst_at := ""
	var tris := PackedVector3Array()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		# Not solid: effects, beams, thin decoration (looks_) and wheels (gear_),
		# which ride below the hull floor on the vehicle's ray-cast wheels.
		if mi.name.begins_with("fx_") or mi.name.begins_with("beam_") or mi.name.begins_with("looks_") or mi.name.begins_with("gear_"):
			continue
		var xf := inverse * mi.global_transform
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for v in verts:
				var p := xf * v
				if p.y >= ceiling:
					continue
				var d := hull.sdf(p)
				if d > worst:
					worst = d
					worst_at = "%s at %s" % [mi.name, p]
			# Lamps on a walkable top (beacons, pad glow) are decoration the
			# player's feet pass through, as in the Blender check's top rays.
			if mi.name.begins_with("light_"):
				continue
			if index.is_empty():
				for v in verts:
					tris.append(xf * v)
			else:
				for i in index:
					tris.append(xf * verts[i])
	check.at_most("%s: solid mesh outside the hull (m) %s" % [name, worst_at], worst, SIDE + SLACK)
	var cargo_tris := _cargo_faces(hull)
	for t: Dictionary in hull.tops:
		var surface := cargo_tris if t.get("cargo", false) else tris
		var top_worst := 0.0
		for fx in [0.2, 0.5, 0.8]:
			for fz in [0.2, 0.5, 0.8]:
				var x := lerpf(float(t.x0), float(t.x1), fx)
				var z := lerpf(float(t.z0), float(t.z1), fz)
				var y := lerpf(float(t.y0), float(t.y1), fz)
				var hit := _ray_down(surface, Vector3(x, y + 1.0, z))
				top_worst = maxf(top_worst, absf(hit - y))
		check.at_most("%s: top %s matches the drawn surface (m)" % [name, t.name], top_worst, TOP + SLACK)
	model.free()

## The flatbed is also used empty. Strapped tops are checked against the
## separate crates at the attachment offsets while the bare deck stays testable.
func _cargo_faces(hull: Hull) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for c: Dictionary in hull.cargo:
		var scene: PackedScene = load(MODELS + c.model + ".glb")
		var item := scene.instantiate() as Node3D
		root.add_child(item)
		item.position = c.center
		for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
			if mi.name.begins_with("light_") or mi.name.begins_with("looks_") or mi.name.begins_with("fx_") or mi.name.begins_with("beam_"):
				continue
			faces.append_array(mi.global_transform * mi.mesh.get_faces())
		item.free()
	return faces

## Height of the highest triangle under `from` (within 3 m), or INF.
func _ray_down(tris: PackedVector3Array, from: Vector3) -> float:
	var best := -INF
	var i := 0
	while i < tris.size():
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.DOWN, tris[i], tris[i + 1], tris[i + 2])
		if hit != null and (hit as Vector3).y > best and from.y - (hit as Vector3).y <= 3.0:
			best = (hit as Vector3).y
		i += 3
	return best if best > -INF else INF
