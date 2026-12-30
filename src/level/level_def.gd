## A level as plain data. This is the truth the game, the map, the validator
## and the bot read; a level script is only a convenient way to produce it.
##
## `data` holds nothing but dictionaries, arrays, strings, numbers and
## booleans, exactly as JSON gives them back (every number is a float), so a
## definition built from a script and one loaded from a file are the same
## thing. The fields are listed in the design notes, "LevelDef".
class_name LevelDef
extends RefCounted

var data: Dictionary = {}
## Where it came from (a script or JSON path), for messages only.
var source := ""

## The lists whose entries carry an id, and the word used for one in messages.
const ID_LISTS := {
	"sections": "section", "flows": "flow", "hazards": "hazard", "events": "event", "coins": "coin",
	"pickups": "pickup", "props": "prop", "wait_zones": "wait zone", "lines": "line", "moments": "moment",
	"narration": "narrator line",
}
## An on-ramp joins at least this far after an exit's nose on the same side.
const RAMP_AFTER_EXIT := 65.0
const ROAD_LISTS := {"gaps": "gap", "ramps": "ramp", "kickers": "kicker", "updrafts": "updraft", "exits": "exit", "entries": "entry", "surfaces": "surface"}

static func empty() -> Dictionary:
	return {
		"format": LevelCatalog.FORMAT, "id": "", "name": "", "world": 0, "index": 0, "idea": "", "seed": 1,
		# Why the level is not in the build yet ("" when it is): see LevelBuilder.hold_back().
		"held_back": "",
		"look": {"kit": "", "sky": "", "light": "", "weather": "clear", "themes": []}, "music": "",
		"road": {"id": "main", "start": [0.0, 0.0, 0.0], "heading": 0.0, "lanes": 3, "surface": "asphalt",
			"pieces": [], "gaps": [], "ramps": [], "kickers": [], "exits": [], "entries": [], "surfaces": [], "upper": []},
		"kill_depth": 30.0,
		"sections": [], "flows": [], "hazards": [], "events": [], "coins": [], "pickups": [], "props": [],
		"wait_zones": [], "lines": [], "moments": [], "narration": [],
		"finish": {"at": 0.0}, "stars": {"fast": 0.0, "par": 0.0, "one_star": 0.0},
		"ranks": {"c": 0.0, "b": 0.0, "a": 0.0, "s": 0.0},
		"dare": {"id": "", "text": "", "what": ""},
		# The movement preset the numbers were built for (LevelTuning.now()); empty in
		# data written by hand in the documents' units at the base preset.
		"tuning": {},
	}

## The same data as JSON would return it: the one form everything reads.
static func canonical(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d, "", true, true))

static func from_data(d: Dictionary, p_source := "") -> LevelDef:
	var def := LevelDef.new()
	def.data = canonical(d)
	def.source = p_source
	return def

## Returns null when the text is not a JSON object.
static func from_json(text: String, p_source := "") -> LevelDef:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	return from_data(parsed, p_source)

static func load_file(path: String) -> LevelDef:
	if not FileAccess.file_exists(path):
		return null
	return from_json(FileAccess.get_file_as_string(path), path)

## Stable text: keys sorted, tab indent, full number precision. Saving a
## loaded level gives the same bytes back.
func to_json() -> String:
	return JSON.stringify(data, "\t", true, true) + "\n"

func save(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json())
	return OK

# ---- reading --------------------------------------------------------------

func id() -> String:
	return String(data.get("id", ""))

func road() -> Dictionary:
	return data.road

func lanes() -> int:
	return int(data.road.lanes)

## Metres to the right of the driving line of a lane's middle. Lanes count
## from 1 on the left; 1.5 is the line between lanes 1 and 2.
func lane_offset(lane: float) -> float:
	return offset_in(data.road, lane)

## The same from a level's road data (the builder asks before there is a def).
## The lanes of an upper road are numbered on from the main road's (0, -1 on
## the left; n+1, n+2 on the right) and stand `gap` metres further out. Upper
## roads on one side stack outward in the order they are written (terraces,
## LevelTerraces): the second one's lanes are numbered on from the first's and
## stand its gap further out again.
static func offset_in(road_data: Dictionary, lane: float) -> float:
	var n := int(road_data.lanes)
	var side := (lane - 1.0 - float(n - 1) * 0.5) * LevelCatalog.LANE_WIDTH
	var near := 0
	var far := n + 1
	for u: Dictionary in road_data.get("upper", []):
		if String(u.side) == "left":
			if lane < float(near) + 0.5:
				side -= float(u.get("gap", 0.0))
			near -= int(u.lanes)
		else:
			if lane > float(far) - 0.5:
				side += float(u.get("gap", 0.0))
			far += int(u.lanes)
	return side

