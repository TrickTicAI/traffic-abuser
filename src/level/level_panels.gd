## Retaining panels (World 2, 2-4 Narrows): concrete panels beside the
## lanes that a runner kicks off with the player's own wall kick. A wall is
## a hazard of type "retaining_wall" (b.panels(id, from, to, lanes, side,
## offset)): panels PANEL metres long with a JOINT metre gap between them
## from `at` to `to`, their face `offset` metres outside the outer edge of
## `lanes` on the left, the right or both. The game builds them
## (hazards/retaining_wall.gd); this is the layout and the kick in numbers,
## for the route search, the validator and the bot.
##
## The kick is the player's: on touching an upright face with jump pressed
## (or pressed up to Player.JUMP_BUFFER before), the runner leaves at
## WALL_KICK_AWAY back off the face and WALL_KICK_UP upward, the speed along
## the face kept; one kick per panel face until the runner lands. A static
## panel has no speed of its own, so the runner's world speed along the road
## is what carries on.
class_name LevelPanels
extends RefCounted

const PANEL := 8.0
const JOINT := 0.5
const OFFSET := 0.9
## How far from a roof's edge a face may be for a kick from that roof.
const KICK_REACH := 3.6
## Up a chimney (two faces a few metres apart) the run at the first face keeps the
## speed along the road: this many metres along for each one across.
const CHIMNEY_LEAN := 3.0

static func walls(plan: LevelPlan) -> Array:
	var out: Array = []
	for h: Dictionary in plan.hazards:
		if String(h.type) == "retaining_wall":
			out.append(h)
	return out

static func _param(h: Dictionary, name: String) -> Variant:
	return h.params.get(name, LevelCatalog.HAZARDS.retaining_wall.params[name])

static func span(h: Dictionary) -> Vector2:
	return Vector2(float(h.at), float(_param(h, "to")))

## Where a wall's faces stand: [[face side, dir], ...], dir +1 for a wall on
## the left (its face looks right, to the road), -1 for one on the right.
static func faces(plan: LevelPlan, h: Dictionary) -> Array:
	var lo := INF
	var hi := -INF
	for l: Variant in h.lanes:
		lo = minf(lo, plan.lane_offset(float(l)) - LevelCatalog.LANE_WIDTH * 0.5)
		hi = maxf(hi, plan.lane_offset(float(l)) + LevelCatalog.LANE_WIDTH * 0.5)
	var off := float(_param(h, "offset"))
	var side := String(_param(h, "side"))
	var out: Array = []
	if side == "left" or side == "both":
		out.append([lo - off, 1.0])
	if side == "right" or side == "both":
		out.append([hi + off, -1.0])
	return out

## The panels of one wall: {n, s0, s1, face, dir}, front ends from `at` on.
static func layout(plan: LevelPlan, h: Dictionary) -> Array:
	var out: Array = []
	var sp := span(h)
	var length := float(_param(h, "panel"))
	for f: Array in faces(plan, h):
		var s := sp.x
		var n := 0
		while s + 1.0 < sp.y:
			out.append({"n": n, "s0": s, "s1": minf(s + length, sp.y), "face": float(f[0]), "dir": float(f[1])})
			s += length + JOINT
			n += 1
	return out

## The faces standing at s: [{face, dir, wall}], a joint counts as no face.
static func faces_at(plan: LevelPlan, s: float) -> Array:
	var out: Array = []
	for h: Dictionary in walls(plan):
		var sp := span(h)
		if s < sp.x or s > sp.y:
			continue
		var length := float(_param(h, "panel"))
		if fposmod(s - sp.x, length + JOINT) > length:
			continue
		for f: Array in faces(plan, h):
			out.append({"face": float(f[0]), "dir": float(f[1]), "wall": String(h.id)})
	return out

# ---- the kick in numbers --------------------------------------------------------------

## Height above the contact point `t` seconds after a kick (gravity rising,
## then falling, as the player's).
static func kick_height(t: float) -> float:
	var up := Player.WALL_KICK_UP / LevelTuning.value("g_up")
	if t <= up:
		return Player.WALL_KICK_UP * t - 0.5 * LevelTuning.value("g_up") * t * t
	var apex := Player.WALL_KICK_UP * up * 0.5
	t -= up
	return apex - 0.5 * LevelTuning.value("g_down") * t * t

## Seconds from a kick until the feet are `rise` metres above the contact
## point on the way down (-1 when the kick never gets that high).
static func kick_air(rise: float) -> float:
	var up := Player.WALL_KICK_UP / LevelTuning.value("g_up")
	var apex := Player.WALL_KICK_UP * up * 0.5
	if rise > apex:
		return -1.0
	return up + sqrt(2.0 * (apex - rise) / LevelTuning.value("g_down"))

