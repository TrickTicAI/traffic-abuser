## A section is expressed in the moving frame of its convoy. The last roof
## (always a carrier) is the next section's first. Only checked sections are
## handed to the spawner. Indexes in the plan are independent of frame rate.
class_name InfinitePlan
extends RefCounted

const MODES := ["endless", "redline"]
const REDLINE_STEP := 250.0
const JUMPS := 8
const KITS := {
	1: {"sky": "night_port", "drop": "hz_cargo_crate", "victim": "van", "turn": 1.0,
		"fleet": ["van", "tanker", "carrier", "flatbed_crates"]},
	2: {"sky": "dry_run", "drop": "w2_boulder", "victim": "double_trailer", "turn": -1.0,
		"fleet": ["tanker", "van", "tanker", "flatbed_crates"]},
}

var fast: bool
var worlds: Array
var rng := RandomNumberGenerator.new()
var count := 0
var last: Dictionary
var foot_speed: float
var warning: float

static func unlocked(data: UiData) -> Array:
	var open := []
	for entry: Dictionary in data.levels:
		var world := int(entry.world)
		if KITS.has(world) and not open.has(world) and data.level_open(entry):
			open.append(world)
	return open if not open.is_empty() else [1]

func _init(mode: String, value: int, kits: Array) -> void:
	fast = mode == "redline"
	foot_speed = 17.5 if fast else 12.5
	warning = 1.05 if fast else 1.45
	rng.seed = value
	worlds = kits
	last = roof("carrier", 1, 0.0)

static func roof(kind: String, lane: int, at: float) -> Dictionary:
	return {"kind": kind, "lane": lane, "side": (lane - 1) * Road.LANE_WIDTH, "s": at, "v": 0.0}

## Aim for the row of boxes on a loaded truck, never its low tail.
static func landing(kind: String) -> Array:
	return LevelCatalog.VEHICLES[kind].tops[2 if kind == "flatbed_crates" else 0]

func speed(metres: float) -> float:
	if not fast:
		return 21.0 + 10.0 * metres / (metres + 2000.0)
	# Each 250 m surge takes 50 m to come in, so takeoffs keep their
	# momentum. Smaller late gains keep the convoy steering through bends.
	var step := floorf(metres / REDLINE_STEP)
	var surge := maxf(0.0, step - 1.0 + smoothstep(0.0, 50.0, fmod(metres, REDLINE_STEP)))
	return 36.0 + 20.0 * surge / (surge + 5.0)

func runner_speed(metres: float) -> float:
	return foot_speed + (speed(metres) - speed(0.0)) * (0.30 if fast else 0.25)

func section(metres: float) -> Dictionary:
	var world: int = worlds[count % worlds.size()]
	var pressure := metres / (metres + 1000.0)
	var rows: Array
	var route: Array
	for attempt in 9:
		rows = _draw(world, pressure, attempt == 8)
		route = search(rows)
		if not route.is_empty():
			last = rows.back()
			count += 1
			return {"world": world, "rows": rows, "route": route}
	push_error("Even the conservative convoy failed its route check")
	return {}

