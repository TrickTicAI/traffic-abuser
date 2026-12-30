## Plays a course to its finish through the real input path: it reads the game
## state (where every roof is and how it moves) and presses the same actions a
## person does. It is closed-loop: nothing is recorded, every decision is taken
## from the state of that tick, so it plays a different traffic layout as well.
##
## How it thinks:
##   - Every vehicle has a time to the finish: its distance over the speed it
##     can keep (a stopped, stopping, wrecked or signalling vehicle has none,
##     and neither has one queued behind such a vehicle).
##   - Riding something with a time, it moves to a vehicle with a clearly
##     better one when a jump there works out.
##   - On something with no time (a queue, a wreck, a platform) it waits at the
##     edge for a ride that is coming, or else goes forward over whatever
##     stands ahead: roofs, wrecks, ramps, slabs.
##   - A jump is solved between moving footprints: the run velocity that puts
##     the landing inside the target's top after the flight time for that
##     height. It runs up to that velocity, jumps, steers in the air toward
##     the predicted landing point, and uses the double jump when a single arc
##     falls short.
##   - A convoy is a road of its own: on a vehicle with another close ahead
##     of it in its lane it runs forward from roof to roof and lands running,
##     and it counts a convoy's vehicles as that much faster when it chooses.
##     A landing at a run is aimed to leave RUNWAY of roof ahead of it, it
##     jumps on as soon as the run it has lands in that zone, and in the air
##     it holds forward only while that does not carry it past the zone.
##   - It does not jump where a beam hangs over the flight.
## "careful" plays the safe line: no transfer that closes faster than
## CAREFUL_REL, one lane at a time, and while a beam is ahead only tops it can
## stand on under that beam (decks), so it never needs the slide.
class_name RunnerBot
extends Node

const T := 1.0 / 120.0
const MARGIN_X := 0.45            # metres kept from a top's side edges when aiming
const MARGIN_Z := 0.7             # ...and from its ends
const JUMP_MATCH := 1.0           # m/s: jump once the run velocity is this close to the solved one
const ETA_GAIN := 2.0             # seconds a transfer must save to be worth taking
const RANGE := 60.0               # metres along the road it looks
const CAREFUL_REL := 6.0          # m/s (at a 10 m/s run: this and the speeds below scale with the run speed in use)
const TURN_RATE := 2.5            # rad/s the view turns
const MIN_AREA := 4.0             # m²: a top smaller than this is not aimed for when the vehicle has a bigger one
const RIDE_ALONG := 3.5           # m/s: onto a passing ride it hops across, it does not run to meet it
const CONVOY_GAP := 5.0           # metres bumper to bumper that still make a convoy to run along
const CONVOY_RUN := 6.0           # m/s a runner gains on a convoy by hopping forward along it
const RUNWAY := 1.2               # metres of a top kept ahead of a landing made at a run (to take the next jump from)
const EDGE := 0.15                # metres inside a top's edge that still count as landing on it
const SETTLE_TICKS := 30          # after a touchdown made to stop, the hands stay off this long at most...
const SETTLED := 3.0              # ...or until the run left over is below this (m/s)
const LAST_CHANCE := 0.05         # seconds of top left under a run it cannot stop: jump now and steer in the air

var game: Game
var careful := false
var debug := false
var decisions: Array[String] = []  # what it did, for tests and for reading a failed run
var hops := 0

var _tick := 0
var _end_wait := 0
var _target := {}                 # the surface being jumped to
var _double := false              # the plan needs the second jump
var _double_spent := false        # the second jump was pressed in this flight
var _held := {}
var _jump_down := false
var _settle := 0                  # ticks left to keep the hands off after a touchdown made to stop
var _here := {}                   # the surface under the feet this tick
var _note := ""
var _top_cache := {}
var _tuning: Tuning = Tuning.active()   # the runner's movement numbers (read from the player every tick)
var _pace_scale := 1.0                  # the run speed in use against the 10 m/s the speeds above were written for

