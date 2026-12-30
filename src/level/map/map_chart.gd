## Distance along the road against plan time: one line per vehicle, the
## three-star reference line in bold, the par pace dashed, hazards as bars at
## their distance showing when they are active, checkpoints and the finish as
## horizontal lines. Where a vehicle's line crosses the reference line, the
## three-star run is level with that vehicle: this is where a designer sees
## which roof meets which, and when.
class_name MapChart
extends RefCounted

const SAMPLE := 3               # draw every 3rd frame of the trace (0.3 s)
## A vehicle's line is drawn strong only within this many metres of the
## three-star run; elsewhere it is faint, so the meetings stand out.
const NEAR := 70.0
const FONT := 13.0

var m: LevelMap
var svg: MapSvg
var def: LevelDef
var plan: LevelPlan
var tr: LevelTrace
var box := Rect2()
var t_max := 60.0
var s_lo := 0.0
var s_hi := 100.0

func _init(p_map: LevelMap) -> void:
	m = p_map
	svg = m.svg
	def = m.def
	plan = m.plan
	tr = m.trace
	t_max = minf(ceilf(maxf(plan.par * 1.08, plan.fast + 5.0) / 5.0) * 5.0, tr.end_time())
	s_lo = maxf(plan.start_at - 40.0, -LevelPlan.BEHIND)
	s_hi = plan.finish_at + 40.0

func px(t: float, s: float) -> Vector2:
	return Vector2(box.position.x + t / t_max * box.size.x, box.end.y - (s - s_lo) / (s_hi - s_lo) * box.size.y)

func draw() -> void:
	m.part_title("Time and distance: where every vehicle is, second by second",
		"Across: seconds since the start. Up: distance along the road. Each thin line is one vehicle, coloured by the lane its flow drives in, strong within %s of the three-star run and faint elsewhere (dashed: a restart's own vehicles). Where a vehicle's line crosses the red line, a three-star run is level with it. Hazard bars show when each hazard is active (red) or warning (amber). An orange band is a fire front where a three-star run has it (a slower run starts it later); a star is a fuel tanker's blast. X: a wreck; circle: a vehicle leaves; numbered dots: the moments above." % MapStyle.metres(NEAR))
	var run := plan.finish_at - plan.start_at
	var h := clampf(run * 0.8, 560.0, 980.0)
	m.y += 26.0
	box = Rect2(LevelMap.MARGIN + 62.0, m.y, LevelMap.WIDTH - 2.0 * LevelMap.MARGIN - 62.0 - 190.0, h)
	_lane_key()
	svg.open("time-chart")
	svg.rect(box.position.x, box.position.y, box.size.x, box.size.y, "#fbfcfd", "#c9ced4")
	_grid()
	_marks()
	_hazards()
	_fronts()
	_traffic()
	_restart_traffic()
	_log_marks()
	_paces()
	_coins()
	_events_and_moments()
	svg.close()
	m.y = box.end.y + 48.0

func _lane_key() -> void:
	var x := box.position.x
	var y := box.position.y - 12.0
	svg.line(x, y - 4.0, x + 26.0, y - 4.0, MapStyle.RUNNER, 4.0)
	x += 32.0 + svg.text(x + 32.0, y, "three-star run (%s)" % MapStyle.secs(plan.fast), 13.0, MapStyle.INK) + 22.0
	svg.line(x, y - 4.0, x + 26.0, y - 4.0, MapStyle.PAR, 2.0, "9 6")
	x += 32.0 + svg.text(x + 32.0, y, "two-star pace (par %s)" % MapStyle.secs(plan.par), 13.0, MapStyle.INK) + 22.0
	x += svg.text(x, y, "Vehicle lines, by the lane their flow drives in:", 13.0, MapStyle.MUTED) + 10.0
	for l: int in def.all_lanes():
		svg.line(x, y - 4.0, x + 22.0, y - 4.0, MapStyle.lane_color(l), 3.0)
		x += 28.0 + svg.text(x + 26.0, y, def.lane_name(l), 13.0, MapStyle.INK) + 8.0