func _draw(world: int, pressure: float, fallback: bool) -> Array:
	var rows := [last]
	var fleet: Array = KITS[world].fleet
	# Pick the beats separately from the targets. At most one drop gets
	# a second truck. A sparse section has just one roof for every jump.
	var beats := []
	var at := rng.randi_range(1, 3)
	while at < JUMPS and beats.size() < 3:
		beats.append(at)
		at += rng.randi_range(2, 4)
	var sparse := fallback or rng.randf() < 0.55
	var turn: int
	if sparse:
		turn = rng.randi_range(2, JUMPS - 1)
	else:
		# Leave one jump to line up for a two-lane escape.
		var first := 1 if beats[0] == 1 else 0
		turn = beats[rng.randi_range(first, beats.size() - 1)]
	var side := 2 * rng.randi_range(0, 1)
	var open_lane := rng.randi_range(0, 1) == 1
	var crates := [rng.randi_range(1, 3), rng.randi_range(5, 7)]
	for i in range(1, JUMPS + 1):
		var a: Dictionary = rows.back()
		var lane := int(a.lane)
		var kind: String = "carrier" if fallback else fleet[rng.randi_range(0, fleet.size() - 1)]
		if i in crates:
			kind = "flatbed_crates"
		if i == JUMPS:
			kind = "carrier"
			lane = 1
		elif i == turn - 1:
			lane = side
		elif i == turn:
			lane = 2 - side
		elif a.has("bait"):
			lane = 1
		elif i % 3 == 0 or rng.randf() < 0.20 + pressure * 0.38:
			lane = 1 if lane != 1 else 2 * rng.randi_range(0, 1)
		# Short pairs, followed by a committed leap to the next group.
		var gap := 7.0
		if not fallback:
			gap += rng.randf_range(0.0, 0.8) + 1.45 * pressure
			if sparse and absi(i - turn) <= 1:
				gap += 1.2
			elif i % 3 == 0:
				gap += 0.9
			elif kind != "carrier":
				gap -= 1.4
			if fast:
				gap += 2.2
		if not fast and absi(lane - int(a.lane)) == 2:
			gap = minf(gap, 8.0)
		var ta := landing(a.kind)
		var tb := landing(kind)
		var spacing := float(ta[1]) - float(tb[0]) + gap
		if a.lane == lane:
			spacing = maxf(spacing, _clearance(a.kind, kind))
		var b := roof(kind, lane, float(a.s) + spacing)
		if not sparse and i == turn:
			var victim: String = KITS[world].victim
			# The long trailer loses ground on impact. Leave extra room
			# for its tail to swing past the launch truck on the way out.
			var runout := 6.0 if victim == "double_trailer" else 0.0
			var clear_at := float(a.s) + _clearance(a.kind, victim) + runout
			b.bait = roof(victim, side, maxf(float(b.s) + 3.0, clear_at))
			b.bait.drop = {"target": "fork", "lane": side, "offset": -6.0 if victim == "double_trailer" else 0.0}
		elif i in beats:
			if open_lane and not fallback:
				var empty := (lane + rng.randi_range(1, 2)) % 3
				b.drop = {"target": "road", "lane": empty, "offset": rng.randf_range(-3.0, 3.0)}
			else:
				var ahead := lerpf(tb[0], tb[1], rng.randf_range(0.45, 0.72))
				b.drop = {"target": "roof", "lane": lane, "offset": ahead}
			open_lane = not open_lane
		rows.append(b)
	return rows

static func _clearance(a: String, b: String) -> float:
	return (float(LevelCatalog.VEHICLES[a].length) + float(LevelCatalog.VEHICLES[b].length)) * 0.5 + 1.3

## Route search in the common moving frame. Every candidate keeps
## the same offset until stepped on. Follow
## the largest roof, leaving room inside both edges, without powers or Flow.
## The warning only starts on contact, so a route never loses a future roof.
func search(rows: Array) -> Array:
	if rows.size() < 2:
		return []
	# Include the trucks that get hit. They still need room in formation
	# before the drop, even when the runner skips over a roof.
	var lanes := {}
	var trucks := []
	for row: Dictionary in rows:
		trucks.append(row)
		if row.has("bait"):
			trucks.append(row.bait)
	for truck: Dictionary in trucks:
		if lanes.has(truck.lane):
			var prior: Dictionary = lanes[truck.lane]
			if float(truck.s) - float(prior.s) < _clearance(prior.kind, truck.kind) - 0.001:
				return []
		lanes[truck.lane] = truck
	# A drop marked on the road belongs in open space, including its
	# full footprint and a metre of clearance from the nearest bumper.
	for row: Dictionary in rows:
		if not row.has("drop") or row.drop.target != "road":
			continue
		var strike := float(row.s) + float(row.drop.offset)
		for truck: Dictionary in trucks:
			var half := float(LevelCatalog.VEHICLES[truck.kind].length) * 0.5
			if truck.lane == row.drop.lane and absf(truck.s - strike) < half + InfiniteDrop.RADIUS + 1.0:
				return []
	var paths := {0: [0]}
	var runner := LevelRoutes.safe()
	for i in rows.size():
		if not paths.has(i):
			continue
		var a: Dictionary = rows[i]
		for j in range(i + 1, rows.size()):
			var b: Dictionary = rows[j]
			var ds := float(b.s) - float(a.s)
			if ds > LevelRoutes.SEARCH_RANGE:
				break
			if paths.has(j) or (b.has("bait") and b.lane == b.bait.lane):
				continue
			var ta := landing(a.kind)
			var tb := landing(b.kind)
			var air := LevelReach.air_time_double(float(tb[2]) - float(ta[2]))
			var pa := float(ta[1]) - 0.65
			var pb := ds + float(tb[0]) + 0.85
			var side := float(b.side) - float(a.side)
			var crossing := (pa - float(ta[0])) / foot_speed
			# A marked landing starts its own countdown on contact.
			var window := warning if a.has("drop") and a.drop.target == "roof" else warning + 0.25
			if crossing + 0.15 >= window:
				continue
			if Vector2(pb - pa, side).length() > foot_speed * air * float(runner.margin):
				continue
			if not LevelReach.flight_clear(a.kind, b.kind, ta, tb, pa, 0.0, pb, side, ds, side, 0.0, air, true):
				continue
			paths[j] = paths[i] + [j]
	return paths.get(rows.size() - 1, [])
