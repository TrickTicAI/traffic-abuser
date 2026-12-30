## A crossing on the level map (LevelCrossing): on the straightened road a
## band across the strip with its lanes, its stream arrows and its marked
## lines; in a moment's picture the same band with the signal's state then;
## and every cross vehicle drawn turned, to scale both ways, with an arrow
## ahead of it the way it drives. MapStrip and MapMoments call in here.
class_name MapCross
extends RefCounted

## Cross traffic's outline, and the cross road's surface.
const CROSS := "#7b3fbf"
const ROAD := "#4b525b"
## The marked line where the cross road ends.
const LINE := "#d93025"
const LAMP_ON := "#f29900"
const LAMP_OFF := "#9aa3ae"

## The vertical room a cross vehicle may be drawn in (set by the band of the
## row or picture being drawn): it is clipped to the road and its side bands.
static var _clip := Vector2(-INF, INF)

## The crossings of a row of the straightened road (MapStrip._row).
static func draw_band(strip: MapStrip, s0: float, s1: float, road_top: float, road_bottom: float) -> void:
	var y0 := road_top - MapStrip.BAND
	var y1 := road_bottom + MapStrip.BAND
	_clip = Vector2(y0, y1)
	for c: Dictionary in LevelCrossing.list(strip.def):
		var half := LevelCrossing.cross_half(c)
		var a := float(c.at) - half
		var b := float(c.at) + half
		if b < s0 or a > s1:
			continue
		var id := "crossing-" + MapSvg.safe_id(String(c.id))
		_band(strip.svg, strip.x_of.bind(s0), c, maxf(a, s0), minf(b, s1), y0, y1, id if a >= s0 else id + "-%d" % roundi(s0))
		if a < s0:
			continue            # the rest of a band a row break cut: its lamps are on the row before
		# The signal's lamps stand over the main road before the crossing, one for each side.
		var lx := strip.x_of(maxf(a - 3.0, s0), s0) - 3.0
		strip.svg.circle(lx, road_top + 3.0, 2.6, LAMP_ON, MapStyle.INK, 0.8, id + "-lamps-left")
		strip.svg.circle(lx, road_bottom - 3.0, 2.6, LAMP_ON, MapStyle.INK, 0.8, id + "-lamps-right")

## A label over the road for each crossing in a row (MapStrip._collect_labels).
static func labels(strip: MapStrip, inside: Callable, top: Array) -> void:
	for c: Dictionary in LevelCrossing.list(strip.def):
		if inside.call(float(c.at)):
			strip._label(top, float(c.at), "Crossing '%s', %d lane%s, its road ends %d m out" % [c.id, int(c.lanes), "" if int(c.lanes) == 1 else "s",
				roundi(float(c.get("ride_out", LevelCrossing.DEFAULT_RIDE_OUT)))], CROSS, "crossing-label-" + MapSvg.safe_id(String(c.id)))

## The crossings in one moment's picture (MapMoments._panel), with the
## signal's state at that moment.
static func draw_panel(mom: MapMoments, n: int, frame: Dictionary, s0: float, s1: float, top: float, bottom: float, band: float) -> void:
	var y0 := top - band
	var y1 := bottom + band
	_clip = Vector2(y0, y1)
	var t := float(frame.t)
	for c: Dictionary in LevelCrossing.list(mom.def):
		var half := LevelCrossing.cross_half(c)
		var a := float(c.at) - half
		var b := float(c.at) + half
		if b < s0 or a > s1:
			continue
		var id := "snapshot-%d-crossing-%s" % [n, MapSvg.safe_id(String(c.id))]
		_band(mom.svg, mom.x_of.bind(s0), c, maxf(a, s0), minf(b, s1), y0, y1, id)
		var lx := mom.x_of(a, s0) - 5.0
		for side: String in ["left", "right"]:
			var on := LevelCrossing.lamp_on(mom.plan, c, t, side)
			var ly := top + 4.0 if side == "left" else bottom - 4.0
			if lx > mom.left:
				mom.svg.circle(lx, ly, 3.4, LAMP_ON if on else LAMP_OFF, MapStyle.INK, 0.8, "%s-lamps-%s-%s" % [id, side, "on" if on else "off"])
		var lit: Array[String] = []
		for side: String in ["left", "right"]:
			if LevelCrossing.lamp_on(mom.plan, c, t, side):
				lit.append("from the " + side)
		var say := "%s: %s" % [c.id, "lamps lit for traffic " + " and ".join(lit) if not lit.is_empty() else "lamps dark"]
		var wide := MapSvg.text_width(say, 11.0)
		if lx - 4.0 - wide > mom.left:
			mom.svg.text(lx - 4.0, y0 + 2.0, say, 11.0, CROSS, "end", true)
		else:
			mom.svg.text(minf(mom.x_of(b, s0) + 4.0, mom.right - wide), y0 + 2.0, say, 11.0, CROSS, "start", true)

