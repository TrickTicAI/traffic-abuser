## Snapshots of the traffic at chosen moments of the level. Traffic moves, so
## one picture of the road hides missed meetings; these show, for several
## plan times, a window of road around where a three-star run is, with every
## vehicle to scale, its speed, wrecks, and each hazard in its state then.
##
## The moments come from the level: the start, each checkpoint (drawn from
## the restart formation, which is what a restart there rebuilds), each
## event as it first fires, each hazard as the three-star run reaches it, and
## the finish. Close ones are merged; between 6 and 12 are kept.
class_name MapMoments
extends RefCounted

const BEHIND := 60.0            # metres of road shown behind the three-star run
const AHEAD := 160.0            # and ahead of it
const MIN_MOMENTS := 6
const MAX_MOMENTS := 12
const MERGE := 1.2              # seconds: live moments closer than this share a picture
const FONT := 13.0

## Kinds of moment, and how readily one is dropped when there are too many
## (higher is kept longer). Start, finish and checkpoints are never dropped.
const KEEP := {"start": 9, "finish": 9, "checkpoint": 9, "event": 3, "hazard": 2, "between": 1}

var m: LevelMap
var svg: MapSvg
var def: LevelDef
var plan: LevelPlan
var lanes := 3                 # every lane drawn, an upper road's included
var first_lane := 1
var lane_h := 22.0
var k := 6.0
var left := 0.0
var right := 0.0

func _init(p_map: LevelMap) -> void:
	m = p_map
	svg = m.svg
	def = m.def
	plan = m.plan
	lanes = def.all_lanes().size()
	first_lane = def.all_lanes()[0]
	lane_h = clampf(78.0 / float(lanes), 15.0, 26.0)
	left = LevelMap.MARGIN + 40.0
	right = LevelMap.WIDTH - LevelMap.MARGIN
	k = (right - left) / (BEHIND + AHEAD)

# ---- choosing -------------------------------------------------------------------------

## The moments to draw, in time order: {t, restart (section index, or -1 for
## the live plan), kinds: [..], titles: [..], hazards: [ids]}.
static func choose(p_map: LevelMap) -> Array:
	var plan := p_map.plan
	var def := p_map.def
	var cands: Array = []
	var add := func(t: float, kind: String, title: String, restart := -1, hazard := "") -> void:
		cands.append({"t": t, "restart": restart, "kinds": [kind], "titles": [title], "hazards": [hazard] if hazard != "" else []})
	add.call(0.0, "start", "The start")
	for i in plan.checkpoints:
		if i > 0:
			var sec: Dictionary = plan.sections[i]
			add.call(float(sec.time), "checkpoint", "Checkpoint '%s': what a restart there builds" % sec.id, i)
	var seen := {}
	for e: Dictionary in p_map.trace.log:
		if String(e.what) == "event" and not seen.has(e.id):
			seen[e.id] = true
			add.call(float(e.t), "event", "Event '%s' fires" % e.id)
	for h: Dictionary in plan.hazards:
		var at := float(h.at)
		if at >= plan.start_at and at <= plan.finish_at:
			add.call(plan.ref_time(at), "hazard", "%s '%s' reached" % [MapStyle.hazard_name(String(h.type)), h.id], -1, String(h.id))
	LevelSlide.moments(plan, add)       # a picture during each slide (behaviours/slide_wide.gd)
	LevelSideways.moments(plan, add)       # a picture during each off_map (behaviours/sideways.gd)
	MapCross.moments(plan, add)       # a picture of each crossing with its traffic on the main road (map_cross.gd)
	add.call(plan.fast, "finish", "The finish at the three-star time")
	cands.sort_custom(_before)

	# Merge live moments that are close in time into one picture.
	var out: Array = []
	for c: Dictionary in cands:
		var merged := false
		if int(c.restart) < 0:
			for o: Dictionary in out:
				if int(o.restart) < 0 and absf(float(o.t) - float(c.t)) < MERGE:
					o.kinds.append_array(c.kinds)
					o.titles.append_array(c.titles)
					o.hazards.append_array(c.hazards)
					merged = true
					break
		if not merged:
			out.append(c)

	# Too few: add moments in the middle of the longest stretches without one.
	while out.size() < MIN_MOMENTS:
		var best_gap := 0.0
		var best_t := -1.0
		for i in range(1, out.size()):
			var gap := float(out[i].t) - float(out[i - 1].t)
			if gap > best_gap + 0.001:
				best_gap = gap
				best_t = (float(out[i].t) + float(out[i - 1].t)) * 0.5
		if best_t < 0.0 or best_gap < 2.0:
			break
		out.append({"t": snappedf(best_t, 0.1), "restart": -1, "kinds": ["between"], "titles": ["On the way"], "hazards": []})
		out.sort_custom(_before)

	# Too many: drop the least important, closest to a neighbour.
	while out.size() > MAX_MOMENTS:
		var worst := -1
		var worst_key := Vector2(INF, INF)
		for i in out.size():
			var keep := _keep(out[i])
			if keep >= 9:
				continue
			var near := INF
			if i > 0:
				near = minf(near, float(out[i].t) - float(out[i - 1].t))
			if i < out.size() - 1:
				near = minf(near, float(out[i + 1].t) - float(out[i].t))
			var key := Vector2(keep, near)
			if key.x < worst_key.x or (key.x == worst_key.x and key.y < worst_key.y):
				worst_key = key
				worst = i
		if worst < 0:
			break
		out.remove_at(worst)
	for i in out.size():
		out[i].number = i + 1
	return out