func _physics_process(_dt: float) -> void:
	_tick += 1
	if _jump_down:
		Bots.release("jump")
		_jump_down = false
	if game.state == Game.State.READY:
		_keys(Vector3.ZERO)
		Input.action_press("slide")           # a first input that moves nothing
		_target = {}
		return
	Input.action_release("slide")
	if game.state == Game.State.FINISHED or game.paused:
		_keys(Vector3.ZERO)
		return
	if game.state == Game.State.DEAD:
		_keys(Vector3.ZERO)
		_end_wait += 1
		if _end_wait == 30:
			_say("retry after: " + game.outcome)
			Bots.press("restart")
			Bots.release("restart")
		return
	_end_wait = 0
	var p := game.player
	if p == null or not is_instance_valid(p) or not p.alive:
		return
	_tuning = p.tuning
	_pace_scale = _tuning.run_speed / 10.0
	_look(p)
	var surfs := _surfaces(p)
	if p.on_ground:
		_grounded(p, surfs)
	else:
		_airborne(p)

# --- what is around -------------------------------------------------------

## Every top worth knowing about: {body, top, vel, vehicle}.
func _surfaces(p: Player) -> Array:
	var out: Array = []
	if game.traffic != null and is_instance_valid(game.traffic):
		for v in game.traffic.vehicles:
			if not is_instance_valid(v) or absf(v.s - game.player_s) > RANGE:
				continue
			for top: Dictionary in _tops_of(v):
				out.append({"body": v, "top": top, "vel": v.linear_velocity, "vehicle": v})
	var props := game.course.get_node_or_null("Props")
	if props != null:
		for b in props.get_children():
			if b.has_meta("tops") and (b as Node3D).global_position.distance_to(p.global_position) < RANGE * 1.5:
				for top: Dictionary in b.get_meta("tops"):
					out.append({"body": b, "top": top, "vel": Vector3.ZERO, "vehicle": null})
	return out

## A vehicle's tops as places to land: with cargo strapped on, the cargo's
## tops (joined where they touch) and whatever the cargo does not cover.
func _tops_of(v: Vehicle) -> Array:
	var strapped := not v.cargo_shapes.is_empty()
	var key := v.kind + ("+" if strapped else "-")
	if _top_cache.has(key):
		return _top_cache[key]
	var out: Array = []
	if not strapped:
		out = v.tops().duplicate()
	else:
		var cargo: Array = []
		for t: Dictionary in v.hull.tops:
			if bool(t.get("cargo", false)):
				cargo.append(t.duplicate())
		cargo.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.z0) < float(b.z0))
		var joined: Array = []
		for t: Dictionary in cargo:
			if not joined.is_empty():
				var last: Dictionary = joined[-1]
				if absf(float(last.y1) - float(t.y0)) < 0.05 and absf(float(last.x0) - float(t.x0)) < 0.05 and float(t.z0) - float(last.z1) < 0.25:
					last.z1 = t.z1
					continue
			joined.append(t)
		for t: Dictionary in v.hull.tops:
			if bool(t.get("cargo", false)):
				continue
			var covered := false
			for c: Dictionary in joined:
				if float(c.x0) < float(t.x1) and float(c.x1) > float(t.x0) and float(c.z0) < float(t.z1) and float(c.z1) > float(t.z0):
					covered = true
			if not covered:
				out.append(t)
		out.append_array(joined)
	# Small tops (a cab's roof, one loose crate) are not places to aim for
	# when the vehicle has a proper one.
	var roomy := out.filter(func(t: Dictionary) -> bool: return (float(t.x1) - float(t.x0)) * (float(t.z1) - float(t.z0)) >= MIN_AREA)
	if not roomy.is_empty():
		out = roomy
	_top_cache[key] = out
	return out

static func _height(top: Dictionary, z: float) -> float:
	var z0 := float(top.z0)
	var z1 := float(top.z1)
	return lerpf(float(top.y0), float(top.y1), clampf((z - z0) / maxf(z1 - z0, 0.001), 0.0, 1.0))

## The surface under the feet.
func _standing_on(p: Player, surfs: Array) -> Dictionary:
	var best := {}
	var best_d := 0.6
	for s: Dictionary in surfs:
		if s.body != p.ground:
			continue
		var local: Vector3 = (s.body as Node3D).global_transform.affine_inverse() * p.global_position
		var top: Dictionary = s.top
		if local.x < float(top.x0) - 0.4 or local.x > float(top.x1) + 0.4 or local.z < float(top.z0) - 0.4 or local.z > float(top.z1) + 0.4:
			continue
		var d := absf(local.y - _height(top, local.z))
		if d < best_d:
			best_d = d
			best = s
	return best

