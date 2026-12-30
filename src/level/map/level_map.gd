## The 2D map of a level: one sheet a person can judge without running the
## game. From top to bottom: the header (name, idea, star times, counts, a plan
## of the road from above and its height profile), the road straightened into
## rows (MapStrip), snapshots of the traffic at chosen moments (MapMoments),
## a chart of every vehicle's distance against time (MapChart), and a legend
## with the list of everything that happens in the plan.
##
## It reads the LevelDef, the LevelPlan made from it and the plan's traces,
## never the level script.
##   var m := LevelMap.draw(def, "standard")
##   m.save("res://out")   # <level id>.map.svg and .map.png
class_name LevelMap
extends RefCounted

const WIDTH := 1600.0
const MARGIN := 28.0
const SECTION_GAP := 34.0

var def: LevelDef
var plan: LevelPlan
var difficulty := "standard"
## Data problems the builder or the data checks report (the map is drawn anyway).
var problems: Array[String] = []
## The plan played from the start; null when the traffic cannot be simulated.
var trace: LevelTrace
## Why the traffic is not drawn, in plain words ("" when it is).
var no_traffic := ""
## The moments the snapshots show, as MapMoments.choose() returns them.
var moments: Array = []
## Riding coins by the vehicle they ride on: "flow#number" -> [coin, ...].
var riding := {}
var svg := MapSvg.new()
## Layout cursor: the top of the next part of the sheet.
var y := 0.0

## Draws a level. Check cannot_draw() first: this assumes the road and
## sections are usable.
static func draw(p_def: LevelDef, p_difficulty := "standard") -> LevelMap:
	var m := LevelMap.new()
	m.def = p_def
	m.difficulty = p_difficulty if LevelCatalog.DIFFICULTY.has(p_difficulty) else "standard"
	m.problems = LevelBuilder.problems(p_def)
	MapStyle.first_section = String(p_def.data.sections[0].id)
	MapStyle.lane_names = {}
	for l: int in p_def.all_lanes():
		MapStyle.lane_names[l] = p_def.lane_name(l)
	for c: Dictionary in p_def.data.coins:
		if c.has("flow"):
			var key := "%s#%d" % [c.flow, int(c.get("index", 0))]
			if not m.riding.has(key):
				m.riding[key] = []
			m.riding[key].append(c)
	m.no_traffic = cannot_simulate(p_def)
	m.plan = LevelPlan.make(p_def, m.difficulty)
	if m.no_traffic == "":
		m.trace = m.plan.live_trace()
		m.moments = MapMoments.choose(m)
	m.svg.width = WIDTH
	m.y = MARGIN
	m._header()
	m._flows()
	MapStrip.new(m).draw()
	if m.trace != null:
		MapMoments.new(m).draw()
		MapChart.new(m).draw()
	else:
		m._section_title("Traffic", "The traffic is not drawn: %s." % m.no_traffic)
	m._legend()
	m._log()
	m.svg.height = m.y + MARGIN
	m.svg.raw('<rect x="0" y="0" width="%d" height="%d" fill="none" stroke="#d0d5db"/>' % [int(WIDTH), ceili(m.svg.height)])
	return m

