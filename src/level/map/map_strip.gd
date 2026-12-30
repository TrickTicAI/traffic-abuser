## The whole road straightened into rows: start on the left, finish on the
## right, lanes as bands with L1 (the left lane) on top, wrapped so a lane is
## always readable. On it: sections and checkpoints, gaps, ramps, on-ramps and
## exits, surface zones, hazards, signs, event triggers, coins, pickups,
## props, wait zones, the level's own moments, the finish and the intended
## lines, with a distance scale and the three-star clock under it.
##
## Like the designers' lane charts, the traffic is drawn where the three-star
## run meets it: each vehicle at the place where it and the reference runner
## are level, with its speed. A vehicle the run never draws level with (always
## ahead or always behind) is not on the strip; the moments and the chart
## show it.
class_name MapStrip
extends RefCounted

const LABEL_W := 80.0
const TIER_H := 18.0
const FONT := 13.0
const BAND := 14.0              # room beside the road for on-ramps, exits and vehicles on them
const ROW_CHOICES := [250.0, 300.0, 400.0, 500.0, 750.0, 1000.0, 1500.0, 2000.0, 3000.0]
const MAX_ROWS := 8

var m: LevelMap
var svg: MapSvg
var def: LevelDef
var plan: LevelPlan
var lanes := 3                 # every lane drawn, an upper road's included
var first_lane := 1            # the number of the top one (below 1 with an upper road on the left)
var lane_h := 22.0
var row_m := 250.0
var k := 5.0                    # pixels per metre
var length := 0.0
var left := 0.0                 # x of the first metre of a row
var right := 0.0
## Vehicles where the three-star run draws level with them: {id, flow, k, kind, s, side, v, wreck, off, t}.
var meets: Array = []
var _fired := {}                # event id -> first time it fires in the plan

func _init(p_map: LevelMap) -> void:
	m = p_map
	svg = m.svg
	def = m.def
	plan = m.plan
	lanes = def.all_lanes().size()
	first_lane = def.all_lanes()[0]
	lane_h = clampf(84.0 / float(lanes), 15.0, 28.0)
	length = def.road_length()
	left = LevelMap.MARGIN + LABEL_W
	right = LevelMap.WIDTH - LevelMap.MARGIN - 6.0
	row_m = ROW_CHOICES[-1]
	for c: float in ROW_CHOICES:
		if ceilf(length / c) <= MAX_ROWS:
			row_m = c
			break
	k = (right - left) / row_m
	if m.trace != null:
		meets = meetings(m)
		for e: Dictionary in m.trace.log:
			if String(e.what) == "event" and not _fired.has(e.id):
				_fired[e.id] = float(e.t)

## Every place a vehicle of the live plan and the three-star run are level,
## between the start and the three-star time.
static func meetings(p_map: LevelMap) -> Array:
	var out: Array = []
	var tr := p_map.trace
	var plan := p_map.plan
	var last := {}              # id -> [t, d] of the previous frame the vehicle was in
	var met := {}               # id -> time of its last meeting
	for frame: Dictionary in tr.frames:
		var t := float(frame.t)
		if t > plan.fast + 0.05:
			break
		var r := plan.ref_s(t)
		for v: Dictionary in frame.vehicles:
			var d := float(v.s) - r
			var prev: Array = last.get(v.id, [])
			last[v.id] = [t, d, float(v.s)]
			if prev.is_empty():
				continue
			var d0 := float(prev[1])
			if (d0 > 0.0 and d <= 0.0) or (d0 < 0.0 and d >= 0.0):
				if met.has(v.id) and t - float(met[v.id]) < 3.0:
					continue
				met[v.id] = t
				var u := d0 / (d0 - d) if d0 != d else 1.0
				var meet := v.duplicate()
				meet.s = lerpf(float(prev[2]), float(v.s), u)
				meet.t = lerpf(float(prev[0]), t, u)
				out.append(meet)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.t) < float(b.t) if float(a.t) != float(b.t) else String(a.id) < String(b.id))
	return out

# ---- drawing ------------------------------------------------------------------------

func draw() -> void:
	m.part_title("The road, straightened",
		"Start on the left, finish on the right, wrapped every %s. Lanes are bands, L1 (the left lane) on top. Vehicles are drawn where the three-star run draws level with them, to scale, with their speed in m/s (faded: on an on-ramp or exit, not on the road). Under the distance scale is the three-star clock: when a three-star run passes that point." % MapStyle.metres(row_m))
	var rows := ceili(length / row_m)
	for r in rows:
		_row(r, float(r) * row_m, minf(float(r + 1) * row_m, length))
	m.y += 4.0