## The speed a vehicle can keep: nothing when it is stopped, stopping,
## wrecked, signalling trouble, or behind a vehicle that is.
func _pace(v: Vehicle, depth := 0) -> float:
	if v == null or not is_instance_valid(v) or v.is_wreck or v.hazard or not is_nan(v.stop_at):
		return 0.0
	var pace := v.cruise_speed
	if depth < 8 and v.leader != null and is_instance_valid(v.leader) and v.leader.s - v.s < 70.0:
		pace = minf(pace, _pace(v.leader, depth + 1))
	return pace

func _eta(v: Vehicle) -> float:
	var pace := _pace(v)
	if pace <= 0.5:
		return INF
	if not careful and _next_in_convoy(v) != null:
		pace += CONVOY_RUN * _pace_scale
	return (float(game.course.get("finish_s")) - v.s) / pace

## The vehicle close ahead of `v` in its lane that a runner can go on to from
## its roof at a run: `v`'s main top is its highest (nothing of its own stands
## in the way, as a flatbed's cab does in front of its deck) and the next
## one's top is no higher. Null when there is none.
func _next_in_convoy(v: Vehicle) -> Vehicle:
	var l := v.leader
	if l == null or not is_instance_valid(l) or l.is_wreck or l.hazard or _pace(l) <= 0.5:
		return null
	if absf(l.side - v.side) > 1.0 or l.s - v.s - l.half_length - v.half_length > CONVOY_GAP:
		return null
	var mine: Array = v.tops()
	var main := float(mine[0].y0)
	for t: Dictionary in mine:
		if maxf(float(t.y0), float(t.y1)) > main + 0.2:
			return null
	if float((l.tops()[0] as Dictionary).y0) > main + 0.3:
		return null
	return l

## The beams over the road: [{"s", "bottom" (world height of the underside), "half"}].
func _beams() -> Array:
	var out := []
	var props := game.course.get_node_or_null("Props")
	if props == null:
		return out
	for b in props.get_children():
		if b.has_meta("beam"):
			var beam: Dictionary = b.get_meta("beam")
			out.append({"s": float(beam.s), "bottom": (b as Node3D).global_position.y + float(beam.bottom), "half": float(beam.depth) * 0.5 + Player.RADIUS})
	return out

## Can a runner stand on this top under every beam still ahead of it?
func _passes_standing(surf: Dictionary) -> bool:
	var body := surf.body as Node3D
	var y := body.global_position.y + maxf(float(surf.top.y0), float(surf.top.y1))
	var at := game.road.track_s(body.global_position, game.player_s)
	for beam: Dictionary in _beams():
		if float(beam.s) > at - 8.0 and y + Player.HEIGHT > float(beam.bottom) - 0.1:
			return false
	return true

## No beam hangs in the way of a jump from `from` that is `t` seconds long.
func _flight_clear(from: Vector3, frame_v: Vector3, sol: Dictionary) -> bool:
	var fwd := game.road.path.forward(game.player_s)
	var t := float(sol.t)
	var s0 := game.road.track_s(from, game.player_s)
	var s1 := s0 + (frame_v + (sol.u as Vector3)).dot(fwd) * t
	var rise := _tuning.apex()
	if bool(sol.double):
		rise += _tuning.double_jump_speed() * _tuning.double_jump_speed() / (2.0 * _tuning.gravity_up)
	for beam: Dictionary in _beams():
		if float(beam.s) > minf(s0, s1) - float(beam.half) - 1.0 and float(beam.s) < maxf(s0, s1) + float(beam.half) + 1.0 \
				and from.y + rise + Player.HEIGHT > float(beam.bottom) - 0.15:
			return false
	return true

# --- solving a jump -------------------------------------------------------

## Seconds in the air until the feet come down to `dh` above where they are,
## leaving with `vy` (and jumping a second time at the top when `double`).
## INF when the arc never gets that high.
func _air_time(dh: float, vy: float, double: bool) -> float:
	var y := 0.0
	var peak := 0.0
	var t := 0.0
	var second := double
	while t < 4.0:
		vy = maxf(vy - (_tuning.gravity_up if vy > 0.0 else _tuning.gravity_down) * T, -Player.MAX_FALL_SPEED)
		y += vy * T
		t += T
		peak = maxf(peak, y)
		if vy <= 0.0:
			if second:
				second = false
				vy = _tuning.double_jump_speed()
			elif peak < dh + 0.1:
				return INF
			elif y <= dh:
				return t
	return INF