static func _keep(c: Dictionary) -> int:
	var best := 0
	for kind: String in c.kinds:
		best = maxi(best, int(KEEP.get(kind, 0)))
	return best

## Time order; at the same time a live moment before a restart, then by title.
static func _before(a: Dictionary, b: Dictionary) -> bool:
	if float(a.t) != float(b.t):
		return float(a.t) < float(b.t)
	if int(a.restart) != int(b.restart):
		return int(a.restart) < int(b.restart)
	return String(a.titles[0]) < String(b.titles[0])

# ---- drawing --------------------------------------------------------------------------

func draw() -> void:
	m.part_title("Moments: the traffic at %d moments of the level" % m.moments.size(),
		"Each picture shows %s of road around where a three-star run is at that moment (red line): %s behind it, %s ahead. Vehicles are to scale with their speed in m/s; L1, the left lane, is on top. Hazards show their state at that moment. A checkpoint picture shows what a restart there builds; faint outlines are the traffic a run arriving live meets instead." % [
			MapStyle.metres(BEHIND + AHEAD), MapStyle.metres(BEHIND), MapStyle.metres(AHEAD)])
	for mo: Dictionary in m.moments:
		_panel(mo)

func x_of(s: float, s0: float) -> float:
	return left + (s - s0) * k

func y_of_side(side: float, top: float) -> float:
	return top + (def.lane_fraction(side) - float(first_lane) + 0.5) * lane_h