func x_of(s: float, s0: float) -> float:
	return left + (s - s0) * k

## y of a lane position (lanes from 1; fractions are between lanes).
func y_of_lane(lane: float, road_top: float) -> float:
	return road_top + (lane - float(first_lane) + 0.5) * lane_h

func y_of_side(side: float, road_top: float) -> float:
	return y_of_lane(def.lane_fraction(side), road_top)

## An upper road's lanes: nothing where it is not beside the main road, its
## height written along it, a firm line between the two roads.
func _upper_bands(s0: float, s1: float, road_top: float) -> void:
	for u: Dictionary in def.data.road.get("upper", []):
		var left_side := String(u.side) == "left"
		var a_lane := float(first_lane) if left_side else float(def.lanes() + 1)
		var y0 := y_of_lane(a_lane, road_top) - lane_h * 0.5
		var h := float(int(u.lanes)) * lane_h
		for part: Array in [[s0, minf(float(u.from), s1)], [maxf(float(u.to), s0), s1]]:
			if float(part[1]) > float(part[0]):
				svg.rect(x_of(float(part[0]), s0), y0 - 1.0, (float(part[1]) - float(part[0])) * k, h + 2.0, "#ffffff")
		var edge := y0 + h if left_side else y0
		var ea := maxf(float(u.from), s0)
		var eb := minf(float(u.to), s1)
		if eb > ea:
			svg.line(x_of(ea, s0), edge, x_of(eb, s0), edge, MapStyle.ROAD_EDGE, 3.0)
		for knot: Array in u.heights:
			if float(knot[0]) >= s0 and float(knot[0]) <= s1:
				var ty := y0 + 9.0 if left_side else y0 + h - 3.0
				svg.text(x_of(float(knot[0]), s0) + 2.0, ty, "%s +%s m" % [u.id, String.num(float(knot[1]), 1)], 10.0, MapStyle.INK)