## A sideways offset as a lane number with fractions (2.5 is the line between
## L2 and L3; an upper road's lanes follow on without its gap).
func lane_fraction(side: float) -> float:
	var w := LevelCatalog.LANE_WIDTH
	return (side + _gap_shift(side)) / w + float(lanes() - 1) * 0.5 + 1.0

## The gaps between the roads that lie between the main road and a sideways
## offset (negative on the right): what takes the offset back to plain lanes.
## Past the middle of the space between two roads it is on the outer one.
func _gap_shift(side: float) -> float:
	var w := LevelCatalog.LANE_WIDTH
	var shift := 0.0
	for sgn: float in [-1.0, 1.0]:
		var inner := 1 if sgn < 0.0 else lanes()           # the outermost lane of the road inside
		for u: Dictionary in uppers_on("left" if sgn < 0.0 else "right"):
			var gap := float(u.get("gap", 0.0))
			if sgn * (side - lane_offset(float(inner))) > (w + gap) * 0.5:
				shift -= sgn * gap
			else:
				break
			inner += int(sgn) * int(u.lanes)
	return shift

## The upper road (road.upper entry) on one side of the main road nearest to
## it, or {}.
func upper_on(side: String) -> Dictionary:
	var list := uppers_on(side)
	return list[0] if not list.is_empty() else {}

## Every upper road on one side, from the main road outward.
func uppers_on(side: String) -> Array:
	var out: Array = []
	for u: Dictionary in data.road.get("upper", []):
		if String(u.side) == side:
			out.append(u)
	return out

## The lane numbers of an upper road: Vector2i(leftmost, rightmost).
func upper_lanes(u: Dictionary) -> Vector2i:
	var near := 0
	var far := lanes() + 1
	for o: Dictionary in data.road.get("upper", []):
		var left := String(o.side) == "left"
		if String(o.id) == String(u.id):
			return Vector2i(near - int(o.lanes) + 1, near) if left else Vector2i(far, far + int(o.lanes) - 1)
		if left:
			near -= int(o.lanes)
		else:
			far += int(o.lanes)
	return Vector2i(1, 0)

## The upper road a lane belongs to, or {} for a lane of the main road.
func upper_of(lane: int) -> Dictionary:
	if lane >= 1 and lane <= lanes():
		return {}
	for u: Dictionary in data.road.get("upper", []):
		var r := upper_lanes(u)
		if lane >= r.x and lane <= r.y:
			return u
	return {}

func is_lane(lane: int) -> bool:
	return (lane >= 1 and lane <= lanes()) or not upper_of(lane).is_empty()

## "L2" for a lane of the main road; for an upper road its initial and the
## lane counted from the left ("E1" is the express's left lane).
func lane_name(lane: int) -> String:
	var u := upper_of(lane)
	if u.is_empty():
		return "L%d" % lane
	return "%s%d" % [String(u.id).substr(0, 1).to_upper(), lane - upper_lanes(u).x + 1]

## Every lane there is, left to right.
func all_lanes() -> Array[int]:
	var out: Array[int] = []
	var lo := 1
	var hi := lanes()
	for u: Dictionary in data.road.get("upper", []):
		var r := upper_lanes(u)
		lo = mini(lo, r.x)
		hi = maxi(hi, r.y)
	for i in range(lo, hi + 1):
		out.append(i)
	return out

var _uppers := {}

## The geometry of an upper road (LevelUpper), built once.
func upper_road(upper_id: String) -> LevelUpper:
	if not _uppers.has(upper_id):
		for u: Dictionary in data.road.get("upper", []):
			if String(u.id) == upper_id:
				var r := upper_lanes(u)
				var near_lane := float(r.y) if String(u.side) == "left" else float(r.x)
				_uppers[upper_id] = LevelUpper.make(u, road_path(), lane_offset(near_lane), int(data.world) == 1)
	return _uppers.get(upper_id)

## Height of a lane's road surface above the main road at distance s (0 for the main road).
func lane_height(lane: int, s: float) -> float:
	var u := upper_of(lane)
	return 0.0 if u.is_empty() else upper_road(String(u.id)).height(s)

## The lane (from 1) whose middle is nearest to a sideways offset.
func lane_at(side: float) -> int:
	var lane := roundi(lane_fraction(side))
	var all := all_lanes()
	lane = clampi(lane, all[0], all[-1])
	# Clamped to the road the offset is on (the space between two roads is split at its middle).
	var w := LevelCatalog.LANE_WIDTH
	var shift := _gap_shift(side)
	var r := Vector2i(1, lanes())
	if shift > 0.0:
		var total := 0.0
		for u: Dictionary in uppers_on("left"):
			total += float(u.get("gap", 0.0))
			if total >= shift - 0.001:
				r = upper_lanes(u)
				break
	elif shift < 0.0:
		var total := 0.0
		for u: Dictionary in uppers_on("right"):
			total -= float(u.get("gap", 0.0))
			if total <= shift + 0.001:
				r = upper_lanes(u)
				break
	return clampi(lane, r.x, r.y)