## The part of a top to land in, in the top's own x and z: MARGIN_X and
## MARGIN_Z in from its edges. For a landing at a run (`at_a_run`) RUNWAY more
## is kept at the end ahead, as long as a metre of zone is left.
func _zone(surf: Dictionary, at_a_run := false) -> Rect2:
	var top: Dictionary = surf.top
	var mx := minf(MARGIN_X, (float(top.x1) - float(top.x0)) * 0.5 - 0.05)
	var mz := minf(MARGIN_Z, (float(top.z1) - float(top.z0)) * 0.5 - 0.05)
	var x0 := float(top.x0) + mx
	var x1 := float(top.x1) - mx
	var z0 := float(top.z0) + mz
	var z1 := float(top.z1) - mz
	if at_a_run:
		var keep := minf(RUNWAY * _pace_scale, z1 - z0 - 1.0)
		if keep > 0.0:
			var ahead: Vector3 = (surf.body as Node3D).global_transform.basis.inverse() * game.road.path.forward(game.player_s)
			if ahead.z < 0.0:
				z0 += keep
			else:
				z1 -= keep
	return Rect2(x0, z0, x1 - x0, z1 - z0)

static func _clamp_to(zone: Rect2, q: Vector3) -> Vector3:
	return Vector3(clampf(q.x, zone.position.x, zone.end.x), 0.0, clampf(q.z, zone.position.y, zone.end.y))

## The run velocity (relative to what the feet stand on, which moves at
## `frame_v`) that lands a jump from `from` inside a surface's top.
func _solve(surf: Dictionary, from: Vector3, frame_v: Vector3, vy: float, double: bool, at_a_run := false) -> Dictionary:
	var xf: Transform3D = (surf.body as Node3D).global_transform
	var inv := xf.affine_inverse()
	var top: Dictionary = surf.top
	var zone := _zone(surf, at_a_run)
	var drift: Vector3 = frame_v - surf.vel            # how we move against the target while standing still
	drift.y = 0.0
	var t := _tuning.air_time()
	var aim := Vector3.ZERO
	for i in 3:
		var q := inv * (from + drift * t)
		aim = _clamp_to(zone, q)
		aim.y = _height(top, aim.z)
		t = _air_time((xf * aim).y - from.y, vy, double)
		if is_inf(t):
			return {"ok": false}
	var to := xf * aim - from
	to.y = 0.0
	return {"ok": true, "u": to / t - drift, "t": t, "aim": aim, "double": double, "surf": surf, "drift": drift, "at_a_run": at_a_run}

## The best way onto any top of one body from here: a single jump when the
## body has a top low enough for one, the double jump otherwise.
func _way_onto(body: Object, surfs: Array, from: Vector3, frame_v: Vector3, vy: float, cap: float, along_cap := INF, any_double := false, at_a_run := false) -> Dictionary:
	var best := {"ok": false}
	var fwd := game.road.path.forward(game.player_s)
	for double: bool in [false, true]:
		for s: Dictionary in surfs:
			if s.body != body:
				continue
			var sol := _solve(s, from, frame_v, vy, double, at_a_run)
			if sol.ok and (sol.u as Vector3).length() <= cap and absf((sol.u as Vector3).dot(fwd)) <= along_cap and (not best.ok or (sol.u as Vector3).length() < (best.u as Vector3).length()):
				best = sol
		if best.ok or (_single_possible(body, surfs, from) and not any_double):
			break
	return best

## True when some top of the body is low enough for one jump from here.
func _single_possible(body: Object, surfs: Array, from: Vector3) -> bool:
	for s: Dictionary in surfs:
		if s.body == body:
			var xf: Transform3D = (s.body as Node3D).global_transform
			var low := minf(float(s.top.y0), float(s.top.y1))
			if (xf * Vector3(0.0, low, 0.0)).y - from.y < 1.7:
				return true
	return false

# --- on a surface ---------------------------------------------------------