func _row(r: int, s0: float, s1: float) -> void:
	var inside := func(s: float) -> bool:
		return s >= s0 and (s < s1 or (s1 >= length and s <= s1))
	var top_items: Array = []
	var bottom_items: Array = []
	_collect_labels(inside, s0, top_items, bottom_items)
	var top_tiers := _place(top_items, s0)
	var bottom_tiers := _place(bottom_items, s0)
	var y0 := m.y
	var road_top := y0 + 8.0 + float(top_tiers) * TIER_H + BAND
	var road_bottom := road_top + float(lanes) * lane_h
	var scale_y := road_bottom + BAND + 4.0
	var under_y := scale_y + 40.0
	var xa := x_of(s0, s0)
	var xb := x_of(s1, s0)

	svg.open("road-row-%d" % (r + 1))
	# Lane names.
	for l: int in def.all_lanes():
		svg.text(LevelMap.MARGIN, y_of_lane(float(l), road_top) + 4.5, def.lane_name(l), FONT, MapStyle.MUTED)
	svg.text(LevelMap.MARGIN, scale_y + 13.0, "metres", 11.0, MapStyle.MUTED)
	svg.text(LevelMap.MARGIN, scale_y + 30.0, "3-star clock", 11.0, MapStyle.RUNNER)

	# The road itself, then what changes its surface.
	svg.rect(xa, road_top, xb - xa, road_bottom - road_top, MapStyle.ROAD)
	for z: Dictionary in def.data.road.surfaces:
		var a := maxf(float(z.from), s0)
		var b := minf(float(z.to), s1)
		if a < b:
			svg.rect(x_of(a, s0), road_top, (b - a) * k, road_bottom - road_top,
				MapStyle.SURFACE_FILL.get(String(z.kind), MapStyle.ROAD), "", 1.0, "", "surface-" + MapSvg.safe_id(String(z.id)) + ("" if a == maxf(float(z.from), 0.0) else "-row%d" % (r + 1)))
	for l in range(1, lanes):
		var yy := road_top + float(l) * lane_h
		svg.line(xa, yy, xb, yy, MapStyle.LANE_MARK, 1.0, "8 10")
	svg.line(xa, road_top, xb, road_top, MapStyle.ROAD_EDGE, 2.0)
	svg.line(xa, road_bottom, xb, road_bottom, MapStyle.ROAD_EDGE, 2.0)
	_upper_bands(s0, s1, road_top)
	for g: Dictionary in def.data.road.gaps:
		var a := maxf(float(g.from), s0)
		var b := minf(float(g.to), s1)
		if a < b:
			var gid := "gap-" + MapSvg.safe_id(String(g.id))
			svg.rect(x_of(a, s0), road_top - 3.0, (b - a) * k, road_bottom - road_top + 6.0, MapStyle.GAP, "", 1.0, "", gid if float(g.from) >= s0 else gid + "-row%d" % (r + 1))
	# Before the start and after the finish: paler, not part of the run.
	for span: Array in [[s0, minf(plan.start_at, s1)], [maxf(plan.finish_at, s0), s1]]:
		if float(span[0]) < float(span[1]):
			svg.rect(x_of(float(span[0]), s0), road_top, (float(span[1]) - float(span[0])) * k, road_bottom - road_top, "#ffffff", "", 1.0, "", "", 'opacity="0.55"')

	LevelTaper.draw_closed(self, s0, s1, road_top)        # lanes a taper closes, hatched (level_taper.gd)
	MapCross.draw_band(self, s0, s1, road_top, road_bottom)       # crossings: a band across the road (map_cross.gd)
	LevelSlide.draw_marks(self, s0, s1, road_top)       # slides wide: an arrow off the road (behaviours/slide_wide.gd)
	LevelHold.draw_marks(self, s0, s1, road_top)       # vehicles that leave after the hold: a ring with the hold time and the move (behaviours/leave_after_hold.gd)
	LevelAbove.draw_marks(self, s0, s1, road_top)       # lasers, drops, the wrecking ball (hazards/above.gd)
	LevelSideways.draw_marks(self, s0, s1, road_top)       # sideways moves: an arrow to the lane or off the road (behaviours/sideways.gd)
	LevelRoadHazards.draw_marks(self, s0, s1, road_top)       # bulldozers: a block, its drive and its shove (hazards/road_hazards.gd)
	_ramps(s0, inside, road_top)
	_side_roads(s0, s1, road_top, road_bottom)
	_wait_zones(r, s0, s1, road_bottom)
	_traffic(s0, inside, road_top, road_bottom)
	_props(s0, inside, road_top)
	_hazards(s0, s1, inside, road_top, road_bottom)
	_lines(r, s0, s1, road_top)
	_marks(s0, inside, road_top, road_bottom)
	_coins(s0, inside, road_top)
	_scale(s0, s1, scale_y)
	_draw_labels(top_items, s0, road_top - BAND, -1.0)
	_draw_labels(bottom_items, s0, under_y, 1.0)
	svg.close()
	m.y = under_y + float(bottom_tiers) * TIER_H + 18.0

# ---- labels ------------------------------------------------------------------------------

## A label: {s, text, color, id, kind ("plain", "hazard", "board", "flag"), type, built, board}.
func _label(list: Array, s: float, text: String, color: String, id := "", kind := "plain", extra := {}) -> void:
	var item := {"s": s, "text": text, "color": color, "id": id, "kind": kind}
	item.merge(extra)
	list.append(item)