func _grid() -> void:
	var t := 0.0
	while t <= t_max + 0.01:
		var p := px(t, s_lo)
		svg.line(p.x, box.position.y, p.x, box.end.y, "#e6e9ed" if fmod(t, 10.0) != 0.0 else "#d3d8de", 1.0)
		if fmod(t, 5.0) == 0.0:
			svg.text(p.x, box.end.y + 18.0, "%d s" % int(t), 12.0, MapStyle.MUTED, "middle")
		t += 5.0
	var step := 50.0 if s_hi - s_lo <= 900.0 else 100.0
	var s := ceilf(s_lo / step) * step
	while s <= s_hi:
		var p := px(0.0, s)
		svg.line(box.position.x, p.y, box.end.x, p.y, "#e6e9ed", 1.0)
		svg.text(box.position.x - 6.0, p.y + 4.0, MapStyle.metres(s), 12.0, MapStyle.MUTED, "end")
		s += step
	svg.text(box.position.x + box.size.x * 0.5, box.end.y + 38.0, "seconds since the start", 13.0, MapStyle.MUTED, "middle")

func _marks() -> void:
	for i in def.data.sections.size():
		var sec: Dictionary = def.data.sections[i]
		var y := px(0.0, float(sec.at)).y
		var cp := plan.checkpoints.has(i)
		svg.open("chart-section-" + MapSvg.safe_id(String(sec.id)))
		svg.line(box.position.x, y, box.end.x, y, MapStyle.CHECKPOINT, 1.5, "" if cp else "6 4")
		svg.text(box.end.x + 8.0, y + 4.0, "Start" if i == 0 else ("checkpoint '%s'" % sec.id if cp else "section '%s'" % sec.id), FONT, MapStyle.CHECKPOINT)
		svg.close()
	var fy := px(0.0, plan.finish_at).y
	svg.open("chart-finish")
	svg.line(box.position.x, fy, box.end.x, fy, MapStyle.INK, 2.0)
	svg.text(box.end.x + 8.0, fy + 4.0, "Finish", FONT, MapStyle.INK)
	svg.close()
	for g: Dictionary in def.data.road.gaps:
		var ya := px(0.0, float(g.to)).y
		var yb := px(0.0, float(g.from)).y
		svg.rect(box.position.x, ya, box.size.x, maxf(yb - ya, 2.0), MapStyle.GAP, "", 1.0, "", "", 'opacity="0.18"')
		svg.text(box.end.x + 8.0, (ya + yb) * 0.5 + 4.0, "gap '%s'" % g.id, FONT, MapStyle.INK)

## Each hazard: a thin line at its distance, thick where it is warning or active.
func _hazards() -> void:
	var label_ys: Array[float] = []
	for h: Dictionary in plan.hazards:
		var at := float(h.at)
		if at < s_lo or at > s_hi:
			continue
		var y := px(0.0, at).y
		if LevelCatalog.HAZARDS[String(h.type)].effect == "front":
			continue             # it moves: drawn by _fronts()
		svg.open("chart-hazard-" + MapSvg.safe_id(String(h.id)))
		svg.line(box.position.x, y, box.end.x, y, MapStyle.STATE.off, 1.0, "2 3")
		var run_state := ""
		var run_from := 0.0
		for i in tr.frames.size() + 1:
			var f: Dictionary = tr.frames[mini(i, tr.frames.size() - 1)]
			var t := float(f.t)
			var state := String(f.hazards.get(h.id, "off")) if i < tr.frames.size() and t <= t_max else ""
			if state != run_state:
				if run_state == "warn" or run_state == "active":
					var a := px(run_from, at)
					var b := px(minf(t, t_max), at)
					svg.rect(a.x, y - (4.0 if run_state == "active" else 2.5), maxf(b.x - a.x, 1.5), 8.0 if run_state == "active" else 5.0, MapStyle.STATE[run_state])
				run_state = state
				run_from = t
			if t > t_max:
				break
		var ly := y + 4.0
		for o in label_ys:
			if absf(o - ly) < 15.0:
				ly = o + 15.0
		label_ys.append(ly)
		svg.text(box.end.x + 8.0, ly, MapSvg.fit("%s '%s'" % [MapStyle.hazard_name(String(h.type)).to_lower(), h.id], FONT, 180.0), FONT, MapStyle.STATE.active)
		svg.close()

