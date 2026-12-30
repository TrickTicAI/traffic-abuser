## The bot's wall kicks off retaining panels (LevelPanels).
##   rescue  the Wall Save: in the air with no landing it can reach and a face
##           within reach beside it, it steers into the face and presses jump
##           on the touch (the player's own kick then sends it back over the
##           lanes and up, and the ordinary air logic picks a landing).
##   teach   playing for coins: coins hung on a kick's arc beside a face (the
##           First Kick's, the Chimney's) are taken by running at the face off
##           the roof, jumping, and kicking on the touch; `chase` flies the
##           kick, and the next one off the opposite face when coins lead on.
## It reads only what a player sees: where the faces, the coins and it are.
class_name BotKick
extends RefCounted

## A face this far to the side (metres, from the capsule's surface) is in reach.
const REACH := 2.6
## Pressed when the capsule is this close to the face: on the touch, so a
## double jump still in hand is not spent instead.
const TOUCH := 0.06
## Not when the feet are this low above the road: no kick would get back up.
const LOW := 1.2

## The bot's output for this tick ({dir, slide, jump}), or {} for no kick.
## `me` is BotWorld.me (p = (s, side) on the road).
static func rescue(game: Game, me: Dictionary) -> Dictionary:
	var run := game.course as LevelRun
	if run == null or LevelPanels.walls(run.plan).is_empty():
		return {}
	var p: Vector2 = me.p
	var above := float(me.y) - run.road.path.point(p.x).y
	if above < LOW:
		return {}
	var best := {}
	for f: Dictionary in LevelPanels.faces_at(run.plan, p.x + 1.0):
		var gap := (p.y - float(f.face)) * float(f.dir) - Player.RADIUS
		if gap < -0.2 or gap > REACH:
			continue
		if best.is_empty() or gap < float(best.gap):
			best = {"gap": gap, "dir": float(f.dir)}
	if best.is_empty():
		return {}
	# Into the face (sideways), still forward along the road.
	var out := {"dir": Vector2(0.45, -float(best.dir)).normalized(), "slide": false, "jump": false}
	out.jump = float(best.gap) <= TOUCH
	return out

## A coin this far from a face (metres, into the lanes) hangs on a kick's arc.
const ARC := 2.8
## The runner kicks for one when it is within this of the face (capsule to face).
const FROM := 4.6
## Seconds before the run at the face that the bot stays on its roof for it.
const HOLD := 2.5
## A kick coin has the wall at least this far (metres) on both sides of it.
const SPAN := 4.0

## On a roof, playing for coins: the kick to make for the nearest coin ahead on a
## kick's arc beside a face. {} for none; else {dir, jump, face, side, coin}: run at
## the face (`dir`) and press jump when `jump` (timed so the touch comes just before
## the runner passes the coin).
static func teach(game: Game, me: Dictionary, coins: Array, car: Dictionary) -> Dictionary:
	var run := game.course as LevelRun
	if run == null or LevelPanels.walls(run.plan).is_empty():
		return {}
	var p: Vector2 = me.p
	var vx := maxf(float((car.vel as Vector2).x), 1.0)
	var lateral := LevelTuning.value("run")
	var best := {}
	for coin: Dictionary in coins:
		if String(coin.car) != "":
			continue
		var ahead := float(coin.s) - p.x
		if ahead < 1.0 or ahead > vx * (HOLD + 1.0) + 5.0:
			continue
		if float(coin.y) < float(me.y) + 0.5:
			continue
		for f: Dictionary in LevelPanels.faces_at(run.plan, float(coin.s)):
			var off := (float(coin.d) - float(f.face)) * float(f.dir)
			var gap := (p.y - float(f.face)) * float(f.dir) - Player.RADIUS
			if off < 0.2 or off > ARC or gap < 0.0 or gap > FROM:
				continue
			# Only beside a wall that stands on both sides of it (not one past a wall's end).
			if not _face_at(run.plan, float(coin.s) - SPAN, float(f.face)) or not _face_at(run.plan, float(coin.s) + SPAN, float(f.face)):
				continue
			if best.is_empty() or ahead < float(best.ahead):
				best = {"ahead": ahead, "face": float(f.face), "side": float(f.dir), "gap": gap, "coin": String(coin.id)}
	if best.is_empty():
		return {}
	# In a chimney (a face on the other side too, CHIMNEY metres or less apart) the run
	# at the face leans forward (LevelPanels.CHIMNEY_LEAN) and keeps its speed along the
	# road: the kicks carry it over what is ahead. Elsewhere it goes nearly straight at the face.
	var lean := 0.25
	var up_chimney := _opposite(run.plan, float(best.ahead) + p.x, float(best.face), float(best.side))
	if up_chimney:
		lean = LevelPanels.CHIMNEY_LEAN
		var top := float(me.get("top", lateral))
		lateral = top / sqrt(1.0 + lean * lean)
		vx += top * lean / sqrt(1.0 + lean * lean)
	# Running at the face, the touch comes about gap / run speed after the take-off.
	var t_touch := float(best.gap) / lateral
	var t_coin := float(best.ahead) / vx
	if t_coin > t_touch + HOLD:
		return {}
	# Until the run at the face begins, it stays on this roof (no other transfer); then
	# it runs at the face and takes off at the roof's edge, still running.
	var go := t_coin <= t_touch + 0.06
	if up_chimney:
		# Up a chimney it does not stand and wait (that costs the run its speed): it hops
		# on as usual until the coin is close, then goes at once, still running.
		if t_coin > t_touch + CHIMNEY_GO or t_coin < t_touch * 0.5:
			return {}
		go = true
	best.t_coin = t_coin
	best.dir = Vector2(lean, -float(best.side)).normalized() if go else Vector2.ZERO
	var edge := INF
	var spot := int(me.get("spot", -1))
	if spot >= 0 and spot < (car.spots as Array).size():
		var sp: Dictionary = car.spots[spot]
		edge = (float(sp.b1) if float(best.side) < 0.0 else float(sp.b0)) - p.y
		edge = absf(edge)
	# (Up a chimney the lean would carry it off the roof's front first: it jumps at once.)
	best.jump = go and (edge < 0.4 or up_chimney)
	return best