func _collect_labels(inside: Callable, s0: float, top: Array, bottom: Array) -> void:
	var rules: Dictionary = LevelCatalog.DIFFICULTY[m.difficulty]
	for i in def.data.sections.size():
		var sec: Dictionary = def.data.sections[i]
		if not inside.call(float(sec.at)):
			continue
		var text := ""
		if i == 0:
			text = "Start, %s" % MapStyle.metres(float(sec.at))
		elif plan.checkpoints.has(i):
			text = "%sCheckpoint '%s', %s, 3-star at %s" % ["Easy-only " if bool(sec.get("easy_only", false)) else "", sec.id,
				MapStyle.metres(float(sec.at)), MapStyle.secs(float(sec.time))]
		else:
			text = "Section '%s', %s (no checkpoint on %s%s)" % [sec.id, MapStyle.metres(float(sec.at)), rules.title,
				", Easy only" if bool(sec.get("easy_only", false)) else ""]
		if String(sec.get("note", "")) != "":
			text += ": " + String(sec.note)
		_label(top, float(sec.at), text, MapStyle.CHECKPOINT, "section-" + MapSvg.safe_id(String(sec.id)), "flag")
	if inside.call(plan.finish_at):
		_label(top, plan.finish_at, "Finish, %s, 3-star at %s" % [MapStyle.metres(plan.finish_at), MapStyle.secs(plan.fast)], MapStyle.INK, "finish", "flag")
	for h: Dictionary in plan.hazards:
		if not inside.call(float(h.at)):
			continue
		var text := "%s '%s', %s, %s" % [MapStyle.hazard_name(String(h.type)), h.id, MapStyle.lanes_text(h.lanes), MapStyle.cycle_text(h)]
		if not bool(h.get("starts_on", true)):
			text += ", starts off"
		_label(top, float(h.at), text, MapStyle.STATE.active, "hazard-" + MapSvg.safe_id(String(h.id)), "hazard",
			{"type": String(h.type), "built": MapStyle.hazard_built(String(h.type))})
	for p: Dictionary in def.data.props:
		if String(p.get("type", "")) != "sign" or not inside.call(float(p.at)):
			continue
		var later := PackedStringArray()
		for e: Dictionary in def.data.events:
			for a: Dictionary in e.actions:
				if String(a.type) == "sign" and String(a.target) == String(p.id):
					later.append("then \"%s\" (event '%s'%s)" % [a.text, e.id, ", %s" % MapStyle.secs(float(_fired[e.id])) if _fired.has(e.id) else ""])
		var shown := String(p.get("text", ""))
		_label(top, float(p.at), "  ".join(later), MapStyle.INK, "prop-" + MapSvg.safe_id(String(p.id)), "board",
			{"board": shown if shown != "" else "(blank)"})
	for e: Dictionary in def.data.events:
		var at := _event_s(e)
		if is_nan(at) or not inside.call(at):
			continue
		var when := MapStyle.trigger_text(e)
		var text := "Event '%s' %s: %s" % [e.id, when, MapStyle.actions_text(e, def)]
		if String(e.trigger.get("type", "")) != "player_passes":
			text += " (drawn where a 3-star run is then)" if _fired.has(e.id) else " (never fires in the plan)"
		_label(top, at, text, MapStyle.EVENT, "event-" + MapSvg.safe_id(String(e.id)))
	for mo: Dictionary in def.data.moments:
		if inside.call(float(mo.at)):
			_label(top, float(mo.at), "%s: %s" % [MapStyle.cap(String(mo.kind)), mo.note], MapStyle.MOMENT, "moment-" + MapSvg.safe_id(String(mo.id)), "moment")
	for x: Dictionary in def.data.road.exits:
		if inside.call(float(x.at)):
			_label(top if String(x.side) == "left" else bottom, float(x.at), "Exit '%s' (%s side): off the road from here, %s to jump back" % [
				x.id, x.side, MapStyle.metres(float(x.get("length", 30.0)))], MapStyle.MUTED, "exit-" + MapSvg.safe_id(String(x.id)))
	for x: Dictionary in def.data.road.get("entries", []):
		var a := float(x.at) - float(x.get("length", 60.0))
		if inside.call(maxf(a, 0.0)):
			_label(top if String(x.side) == "left" else bottom, maxf(a, 0.0), "On-ramp '%s' (%s side), joins at %s" % [x.id, x.side, MapStyle.metres(float(x.at))],
				MapStyle.MUTED, "entry-" + MapSvg.safe_id(String(x.id)))
	for g: Dictionary in def.data.road.gaps:
		if inside.call(float(g.from)):
			_label(bottom, float(g.from), "Gap '%s': no road for %s" % [g.id, MapStyle.metres(float(g.to) - float(g.from))], MapStyle.INK)
	for rp: Dictionary in def.data.road.ramps:
		if inside.call(float(rp.at)):
			_label(bottom, float(rp.at) - float(rp.length), "Ramp '%s' in L%d, %.1f m high" % [rp.id, int(rp.lane), float(rp.height)], MapStyle.INK)
	for z: Dictionary in def.data.road.surfaces:
		if inside.call(float(z.from)):
			_label(bottom, float(z.from), "%s '%s', %s" % [MapStyle.cap(MapStyle.SURFACE_NAME.get(String(z.kind), String(z.kind))), z.id,
				MapStyle.metres(float(z.to) - float(z.from))], MapStyle.INK)
	for w: Dictionary in def.data.wait_zones:
		if inside.call(float(w.from)):
			_label(bottom, float(w.from), "Wait zone '%s'" % w.id, MapStyle.WAIT)
	for p: Dictionary in def.data.pickups:
		if inside.call(float(p.at)):
			_label(bottom, float(p.at), "%s pickup '%s'" % [MapStyle.cap(String(p.kind).replace("_", " ")), p.id], MapStyle.PICKUP)
	for p: Dictionary in def.data.props:
		if String(p.get("type", "")) != "sign" and inside.call(float(p.at)):
			_label(bottom, float(p.at), "%s '%s', %.1f m up" % ["Platform" if String(p.type) == "platform" else "Deadly box", p.id, float(p.height)],
				MapStyle.CHECKPOINT if String(p.type) == "platform" else MapStyle.PROBLEM)
	for l: Dictionary in def.data.lines:
		var color := MapStyle.SAFE_LINE if String(l.kind) == "safe" else MapStyle.FAST_LINE
		var steps: Array = l.steps
		for i in steps.size():
			var st: Dictionary = steps[i]
			var note := String(st.get("note", ""))
			if i == 0:
				note = "%s line%s%s" % [MapStyle.cap(String(l.kind)), " (needs %s)" % l.needs if String(l.get("needs", "")) != "" else "", ": " + note if note != "" else ""]
			if note != "" and inside.call(float(st.at)):
				_label(bottom, float(st.at), ("" if i == 0 else MapStyle.cap(String(l.kind)) + ": ") + note, color)
	MapCross.labels(self, inside, top)       # each crossing's name and line (map_cross.gd)