## A transfer from vehicle a to vehicle b by way of one kick off a panel
## beside a (the Wall Save): the runner runs off a's roof toward the face,
## kicks, and comes down on b. Trace entries as LevelReach.transfer takes
## them; returns the same shape ({ok, air, needs "wall kick", slack,
## to_index}). The runner leaves the roof's edge toward the face at some
## sideways speed u and along the road with the rest of its running speed
## (sqrt(speed^2 - u^2)); the kick keeps that along-road speed and adds 8.5
## m/s up, and the runner comes back over the lanes at the kick's 7 m/s. The
## best u is taken; `margin` scales the speeds as in LevelReach.
static func kick(plan: LevelPlan, a: Dictionary, b: Dictionary, speed: float, margin := 1.0, edge := 0.3) -> Dictionary:
	var best := {"ok": false, "air": 0.0, "needs": "wall kick", "slack": -INF, "to_index": 0}
	if walls(plan).is_empty():
		return best
	var a_spec: Dictionary = LevelCatalog.VEHICLES[String(a.kind)]
	var b_spec: Dictionary = LevelCatalog.VEHICLES[String(b.kind)]
	var ia := LevelReach.main_top(String(a.kind))
	var ib := LevelReach.main_top(String(b.kind))
	var ta: Array = a_spec.tops[ia]
	var tb: Array = b_spec.tops[ib]
	var r := Player.RADIUS
	best.from_top = ta
	best.to_top = tb
	for f: Dictionary in faces_at(plan, float(a.s)):
		var x_w := float(f.face)
		var dir := float(f.dir)
		# The roof edge nearest the face and the sideways run to it.
		var x_edge := float(a.side) + LevelCatalog.top_side(ta) - dir * float(ta[3]) * 0.5
		var gap := (x_edge - x_w) * dir
		if gap < 0.0 or gap > KICK_REACH:
			continue
		# Sideways toward the face at u, along the road with what is left of the runner's speed.
		for k in range(2, 11):
			var u := speed * float(k) / 10.0
			var along := sqrt(maxf(speed * speed - u * u, 0.0)) * margin
			var t1 := maxf(gap - r, 0.0) / u
			var contact := float(ta[2]) + LevelReach.arc_height(t1, false)
			if contact < float(ta[2]) - 1.0:
				continue
			var t2 := kick_air(float(tb[2]) - contact)
			if t2 <= 0.0:
				continue
			# Sideways: from the face to the near edge of b's roof, at most the kick's speed.
			var x_b_near := float(b.side) + LevelCatalog.top_side(tb) - dir * (float(tb[3]) * 0.5 - edge)
			var across := (x_b_near - x_w) * dir - r
			if across > Player.WALL_KICK_AWAY * t2 * margin:
				continue
			var air := t1 + t2
			var rel := float(a.v) - float(b.v)
			var land_lo := float(a.s) + float(ta[0]) + edge + (rel - speed * margin) * air
			var land_hi := float(a.s) + float(ta[1]) - edge + (rel + along) * air
			var roof_lo := float(b.s) + float(tb[0]) + edge
			var roof_hi := float(b.s) + float(tb[1]) - edge
			var slack := minf(land_hi, roof_hi) - maxf(land_lo, roof_lo)
			if slack > float(best.slack):
				best = {"ok": slack >= 0.0, "air": air, "needs": "wall kick", "slack": slack, "to_index": ib, "wall": String(f.wall),
					"from_top": ta, "to_top": tb}
	return best

## The Chimney: the first kick with the feet at `first` metres above the
## road, off one of two faces `width` metres apart (face to face); the
## runner crosses at the kick's sideways speed and kicks off the other face.
## Returns {apart: seconds between the kicks, second: the feet's height at
## the second kick, low: the lowest the feet are from the first kick to
## `until` seconds after the second}.
static func chimney(first: float, width: float, until: float) -> Dictionary:
	var apart := maxf(width - 2.0 * Player.RADIUS, 0.0) / Player.WALL_KICK_AWAY
	var second := first + kick_height(apart)
	var low := minf(first, second)
	var t := 0.0
	while t <= apart:
		low = minf(low, first + kick_height(t))
		t += 0.01
	t = 0.0
	while t <= until:
		low = minf(low, second + kick_height(t))
		t += 0.01
	return {"apart": apart, "low": low, "second": second}

# ---- checks ---------------------------------------------------------------------------

static func check(def: LevelDef, h: Dictionary, out: Array[String]) -> void:
	var what := "hazard '%s'" % h.id
	if float(h.params.get("to", 0.0)) <= float(h.at) + PANEL:
		out.append("%s: a retaining wall runs at least one panel (%s m) from `at` to \"to\"" % [what, PANEL])
	if not ["left", "right", "both"].has(String(h.params.get("side", "both"))):
		out.append("%s: side '%s' is not left, right or both" % [what, h.params.get("side", "")])
	if float(h.params.get("offset", OFFSET)) < 0.5:
		out.append("%s: a panel face %s m from the lane edge is in the traffic's way; keep it 0.5 m or more out" % [what, h.params.get("offset", OFFSET)])
