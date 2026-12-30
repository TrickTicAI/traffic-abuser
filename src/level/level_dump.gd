## Dump trucks: a bed hinged at its rear whose front lifts. One file holds
## what the plan, the reach rules, the bot and the game all ask about a bed,
## so they cannot disagree on its angle (the level design notes, 
## w2-dry-run.md, "2-2 Tipper").
##
## The flow behaviours (LevelCatalog.BEHAVIOURS):
##   tip   at `at` the cab strobes amber for `strobe` seconds, then the bed
##         lifts to `angle` degrees in `raise` seconds (an easing: a slow lift)
##         and holds; at `lower` it comes down in `drop` seconds. A vehicle that
##         is already past `at` when the plan first sees it has its bed up from
##         the start (a truck that was tipped before you got there).
##   kick  at each distance of `lines` the cab strobes for `strobe` seconds,
##         then the bed snaps up to `angle` degrees in `raise` seconds at one
##         steady rate and stops dead at the top: whatever stands on the pad
##         leaves with the pad's speed. A steady rate (not one that gathers
##         speed) means a jump pressed anywhere in the raise gets the same pad
##         speed and is never caught again by the bed still rising under it.
##         It holds `hold` seconds and comes down in `drop` seconds.
## A line is crossed when the vehicle's middle passes it. The plan records the
## plan time of each crossing (worked out between its 0.1 s steps from the
## vehicle's speed), so the bed's angle is a function of the plan clock: the
## game's bed, the map, the validator and the bot all read angle() at their
## own time and get the same number.
##
## Geometry (LevelCatalog.VEHICLES.dump_truck.bed): the hinge is `hinge`
## metres ahead of the vehicle's middle (at its rear) at the floor's height
## `floor`; the floor is `length` long and `width` wide; the front `pad`
## metres are the painted launch pad.
class_name LevelDump
extends RefCounted

const KIND := "dump_truck"
## The bed's tops for the reach rules: the floor written as this many steps.
const PIECES := 3

static func spec() -> Dictionary:
	return LevelCatalog.VEHICLES[KIND].bed

static func has_bed(kind: String) -> bool:
	return (LevelCatalog.VEHICLES.get(kind, {}) as Dictionary).has("bed")

# ---- the plan --------------------------------------------------------------------------

## A tip or kick behaviour of vehicle `v`'s flow, called by LevelSim._drive on
## every plan step: records each line crossing as a segment of the bed's program.
static func drive(sim: LevelSim, v: Dictionary, b: Dictionary) -> void:
	if not has_bed(String(v.kind)):
		return
	var s := float(v.s)
	if not v.has("bed"):
		v.bed = {"segs": [], "seen": {}}
	var bed: Dictionary = v.bed
	var key := "%s|%s" % [b.type, str(b.get("at", b.get("lines", "")))]
	var first := not (bed.seen as Dictionary).has(key)
	var before := s if first else float(bed.seen[key])
	bed.seen[key] = s
	var speed := maxf(float(v.v), 0.1)
	var easy := sim.plan.difficulty == "easy"
	var brutal := sim.plan.difficulty == "brutal"
	var strobe := float(b.get("strobe_easy", 1.2)) if easy else float(b.get("strobe", 0.8))
	match String(b.type):
		"tip":
			var at := float(b.at)
			if first and s >= at:
				if s < float(b.lower) and (bed.segs as Array).is_empty():
					# Already tipped when the plan first sees it (unless prime() did it).
					bed.segs.append(_seg("tip", -INF, INF, b, strobe, brutal))
			elif before < at and s >= at:
				var cross := sim.time - LevelPlan.DT - (s - at) / speed
				bed.segs.append(_seg("tip", cross + strobe, INF, b, strobe, brutal))
			var lower := float(b.lower)
			if (not first and before < lower and s >= lower) or (first and s >= lower and not (bed.segs as Array).is_empty()):
				var cross_down := sim.time - LevelPlan.DT - (s - lower) / speed
				for seg: Dictionary in bed.segs:
					if String(seg.kind) == "tip" and float(seg.down) == INF:
						seg.down = maxf(cross_down, float(seg.up) + float(seg.raise))
		"kick":
			if first:
				return          # a line it was already past when the plan first saw it has fired before
			var lines: Array = b.lines_brutal if brutal and not (b.get("lines_brutal", []) as Array).is_empty() else b.lines      # fewer lines on Brutal (2-7)
			for line: Variant in lines:
				var at := float(line)
				if before < at and s >= at:
					var cross := sim.time - LevelPlan.DT - (s - at) / speed
					var seg := _seg("kick", cross + strobe, INF, b, strobe, brutal)
					seg.down = float(seg.up) + float(seg.raise) + float(b.get("hold", 1.5))
					bed.segs.append(seg)

