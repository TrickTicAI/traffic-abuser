## The scenery never gets in the way. On each of World 1's levels, on every
## difficulty, and on World 2's sampler road (every World 2 theme in turn),
## with everything placed (density 1):
##  - no solid piece overlaps the lanes, an exit lane, an on-ramp or an upper
##    road below the clear envelope, or a hazard's space;
##  - nothing crosses a line of sight to a hazard (its lanes and its warning
##    lamps) from a van roof 150 m back in any lane of its road, and nothing
##    hides them over a stretch of the approach (the same line blocked at two
##    places 5 m apart in a row, all the way in);
##  - the same level and seed give the same placements, another seed others;
##  - the quality setting changes no solid piece.
## The overlap checks here are made in the world (outlines on the ground and
## heights), not with the placer's own road-coordinate boxes.
extends "res://tests/level/check.gd"

const CANOPY_FIXTURE := "res://tests/level/fixtures/build2/05_toll.gd"
const LEVELS := ["res://levels/w1/01_clock_in.gd", "res://levels/w1/02_fast_lane.gd", "res://levels/w1/03_spill.gd",
	"res://levels/w1/04_double_decker.gd", "res://levels/w1/05_toll.gd", "res://levels/w1/06_contraflow.gd", "res://levels/w1/07_tanker_run.gd",
	"res://levels/w1/08_last_exit.gd"]
## World 2: a road through its eleven themes (tests/look/w2_sampler.gd). No lamp posts by day.
const W2_SAMPLER := "res://tests/look/w2_sampler.gd"
const CLEAR := 6.2
const STEP := 4.0
const EYE := 4.82                   # the eye of a runner standing on a van's roof

func _initialize() -> void:
	await process_frame
	for path: String in LEVELS + [CANOPY_FIXTURE]:
		for difficulty: String in LevelCatalog.DIFFICULTIES:
			await _level(path, difficulty)
	await _level(W2_SAMPLER, "standard", 0)
	await _world_2()
	await _same_again()
	done()

func _open(path: String, difficulty: String, seed_value := -1) -> LevelRun:
	var def := LevelBuilder.from_script(path)
	if seed_value >= 0:
		def.data.seed = seed_value
	var run := LevelRun.create(def, difficulty)
	root.add_child(run)
	run.build()
	return run

