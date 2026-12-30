## Colours, plain-English names and the small symbols of the level map, kept
## in one place so every part of the sheet uses the same ones and the legend
## can show them all.
class_name MapStyle
extends RefCounted

const INK := "#1d2430"
const MUTED := "#5f6b7a"
const FAINT := "#9aa3ae"
const PAPER := "#ffffff"
const PANEL := "#f4f6f8"
const ROAD := "#585f69"
const ROAD_EDGE := "#2f343b"
const LANE_MARK := "#d9dde2"
const GAP := "#10141a"
const CHECKPOINT := "#1e8e3e"
const START := "#1e8e3e"
const FINISH := INK
const EVENT := "#7b3fbf"
const MOMENT := "#0b6fb8"
const COIN := "#f2b705"
const COIN_EDGE := "#9a7400"
const PICKUP := "#00a3a3"
const WAIT := "#5b8def"
const RUNNER := "#d4281c"
const SAFE_LINE := "#1aa34a"
const FAST_LINE := "#ff7a00"
const PAR := "#3b4350"
const PROBLEM := "#c5221f"
const RAMP := "#e8c547"
const EXIT := "#8d99a6"

## Hazard states as the plan reports them.
const STATE := {"off": "#9aa3ae", "warn": "#f29900", "active": "#d93025"}
const STATE_WORD := {"off": "off", "warn": "warning", "active": "active"}

const SURFACE_FILL := {"asphalt": ROAD, "ice": "#8fc7e8", "metal_grating": "#7d8794"}
const SURFACE_NAME := {"asphalt": "asphalt", "ice": "ice", "metal_grating": "metal grating"}

## One colour per vehicle kind; the box text is white on the darker ones.
const KIND_COLOR := {
	"van": "#3d6fb0", "carrier": "#f28e2b", "tanker": "#8c6d55", "fuel_tanker": "#d9443f",
	"flatbed": "#4fb0a8", "sweeper": "#e9c43a", "dump_truck": "#a86ea0", "double_trailer": "#f5a3b0",
	"bus": "#4f9a46", "crane_truck": "#a89f99", "ramp_truck": "#8ccf7b", "boost_truck": "#c9558f",
}
const KIND_NAME := {
	"van": "box van", "carrier": "car carrier", "tanker": "tanker", "fuel_tanker": "fuel tanker",
	"flatbed": "flatbed", "sweeper": "sweeper", "dump_truck": "dump truck", "double_trailer": "double trailer",
	"bus": "bus", "crane_truck": "crane truck", "ramp_truck": "ramp truck", "boost_truck": "boost truck",
}

## Lines on the time chart are coloured by the lane their flow drives in.
const LANE_COLORS := ["#1f6fd1", "#139c8c", "#8e44ad", "#b8860b", "#c2185b", "#5d4037", "#00838f", "#546e7a"]

## What a timed hazard's active time is called in plain words.
## A fire front on the chart: its line, and the burning stretch behind it.
const FIRE := "#d9480f"
const FIRE_FILL := "#ffd8a8"
const ACTIVE_WORD := {
	"barrier_arm": "down", "falling_container": "falling", "falling_object": "falling", "swinging_hammer": "swinging",
	"laser_gate": "on", "crusher_press": "shut", "flame_jet": "burning", "wind_gust": "blowing",
	"magnet_crane": "lifting", "power_cut": "cut", "moving_road": "moving",
	"laser": "on", "drop": "landing", "wrecking_ball": "swinging",
}

static func lane_color(lane: int) -> String:
	return LANE_COLORS[posmod(lane, LANE_COLORS.size())]

static func kind_color(kind: String) -> String:
	return KIND_COLOR.get(kind, "#777777")

static func kind_name(kind: String) -> String:
	return KIND_NAME.get(kind, kind.replace("_", " "))

static func kind_built(kind: String) -> bool:
	return bool(LevelCatalog.vehicle(kind).get("built", true))