func road_path() -> RoadPath:
	var st: Array = data.road.start
	return RoadPath.new(Vector3(st[0], st[1], st[2]), float(data.road.heading), data.road.pieces, String(data.road.id))

func road_length() -> float:
	var total := 0.0
	for p: Dictionary in data.road.pieces:
		total += absf(deg_to_rad(float(p.arc))) * float(p.radius) if p.has("arc") else float(p.straight)
	return total

func start_at() -> float:
	return float(data.sections[0].at) if not data.sections.is_empty() else 0.0

func finish_at() -> float:
	return float(data.finish.at)

## The entry of a list with this id, or an empty dictionary.
func find(list: String, p_id: String) -> Dictionary:
	for e: Dictionary in data.get(list, []):
		if String(e.get("id", "")) == p_id:
			return e
	return {}

func find_road(list: String, p_id: String) -> Dictionary:
	for e: Dictionary in data.road.get(list, []):
		if String(e.get("id", "")) == p_id:
			return e
	return {}

func section_index(p_id: String) -> int:
	for i in data.sections.size():
		if String(data.sections[i].id) == p_id:
			return i
	return -1

## A flow or hazard with one difficulty's authored variant applied.
static func with_variant(entry: Dictionary, difficulty: String) -> Dictionary:
	var v: Dictionary = entry.get("variants", {}).get(difficulty, {})
	if v.is_empty():
		return entry
	var out := entry.duplicate(true)
	for k: String in v:
		out[k] = v[k]
	return out

# ---- checking -------------------------------------------------------------

## Everything wrong with the data itself: missing or badly typed fields,
## unknown words, ids used twice, references to things that do not exist,
## places off the road. Returns messages; empty means the data is sound.
## (Whether the level is a good level is the validator's question.)
func check() -> Array[String]:
	var out: Array[String] = []
	var d := data
	if int(d.get("format", 0)) != LevelCatalog.FORMAT:
		out.append("format is %s, this build reads format %d" % [d.get("format", "missing"), LevelCatalog.FORMAT])
		return out
	var built_for: Dictionary = d.get("tuning", {})
	var now := LevelTuning.now()
	for k: String in built_for:
		if now.has(k) and not is_equal_approx(float(built_for[k]), float(now[k])):
			out.append("built for another movement preset (%s %s, now %s): build it again from its level script" % [k, built_for[k], now[k]])
			return out
	for key: String in empty():
		if not d.has(key):
			out.append("missing field '%s'" % key)
	if not out.is_empty():
		return out
	if String(d.id) == "":
		out.append("the level has no id: call b.level(id, name) first")
	if String(d.name) == "":
		out.append("the level has no name")
	_check_road(out)
	out.append_array(LevelLift.problems(self))
	var length := road_length()
	_check_ids(out)
	_check_sections(out, length)
	_check_flows(out, length)
	_check_hazards(out, length)
	_check_events(out, length)
	_check_rest(out, length)
	LevelCrossing.check(self, out)       # road.crossings (level_crossing.gd)
	if d.has("arena"):
		ArenaPlan.check(self, out)
	LevelRules.check(self, out)       # the rule set the level names, b.rules(tag) (level_rules.gd)
	for i in out.size():
		out[i] = tidy(out[i])
	return out

## Whole numbers without the ".0" JSON gives them: "lane 5", not "lane 5.0".
static func tidy(message: String) -> String:
	if _whole == null:
		_whole = RegEx.create_from_string("(\\d+)\\.0(?!\\d)")
	return _whole.sub(message, "$1", true)

static var _whole: RegEx