func _level(path: String, difficulty: String, lamps_at_least := 31) -> void:
	var run := _open(path, difficulty)
	await process_frame
	var d := Dressing.of(run, 1.0)
	var built := DressingBuild.make(d, 500.0)
	root.add_child(built)
	var name := "%s %s" % [path.get_file().get_basename(), difficulty]
	if path in LEVELS:
		_audit(run, d)
	var solid := built.solid_boxes()
	ok(d.placements.size() > 400 and solid.size() > 200 and d.lamps.size() >= lamps_at_least, "%s: %d placements, %d solid shapes, %d lamps" % [name, d.placements.size(), solid.size(), d.lamps.size()])
	for st: Dictionary in d.stretches:
		var n := 0
		for p: Dictionary in d.placements:
			n += 1 if String(p.theme) == String(st.theme) else 0
		ok(n > 0, "%s: the theme %s placed %d pieces" % [name, st.theme, n])

	# Where vehicles and the runner go, as outlines on the ground with a height.
	var zones: Array = []            # [name, outline (PackedVector2Array), surface height, s]
	_road_zones(zones, "the lanes", run.road, float(run.plan.lanes) * Road.LANE_WIDTH * 0.5, d.from_s, d.to_s)
	for uid: String in run.uppers:
		var up: Road = run.uppers[uid].road
		_road_zones(zones, "the upper road " + uid, up, float((run.uppers[uid].geo as LevelUpper).lanes) * Road.LANE_WIDTH * 0.5, up.from_s, up.to_s)
	for strip: Array in run.strips():
		var s := float(strip[0])
		while s < float(strip[1]):
			var s2 := minf(s + STEP, float(strip[1]))
			var c := float((strip[2] as Callable).call(s))
			var c2 := float((strip[2] as Callable).call(s2))
			var h := (float((strip[3] as Callable).call(s)) + float((strip[3] as Callable).call(s2))) * 0.5
			var a := run.road.frame(s)
			var b := run.road.frame(s2)
			zones.append(["an exit lane or on-ramp", PackedVector2Array([_flat(a * Vector3(c - 2.1, 0, 0)), _flat(b * Vector3(c2 - 2.1, 0, 0)),
				_flat(b * Vector3(c2 + 2.1, 0, 0)), _flat(a * Vector3(c + 2.1, 0, 0))]), (a.origin.y + b.origin.y) * 0.5 + h, s])
			s = s2
	var hazard_zones: Array = []
	for h: Hazard in run.hazards.list:
		var span := h.lane_span()
		var f := h.global_transform
		var base := f.origin.y
		hazard_zones.append([PackedVector2Array([_flat(f * Vector3(span.x, 0, -3.0)), _flat(f * Vector3(span.y, 0, -3.0)),
			_flat(f * Vector3(span.y, 0, 3.0)), _flat(f * Vector3(span.x, 0, 3.0))]), base, float(h.data.at), String(h.id)])
	var hits: Array[String] = []
	for sb: Dictionary in solid:
		var xf: Transform3D = sb.xform
		var box: AABB = sb.box
		var pts := PackedVector2Array()
		var y0 := INF
		var y1 := -INF
		var mid := Vector2.ZERO
		for i in 8:
			var w := xf * box.get_endpoint(i)
			pts.append(_flat(w))
			mid += _flat(w) / 8.0
			y0 = minf(y0, w.y)
			y1 = maxf(y1, w.y)
		var outline := Geometry2D.convex_hull(pts)
		var reach := 0.0
		for p in pts:
			reach = maxf(reach, (p - mid).length())
		for z: Array in zones:
			var zo: PackedVector2Array = z[1]
			if (zo[0] - mid).length() > reach + 12.0:
				continue
			if y0 < float(z[2]) + CLEAR and y1 > float(z[2]) - 0.3 and not Geometry2D.intersect_polygons(outline, zo).is_empty():
				hits.append("%s at %d m in %s" % [sb.piece, roundi(float(sb.s)), z[0]])
				break
		for hz: Array in hazard_zones:
			var zo: PackedVector2Array = hz[0]
			if (zo[0] - mid).length() > reach + 20.0:
				continue
			if y0 < float(hz[1]) + 9.0 and y1 > float(hz[1]) - 0.3 and not Geometry2D.intersect_polygons(outline, zo).is_empty():
				hits.append("%s at %d m in the space of the hazard %s" % [sb.piece, roundi(float(sb.s)), hz[3]])
	ok(hits.is_empty(), "%s: no solid piece stands in the lanes, an exit lane, an on-ramp, an upper road or a hazard's space (%d shapes against %d outlines)%s" % [
		name, solid.size(), zones.size() + hazard_zones.size(), "" if hits.is_empty() else ": " + str(hits.slice(0, 8))])

	# Sight lines: every hazard, its lanes and its warning lamps, from a roof in every lane of its road.
	var occluders: Array = []        # [inverse xform, box, piece, s]
	for p: Dictionary in d.placements:
		if String(p.rule) in ["line", "skyline", "far"]:
			continue
		var info := DressKit.piece(String(p.piece), int(p.lanes))
		var boxes: Array = info.boxes if bool(info.solid) and not (info.boxes as Array).is_empty() else [info.bounds]
		for box: AABB in boxes:
			occluders.append([(p.xform as Transform3D).affine_inverse(), box, String(p.piece), float(p.s)])
	var blocked: Array[String] = []
	var lines := 0
	for h: Hazard in run.hazards.list:
		var at := float(h.data.at)
		var targets: Array[Vector3] = []
		for lane: Variant in h.data.lanes:
			targets.append(d.lane_point(int(lane), at, 2.0))
			targets.append(d.lane_point(int(lane), at, 4.7))
		for lamp: MeshInstance3D in h._lamps:
			targets.append(lamp.global_position)
		var up := run.def.upper_of(int(h.data.lanes[0]))
		var lanes: Array[int] = []
		if up.is_empty():
			for l in range(1, run.plan.lanes + 1):
				lanes.append(l)
		else:
			for k in int(up.lanes):
				lanes.append(-k if String(up.side) == "left" else run.plan.lanes + 1 + k)
		var near: Array = []
		for o: Array in occluders:
			if float(o[3]) > at - 190.0 and float(o[3]) < at + 30.0:
				near.append(o)
		# From 150 m back nothing may cross a line; nearer (every 5 m) nothing may be in the
		# way of the same line at two places in a row: that is a hazard hidden over a stretch
		# of the approach, where a thin post flicking across within 5 m of travel hides nothing.
		for lane in lanes:
			var was := {}            # [target, occluder] -> the last place where it was in the way
			var back := 150.0
			var place := 0
			while back >= 5.0:
				place += 1
				var eye_s := at - back
				back -= 5.0
				if not up.is_empty() and not run.def.upper_road(String(up.id)).covers(eye_s):
					continue
				var eye := d.lane_point(lane, eye_s, EYE)
				for ti in targets.size():
					lines += 1
					for oi in near.size():
						var o: Array = near[oi]
						if float(o[3]) < eye_s - 20.0:
							continue
						if (o[1] as AABB).intersects_segment((o[0] as Transform3D) * eye, (o[0] as Transform3D) * targets[ti]):
							var key := ti * 100000 + oi
							if place == 1 or int(was.get(key, -9)) == place - 1:
								var what := "%s at %d m hides %s from lane %d, %d m back" % [o[2], roundi(float(o[3])), h.id, lane, roundi(at - eye_s)]
								if not blocked.has(what):
									blocked.append(what)
							was[key] = place
	if run.hazards.list.is_empty():
		ok(true, "%s has no hazard to keep in sight" % name)
	else:
		ok(blocked.is_empty(), "%s: nothing crosses a line of sight from 150 m back, and nothing hides a hazard or its lamps over a stretch of the approach (%d hazards, %d lines)%s" % [
			name, run.hazards.list.size(), lines, "" if blocked.is_empty() else ": %d blocked, %s" % [blocked.size(), blocked.slice(0, 6)]])

	# Tall pieces keep off the hazards, the checkpoints and the gate.
	var tall_near := 0
	for p: Dictionary in d.placements:
		if bool(DressKit.piece(String(p.piece), int(p.lanes)).tall):
			for h: Hazard in run.hazards.list:
				tall_near += 1 if absf(float(h.data.at) - float(p.s)) < 9.0 else 0
			tall_near += 1 if absf(run.finish_s - float(p.s)) < 9.0 else 0
	ok(tall_near == 0, "%s: no lamp post, sign or gantry within 9 m of a hazard or the gate" % name)
	# No big frame beside the road where a hazard is coming up (it could be taken for the hazard).
	var frames := 0
	for p: Dictionary in d.placements:
		if bool(DressKit.piece(String(p.piece), int(p.lanes)).busy):
			for h: Hazard in run.hazards.list:
				frames += 1 if float(p.s) > float(h.data.at) - 150.0 and float(p.s) < float(h.data.at) + 40.0 else 0
	ok(frames == 0, "%s: no yard crane or tower beside the road from 150 m before a hazard to 40 m after" % name)
	# ...and off a fixed structure the runner crosses on (the toll canopy), whose roof is a place to stand.
	var fixed := 0
	for f: Dictionary in run.def.data.flows:
		var kinds: Array = f.get("kinds", [])
		if kinds.is_empty() or not bool(LevelCatalog.vehicle(String(kinds[0])).get("fixture", false)):
			continue
		fixed += 1
		var front := float(f.front)
		var length := float(LevelCatalog.vehicle(String(kinds[0])).length)
		var beside := 0
		for p: Dictionary in d.placements:
			if bool(DressKit.piece(String(p.piece), int(p.lanes)).tall) and float(p.s) > front - length - 9.0 and float(p.s) < front + 9.0:
				beside += 1
		ok(beside == 0, "%s: no tall piece beside the fixed structure %s (%d to %d m)" % [name, f.id, roundi(front - length), roundi(front)])
	if path == CANOPY_FIXTURE:
		ok(fixed == 1, "%s has its canopy to keep clear of" % name)
	built.free()
	run.free()
	await process_frame