## A chain front (LevelFire): its line second by second, as a three-star run
## has it, and the rear of the burning stretch behind it. Everything between
## the two burns.
func _fronts() -> void:
	for h: Dictionary in plan.hazards:
		var kit: Dictionary = LevelCatalog.HAZARDS[String(h.type)]
		if String(kit.effect) != "front":
			continue
		var depth := float(h.params.get("depth", kit.params.depth))
		var speed := float(h.params.get("front_speed", kit.params.front_speed))
		var line := PackedVector2Array()
		var rear := PackedVector2Array()
		for f: Dictionary in tr.frames:
			var fr: Dictionary = f.get("fronts", {})
			if float(f.t) > t_max or not fr.has(String(h.id)):
				continue
			var at := float(fr[String(h.id)])
			if at >= s_lo and at <= s_hi:
				line.append(px(float(f.t), at))
			if at - depth >= s_lo and at - depth <= s_hi:
				rear.append(px(float(f.t), at - depth))
		if line.size() < 2:
			continue
		svg.open("chart-front-" + MapSvg.safe_id(String(h.id)))
		var band := PackedVector2Array(line)
		for i in rear.size():
			band.append(rear[rear.size() - 1 - i])
		if rear.size() >= 2:
			svg.polygon(band, MapStyle.FIRE_FILL)
			svg.polyline(rear, MapStyle.FIRE, 1.2, "4 3")
		svg.polyline(line, "#ffffff", 6.0)
		svg.polyline(line, MapStyle.FIRE, 3.5)
		var mid := line[int(float(line.size()) * 0.72)]       # below the line, where no vehicle is left
		svg.text(mid.x + 10.0, mid.y + 22.0, "fire front '%s': %d m/s, the %d m behind it burn" % [h.id, roundi(speed), roundi(depth)], FONT, MapStyle.FIRE, "start", true)
		svg.close()

## Every vehicle of the live plan, grouped by flow.
func _traffic() -> void:
	var paths := _paths(tr)
	for f: Dictionary in def.data.flows:
		svg.open("flow-" + MapSvg.safe_id(String(f.id)))
		if not bool(f.get("restart_only", false)):
			_flow_lines(f, paths, "")
		svg.close()
	# What the plan keeps on the road that is not traffic (a landed container): a thick line
	# at its place, from the moment it is there.
	for id: String in paths:
		var pts: Array = paths[id]
		if not bool(LevelCatalog.VEHICLES.get(String(pts[0][3]), {}).get("prop", false)):
			continue
		var line := PackedVector2Array()
		for p: Array in pts:
			if float(p[1]) >= s_lo and float(p[1]) <= s_hi:
				line.append(px(float(p[0]), float(p[1])))
		if line.size() >= 2:
			svg.open("vehicle-" + MapSvg.safe_id(id.replace("#", "-")))
			svg.polyline(line, MapStyle.INK, 3.0)
			svg.close()

## Restart-only vehicles (a checkpoint's start vehicle and those beside it),
## from each restart there, dashed.
func _restart_traffic() -> void:
	for i in plan.checkpoints:
		if i == 0:
			continue
		var paths := _paths(plan.restart_trace(i))
		var sec: Dictionary = plan.sections[i]
		for f: Dictionary in def.data.flows:
			if bool(f.get("restart_only", false)) and String(f.section) == String(sec.id):
				svg.open("flow-" + MapSvg.safe_id(String(f.id)))
				_flow_lines(f, paths, "6 4")
				svg.close()