## A vehicle the plan has not stepped yet (a level waiting for its first
## input): its bed as the first step will find it, so a truck tipped from load
## shows its bed up from the first frame.
static func prime(sim: LevelSim, v: Dictionary) -> void:
	if v.has("bed") or not has_bed(String(v.kind)):
		return
	for f: Dictionary in sim.plan.flows:
		if String(f.id) != String(v.flow):
			continue
		for b: Dictionary in f.get("behaviours", []):
			if String(b.type) == "tip" and float(v.s) >= float(b.at) and float(v.s) < float(b.lower):
				v.bed = {"segs": [_seg("tip", -INF, INF, b, 0.0, sim.plan.difficulty == "brutal")], "seen": {}}
				return
	v.bed = {"segs": [], "seen": {}}

static func _seg(kind: String, up: float, down: float, b: Dictionary, strobe: float, brutal: bool) -> Dictionary:
	var raise := float(b.get("raise", 1.5 if kind == "tip" else 0.3))
	if brutal and float(b.get("raise_brutal", -1.0)) > 0.0:
		raise = float(b.raise_brutal)
	return {"kind": kind, "up": up, "down": down, "strobe": strobe, "raise": raise,
		"angle": float(b.get("angle", 30.0 if kind == "tip" else 35.0)), "drop": float(b.get("drop", 2.0))}

# ---- the bed's program on the plan clock ------------------------------------------------

## The bed's angle in degrees at plan time t (0: down). `bed` is a plan
## vehicle's `bed` entry (or {} for a bed that never moves).
static func angle(bed: Dictionary, t: float) -> float:
	var best := 0.0
	for seg: Dictionary in bed.get("segs", []):
		best = maxf(best, _seg_angle(seg, t))
	return best

static func _seg_angle(seg: Dictionary, t: float) -> float:
	var a := float(seg.angle)
	var up := float(seg.up)
	var down := float(seg.down)
	if t < up:
		return 0.0
	if t >= down:
		var u := (t - down) / float(seg.drop)
		return 0.0 if u >= 1.0 else a * (1.0 - _smooth(u))
	var r := (t - up) / float(seg.raise)
	if r >= 1.0:
		return a
	return a * (r if String(seg.kind) == "kick" else _smooth(r))

static func _smooth(u: float) -> float:
	return u * u * (3.0 - 2.0 * u)

## Degrees per second the bed turns at plan time t (positive: lifting).
static func rate(bed: Dictionary, t: float) -> float:
	var h := 0.0005
	return (angle(bed, t + h) - angle(bed, t - h)) / (2.0 * h)

## True while the cab's amber strobe runs (the warning before a raise).
static func strobing(bed: Dictionary, t: float) -> bool:
	for seg: Dictionary in bed.get("segs", []):
		if t >= float(seg.up) - float(seg.strobe) and t < float(seg.up):
			return true
	return false

## The kick of the bed at plan time t: {} when none is warning or raising,
## else {up (when the raise starts), end (when it stops dead), strobe_from}.
static func kick_at(bed: Dictionary, t: float) -> Dictionary:
	for seg: Dictionary in bed.get("segs", []):
		if String(seg.kind) != "kick":
			continue
		var from := float(seg.up) - float(seg.strobe)
		var end := float(seg.up) + float(seg.raise)
		if t >= from and t <= end:
			return {"up": float(seg.up), "end": end, "strobe_from": from}
	return {}

## True when the bed is moving, or a raise is announced, at any time in [t0, t1].
static func busy(bed: Dictionary, t0: float, t1: float) -> bool:
	for seg: Dictionary in bed.get("segs", []):
		var from := float(seg.up) - float(seg.strobe)
		var lift_end := float(seg.up) + float(seg.raise)
		var down := float(seg.down)
		if from <= t1 and lift_end >= t0:
			return true
		if down < INF and down <= t1 and down + float(seg.drop) >= t0:
			return true
	return false

## Speed (m/s) of a point `r` metres from the hinge along the floor, at plan time t.
static func pad_speed(bed: Dictionary, t: float, r: float) -> float:
	return deg_to_rad(rate(bed, t)) * r

# ---- shapes -----------------------------------------------------------------------------