func _check_road(out: Array[String]) -> void:
	var r: Dictionary = data.road
	if (r.pieces as Array).is_empty():
		out.append("the road has no pieces: add b.road().straight(...) or .arc(...)")
	for p: Dictionary in r.pieces:
		if p.has("arc"):
			if float(p.get("radius", 0.0)) < 20.0 or float(p.arc) == 0.0:
				out.append("road arc of %s degrees needs a radius of 20 m or more and a turn that is not 0" % p.arc)
		elif float(p.get("straight", 0.0)) <= 0.0:
			out.append("a road piece needs a straight length above 0 or an arc")
	if int(r.lanes) < 1 or int(r.lanes) > 8:
		out.append("the road has %d lanes; 1 to 8 are supported" % int(r.lanes))
	if not LevelCatalog.SURFACES.has(String(r.surface)):
		out.append("unknown road surface '%s'" % r.surface)
	var length := road_length()
	var seen := {}
	var sides := {}
	for u: Dictionary in r.get("upper", []):
		var what := "upper road '%s'" % u.get("id", "")
		if String(u.get("id", "")) == "" or seen.has(u.id):
			out.append("%s needs an id of its own" % what)
		seen[u.get("id", "")] = true
		if not ["left", "right"].has(String(u.get("side", ""))):
			out.append("%s: side must be left or right" % what)
		elif sides.has(u.side) and not (bool(u.get("terrace", false)) and bool(sides[u.side])):
			out.append("%s: there is already an upper road on the %s (only terraces stack)" % [what, u.side])
		sides[u.get("side", "")] = bool(u.get("terrace", false))
		if int(u.get("lanes", 0)) < 1 or int(u.get("lanes", 0)) > 3:
			out.append("%s has %s lanes; 1 to 3 are supported" % [what, u.get("lanes", 0)])
		if float(u.get("from", 0.0)) >= float(u.get("to", 0.0)) or float(u.get("from", 0.0)) < 0.0 or float(u.get("to", 0.0)) > length:
			out.append("%s: %s to %s must be a stretch of the main road (0 to %.0f m)" % [what, u.get("from", 0), u.get("to", 0), length])
		var knots: Array = u.get("heights", [])
		if knots.is_empty():
			out.append("%s has no heights: give [[distance, metres above the main road], ...]" % what)
		for i in knots.size():
			if (knots[i] as Array).size() != 2 or (i > 0 and float(knots[i][0]) <= float(knots[i - 1][0])):
				out.append("%s: heights must be [distance, metres] pairs in rising order of distance" % what)
				break
			if float(knots[i][1]) < 0.3 and not (u.has("end") and float(knots[i][0]) > float(u.end.at)):
				out.append("%s: %s m above the main road at %s m is too low to be a road of its own (0.3 m or more)" % [what, knots[i][1], knots[i][0]])
	for list: String in ROAD_LISTS:
		for e: Dictionary in r.get(list, []):
			var what := "%s '%s'" % [ROAD_LISTS[list], e.get("id", "")]
			if String(e.get("id", "")) == "":
				out.append("a road %s has no id" % ROAD_LISTS[list])
			elif seen.has(e.id):
				out.append("road id '%s' is used twice" % e.id)
			seen[e.id] = true
			if e.has("from"):
				if float(e.from) >= float(e.to):
					out.append("%s: from %s must be before to %s" % [what, e.from, e.to])
				if float(e.from) < 0.0 or float(e.to) > length:
					out.append("%s: %s to %s is off the road (0 to %.0f m)" % [what, e.from, e.to, length])
			if e.has("at") and (float(e.at) < 0.0 or float(e.at) > length):
				out.append("%s: %s m is off the road (0 to %.0f m)" % [what, e.at, length])
			if e.has("lane"):
				_lane(out, what, e.lane)
			if list == "updrafts":
				if not e.has("at") or int(e.get("lane", 0)) < 1 or int(e.lane) > lanes() or float(e.get("rise", 0.0)) <= 0.0:
					out.append("%s needs a station, a main road lane and a positive rise" % what)
			if list == "kickers":
				if (e.get("lanes", []) as Array).is_empty():
					out.append("%s names no lanes" % what)
				for l: Variant in e.get("lanes", []):
					_lane(out, what, l)
				var shape := LevelKickers.shape_problem(float(e.get("authored_length", 0.0)), float(e.get("lip", 0.0)), 0.0)
				if shape != "" or float(e.get("slope", 0.0)) <= 0.0:
					out.append("%s: %s" % [what, shape if shape != "" else "its lip slope must be above 0"])
			if list == "surfaces" and not LevelCatalog.SURFACES.has(String(e.kind)):
				out.append("%s: unknown surface '%s'" % [what, e.kind])
			if (list == "exits" or list == "entries") and not ["left", "right"].has(String(e.side)):
				out.append("%s: side must be left or right" % what)

func _lane(out: Array[String], what: String, lane: Variant) -> void:
	if typeof(lane) != TYPE_FLOAT or float(lane) != floorf(float(lane)) or not is_lane(int(lane)):
		var more := ""
		for u: Dictionary in data.road.get("upper", []):
			more += "; %s to %s on '%s'" % ([1 - int(u.lanes), 0, u.id] if String(u.side) == "left" else [lanes() + 1, lanes() + int(u.lanes), u.id])
		out.append("%s: lane %s does not exist (lanes are 1 to %d, from the left%s)" % [what, lane, lanes(), more])