## Where an event is drawn: its trigger distance, or where the three-star run
## is when it first fires. NAN when it has no place.
func _event_s(e: Dictionary) -> float:
	var w: Dictionary = e.get("trigger", {})
	match String(w.get("type", "")):
		"player_passes":
			return float(w.at)
		"vehicle_enters":
			return float(w.from)
		"finish":
			return plan.finish_at
	if _fired.has(e.id):
		return clampf(plan.ref_s(float(_fired[e.id])), plan.start_at, plan.finish_at)
	return NAN

## Width of a label as drawn.
func _width(item: Dictionary) -> float:
	var w := MapSvg.text_width(String(item.text), FONT)
	match String(item.kind):
		"hazard":
			w += 20.0
		"moment":
			w += 16.0
		"board":
			w += MapSvg.text_width(String(item.board), FONT) + 14.0 + (6.0 if String(item.text) != "" else 0.0)
	return w

## Gives every label a left edge and a tier (0 next to the road) so that no
## two labels in a tier overlap. Returns the number of tiers used.
func _place(items: Array, s0: float) -> int:
	var max_w := right - left
	for it: Dictionary in items:
		var w := minf(_width(it), max_w * 0.62)
		it.w = w
		var x := x_of(float(it.s), s0)
		it.left = x + 3.0 if x + 3.0 + w <= right else maxf(x - 3.0 - w, left)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.left) < float(b.left) if float(a.left) != float(b.left) else String(a.text) < String(b.text))
	var ends: Array[float] = []
	for it: Dictionary in items:
		var tier := 0
		while tier < ends.size() and ends[tier] + 10.0 > float(it.left):
			tier += 1
		if tier == ends.size():
			ends.append(0.0)
		ends[tier] = float(it.left) + float(it.w)
		it.tier = tier
	return ends.size()

## Draws placed labels, stacking away from the road: dir -1 upward from
## `base` (labels above the road), +1 downward (labels under the scale).
func _draw_labels(items: Array, s0: float, base: float, dir: float) -> void:
	for it: Dictionary in items:
		var x := x_of(float(it.s), s0)
		var baseline := base - 6.0 - float(it.tier) * TIER_H if dir < 0.0 else base + 4.0 + float(it.tier) * TIER_H
		var color := String(it.color)
		var id := String(it.id)
		if id != "":
			svg.open(id + "-label")
		# Leader from the road (or scale) to the label.
		if dir < 0.0:
			svg.line(x, base + BAND * 0.5, x, baseline + 3.0, color, 1.0, "" if it.kind == "flag" else "2 2")
		else:
			if it.tier > 0:
				svg.line(x, base - 2.0, x, baseline - 11.0, color, 1.0, "2 2")
		var tx := float(it.left)
		var avail := float(it.w)
		match String(it.kind):
			"hazard":
				MapStyle.hazard_symbol(svg, String(it.type), tx + 8.0, baseline - 4.5, 15.0, MapStyle.STATE.active, not bool(it.built))
				tx += 20.0
				avail -= 20.0
			"moment":
				MapStyle.star(svg, tx + 6.0, baseline - 4.5, 6.5, MapStyle.MOMENT)
				tx += 16.0
				avail -= 16.0
			"board":
				var bw := MapSvg.text_width(String(it.board), FONT) + 10.0
				svg.rect(tx, baseline - 13.0, bw, 17.0, "#20242b", "#000000", 1.0, "", "", 'rx="2"')
				svg.text(tx + 5.0, baseline, String(it.board), FONT, "#ffb020")
				tx += bw + 6.0
				avail -= bw + 6.0
		if String(it.text) != "":
			svg.text(tx, baseline, MapSvg.fit(String(it.text), FONT, maxf(avail, 30.0)), FONT, color, "start", true)
		if id != "":
			svg.close()