func _road_zones(zones: Array, what: String, road: Road, half: float, from: float, to: float) -> void:
	var s := maxf(from, road.from_s)
	while s < minf(to, road.to_s):
		var s2 := s + STEP
		if road.has_surface(s) and road.has_surface(s2):
			var a := road.frame(s)
			var b := road.frame(s2)
			zones.append([what, PackedVector2Array([_flat(a * Vector3(-half, 0, 0)), _flat(b * Vector3(-half, 0, 0)), _flat(b * Vector3(half, 0, 0)),
				_flat(a * Vector3(half, 0, 0))]), (a.origin.y + b.origin.y) * 0.5, s])
		s = s2

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## World 2's own rules: every theme is used and places only World 2's pieces, no city skyline
## stands round the canyon, no edge piece hangs over a gap... and a level that still names
## World 1's themes is dressed as the canyon floor, never as the port.
func _world_2() -> void:
	var run := _open(W2_SAMPLER, "standard")
	await process_frame
	var d := Dressing.of(run, 1.0)
	var themes: Array[String] = []
	for st: Dictionary in d.stretches:
		themes.append(String(st.theme))
	ok(themes == DressKit.W2_THEMES, "the sampler runs through World 2's themes in order: %s" % [themes])
	var foreign: Array[String] = []
	for p: Dictionary in d.placements:
		if not String(p.model).begins_with("w2_") and not foreign.has(String(p.model)):
			foreign.append(String(p.model))
	ok(foreign.is_empty(), "nothing of World 1 stands in World 2 (no deck edge, lamp post, skyline card)%s" % ("" if foreign.is_empty() else ": " + str(foreign)))
	var walls := 0
	var near := INF
	for p: Dictionary in d.placements:
		if String(p.piece).begins_with("w2_wall_") and bool(p.solid):
			walls += 1
			var at := d.road_point((p.xform as Transform3D).origin, float(p.s))
			near = minf(near, absf(at.y) - run.side_edge(at.x, signf(at.y), 30.0))
	ok(walls > 100 and near >= 3.0, "%d solid wall modules, the nearest face %.1f m outside a paved edge (at least 3)" % [walls, near])
	# A wire hangs between two poles: none is left reaching for a pole the keep-clear rules took away.
	var poles: Array[Vector3] = []
	for p: Dictionary in d.placements:
		if String(p.piece) == "w2_power_pole":
			poles.append((p.xform as Transform3D).origin)
	var wires := 0
	var loose := 0
	for p: Dictionary in d.placements:
		if String(p.piece) != "w2_power_wire":
			continue
		wires += 1
		var xf: Transform3D = p.xform
		for end: Vector3 in [xf.origin, xf * Vector3(0.0, 0.0, -36.0)]:
			var held := false
			for at: Vector3 in poles:
				held = held or at.distance_to(end) < 2.5
			loose += 0 if held else 1
	ok(wires > 20 and loose == 0, "%d power wires, each between two standing poles (%d loose ends)" % [wires, loose])
	# The dam: its face under the crest, its water beside it, tiled along the stretch from the centre line.
	var dam := {}
	for p: Dictionary in d.placements:
		if String(p.theme) == "dam_crest" and String(p.rule) == "far":
			dam[String(p.piece)] = int(dam.get(String(p.piece), 0)) + 1
	ok(int(dam.get("w2_dam_face", 0)) >= 2 and int(dam.get("w2_water", 0)) >= 1 and int(dam.get("w2_dam_tower", 0)) == 1,
		"the dam crest has its face, water and tower: %s" % [dam])
	run.free()
	# A gap in the old road: no kerb, rail, girder or bent hangs in it (the level's own pieces frame a gap).
	var holed := LevelBuilder.from_script(W2_SAMPLER)
	var gap_from := 0.0
	for st: Dictionary in holed.data.look.themes:
		if String(st.theme) == "old_viaduct":
			gap_from = float(st.from) + 96.0
	holed.data.road.gaps = [{"id": "g", "from": gap_from, "to": gap_from + 48.0}]
	var hrun := LevelRun.create(holed, "standard")
	root.add_child(hrun)
	if hrun.def != null:
		hrun.build()
		await process_frame
		var hd := Dressing.of(hrun, 1.0)
		var in_gap: Array[String] = []
		var beside := 0
		for p: Dictionary in hd.placements:
			if String(p.rule) in ["edge", "under"] and float(p.s) > gap_from + 6.5 and float(p.s) < gap_from + 41.5:
				in_gap.append("%s at %.0f" % [p.piece, float(p.s)])
			beside += 1 if String(p.piece) == "w2_deck_edge" and absf(float(p.s) - gap_from) < 60.0 else 0
		ok(gap_from > 0.0 and in_gap.is_empty() and beside > 4, "nothing of the old road hangs in a gap (%d kerb tiles beside it)%s" % [beside,
			"" if in_gap.is_empty() else ": " + str(in_gap)])
	else:
		ok(false, "the sampler with a gap is a level: %s" % [hrun.problems])
	hrun.free()
	# Terraces: a rock step under the shelf road's inner edge, no kerb between the two roads, the wall standing at the shelf's height.
	var stepped := LevelBuilder.from_script(W2_SAMPLER)
	stepped.data.look.themes = [{"theme": "terraces", "from": 0.0}]
	stepped.data.road.upper = [{"id": "shelf", "side": "left", "lanes": 2, "from": 400.0, "to": 1400.0, "gap": 3.6, "heights": [[400.0, 8.0], [1400.0, 8.0]]}]
	var srun := LevelRun.create(stepped, "standard")
	root.add_child(srun)
	if srun.def != null:
		srun.build()
		await process_frame
		var sd := Dressing.of(srun, 1.0)
		var steps := 0
		var kerbs := 0
		var walls_up := 0
		var walls_low := 0
		for p: Dictionary in sd.placements:
			steps += 1 if String(p.piece) == "w2_rock_step" and String(p.road) == "shelf" else 0
			kerbs += 1 if String(p.piece) == "kerb" else 0
			if String(p.piece) in DressKit.W2_WALLS and float(p.s) > 500.0 and float(p.s) < 1300.0:
				var up := sd.road_point((p.xform as Transform3D).origin, float(p.s)).z
				walls_up += 1 if absf(up - 7.4) < 0.3 else 0
				walls_low += 1 if up < 6.0 else 0
		ok(steps > 60 and kerbs == 0 and walls_up > 20 and walls_low == 0,
			"terraces: %d rock steps under the shelf road, %d kerbs, %d wall pieces at its height (%d below it)" % [steps, kerbs, walls_up, walls_low])
	else:
		ok(false, "the sampler with a shelf road is a level: %s" % [srun.problems])
	srun.free()
	# A level written before World 2 had themes: World 1's names give way to the canyon floor.
	var def := LevelBuilder.from_script(W2_SAMPLER)
	def.data.look.themes = [{"theme": "port_approach", "from": 0.0}, {"theme": "container_yard", "from": 900.0}]
	var old := LevelRun.create(def, "standard")
	root.add_child(old)
	old.build()
	await process_frame
	var od := Dressing.of(old, 1.0)
	var port := 0
	for p: Dictionary in od.placements:
		port += 1 if String(p.model).begins_with("w1_") else 0
	ok(od.stretches.size() == 1 and String(od.stretches[0].theme) == "canyon_floor" and port == 0,
		"a dry_run level that names World 1's themes is dressed as the canyon floor (%d port pieces)" % port)
	old.free()
	await process_frame