## The band itself: the cross road's surface across the main road and its side
## bands, the lines between its lanes, an arrow in each lane the way its
## traffic drives, and the marked line at both ends.
static func _band(svg: MapSvg, x_of: Callable, c: Dictionary, a: float, b: float, y0: float, y1: float, id: String) -> void:
	var xa: float = x_of.call(a)
	var xb: float = x_of.call(b)
	svg.open(id)
	svg.rect(xa, y0, xb - xa, y1 - y0, ROAD, CROSS, 1.0)
	var lanes := int(c.lanes)
	for l in range(1, lanes):
		var s := float(c.at) + (float(l) - float(lanes) * 0.5) * LevelCatalog.LANE_WIDTH
		var x: float = x_of.call(s)
		if x > xa and x < xb:
			svg.line(x, y0, x, y1, MapStyle.LANE_MARK, 1.0, "4 4")
	for st: Dictionary in c.get("flows", []):
		var x: float = x_of.call(LevelCrossing.lane_s(c, int(st.lane)))
		if x <= xa or x >= xb:
			continue
		var down := LevelCrossing.dir_of(st) > 0.0          # from the left: L1's side, the top of the band
		var y := y0 + 4.0 if down else y1 - 4.0
		var d := 5.0 if down else -5.0
		svg.polygon(PackedVector2Array([Vector2(x - 3.0, y), Vector2(x + 3.0, y), Vector2(x, y + d)]), "#ffffff")
	svg.line(xa, y0, xb, y0, LINE, 3.0, "", id + "-line-left")
	svg.line(xa, y1, xb, y1, LINE, 3.0, "", id + "-line-right")
	svg.close()

## A cross vehicle (MapMoments.vehicle_box hands it here): turned, its length
## across the road, its width along it, outlined in the cross colour, a darker
## front and an arrow ahead of it the way it drives. True: it is drawn (or
## wholly outside the picture's road).
static func draw_vehicle(svg: MapSvg, v: Dictionary, x: float, y: float, k: float, h: float, id: String, lane_px: float,
		clip_lo: float, clip_hi: float) -> bool:
	var spec: Dictionary = LevelCatalog.vehicle(String(v.kind))
	var across := (lane_px if lane_px > 0.0 else h / 0.66) / LevelCatalog.LANE_WIDTH     # pixels per metre across the road
	var half_w := float(spec.get("width", 2.5)) * 0.5 * k
	var half_l := float(spec.get("length", 7.0)) * 0.5 * across
	var dir := 1.0 if float(v.get("vs", 0.0)) >= 0.0 else -1.0
	var xa := maxf(x - half_w, clip_lo)
	var xb := minf(x + half_w, clip_hi)
	var ya := maxf(y - half_l, _clip.x)
	var yb := minf(y + half_l, _clip.y)
	if xb - xa < 0.5 or yb - ya < 0.5:
		return true
	var wreck := bool(v.get("wreck", false))
	var fill := "#a7adb5" if wreck else MapStyle.kind_color(String(v.kind))
	svg.open(id)
	svg.rect(xa, ya, xb - xa, yb - ya, fill, CROSS, 1.8, "" if MapStyle.kind_built(String(v.kind)) else "4 3", "", 'rx="1.5"')
	var front := y + dir * half_l
	var nose := minf(half_l * 0.36, 5.0)
	var na := clampf(minf(front, front - dir * nose), _clip.x, _clip.y)
	var nb := clampf(maxf(front, front - dir * nose), _clip.x, _clip.y)
	if nb - na > 0.5:
		svg.rect(xa, na, xb - xa, nb - na, MapStyle.ROAD_EDGE, "", 1.0, "", "", 'opacity="0.45"')
	var tip := front + dir * 8.0
	if not wreck and tip > _clip.x and tip < _clip.y:
		svg.polygon(PackedVector2Array([Vector2(x - 4.0, front + dir * 2.0), Vector2(x + 4.0, front + dir * 2.0), Vector2(x, tip)]), CROSS)
	svg.close()
	return true

## A moment for each crossing (MapMoments.choose): the group of its traffic
## that is over the main road nearest the time the three-star run gets there,
## among those the picture of that moment shows (the crossing within its
## window round the three-star run).
static func moments(plan: LevelPlan, add: Callable) -> void:
	for c: Dictionary in LevelCrossing.list(plan.def):
		var at := float(c.at)
		if at < plan.start_at or at > plan.finish_at:
			continue
		var when := plan.ref_time(at)
		var best := INF
		for st: Dictionary in LevelCrossing.streams(c, plan.difficulty):
			var span := LevelCrossing.groups(plan.def, c, st, maxf(when - 60.0, 0.0), when + 60.0)
			for g in range(span.x, span.y + 1):
				# Its first vehicle's middle over the main road's centre line.
				var t := LevelCrossing.arrival(st, g, 0) + (LevelCrossing.main_half(plan.def) + float(LevelCatalog.VEHICLES[LevelCrossing.kind_of(st, 0)].length) * 0.5) / maxf(float(st.speed), 0.1)
				var r := plan.ref_s(t)
				var seen := at >= r - MapMoments.BEHIND + 5.0 and at <= r + MapMoments.AHEAD - 5.0
				if seen and t >= 0.0 and t <= plan.horizon and absf(t - when) < absf(best - when):
					best = t
		if best < INF:
			add.call(snappedf(best, 0.1), "hazard", "Crossing '%s': cross traffic on the main road" % c.id)