func _panel(mo: Dictionary) -> void:
	var t := float(mo.t)
	var restart := int(mo.restart)
	var tr: LevelTrace = plan.restart_trace(restart) if restart > 0 else m.trace
	var frame: Dictionary = tr.frame_at(t)
	var r := plan.ref_s(t)
	var s0 := r - BEHIND
	var s1 := r + AHEAD
	var n := int(mo.number)
	var y0 := m.y
	svg.open("snapshot-%d" % n)
	# Title: number, time, what the moment is.
	svg.circle(LevelMap.MARGIN + 12.0, y0 + 14.0, 12.0, MapStyle.MOMENT)
	svg.text(LevelMap.MARGIN + 12.0, y0 + 19.0, str(n), 14.0, "#ffffff", "middle")
	var tx := LevelMap.MARGIN + 32.0
	tx += svg.text(tx, y0 + 19.0, MapStyle.secs(t), 16.0, MapStyle.INK) + 10.0
	tx += svg.text(tx, y0 + 19.0, "(three-star run at %s)" % MapStyle.metres(r), 13.0, MapStyle.RUNNER) + 14.0
	svg.text(tx, y0 + 19.0, MapSvg.fit("; ".join(mo.titles), 16.0, right - tx), 16.0, MapStyle.INK)
	var band := 13.0
	var labels := _hazard_labels(frame, s0, s1)
	var tiers := 0
	for it: Dictionary in labels:
		tiers = maxi(tiers, int(it.tier) + 1)
	var top := y0 + 34.0 + float(tiers) * 18.0 + band
	var bottom := top + float(lanes) * lane_h
	var names := def.all_lanes()
	for i in names.size():
		svg.text(LevelMap.MARGIN, top + (float(i) + 0.5) * lane_h + 4.5, def.lane_name(names[i]), 12.0, MapStyle.MUTED)

	var xa := x_of(maxf(s0, -INF), s0)
	var xb := x_of(s1, s0)
	svg.rect(xa, top, xb - xa, bottom - top, MapStyle.ROAD)
	var road_len := def.road_length()
	if s0 < 0.0:
		svg.rect(xa, top, x_of(0.0, s0) - xa, bottom - top, "#ffffff", "", 1.0, "", "", 'opacity="0.6"')
	if s1 > road_len:
		svg.rect(x_of(road_len, s0), top, xb - x_of(road_len, s0), bottom - top, "#ffffff", "", 1.0, "", "", 'opacity="0.6"')
	for z: Dictionary in def.data.road.surfaces:
		_span(float(z.from), float(z.to), s0, s1, top, bottom, MapStyle.SURFACE_FILL.get(String(z.kind), MapStyle.ROAD), "")
	for l in range(1, lanes):
		svg.line(xa, top + float(l) * lane_h, xb, top + float(l) * lane_h, MapStyle.LANE_MARK, 1.0, "8 10")
	svg.line(xa, top, xb, top, MapStyle.ROAD_EDGE, 2.0)
	svg.line(xa, bottom, xb, bottom, MapStyle.ROAD_EDGE, 2.0)
	for g: Dictionary in def.data.road.gaps:
		_span(float(g.from), float(g.to), s0, s1, top - 3.0, bottom + 3.0, MapStyle.GAP, "")
	for x: Dictionary in def.data.road.exits:
		_side_road(float(x.at), float(x.at) + float(x.get("length", 30.0)), String(x.side), s0, s1, top, bottom, band)
	for x: Dictionary in def.data.road.get("entries", []):
		_side_road(float(x.at) - float(x.get("length", 60.0)), float(x.at), String(x.side), s0, s1, top, bottom, band)
	for rp: Dictionary in def.data.road.ramps:
		var a := float(rp.at) - float(rp.length)
		if float(rp.at) > s0 and a < s1:
			var yc := top + (float(rp.lane) - 0.5) * lane_h
			svg.polygon(PackedVector2Array([Vector2(x_of(a, s0), yc + lane_h * 0.42), Vector2(x_of(float(rp.at), s0), yc + lane_h * 0.42),
				Vector2(x_of(float(rp.at), s0), yc - lane_h * 0.42)]), MapStyle.RAMP, MapStyle.INK)
	for i in def.data.sections.size():
		var at := float(def.data.sections[i].at)
		if at > s0 and at < s1:
			svg.line(x_of(at, s0), top - band, x_of(at, s0), bottom + band, MapStyle.CHECKPOINT, 2.0, "" if plan.checkpoints.has(i) else "5 3")
	if plan.finish_at > s0 and plan.finish_at < s1:
		MapStyle.chequer(svg, x_of(plan.finish_at, s0) - 4.0, top - 4.0, 8.0, bottom - top + 8.0, 4.0)

	_hazards(n, frame, s0, s1, top, labels, band)
	MapCross.draw_panel(self, n, frame, s0, s1, top, bottom, band)       # crossings and their signal then (map_cross.gd)
	# A restart picture: the live traffic faintly, then the restart formation.
	if restart > 0:
		var live: Dictionary = m.trace.frame_at(t)
		for v: Dictionary in live.vehicles:
			if float(v.s) > s0 - 15.0 and float(v.s) < s1 + 15.0:
				var len_px := float(LevelCatalog.vehicle(String(v.kind)).length) * k
				var yy := _vehicle_y(v, top, bottom, band)
				var a := maxf(x_of(float(v.s), s0) - len_px * 0.5, left)
				var b := minf(x_of(float(v.s), s0) + len_px * 0.5, right)
				if b > a:
					svg.rect(a, yy - lane_h * 0.33, b - a, lane_h * 0.66, "none", "#c3c8ce", 1.2, "3 2")
	var start: Dictionary = plan.sections[restart].get("start", {}) if restart > 0 else {}
	var start_id := "%s#%d" % [start.get("flow", ""), int(start.get("index", 0))] if not start.is_empty() else ""
	svg.open("snapshot-%d-traffic" % n)
	for v: Dictionary in frame.vehicles:
		if float(v.s) < s0 - 15.0 or float(v.s) > s1 + 15.0:
			continue
		if bool(v.off) and v.has("up"):
			continue           # on an upper road that is not beside the main road here
		var yy := _vehicle_y(v, top, bottom, band)
		var h := (band - 3.0) if bool(v.off) else lane_h * 0.66
		var id := "snapshot-%d-vehicle-%s" % [n, MapSvg.safe_id(String(v.id).replace("#", "-"))]
		vehicle_box(svg, v, x_of(float(v.s), s0), yy, k, h, bool(v.off) and not v.has("turn"), id, 12.0, left, right, lane_h)
		for c: Dictionary in m.riding.get(String(v.id), []):
			var cs := float(v.s) + float(LevelCatalog.vehicle(String(v.kind)).length) * 0.5 + float(c.ahead)
			if cs > s0 and cs < s1:
				MapStyle.coin(svg, x_of(cs, s0), yy - h * 0.5 - 1.0, 4.0, "snapshot-%d-coin-%s" % [n, MapSvg.safe_id(String(c.id))])
		if String(v.id) == start_id:
			var len_px := float(LevelCatalog.vehicle(String(v.kind)).length) * k
			svg.rect(x_of(float(v.s), s0) - len_px * 0.5 - 3.0, yy - h * 0.5 - 3.0, len_px + 6.0, h + 6.0, "none", MapStyle.CHECKPOINT, 2.5)
			svg.text(x_of(float(v.s), s0) + len_px * 0.5 + 6.0, yy + 4.0, "start vehicle", 12.0, MapStyle.CHECKPOINT, "start", true)
	svg.close()
	for c: Dictionary in def.data.coins:
		if not c.has("flow") and float(c.at) > s0 and float(c.at) < s1:
			MapStyle.coin(svg, x_of(float(c.at), s0), y_of_side(float(c.side), top), 3.5)

	# The three-star run.
	var rx := x_of(r, s0)
	svg.line(rx, top - band, rx, bottom + band, MapStyle.RUNNER, 2.5)
	svg.polygon(PackedVector2Array([Vector2(rx - 6.0, top - band - 7.0), Vector2(rx + 6.0, top - band - 7.0), Vector2(rx, top - band + 1.0)]), MapStyle.RUNNER)

	# Distance ticks.
	var sy := bottom + band + 18.0
	var s := ceilf(s0 / 10.0) * 10.0
	while s <= s1:
		var x := x_of(s, s0)
		var major := is_equal_approx(fposmod(s, 50.0), 0.0)
		svg.line(x, bottom + band, x, bottom + band + (5.0 if major else 2.5), MapStyle.FAINT, 1.0)
		if major and s >= 0.0 and x > left + 20.0 and x < right - 20.0:
			svg.text(x, sy, MapStyle.metres(s), 11.0, MapStyle.MUTED, "middle")
		s += 10.0
	svg.close()
	m.y = sy + 16.0