## Where a point `r` metres from the hinge along the floor is, at `deg`:
## Vector2(metres ahead of the vehicle's middle, height above the road).
static func floor_point(r: float, deg: float) -> Vector2:
	var sp := spec()
	var a := deg_to_rad(deg)
	return Vector2(float(sp.hinge) + r * cos(a), float(sp.floor) + r * sin(a))

## The tops of a dump truck with its bed at `deg`, in the catalog's form
## ([from, to, height, width], metres ahead of the middle): the cab, then the
## floor as PIECES steps (rear first), each at its middle's height. A tilted
## floor written as steps is how the reach rules read slopes (LevelReach.STEP_UP).
static func tops(deg: float) -> Array:
	var sp := spec()
	var out: Array = []
	var cab: Array = (LevelCatalog.VEHICLES[KIND].tops as Array).back()
	var piece := float(sp.length) / float(PIECES)
	for i in PIECES:
		var a := floor_point(piece * float(i), deg)
		var b := floor_point(piece * float(i + 1), deg)
		out.append([a.x, b.x, (a.y + b.y) * 0.5, float(sp.width)])
	out.append(cab.duplicate())
	return out

## The same as Hull tops (vehicle frame: x right, y up, front toward -z; y0 at
## z0, the front end), for the bot: the cab and the floor as one slope.
static func hull_tops(deg: float) -> Array:
	var sp := spec()
	var cab: Array = (LevelCatalog.VEHICLES[KIND].tops as Array).back()
	var rear := floor_point(0.0, deg)
	var lip := floor_point(float(sp.length), deg)
	var hw := float(sp.width) * 0.5
	var cw := float(cab[3]) * 0.5
	return [
		{"name": "cab", "x0": -cw, "x1": cw, "z0": -float(cab[1]), "z1": -float(cab[0]), "y0": float(cab[2]), "y1": float(cab[2])},
		{"name": "bed", "x0": -hw, "x1": hw, "z0": -lip.x, "z1": -rear.x, "y0": lip.y, "y1": rear.y},
	]

## The tops a trace entry stands for (its own when its bed is up), else the catalog's.
static func entry_tops(entry: Dictionary) -> Array:
	if entry.has("tops"):
		return entry.tops
	return LevelCatalog.VEHICLES[String(entry.kind)].tops

## What a trace frame records for a dump truck: its bed angle, its tops when
## the bed is up, `kick` while a kick is announced or rising (with the pad's
## speed up and back while it rises: `kick_up`, `kick_back`), and `bed_busy`
## while the bed moves or a raise is announced.
static func snapshot(v: Dictionary, t: float, snap: Dictionary) -> void:
	if not v.has("bed"):
		return
	var deg := angle(v.bed, t)
	snap.bed_deg = deg
	if deg > 0.5:
		snap.tops = tops(deg)
	var k := kick_at(v.bed, t)
	if not k.is_empty():
		snap.kick = k
		if t >= float(k.up):
			var sp := spec()
			var pad := pad_speed(v.bed, t, float(sp.length) - float(sp.pad) * 0.5)
			snap.kick_up = pad * cos(deg_to_rad(deg))
			snap.kick_back = pad * sin(deg_to_rad(deg))
	if busy(v.bed, t, t):
		snap.bed_busy = true

## A take-off from top `ta` of trace entry `a` that is a launch, for the reach
## rules ({} when it is not): `up` m/s added to the jump, `keep` the share of
## the run speed that stays along the road, `fwd` m/s added along it.
##   - a kicking pad while it rises: the pad's own speed (measured in the game:
##     the runner keeps it; test_dump);
##   - the front step of a bed that is up and still: a runner who ran up it
##     keeps the climb, run speed x sin(angle) up and x cos(angle) along
##     (measured: 14.1 m/s up off a 30 degree bed; the plan counts 9.2 + 5.0).
static func launch(a: Dictionary, ta: Array, speed: float) -> Dictionary:
	if not a.has("tops") or not a.has("bed_deg"):
		return {}
	var front: Array = (a.tops as Array)[PIECES - 1]
	if not is_equal_approx(float(ta[0]), float(front[0])) or not is_equal_approx(float(ta[2]), float(front[2])):
		return {}
	if a.has("kick_up"):
		return {"up": float(a.kick_up), "keep": 1.0, "fwd": -float(a.kick_back)}
	if a.has("bed_busy"):
		return {}
	var rad := deg_to_rad(float(a.bed_deg))
	return {"up": speed * sin(rad), "keep": cos(rad), "fwd": 0.0}
