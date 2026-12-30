## Clusters: a few vehicles written as one small group, with
## open road around it. The maintainer's verdict on build 2 asks for few trucks in
## small groups instead of long orderly lanes; a cluster is the word for one
## such group. The builder, the data check and b.start_on() call in here with
## one line each; everything else (the plan, the routes, the game, the map,
## the bot) sees ordinary flows.
##
## The word:
##   b.cluster("c1").at(300).speed(18) \
##       .add("flatbed", 2).add("van", 3, 6).add("box_truck", 2, 22)
## `at` is where the front of the cluster is as its section starts (metres
## along the road, scaled like every place); `speed` the cluster's speed (the
## documents' m/s, scaled like every speed); add(kind, lane, back) one vehicle
## whose front is `back` metres behind the cluster's front (a gap: scaled with
## the jump, as the space between vehicles is). Vehicles are numbered from 1 in
## the order they are added. .at() and .speed() may come before or after the
## vehicles; they hold for all of them.
##
## Behaviour words (the flows' own: swerve, wreck_at, take_exit, take_ramp,
## slide_wide, speed_zone, brake_wave, the sideways moves lane_change, cut_in,
## swerve_round and off_map, and the hold worker's .leaves) apply to the vehicle last added; after .all_vehicles()
## they apply to every vehicle added so far, and .only([numbers]) or
## .every(n, offset) right after a word keeps it on some of them (cluster
## numbers, from 1; every(n, offset) keeps numbers offset+1, offset+1+n, ...).
## .on("easy"|"brutal", {speed, at, shift}) changes the whole cluster on that
## difficulty ("shift": metres further up the road, a gap, as a flow's).
##
## The data: each vehicle is a flow "<id>_<n>" of one vehicle carrying
## `cluster` (the cluster's id), `cluster_n` (its number) and `cluster_back`
## (real metres behind the front); the cluster itself is an entry of
## data.clusters {id, section, at, speed}. 2 to 6 vehicles (check()).
## b.start_on("c1", 2) starts a section on cluster c1's vehicle 2; so does
## b.start_on("c1_2", 0).
class_name LevelCluster
extends RefCounted

const KEY := "cluster"
const NUMBER := "cluster_n"
const BACK := "cluster_back"
const MIN_VEHICLES := 2
const MAX_VEHICLES := 6
## The keys a cluster's .on() may change.
const VARIANT_KEYS := ["speed", "at", "shift"]

## LevelBuilder.cluster(): a new cluster in the current section.
static func part(b: LevelBuilder, cluster_id: String) -> Part:
	var c := {"id": cluster_id, "section": b._section, "at": 0.0, "speed": LevelTuning.along(20.0)}
	var p := Part.new(b, c)
	if not LevelBuilder._is_id(cluster_id, true):
		b._err("cluster id '%s' must be lower-case letters, digits, dashes, dots or underscores" % cluster_id)
	if b._section == "":
		b._err("cluster '%s' comes before any section: call b.section(id).at(distance) first" % cluster_id)
	if not b.d.has("clusters"):
		b.d["clusters"] = []
	for o: Dictionary in b.d.clusters:
		if String(o.id) == cluster_id:
			b._err("cluster id '%s' is already used; this one is left out" % cluster_id)
			p.dropped = true
			return p
	b._lines["cluster '%s'" % cluster_id] = b._where()
	(b.d.clusters as Array).append(c)
	return p

## LevelBuilder.start_on(): a cluster's id and a vehicle number (from 1) name
## that vehicle's flow; anything else is a flow and its vehicle as written.
static func start_ref(b: LevelBuilder, flow_id: String, index: int) -> Dictionary:
	if b._flow_named(flow_id).is_empty():
		for c: Dictionary in b.d.get("clusters", []):
			if String(c.id) == flow_id:
				return {"flow": "%s_%d" % [flow_id, index], "index": 0}
	return {"flow": flow_id, "index": index}

## The level's clusters: [{id, section, at, speed, flows: [flow ids, front first by number]}].
static func list(def: LevelDef) -> Array:
	var out: Array = []
	for c: Dictionary in def.data.get("clusters", []):
		var e := c.duplicate()
		e.flows = members(def, String(c.id))
		out.append(e)
	return out

## The flow ids of one cluster's vehicles, by number.
static func members(def: LevelDef, cluster_id: String) -> Array:
	var found: Array = []
	for f: Dictionary in def.data.flows:
		if String(f.get(KEY, "")) == cluster_id:
			found.append(f)
	found.sort_custom(func(a: Dictionary, z: Dictionary) -> bool: return int(a.get(NUMBER, 0)) < int(z.get(NUMBER, 0)))
	return found.map(func(f: Dictionary) -> String: return String(f.id))