func _check_ids(out: Array[String]) -> void:
	for list: String in ID_LISTS:
		var seen := {}
		for e: Dictionary in data[list]:
			var eid := String(e.get("id", ""))
			if eid == "":
				out.append("a %s has no id" % ID_LISTS[list])
			elif seen.has(eid):
				out.append("%s id '%s' is used twice" % [ID_LISTS[list], eid])
			seen[eid] = true

func _check_sections(out: Array[String], length: float) -> void:
	var secs: Array = data.sections
	if secs.is_empty():
		out.append("the level has no section: call b.section(id).at(distance)")
		return
	if secs.size() > 4 and secs.filter(func(s: Dictionary) -> bool: return not bool(s.easy_only)).size() > 4:
		out.append("a level has 1 to 4 sections (easy-only checkpoints not counted)")
	var finish := finish_at()
	if finish <= float(secs[0].at) or finish > length:
		out.append("the finish at %s m must be after the start (%s m) and on the road (%.0f m long)" % [finish, secs[0].at, length])
	var prev_at := -INF
	var prev_time := -INF
	for i in secs.size():
		var s: Dictionary = secs[i]
		var what := "section '%s'" % s.id
		if float(s.at) <= prev_at:
			out.append("%s: sections must be in order along the road" % what)
		if float(s.at) < 0.0 or float(s.at) >= finish:
			out.append("%s: %s m must be on the road and before the finish" % [what, s.at])
		if i == 0 and float(s.time) != 0.0:
			out.append("%s: the first section starts at time 0" % what)
		if i > 0 and float(s.time) >= 0.0 and float(s.time) <= prev_time:
			out.append("%s: its time %s s must be after the section before it" % [what, s.time])
		if i == 0 and bool(s.easy_only):
			out.append("%s: the first section cannot be easy-only" % what)
		prev_at = float(s.at)
		prev_time = maxf(prev_time, float(s.time))
		var st: Dictionary = s.get("start", {})
		if st.is_empty():
			out.append("%s has no start vehicle: call b.start_vehicle(kind, lane, speed) or b.start_on(flow, number)" % what)
		elif find("flows", String(st.flow)).is_empty():
			out.append("%s starts on flow '%s', which does not exist" % [what, st.flow])
		elif float(st.index) < 0.0:
			out.append("%s: the start vehicle number must be 0 or more" % what)
	var st := data.stars as Dictionary
	if not (float(st.fast) > 0.0 and float(st.fast) < float(st.par) and float(st.par) < float(st.one_star)):
		out.append("star times must be in order and above 0: fast %s < par %s < one-star reference %s; call b.stars(fast, par, one_star)" % [st.fast, st.par, st.one_star])

