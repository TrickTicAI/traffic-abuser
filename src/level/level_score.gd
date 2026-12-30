## The scoring rules of one attempt at a level: Flow, trick points, coins,
## stars, rank, badges and the checkpoint bank. Pure rules: it is told what
## happened (a landing, a coin, a death) and keeps the numbers; LevelTricks
## watches the player and tells it. Nothing here reads the physics.
##
## The rules are the design's "Scoring, stars and flow":
## - A trick pays once per distinct encounter (a hop only onto a vehicle not
##   landed on in the last 10 s; a wall kick or slide jump once per vehicle in
##   10 s; a near miss once per hazard cycle or vehicle) and only when the
##   landing that completes it is not behind the take-off point, measured on
##   the roof that was left.
## - Trick points are multiplied by 1 + Flow. The no-deaths bonus and the time
##   bonus are not.
## - Flow (0 to 4) rises by one on each paid hop, slide jump or wall kick,
##   drops one level after 3.5 s without a paid trick, does not drop inside a
##   wait zone, and is 0 after a death or a restart.
## - Reaching a checkpoint banks the score and the coins. A restart there
##   returns both to the bank, so replaying a section never adds to what a
##   clean pass would have earned.
class_name LevelScore
extends RefCounted

signal trick(name: String, points: int, multiplier: int)
signal flow_changed(level: int)
signal air_paid(moves: Array, varied: bool, risky: bool)
signal coin_taken(id: String)

const POINTS := {"hop": 50, "long_jump": 100, "big_air": 100, "near_miss": 150, "wall_kick": 75,
	"slide_jump": 50, "wreck_surf": 200, "drop": 100, "coin": 25}
const TITLES := {"hop": "HOP", "long_jump": "LONG JUMP", "big_air": "BIG AIR", "near_miss": "NEAR MISS",
	"wall_kick": "WALL KICK", "slide_jump": "SLIDE JUMP", "wreck_surf": "WRECK SURF", "drop": "DROP", "coin": "COIN"}
const FLOW_MAX := 4
const FLOW_TIME := 3.5              # seconds without a paid trick before Flow drops a level
const SAME_AGAIN := 10.0            # seconds before the same vehicle pays the same trick again
const LONG_JUMP := 9.0              # metres of unsupported distance on the roof left
const LONG_JUMP_PER_METRE := 10
const BIG_AIR := 1.5                # seconds in the air
const DROP := 5.0                   # metres fallen
const BACKWARD := 1.0               # a landing more than this behind the take-off point pays nothing
const NO_DEATHS := 1000
const TIME_BONUS_PER_SECOND := 20
const RAISES_FLOW: Array[String] = ["hop", "slide_jump", "wall_kick"]

var def: LevelDef
var difficulty := "standard"
var time := 0.0                    # the attempt timer, as the game counts it
var score := 0
var flow := 0
var deaths := 0                    # deaths in this attempt (a level restart starts a new attempt)
var restarts := 0                  # restarts from a checkpoint in this attempt
var coins: Array[String] = []      # coin ids taken and still held
var splits: Array = []             # [{checkpoint (section id), t}]
var counts := {}                   # trick name -> times paid, kept through restarts
var used := {"double": 0, "slide": 0}
var touched := {}                  # vehicle kind -> true, every kind landed on
var air_changes := 0               # vehicles changed while both were in the air (the "air-transfer" dare)
var best_flow := 0
var finished := false

const MOVES := ["punch", "spin", "tuck", "wave"]
var freestyle := {"last": "", "points": 0, "moves": {}}
var _idle := 0.0
var _recent := {}                  # "trick|what" -> time it last paid
var _bank := {"score": 0, "coins": []}

func _init(p_def: LevelDef, p_difficulty := "standard") -> void:
	def = p_def
	difficulty = p_difficulty if LevelCatalog.DIFFICULTY.has(p_difficulty) else "standard"

var multiplier: int:
	get:
		return 1 + flow

# ---- the attempt -----------------------------------------------------------------------

## A new attempt from the level start.
func reset() -> void:
	time = 0.0
	score = 0
	freestyle = {"last": "", "points": 0, "moves": {}}
	deaths = 0
	restarts = 0
	coins.clear()
	splits.clear()
	counts.clear()
	used = {"double": 0, "slide": 0}
	touched.clear()
	air_changes = 0
	best_flow = 0
	finished = false
	_recent.clear()
	_bank = {"score": 0, "coins": []}
	_set_flow(0)

## One tick of a running attempt. `in_wait_zone`: the runner is inside a
## stretch the level marks as a wait.
func tick(dt: float, in_wait_zone := false) -> void:
	time += dt
	if flow <= 0 or in_wait_zone:
		_idle = 0.0
		return
	_idle += dt
	if _idle >= FLOW_TIME:
		_idle = 0.0
		_set_flow(flow - 1)

func died() -> void:
	deaths += 1
	_set_flow(0)