## What is wrong with the level's clusters (LevelDef._check_flows).
static func check(def: LevelDef, out: Array[String]) -> void:
	var known := {}
	for c: Dictionary in def.data.get("clusters", []):
		var what := "cluster '%s'" % c.get("id", "")
		known[String(c.get("id", ""))] = true
		var ids := members(def, String(c.get("id", "")))
		if ids.size() < MIN_VEHICLES or ids.size() > MAX_VEHICLES:
			out.append("%s has %d vehicle%s: a cluster is %d to %d vehicles; add them with .add(kind, lane, back)" % [
				what, ids.size(), "" if ids.size() == 1 else "s", MIN_VEHICLES, MAX_VEHICLES])
		if float(c.get("speed", 0.0)) < 0.0:
			out.append("%s: a cluster drives up the road (speed above 0), not %s m/s" % [what, c.speed])
		# No two of its vehicles in one place as the section starts.
		var fs: Array = ids.map(func(id: String) -> Dictionary: return def.find("flows", id))
		for i in fs.size():
			for j in range(i + 1, fs.size()):
				var a: Dictionary = fs[i]
				var z: Dictionary = fs[j]
				if int(a.lane) != int(z.lane):
					continue
				var a1 := float(a.front)
				var a0 := a1 - _length(a)
				var z1 := float(z.front)
				var z0 := z1 - _length(z)
				var room := maxf(a0 - z1, z0 - a1)
				if room < LevelCatalog.MIN_GAP:
					out.append("%s: vehicles %d and %d are both in lane %d with %s m between them; leave at least %s m (a larger back)" % [
						what, int(a.get(NUMBER, 0)), int(z.get(NUMBER, 0)), int(a.lane), LevelDef.tidy(str(snappedf(room, 0.1))), LevelCatalog.MIN_GAP])
	for f: Dictionary in def.data.flows:
		if f.has(KEY) and not known.has(String(f[KEY])):
			out.append("flow '%s' belongs to cluster '%s', which the level does not have" % [f.id, f[KEY]])

static func _length(f: Dictionary) -> float:
	var kinds: Array = f.get("kinds", [])
	return float(LevelCatalog.vehicle(String(kinds[0])).get("length", 7.0)) if not kinds.is_empty() else 7.0