func _check_flows(out: Array[String], _length: float) -> void:
	var ramps := {}
	for r: Dictionary in data.road.ramps:
		ramps[r.id] = true
	var exits := {}
	for e: Dictionary in data.road.exits:
		exits[e.id] = true
	var entries := {}
	for e: Dictionary in data.road.entries:
		entries[e.id] = true
		# An exit lane has to drop clear before an on-ramp can come in over it.
		for x: Dictionary in data.road.exits:
			var after := float(e.at) - float(x.at)
			if String(x.side) == String(e.side) and after >= 0.0 and after < RAMP_AFTER_EXIT:
				out.append("on-ramp '%s' joins %d m after exit '%s' on the same side: leave at least %d m, or their lanes cross" % [e.id, int(after), x.id, int(RAMP_AFTER_EXIT)])
	for f: Dictionary in data.flows:
		var what := "flow '%s'" % f.id
		if section_index(String(f.section)) < 0:
			out.append("%s belongs to section '%s', which does not exist" % [what, f.section])
		_lane(out, what, f.lane)
		if (f.kinds as Array).is_empty():
			out.append("%s has no vehicle kinds: call .kinds([...])" % what)
		for k: String in f.kinds:
			if not LevelCatalog.VEHICLES.has(k):
				out.append("%s: unknown vehicle kind '%s'%s" % [what, k, _hint(k, LevelCatalog.VEHICLES.keys())])
		if absf(float(f.speed)) > 45.0:
			out.append("%s: speed %s m/s is outside -45 to 45 (negative is oncoming: it drives down the road)" % [what, f.speed])
		if float(f.speed) < 0.0 and (String(f.entry) != "" or not (f.behaviours as Array).is_empty() or bool(f.restart_only) or not upper_of(int(f.lane)).is_empty()):
			out.append("%s: an oncoming flow (negative speed) holds its lane on the main road: no behaviours, on-ramp or restart formation" % what)
		if (f.gaps as Array).is_empty():
			out.append("%s has no gap: call .gap(metres) or .gaps([...])" % what)
		for k: String in f.kinds:
			if bool(LevelCatalog.vehicle(k).get("fixture", false)) and (int(f.count) != 1 or float(f.speed) != 0.0 or (f.kinds as Array).size() != 1):
				out.append("%s: '%s' is a fixed structure: one of it, standing still (use b.fixture(id, kind, lane, front_at))" % [what, k])
		var least := INF
		for g: Variant in f.gaps:
			least = minf(least, float(g))
		if int(f.count) != 1 and least < LevelCatalog.MIN_GAP:
			out.append("%s: a gap of %s m is under the %s m vehicles keep bumper to bumper" % [what, least, LevelCatalog.MIN_GAP])
		if float(f.jitter.gap) > maxf(least * 0.5 - 0.5, 0.0) and float(f.jitter.gap) > 0.0:
			out.append("%s: jitter of %s m is too much for a %s m gap; keep it under half the gap less 0.5 m" % [what, f.jitter.gap, least])
		if bool(f.relative) and not bool(f.on_event):
			out.append("%s is placed ahead of the runner, so it must be started by an event" % what)
		if String(f.entry) != "" and not entries.has(f.entry):
			out.append("%s enters by '%s', which the road does not have" % [what, f.entry])
		if int(f.count) < 0:
			out.append("%s: count must be 1 or more, or call .continuous()" % what)
		if bool(f.restart_only) and int(f.count) == 0:
			out.append("%s: a restart-only flow needs a count" % what)
		for b: Dictionary in f.behaviours:
			var spec: Dictionary = LevelCatalog.BEHAVIOURS.get(String(b.get("type", "")), {})
			if spec.is_empty():
				out.append("%s: unknown behaviour '%s'%s" % [what, b.get("type", ""), _hint(String(b.get("type", "")), LevelCatalog.BEHAVIOURS.keys())])
				continue
			for req: String in spec.required:
				if not b.has(req):
					out.append("%s: behaviour %s needs '%s'" % [what, b.type, req])
			for key: String in b:
				if key != "type" and not spec.required.has(key) and not spec.optional.has(key) and not LevelCatalog.SELECTOR_KEYS.has(key):
					out.append("%s: behaviour %s has no setting '%s'" % [what, b.type, key])
			if b.type == "brake_wave" and int(f.count) != 1:
				# Each vehicle travels on at full speed for `stagger` before it brakes like the
				# one ahead, so that much of its gap is used up.
				var used := float(b.get("stagger", 0.4)) * maxf(float(f.speed) - float(b.get("to_speed", 0.0)), 0.0)
				if used >= least - 1.0:
					out.append("%s: brake wave: each vehicle brakes %s s after the one ahead, which at %s m/s uses up %.1f m of a %s m gap: the wave runs the convoy into itself. Keep stagger x (speed - to_speed) at least 1 m under the smallest gap (stagger at most %.2f s here)" % [
						what, b.get("stagger", 0.4), f.speed, used, least, maxf(least - 1.0, 0.0) / maxf(float(f.speed) - float(b.get("to_speed", 0.0)), 0.1) - 0.005])
			if b.type == "queue" and String(b.get("signal", "")) != "" and not ["booth_lamps", LevelLeaf.TYPE].has(String(find("hazards", String(b.signal)).get("type", ""))):
				out.append("%s: its queue obeys '%s', which is not a booth_lamps or spillway_leaf hazard of the level" % [what, b.signal])
			if b.type == "take_ramp" and not ramps.has(b.get("ramp", "")):
				out.append("%s: take_ramp names ramp '%s', which the road does not have" % [what, b.get("ramp", "")])
			if b.type == "take_exit" and not exits.has(b.get("exit", "")):
				out.append("%s: take_exit names exit '%s', which the road does not have" % [what, b.get("exit", "")])
			if b.type == "weave":
				for l: Variant in b.get("lanes", []):
					_lane(out, what + " weave", l)
			if b.type == "swerve" and b.has("to_lane"):
				_lane(out, what + " swerve", b.to_lane)
			if b.type == "merge":
				LevelTaper.check_merge(self, f, b, out)
			if b.type == LevelSlide.TYPE: LevelSlide.check(self, f, b, out)       # slide_wide (behaviours/slide_wide.gd)
			if b.type == LevelHold.TYPE: LevelHold.check(self, f, b, out)       # leaves after the hold (behaviours/leave_after_hold.gd)
			if LevelSideways.is_move(b): LevelSideways.check(self, f, b, out)       # sideways moves (behaviours/sideways.gd)
		_check_variants(out, what, f, LevelCatalog.FLOW_VARIANT_KEYS)
	LevelCluster.check(self, out)       # clusters: 2 to 6 vehicles, none on another (level_cluster.gd)