func _grounded(p: Player, surfs: Array) -> void:
	_double_spent = false
	if not _target.is_empty():
		if p.ground == _target.body:
			hops += 1
			_say("landed on " + _name(_target.body))
		_target = {}
	_here = _standing_on(p, surfs)
	var mine_now := p.ground as Vehicle
	if _settle > 0 and (mine_now == null or not (mine_now.is_wreck or mine_now.hazard)):
		# A touchdown made to stop: a key now would cancel the landing's own
		# brake and carry the run on over the far edge.
		_settle -= 1
		var slip := p.linear_velocity - p.ground_velocity
		slip.y = 0.0
		if slip.length() > SETTLED * _pace_scale:
			_keys(Vector3.ZERO)
			return
	_settle = 0
	var from := p.global_position
	var frame_v := p.ground_velocity
	var vy := _tuning.jump_speed + p.linear_velocity.y
	var cap := p.top_speed() - 0.4
	var mine := p.ground as Vehicle
	var my_eta := _eta(mine) if mine != null else INF
	var finish_s := float(game.course.get("finish_s"))

	var here := _here
	if careful:
		# The safe line never needs the slide: only tops that pass under the beams ahead.
		if not here.is_empty() and not _passes_standing(here):
			my_eta = INF
		surfs = surfs.filter(_passes_standing)
	elif _duck(p, here):
		return

	# A better ride: one a jump reaches now, or one that is on its way.
	var best := {"ok": false}
	var best_eta := my_eta - ETA_GAIN
	var coming: Vehicle = null
	var coming_eta := my_eta - ETA_GAIN
	var seen := {}
	for s: Dictionary in surfs:
		var v := s.vehicle as Vehicle
		if v == null or v == mine or seen.has(v):
			continue
		seen[v] = true
		var eta := _eta(v)
		if is_inf(eta) or eta >= maxf(best_eta, coming_eta):
			continue
		if careful and ((v.linear_velocity - frame_v).length() > CAREFUL_REL * _pace_scale or absf(v.side - game.road.side_at(from, game.player_s)) > Road.LANE_WIDTH * 1.4):
			continue
		var sol := _way_onto(v, surfs, from, frame_v, vy, cap, RIDE_ALONG * _pace_scale)
		if sol.ok and not _flight_clear(from, frame_v, sol):
			continue
		if sol.ok:
			if eta < best_eta:
				best = sol
				best_eta = eta
		elif eta < coming_eta and _is_coming(v, p, frame_v):
			coming = v
			coming_eta = eta
	var urgent := mine != null and (mine.is_wreck or mine.hazard)
	if coming != null and best.ok and (urgent or coming_eta > best_eta - ETA_GAIN):
		coming = null                           # not worth waiting for
	if best.ok and coming == null:
		_note = "to " + _name(best.surf.body)
		_take(p, best)
		return
	if is_inf(my_eta):
		if coming != null:
			# A ride is on its way: wait at the edge nearest to it.
			_note = "waiting for " + _name(coming)
			_walk(p, here, coming.global_position)
			return
		# Forward over whatever stands ahead.
		var stone := _stone(p, here, surfs, from, frame_v, vy, cap)
		if stone.ok:
			_note = "over to " + _name(stone.surf.body)
			_take(p, stone)
			return
		if not here.is_empty():
			var ahead := from + game.road.path.forward(game.player_s) * 40.0
			_note = "forward"
			_walk(p, here, ahead, 0.25 if game.player_s < finish_s else 0.6)
			return
	elif not _convoy_ahead(p, here, surfs, from, frame_v, vy, cap).is_empty():
		return
	elif not here.is_empty() and absf(float(here.top.y0) - float(here.top.y1)) > 0.2:
		# On a ramp of a good ride: up onto the deck it leads to.
		var high_z := float(here.top.z0) if float(here.top.y0) > float(here.top.y1) else float(here.top.z1)
		var xf: Transform3D = (here.body as Node3D).global_transform
		var beyond := xf * Vector3(0.0, 0.0, high_z + signf(high_z - (float(here.top.z0) + float(here.top.z1)) * 0.5) * 2.5)
		_note = "up the ramp"
		_run_toward(p, beyond)
		return
	_note = "riding" if coming == null else "riding, waiting for " + _name(coming)
	_keys(Vector3.ZERO)

## Along the convoy: forward onto the next vehicle of the lane with one
## jump, landing at a run. From where it stands when that works, or else it
## runs for the front edge first. Empty when there is nothing to go on to.
func _convoy_ahead(p: Player, here: Dictionary, surfs: Array, from: Vector3, frame_v: Vector3, vy: float, cap: float) -> Dictionary:
	var mine := p.ground as Vehicle
	if careful or mine == null or here.is_empty():
		return {}
	var next := _next_in_convoy(mine)
	if next == null:
		return {}
	for start: Vector3 in [from, _edge_toward(here, next.global_position, from)]:
		var sol := _way_onto(next, surfs, start, frame_v, vy, cap, INF, false, true)
		if not sol.ok or bool(sol.double) or not _flight_clear(start, frame_v, sol):
			continue
		sol.surf = (sol.surf as Dictionary).duplicate()
		sol.surf["run_on"] = true
		sol["run_up"] = start != from
		sol["land"] = (next as Node3D).global_transform * (sol.aim as Vector3)
		_note = "along to " + _name(next)
		_take(p, sol)
		return sol
	return {}