## In the air on a kick `k` (from teach, or the last chase): steer into its face and
## press on the touch. Returns {dir, slide, jump, kicked} or {} once the kick is
## spent and no coin on the next arc leads on (then the ordinary air logic lands).
static func chase(game: Game, me: Dictionary, coins: Array, k: Dictionary) -> Dictionary:
	var run := game.course as LevelRun
	if run == null:
		return {}
	var p: Vector2 = me.p
	var above := float(me.y) - run.road.path.point(p.x).y
	if above < LOW:
		return {}
	var gap := (p.y - float(k.face)) * float(k.side) - Player.RADIUS
	# (A joint between two panels is half a metre: the capsule touches one or the other.)
	var standing := false
	for ahead: float in [0.0, 1.0, 2.0]:
		for f: Dictionary in LevelPanels.faces_at(run.plan, p.x + ahead):
			if absf(float(f.face) - float(k.face)) < 0.05:
				standing = true
	if not standing or gap > FROM + 1.0:
		return {}
	return {"dir": Vector2(0.3, -float(k.side)).normalized(), "slide": false, "jump": gap <= TOUCH}

## True while the runner already crosses toward the face of kick `k` at the kick's own
## speed or more: then a push sideways only turns the run (the air control keeps the
## speed, so the along-road part is what goes), and a clean kick holds no direction.
static func crossing(me: Dictionary, k: Dictionary) -> bool:
	var h: Vector2 = me.h
	return -h.y * float(k.side) >= Player.WALL_KICK_AWAY * 0.8

## After a kick off `k`: the kick off the opposite face, when a coin ahead hangs
## on its arc within the time the crossing takes. {} for none.
static func next_kick(game: Game, me: Dictionary, coins: Array, k: Dictionary) -> Dictionary:
	var run := game.course as LevelRun
	if run == null:
		return {}
	var p: Vector2 = me.p
	for f: Dictionary in LevelPanels.faces_at(run.plan, p.x + 2.0):
		if float(f.dir) * float(k.side) > 0.0:
			continue          # the same side
		for coin: Dictionary in coins:
			if String(coin.car) != "":
				continue
			var ahead := float(coin.s) - p.x
			var off := (float(coin.d) - float(f.face)) * float(f.dir)
			if ahead > 0.0 and ahead < 25.0 and off > 0.2 and off < ARC + 2.6:
				return {"face": float(f.face), "side": float(f.dir), "coin": String(coin.id)}
	return {}

## Faces this far apart or less are a chimney (the needle's are 5.2 m).
const CHIMNEY := 7.0
## Up a chimney the run at the face starts when the first coin is this many seconds
## more than the touch away, or less.
const CHIMNEY_GO := 0.6

## Is there a face on the other side of `face` (its `side`), CHIMNEY metres or less away, at s?
static func _opposite(plan: LevelPlan, s: float, face: float, side: float) -> bool:
	for f: Dictionary in LevelPanels.faces_at(plan, s):
		if float(f.dir) * side < 0.0 and absf(float(f.face) - face) <= CHIMNEY:
			return true
	return false

static func _face_at(plan: LevelPlan, s: float, face: float) -> bool:
	for f: Dictionary in LevelPanels.faces_at(plan, s):
		if absf(float(f.face) - face) < 0.05:
			return true
	return false
