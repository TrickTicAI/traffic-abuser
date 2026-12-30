## The hand-built courses of the core card, as plain data: the First Run (what
## the maintainer plays first) and three grey-box developer fixtures. The level
## system builds its levels from LevelDef instead; these stay as
## test fixtures.
##
## A track: one road (RoadPath pieces, lanes, gaps), traffic (each vehicle with
## a lane, a start distance, a speed and a plan of events keyed by its own
## distance along the road), static props, the vehicle the player starts on,
## the distance of the finish gate, and checkpoints (each an authored restart
## formation: where every vehicle is when the player is put back there).
class_name Tracks

const IDS: Array[String] = ["a", "b", "c"]      # the developer fixture tracks
const ALL: Array[String] = ["run", "a", "b", "c"]
const DEFAULT := "run"                            # what the game opens with: the First Run

## A track as the tuning in use drives it. Every authored vehicle speed is
## multiplied by the tuning's traffic scale. The First Run also spaces its
## convoys for the tuning's reach (see _first_run); the fixtures keep their
## spacing.
static func get_track(id: String, tuning: Tuning = null) -> Dictionary:
	var t := tuning if tuning != null else Tuning.active()
	match id:
		"a": return _scaled(_track_a(), t.traffic_scale)
		"b": return _scaled(_track_b(), t.traffic_scale)
		"c": return _scaled(_track_c(), t.traffic_scale)
		_: return _first_run(t)

## Every speed of a track's traffic (cruising speeds and the speeds its plans
## set) times `k`.
static func _scaled(track: Dictionary, k: float) -> Dictionary:
	track["traffic_scale"] = k
	if is_equal_approx(k, 1.0):
		return track
	var lists: Array = [track.traffic]
	for cp: Dictionary in track.get("checkpoints", []):
		lists.append(cp.traffic)
	for list: Array in lists:
		for spec: Dictionary in list:
			spec.speed = float(spec.speed) * k
			if spec.has("cruise"):
				spec.cruise = float(spec.cruise) * k
			for ev: Dictionary in spec.get("plan", []):
				if ev.has("speed"):
					ev.speed = float(ev.speed) * k
	return track

## Evenly spaced vehicles in one lane. `kinds` repeats along the lane.
static func _lane(lane: int, speed: float, from_s: float, to_s: float, spacing: float, kinds: Array, plan: Array = []) -> Array:
	var out := []
	var s := from_s
	var i := 0
	while s <= to_s:
		out.append({"kind": kinds[i % kinds.size()], "lane": lane, "s": s, "speed": speed, "plan": plan.duplicate(true)})
		s += spacing
		i += 1
	return out

## One vehicle. Extra keys: plan, headway, min_gap, cruise, stop_at,
## "cargo": false (nothing strapped on: an empty flatbed), "broken": true (a
## wreck from the start, standing with its hazard lights on).
static func _v(kind: String, lane: int, s: float, speed: float, extra := {}) -> Dictionary:
	var out := {"kind": kind, "lane": lane, "s": s, "speed": speed}
	out.merge(extra)
	return out

## Body lengths, bumper to bumper (the level sheets place a vehicle by its front bumper).
const LENGTH := {"van": 7.0, "flatbed": 14.0, "tanker": 13.0, "carrier": 18.0, "sweeper": 5.0}
## A convoy vehicle keeps this share of its flow's written gap to the one
## ahead, plus this many seconds of travel (the level system's numbers), so a
## convoy written with 3 m gaps drives with 3 m gaps.
const KEEP_SHARE := 0.6
const KEEP_HEADWAY := 0.05

## A stream of vehicles the way a level sheet writes one: the front vehicle's
## front bumper at `front`, each next one `gap` metres behind the one before
## it, `kinds` repeating down the stream. Flatbeds are empty.
static func _flow(id: String, lane: int, speed: float, kinds: Array, gap: float, front: float, count: int) -> Array:
	var out := []
	var at := front
	for k in count:
		var kind := String(kinds[k % kinds.size()])
		var length := float(LENGTH[kind])
		out.append({"kind": kind, "lane": lane, "s": at - length * 0.5, "speed": speed, "flow": id, "cargo": false,
			"min_gap": gap * KEEP_SHARE, "headway": KEEP_HEADWAY})
		at -= length + gap
	return out