## Writes <level id>.map.svg and <level id>.map.png into a folder and returns
## their paths, or an empty list when they could not be written.
func save(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	DirAccess.make_dir_recursive_absolute(folder)
	var base := folder.path_join("%s.map" % (def.id() if def.id() != "" else "level"))
	var text := to_svg()
	var f := FileAccess.open(base + ".svg", FileAccess.WRITE)
	if f == null:
		return out
	f.store_string(text)
	f.close()
	var img := Image.new()
	if img.load_svg_from_string(text, 1.0) != OK or img.save_png(base + ".png") != OK:
		return out
	out.append(base + ".png")
	out.append(base + ".svg")
	return out

func to_svg() -> String:
	return '%s' % svg.to_svg().replace("<defs>", '<rect width="100%" height="100%" fill="#ffffff"/>\n<defs>', )

# ---- can it be drawn ------------------------------------------------------------

## "" when the road and sections can be drawn, otherwise why not, in plain words.
static func cannot_draw(p_def: LevelDef) -> String:
	if p_def == null:
		return "it is not a level"
	var d := p_def.data
	if int(d.get("format", 0)) != LevelCatalog.FORMAT:
		return "it is in format %s and this tool reads format %d" % [d.get("format", "(none)"), LevelCatalog.FORMAT]
	for key: String in LevelDef.empty():
		if not d.has(key):
			return "the field '%s' is missing" % key
	var r: Variant = d.road
	if typeof(r) != TYPE_DICTIONARY or not _has(r, ["pieces", "lanes", "gaps", "ramps", "exits", "entries", "surfaces", "start", "heading"]):
		return "the road is incomplete"
	if (r.pieces as Array).is_empty():
		return "the road has no pieces"
	for p: Variant in r.pieces:
		if typeof(p) != TYPE_DICTIONARY:
			return "a road piece is not readable"
		if p.has("arc"):
			if float(p.get("radius", 0.0)) <= 0.0 or float(p.arc) == 0.0:
				return "a road curve has no radius or no turn"
		elif float(p.get("straight", 0.0)) <= 0.0:
			return "a road piece has no length"
	if int(r.lanes) < 1 or int(r.lanes) > 8:
		return "the road has %d lanes" % int(r.lanes)
	if (d.sections as Array).is_empty():
		return "the level has no section, so it has no start"
	for s: Variant in d.sections:
		if typeof(s) != TYPE_DICTIONARY or not _has(s, ["id", "at", "time"]):
			return "a section is incomplete"
	if typeof(d.finish) != TYPE_DICTIONARY or float(d.finish.get("at", 0.0)) <= float(d.sections[0].at):
		return "the finish is not after the start"
	return ""

## "" when the plan's traffic can be simulated and drawn, otherwise why not.
static func cannot_simulate(p_def: LevelDef) -> String:
	var d := p_def.data
	var st: Dictionary = d.stars
	if not _has(st, ["fast", "par", "one_star"]) or float(st.fast) <= 0.0 or float(st.par) <= float(st.fast):
		return "the star times are missing or out of order"
	var prev := -1.0
	for s: Dictionary in d.sections:
		if float(s.time) <= prev and prev >= 0.0:
			return "the section times are not in order"
		prev = float(s.time)
	if float(st.fast) <= prev:
		return "the three-star time is not after the last section's time"
	var sections := {}
	for s: Dictionary in d.sections:
		sections[String(s.id)] = true
	for f: Variant in d.flows:
		if typeof(f) != TYPE_DICTIONARY or not _has(f, ["id", "section", "lane", "kinds", "speed", "gaps", "front", "count", "jitter", "behaviours", "on_event", "relative", "entry", "restart_only"]):
			return "a traffic flow is incomplete"
		if not sections.has(String(f.section)):
			return "flow '%s' belongs to no section" % f.id
		if (f.kinds as Array).is_empty():
			return "flow '%s' has no vehicle kinds" % f.id
		for k: Variant in f.kinds:
			if not LevelCatalog.VEHICLES.has(String(k)):
				return "flow '%s' uses an unknown vehicle '%s'" % [f.id, k]
		if (f.gaps as Array).is_empty():
			return "flow '%s' has no gap between its vehicles" % f.id
		var pattern := 0.0
		for g: Variant in f.gaps:
			pattern += float(g)
		if int(f.count) == 0 and pattern <= 0.0:
			return "flow '%s' is endless with no gap" % f.id
		if String(f.entry) != "" and p_def.find_road("entries", String(f.entry)).is_empty():
			return "flow '%s' comes up an on-ramp the road does not have" % f.id
		if not p_def.is_lane(int(f.lane)):
			return "flow '%s' drives in a lane the road does not have" % f.id
		for b: Variant in f.behaviours:
			var spec: Dictionary = LevelCatalog.BEHAVIOURS.get(String((b as Dictionary).get("type", "")), {}) if typeof(b) == TYPE_DICTIONARY else {}
			if spec.is_empty() or not _has(b, spec.required):
				return "flow '%s' has a behaviour that cannot be read" % f.id
	for h: Variant in d.hazards:
		if typeof(h) != TYPE_DICTIONARY or not _has(h, ["id", "type", "at", "lanes", "params", "period", "active", "phase", "warn", "starts_on"]):
			return "a hazard is incomplete"
		if not LevelCatalog.HAZARDS.has(String(h.type)):
			return "hazard '%s' is of an unknown type '%s'" % [h.id, h.type]
	for e: Variant in d.events:
		if typeof(e) != TYPE_DICTIONARY or not _has(e, ["id", "section", "trigger", "actions", "once"]):
			return "an event is incomplete"
		var w: Dictionary = e.trigger
		var tspec: Dictionary = LevelCatalog.TRIGGERS.get(String(w.get("type", "")), {})
		if tspec.is_empty() or not _has(w, tspec.required):
			return "event '%s' has no usable trigger" % e.id
		for a: Variant in e.actions:
			var aspec: Dictionary = LevelCatalog.ACTIONS.get(String((a as Dictionary).get("type", "")), {}) if typeof(a) == TYPE_DICTIONARY else {}
			if aspec.is_empty() or not _has(a, aspec.required):
				return "event '%s' has an action that cannot be read" % e.id
	return ""

static func _has(d: Variant, keys: Array) -> bool:
	if typeof(d) != TYPE_DICTIONARY:
		return false
	for k: Variant in keys:
		if not (d as Dictionary).has(k):
			return false
	return true

# ---- shared layout helpers ----------------------------------------------------------

## A part's title and an optional explaining line; moves the cursor below them.
func _section_title(title: String, explain := "") -> void:
	svg.line(MARGIN, y, WIDTH - MARGIN, y, "#d0d5db", 1.0)
	y += 30.0
	svg.text(MARGIN, y, title, 22.0, MapStyle.INK)
	if explain != "":
		for line in MapSvg.wrap(explain, 14.0, WIDTH - 2.0 * MARGIN):
			y += 21.0
			svg.text(MARGIN, y, line, 14.0, MapStyle.MUTED)
	y += 14.0

## Public so the parts can use it.
func part_title(title: String, explain := "") -> void:
	_section_title(title, explain)

## Where a three-star run is at time t, never before the start.
func ref_s(t: float) -> float:
	return plan.ref_s(maxf(t, 0.0))

## Which side of the road a vehicle that is off it is on: -1 left, 1 right.
## An on-ramp or exit of its flow says; otherwise the side it drives on.
func off_side(v: Dictionary) -> int:
	var f := def.find("flows", String(v.get("flow", "")))
	var entry := def.find_road("entries", String(f.get("entry", "")))
	if not entry.is_empty() and float(v.s) <= float(entry.at) + 1.0:
		return -1 if String(entry.side) == "left" else 1
	for b: Dictionary in f.get("behaviours", []):
		if String(b.get("type", "")) == "take_exit":
			var x := def.find_road("exits", String(b.exit))
			if not x.is_empty():
				return -1 if String(x.side) == "left" else 1
	return -1 if float(v.get("side", 0.0)) < 0.0 else 1

## A vehicle id from a trace ("mid#0") in words, using the trace to find its kind.
func vehicle_words(id: String, t: float, tr: LevelTrace = null) -> String:
	var src := tr if tr != null else trace
	var flow := id.get_slice("#", 0)
	var k := id.get_slice("#", 1)
	var kind := ""
	if src != null:
		var i := src.index_at(t)
		for j in [i, i - 1, i - 2]:
			if j >= 0 and j < src.frames.size() and src.frames[j].by_id.has(id):
				kind = String(src.frames[j].by_id[id].kind)
				break
	if kind == "":
		var f := def.find("flows", flow)
		if not f.is_empty() and not (f.kinds as Array).is_empty():
			kind = LevelPlan.kind_of(f, int(k))
	return "%s %s #%s" % [MapStyle.kind_name(kind), flow, k] if kind != "" else id

# ---- header -------------------------------------------------------------------------

func _header() -> void:
	var d := def.data
	var has_rise := false
	for p: Dictionary in d.road.pieces:
		has_rise = has_rise or float(p.get("rise", 0.0)) != 0.0
	var plan_w := 330.0
	var prof_w := 290.0 if has_rise else 0.0
	var box_h := 230.0
	var text_w := WIDTH - 2.0 * MARGIN - plan_w - (prof_w + 16.0 if has_rise else 0.0) - 24.0
	var top := y
	var rules: Dictionary = LevelCatalog.DIFFICULTY[difficulty]

	var name := String(d.name) if String(d.name) != "" else "(no name)"
	y += 30.0
	svg.text(MARGIN, y, MapSvg.fit(name, 30.0, text_w), 30.0, MapStyle.INK)
	y += 24.0
	var where := "World %d, level %d" % [int(d.world), int(d.index)] if int(d.world) > 0 else "No world set"
	svg.text(MARGIN, y, "%s   |   level id %s   |   drawn for %s (%s)" % [where, def.id(), rules.title, difficulty], 15.0, MapStyle.MUTED)
	if String(d.idea) != "":
		for line in MapSvg.wrap("Idea: " + String(d.idea), 17.0, text_w):
			y += 25.0
			svg.text(MARGIN, y, line, 17.0, MapStyle.INK)
	y += 10.0

	var run := plan.finish_at - plan.start_at
	var st: Dictionary = d.stars
	var easy_only := 0
	for s: Dictionary in d.sections:
		easy_only += 1 if bool(s.get("easy_only", false)) else 0
	var hazard_types := PackedStringArray()
	for h: Dictionary in d.hazards:
		var nm := MapStyle.hazard_name(String(h.type)).to_lower()
		if not hazard_types.has(nm):
			hazard_types.append(nm)
	var lines_text := PackedStringArray()
	for l: Dictionary in d.lines:
		lines_text.append("%s line '%s'%s" % [l.kind, l.id, " (needs %s)" % l.needs if String(l.get("needs", "")) != "" else ""])
	var surfaces := String(MapStyle.SURFACE_NAME.get(String(d.road.surface), String(d.road.surface)))
	var rows := [
		["Road", "%s long, %d lanes, %s. The run is %s, from the start at %s to the finish at %s." % [
			MapStyle.metres(def.road_length()), def.lanes(), surfaces, MapStyle.metres(run), MapStyle.metres(plan.start_at), MapStyle.metres(plan.finish_at)]],
		["Star times", "three stars %s (an average of %.1f m/s), two stars %s, one-star reference %s" % [
			MapStyle.secs(float(st.fast)), run / maxf(float(st.fast), 0.01), MapStyle.secs(float(st.par)), MapStyle.secs(float(st.one_star))]],
		["Sections", "%d (%d checkpoint%s on %s%s)" % [d.sections.size(), plan.checkpoints.size() - 1, "" if plan.checkpoints.size() == 2 else "s",
			rules.title, ", %d of them Easy only" % easy_only if easy_only > 0 else ""]],
		["Traffic", "%d flows, %d events" % [d.flows.size(), d.events.size()]],
		["Hazards", "%d%s" % [d.hazards.size(), " (%s)" % ", ".join(hazard_types) if not hazard_types.is_empty() else ""]],
		["Coins", "%d coins, %d pickups, %d props" % [d.coins.size(), d.pickups.size(), d.props.size()]],
		["Lines", ", ".join(lines_text) if not lines_text.is_empty() else "none drawn by the level"],
	]
	for row: Array in rows:
		var wrapped := MapSvg.wrap(String(row[1]), 15.0, text_w - 110.0)
		for i in wrapped.size():
			y += 21.0
			if i == 0:
				svg.text(MARGIN, y, String(row[0]), 15.0, MapStyle.MUTED)
			svg.text(MARGIN + 110.0, y, wrapped[i], 15.0, MapStyle.INK)
	y += 12.0

	var right := WIDTH - MARGIN
	_road_plan(right - plan_w, top + 8.0, plan_w, box_h)
	if has_rise:
		_height_profile(right - plan_w - 16.0 - prof_w, top + 8.0, prof_w, box_h)
	y = maxf(y, top + box_h + 20.0)
	_problems()
	y += 6.0

func _problems() -> void:
	if problems.is_empty():
		return
	var shown := problems.slice(0, 10)
	var lines := PackedStringArray()
	for p: String in shown:
		for l in MapSvg.wrap("- " + p, 14.0, WIDTH - 2.0 * MARGIN - 32.0):
			lines.append(l)
	if problems.size() > shown.size():
		lines.append("... and %d more" % (problems.size() - shown.size()))
	var h := 40.0 + 19.0 * float(lines.size())
	svg.open("problems")
	svg.rect(MARGIN, y, WIDTH - 2.0 * MARGIN, h, "#fdecea", MapStyle.PROBLEM, 1.5)
	svg.text(MARGIN + 14.0, y + 24.0, "This level has %d data problem%s. The game will not load it until they are fixed:" % [
		problems.size(), "" if problems.size() == 1 else "s"], 15.0, MapStyle.PROBLEM)
	for i in lines.size():
		svg.text(MARGIN + 18.0, y + 44.0 + 19.0 * float(i), lines[i], 14.0, MapStyle.INK)
	svg.close()
	y += h + 10.0

## The road seen from above, north up, to its true shape.
func _road_plan(x: float, top: float, w: float, h: float) -> void:
	var path := plan.path
	svg.open("road-plan")
	svg.rect(x, top, w, h, MapStyle.PANEL, "#d0d5db")
	svg.text(x + 10.0, top + 20.0, "The road from above (north up)", 13.0, MapStyle.MUTED)
	var pts: Array[Vector2] = []
	var s := 0.0
	var step := maxf(path.length / 400.0, 1.0)
	while s < path.length + step:
		var p := path.point(minf(s, path.length))
		pts.append(Vector2(p.x, p.z))
		s += step
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var inner := Rect2(x + 22.0, top + 34.0, w - 44.0, h - 66.0)
	var size := (hi - lo).max(Vector2(1.0, 1.0))
	var k := minf(inner.size.x / size.x, inner.size.y / size.y)
	var off := inner.position + (inner.size - size * k) * 0.5
	var to_px := func(world: Vector3) -> Vector2:
		return off + (Vector2(world.x, world.z) - lo) * k
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(off + (p - lo) * k)
	var road_w := maxf(float(def.lanes()) * LevelCatalog.LANE_WIDTH * k, 4.0)
	svg.polyline(poly, MapStyle.ROAD, road_w)
	# Before the start and after the finish are paler: not part of the run.
	for span: Array in [[0.0, plan.start_at], [plan.finish_at, path.length]]:
		var part := PackedVector2Array()
		var a := float(span[0])
		while a <= float(span[1]):
			part.append(to_px.call(path.point(a)))
			a += step
		part.append(to_px.call(path.point(float(span[1]))))
		svg.polyline(part, "#c4c9cf", road_w)
	for g: Dictionary in def.data.road.gaps:
		var part := PackedVector2Array()
		var a := float(g.from)
		while a <= float(g.to):
			part.append(to_px.call(path.point(a)))
			a += 1.0
		svg.polyline(part, MapStyle.GAP, road_w + 2.0)
	for i in def.data.sections.size():
		var sec: Dictionary = def.data.sections[i]
		var p: Vector2 = to_px.call(path.point(float(sec.at)))
		svg.circle(p.x, p.y, 5.0, MapStyle.CHECKPOINT, "#ffffff", 1.5)
		svg.text(p.x + 7.0, p.y - 6.0, "Start" if i == 0 else "C%d" % i, 12.0, MapStyle.CHECKPOINT, "start", true)
	var f: Vector2 = to_px.call(path.point(plan.finish_at))
	MapStyle.chequer(svg, f.x - 6.0, f.y - 6.0, 12.0, 12.0, 4.0)
	svg.text(f.x + 9.0, f.y + 14.0, "Finish", 12.0, MapStyle.INK, "start", true)
	# Scale bar.
	var bar_m := _nice(size.length() / 4.0)
	svg.line(x + 14.0, top + h - 14.0, x + 14.0 + bar_m * k, top + h - 14.0, MapStyle.INK, 2.0)
	svg.text(x + 20.0 + bar_m * k, top + h - 10.0, MapStyle.metres(bar_m), 12.0, MapStyle.MUTED)
	svg.close()

## Height of the road along its length.
func _height_profile(x: float, top: float, w: float, h: float) -> void:
	var path := plan.path
	svg.open("height-profile")
	svg.rect(x, top, w, h, MapStyle.PANEL, "#d0d5db")
	svg.text(x + 10.0, top + 20.0, "Height of the road", 13.0, MapStyle.MUTED)
	var lo := INF
	var hi := -INF
	var n := 120
	for i in n + 1:
		var yy := path.point(path.length * float(i) / float(n)).y
		lo = minf(lo, yy)
		hi = maxf(hi, yy)
	var span := maxf(hi - lo, 1.0)
	var inner := Rect2(x + 46.0, top + 34.0, w - 60.0, h - 66.0)
	var area := PackedVector2Array([Vector2(inner.position.x, inner.end.y)])
	for i in n + 1:
		var s := path.length * float(i) / float(n)
		area.append(Vector2(inner.position.x + inner.size.x * float(i) / float(n), inner.end.y - (path.point(s).y - lo) / span * inner.size.y))
	area.append(Vector2(inner.end.x, inner.end.y))
	svg.polygon(area, "#c9d3de", MapStyle.ROAD, 1.5)
	svg.text(inner.position.x - 6.0, inner.position.y + 5.0, "%.0f m" % hi, 12.0, MapStyle.MUTED, "end")
	svg.text(inner.position.x - 6.0, inner.end.y + 4.0, "%.0f m" % lo, 12.0, MapStyle.MUTED, "end")
	svg.text(inner.position.x, inner.end.y + 18.0, "0 m", 12.0, MapStyle.MUTED)
	svg.text(inner.end.x, inner.end.y + 18.0, MapStyle.metres(path.length), 12.0, MapStyle.MUTED, "end")
	for i in def.data.sections.size():
		var sx := inner.position.x + inner.size.x * float(def.data.sections[i].at) / path.length
		svg.line(sx, inner.position.y, sx, inner.end.y, MapStyle.CHECKPOINT, 1.0, "3 3")
	var fx := inner.position.x + inner.size.x * plan.finish_at / path.length
	svg.line(fx, inner.position.y, fx, inner.end.y, MapStyle.INK, 1.5)
	svg.close()

## A round number near v: 1, 2 or 5 times a power of ten.
static func _nice(v: float) -> float:
	var p := pow(10.0, floorf(log(maxf(v, 1.0)) / log(10.0)))
	for m: float in [1.0, 2.0, 5.0, 10.0]:
		if m * p >= v * 0.7:
			return m * p
	return 10.0 * p

# ---- the flows ------------------------------------------------------------------------

## A table of the traffic as the level writes it, one row per flow.
func _flows() -> void:
	var flows: Array = plan.flows
	if flows.is_empty():
		return
	part_title("Traffic flows", "As the level describes them when their section starts (with %s's changes applied). Gaps are bumper to bumper; the front is where the front bumper of the first vehicle is." % LevelCatalog.DIFFICULTY[difficulty].title)
	var cols := [["Flow", 0.0], ["Lane", 190.0], ["Speed", 245.0], ["Vehicles", 320.0], ["Gaps", 560.0], ["Front", 690.0], ["Count", 770.0], ["What it does", 850.0]]
	var x0 := MARGIN
	var w := WIDTH - 2.0 * MARGIN
	y += 4.0
	for c: Array in cols:
		svg.text(x0 + float(c[1]), y + 12.0, String(c[0]), 13.0, MapStyle.MUTED)
	y += 20.0
	svg.open("flow-table")
	for i in flows.size():
		var f: Dictionary = flows[i]
		if i % 2 == 0:
			svg.rect(x0 - 4.0, y, w + 8.0, 20.0, MapStyle.PANEL)
		var by := y + 15.0
		var gaps := PackedStringArray()
		for g: Variant in f.gaps:
			gaps.append("%s" % MapStyle.trim(float(g)))
		var kinds := PackedStringArray()
		for kd: Variant in f.kinds:
			kinds.append(MapStyle.kind_name(String(kd)))
		var count := "endless" if int(f.count) == 0 else str(int(f.count))
		svg.text(x0, by, MapSvg.fit(String(f.id), 13.0, 184.0), 13.0, MapStyle.INK)
		svg.rect(x0 + 190.0, by - 9.0, 10.0, 10.0, MapStyle.lane_color(int(f.lane)))
		svg.text(x0 + 204.0, by, MapStyle.lane_name(int(f.lane)), 13.0, MapStyle.INK)
		svg.text(x0 + 245.0, by, "%s m/s" % MapStyle.trim(float(f.speed)), 13.0, MapStyle.INK)
		svg.text(x0 + 320.0, by, MapSvg.fit(", ".join(kinds), 13.0, 234.0), 13.0, MapStyle.INK)
		svg.text(x0 + 560.0, by, MapSvg.fit(", ".join(gaps) + " m", 13.0, 124.0), 13.0, MapStyle.INK)
		var front := "%s ahead of the runner" % MapStyle.metres(float(f.front)) if bool(f.get("relative", false)) else MapStyle.metres(float(f.front))
		svg.text(x0 + 690.0, by, MapSvg.fit(front, 13.0, 76.0), 13.0, MapStyle.INK)
		svg.text(x0 + 770.0, by, count, 13.0, MapStyle.INK)
		svg.text(x0 + 850.0, by, MapSvg.fit(_flow_words(f), 13.0, w - 850.0), 13.0, MapStyle.INK)
		y += 20.0
	svg.close()
	y += 14.0

## What a flow does beyond holding its lane, in words.
func _flow_words(f: Dictionary) -> String:
	var parts := PackedStringArray()
	if String(f.section) != String(def.data.sections[0].id):
		parts.append("section '%s'" % f.section)
	if bool(f.get("restart_only", false)):
		parts.append("only after a restart there")
	if bool(f.get("on_event", false)):
		parts.append("waits for an event")
	if String(f.get("entry", "")) != "":
		parts.append("comes up on-ramp '%s'" % f.entry)
	if LevelLift.flow_words(def, f) != "": parts.append(LevelLift.flow_words(def, f))       # a lift's last truck or far-bank receiver (level_lift.gd)
	var jit: Dictionary = f.get("jitter", {})
	if float(jit.get("gap", 0.0)) > 0.0 or float(jit.get("speed", 0.0)) > 0.0:
		parts.append("varies +/- %s m, %s m/s" % [MapStyle.trim(float(jit.get("gap", 0.0))), MapStyle.trim(float(jit.get("speed", 0.0)))])
	for b: Dictionary in f.behaviours:
		var who := ""
		if b.has("only"):
			var ns := PackedStringArray()
			for n: Variant in b.only:
				ns.append("#%d" % int(n))
			who = " (%s)" % ", ".join(ns)
		elif b.has("every"):
			who = " (every %d%s)" % [int(b.every), ", from #%d" % int(b.get("offset", 0)) if int(b.get("offset", 0)) > 0 else ""]
		match String(b.type):
			"weave":
				parts.append("weaves %s/%s every %s" % [MapStyle.lane_name(int(b.lanes[0])), MapStyle.lane_name(int(b.lanes[1])), MapStyle.secs(float(b.period))] + who)
			"brake_wave":
				parts.append("brakes to %s m/s at %s for %s" % [MapStyle.trim(float(b.to_speed)), MapStyle.secs(float(b.start)), MapStyle.secs(float(b.hold))] + who)
			"speed_zone":
				parts.append("%s m/s from %s to %s" % [MapStyle.trim(float(b.speed)), MapStyle.metres(float(b.from)), MapStyle.metres(float(b.to))] + who)
			"swerve":
				if b.has("warn"): parts.append(LevelSideways.words(b) + who); continue       # a signalled swerve (behaviours/sideways.gd)
				var back := " and back at %s" % MapStyle.metres(float(b.back_at)) if float(b.get("back_at", -1.0)) >= 0.0 else ""
				parts.append("swerves to %s at %s%s" % [MapStyle.lane_name(int(b.to_lane)), MapStyle.metres(float(b.at)), back] + who)
			"take_ramp":
				parts.append("takes ramp '%s'" % b.ramp + who)
			"wreck_at":
				parts.append("wrecks at %s" % MapStyle.metres(float(b.at)) + who)
			"take_exit":
				parts.append("takes exit '%s'" % b.exit + who)
			"slide_wide": parts.append(LevelSlide.words(b) + who)       # (behaviours/slide_wide.gd)
			"leaves": parts.append(LevelHold.words(b) + who)       # (behaviours/leave_after_hold.gd)
			"lane_change", "cut_in", "swerve_round", "off_map": parts.append(LevelSideways.words(b) + who)       # (behaviours/sideways.gd)
			"queue":
				var lets := "goes on the green of '%s'" % b.signal if String(b.get("signal", "")) != "" else "never moves again"
				parts.append("queues at the stop line at %s, %s" % [MapStyle.metres(float(b.at)), lets] + who)
	if parts.is_empty() and not (f.kinds as Array).is_empty() and bool(LevelCatalog.vehicle(String(f.kinds[0])).get("fixture", false)):
		return "fixed: a roof to stand on, traffic passes under it"
	return "; ".join(parts) if not parts.is_empty() else "holds its lane"

# ---- legend and log ---------------------------------------------------------------

func _legend() -> void:
	part_title("Legend")
	var items: Array = []         # [draw callable(x, cy), text]
	var kinds := {}
	for f: Dictionary in def.data.flows:
		for k: Variant in f.get("kinds", []):
			kinds[String(k)] = true
	var kind_list := kinds.keys()
	kind_list.sort()
	for kind: String in kind_list:
		var built := MapStyle.kind_built(kind)
		items.append([func(x: float, cy: float) -> void:
			svg.rect(x, cy - 7.0, 34.0, 14.0, MapStyle.kind_color(kind), MapStyle.INK if built else MapStyle.PROBLEM, 1.0 if built else 1.6, "" if built else "4 3"),
			MapStyle.cap(MapStyle.kind_name(kind)) + ("" if built else " (not built yet)")])
	var types := {}
	for h: Dictionary in def.data.hazards:
		types[String(h.type)] = true
	var type_list := types.keys()
	type_list.sort()
	for type: String in type_list:
		var built := MapStyle.hazard_built(type)
		items.append([func(x: float, cy: float) -> void:
			MapStyle.hazard_symbol(svg, type, x + 9.0, cy, 18.0, MapStyle.STATE.active, not built),
			MapStyle.hazard_name(type) + ("" if built else " (not built yet)")])
	for state: String in ["off", "warn", "active"]:
		items.append([func(x: float, cy: float) -> void:
			svg.rect(x, cy - 6.0, 34.0, 12.0, MapStyle.STATE[state]),
			"Hazard %s" % MapStyle.STATE_WORD[state]])
	items.append_array([
		[func(x: float, cy: float) -> void:
			svg.rect(x, cy - 7.0, 34.0, 14.0, "#a7adb5", MapStyle.INK)
			svg.line(x + 2.0, cy - 6.0, x + 32.0, cy + 6.0, MapStyle.PROBLEM, 2.0)
			svg.line(x + 2.0, cy + 6.0, x + 32.0, cy - 6.0, MapStyle.PROBLEM, 2.0), "Wrecked vehicle"],
		[func(x: float, cy: float) -> void:
			svg.rect(x + 8.0, cy - 7.0, 26.0, 14.0, "#ffffff", MapStyle.PROBLEM, 1.8)
			svg.polygon(PackedVector2Array([Vector2(x, cy), Vector2(x + 6.0, cy - 6.0), Vector2(x + 6.0, cy + 6.0)]), MapStyle.PROBLEM), "Oncoming vehicle (drives toward the start)"],
		[func(x: float, cy: float) -> void:
			svg.rect(x, cy - 7.0, 34.0, 14.0, "none", MapStyle.FAINT, 1.0, "3 2"), "Live traffic (on a restart picture)"],
		[func(x: float, cy: float) -> void:
			svg.line(x + 17.0, cy - 9.0, x + 17.0, cy + 9.0, MapStyle.RUNNER, 3.0), "Three-star run (where it is)"],
		[func(x: float, cy: float) -> void:
			svg.line(x, cy, x + 34.0, cy, MapStyle.PAR, 2.0, "7 5"), "Two-star (par) pace"],
		[func(x: float, cy: float) -> void:
			svg.line(x, cy, x + 34.0, cy, MapStyle.SAFE_LINE, 3.0), "Safe line (intended route)"],
		[func(x: float, cy: float) -> void:
			svg.line(x, cy, x + 34.0, cy, MapStyle.FAST_LINE, 3.0), "Fast line (intended route)"],
		[func(x: float, cy: float) -> void:
			svg.line(x + 17.0, cy - 9.0, x + 17.0, cy + 9.0, MapStyle.CHECKPOINT, 3.0), "Start or checkpoint"],
		[func(x: float, cy: float) -> void:
			svg.line(x + 17.0, cy - 9.0, x + 17.0, cy + 9.0, MapStyle.CHECKPOINT, 3.0, "3 2"), "Checkpoint on Easy only"],
		[func(x: float, cy: float) -> void:
			MapStyle.chequer(svg, x + 10.0, cy - 8.0, 14.0, 16.0, 4.0), "Finish"],
		[func(x: float, cy: float) -> void:
			svg.line(x + 17.0, cy - 9.0, x + 17.0, cy + 9.0, MapStyle.EVENT, 2.0, "2 2"), "Event trigger"],
		[func(x: float, cy: float) -> void:
			MapStyle.star(svg, x + 17.0, cy, 8.0, MapStyle.MOMENT), "Moment the level is built around"],
		[func(x: float, cy: float) -> void:
			MapStyle.coin(svg, x + 17.0, cy, 5.0), "Coin"],
		[func(x: float, cy: float) -> void:
			MapStyle.pickup(svg, x + 17.0, cy, 6.0), "Pickup"],
		[func(x: float, cy: float) -> void:
			svg.rect(x + 4.0, cy - 6.0, 26.0, 12.0, "#7fd18b", MapStyle.INK), "Platform (safe to stand on)"],
		[func(x: float, cy: float) -> void:
			svg.rect(x + 4.0, cy - 6.0, 26.0, 12.0, "#f28b82", MapStyle.PROBLEM), "Deadly box"],
		[func(x: float, cy: float) -> void:
			svg.rect(x, cy - 7.0, 34.0, 14.0, MapStyle.GAP), "Gap in the road"],
		[func(x: float, cy: float) -> void:
			svg.polygon(PackedVector2Array([Vector2(x, cy + 6.0), Vector2(x + 34.0, cy + 6.0), Vector2(x + 34.0, cy - 6.0)]), MapStyle.RAMP, MapStyle.INK), "Ramp (rises to the right)"],
		[func(x: float, cy: float) -> void:
			svg.rect(x, cy - 3.0, 34.0, 6.0, MapStyle.WAIT), "Wait zone (Flow does not drop)"],
		[func(x: float, cy: float) -> void:
			svg.rect(x, cy - 7.0, 34.0, 14.0, MapStyle.SURFACE_FILL.ice), "Ice surface"],
		[func(x: float, cy: float) -> void:
			svg.circle(x + 17.0, cy, 6.0, "none", MapStyle.INK, 1.6)
			svg.line(x + 13.0, cy + 4.0, x + 21.0, cy - 4.0, MapStyle.INK, 1.6), "Vehicle gone (exit, gap, explosion)"],
	])
	var cols := 4
	var col_w := (WIDTH - 2.0 * MARGIN) / float(cols)
	var row_h := 26.0
	var rows := ceili(float(items.size()) / float(cols))
	y += 6.0
	svg.open("legend")
	for i in items.size():
		var c := i / rows
		var r := i % rows
		var x := MARGIN + col_w * float(c)
		var cy := y + row_h * float(r) + 10.0
		(items[i][0] as Callable).call(x, cy)
		svg.text(x + 44.0, cy + 5.0, MapSvg.fit(String(items[i][1]), 14.0, col_w - 52.0), 14.0, MapStyle.INK)
	svg.close()
	y += row_h * float(rows) + 18.0

## The plan's log without vehicles appearing, with each flow's pile-up
## folded into one line and the wreck that goes with each pile-up or overlap
## left out (the pile-up line says it).
func _log_entries() -> Array:
	var out: Array = []
	var piles := {}             # flow -> its summary entry
	for e: Dictionary in trace.log:
		var what := String(e.what)
		if what == "spawn":
			continue
		if what == "caution":
			# One line per flow: its vehicles stop for the hazard lights ahead.
			var cflow := "caution|" + String(e.id).get_slice("#", 0)
			if piles.has(cflow):
				piles[cflow].count = int(piles[cflow].count) + 1
			else:
				var c := e.duplicate()
				c.count = 1
				piles[cflow] = c
				out.append(c)
			continue
		if what == "stops":
			# One line per flow and stop line (LevelOncoming): its vehicles stop short of it.
			var sflow := "stops|%s|%s" % [String(e.id).get_slice("#", 0), e.get("why", "")]
			if piles.has(sflow):
				piles[sflow].count = int(piles[sflow].count) + 1
			else:
				var c := e.duplicate()
				c.count = 1
				piles[sflow] = c
				out.append(c)
			continue
		var why := String(e.get("why", ""))
		if what == "wreck" and (why.begins_with("ran into ") or (why.begins_with("hit by ") and why.contains("#"))):
			continue
		if what == "pileup":
			var flow := String(e.id).get_slice("#", 0)
			if piles.has(flow):
				var p: Dictionary = piles[flow]
				p.count = int(p.count) + 1
				p.until = float(e.t)
				continue
			var entry := e.duplicate()
			entry.count = 1
			entry.until = float(e.t)
			piles[flow] = entry
			out.append(entry)
			continue
		out.append(e)
	return out

## Everything in the plan's log that is not a vehicle appearing.
func _log() -> void:
	if trace == null:
		return
	var entries := _log_entries()
	for i in plan.checkpoints:
		if i == 0:
			continue
		for e: Dictionary in plan.restart_trace(i).log:
			if String(e.what) == "removed":
				var copy := e.duplicate()
				copy.restart = i
				entries.append(copy)
	part_title("What happens in the plan", "Everything the plan simulation records except vehicles appearing, in time order. Times are seconds since the start. A pile-up is a vehicle running into a wreck, the expected end of a crash. An overlap (red) is two driving vehicles in one place: a mistake in the level to fix.")
	if entries.is_empty():
		svg.text(MARGIN, y + 16.0, "Nothing: no wrecks, no vehicles leave, no events.", 14.0, MapStyle.MUTED)
		y += 30.0
		return
	var cap := 90
	var lines := PackedStringArray()
	var colors := PackedStringArray()
	var marks: Array[bool] = []
	for e: Dictionary in entries.slice(0, cap):
		lines.append(_log_line(e))
		var what := String(e.what)
		colors.append(MapStyle.PROBLEM if what == "overlap" else (MapStyle.EVENT if what == "event" else MapStyle.INK))
		marks.append(what == "overlap")
	if entries.size() > cap:
		lines.append("... and %d more" % (entries.size() - cap))
		colors.append(MapStyle.MUTED)
		marks.append(false)
	var cols := 2
	var col_w := (WIDTH - 2.0 * MARGIN) / float(cols)
	var rows := ceili(float(lines.size()) / float(cols))
	svg.open("plan-log")
	for i in lines.size():
		var x := MARGIN + col_w * float(i / rows)
		var yy := y + 18.0 + 20.0 * float(i % rows)
		if marks[i]:
			svg.rect(x - 4.0, yy - 15.0, col_w - 8.0, 20.0, "#fdecea", MapStyle.PROBLEM, 1.0)
		var parts := lines[i].split("\t", true, 1)
		if parts.size() == 2:
			svg.text(x + 50.0, yy, parts[0], 14.0, colors[i], "end")
			svg.text(x + 62.0, yy, MapSvg.fit(parts[1], 14.0, col_w - 74.0), 14.0, colors[i])
		else:
			svg.text(x + 62.0, yy, lines[i], 14.0, colors[i])
	svg.close()
	y += 20.0 * float(rows) + 16.0

func _log_line(e: Dictionary) -> String:
	var t := float(e.t)
	var id := String(e.id)
	var why := String(e.get("why", ""))
	if LevelSideways.log_line(self, e) != "": return LevelSideways.log_line(self, e)       # sideways moves (behaviours/sideways.gd)
	match String(e.what):
		"wreck":
			return "%.1f s\tWreck: %s, %s" % [t, vehicle_words(id, t), _why_words(why)]
		"gone":
			return "%.1f s\tGone: %s, %s" % [t, vehicle_words(id, t), _why_words(why)]
		"warn":
			return "%.1f s\tHazard lights: %s, a wreck at %s" % [t, vehicle_words(id, t), MapStyle.secs(float(e.get("until", t)))]
		"caution":
			return "%.1f s\tFlow '%s': %d vehicle%s behind the hazard lights slow down and stop short of them" % [
				t, id.get_slice("#", 0), int(e.get("count", 1)), "" if int(e.get("count", 1)) == 1 else "s"]
		"explode":
			return "%.1f s\tExplosion: %s blows up" % [t, vehicle_words(id, t)]
		"pileup":
			if int(e.get("count", 1)) > 1:
				return "%.1f s\tPile-up in flow '%s': %d vehicles run into the wreck ahead, until %s (first: %s)" % [
					t, id.get_slice("#", 0), int(e.count), MapStyle.secs(float(e.until)), vehicle_words(id, t)]
			return "%.1f s\tPile-up: %s %s" % [t, vehicle_words(id, t), _why_words(why)]
		"overlap":
			return "%.1f s\tOVERLAP, a level mistake: %s %s (two driving vehicles in one place)" % [t, vehicle_words(id, t), _why_words(why)]
		"event":
			var ev := def.find("events", id)
			return "%.1f s\tEvent '%s' %s: %s" % [t, id, MapStyle.trigger_text(ev), MapStyle.actions_text(ev, def)]
		# Oncoming traffic and its crashes (LevelOncoming).
		"horn":
			if e.has("from"):
				return "%.1f s\tHorn and headlights: %s, from %s to %s (%s)" % [t, vehicle_words(id, t), MapStyle.secs(float(e.from)), MapStyle.secs(float(e.until)), why]
		"jink":
			return "%.1f s\tSwings out of its lane: %s (%s)" % [t, vehicle_words(id, t), why]
		"headon":
			return "%.1f s\tHead-on '%s' at %s: %s %s" % [t, e.get("hazard", ""), MapStyle.metres(float(e.get("s", 0.0))), vehicle_words(id, t), why]
		"stops":
			return "%.1f s\tFlow '%s': %d vehicle%s told to stop short, %s" % [t, id.get_slice("#", 0), int(e.get("count", 1)), "" if int(e.get("count", 1)) == 1 else "s", why]
		"slide":
			if why.begins_with("slides wide"): return "%.1f s\tLoses the bend: %s %s and leaves the map" % [t, vehicle_words(id, t), why]       # (behaviours/slide_wide.gd)
			return "%.1f s\tLeaves its lane and slides across the road: %s (%s)" % [t, id, why]
		"broadside":
			return "%.1f s\tBroadside '%s': %s stands across the road at %s" % [t, why, id, MapStyle.metres(float(e.get("s", 0.0)))]
		"cleared":
			return "%.1f s\tTaken out: %s, %s" % [t, id, why]
		"removed":
			var sec: Dictionary = plan.sections[int(e.restart)]
			return "%.1f s\tRestart at '%s': %s taken out (%s)" % [t, sec.id, vehicle_words(id, t, plan.restart_trace(int(e.restart))), _why_words(why)]
	return "%.1f s\t%s %s %s" % [t, e.what, id, why]

## The simulation's reasons in plain words.
func _why_words(why: String) -> String:
	if why.begins_with("wreck_at "):
		return "its driver is lost at %s" % MapStyle.metres(float(why.get_slice(" ", 1)))
	if why == "event":
		return "wrecked by an event"
	if why.begins_with("hit by "):
		var by := why.substr(7)
		return "hit by %s" % vehicle_words(by, 0.0) if by.contains("#") else "hit by hazard '%s'" % by
	if why.begins_with("ran into "):
		return "ran into %s" % vehicle_words(why.substr(9), 0.0)
	if why.begins_with("hit "):
		return "ran into hazard '%s'" % why.substr(4)
	if why.begins_with("explosion of "):
		return "caught in the explosion of %s" % vehicle_words(why.substr(13), 0.0)
	if why.begins_with("left by exit "):
		return "leaves by exit '%s'" % why.substr(13)
	if why.begins_with("fell into gap "):
		return "falls into gap '%s'" % why.substr(14)
	if why.begins_with("runs into "):
		return "runs into %s" % vehicle_words(why.substr(10), 0.0)
	if why.begins_with("in the way of "):
		return "it was where the start vehicle goes"
	return why
