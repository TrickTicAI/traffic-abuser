## Jump arithmetic for the level bot, in road coordinates: a Vector2 is
## (metres along the road, metres to the right), heights are above the road.
## The numbers are the player's own (Player constants), so the bot predicts
## what the real controller will do: gravity 22 up and 30 down, air steering
## 35 m/s² toward the input, never past top speed relative to the surface left.
##
## A flight is judged the way the design says reach works: where the feet will
## be when they come down to the target's height, against where the target's
## moving footprint will be at that moment, in the frame of the surface left.
class_name BotJump
extends RefCounted

# The numbers the game is running with (the movement preset in use), read as they are needed.
static var G_UP: float:
	get: return Player.GRAVITY_RISING
static var G_DOWN: float:
	get: return Player.GRAVITY_FALLING
static var STEER: float:
	get: return Player.AIR_ACCEL

## The wind of the level being played (LevelWind.bot_callable): called as
## (p, vel, t, delay) -> the drift (along, side) a gust band adds to a flight
## from p at world velocity vel lasting t seconds, taking off delay seconds
## from now. Empty on a level without gust bands.
static var wind := Callable()

## The drift of a flight (see `wind`): zero without wind.
static func drift(p: Vector2, vel: Vector2, t: float, delay := 0.0) -> Vector2:
	return wind.call(p, vel, t, delay) if wind.is_valid() else Vector2.ZERO

## Height of the feet t seconds from now.
static func height_at(y: float, vy: float, t: float) -> float:
	if vy > 0.0:
		var ta := vy / G_UP
		if t <= ta:
			return y + vy * t - 0.5 * G_UP * t * t
		var u := t - ta
		return y + vy * vy / (2.0 * G_UP) - 0.5 * G_DOWN * u * u
	return y + vy * t - 0.5 * G_DOWN * t * t

## Seconds until the feet come down to height `to`, or -1 when they never get there.
static func fall_time(y: float, vy: float, to: float) -> float:
	if vy > 0.0:
		var apex := y + vy * vy / (2.0 * G_UP)
		if apex < to:
			return -1.0
		return vy / G_UP + sqrt(2.0 * (apex - to) / G_DOWN)
	var disc := vy * vy + 2.0 * G_DOWN * (y - to)
	if disc < 0.0 or y < to:
		return -1.0
	return (vy + sqrt(disc)) / G_DOWN

## Seconds until the feet first rise to height `to` (0 when already there).
static func rise_time(y: float, vy: float, to: float) -> float:
	if y >= to:
		return 0.0
	var disc := vy * vy - 2.0 * G_UP * (to - y)
	if vy <= 0.0 or disc < 0.0:
		return -1.0
	return (vy - sqrt(disc)) / G_UP

## The velocity (relative to the frame left) to steer to from `h`, at the air
## steering rate, so that `disp` is covered in `t`. ok when it is within `cap`
## and there is time to reach it. slack: metres of reach to spare (negative: short).
static func steer(disp: Vector2, h: Vector2, t: float, cap: float) -> Dictionary:
	var w := disp / t
	for i in 6:
		var dv := w - h
		var tau := minf(dv.length() / STEER, t)
		w = (disp + dv * tau * 0.5) / t
	var tau_end := (w - h).length() / STEER
	var spare := cap - w.length()
	var ok := spare >= 0.0 and tau_end <= t
	var slack := spare * t if tau_end <= t else minf(spare * t, -(tau_end - t) * STEER * t * 0.5)
	return {"w": w, "ok": ok, "slack": slack, "tau": tau_end}

## Height of a spot (see BotWorld) at a distance along the road.
static func spot_height(spot: Dictionary, along: float) -> float:
	return float(spot.yc) + float(spot.slope) * (along - float(spot.sc))