func _flow_lines(f: Dictionary, paths: Dictionary, dash: String) -> void:
	var color := MapStyle.lane_color(int(f.lane))
	var keys := paths.keys().filter(func(id: String) -> bool: return id.get_slice("#", 0) == String(f.id))
	keys.sort_custom(func(a: String, b: String) -> bool: return int(a.get_slice("#", 1)) < int(b.get_slice("#", 1)))
	for id: String in keys:
		var pts: Array = paths[id]
		var kind := String(pts[0][3])
		var built := MapStyle.kind_built(kind)
		var vid := "vehicle-" + MapSvg.safe_id(id.replace("#", "-"))
		var part := 0
		for seg: Array in _segments(pts):
			var line := PackedVector2Array()
			for p: Array in seg[1]:
				line.append(px(float(p[0]), float(p[1])))
			var off := bool(seg[0])
			var d := dash if built else "5 3"
			if off:
				d = "2 3"
			svg.open(vid if part == 0 else "%s-%d" % [vid, part + 1])
			svg.raw('<g opacity="0.22">')
			svg.polyline(line, color, 1.0, d)
			svg.raw("</g>")
			# The stretch near the three-star run, strong.
			var near := PackedVector2Array()
			for p: Array in seg[1]:
				var t := float(p[0])
				if t <= plan.fast + 1.0 and absf(float(p[1]) - plan.ref_s(t)) <= NEAR:
					near.append(px(t, float(p[1])))
				else:
					if near.size() >= 2:
						svg.polyline(near, color, 1.0 if off else 1.8, d)
					near = PackedVector2Array()
			if near.size() >= 2:
				svg.polyline(near, color, 1.0 if off else 1.8, d)
			svg.close()
			part += 1

## For one trace: vehicle id -> [[t, s, off, kind], ...] within the chart.
func _paths(trace: LevelTrace) -> Dictionary:
	var out := {}
	for i in range(0, trace.frames.size()):
		var f: Dictionary = trace.frames[i]
		var t := float(f.t)
		if t > t_max + 0.01:
			break
		var keep := i % SAMPLE == 0
		for v: Dictionary in f.vehicles:
			var id := String(v.id)
			if not out.has(id):
				out[id] = []
			# Every 3rd frame, and always the first two, so a vehicle that is
			# there only briefly still gets a line.
			if keep or (out[id] as Array).size() < 2:
				out[id].append([t, float(v.s), bool(v.get("off", false)), String(v.kind)])
	return out

## Splits a vehicle's points into runs on and off the road, cut to the chart's distance range.
func _segments(pts: Array) -> Array:
	var out: Array = []
	var cur: Array = []
	var cur_off := false
	for i in pts.size():
		var p: Array = pts[i]
		var s := float(p[1])
		var inside := s >= s_lo and s <= s_hi
		if not inside:
			if not cur.is_empty() and i > 0:
				var q: Array = pts[i - 1]
				var edge := s_hi if s > s_hi else s_lo
				var u := (edge - float(q[1])) / (s - float(q[1]))
				cur.append([lerpf(float(q[0]), float(p[0]), u), edge])
				out.append([cur_off, cur])
				cur = []
			continue
		if cur.is_empty() and i > 0:
			var q: Array = pts[i - 1]
			var qs := float(q[1])
			if qs < s_lo or qs > s_hi:
				var edge := s_hi if qs > s_hi else s_lo
				var u := (edge - qs) / (s - qs)
				cur.append([lerpf(float(q[0]), float(p[0]), u), edge])
		if not cur.is_empty() and bool(p[2]) != cur_off:
			cur.append([float(p[0]), s])
			out.append([cur_off, cur])
			cur = [[float(p[0]), s]]
		elif cur.is_empty():
			cur.append([float(p[0]), s])
		else:
			cur.append([float(p[0]), s])
		cur_off = bool(p[2])
	if cur.size() >= 2:
		out.append([cur_off, cur])
	return out.filter(func(seg: Array) -> bool: return (seg[1] as Array).size() >= 2)