## A beam ahead that a standing runner would meet: get to the back of the
## roof in good time, then run and slide under it. True while it is busy.
func _duck(p: Player, here: Dictionary) -> bool:
	var props := game.course.get_node_or_null("Props")
	if props == null or here.is_empty():
		Input.action_release("slide")
		return false
	var fwd := game.road.path.forward(game.player_s)
	var closing := p.ground_velocity.dot(fwd)
	for b in props.get_children():
		if not b.has_meta("beam"):
			continue
		var beam: Dictionary = b.get_meta("beam")
		var bottom := (b as Node3D).global_position.y + float(beam.bottom)
		var half := float(beam.depth) * 0.5 + Player.RADIUS
		var gap := float(beam.s) - half - game.player_s
		if gap < -2.0 * half - 0.6 or p.global_position.y + Player.HEIGHT < bottom - 0.08 or closing < 1.0:
			continue
		if p.global_position.y + Player.SLIDE_HEIGHT > bottom - 0.05:
			continue                              # too high even sliding: nothing the bot can do here
		var time := gap / (closing + 8.0 * _pace_scale)
		if debug and _tick % 30 == 0:
			print("      beam gap=%.1f time=%.2f closing=%.1f" % [gap, time, closing])
		if time > 0.26:
			if time < 4.0:
				# Stand near the back of the roof: the slide needs the room ahead.
				var xf: Transform3D = (here.body as Node3D).global_transform
				var top: Dictionary = here.top
				var back := xf * Vector3((float(top.x0) + float(top.x1)) * 0.5, 0.0, float(top.z1) - 0.9)
				_note = "beam ahead"
				_walk(p, here, back)
				return true
			continue
		if _note != "sliding under the beam":
			_say("slide under the beam at %.0f m" % float(beam.s))
		_note = "sliding under the beam"
		_keys(fwd)
		Input.action_press("slide")
		return true
	Input.action_release("slide")
	return false

## Will this vehicle come alongside? It is in reach sideways and the distance
## along the road is closing.
func _is_coming(v: Vehicle, p: Player, frame_v: Vector3) -> bool:
	var fwd := game.road.path.forward(game.player_s)
	var ds := v.s - game.player_s
	var closing := (v.linear_velocity - frame_v).dot(fwd)
	var side := game.road.side_at(p.global_position, game.player_s)
	if absf(v.side - side) > Road.LANE_WIDTH * 1.6:
		return false
	return absf(ds) < 12.0 or (ds < 0.0 and closing > 0.5) or (ds > 0.0 and closing < -0.5)

## The stepping stone that gets furthest ahead: reachable from here, or from
## the front edge of what we stand on (then we run for it).
func _stone(p: Player, here: Dictionary, surfs: Array, from: Vector3, frame_v: Vector3, vy: float, cap: float) -> Dictionary:
	var best := {"ok": false}
	var best_s := game.player_s + 1.5
	var fwd := game.road.path.forward(game.player_s)
	var bodies := {}
	for s: Dictionary in surfs:
		if s.body != p.ground:
			bodies[s.body] = true
	for body: Object in bodies:
		for start: Vector3 in [from, _edge_toward(here, (body as Node3D).global_position, from)]:
			var sol := _way_onto(body, surfs, start, frame_v, vy, cap, INF, true)
			if not sol.ok or not _flight_clear(start, frame_v, sol):
				continue
			var land: Vector3 = (sol.surf.body as Node3D).global_transform * (sol.aim as Vector3)
			var gain := game.player_s + (land - from).dot(fwd)
			if gain > best_s:
				best_s = gain
				best = sol
				best["run_up"] = start != from
				best["land"] = land
	return best

## The point of our own top nearest to `toward` (kept in from the edge).
func _edge_toward(here: Dictionary, toward: Vector3, fallback: Vector3) -> Vector3:
	if here.is_empty():
		return fallback
	var xf: Transform3D = (here.body as Node3D).global_transform
	var q := xf.affine_inverse() * toward
	var top: Dictionary = here.top
	var e := Vector3(clampf(q.x, float(top.x0) + 0.3, float(top.x1) - 0.3), 0.0, clampf(q.z, float(top.z0) + 0.3, float(top.z1) - 0.3))
	e.y = _height(top, e.z)
	return xf * e

