## Fixture for meetings with the faces of real, driven vehicles and with what
## stands beside a road: the real Game, a runner put in the air beside a face
## (a spawn, the one time a position is set) and driven from there by key and
## mouse events, and a tick-by-tick record of what the face did to him.
##
## What a truck's face does to a runner in the air is in the design document
## ("The hold"): a side or a back catches him, he rides with the truck and
## slides down slowly while the grip lasts, and a jump from it is a kick away
## or a climb over; a front throws. `meet` measures exactly that, against the
## same hull data the physics uses.
class_name ContactLab
extends RoadsideLab

const FACES: Array[String] = ["left", "right", "rear", "front"]
const UPRIGHT := 0.3              # a surface whose normal has less of Y than this is a face (Player.WALL_NORMAL_Y)

var target: Vehicle
var neighbour: Vehicle            # beside the target, after load_pair

static func open(p_tree: SceneTree, preset := "") -> ContactLab:
	var lab := ContactLab.new()
	lab.begin(p_tree, preset)
	return lab

## A road with one vehicle of `kind` in the middle lane at `speed` (the
## target) and the runner's own van in the next lane, far behind it.
func load_target(kind: String, speed: float, cargo := false) -> void:
	await load_road([
		EdgeLab.vehicle("van", 0, 200.0, speed),
		EdgeLab.vehicle(kind, 1, 300.0, speed, {"cargo": cargo}),
	])
	target = game.traffic.vehicles[1]
	neighbour = null

## The same, with a second vehicle of `kind` beside the target in the third lane.
func load_pair(kind: String, speed: float) -> void:
	await load_road([
		EdgeLab.vehicle("van", 0, 200.0, speed),
		EdgeLab.vehicle(kind, 1, 300.0, speed),
		EdgeLab.vehicle(kind, 2, 300.0, speed),
	])
	target = game.traffic.vehicles[1]
	neighbour = game.traffic.vehicles[2]

# --- where a face is ------------------------------------------------------------

## The solid volume of a vehicle as the physics has it, in its own frame.
static func solid(v: Vehicle, local: Vector3) -> float:
	return v.sdf(local)

## Which way the nearest surface of the hull faces, seen from a point outside it.
static func facing(v: Vehicle, local: Vector3) -> Vector3:
	var e := 0.01
	return Vector3(solid(v, local + Vector3(e, 0, 0)) - solid(v, local - Vector3(e, 0, 0)),
		solid(v, local + Vector3(0, e, 0)) - solid(v, local - Vector3(0, e, 0)),
		solid(v, local + Vector3(0, 0, e)) - solid(v, local - Vector3(0, 0, e))).normalized()

## The highest solid point of the column at (x, z), or -INF.
static func column_top(v: Vehicle, x: float, z: float) -> float:
	var y := v.hull.aabb.end.y + 0.5
	while y > 0.0:
		if solid(v, Vector3(x, y, z)) <= 0.0:
			return y
		y -= 0.01
	return -INF