func _check_variants(out: Array[String], what: String, e: Dictionary, allowed: Array) -> void:
	for diff: String in e.get("variants", {}):
		if not LevelCatalog.DIFFICULTIES.has(diff) or diff == "standard":
			out.append("%s: a variant is for easy, brutal or extreme, not '%s'" % [what, diff])
		for key: String in e.variants[diff]:
			if not allowed.has(key):
				out.append("%s: the %s variant cannot change '%s' (it may change %s)" % [what, diff, key, ", ".join(allowed)])

func _check_hazards(out: Array[String], length: float) -> void:
	for h: Dictionary in data.hazards:
		var what := "hazard '%s'" % h.id
		var spec: Dictionary = LevelCatalog.HAZARDS.get(String(h.type), {})
		if spec.is_empty():
			out.append("%s: unknown hazard type '%s'%s" % [what, h.type, _hint(String(h.type), LevelCatalog.HAZARDS.keys())])
			continue
		if float(h.at) < 0.0 or float(h.at) > length:
			out.append("%s: %s m is off the road (0 to %.0f m)" % [what, h.at, length])
		if (h.lanes as Array).is_empty():
			out.append("%s covers no lanes: call .lanes([...]) or .all_lanes()" % what)
		for l: Variant in h.lanes:
			_lane(out, what, l)
		for key: String in h.params:
			if not spec.params.has(key):
				out.append("%s: a %s has no setting '%s'%s" % [what, h.type, key, _hint(key, spec.params.keys())])
		if float(h.period) > 0.0:
			if not bool(spec.timed):
				out.append("%s: a %s is not a timed hazard" % [what, h.type])
			if float(h.active) <= 0.0 or float(h.active) >= float(h.period):
				out.append("%s: the active time %s s must be above 0 and shorter than the period %s s" % [what, h.active, h.period])
		elif bool(spec.timed) and not bool(spec.get("self_fired", false)) and not _fired_by_event(String(h.id)):
			out.append("%s: a %s needs .cycle(period, active) or an event that fires it" % [what, h.type])
		if float(h.warn) < LevelCatalog.WARN_SIMPLE and (float(h.period) > 0.0 or _fired_by_event(String(h.id))):
			out.append("%s: warning %s s is under the 0.6 s every hazard gives" % [what, h.warn])
		LevelAbove.check(self, h, out)       # laser, drop, wrecking_ball settings (hazards/above.gd)
		if String(h.type) == "runaway" and find("flows", String(h.params.get("flow", ""))).is_empty():
			out.append("%s: a runaway names the flow whose front vehicle it is: .param(\"flow\", id); '%s' is not a flow" % [what, h.params.get("flow", "")])
		if String(h.type) == "retaining_wall":
			LevelPanels.check(self, h, out)
		if String(h.type) == "lane_taper":
			LevelTaper.check_taper(self, h, out)
		LevelRoadHazards.check(self, h, out)       # road hazards that shove traffic (hazards/road_hazards.gd)
		if String(h.type) == "load_spill" and int(h.params.get("swerve_to", 0)) != 0:
			_lane(out, what + " swerve_to", h.params.swerve_to)
		_check_variants(out, what, h, LevelCatalog.HAZARD_VARIANT_KEYS)

func _fired_by_event(hazard_id: String) -> bool:
	for e: Dictionary in data.events:
		for a: Dictionary in e.actions:
			if a.type == "hazard" and String(a.get("target", "")) == hazard_id:
				return true
	return false