## Where a vehicle is drawn across the road: by its side, or beside the road when off it.
func _vehicle_y(v: Dictionary, top: float, bottom: float, band: float) -> float:
	if bool(v.get("off", false)) and not v.has("turn"):
		return top - band * 0.5 if m.off_side(v) < 0 else bottom + band * 0.5
	return y_of_side(float(v.side), top)

func _span(a: float, b: float, s0: float, s1: float, y_top: float, y_bottom: float, fill: String, id: String) -> void:
	var aa := maxf(a, s0)
	var bb := minf(b, s1)
	if aa < bb:
		svg.rect(x_of(aa, s0), y_top, (bb - aa) * k, y_bottom - y_top, fill, "", 1.0, "", id)

func _side_road(a: float, b: float, side: String, s0: float, s1: float, top: float, bottom: float, band: float) -> void:
	var aa := maxf(a, s0)
	var bb := minf(b, s1)
	if aa < bb:
		var yy := top - band + 1.0 if side == "left" else bottom + 1.0
		svg.rect(x_of(aa, s0), yy, (bb - aa) * k, band - 2.0, "#aab1ba")

## Labels for the hazards in a window, each with a left edge and a tier
## (0 next to the road) so that none overlap.
func _hazard_labels(frame: Dictionary, s0: float, s1: float) -> Array:
	var items: Array = []
	for h: Dictionary in plan.hazards:
		var spec: Dictionary = LevelCatalog.HAZARDS.get(String(h.type), {})
		var reach := float(h.params.get("length", spec.get("params", {}).get("length", 0.0))) * 0.5
		var at := float(h.at)
		if at + reach < s0 or at - reach > s1:
			continue
		var state := String(frame.hazards.get(h.id, "off"))
		var text := "%s '%s': %s" % [MapStyle.hazard_name(String(h.type)), h.id, MapStyle.STATE_WORD.get(state, state)]
		if String(h.type) == "booth_lamps":
			# A signal is never "off": say which lane has which lamp at this moment.
			var lamps := PackedStringArray()
			for l: Variant in h.lanes:
				lamps.append("L%d %s" % [int(l), LevelQueue.lamp(h, int(l), float(frame.t))])
			text = "%s '%s': %s" % [MapStyle.hazard_name(String(h.type)), h.id, ", ".join(lamps)]
			state = "warn" if text.contains("amber") else "off"
		var w := MapSvg.text_width(text, FONT) + 22.0
		var x := clampf(x_of(at, s0), left + 4.0, right - 4.0)
		items.append({"h": h, "reach": reach, "state": state, "text": text, "w": w, "x": x,
			"left": clampf(x - 9.0, left, right - w)})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.left) < float(b.left) if float(a.left) != float(b.left) else String(a.h.id) < String(b.h.id))
	var ends: Array[float] = []
	for it: Dictionary in items:
		var tier := 0
		while tier < ends.size() and ends[tier] + 10.0 > float(it.left):
			tier += 1
		if tier == ends.size():
			ends.append(0.0)
		ends[tier] = float(it.left) + float(it.w)
		it.tier = tier
	return items