## Wrecks, pile-ups, overlaps and vehicles gone, where they happen.
func _log_marks() -> void:
	for e: Dictionary in tr.log:
		var what := String(e.what)
		var t := float(e.t)
		if t > t_max or not ["wreck", "pileup", "overlap", "gone", "explode"].has(what):
			continue
		var s := NAN
		for j in [tr.index_at(t), tr.index_at(t) - 1, tr.index_at(t) - 2]:
			if j >= 0 and tr.frames[j].by_id.has(e.id):
				s = float(tr.frames[j].by_id[e.id].s)
				break
		if is_nan(s) or s < s_lo or s > s_hi:
			continue
		var p := px(t, s)
		match what:
			"wreck", "pileup":
				svg.line(p.x - 5.0, p.y - 5.0, p.x + 5.0, p.y + 5.0, MapStyle.INK, 2.2)
				svg.line(p.x - 5.0, p.y + 5.0, p.x + 5.0, p.y - 5.0, MapStyle.INK, 2.2)
			"overlap":
				svg.circle(p.x, p.y, 8.0, "none", MapStyle.PROBLEM, 2.5)
				svg.text(p.x + 10.0, p.y - 6.0, "overlap", 12.0, MapStyle.PROBLEM, "start", true)
			"explode":
				MapStyle.star(svg, p.x, p.y, 8.0, MapStyle.STATE.warn, MapStyle.PROBLEM)
			"gone":
				svg.circle(p.x, p.y, 4.5, "#ffffff", MapStyle.INK, 1.4)
				svg.line(p.x - 3.0, p.y + 3.0, p.x + 3.0, p.y - 3.0, MapStyle.INK, 1.4)

func _paces() -> void:
	var a := px(0.0, plan.start_at)
	var b := px(plan.par, plan.finish_at)
	svg.line(a.x, a.y, b.x, b.y, MapStyle.PAR, 2.0, "9 6", "chart-par-pace")
	var ref := PackedVector2Array()
	var t := 0.0
	while t < plan.fast:
		ref.append(px(t, plan.ref_s(t)))
		t += 0.5
	ref.append(px(plan.fast, plan.finish_at))
	svg.polyline(ref, "#ffffff", 7.0)
	svg.polyline(ref, MapStyle.RUNNER, 4.0, "", "chart-three-star-line")

## Riding coins: a coin on its vehicle's line where the three-star run is level with the coin.
func _coins() -> void:
	for c: Dictionary in def.data.coins:
		if not c.has("flow"):
			continue
		var vid := "%s#%d" % [c.flow, int(c.index)]
		var src := tr
		var f := def.find("flows", String(c.flow))
		if bool(f.get("restart_only", false)):
			var sec := def.section_index(String(f.get("section", "")))
			if plan.checkpoints.has(sec):
				src = plan.restart_trace(sec)
		# Where the three-star run comes closest to the coin.
		var at := Vector2(NAN, NAN)
		var best := INF
		for frame: Dictionary in src.frames:
			var t := float(frame.t)
			if t > minf(plan.fast, t_max):
				break
			if not frame.by_id.has(vid):
				continue
			var v: Dictionary = frame.by_id[vid]
			var s := float(v.s) + float(LevelCatalog.vehicle(String(v.kind)).length) * 0.5 + float(c.ahead)
			var d := absf(s - plan.ref_s(t))
			if d < best and s >= s_lo and s <= s_hi:
				best = d
				at = Vector2(t, s)
		if is_nan(at.x):
			continue
		var p := px(at.x, at.y)
		MapStyle.coin(svg, p.x, p.y, 4.5, "coin-" + MapSvg.safe_id(String(c.id)))

func _events_and_moments() -> void:
	var seen := {}
	for e: Dictionary in tr.log:
		if String(e.what) != "event" or seen.has(e.id) or float(e.t) > t_max:
			continue
		seen[e.id] = true
		var p := px(float(e.t), plan.ref_s(float(e.t)))
		svg.open("chart-event-" + MapSvg.safe_id(String(e.id)))
		svg.polygon(PackedVector2Array([Vector2(p.x, p.y - 7.0), Vector2(p.x + 7.0, p.y), Vector2(p.x, p.y + 7.0), Vector2(p.x - 7.0, p.y)]), MapStyle.EVENT, "#ffffff", 1.5)
		svg.text(p.x + 10.0, p.y + 16.0, "event '%s'" % e.id, 12.0, MapStyle.EVENT, "start", true)
		svg.close()
	for mo: Dictionary in m.moments:
		var t := float(mo.t)
		var p := px(t, plan.ref_s(t))
		var dx := -14.0 if int(mo.restart) > 0 else 0.0
		svg.circle(p.x + dx, p.y - 14.0, 9.0, MapStyle.MOMENT, "#ffffff", 1.5)
		svg.text(p.x + dx, p.y - 10.0, str(int(mo.number)), 11.0, "#ffffff", "middle")