func _check_events(out: Array[String], length: float) -> void:
	for e: Dictionary in data.events:
		var what := "event '%s'" % e.id
		if section_index(String(e.section)) < 0:
			out.append("%s belongs to section '%s', which does not exist" % [what, e.section])
		var w: Dictionary = e.get("trigger", {})
		var tspec: Dictionary = LevelCatalog.TRIGGERS.get(String(w.get("type", "")), {})
		if not LevelCatalog.TRIGGERS.has(String(w.get("type", ""))):
			out.append("%s has no trigger: call .at_start(), .when_player_passes(d), .at_time(t), .when_vehicle_enters(flow, from, to) or .at_finish()" % what)
		else:
			for req: String in tspec.required:
				if not w.has(req):
					out.append("%s: trigger %s needs '%s'" % [what, w.type, req])
			if w.has("at") and (float(w.at) < 0.0 or float(w.at) > length):
				out.append("%s: %s m is off the road" % [what, w.at])
			if w.has("lane"):
				_lane(out, what, w.lane)
			if w.has("flow") and find("flows", String(w.flow)).is_empty():
				out.append("%s watches flow '%s', which does not exist" % [what, w.flow])
		if (e.actions as Array).is_empty():
			out.append("%s does nothing: add an action such as .wreck(flow) or .narrate(line)" % what)
		for a: Dictionary in e.actions:
			var aspec: Dictionary = LevelCatalog.ACTIONS.get(String(a.get("type", "")), {})
			if aspec.is_empty():
				out.append("%s: unknown action '%s'" % [what, a.get("type", "")])
				continue
			match String(a.type):
				"spawn", "wreck", "release":
					var f := find("flows", String(a.flow))
					if f.is_empty():
						out.append("%s: action %s names flow '%s', which does not exist" % [what, a.type, a.flow])
					elif a.type == "spawn" and not bool(f.on_event):
						out.append("%s spawns flow '%s', which is not declared with .on_event()" % [what, a.flow])
					elif a.type == "release" and not bool(f.get("parked", false)):
						out.append("%s releases flow '%s', which is not declared with .parked()" % [what, a.flow])
				"sign":
					if String(find("props", String(a.target)).get("type", "")) != "sign":
						out.append("%s: action sign names '%s', which is not a sign prop" % [what, a.target])
				"collapse", "open", "hazard":
					if find("hazards", String(a.target)).is_empty() and find("props", String(a.target)).is_empty():
						out.append("%s: action %s names '%s', which is not a hazard or prop" % [what, a.type, a.target])
					if a.type == "hazard" and not ["on", "off", "fire"].has(String(a.set)):
						out.append("%s: hazard action 'set' must be on, off or fire" % what)
				"narrate":
					if find("narration", String(a.line)).is_empty():
						out.append("%s narrates line '%s', which the level does not have" % [what, a.line])
	for f: Dictionary in data.flows:
		if bool(f.on_event):
			var used := false
			for e: Dictionary in data.events:
				for a: Dictionary in e.actions:
					used = used or (a.type == "spawn" and String(a.flow) == String(f.id))
			if not used:
				out.append("flow '%s' waits for an event, but no event spawns it" % f.id)

func _check_rest(out: Array[String], length: float) -> void:
	var half := float(lanes()) * LevelCatalog.LANE_WIDTH * 0.5 + 6.0
	for list: String in ["coins", "pickups", "props"]:
		for e: Dictionary in data[list]:
			var what := "%s '%s'" % [ID_LISTS[list], e.id]
			if e.has("flow"):
				# A coin that rides on a vehicle: its place is relative to that vehicle.
				var cf := find("flows", String(e.flow))
				if cf.is_empty():
					out.append("%s rides on flow '%s', which does not exist" % [what, e.flow])
				elif int(cf.count) > 0 and (int(e.index) < 0 or int(e.index) >= int(cf.count)):
					out.append("%s rides on vehicle %s of flow '%s', which has %s" % [what, e.index, e.flow, cf.count])
				continue
			if float(e.at) < 0.0 or float(e.at) > length:
				out.append("%s: %s m is off the road (0 to %.0f m)" % [what, e.at, length])
			var lanes_all := all_lanes()
			if float(e.side) < lane_offset(float(lanes_all[0])) - LevelCatalog.LANE_WIDTH * 0.5 - 6.0 \
					or float(e.side) > lane_offset(float(lanes_all[-1])) + LevelCatalog.LANE_WIDTH * 0.5 + 6.0:
				out.append("%s: %s m to the side is far off the road" % [what, e.side])
	for p: Dictionary in data.pickups:
		if not LevelCatalog.PICKUPS.has(String(p.kind)):
			out.append("pickup '%s': unknown kind '%s'%s" % [p.id, p.kind, _hint(String(p.kind), LevelCatalog.PICKUPS)])
	for p: Dictionary in data.props:
		if not LevelCatalog.PROPS.has(String(p.type)):
			out.append("prop '%s': unknown type '%s'%s" % [p.id, p.type, _hint(String(p.type), LevelCatalog.PROPS.keys())])
	for z: Dictionary in data.wait_zones:
		if float(z.from) >= float(z.to):
			out.append("wait zone '%s': from must be before to" % z.id)
	for l: Dictionary in data.lines:
		var what := "line '%s'" % l.id
		if not LevelCatalog.LINE_KINDS.has(String(l.kind)):
			out.append("%s: kind must be safe or fast" % what)
		var prev := -INF
		for st: Dictionary in l.steps:
			if float(st.at) < prev:
				out.append("%s: steps must be in order along the road" % what)
			prev = float(st.at)
			_lane(out, what, st.lane)
	for n: Dictionary in data.narration:
		if not LevelCatalog.SPEAKERS.has(String(n.speaker)):
			out.append("narrator line '%s': speaker must be spectator or dispatch" % n.id)
		if String(n.text).strip_edges() == "":
			out.append("narrator line '%s' has no text" % n.id)

static func _hint(word: String, known: Array) -> String:
	var near := LevelCatalog.nearest(word, known)
	return "; did you mean '%s'?" % near if near != "" else ""