func _hazards(n: int, _frame: Dictionary, s0: float, s1: float, top: float, labels: Array, band: float) -> void:
	for it: Dictionary in labels:
		var h: Dictionary = it.h
		var reach := float(it.reach)
		var at := float(h.at)
		var state := String(it.state)
		var color: String = MapStyle.STATE.get(state, MapStyle.FAINT)
		var built := MapStyle.hazard_built(String(h.type))
		svg.open("snapshot-%d-hazard-%s" % [n, MapSvg.safe_id(String(h.id))])
		for l: Variant in h.lanes:
			var yc := top + (float(l) - 0.5) * lane_h
			if reach > 0.0:
				var a := maxf(at - reach, s0)
				var b := minf(at + reach, s1)
				svg.rect(x_of(a, s0), yc - lane_h * 0.5 + 1.0, (b - a) * k, lane_h - 2.0, color, color, 1.0, "" if built else "4 3", "", 'fill-opacity="0.3"')
			if at >= s0 and at <= s1:
				svg.rect(x_of(at, s0) - 3.0, yc - lane_h * 0.5 + 1.0, 6.0, lane_h - 2.0, color, MapStyle.INK, 1.0, "" if built else "3 2")
		var baseline := top - band - 8.0 - float(it.tier) * 18.0
		var tx := float(it.left)
		svg.line(float(it.x), baseline + 4.0, float(it.x), top, color, 1.0, "2 2")
		MapStyle.hazard_symbol(svg, String(h.type), tx + 8.0, baseline - 4.5, 15.0, color, not built)
		svg.text(tx + 20.0, baseline, String(it.text), FONT, color if state != "off" else MapStyle.MUTED, "start", true)
		svg.close()