## A place to meet a face: `along` is 0..1 along the face (front to rear on a
## side, left to right on an end), `below` metres under the top of the face
## there. Returns {} when no capsule fits there above the road, else
## {out, tangent, t, top, face (the plane's distance along out), feet (vehicle frame)}.
static func station(v: Vehicle, face: String, along: float, below: float) -> Dictionary:
	var box := v.hull.aabb
	var out: Vector3 = OUT[face]
	var tangent := Vector3(0, 0, 1) if absf(out.x) > 0.5 else Vector3(1, 0, 0)
	var lo := box.position.dot(tangent)
	var hi := box.end.dot(tangent)
	var t := lerpf(lo + 0.5, hi - 0.5, along)
	var half := absf((box.position if out.dot(Vector3.ONE) < 0.0 else box.end).dot(out))
	# The top of the face: the highest solid within a foot's width of the outermost solid of this slice.
	var top := -INF
	var plane := -INF
	var d := half + 0.2
	while d > 0.0 and plane == -INF:
		var y := column_top(v, (out * d + tangent * t).x, (out * d + tangent * t).z)
		if y > 0.6:
			plane = d
			top = y
		d -= 0.02
	if plane == -INF:
		return {}
	var d2 := plane
	while d2 > plane - 0.3:
		top = maxf(top, column_top(v, (out * d2 + tangent * t).x, (out * d2 + tangent * t).z))
		d2 -= 0.02
	var feet_y := top - below
	if feet_y < 0.45:
		return {}
	# As near as the whole capsule can stand to the face, then START_CLEAR back.
	var clear := half + 1.5
	var a := half + 1.5
	while a > 0.0:
		var fits := true
		for i in 9:
			var y := feet_y + lerpf(Player.RADIUS, Player.HEIGHT - Player.RADIUS, float(i) / 8.0)
			if solid(v, out * a + tangent * t + Vector3.UP * y) < Player.RADIUS + 0.01:
				fits = false
				break
		if not fits:
			break
		clear = a
		a -= 0.01
	return {"out": out, "tangent": tangent, "t": t, "top": top, "face": clear - Player.RADIUS, "feet": out * (clear + START_CLEAR) + tangent * t + Vector3.UP * feet_y}

## True when a point of the vehicle's frame is on one of its listed tops (a foot's width of slack).
static func on_a_top(v: Vehicle, q: Vector3) -> bool:
	for t: Dictionary in v.tops():
		var k := clampf((q.z - float(t.z0)) / maxf(float(t.z1) - float(t.z0), 0.001), 0.0, 1.0)
		if q.x >= float(t.x0) - Player.RADIUS and q.x <= float(t.x1) + Player.RADIUS and q.z >= float(t.z0) - Player.RADIUS and q.z <= float(t.z1) + Player.RADIUS \
				and absf(q.y - lerpf(float(t.y0), float(t.y1), k)) < 0.25:
			return true
	return false

## Ticks a free fall takes from `y` (metres over where it ends) at vertical
## speed `vy`, by the controller's own rule: gravity by the sign of the speed.
static func fall_ticks(y: float, vy: float, tuning: Tuning) -> int:
	var n := 0
	while y > 0.0 and n < 2000:
		vy = maxf(vy - (tuning.gravity_up if vy > 0.0 else tuning.gravity_down) * T, -Player.MAX_FALL_SPEED)
		y += vy * T
		n += 1
	return n

# --- one meeting ------------------------------------------------------------------