## Carry out a solved jump: run up to its velocity, then press jump.
func _take(p: Player, sol: Dictionary) -> void:
	var u_now := p.linear_velocity - p.ground_velocity
	u_now.y = 0.0
	var u: Vector3 = sol.u
	if sol.get("run_up", false):
		# Not yet in reach from where we stand: run at the landing point and
		# jump the moment the solution from here works.
		var land: Vector3 = sol.land
		_run_toward(p, land)
		return
	var err := u - u_now
	if sol.get("at_a_run", false) and err.length() > JUMP_MATCH * _pace_scale:
		# Along a convoy: the run we already have is good when it lands in the zone.
		var surf: Dictionary = sol.surf
		var lands: Vector3 = (surf.body as Node3D).global_transform.affine_inverse() * (p.global_position + ((sol.drift as Vector3) + u_now) * float(sol.t))
		if _zone(surf, true).has_point(Vector2(lands.x, lands.z)):
			u = u_now
			err = Vector3.ZERO
	if err.length() > JUMP_MATCH * _pace_scale and _running_out(p, u_now):
		# About to be carried off this top (a ride that just wrecked under
		# us): the jump now, and the air to mend it in.
		err = Vector3.ZERO
	if debug:
		print("      take t=%.3f u=(%.1f,%.1f) now=(%.1f,%.1f) err=%.2f T=%.2f aim=%s dbl=%s feet=%s" % [game.run_time, u.x, u.z, u_now.x, u_now.z, err.length(), float(sol.t), str(sol.aim), str(sol.double), str(p.global_position)])
	if err.length() <= JUMP_MATCH * _pace_scale:
		_target = sol.surf
		_double = sol.double
		_say("jump %s to %s (%.1f m/s, %.2f s%s)" % [_name(p.ground), _name(sol.surf.body), u.length(), float(sol.t), ", double" if _double else ""])
		Bots.press("jump")
		_jump_down = true
		_keys(u if u.length() > 1.5 else Vector3.ZERO)
	else:
		_keys(err)

## True when the run we have leaves the top under the feet within LAST_CHANCE.
func _running_out(p: Player, u_now: Vector3) -> bool:
	if _here.is_empty() or u_now.length() < SETTLED * _pace_scale:
		return false
	var xf: Transform3D = (_here.body as Node3D).global_transform
	var at := xf.affine_inverse() * p.global_position
	var to := xf.affine_inverse() * (p.global_position + u_now * LAST_CHANCE)
	var top: Dictionary = _here.top
	return at.x >= float(top.x0) and at.x <= float(top.x1) and at.z >= float(top.z0) and at.z <= float(top.z1) \
		and (to.x < float(top.x0) or to.x > float(top.x1) or to.z < float(top.z0) or to.z > float(top.z1))

## Walk to the point of our top nearest to `toward` and stand there.
func _walk(p: Player, here: Dictionary, toward: Vector3, stop_short := 0.25) -> void:
	if here.is_empty():
		_keys(Vector3.ZERO)
		return
	var goal := _edge_toward(here, toward, p.global_position)
	var to := goal - p.global_position
	to.y = 0.0
	var u_now := p.linear_velocity - p.ground_velocity
	u_now.y = 0.0
	var stop := u_now.length_squared() / (2.0 * _tuning.stop_decel()) + stop_short
	_keys(to if to.length() > stop else Vector3.ZERO)

func _run_toward(p: Player, point: Vector3) -> void:
	var to := point - p.global_position
	to.y = 0.0
	_keys(to)

# --- in the air -----------------------------------------------------------