static func hazard_built(type: String) -> bool:
	return bool(LevelCatalog.HAZARDS.get(type, {}).get("built", true))

## Black or white, whichever reads better on a fill colour.
static func text_on(fill: String) -> String:
	var c := Color.html(fill)
	return INK if c.r * 0.299 + c.g * 0.587 + c.b * 0.114 > 0.6 else "#ffffff"

static func hazard_name(type: String) -> String:
	var s := type.replace("_", " ")
	return s.substr(0, 1).to_upper() + s.substr(1)

static func cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s

# ---- numbers and words ---------------------------------------------------------

## "1,400 m"
static func metres(v: float) -> String:
	return "%s m" % thousands(roundi(v))

static func thousands(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out

## A number without a needless ".0": 18, 2.5.
static func trim(v: float) -> String:
	return str(int(v)) if v == floorf(v) else "%s" % snappedf(v, 0.01)

## "12.3 s"
static func secs(v: float) -> String:
	return "%.1f s" % v

## "lane L1", "lanes L1-L3", "lanes L1, L3" (lanes count from 1 on the left)
## The names of the lanes of the level being drawn (LevelMap sets it): an
## upper road's lanes are not "L0" and "L-1".
static var lane_names := {}

static func lane_name(lane: int) -> String:
	return String(lane_names.get(lane, "L%d" % lane))

static func lanes_text(list: Array) -> String:
	var ls: Array[int] = []
	for l: Variant in list:
		ls.append(int(l))
	ls.sort()
	if ls.size() == 1:
		return "lane %s" % lane_name(ls[0])
	var run := true
	for i in range(1, ls.size()):
		run = run and ls[i] == ls[i - 1] + 1
	if run and ls.size() > 2:
		return "lanes %s-%s" % [lane_name(ls[0]), lane_name(ls[-1])]
	var parts := PackedStringArray()
	for l in ls:
		parts.append(lane_name(l))
	return "lanes " + ", ".join(parts)

## "3.0 s cycle, 1.2 s down, 0.8 s warning" or "fixed".
static func cycle_text(h: Dictionary) -> String:
	var spec: Dictionary = LevelCatalog.HAZARDS.get(String(h.get("type", "")), {})
	var period := float(h.get("period", 0.0))
	if period <= 0.0:
		if bool(spec.get("timed", false)):
			return "fired by an event, %s warning" % secs(float(h.get("warn", 0.0)))
		return "always there"
	var word: String = ACTIVE_WORD.get(String(h.type), "active")
	var out := "%s cycle, %s %s" % [secs(period), secs(float(h.active)), word]
	if float(h.get("phase", 0.0)) != 0.0:
		out += ", first at %s" % secs(float(h.phase))
	return out

## A vehicle as a person would say it: "box van mid #0".
static func vehicle_text(v: Dictionary) -> String:
	return "%s %s #%d" % [kind_name(String(v.get("kind", ""))), v.get("flow", ""), int(v.get("k", 0))]

## A trigger in words.
static func trigger_text(e: Dictionary) -> String:
	var w: Dictionary = e.get("trigger", {})
	match String(w.get("type", "")):
		"player_passes":
			return "when the runner passes %s%s" % [metres(float(w.at)), " in lane %s" % lane_name(int(w.lane)) if w.has("lane") else ""]
		"finish":
			return "at the finish"
		"time":
			if def_first_section(e):
				return "at the start" if float(w.t) == 0.0 else "at %s" % secs(float(w.t))
			return "%s after section '%s' starts" % [secs(float(w.t)), e.get("section", "")]
		"vehicle_enters":
			return "when a vehicle of '%s' enters %s to %s" % [w.flow, metres(float(w.from)), metres(float(w.to))]
	return "with no trigger"

## Is the event in the level's first section? Set by LevelMap before drawing.
static var first_section := ""

static func def_first_section(e: Dictionary) -> bool:
	return String(e.get("section", "")) == first_section

## The actions of an event in words, joined by "; ".
static func actions_text(e: Dictionary, def: LevelDef) -> String:
	var parts := PackedStringArray()
	for a: Dictionary in e.get("actions", []):
		match String(a.get("type", "")):
			"spawn":
				parts.append("starts traffic '%s'" % a.flow)
			"wreck":
				var idx := int(a.get("index", -1))
				var lights := ", after %s of hazard lights" % secs(float(a.get("warn", 1.2)))
				if float(a.get("ahead", -1.0)) >= 0.0:
					parts.append("wrecks the nearest '%s' vehicle at least %d m ahead of the runner%s; the ones behind it stop" % [a.flow, int(a.ahead), lights])
				else:
					parts.append(("wrecks all of '%s'" % a.flow if idx < 0 else "wrecks '%s' #%d" % [a.flow, idx]) + lights)
			"lift":
				parts.append("raises lift bridge '%s'" % a.target)
			"speed":
				parts.append("all traffic %s m/s %s over %s" % [trim(absf(float(a.add))), "faster" if float(a.add) >= 0.0 else "slower", secs(float(a.get("over", 0.0)))])
			"collapse":
				parts.append("drops '%s'" % a.target)
			"open":
				parts.append("opens '%s'" % a.target)
			"hazard":
				var verb := {"on": "switches on", "off": "switches off", "fire": "fires"}
				parts.append("%s '%s'" % [verb.get(String(a.set), "sets"), a.target])
			"narrate":
				var line := def.find("narration", String(a.line)) if def != null else {}
				var said := String(line.get("text", a.line))
				parts.append("narrator: \"%s\"" % said)
			"music":
				parts.append("music cue '%s'" % a.cue)
			"camera":
				parts.append("camera cue '%s'" % a.cue)
			"sign":
				parts.append("board '%s' shows \"%s\"" % [a.target, a.text])
			_:
				parts.append(String(a.get("type", "?")))
	return "; ".join(parts)

# ---- symbols -----------------------------------------------------------------------

## A hazard type's symbol in a box of `size` pixels centred on (cx, cy).
## `dashed` draws it in outline only (a hazard the game does not have yet).
static func hazard_symbol(svg: MapSvg, type: String, cx: float, cy: float, size: float, color: String, dashed := false) -> void:
	var h := size * 0.5
	var x0 := cx - h
	var y0 := cy - h
	var w := maxf(size * 0.12, 1.4)
	var fill := color if not dashed else "none"
	var dash := "2 1.5" if dashed else ""
	svg.rect(x0, y0, size, size, PAPER, color, 1.0, "2 2" if dashed else "")
	match type:
		"low_gantry":
			svg.path("M%s %sL%s %sL%s %sL%s %s" % _n([x0 + 3, y0 + size - 2, x0 + 3, y0 + 4, x0 + size - 3, y0 + 4, x0 + size - 3, y0 + size - 2]), "none", color, w, dash)
		"barrier_arm":
			svg.line(x0 + 4, y0 + size - 2, x0 + 4, y0 + 3, color, w, dash)
			svg.line(x0 + 4, y0 + 5, x0 + size - 2, y0 + size * 0.55, color, w, dash)
		"roadblock":
			svg.rect(x0 + 2, cy - h * 0.45, size - 4, h * 0.9, fill, color, 1.0, dash)
			svg.line(x0 + 4, cy + h * 0.45, x0 + size * 0.45, cy - h * 0.45, PAPER, w)
			svg.line(x0 + size * 0.55, cy + h * 0.45, x0 + size - 4, cy - h * 0.45, PAPER, w)
		"traffic_stop":
			# A stop line with two vehicles standing behind it.
			svg.line(x0 + 2, y0 + 4, x0 + size - 2, y0 + 4, color, w * 1.5, dash)
			svg.rect(cx - size * 0.3, y0 + 6.5, size * 0.22, size * 0.42, fill, color, 1.0, dash)
			svg.rect(cx + size * 0.08, y0 + 6.5, size * 0.22, size * 0.42, fill, color, 1.0, dash)
		"runaway":
			# A vehicle with an arrow driving into a line.
			svg.line(x0 + 2, y0 + 3, x0 + size - 2, y0 + 3, color, w, dash)
			svg.polygon(PackedVector2Array([Vector2(cx, y0 + 4.5), Vector2(cx - h * 0.5, cy + 1), Vector2(cx + h * 0.5, cy + 1)]), color)
			svg.rect(cx - size * 0.14, cy + 1, size * 0.28, h - 3, fill, color, 1.0, dash)
		"crate_spill", "load_spill":
			var c := size * 0.3
			svg.rect(x0 + 2, y0 + size - c - 2, c, c, fill, color, 1.0, dash)
			svg.rect(cx - c * 0.5, y0 + size - c * 2 - 2, c, c, fill, color, 1.0, dash)
			svg.rect(x0 + size - c - 2, y0 + size - c - 2, c, c, fill, color, 1.0, dash)
		"falling_container", "falling_object", "drop":
			if type != "falling_object":
				svg.rect(x0 + 3, y0 + 2, size - 6, size * 0.32, fill, color, 1.0, dash)
			else:
				svg.circle(cx, y0 + size * 0.27, size * 0.2, fill, color, 1.0)
			svg.polygon(PackedVector2Array([Vector2(cx - h * 0.45, cy + 1), Vector2(cx + h * 0.45, cy + 1), Vector2(cx, y0 + size - 2)]), fill, color, 1.0, dash)
		"swinging_hammer", "wrecking_ball":
			svg.line(cx, y0 + 2, cx + h * 0.4, cy + 2, color, w, dash)
			svg.circle(cx + h * 0.45, cy + h * 0.35, size * 0.2, fill, color, 1.0)
		"laser_gate", "laser":
			for i in 3:
				var yy := y0 + size * (0.28 + 0.22 * float(i))
				svg.line(x0 + 2, yy, x0 + size - 2, yy, color, w, "3 1.5")
		"crusher_press":
			svg.polygon(PackedVector2Array([Vector2(x0 + 2, y0 + 2), Vector2(x0 + size - 2, y0 + 2), Vector2(cx, cy - 1)]), fill, color, 1.0, dash)
			svg.polygon(PackedVector2Array([Vector2(x0 + 2, y0 + size - 2), Vector2(x0 + size - 2, y0 + size - 2), Vector2(cx, cy + 1)]), fill, color, 1.0, dash)
		"tanker_blast":
			svg.circle(cx, cy, size * 0.17, fill, color, 1.0)
			for a in 8:
				var ang := PI / 4.0 * float(a)
				svg.line(cx + cos(ang) * h * 0.5, cy + sin(ang) * h * 0.5, cx + cos(ang) * h * 0.85, cy + sin(ang) * h * 0.85, color, w, dash)
		"flame_jet", "fire_front":
			svg.path("M%s %sQ%s %s %s %sQ%s %s %s %sZ" % _n([cx, y0 + 2, x0 + size - 2, cy + 2, cx, y0 + size - 2, x0 + 2, cy + 2, cx, y0 + 2]), fill, color, 1.0, dash)
		"wind_gust":
			for i in 3:
				var yy := y0 + size * (0.28 + 0.22 * float(i))
				svg.path("M%s %sQ%s %s %s %s" % _n([x0 + 2, yy, cx, yy - 3, x0 + size - 2, yy]), "none", color, w, dash)
		"ice_roof":
			for a in 3:
				var ang := PI / 3.0 * float(a)
				svg.line(cx - cos(ang) * h * 0.8, cy - sin(ang) * h * 0.8, cx + cos(ang) * h * 0.8, cy + sin(ang) * h * 0.8, color, w, dash)
		"magnet_crane":
			svg.path("M%s %sL%s %sQ%s %s %s %sL%s %s" % _n([x0 + 3, y0 + 3, x0 + 3, cy, x0 + 3, y0 + size - 2, cx, y0 + size - 2, x0 + size - 3, y0 + 3]), "none", color, w * 1.3, dash)
		"drone":
			svg.line(x0 + 3, y0 + 3, x0 + size - 3, y0 + size - 3, color, w, dash)
			svg.line(x0 + size - 3, y0 + 3, x0 + 3, y0 + size - 3, color, w, dash)
			svg.circle(cx, cy, size * 0.15, fill, color, 1.0)
		"power_cut":
			svg.polygon(PackedVector2Array([Vector2(cx + 1, y0 + 2), Vector2(x0 + 3, cy + 1), Vector2(cx, cy + 1),
				Vector2(cx - 1, y0 + size - 2), Vector2(x0 + size - 3, cy - 1), Vector2(cx, cy - 1)]), fill, color, 1.0, dash)
		"moving_road":
			svg.line(x0 + 3, cy, x0 + size - 3, cy, color, w, dash)
			svg.polygon(PackedVector2Array([Vector2(x0 + 2, cy), Vector2(x0 + 6, cy - 3.5), Vector2(x0 + 6, cy + 3.5)]), color)
			svg.polygon(PackedVector2Array([Vector2(x0 + size - 2, cy), Vector2(x0 + size - 6, cy - 3.5), Vector2(x0 + size - 6, cy + 3.5)]), color)
		_:
			svg.circle(cx, cy, h * 0.7, "none", color, w)
			svg.line(cx, cy - h * 0.4, cx, cy + h * 0.1, color, w)
			svg.circle(cx, cy + h * 0.35, w * 0.6, color)

## A five-pointed star.
static func star(svg: MapSvg, cx: float, cy: float, r: float, fill: String, stroke := "") -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var ang := -PI / 2.0 + PI / 5.0 * float(i)
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(Vector2(cx + cos(ang) * rr, cy + sin(ang) * rr))
	svg.polygon(pts, fill, stroke, 1.0)

## A chequered finish flag box.
static func chequer(svg: MapSvg, x: float, y: float, w: float, h: float, cell: float, id := "") -> void:
	svg.open(id)
	svg.rect(x, y, w, h, PAPER, INK, 1.0)
	var rows := maxi(int(h / cell), 1)
	var cols := maxi(int(w / cell), 1)
	var cw := w / float(cols)
	var ch := h / float(rows)
	for r in rows:
		for c in cols:
			if (r + c) % 2 == 0:
				svg.rect(x + cw * float(c), y + ch * float(r), cw, ch, INK)
	svg.close()

## The runner marker: a small figure head and body.
static func runner(svg: MapSvg, x: float, y: float, size: float) -> void:
	svg.circle(x, y - size * 0.75, size * 0.22, RUNNER)
	svg.polygon(PackedVector2Array([Vector2(x - size * 0.3, y), Vector2(x + size * 0.3, y), Vector2(x, y - size * 0.5)]), RUNNER)

## A coin: a gold disc.
static func coin(svg: MapSvg, x: float, y: float, r: float, id := "") -> void:
	svg.circle(x, y, r, COIN, COIN_EDGE, 1.0, id)

## A pickup: a diamond.
static func pickup(svg: MapSvg, x: float, y: float, r: float, id := "") -> void:
	svg.polygon(PackedVector2Array([Vector2(x, y - r), Vector2(x + r, y), Vector2(x, y + r), Vector2(x - r, y)]), PICKUP, INK, 1.0, "", id)

static func _n(values: Array) -> Array:
	var out: Array = []
	for v: Variant in values:
		out.append(MapSvg.n(float(v)))
	return out
