## every road end reads as one (LevelGapEdges, built by
## LevelDressing) on the road-end fixture (fixture_gap_edges.gd): a trench
## (the default edge), a canal (edge "water") and a plain gap (edge "none").
##   - the data: an unknown edge is refused; "none" and "water" are kept;
##   - the trench's banks: the lit bar along each edge, the hazard band and
##     the strip lights down each cut wall below the edge (the far bank's
##     facing the runner), the steel rails inside both paved edges that run
##     up to each edge and end there bent out over the gap and down, the cut's
##     floor and side walls; the canal: water and no floor; the plain gap:
##     nothing;
##   - looks only: no collision anywhere under them, nothing on the road
##     surface past an edge but flat lamps; the plan of the level with every
##     edge "none" is the same, vans falling into the trench as before;
##   - the W1 deck edge and its lamps stop where the road stops: no tile
##     reaches over a gap (Dressing).
## Played at the shipped movement preset; counts nothing on a clock.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/gap/fixture_gap_edges.gd")

func _initialize() -> void:
	await process_frame
	ok(Tuning.active().preset == Tuning.DEFAULT, "played at the shipped preset (%s)" % Tuning.active().preset)
	_data()
	var run := LevelRun.create(FIXTURE.make())
	ok(run.problems.is_empty(), "the fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	await process_frame
	_trench(run)
	_canal_and_plain(run)
	_looks_only(run)
	_plan_same()
	_dressing(run)
	run.queue_free()
	done()

func _data() -> void:
	var def: LevelDef = FIXTURE.make()
	ok(LevelBuilder.problems(def).is_empty(), "the fixture is sound data: %s" % [LevelBuilder.problems(def)])
	var by := {}
	for g: Dictionary in def.data.road.gaps:
		by[String(g.id)] = LevelGapEdges.edge_of(g)
	ok(by == {"trench": "trench", "canal": "water", "plain": "none"}, "each gap keeps its edge: %s" % [by])
	var b := LevelBuilder.new()
	b.level("bad-edge", "Bad edge").world(1, 1)
	b.road().lanes(2).straight(600).gap("g", 300, 320, "lava")
	b.stars(30.0, 40.0, 60.0).ranks(100, 200, 300, 400)
	b.finish(500)
	b.section("start").at(40)
	b.start_vehicle("van", 1, 16.0)
	has_text(LevelBuilder.problems(b.build()), "edge is \"trench\", \"water\" or \"none\", not 'lava'", "an unknown edge is refused")

func _node(run: LevelRun, path: String) -> Node3D:
	return run.get_node_or_null("Statics/" + path) as Node3D

func _s(run: LevelRun, n: Node3D) -> float:
	return run.road.track_s(n.global_position, 300.0)

func _trench(run: LevelRun) -> void:
	var from := LevelTuning.along(FIXTURE.TRENCH[0])
	var to := LevelTuning.along(FIXTURE.TRENCH[1])
	var root := _node(run, "GapEdge_trench")
	ok(root != null, "the trench has its edge (GapEdge_trench)")
	if root == null:
		return
	for tag: String in ["near", "far"]:
		var lip := root.get_node_or_null("Lip_" + tag) as Node3D
		var edge := from if tag == "near" else to
		ok(lip != null and absf(_s(run, lip) - edge) < 0.5, "%s bank: a lit bar along its edge at %.1f m" % [tag, edge])
		ok(root.get_node_or_null("Band_" + tag) != null, "%s bank: a hazard band under its edge" % tag)
		var lights := root.get_node_or_null("WallLights_" + tag) as Node3D
		var strips: Array = lights.find_children("strip_*", "MeshInstance3D", false, false) if lights != null else []
		var ribs: Array = lights.find_children("rib_*", "MeshInstance3D", false, false) if lights != null else []
		var below := strips.all(func(m: MeshInstance3D) -> bool: return m.global_position.y < run.road.path.point(edge).y - 0.3) \
			and ribs.all(func(m: MeshInstance3D) -> bool: return m.global_position.y < run.road.path.point(edge).y - 0.3)
		var on_face := strips.all(func(m: MeshInstance3D) -> bool: return absf(_s(run, m) - edge) < 0.3)
		ok(strips.size() >= 4 and ribs.size() >= 6 and below and on_face,
			"%s bank: its cut wall is lit below the edge (%d strips, %d ribs, all below it, on its face)" % [tag, strips.size(), ribs.size()])
		for side: String in ["L", "R"]:
			var rail := root.get_node_or_null("Rail_%s_%s" % [tag, side]) as Node3D
			if rail == null:
				ok(false, "%s bank, %s: a rail" % [tag, side])
				continue
			var beams: Array = rail.find_children("beam_*", "MeshInstance3D", false, false)
			var into := 1.0 if tag == "near" else -1.0
			var on_road := beams.all(func(m: MeshInstance3D) -> bool: return (_s(run, m) - edge) * into < 0.0)
			var nearest := INF
			for m: MeshInstance3D in beams:
				nearest = minf(nearest, absf(_s(run, m) - edge))
			var bent := rail.get_node_or_null("Bent") as Node3D
			var tip := bent.get_node_or_null("torn") as Node3D if bent != null else null
			var x_rail := run.road.side_at((beams[0] as MeshInstance3D).global_position, edge) if not beams.is_empty() else 0.0
			var out_over := tip != null and (_s(run, tip) - edge) * into > 0.5 and absf(run.road.side_at(tip.global_position, edge)) > absf(x_rail) + 0.5 \
				and tip.global_position.y < (beams[0] as MeshInstance3D).global_position.y - 0.3
			ok(beams.size() >= 6 and on_road and nearest < 2.0 and rail.get_node_or_null("Post_down") != null,
				"%s bank, %s: a steel rail runs up to the edge on the road side (%d lengths, the last %.1f m from it), its last post knocked askew" % [tag, side, beams.size(), nearest])
			ok(out_over, "%s bank, %s: its end is bent out over the gap and down, torn" % [tag, side])
	ok(root.get_node_or_null("Floor") != null and root.get_node_or_null("Side_L") != null and root.get_node_or_null("Side_R") != null and root.get_node_or_null("Water") == null,
		"a trench: a floor down in the cut and its side walls, no water")
	var fl := root.get_node_or_null("Floor") as Node3D
	ok(fl != null and fl.global_position.y < run.road.path.point(from).y - LevelGapEdges.WALL_DEPTH, "its floor lies below the lit walls")

func _canal_and_plain(run: LevelRun) -> void:
	var canal := _node(run, "GapEdge_canal")
	ok(canal != null and canal.get_node_or_null("Water") != null and canal.get_node_or_null("Floor") == null and canal.get_node_or_null("WallLights_far") != null
		and canal.get_node_or_null("Rail_near_L/Bent") != null, "edge \"water\": rails, lit walls and water down in the cut, no floor")
	ok(_node(run, "GapEdge_plain") == null, "edge \"none\": nothing")

func _looks_only(run: LevelRun) -> void:
	var solid: Array = []
	var nodes := 0
	for id: String in ["trench", "canal"]:
		var root := _node(run, "GapEdge_" + id)
		if root == null:
			continue
		nodes += root.find_children("*", "", true, false).size()
		solid.append_array(root.find_children("*", "CollisionObject3D", true, false))
		solid.append_array(root.find_children("*", "CollisionShape3D", true, false))
	ok(nodes > 100 and solid.is_empty(), "looks only: %d nodes, no collision among them (%d)" % [nodes, solid.size()])
	ok(not run.road.has_surface(LevelTuning.along(FIXTURE.TRENCH[0]) + 1.0), "the trench is still no road")

func _plan_same() -> void:
	var a := LevelPlan.make(FIXTURE.make()).live_trace()
	var b := LevelPlan.make(FIXTURE.make("none")).live_trace()
	var fell := a.log.filter(func(e: Dictionary) -> bool: return String(e.what) == "gone" and String(e.why).begins_with("fell into gap"))
	ok(fell.size() == 3, "the vans in lane 2 fall into the trench: %s" % [fell.map(func(e: Dictionary) -> String: return String(e.id))])
	ok(str(a.log) == str(b.log), "the plan is the same with every edge \"none\" (%d log lines)" % a.log.size())

func _dressing(run: LevelRun) -> void:
	var d := Dressing.of(run, 1.0)
	var over: Array = []
	var deck := 0
	for p: Dictionary in d.placements:
		if not ["deck_edge", "lamp"].has(String(p.piece)) or String(p.road) != "main":
			continue
		deck += 1 if String(p.piece) == "deck_edge" else 0
		var info := DressKit.piece(String(p.piece))
		var b: AABB = info.bounds
		var s := float(p.s)
		for z: float in [b.position.z, 0.0, b.end.z]:
			if not run.road.has_surface(s - z):
				over.append("%s@%.0f" % [p.piece, s])
				break
	ok(deck > 20 and over.is_empty(), "the deck edge and its lamps stop where the road stops (%d deck tiles; over a gap: %s)" % [deck, over])