func _airborne(p: Player) -> void:
	if _target.is_empty() or not is_instance_valid(_target.body):
		_keys(Vector3.ZERO)
		return
	var body := _target.body as Node3D
	var xf := body.global_transform
	var top: Dictionary = _target.top
	var vel: Vector3 = _target.vehicle.linear_velocity if _target.vehicle != null else Vector3.ZERO
	# Landing at a run only while there is still a vehicle to run on to from there.
	var run_on: bool = _target.get("run_on", false) and _target.vehicle != null and _next_in_convoy(_target.vehicle) != null
	var zone := _zone(_target, run_on)
	var rel := p.linear_velocity - vel
	rel.y = 0.0
	var can_double := p.double_jump_available()
	var t := 0.4
	var aim := Vector3.ZERO
	var q := Vector3.ZERO
	var reach := true
	for i in 3:
		q = xf.affine_inverse() * (p.global_position + rel * t)
		aim = _clamp_to(zone, q)
		aim.y = _height(top, aim.z)
		var dh := (xf * aim).y - p.global_position.y
		var t1 := _air_time(dh, p.linear_velocity.y - vel.y, false)
		reach = not is_inf(t1)
		t = t1 if reach else _air_time(dh, _tuning.double_jump_speed(), false)
		if is_inf(t):
			t = 0.3
	var miss := xf.basis * Vector3(aim.x - q.x, 0.0, aim.z - q.z)
	miss.y = 0.0
	# The second jump: when the first arc cannot get there (further from the
	# landing zone than steering can still mend; for a landing at a run, off
	# the top itself), taken near its top.
	var authority := 0.5 * _tuning.air_control * t * t * 0.6
	var on_top := Rect2(float(top.x0) + EDGE, float(top.z0) + EDGE, float(top.x1) - float(top.x0) - 2.0 * EDGE, float(top.z1) - float(top.z0) - 2.0 * EDGE)
	var off := (_clamp_to(on_top, q) - Vector3(q.x, 0.0, q.z)).length()
	var short := off > authority if run_on else miss.length() > authority + 0.3      # a running landing has its zone well inside the top
	if can_double and not _double_spent and p.linear_velocity.y < 1.0 and (not reach or _double or short):
		_say("double jump (%s)" % ("planned" if _double else ("too low" if not reach else "short by %.1f m" % (off if run_on else miss.length()))))
		_double = false
		_double_spent = true
		Bots.press("jump")
		_jump_down = true
	if run_on:
		# Along a convoy: land at a run and keep going. Forward is held only
		# while the speed it adds in the time left does not carry the landing
		# out of the zone (it always is for the touchdown itself).
		var fwd := game.road.path.forward(game.player_s)
		_settle = 0
		if miss.length() > 0.25:
			_keys(miss)
		else:
			var pushed: Vector3 = q + xf.basis.inverse() * fwd * (0.5 * _tuning.air_control * t * t)
			_keys(fwd if t < 0.06 or zone.grow(0.05).has_point(Vector2(pushed.x, pushed.z)) else Vector3.ZERO)
		return
	# Hands off the keys for the touchdown: with none held the landing stops
	# on the new roof whatever its speed.
	_keys(miss if miss.length() > 0.12 and t > 0.07 else Vector3.ZERO)
	_settle = SETTLE_TICKS

# --- hands ----------------------------------------------------------------

## Hold the movement keys for a world direction (none for zero).
func _keys(dir: Vector3) -> void:
	var want := {}
	dir.y = 0.0
	if dir.length() > 0.05:
		dir = dir.normalized()
		var yaw := game.camera.yaw
		var fwd := dir.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))
		var right := dir.dot(Vector3(cos(yaw), 0.0, -sin(yaw)))
		if fwd > 0.38:
			want["move_forward"] = true
		elif fwd < -0.38:
			want["move_back"] = true
		if right > 0.38:
			want["move_right"] = true
		elif right < -0.38:
			want["move_left"] = true
	for action in ["move_forward", "move_back", "move_left", "move_right"]:
		if want.has(action) and not _held.has(action):
			Input.action_press(action)
			_held[action] = true
		elif not want.has(action) and _held.has(action):
			Input.action_release(action)
			_held.erase(action)

## Turn the view along the road (with the mouse, as a person does).
func _look(p: Player) -> void:
	var want := game.road.path.heading(clampf(game.player_s + 12.0, 0.0, game.road.path.length))
	var err := angle_difference(game.camera.yaw, want)
	if absf(err) < 0.004:
		return
	var step := clampf(err, -TURN_RATE * T, TURN_RATE * T)
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(-step / game.camera.sensitivity, 0.0)
	ev.screen_relative = ev.relative
	Input.parse_input_event(ev)

func _name(body: Object) -> String:
	return String((body as Node).name) if body != null and is_instance_valid(body) else "nothing"

func _say(text: String) -> void:
	decisions.append("%.2f s  %s" % [game.run_time, text])
	if decisions.size() > 400:
		decisions.pop_front()