# ---- what is on the road -------------------------------------------------------------

func _ramps(s0: float, inside: Callable, road_top: float) -> void:
	for rp: Dictionary in def.data.road.ramps:
		var a := float(rp.at) - float(rp.length)
		if not inside.call(float(rp.at)) and not inside.call(a):
			continue
		var yt := y_of_lane(float(rp.lane), road_top) - lane_h * 0.42
		var yb := y_of_lane(float(rp.lane), road_top) + lane_h * 0.42
		svg.polygon(PackedVector2Array([Vector2(x_of(a, s0), yb), Vector2(x_of(float(rp.at), s0), yb), Vector2(x_of(float(rp.at), s0), yt)]),
			MapStyle.RAMP, MapStyle.INK, 1.0, "", "ramp-" + MapSvg.safe_id(String(rp.id)))

## On-ramps and exits: a strip beside the road on their side.
func _side_roads(s0: float, s1: float, road_top: float, road_bottom: float) -> void:
	var draw_one := func(id: String, a: float, b: float, side: String, join_at: float) -> void:
		var aa := maxf(a, s0)
		var bb := minf(b, s1)
		if aa >= bb:
			return
		var yy := road_top - BAND + 2.0 if side == "left" else road_bottom + 2.0
		svg.rect(x_of(aa, s0), yy, (bb - aa) * k, BAND - 4.0, "#aab1ba", "", 1.0, "", id)
		if join_at >= s0 and join_at <= s1:
			svg.line(x_of(join_at, s0), yy - 2.0, x_of(join_at, s0), yy + BAND - 2.0, MapStyle.INK, 2.0)
	for x: Dictionary in def.data.road.exits:
		draw_one.call("exit-road-%s" % MapSvg.safe_id(String(x.id)), float(x.at), float(x.at) + float(x.get("length", 30.0)), String(x.side), float(x.at))
	for x: Dictionary in def.data.road.get("entries", []):
		draw_one.call("entry-road-%s" % MapSvg.safe_id(String(x.id)), float(x.at) - float(x.get("length", 60.0)), float(x.at), String(x.side), float(x.at))

func _wait_zones(r: int, s0: float, s1: float, road_bottom: float) -> void:
	for w: Dictionary in def.data.wait_zones:
		var a := maxf(float(w.from), s0)
		var b := minf(float(w.to), s1)
		if a < b:
			var id := "wait-" + MapSvg.safe_id(String(w.id))
			svg.rect(x_of(a, s0), road_bottom + BAND - 4.0, (b - a) * k, 4.0, MapStyle.WAIT, "", 1.0, "", id if a == float(w.from) else id + "-row%d" % (r + 1))

## The traffic where the three-star run draws level with it.
func _traffic(s0: float, inside: Callable, road_top: float, road_bottom: float) -> void:
	if meets.is_empty():
		return
	svg.open("", 'opacity="0.92"')
	for v: Dictionary in meets:
		if not inside.call(float(v.s)):
			continue
		var y := y_of_side(float(v.side), road_top)
		var h := lane_h * 0.54
		if bool(v.off) and v.has("up"):
			continue           # on an upper road that is not beside the main road here
		var beside := bool(v.off) and not v.has("turn")     # a truck turned across the road is on it
		if beside:
			y = road_top - BAND * 0.5 if m.off_side(v) < 0 else road_bottom + BAND * 0.5
			h = BAND - 4.0
		MapMoments.vehicle_box(svg, v, x_of(float(v.s), s0), y, k, h, beside, "", 11.0, left, x_of(s0 + row_m, s0), lane_h)
	svg.close()