## A flight from the feet at `p`, height `y`, vertical speed `vy`, moving with
## the frame `frame` plus `h` relative to it, onto `spot` (a road-coordinate
## rectangle that moves with `spot.vel`). `margin` keeps the landing that far
## inside the spot; `pull` (0 to 1) moves the aim from the nearest safe point
## toward the spot's middle. `delay` shifts the spot by that many seconds of
## its motion first (a take-off that happens later). `fixed`, when finite, is
## the landing point chosen earlier, as an offset from the spot's middle: a
## flight keeps its aim instead of chasing its own trajectory.
## Returns {ok, t, aim, off (the aim's offset from the middle), w, slack, y, why}.
static func solve(p: Vector2, y: float, vy: float, frame: Vector2, h: Vector2, cap: float, spot: Dictionary,
		margin: Vector2, pull: float, delay := 0.0, fixed := Vector2.INF) -> Dictionary:
	var out := {"ok": false, "t": -1.0, "aim": Vector2.ZERO, "off": Vector2.ZERO, "w": Vector2.ZERO, "slack": -INF, "y": 0.0, "why": ""}
	var vel: Vector2 = spot.vel
	var ty := spot_height(spot, (float(spot.a0) + float(spot.a1)) * 0.5)
	var t := -1.0
	var aim := Vector2.ZERO
	var off := Vector2.ZERO
	var stop := Vector2.ZERO     # where the run on the target carries the feet after touchdown
	var plan := {}
	# A tilted top whose middle is out of the jump's reach may still be met at its lower end.
	var low_end := false
	for i in 3:
		t = fall_time(y, vy, ty + 0.02)
		if t <= 0.0 and not low_end and absf(float(spot.slope)) > 0.05 and not fixed.is_finite():
			low_end = true
			ty = minf(spot_height(spot, float(spot.a0) + margin.x), spot_height(spot, float(spot.a1) - margin.x))
			t = fall_time(y, vy, ty + 0.02)
		if t <= 0.0:
			out.why = "too high"
			out.slack = -(ty - (y + maxf(vy, 0.0) * maxf(vy, 0.0) / (2.0 * G_UP)))
			return out
		off = vel * (t + delay)
		var lo := Vector2(float(spot.a0), float(spot.b0)) + off + margin - Vector2(minf(stop.x, 0.0), minf(stop.y, 0.0))
		var hi := Vector2(float(spot.a1), float(spot.b1)) + off - margin - Vector2(maxf(stop.x, 0.0), maxf(stop.y, 0.0))
		var mid := (Vector2(float(spot.a0), float(spot.b0)) + Vector2(float(spot.a1), float(spot.b1))) * 0.5 + off
		if lo.x > hi.x:
			lo.x = mid.x
			hi.x = mid.x
		if lo.y > hi.y:
			lo.y = mid.y
			hi.y = mid.y
		var sloped := absf(float(spot.slope)) > 0.05
		var blown := drift(p, frame + h, t, delay)       # a gust band carries the flight (LevelWind)
		var natural := p + (frame + h) * t + blown
		var nat := Vector2(clampf(natural.x, lo.x, hi.x), clampf(natural.y, lo.y, hi.y))
		if fixed.is_finite():
			var f := mid + fixed
			aim = Vector2(clampf(f.x, lo.x, hi.x), clampf(f.y, lo.y, hi.y))
		else:
			# On a slope the feet meet the surface where they come down, not
			# where they were pulled to: aim at that point.
			aim = nat if sloped else nat.lerp(mid, pull)
			if low_end:
				aim.x = lo.x if float(spot.slope) > 0.0 else hi.x
		out.off = aim - mid
		ty = spot_height(spot, aim.x - off.x) + float(spot.get("vy", 0.0)) * (t + delay)
		plan = steer(aim - p - frame * t - blown, h, t, cap)
		# Braking on the top at the ground rate from the speed relative to it.
		var rel: Vector2 = frame + (plan.w as Vector2) - vel
		stop = rel * (rel.length() / (2.0 * Player.GROUND_ACCEL)) if rel.length() > 1.0 else Vector2.ZERO
	out.t = t
	out.aim = aim
	out.w = plan.w
	out.slack = plan.slack
	out.y = ty
	out.ok = plan.ok
	if not plan.ok:
		out.why = "out of reach by %.1f m" % -float(plan.slack)
	# Coming up from below: the feet must be over the top before they are over
	# its footprint, or the flight ends against the vehicle's side.
	if out.ok and bool(spot.get("pitched", false)):
		# A tilted top (a vehicle parked on a leaf of road): what matters is its
		# height where the feet come in over its edge, not where they land.
		var rel_x := frame.x + (h.x + (plan.w as Vector2).x) * 0.5 - vel.x
		if absf(rel_x) > 0.5:
			var edge := float(spot.a0) if rel_x > 0.0 else float(spot.a1)
			var te := (edge + vel.x * delay - p.x) / rel_x
			if te > 0.0 and te < t:
				var side := p.y + (frame.y + (h.y + (plan.w as Vector2).y) * 0.5) * te - vel.y * (te + delay)
				if side > float(spot.b0) - 0.3 and side < float(spot.b1) + 0.3 \
						and height_at(y, vy, te) < spot_height(spot, edge) + float(spot.get("vy", 0.0)) * (te + delay) + 0.05:
					out.ok = false
					out.why = "would meet its side below the top"
	elif out.ok and y < ty - 0.05:
		var tu := rise_time(y, vy, ty)
		if tu < 0.0:
			out.ok = false
			out.why = "too high"
		else:
			var at := p + (frame + (h + (plan.w as Vector2)) * 0.5) * tu
			var o2 := vel * (tu + delay)
			if at.x > float(spot.a0) + o2.x - 0.3 and at.x < float(spot.a1) + o2.x + 0.3 \
					and at.y > float(spot.b0) + o2.y - 0.3 and at.y < float(spot.b1) + o2.y + 0.3:
				out.ok = false
				out.why = "would meet its side below the top"
	return out

## The horizontal velocity (relative to the frame) right after a double jump
## with the direction `dir` held: the run part turns that way (at least 6 m/s,
## at most top speed), anything above top speed keeps its old direction.
static func after_double(h: Vector2, dir: Vector2, top: float) -> Vector2:
	var size := h.length()
	var excess := h * (maxf(size - top, 0.0) / size) if size > 0.001 else Vector2.ZERO
	return dir.normalized() * maxf(minf(size, top), Player.DOUBLE_JUMP_MIN_SPEED) + excess