## Put the runner in the air beside a face of the target and play `mode`:
##   "none"     no key
##   "toward"   the direction into the face held, no jump
##   "slide"    the slide key held (it lets go of a face: no catch)
##   "slide_tap"  the slide key pressed for 3 ticks at the spawn, then let go
##              (with the grab toggle it still lets go: Player.grab_toggle)
##   "climb"    the direction into the face held, jump pressed `press_after`
##              ticks into the hold
##   "along"    looking the way the truck drives, forward held, jump the same
##   "away"     the direction away from the face held, jump the same (and
##              again in every later hold: on the next truck that is a climb)
##   "kick"     no direction, jump the same
## At a face that does not hold (a front), the jump is pressed at the touch.
## `closing` m/s into the face, `drift` m/s along it (the runner left a slower
## or faster lane), `clear` metres between the capsule and the face at the
## spawn. Every key is let go at the first landing. Plays until the runner is
## dead, has stood on something for a quarter of a second, or `seconds` pass.
## Returns:
##   end         "dead: road", "dead: fell", "roof" (on a listed top of the
##               target), "shelf" (on another level part of it), "in the air",
##               "on <body>"
##   ticks       how long it took
##   touch_tick  the tick of the first touch (-1: never); touch_upright: the
##               surface first touched was upright (a face, not a corner or slope)
##   holds       holds begun; hold_on the names of the bodies held, in order;
##               holds_first those before he first stood on anything; reheld
##               those on a face already held since he last stood on anything
##               (a hold that ended because the face ended does not count);
##               stood_on_target: the first thing he stood on was the target;
##               front_holds those on a forward-looking face of the target
##   caught_after  ticks from the first touch to the first hold (-1: none)
##   hold_ticks  how long the first hold lasted; hold_end why it ended
##   hold_drop   metres the feet came down during it
##   hold_slide  the fastest he came down the face, hold_drift the fastest he
##               moved along it, both from a quarter of a second into the hold
##               (m/s, relative to the truck)
##   fired       the take-offs in order; takeoff the kind of the first jump off
##               a face ("wall", "climb"); kick {up, away} what it gave,
##               relative to the face
##   front_kicks wall kicks taken off a forward-looking face of the target
##   ledges, ledges_first (those before he first stood on anything),
##               front_ledges (those at the nose of the target, within Player.FRONT_DEPTH)
##   hands       what the first-person hands started meanwhile, "clip/cause" each
##               (clip "" for the reach before a ledge: "/ledge_ahead")
##   thrown      throws counted
##   late        for a fall to the road with no hold in the way, or after the
##               grip ran out: ticks it took beyond what gravity gives (NAN
##               when the fall met a corner or a slope, or was not such a fall)
##   depth       the deepest the capsule was inside the hull (metres)
##   support     for an end standing on the target: the Y of the direction from
##               the hull to the middle of the round foot (1: straight under it)
func meet(face: String, along: float, below: float, mode: String, closing := 6.0, drift := 0.0, press_after := 30, clear := START_CLEAR, seconds := 3.0, trace := false) -> Dictionary:
	var st := station(target, face, along, below)
	if st.is_empty():
		return {}
	var xf := target.global_transform
	var out: Vector3 = xf.basis * (st.out as Vector3)
	var tangent: Vector3 = xf.basis * (st.tangent as Vector3)
	var at: Vector3 = xf * ((st.feet as Vector3) - (st.out as Vector3) * (START_CLEAR - clear))
	var carrier := target.velocity_at(at)
	var frame := carrier + tangent * drift
	var ahead: Vector3 = xf.basis * Vector3(0, 0, -1)
	var look_at := ahead if mode == "along" else -out
	var p := respawn(at, frame - out * closing, frame, atan2(-look_at.x, -look_at.z))
	var r := {"face": face, "along": along, "below": below, "mode": mode, "closing": closing, "drift": drift, "top": float(st.top),
		"end": "", "ticks": 0, "touch_tick": -1, "touch_upright": false, "holds": 0, "hold_on": [], "caught_after": -1,
		"hold_ticks": 0, "hold_end": "", "hold_drop": 0.0, "hold_slide": 0.0, "hold_drift": 0.0,
		"fired": [], "takeoff": "", "kick": {}, "front_kicks": 0, "ledges": 0, "ledges_first": 0, "thrown": 0,
		"late": NAN, "depth": 0.0, "support": NAN, "feet_end": NAN, "edge": 0, "reheld": 0, "holds_first": 0, "front_holds": 0, "landings": 0, "stood_on_target": false, "lost": 0, "front_ledges": 0}
	var first_frame := Engine.get_physics_frames()
	var throws := [0]
	var caught: Array = []                 # the bodies held, in order
	var released: Array[String] = []
	p.thrown.connect(func(_by: Object, _speed: float) -> void: throws[0] += 1)
	p.face_caught.connect(func(body: Object) -> void: caught.append(body))
	p.face_released.connect(func(why: String) -> void: released.append(why))
	if mode in ["toward", "climb", "along"]:
		key("forward", true)
	if mode in ["slide", "slide_tap"]:
		key("slide", true)
	var jumping := mode in ["climb", "along", "away", "kick"]
	var prev_events := 0
	var prev_jumps := 0
	var prev_landings := 0
	var prev_ledges := 0
	var prev_holds := 0
	var stood := 0
	var jump_down_at := -1
	var landed_once := false
	var hold_from := -1                  # the tick the hold now on began
	var held_keys := {}                  # the faces held since the last landing
	var hold_y := 0.0
	var pressed_in := -1                 # the hold (by number) the jump was last pressed in
	var plain_from := 0                  # the tick of the last take-off, assist, throw or hold
	var plain_y := float((st.feet as Vector3).y)
	var plain_vy := 0.0
	var plain := true
	for i in roundi(seconds * 120.0):
		await tree.physics_frame
		r.ticks = i + 1
		var q := target.global_transform.affine_inverse() * p.global_position
		var rel := target.global_transform.basis.inverse() * (p.linear_velocity - target.velocity_at(p.global_position))
		if not p.alive:
			r.end = "dead: " + p.death_reason
			if p.death_reason == "road" and not landed_once and plain and (caught.is_empty() or (released.size() > 0 and released[0] in ["grip", "let go"])):
				r.late = float(i - plain_from - fall_ticks(plain_y - q.y, plain_vy, p.tuning))
			break
		var gap := INF
		var nearest := Vector3.ZERO
		for k in 9:
			var c := q + Vector3.UP * lerpf(Player.RADIUS, p.capsule_height() - Player.RADIUS, float(k) / 8.0)
			var d := solid(target, c) - Player.RADIUS
			if d < gap:
				gap = d
				nearest = c
		r.depth = maxf(float(r.depth), -gap)
		var near := gap <= NEAR
		var events: int = jumps.size() + ledges + int(throws[0]) + caught.size() + released.size()
		if trace:
			print("TRACE %3d q %6.2f %5.2f %6.2f rel %6.2f %6.2f %6.2f gap %5.2f %s%s%s%s hold %.2f climb %.2f ledge %.2f/%.2f wall %.2f thrown %.2f fired %s L%d T%d H%d %s %s" % [i, q.x, q.y, q.z, rel.x, rel.y, rel.z, gap,
				"G" if p.on_ground else "-", "L" if p._on_lip else "-", "C" if p.crouched else "-", "H" if p.face_hold else "-", p._hold_time, p._climb_time, p._ledge_time, p._ledge_carry, minf(p._wall_time, 9.0), p.thrown_time, str(jumps), ledges, throws[0], caught.size(), str(released),
				String((p.ground as Node).name) if p.ground is Node else ""])
		# A corner or a slope under the body can take some of a fall; a face
		# cannot, and neither can the underside of an overhang he drops past.
		var face_y := facing(target, nearest).y
		var foot_y := facing(target, q + Vector3.UP * Player.RADIUS).y
		if near and int(r.touch_tick) < 0:
			r.touch_tick = i
			r.touch_upright = absf(face_y) < UPRIGHT and absf(foot_y) < UPRIGHT
			if jumping and face == "front":
				key("jump", true)
				jump_down_at = i
		if near and not p.on_ground and not p.face_hold and (face_y >= UPRIGHT or foot_y >= UPRIGHT):
			r.edge = int(r.edge) + 1
			plain = false
		# The hold.
		if caught.size() > prev_holds:
			hold_from = i
			hold_y = q.y
			if held_keys.has(p._hold_key) and released[-1] != "lost":
				r.reheld = int(r.reheld) + 1
			held_keys[p._hold_key] = true
			if not landed_once:
				r.holds_first = int(r.holds_first) + 1
			if caught[-1] == target and near and facing(target, nearest).z < -0.7:
				r.front_holds = int(r.front_holds) + 1
			if mode == "away":
				key("back", true)             # away from the face he looks at, from the catch on
			if caught.size() == 1:
				r.caught_after = i - int(r.touch_tick)
		if p.face_hold and hold_from >= 0:
			if caught.size() == 1:
				r.hold_ticks = i - hold_from + 1
				r.hold_drop = hold_y - q.y
				if i - hold_from >= 30:
					r.hold_slide = maxf(float(r.hold_slide), -rel.y)
					r.hold_drift = maxf(float(r.hold_drift), absf(rel.dot(st.tangent as Vector3)))
			if jumping and not landed_once and pressed_in != caught.size() and i - hold_from >= press_after:
				pressed_in = caught.size()
				key("jump", true)
				jump_down_at = i
		if mode == "slide_tap" and i == 3:
			key("slide", false)
		if jump_down_at >= 0 and i == jump_down_at + 3:
			key("jump", false)
			jump_down_at = -1
		# What happened on this tick.
		if landings.size() > prev_landings and not (((landings[-1][0] as CollisionObject3D).collision_layer) & Layers.NO_FOOTING):
			held_keys.clear()
			r.landings = int(r.landings) + 1
			if not landed_once:
				r.stood_on_target = landings[-1][0] == target
				landed_once = true
				release_keys()                # a person who has got onto something stops pressing
				jump_down_at = -1
		if ledges > prev_ledges and not landed_once:
			r.ledges_first = int(r.ledges_first) + ledges - prev_ledges
		if ledges > prev_ledges and q.z <= target.hull.aabb.position.z + Player.FRONT_DEPTH:
			r.front_ledges = int(r.front_ledges) + ledges - prev_ledges
		if jumps.size() > prev_jumps and jumps[-1] == "wall":
			if near and facing(target, nearest).z < -0.7:
				r.front_kicks = int(r.front_kicks) + 1
			if String(r.takeoff) == "":
				r.takeoff = p.last_takeoff
				r.kick = {"up": rel.y, "away": rel.dot(st.out as Vector3)}
		if events != prev_events or p.face_hold or p._ledge_time > 0.0 or p._ledge_carry > 0.0:
			plain_from = i
			plain_y = q.y
			plain_vy = rel.y
			plain = true
		if p.on_ground:
			stood += 1
			if stood >= 30:
				var on: Object = p.ground
				if on == target:
					r.end = "roof" if on_a_top(target, q) else "shelf"
					r.support = facing(target, q + Vector3.UP * Player.RADIUS).y
				else:
					r.end = "on " + (String((on as Node).name) if on is Node else "?")
				break
		else:
			stood = 0
		prev_events = events
		prev_jumps = jumps.size()
		prev_landings = landings.size()
		prev_ledges = ledges
		prev_holds = caught.size()
		r.feet_end = q.y
	if String(r.end) == "":
		r.end = "in the air" if not p.on_ground else "standing"
	r.fired = jumps.duplicate()
	r.ledges = ledges
	r.thrown = throws[0]
	r.holds = caught.size()
	for body: Object in caught:
		(r.hold_on as Array).append(String((body as Node).name) if is_instance_valid(body) else "?")
	r.hold_end = released[0] if released.size() > 0 else ""
	r.hands = []
	if game.hands != null:
		for e: Dictionary in game.hands.history:
			if int(e.frame) >= first_frame:
				(r.hands as Array).append("%s/%s" % [e.clip, e.cause])
	release_keys()
	return r

static func row(kind: String, r: Dictionary) -> String:
	return "CONTACT %-11s %-5s along %.2f below %4.2f %-6s close %4.1f drift %4.1f | %-13s %3d ticks, touch %3d%s, holds %d%s %s (caught after %d, %d ticks, ended \"%s\", down %.2f, slide %.2f, drift %.2f), fired %s %s %s, ledges %d, thrown %d, late %4.0f, depth %.3f, feet %5.2f (top %.2f)" % [
		kind, r.face, r.along, r.below, r.mode, r.closing, r.drift, r.end, r.ticks, r.touch_tick, "" if bool(r.touch_upright) else " (corner)", r.holds, " REHELD" if int(r.reheld) > 0 else "", str(r.hold_on), r.caught_after, r.hold_ticks, r.hold_end, r.hold_drop, r.hold_slide, r.hold_drift,
		str(r.fired), r.takeoff, str(r.kick), r.ledges, r.thrown, r.late, r.depth, r.feet_end, r.top]