## The runner reached a checkpoint: what they hold is theirs to keep.
func checkpoint(section_id: String) -> void:
	splits.append({"checkpoint": section_id, "t": time})
	_bank = {"score": score, "coins": coins.duplicate(), "air": freestyle.duplicate(true)}

## A restart at a checkpoint: score and coins go back to what was banked
## there, Flow and the chain start again. The timer is not touched.
func restarted() -> void:
	restarts += 1
	score = int(_bank.score)
	freestyle = _bank.get("air", {"last": "", "points": 0, "moves": {}}).duplicate(true)
	coins.assign((_bank.coins as Array).duplicate())
	_recent.clear()
	_set_flow(0)

# ---- tricks ------------------------------------------------------------------------------

## A completed landing and what it finished. `landing`:
##   forward: metres the landing point is ahead of the take-off point, on the
##            roof that was left (negative is behind);
##   distance: metres travelled over that roof's frame while unsupported;
##   air: seconds in the air; fall: metres from the highest point to the landing;
##   from, to: what was left and what was landed on ("" when not a vehicle);
##   to_kind: the kind of vehicle landed on; hop: landed on another vehicle
##   than the one left; took_off: "jump", "double", "wall", "slide", "coyote" or "" (walked off);
##   wall: the vehicle kicked off, when a wall kick is part of this jump;
##   moves: air tricks actually performed, in order (repeats count);
##   surf: the landing ends a wreck surf (left a tumbling wreck within a second of landing on it).
## Returns the trick names it paid.
func landing(l: Dictionary) -> Array[String]:
	var paid: Array[String] = []
	var to := String(l.get("to", ""))
	if String(l.get("to_kind", "")) != "":
		touched[String(l.to_kind)] = true
	if bool(l.get("in_flight", false)) and bool(l.get("hop", false)):
		air_changes += 1
	if float(l.get("forward", 0.0)) < -BACKWARD:
		return paid               # not gaining on the roof left: nothing pays
	if bool(l.get("hop", false)) and to != "" and _fresh("hop", to):
		paid.append(_pay("hop", POINTS.hop))
	if String(l.get("took_off", "")) == "slide" and _fresh("slide_jump", String(l.get("from", ""))):
		paid.append(_pay("slide_jump", POINTS.slide_jump))
	if String(l.get("wall", "")) != "" and _fresh("wall_kick", String(l.wall)):
		paid.append(_pay("wall_kick", POINTS.wall_kick))
	var distance := float(l.get("distance", 0.0))
	if distance >= LONG_JUMP:
		paid.append(_pay("long_jump", POINTS.long_jump + int(floorf(distance - LONG_JUMP)) * LONG_JUMP_PER_METRE))
	var air := float(l.get("air", 0.0))
	if air >= BIG_AIR:
		paid.append(_pay("big_air", int(roundf(float(POINTS.big_air) * air))))
	if float(l.get("fall", 0.0)) >= DROP:
		paid.append(_pay("drop", POINTS.drop))
	if bool(l.get("surf", false)):
		paid.append(_pay("wreck_surf", POINTS.wreck_surf))
	var moves: Array = l.get("moves", [])
	if not moves.is_empty() and to != "" and (l.get("hop", false) or float(l.get("forward", 0.0)) >= 1.0) and _fresh("freestyle", to):
		# Time, risk and Flow belong to the jump. Each gesture pays its base
		# once, and a change from the last scored gesture adds variety.
		var risk: bool = distance >= LONG_JUMP or float(l.get("fall", 0.0)) >= DROP or l.get("wall", "") != ""
		var bonus := roundi(air * 60) + 80 * int(risk)
		var varied := false
		for move: String in moves:
			var changed: bool = freestyle.last != "" and freestyle.last != move
			varied = varied or changed
			var base := 40 + bonus + 50 * int(changed)
			bonus = 0
			freestyle.points += base * multiplier
			freestyle.last = move
			freestyle.moves[move] = int(freestyle.moves.get(move, 0)) + 1
			paid.append(_pay(move, base))
		var quality := int(air >= 1.0) + int(risk) + int(varied)
		_set_flow(flow + (2 if quality >= 2 else 1))
		air_paid.emit(moves, varied, risk)
	return paid

## The runner got away from something deadly by less than a metre. `what` is
## the hazard's id and cycle, or the vehicle's id: each pays once.
func near_miss(what: String) -> bool:
	if _recent.has("near_miss|" + what):
		return false
	_recent["near_miss|" + what] = time
	_pay("near_miss", POINTS.near_miss)
	return true

## A trick only a power makes (a hop with a power fired, a Stomp landing, a
## Pulse hit). The ability system saw it and gives its points before the Flow
## multiplier and the name the HUD shows. It pays like every trick: times
## 1 + Flow, and the same vehicle or target pays the same one once in 10 s.
## It does not raise Flow (the hop it rides on already did).
func power_trick(name: String, base: int, what: String, title := "") -> bool:
	if not _fresh(name, what):
		return false
	_pay(name, base, title)
	return true

func coin(id: String) -> bool:
	if coins.has(id):
		return false
	coins.append(id)
	_pay("coin", POINTS.coin)
	coin_taken.emit(id)
	return true