## How many vehicles of a stream fit between two distances with the front
## one's front at `to` (the level builder's fill()).
static func _fill(kinds: Array, gap: float, from: float, to: float) -> int:
	var rear := to
	var n := 0
	while n < 400:
		var length := float(LENGTH[String(kinds[n % kinds.size()])])
		if rear - length < from:
			break
		rear -= length + gap
		n += 1
	return n

## The First Run: level 1-1 "Clock In", built by hand from that level's build
## sheet (the level design notes) and from nothing
## else, so the level system's script of 1-1 and this are the same level.
## The sheet counts lanes from 1 and the road from 0: its L1, L2, L3 are lanes
## 0, 1, 2 here.
##
##   road    3 lanes; straight 360, left curve 12 degrees radius 600, straight;
##           gate at 1,100 m (the road goes on behind it for the traffic ahead)
##   v0      your van: lane 1 (L2), 20 m/s, front at 40 m
##   fa      an empty flatbed 3 m ahead of it: the first hop, down onto a deck
##   l2_main lane 1, 20 m/s: van, van, empty flatbed, 4 m apart, fronts 110 to 560 m
##   l3_decks lane 2 (L3), 18 m/s: 39 empty flatbeds 3 m apart, the front one's
##           front at 710 m: the sideways hop, and the safe way to the gate
##   l1_vans lane 0 (L1), 23 m/s: vans 3 m apart, fronts 30 to 520 m: the fast
##           line, a diagonal jump; one that falls short lands on fa's deck
##   g1      a gantry at 520 m, 4.4 m clear: stand on a deck, slide on a van
##   cp      checkpoint at 680 m: back on an empty flatbed in lane 1, the
##           traffic where the plan has it 19.7 s in
##   crash   when you pass 720 m, the first L1 van with its rear 60 m or more
##           ahead of you signals for 2.0 s, then brakes at 9 m/s² and slews
##           into the median barrier; the L1 vans behind it brake at 7 m/s² to
##           a stop, stand 10 s and drive on
##
## One number is not the sheet's: the vans behind the crash start braking
## 0.08 s after one another, not 0.3 s. Vans 3 m apart at 23 m/s that each
## wait 0.3 s run into the one ahead (0.3 s is 6.9 m).
##
## The numbers above are the first build's (the "first" preset). A tuning
## changes them so the level stays the same level for a faster runner:
##   speeds     times its traffic scale (k)
##   gaps       longer by what a base jump reaches beyond the first build's
##              (Tuning.gap_extra), so a jump lands on the next vehicle where
##              it landed before
##   the road   unchanged (gantry, checkpoint, crash trigger and gate stay put),
##              so everything on it happens 1/k as late: the checkpoint's
##              formation is the traffic 19.7 / k seconds in
##   the crash  the van that signals is 60 k metres ahead; the vans behind
##              start braking 0.08 / k s apart (the same metres); the 2 s of
##              warning and the 10 s they stand are a person's time and stay.
##              The braking stays 9 and 7 m/s²: it is what the tyres hold
##              (grip 1.1, 10.8 m/s²), so faster traffic takes k times as long
##              and k² as far to stop. Asked to brake k times as hard, the
##              van that crashes slides into the barrier at speed, bounces
##              back into its lane and the vans behind run into it (measured
##              at k = 1.25 and 1.5). For the same reason it leaves its lane
##              at once but closes on the barrier only when it is slow (see
##              TrackCourse.SLEW_CLOSE_SPEED)
static func _first_run(tuning: Tuning = null) -> Dictionary:
	var tune := tuning if tuning != null else Tuning.active()
	var k := tune.traffic_scale
	var extra := tune.gap_extra()
	var near := 3.0 + extra
	var wide := 4.0 + extra
	var main: Array = ["van", "van", "flatbed"]
	var traffic := []
	traffic += _flow("v0", 1, 20.0 * k, ["van"], near, 40.0, 1)                # 0: yours
	traffic += _flow("fa", 1, 20.0 * k, ["flatbed"], near, 40.0 + near + 14.0, 1)   # 1
	traffic += _flow("l2_main", 1, 20.0 * k, main, wide, 560.0, _fill(main, wide, 110.0, 560.0))
	traffic += _flow("l3_decks", 2, 18.0 * k, ["flatbed"], near, 710.0, _fill(["flatbed"], near, 47.0, 710.0))
	traffic += _flow("l1_vans", 0, 23.0 * k, ["van"], near, 520.0, _fill(["van"], near, 20.0, 520.0))
	# The checkpoint: the same traffic 19.7 s in, and an empty flatbed with its
	# front at 680 m in lane 1 to stand on. What would be in its way is left out.
	var t := 19.7 / k
	var deck: Dictionary = _flow("cp_crash", 1, 20.0 * k, ["flatbed"], wide, 680.0, 1)[0]
	var mid := [deck]
	for spec: Dictionary in traffic:
		var v := spec.duplicate(true)
		v.s = float(v.s) + float(v.speed) * t
		if int(v.lane) == 1 and absf(float(v.s) - float(deck.s)) < float(LENGTH[String(v.kind)]) * 0.5 + 7.0 + wide:
			continue
		mid.append(v)
	return {
		"traffic_scale": k, "gap_extra": extra,
		"id": "run", "title": "First Run",
		"origin": Vector3.ZERO, "heading": 0.0,
		"pieces": [{"straight": 360.0}, {"arc": 12.0, "radius": 600.0}, {"straight": 634.3 + 400.0}],
		"lanes": 3, "gaps": [], "median": 3.0, "kill_depth": 4.0,
		"finish_s": 1100.0,
		"window": {"behind": 90.0, "ahead": 260.0, "rails": 60.0},
		"traffic": traffic,
		"start_vehicle": 0,
		"checkpoints": [{"at_s": 680.0, "traffic": mid, "start_vehicle": 0}],
		"events": [{"player_s": 720.0, "crash": {"flow": "l1_vans", "ahead": 60.0 * k, "lights": 2.0, "brake": 9.0,
			"follow_brake": 7.0, "stagger": 0.08 / k, "hold": 10.0}}],
		"props": [
			{"kind": "gantry", "s": 520.0, "clear": 4.4, "thick": 0.6, "depth": 0.6},
			{"kind": "barrier", "from": -40.0, "to": 1500.0, "height": 1.1},
			{"kind": "board", "s": 250.0, "text": "NIGHT FREIGHT: LANES 1-3 OPEN"},
		],
	}