func _props(s0: float, inside: Callable, road_top: float) -> void:
	for p: Dictionary in def.data.props:
		if not inside.call(float(p.at)):
			continue
		var size: Array = p.get("size", [2.0, 1.0, 2.0])
		var id := "prop-" + MapSvg.safe_id(String(p.id))
		if String(p.get("type", "")) == "sign":
			# A board across the road, out of reach: a dark bar over the lanes it spans.
			var half_w := float(size[0]) * 0.5
			var ya := y_of_side(float(p.side) - half_w, road_top) - lane_h * 0.5
			var yb := y_of_side(float(p.side) + half_w, road_top) + lane_h * 0.5
			svg.rect(x_of(float(p.at), s0) - 2.0, ya, 4.0, yb - ya, "#20242b", "#ffb020", 1.0, "", id)
			continue
		var w := maxf(float(size[0]) / LevelCatalog.LANE_WIDTH * lane_h, 4.0)
		var len_px := maxf(float(size[2]) * k, 4.0)
		var safe := String(p.get("type", "")) == "platform"
		svg.rect(x_of(float(p.at), s0) - len_px * 0.5, y_of_side(float(p.side), road_top) - w * 0.5, len_px, w,
			"#7fd18b" if safe else "#f28b82", MapStyle.INK if safe else MapStyle.PROBLEM, 1.0, "", id)

func _hazards(s0: float, s1: float, inside: Callable, road_top: float, _road_bottom: float) -> void:
	for h: Dictionary in plan.hazards:
		var spec: Dictionary = LevelCatalog.HAZARDS.get(String(h.type), {})
		var reach := float(h.params.get("length", spec.get("params", {}).get("length", 0.0))) * 0.5
		var at := float(h.at)
		if not inside.call(at) and not (at - reach < s1 and at + reach > s0 and reach > 0.0):
			continue
		var built := MapStyle.hazard_built(String(h.type))
		var color: String = MapStyle.STATE.active
		var id := "hazard-" + MapSvg.safe_id(String(h.id))
		svg.open(id if inside.call(at) else id + "-part")
		for l: Variant in h.lanes:
			var yc := y_of_lane(float(l), road_top)
			if reach > 0.0:
				var a := maxf(at - reach, s0)
				var b := minf(at + reach, s1)
				svg.rect(x_of(a, s0), yc - lane_h * 0.5 + 1.0, (b - a) * k, lane_h - 2.0, color, color, 1.0, "" if built else "4 3", "", 'fill-opacity="0.28"')
			if inside.call(at):
				svg.rect(x_of(at, s0) - 2.5, yc - lane_h * 0.5 + 1.0, 5.0, lane_h - 2.0, color if built else "#ffffff", color, 1.0, "" if built else "3 2")
		svg.close()

## The intended lines, drawn through their steps: in a lane from each step's
## distance on, changing lanes over the few metres before the next step.
func _lines(r: int, s0: float, s1: float, road_top: float) -> void:
	for l: Dictionary in def.data.lines:
		var steps: Array = l.steps
		if steps.is_empty():
			continue
		# In the lane's margin, clear of the vehicles: safe along the top, fast along the bottom.
		var offset := -0.36 if String(l.kind) == "safe" else 0.36
		var color := MapStyle.SAFE_LINE if String(l.kind) == "safe" else MapStyle.FAST_LINE
		var pts: Array[Vector2] = []
		for i in steps.size():
			var st: Dictionary = steps[i]
			var lane := float(st.lane) + offset
			pts.append(Vector2(float(st.at), lane))
			var next_at := plan.finish_at if i == steps.size() - 1 else float(steps[i + 1].at)
			if i < steps.size() - 1:
				var turn := minf(10.0, (next_at - float(st.at)) * 0.5)
				pts.append(Vector2(next_at - turn, lane))
			else:
				pts.append(Vector2(maxf(next_at, float(st.at)), lane))
		var id := "line-" + MapSvg.safe_id(String(l.id))
		svg.open(id if r == 0 else "%s-row%d" % [id, r + 1])
		for part in _clip(pts, s0, s1):
			var px := PackedVector2Array()
			for p in part:
				px.append(Vector2(x_of(p.x, s0), y_of_lane(p.y, road_top)))
			svg.polyline(px, "#ffffff", 4.0)
			svg.polyline(px, color, 2.4)
		for st: Dictionary in steps:
			if float(st.at) >= s0 and float(st.at) <= s1:
				svg.circle(x_of(float(st.at), s0), y_of_lane(float(st.lane) + offset, road_top), 3.5, color, "#ffffff", 1.2)
		svg.close()

## Pieces of a polyline (x = distance) that fall between s0 and s1.
static func _clip(pts: Array[Vector2], s0: float, s1: float) -> Array:
	var out: Array = []
	var cur: Array[Vector2] = []
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		if b.x < s0 or a.x > s1 or b.x <= a.x:
			if b.x > a.x and not cur.is_empty():
				out.append(cur)
				cur = []
			continue
		var ca := a if a.x >= s0 else a.lerp(b, (s0 - a.x) / (b.x - a.x))
		var cb := b if b.x <= s1 else a.lerp(b, (s1 - a.x) / (b.x - a.x))
		if cur.is_empty():
			cur.append(ca)
		cur.append(cb)
	if not cur.is_empty():
		out.append(cur)
	return out