## The same seed gives the same scenery, another seed other scenery, and the quality never changes what is solid.
func _same_again() -> void:
	for path: String in LEVELS + [W2_SAMPLER]:
		var name := path.get_file().get_basename()
		var a := _open(path, "standard")
		var first := Dressing.of(a, 1.0)
		var b := _open(path, "standard")
		var second := Dressing.of(b, 1.0)
		ok(first.signature() == second.signature() and first.placements.size() == second.placements.size(), "%s: built twice, the %d placements are the same" % [name, first.placements.size()])
		var c := _open(path, "standard", int(a.def.data.seed) + 1)
		var other := Dressing.of(c, 1.0)
		ok(other.signature() != first.signature(), "%s: another seed gives other scenery" % name)
		var solid_full := _solid_lines(first)
		for density: float in [float(WorldLook.QUALITY.low.density), float(WorldLook.QUALITY.medium.density)]:
			var e := _open(path, "standard")
			var thin := Dressing.of(e, density)
			ok(_solid_lines(thin) == solid_full and thin.placements.size() < first.placements.size(),
				"%s: at density %.2f the solid pieces are the same %d, with %d placements instead of %d" % [name, density, solid_full.size(), thin.placements.size(), first.placements.size()])
			e.free()
		a.free()
		b.free()
		c.free()
		await process_frame

