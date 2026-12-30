## What a level puts on and beside its road that is neither traffic nor a
## hazard: the finish line, each road end's edges (LevelGapEdges) and the checkpoint beacons (the beacons from the art
## model when it exists, assets/models/checkpoint_pad.glb). Looks only: the
## finish and the checkpoints are lines across the road at a distance along it.
class_name LevelDressing
extends RefCounted

const GAP_SEARCH := 80.0          # a finish over a gap: how far on the road is looked for
const UPPER_LEAD := 40.0          # an upper road's lead-in or lead-out still takes a band this far from its parallel part
const PAD_OUT := 2.2              # a beacon's centre outside the paved edge

## The paved extent across the level at s: (left, right), metres right of the
## main driving line, an exit lane, an on-ramp or an upper road included.
static func extent(run: LevelRun, s: float) -> Vector2:
	var left := -run.side_edge(s, -1.0)
	var right := run.side_edge(s, 1.0)
	for id: String in run.uppers:
		var geo: LevelUpper = run.uppers[id].geo
		if s < geo.from - 40.0 or s > geo.to + 80.0:
			continue
		var half := float(geo.lanes) * LevelCatalog.LANE_WIDTH * 0.5 + Road.SHOULDER
		left = minf(left, geo.centre - half)
		right = maxf(right, geo.centre + half)
	return Vector2(left, right)

static func build(run: LevelRun, statics: Node3D) -> void:
	_finish_line(run, statics)
	LevelGapEdges.build(run, statics)       # each road end: broken rails, lit cut walls, the far bank (level_gap_edges.gd)
	# The plan also carries section zero, the initial formation. It isn't a save.
	for number in range(1, run.plan.checkpoints.size()):
		var section := run.plan.checkpoints[number]
		var marker := _beacons(run, number, String(run.plan.sections[section].id), float(run.plan.sections[section].at))
		statics.add_child(marker)
		run.checkpoint_markers[section] = marker

## The finish is a line (level rule 8): a lit band on the road across
## everything paved at the finish, an exit lane or an on-ramp too, and a band
## of its own on an upper road there. Nothing stands over a road and nothing is
## solid. Where the finish is over a gap the band lies on the road's near edge
## past it. The lights at its ends stand outside all the paving.
static func _finish_line(run: LevelRun, statics: Node3D) -> void:
	var plain := statics.find_child("FinishLine", true, false) as Node3D
	if plain != null:
		plain.free()
	var s := run.finish_s
	while not run.road.has_surface(s) and s < run.finish_s + GAP_SEARCH:
		s += 0.5
	var line := Node3D.new()
	line.name = "FinishLine"
	line.transform = run.road.frame(s)
	statics.add_child(line)
	Props.finish_band(line, -run.side_edge(s, -1.0), run.side_edge(s, 1.0))
	var across := extent(run, s)
	Props.finish_lights(line, across.x, across.y)
	for id: String in run.uppers:
		var geo: LevelUpper = run.uppers[id].geo
		# Past its parallel part an upper road swings away on a lead of its own: still a road to cross the plane on.
		var near := clampf(run.finish_s, geo.from, geo.to)
		var road: Road = run.uppers[id].road
		var su := geo.upper_s(near) + run.finish_s - near
		if absf(run.finish_s - near) > UPPER_LEAD or not road.has_surface(su):
			continue
		var above := Node3D.new()
		above.name = "FinishLine_%s" % id
		above.transform = road.frame(su)
		statics.add_child(above)
		Props.finish_band(above, road.left_edge(), road.right_edge())

## A checkpoint is a line across the road: a beacon stands at each end of it.
## The title floats above the roofs, facing a runner coming round a bend.
## Both the line and its number come from the playable plan, never a board
## with the next section's name or a hint about where to go.
static func _beacons(run: LevelRun, number: int, id: String, s: float) -> Node3D:
	var marker := Node3D.new()
	marker.name = "SaveLine_%d" % number
	marker.visible = false
	var across := extent(run, s)
	var height := 0.0
	for uid: String in run.uppers:
		var geo: LevelUpper = run.uppers[uid].geo
		if s >= geo.from and s <= geo.to:
			height = maxf(height, geo.height(s))
	var title := Hazard.label(marker, "CHECKPOINT %d" % number, run.road.frame(s).origin + Vector3.UP * (24.0 + height))
	title.name = "Title"
	title.font = HudLayout.bold()
	title.font_size = 80
	title.fixed_size = true
	title.pixel_size = 0.0011
	title.modulate = HudLayout.NEON
	title.outline_size = 24
	title.outline_modulate = Color(0.01, 0.03, 0.08)
	var n := 0
	for side: float in [across.x - PAD_OUT, across.y + PAD_OUT]:
		var art := Hazard.model("checkpoint_pad")
		if art == null:
			break
		art.name = "Checkpoint_%s_%d" % [id, n]
		art.transform = run.road.frame(s, side)
		# Lengthen the approved pad's fading column, leaving its base alone.
		var beam := art.find_child("fx_beacon", true, false) as MeshInstance3D
		if beam != null:
			beam.scale = Vector3(2.2, 2.0 + height / 6.0, 2.2)
			beam.position.y -= 0.3 * (beam.scale.y - 1.0)
		marker.add_child(art)
		n += 1
	return marker