## Section lines, the finish, event triggers and the level's moments.
func _marks(s0: float, inside: Callable, road_top: float, road_bottom: float) -> void:
	for i in def.data.sections.size():
		var sec: Dictionary = def.data.sections[i]
		if not inside.call(float(sec.at)):
			continue
		var x := x_of(float(sec.at), s0)
		var dashed := bool(sec.get("easy_only", false)) or not plan.checkpoints.has(i)
		svg.open("section-" + MapSvg.safe_id(String(sec.id)))
		svg.line(x, road_top - BAND, x, road_bottom + BAND, "#ffffff", 5.0)
		svg.line(x, road_top - BAND, x, road_bottom + BAND, MapStyle.CHECKPOINT, 3.0, "5 3" if dashed else "")
		svg.close()
	if inside.call(plan.finish_at):
		MapStyle.chequer(svg, x_of(plan.finish_at, s0) - 4.0, road_top - 4.0, 8.0, road_bottom - road_top + 8.0, 4.0, "finish")
	for e: Dictionary in def.data.events:
		var at := _event_s(e)
		if is_nan(at) or not inside.call(at):
			continue
		var x := x_of(at, s0)
		var w: Dictionary = e.trigger
		svg.open("event-" + MapSvg.safe_id(String(e.id)))
		if String(w.type) == "vehicle_enters":
			var b := minf(float(w.to), s0 + row_m)
			svg.rect(x, road_top, (b - at) * k, road_bottom - road_top, MapStyle.EVENT, MapStyle.EVENT, 1.5, "3 3", "", 'fill-opacity="0.12"')
		else:
			svg.line(x, road_top - 2.0, x, road_bottom + 2.0, MapStyle.EVENT, 2.0, "3 3")
		svg.close()
	for mo: Dictionary in def.data.moments:
		if inside.call(float(mo.at)):
			MapStyle.star(svg, x_of(float(mo.at), s0), road_top - BAND * 0.5, 6.0, MapStyle.MOMENT, "#ffffff")

## Fixed coins where they are; riding coins with their vehicle where the run meets it.
func _coins(s0: float, inside: Callable, road_top: float) -> void:
	for c: Dictionary in def.data.coins:
		if c.has("flow"):
			continue
		if inside.call(float(c.at)):
			MapStyle.coin(svg, x_of(float(c.at), s0), y_of_side(float(c.side), road_top), 3.8, "coin-" + MapSvg.safe_id(String(c.id)))
	for v: Dictionary in meets:
		for c: Dictionary in m.riding.get("%s#%d" % [v.flow, int(v.k)], []):
			var s := float(v.s) + float(LevelCatalog.vehicle(String(v.kind)).length) * 0.5 + float(c.ahead)
			if inside.call(s) and not bool(v.off):
				MapStyle.coin(svg, x_of(s, s0), y_of_side(float(v.side) + float(c.get("side", 0.0)), road_top), 3.4, "strip-coin-" + MapSvg.safe_id(String(c.id)))

## Distance ticks with the three-star clock under them.
func _scale(s0: float, s1: float, y: float) -> void:
	svg.line(x_of(s0, s0), y, x_of(s1, s0), y, MapStyle.FAINT, 1.0)
	var step := 10.0
	var label_every := 50.0 if k >= 4.0 else 100.0
	var s := ceilf(s0 / step) * step
	while s <= s1 + 0.01:
		var x := x_of(s, s0)
		var major := is_equal_approx(fposmod(s, label_every), 0.0) or is_equal_approx(fposmod(s, label_every), label_every)
		svg.line(x, y, x, y + (6.0 if major else 3.0), MapStyle.MUTED, 1.0)
		if major:
			var anchor := "start" if s == s0 else ("end" if s >= s1 - 1.0 else "middle")
			svg.text(x, y + 17.0, MapStyle.thousands(roundi(s)), 12.0, MapStyle.MUTED, anchor)
			if s >= plan.start_at and s <= plan.finish_at + 0.01:
				svg.text(x, y + 33.0, "%.1f" % plan.ref_time(s), 12.0, MapStyle.RUNNER, anchor)
		s += step