## A cluster being written (LevelBuilder.cluster()).
class Part extends RefCounted:
	var b: LevelBuilder
	var c: Dictionary
	var dropped := false
	var vehicles: Array = []          # LevelBuilder.FlowPart, by number
	## The vehicles the next behaviour word goes to, and the ones the last word went to.
	var _targets: Array = []
	var _last: Array = []

	func _init(p_b: LevelBuilder, p_c: Dictionary) -> void:
		b = p_b
		c = p_c

	## Where the front of the cluster is as its section starts.
	func at(front_at: float) -> Part:
		c.at = LevelTuning.along(front_at)
		for fp: LevelBuilder.FlowPart in vehicles:
			fp.f.front = float(c.at) - float(fp.f[BACK])
		return self

	## The cluster's speed (every vehicle's).
	func speed(metres_per_second: float) -> Part:
		c.speed = LevelTuning.along(metres_per_second)
		for fp: LevelBuilder.FlowPart in vehicles:
			fp.f.speed = float(c.speed)
		return self

	## One vehicle of `kind` in `lane`, its front `back` metres behind the cluster's front.
	func add(kind: String, lane: int, back := 0.0) -> Part:
		if dropped:
			return self
		var n := vehicles.size() + 1
		if back < 0.0:
			b._err("cluster '%s': vehicle %d's back is %s; it is metres behind the cluster's front, 0 or more" % [c.id, n, back])
		var fp := b.flow("%s_%d" % [c.id, n]).lane(lane).kinds([kind]).count(1)
		fp.f[KEY] = String(c.id)
		fp.f[NUMBER] = n
		fp.f[BACK] = LevelTuning.gap(maxf(back, 0.0))
		fp.f.speed = float(c.speed)
		fp.f.front = float(c.at) - float(fp.f[BACK])
		vehicles.append(fp)
		# A b.start_on(cluster id, n) written before the cluster names this vehicle.
		for s: Dictionary in b.d.sections:
			var st: Dictionary = s.get("start", {})
			if String(st.get("flow", "")) == String(c.id) and int(st.get("index", -1)) == n:
				s.start = {"flow": String(fp.f.id), "index": 0}
		_targets = [fp]
		_last = []
		return self

	## The words after this go to every vehicle added so far (until the next .add()).
	func all_vehicles() -> Part:
		_targets = vehicles.duplicate()
		return self

	## What changes on "easy", "brutal" or "extreme": {"speed": m/s, "at": metres, "shift": metres}.
	func on(difficulty: String, changes: Dictionary) -> Part:
		if difficulty == "standard" or difficulty not in LevelCatalog.DIFFICULTIES:
			b._err("cluster '%s': .on() takes \"easy\", \"brutal\" or \"extreme\", not '%s'" % [c.id, difficulty])
			return self
		for key: String in changes:
			if not VARIANT_KEYS.has(key):
				b._err("cluster '%s': .on() may change %s, not '%s'" % [c.id, ", ".join(VARIANT_KEYS), key])
				return self
		if changes.has("at") and changes.has("shift"):
			b._err("cluster '%s': .on() takes \"shift\" or \"at\", not both" % c.id)
		var front := float(c.at)
		if changes.has("at"):
			front = LevelTuning.along(float(changes.at))
		elif changes.has("shift"):
			front += LevelTuning.gap(float(changes.shift))
		if not c.has("variants"):
			c.variants = {}
		c.variants[difficulty] = changes.duplicate()
		for fp: LevelBuilder.FlowPart in vehicles:
			var v := {}
			if changes.has("speed"):
				v.speed = LevelTuning.along(float(changes.speed))
			if changes.has("at") or changes.has("shift"):
				v.front = front - float(fp.f[BACK])
			fp.f.variants[difficulty] = v
		return self

	# ---- behaviour words: the flows' own, forwarded --------------------------------------

	func weave(lane_a: int, lane_b: int, period: float, phase := 0.0, stagger := 0.0) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.weave(lane_a, lane_b, period, phase, stagger))
	func brake_wave(start: float, to_speed: float, hold: float, stagger := 0.4, repeat := 0.0, from := -1.0, until := -1.0) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.brake_wave(start, to_speed, hold, stagger, repeat, from, until))
	func speed_zone(from: float, to: float, zone_speed: float) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.speed_zone(from, to, zone_speed))
	func swerve(at_m: float, to_lane: int, back_at := -1.0, warn := -1.0) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.swerve(at_m, to_lane, back_at, warn))
	func lane_change(at_m: float, to_lane: int, warn := 1.5) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.lane_change(at_m, to_lane, warn))
	func cut_in(at_m: float, to_lane: int, warn := 1.0) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.cut_in(at_m, to_lane, warn))
	func swerve_round(at_m: float, side: String, warn := 1.0) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.swerve_round(at_m, side, warn))
	func off_map(at_m: float, side: String, warn := 1.5) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.off_map(at_m, side, warn))
	func merge(taper_id: String) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.merge(taper_id))
	func take_ramp(ramp_id: String, ramp_speed := -1.0) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.take_ramp(ramp_id, ramp_speed))
	func wreck_at(at_m: float, warn := 1.2) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.wreck_at(at_m, warn))
	func take_exit(exit_id: String, signal_from := 200.0) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.take_exit(exit_id, signal_from))
	func slide_wide(at_m: float, warn := 2.0, dir := 0) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.slide_wide(at_m, warn, dir))
	## The hold worker's word (contract w1/words-hold-cluster): forwarded by name.
	func leaves(mode := "swerve_off", settings := {}) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.call("leaves", mode, settings))
	## Any other flow word by name, for words added after this file: .word("name", [args]).
	func word(method: String, args := []) -> Part:
		return _each(func(fp: LevelBuilder.FlowPart) -> void: fp.callv(method, args))

	## The word just given stays only on these vehicle numbers (from 1).
	func only(numbers: Array) -> Part:
		var keep := numbers.map(func(x: Variant) -> int: return int(x))
		return _select(func(n: int) -> bool: return keep.has(n), "only")

	## The word just given stays on every n-th vehicle: numbers offset+1, offset+1+n, ...
	func every(n: int, offset := 0) -> Part:
		if n < 1:
			b._err("cluster '%s': every(%d) must be 1 or more" % [c.id, n])
			return self
		return _select(func(k: int) -> bool: return k - 1 >= offset and posmod(k - 1 - offset, n) == 0, "every")

	func _each(fn: Callable) -> Part:
		if _targets.is_empty():
			b._err("cluster '%s': a behaviour word needs a vehicle: call .add(kind, lane, back) first" % c.id)
			return self
		for fp: LevelBuilder.FlowPart in _targets:
			fn.call(fp)
		_last = _targets.duplicate()
		return self

	func _select(keep: Callable, method: String) -> Part:
		if _last.is_empty():
			b._err("cluster '%s': .%s() must follow a behaviour word" % [c.id, method])
			return self
		for fp: LevelBuilder.FlowPart in _last:
			if not bool(keep.call(int(fp.f[NUMBER]))):
				(fp.f.behaviours as Array).pop_back()
		_last = _last.filter(func(fp: LevelBuilder.FlowPart) -> bool: return bool(keep.call(int(fp.f[NUMBER]))))
		return self