func used_double_jump() -> void:
	used.double = int(used.double) + 1

func used_slide() -> void:
	used.slide = int(used.slide) + 1

# ---- the result ----------------------------------------------------------------------------

## Stars a finish at `seconds` earns on this difficulty.
func stars_for(seconds: float) -> int:
	var st: Dictionary = def.data.stars
	var n := 3 if seconds <= float(st.fast) else (2 if seconds <= float(st.par) else 1)
	return mini(n, int(LevelCatalog.DIFFICULTY[difficulty].star_cap))

## Stars a finish right now would earn, and the seconds left before that drops.
func stars_now() -> Dictionary:
	var n := stars_for(time)
	var st: Dictionary = def.data.stars
	var limit := float(st.fast) if n == 3 else (float(st.par) if n == 2 else INF)
	if n < 3 and n == int(LevelCatalog.DIFFICULTY[difficulty].star_cap) and time <= float(st.par):
		limit = float(st.par)
	return {"stars": n, "seconds_left": limit - time}

func rank_for(points: int) -> String:
	return rank_at(def.data.ranks, points)

static func rank_at(r: Dictionary, points: int) -> String:
	if float(r.s) <= 0.0:
		return ""                # the level has no thresholds yet
	for letter: String in ["s", "a", "b", "c"]:
		if float(points) >= float(r[letter]):
			return letter.to_upper()
	return ""

## The runner crossed the finish at the attempt time `seconds`. Adds the
## bonuses and returns the run as Progress.record_run() takes it (the caller
## adds loadout, ghost, seed and build). `found_before`: coin ids found in
## earlier runs, for the all-coins badge.
func finish(seconds: float, found_before: Array = []) -> Dictionary:
	time = seconds
	finished = true
	var bonus_deaths := NO_DEATHS if deaths == 0 else 0
	var bonus_time := int(floorf(maxf(float(def.data.stars.one_star) - seconds, 0.0))) * TIME_BONUS_PER_SECOND
	score += bonus_deaths + bonus_time
	var all_coins := true
	for c: Dictionary in def.data.coins:
		if not coins.has(String(c.id)) and not found_before.has(String(c.id)):
			all_coins = false
	return {
		"level": def.id(), "world": int(def.data.world), "index": int(def.data.index), "difficulty": difficulty,
		"time": seconds, "score": score, "stars": stars_for(seconds), "rank": rank_for(score),
		"deaths": deaths, "restarts": restarts, "coins": coins.duplicate(), "coins_in_level": (def.data.coins as Array).size(),
		"badges": {"coins": all_coins and not (def.data.coins as Array).is_empty(), "no_deaths": deaths == 0, "dare": dare_done()},
		"freestyle": freestyle.duplicate(true), "splits": splits.duplicate(true), "tricks": counts.duplicate(), "best_flow": best_flow,
		"bonus": {"no_deaths": bonus_deaths, "time": bonus_time},
	}

## Whether the level's dare holds for this attempt so far.
func dare_done() -> bool:
	var dare: Dictionary = def.data.get("dare", {})
	match String(dare.get("id", "")):
		"take-coin":
			return coins.has(String(dare.what))
		"coin-count":
			return coins.size() >= int(dare.what)
		"coin-line":
			var prefix := String(dare.get("what", "")) + "."
			var count := 0
			for id in coins:
				if id.begins_with(prefix):
					count += 1
			return count >= 3
		"no-double-jump":
			return int(used.double) == 0
		"no-slide":
			return int(used.slide) == 0
		"never-touch":
			return not touched.has(String(dare.get("what", "")))
		"no-checkpoint":
			return restarts == 0
		"flow-4":
			return flow >= FLOW_MAX
		"air-transfer":
			return air_changes > 0
		"touch":
			return touched.has(String(dare.get("what", "")))
	return false

## In infinite traffic every id is unique, so encounters that have
## left the window need not stay in the score for the entire run.
func retire_tricks() -> void:
	for key: String in _recent.keys():
		if time - float(_recent[key]) > SAME_AGAIN:
			_recent.erase(key)

# ---- internals --------------------------------------------------------------------------------

## True when `what` has not paid this trick in the last SAME_AGAIN seconds; marks it paid now.
func _fresh(name: String, what: String) -> bool:
	var key := name + "|" + what
	if _recent.has(key) and time - float(_recent[key]) < SAME_AGAIN:
		return false
	_recent[key] = time
	return true

func _pay(name: String, base: int, shown := "") -> String:
	var m := multiplier
	score += base * m
	counts[name] = int(counts.get(name, 0)) + 1
	_idle = 0.0
	trick.emit(shown if shown != "" else name, base * m, m)
	if RAISES_FLOW.has(name):
		_set_flow(flow + 1)
	return name

func _set_flow(level: int) -> void:
	level = clampi(level, 0, FLOW_MAX)
	if level == flow:
		return
	flow = level
	best_flow = maxi(best_flow, flow)
	_idle = 0.0
	flow_changed.emit(flow)