## A: a straight four-lane convoy. Lanes run at 18, 22, 27 and 31 m/s, so roofs
## slide past each other. The start lane is held at a stop line ahead: riding
## the start van never reaches the finish.
## It is also where pickups are tried out: a nitro over the start lane, a
## coin magnet over lane 1, a shield and a freeze further on. (Coins are a
## level's: see levels/ and LevelCoins.)
static func _track_a() -> Dictionary:
	var traffic := []
	traffic += _lane(0, 18.0, 0.0, 360.0, 24.0, ["van", "flatbed", "van", "sweeper"], [{"at_s": 520.0, "stop_at": 640.0}])
	traffic += _lane(1, 22.0, -46.0, 420.0, 26.0, ["van", "tanker", "van", "carrier"])
	traffic += _lane(2, 27.0, -150.0, 330.0, 30.0, ["carrier", "van", "van", "flatbed"])
	traffic += _lane(3, 31.0, -260.0, 240.0, 34.0, ["van", "tanker", "van"])
	return {
		"id": "a", "title": "A  Convoy",
		"origin": Vector3.ZERO, "heading": 0.0,
		"pieces": [{"straight": 1500.0}],
		"lanes": 4, "gaps": [],
		"finish_s": 1100.0,
		"traffic": traffic,
		"start_vehicle": 0,
		"props": [],
		"pickups": [
			{"id": "a.nitro", "kind": "nitro", "s": 120.0, "side": -5.4, "height": 4.3},
			{"id": "a.magnet", "kind": "coin_magnet", "s": 160.0, "side": -1.8, "height": 4.3},
			{"id": "a.shield", "kind": "shield", "s": 320.0, "side": -1.8, "height": 4.3},
			{"id": "a.freeze", "kind": "freeze", "s": 420.0, "side": 1.8, "height": 4.3},
		],
	}