static func _solid_lines(d: Dressing) -> PackedStringArray:
	var out := PackedStringArray()
	for line in d.signature().split("\n"):
		if line.contains(" solid "):
			out.append(line)
	return out

# The plan covers late spawns and cross traffic too. Check each hazard's
# instantiated scene, even when it starts hidden, plus every placed model.
const ART := {
	"cluster_ram": ["hz_ram"], "bulldozer": ["hz_bulldozer"], "laser": ["hz_sweep_laser"],
	"wrecking_ball": ["hz_wrecking_ball"], "head_on": ["w1_cone", "w1_beacon_post"],
	"booth_lamps": ["w1_toll_bay", "w1_toll_island", "w1_toll_boom"],
	# Activated effects on real vehicles. Loose cargo is spawned at the spill.
	"load_spill": [], "fire_front": [], "tanker_blast": [],
}

var _workshop := {}

func _final_model(key: String) -> bool:
	if not _workshop.has(key):
		var path := (DressKit.MODELS % key).get_basename() + ".json"
		var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
		_workshop[key] = ResourceLoader.exists(DressKit.MODELS % key) and String(record.get("source", "")).begins_with("art/blender/models/")
	return _workshop[key]

func _audit(run: LevelRun, d: Dressing) -> void:
	var misses: Array[String] = []
	var landmarks := {}
	var models := {}
	for p: Dictionary in d.placements:
		var piece := DressKit.piece(p.piece, p.lanes)
		if piece.stand_in or not piece.exists or piece.parts.is_empty():
			misses.append(p.model)
		if p.rule == "landmark":
			landmarks[p.piece] = true
		models[p.model] = true
	var streams := run.plan.flows.duplicate()
	for c: Dictionary in run.def.data.road.get("crossings", []):
		streams.append_array(LevelCrossing.streams(c, run.difficulty))
		_require_art(run.cross, ["w1_cross_gantry"], misses)
	for flow: Dictionary in streams:
		for kind: String in flow.kinds:
			var spec := LevelCatalog.vehicle(kind)
			var key := String(spec.get("model", kind))
			if not spec.get("built", false):
				misses.append(kind)
			models[key] = true
	if run.lift_bridge != null:
		_require_art(run.lift_bridge, ["w1_lift_leaf", "w1_lift_boom", "w1_lift_hinge", "w1_lift_tower"], misses)
	misses.append_array(run.hazards.problems)
	for hz: Hazard in run.hazards.list:
		var required: Array = ART.get(hz.type, [])
		match hz.type:
			"barrels":
				required = [LevelBarrels.KINDS[LevelRoofDrum.kind_of(hz.data)]]
			"drop":
				required = ["w1_crane_rtg" if hz.params.crane == "over" else "hz_container_drop_rig",
					"hz_container" if hz.params.object == "container" else "hz_falling_girder"]
			"load_spill":
				models.crate = true
			_:
				if not ART.has(hz.type):
					misses.append("unreviewed " + hz.type)
		_require_art(hz, required, misses)
		for n: Node3D in hz.find_children("*", "Node3D", true, false):
			if n.has_meta("stand_in") and n.visible:
				misses.append(hz.id + "/" + str(n.name))
	for key: String in models:
		if not _final_model(key):
			misses.append(key)
	var label := run.id + " " + run.difficulty
	ok(not landmarks.is_empty(), "%s framed by %s" % [label, landmarks.keys()])
	ok(misses.is_empty(), "%s stand-ins: %s" % [label, misses])

func _require_art(node: Node, expected: Array, misses: Array[String]) -> void:
	var paths := {}
	for child: Node in node.find_children("*", "Node3D", true, false):
		if not child.scene_file_path.is_empty():
			paths[child.scene_file_path] = true
	for key: String in expected:
		if not paths.has(DressKit.MODELS % key) or not _final_model(key):
			misses.append(str(node.name) + "/" + key)