## A vehicle drawn to scale: its middle at x, its length times k pixels long,
## coloured by kind, with its speed when the box is long enough to hold it.
## A wreck is crossed out; a vehicle the game does not have yet is dashed;
## `faded` is a vehicle off the road (on an on-ramp or exit).
static func vehicle_box(svg: MapSvg, v: Dictionary, x: float, y: float, k: float, h: float, faded: bool, id: String, font: float,
		clip_lo := -INF, clip_hi := INF, lane_px := 0.0) -> void:
	if v.has(LevelCrossing.KEY) and MapCross.draw_vehicle(svg, v, x, y, k, h, id, lane_px, clip_lo, clip_hi): return       # turned, with its arrow (map_cross.gd)
	var kind := String(v.kind)
	if v.has("turn") and lane_px > 0.0:
		# A truck sliding or standing across the road (LevelOncoming's broadside):
		# drawn turned as far as it has turned, to scale both ways.
		var across_px := lane_px / LevelCatalog.LANE_WIDTH
		var angle := float(v.turn) * PI * 0.5
		var half_l := float(LevelCatalog.vehicle(kind).get("length", 7.0)) * 0.5
		var half_w := float(LevelCatalog.vehicle(kind).get("width", 2.5)) * 0.5
		var corners := PackedVector2Array()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var along := c.x * half_l * cos(angle) - c.y * half_w * sin(angle)
			var side := c.x * half_l * sin(angle) + c.y * half_w * cos(angle)
			corners.append(Vector2(clampf(x + along * k, clip_lo, clip_hi), y + side * across_px))
		svg.open(id)
		svg.polygon(corners, "#a7adb5" if bool(v.get("wreck", false)) else MapStyle.kind_color(kind), MapStyle.PROBLEM, 1.8)
		svg.close()
		return
	var len_px := maxf(float(LevelCatalog.vehicle(kind).get("length", 7.0)) * k, 3.0)
	var x0 := x - len_px * 0.5
	var x1 := x0 + len_px
	var a := maxf(x0, clip_lo)
	var b := minf(x1, clip_hi)
	if b - a < 1.0:
		return
	var spec: Dictionary = LevelCatalog.vehicle(kind)
	if bool(spec.get("fixture", false)):
		# A fixed structure over the road (a toll canopy): as wide as it is, a
		# place to stand, see-through because the traffic passes under it.
		var across := (lane_px if lane_px > 0.0 else h / 0.6) * float(spec.width) / LevelCatalog.LANE_WIDTH
		svg.open(id)
		svg.rect(a, y - across * 0.5, b - a, across, MapStyle.CHECKPOINT, MapStyle.CHECKPOINT, 1.6, "", "", 'fill-opacity="0.22" rx="1.5"')
		svg.close()
		return
	var built := MapStyle.kind_built(kind)
	var wreck := bool(v.get("wreck", false))
	# Oncoming (LevelOncoming): it drives down the road, toward the start. Outlined
	# in red, its front end at the left, a red arrowhead ahead of it.
	var oncoming := bool(v.get("on", false))
	var fill := "#a7adb5" if wreck else MapStyle.kind_color(kind)
	svg.open(id, 'opacity="0.4"' if faded else "")
	svg.rect(a, y - h * 0.5, b - a, h, fill, MapStyle.PROBLEM if oncoming or not built else MapStyle.INK, 1.8 if oncoming else (1.0 if built else 1.6),
		"" if built else "4 3", "", 'rx="1.5"')
	# A darker front end shows which way it drives.
	var nose := minf(len_px * 0.18, 5.0)
	if oncoming:
		if x0 >= clip_lo:
			svg.rect(x0, y - h * 0.5, nose, h, MapStyle.ROAD_EDGE, "", 1.0, "", "", 'opacity="0.45"')
			if not wreck and x0 - 8.0 >= clip_lo:
				svg.polygon(PackedVector2Array([Vector2(x0 - 8.0, y), Vector2(x0 - 2.0, y - h * 0.42), Vector2(x0 - 2.0, y + h * 0.42)]), MapStyle.PROBLEM)
	elif x1 <= clip_hi:
		svg.rect(x1 - nose, y - h * 0.5, nose, h, MapStyle.ROAD_EDGE, "", 1.0, "", "", 'opacity="0.45"')
	if wreck:
		svg.line(a + 1.0, y - h * 0.5 + 1.0, b - 1.0, y + h * 0.5 - 1.0, MapStyle.PROBLEM, 2.0)
		svg.line(a + 1.0, y + h * 0.5 - 1.0, b - 1.0, y - h * 0.5 + 1.0, MapStyle.PROBLEM, 2.0)
	var label := str(roundi(float(v.v)))
	var mid := (a + b + nose) * 0.5 if oncoming else (a + b - nose) * 0.5
	if not wreck and h >= font and MapSvg.text_width(label, font) + 6.0 <= b - a - nose:
		svg.text(mid, y + font * 0.36, label, font, MapStyle.text_on(fill), "middle")
	svg.close()