## B: a roadblock, a pile-up, and the road out in two places.
##   - Lanes 0 and 1 are shut by a block at 330 m. Lane 0 does not brake (its
##     drivers stop looking ahead at 200 m): each piles into the block or the
##     wreck before it. Lane 1 (yours) stops in a queue.
##   - Lane 2 squeezes past at 12 m/s and is held at the first gap (560 m).
##   - A ramp for feet stands in lane 1 at the gap's edge: up it, over the 9 m
##     gap onto a slab, a 6.5 m gap after that, and the finish on the far slab.
static func _track_b() -> Dictionary:
	var traffic := []
	traffic += _lane(1, 20.0, 0.0, 132.0, 22.0, ["van", "van", "flatbed", "van"], [{"at_s": 180.0, "stop_at": 322.0}])
	traffic += _lane(0, 24.0, -150.0, -30.0, 40.0, ["van", "sweeper", "van", "tanker"], [{"at_s": 200.0, "blind": true}])
	traffic += _lane(2, 12.0, -260.0, 110.0, 26.0, ["van", "carrier", "van", "van", "tanker"], [{"at_s": 430.0, "stop_at": 556.0}])
	var wide := 3.0 * Road.LANE_WIDTH + 2.0 * Road.SHOULDER
	return {
		"id": "b", "title": "B  Gaps",
		"origin": Vector3.ZERO, "heading": 0.0,
		"pieces": [{"straight": 760.0}],
		"lanes": 3, "gaps": [[560.0, 569.0], [600.0, 606.5]],
		"finish_s": 625.0,
		"traffic": traffic,
		"start_vehicle": 0,
		"props": [
			{"kind": "block", "s": 331.0, "side": -1.8, "size": Vector3(7.6, 2.6, 2.0), "safe": true},
			{"kind": "ramp", "s": 546.0, "side": 0.0, "width": 3.4, "length": 14.0, "height": 3.4, "safe": true},
			{"kind": "block", "s": 584.5, "side": 0.0, "size": Vector3(wide, 0.8, 31.0), "safe": true},
			{"kind": "block", "s": 623.0, "side": 0.0, "size": Vector3(wide, 0.8, 33.0), "safe": true},
		],
	}

## C: curves, hills and a carrier's ramp. The road swings left up a hill,
## right down the other side and left again, climbing. You start on the low
## deck of a flatbed that stops in the second curve; the carriers passing on
## the right are too tall to jump onto from there, except by their ramp.
static func _track_c() -> Dictionary:
	var traffic := [_v("flatbed", 1, 0.0, 17.0, {"plan": [{"at_s": 250.0, "stop_at": 330.0}]})]
	traffic += _lane(1, 17.0, 110.0, 170.0, 30.0, ["van", "sweeper", "van"])
	traffic += _lane(2, 21.0, -220.0, -28.0, 48.0, ["carrier", "carrier", "van", "carrier", "carrier"])
	traffic += _lane(0, 19.0, -150.0, 90.0, 30.0, ["van", "tanker", "van", "sweeper"])
	return {
		"id": "c", "title": "C  Curves",
		"origin": Vector3.ZERO, "heading": 0.0,
		"pieces": [
			{"straight": 160.0},
			{"arc": 50.0, "radius": 150.0, "rise": 5.0},
			{"straight": 80.0, "rise": 3.0},
			{"arc": -70.0, "radius": 130.0, "rise": -6.0},
			{"straight": 120.0},
			{"arc": 30.0, "radius": 200.0, "rise": 6.0},
			{"straight": 240.0},
		],
		"lanes": 3, "gaps": [],
		"finish_s": 880.0,
		"traffic": traffic,
		"start_vehicle": 0,
		"props": [],
	}
