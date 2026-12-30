## Plays a level of the level system the way a person does: it reads the game
## every physics tick and answers with the controls only (Input actions and
## mouse-motion events). It never moves the player, never changes the world,
## and knows nothing about any particular level: no recorded inputs, no
## per-level tables, no reading of the level's intended lines.
##
## What it reads (BotWorld): the runner, the physical vehicles around it with
## every spot a runner can stand on, what the traffic plan says each vehicle
## will do (leave by an exit, wreck), and the low hazards with their clearance.
##
## How it plays:
## - Each transfer is a take-off and landing window between two moving
##   footprints (BotJump): where the feet come down to the target's height,
##   against where the target will be then, in the frame of the roof left.
## - On a roof it picks the best target it can reach (progress toward the
##   finish, faster lanes, room to spare), runs to the take-off point and
##   jumps at the best moment of the window.
## - In the air it steers to where the target will be, uses the double jump
##   when it needs it, and gives up a target it can no longer reach for one it can.
## - Before a low beam it gets low (a deck, a cab, a ramp foot; FAST also
##   slides), leaves a vehicle before its exit, and stays off wrecks.
##
## Profiles: FAST takes tighter windows and faster lanes; SAFE keeps more
## reach in hand and waits when unsure. The seed (rng) varies small choices:
## reaction delay, where in a window it takes off, ties between targets.
## After a death it restarts the way a player does (game.restart()) up to
## max_restarts times. Every result says automated: true.
class_name LevelBot
extends Node

## Input-only proof records the exact events before the viewport scales them.
signal control_event(event: InputEvent)

const SAFE := "safe"
const FAST := "fast"
const PROFILES := {
	"fast": {"margin": Vector2(0.3, 0.3), "pull": 0.2, "min_slack": 0.25, "double": true, "double_cost": 1.5,
		"react": [0, 2], "exit_margin": 6.0, "horizon": 6.0, "land_cost": 2.0, "slack_weight": 0.3, "slide": true,
		"switch": 1.0},
	"safe": {"margin": Vector2(0.45, 0.4), "pull": 0.45, "min_slack": 0.8, "double": true, "double_cost": 5.0,
		"react": [2, 5], "exit_margin": 20.0, "horizon": 3.0, "land_cost": 1.0, "slack_weight": 1.0, "slide": false,
		"switch": 1.0},
}
const MOVES := ["move_forward", "move_back", "move_left", "move_right"]
const RESTART_WAIT := 24          # ticks from a death to the restart key (0.2 s)
const EVAL_EVERY := 3             # ticks between full target searches on a roof
const LIP_HOP_TICKS := 240        # ticks a lip jump flies with no input
const LEAVE_PREP := 2.5           # seconds before an exit or an inescapable beam the vehicle must be left
const WRECK_BRAKE := 9.0          # m/s2 a wreck slows at
const TRAVEL_LANE := 2.0          # metres: vehicles this close sideways are in one lane (see _travel)
const STAY_MIN := 2.0             # a target must stay usable this long after landing
const EDGE := 0.35
## Seconds before a beam from which the runner keeps to a low part (no
## wandering up a ramp to look for a jump that the beam would then forbid).
const HOLD_LOW := 2.5
## Run speed (relative to the vehicle) when walking down to a lower top.
const DOWN_SPEED := 5.0                # feet kept this far inside a spot when running on it
const LOOK_RANGE_BEHIND := 25.0
const LOOK_RANGE_AHEAD := 45.0
const LOOK_RANGE_SIDE := 9.0
## The finish gate is a plane. From something standing still within this
## share of a jump's reach of it, the runner goes through in the air.
const GATE_REACH := 0.88
const GATE_RANGE := 30.0
## Slower than this (m/s) a vehicle or a top stands still.
const STILL := 0.5
## A target top this far above the feet is a climb: it is also tried from a
## standstill, because a run-up carries the feet into its side before they
## are above it. STOP_TIME: seconds to come to rest at the take-off point.
const CLIMB := 0.6
const STOP_TIME := 0.25

var game: Game
var rng := RandomNumberGenerator.new()
## One entry per decision that matters: takeoff (the transfer chosen, with its
## window), landed / missed, double, retarget, wait, duck, slide, death,
## restart, finish, stall, stop.
var log: Array = []
var profile := FAST
## The device the bot's hands are on (src/bots/bot_input.gd): null presses the
## input actions themselves; a BotInput sends a gamepad's or a keyboard and
## mouse's events for the player's bindings (--input=pad|kbm).
var input: BotInput = null
var max_restarts := 5
## Keep playing until the finish: no restart limit, and a stall retries from
## the checkpoint as a stuck player would (`stall` and `restart` notes). The
## menus' test bot (App.menu_bot: the browser playthrough and the Windows
## run) plays this way, so a death on another machine is retried as a player
## would. The headless tests keep the limit, where a death or a stall is a
## finding. Each retry plays differently (`_vary`), or a checkpoint would
## replay the same death for ever.
var persist := false
var _base_profile := ""
## false: the bot ignores low hazards (used to show a failure being reported).
var ducks := true
## Play for coins: a roof that brings the runner to coins is worth more
## (COIN_WORTH metres of progress each, up to COIN_MOST). The evidence
## command's filmed run plays this way (`--bot-coins`), so a video shows
## coins being taken; it is slower than playing for the time.
var coins := false
const COIN_WORTH := 14.0
const COIN_MOST := 4
const COIN_TRY := 360
var _coin_try := {}
## Play for pickups (`--bot-pickups` on the game's command line, `--pickups`
## on tools/level/bot_run.gd): while the slot is empty a roof that carries the
## runner to a pickup is worth a coin's progress, and it stands in line with
## it (BotWorld.want_pickups). What it holds it uses on the line the pickup
## opens (_pickup_use): a Shield just before a hazard it will pass, a Freeze
## while a timed hazard ahead is open (it stays open the Freeze's 3 s), a Coin
## Magnet with coins close ahead, and a Nitro as the boost of a jump that
## needs the double jump or that neither jump reaches (needs "nitro"). Off, the bot
## never presses the pickup key: its finishes are finishes without a pickup.
var pickups := false
## Seconds of travel ahead within which a hazard calls for a Shield or a Freeze.
const PICKUP_AHEAD := 2.5
## Metres ahead (and to the side) coins must lie in for the Coin Magnet, and how many.
const MAGNET_AHEAD := 24.0
const MAGNET_SIDE := 6.0
const MAGNET_COINS := 3
## A jump that needs the Nitro must have this much more reach to spare than a plain one.
const NITRO_SLACK := 0.5
var _held_pickup := ""            # the kind in the slot last tick
var _pickup_up := false           # the pickup key is down: let it go next tick
var _pickup_tick := -1000         # the bot's tick of the last press (the slot empties on the ability system's tick)
var _nitro_due := false           # a jump planned with the Nitro was pressed: boost on the take-off
var _pickups_taken: Array = []
var _pickups_used: Array = []
var _kick := {}                   # a deliberate wall kick under way (BotKick.teach/chase)
var _kicks_at := 0                # the player's wall kick count when it began
var _kick_tick := 0
var stopped := false
## Stalled: alive, with the attempt running, and no further along the road
## than it already was STALL_AFTER seconds ago. It is an outcome of its own,
## not a death: a runner left standing with no way on (a stopped roof with
## nothing in reach) or going back and forth between the same roofs. The bot
## stops there and says where (`stall` in the result and the log). The
## longest honest wait of a level (a booth's red lamp, a queue forming) is
## well under it.
const STALL_AFTER := 20.0
var stalled := false
var stall := {}
var _far_s := -INF                # the furthest it has been along the road in this attempt
var _far_tick := 0                # the bot's tick then
## Print one line per tick of what the bot sees and does (for tools/level/bot_run.gd --debug).
var debug := false
## Print the target candidates around this tick (0: never). Diagnostics.
var dump_tick := 0
var _go := {}                     # vehicle id -> metres it can still go on within the horizon (see _travel)
var _go_tick := -1
var _struck := {}

var _p: Dictionary = PROFILES.fast
var _w: BotWorld
var _player: Player
var _ticks := 0
var _seed := 0
var _target := {}                 # the transfer being prepared on a roof
var _walk := {}                   # a lower spot of the same vehicle being walked down to
var _pending := {}                # a jump pressed, not yet taken off
var _flight := {}                 # the transfer in the air
var _lip_hops := {}               # kicker id -> true: lip-jumped this attempt
var _lip_hop_tick := -1           # tick of the last lip jump
var _jump_tick := -1
var _jump_up := false
var _last := {}                   # player stats last tick
var _was_ground := true
var _deaths := 0
var _restarts := 0
var _dead_wait := -1
var _virtual := ""
var _finished := false
var _finish_time := -1.0
var _transfers := 0
var _jumps := 0
var _first_failed := {}
var _first_death := {}
var _wait_logged := ""
var _duck_logged := ""
var _sliding := false
var _restart_sent: Object = null  # the player a device's restart key was sent for
var _held := {}
## The look: the camera's yaw when the last turn was sent, the turn sent since
## that the camera has not taken yet, and for how many ticks (after
## LOOK_PATIENCE ticks without a change it was dropped, not delayed).
const LOOK_PATIENCE := 30
var _look_from := INF
var _look_sent := 0.0
var _look_age := 0
var _avoid := {}                  # target key -> tick until which it is not chosen
var _target_bad := 0
var _dump_air := ""               # a dump move in the air (BotDump): "ramp", "kick", "stamp"

var _dbg := ""

static var _build := ""

func _ready() -> void:
	_seed = int(rng.seed)

# ---- every tick -----------------------------------------------------------------------

func _physics_process(_dt: float) -> void:
	if stopped or game == null or not (game.course is LevelRun) or game.player == null or game.paused:
		return
	_ticks += 1
	_p = PROFILES.get(profile, PROFILES.fast)
	if input != null:
		input.tick()
	if _jump_up:
		_send_jump(false)
	if _pickup_up:
		_send_pickup(false)
	if _w == null or _w.run != game.course:
		_w = BotWorld.new(game)
		# `--bot-coins` on the game's command line: this run plays for coins.
		coins = coins or Game._args().has("bot-coins")
		_w.want_coins = coins
		pickups = pickups or Game._args().has("bot-pickups")
	_w.want_pickups = pickups
	if game.player != _player:
		_new_attempt()
	match game.state:
		Game.State.READY:
			_set_keys({"move_forward": true})
			_look(game.road.path.heading(game.player_s))
			return
		Game.State.DEAD:
			_on_dead(game.outcome)
			return
		Game.State.FINISHED:
			if not _finished:
				_finished = true
				_finish_time = game.run_time
				_note("finish", {"time": snappedf(game.run_time, 0.001)})
				release_all()
			return
	if _virtual != "":
		_on_dead(_virtual)
		return
	_w.refresh()
	_watch_hazards()
	if _virtual != "":
		_on_dead(_virtual)
		return
	if _stalls():
		return
	_follow_player()
	_pickup_use()
	var out := {"dir": Vector2.ZERO, "slide": false, "jump": false}
	if game.player.on_ground and not (_w.me.car as Dictionary).is_empty():
		out = _ground()
	elif game.player.on_ground:
		out = _ground_other()
	else:
		out = _air()
	if debug:
		var me := _w.me
		print("%5d %s p=(%.2f,%.2f) y=%.2f vy=%.2f h=(%.2f,%.2f) fr=(%.2f,%.2f) on=%s tgt=%s fl=%s dir=(%.2f,%.2f) j=%s %s" % [_ticks,
			"G" if game.player.on_ground else "A", me.p.x, me.p.y, me.y, me.vy, me.h.x, me.h.y, me.frame.x, me.frame.y,
			_ground_key() if game.player.on_ground else "-", _tkey(_target) if not _target.is_empty() else "-",
			_flight.get("to", "-"), out.dir.x, out.dir.y, out.jump, _dbg + " wish=%s yaw=%.3f cam=%.3f head=%.3f keys=%s" % [game.player.call("_wish_direction"), game.player.yaw, game.camera.yaw, me.heading, _held]])
		_dbg = ""
	_apply(out)

## True once: the attempt has made no way along the road for STALL_AFTER seconds.
func _stalls() -> bool:
	var s := game.player_s
	if s > _far_s + 0.5:
		_far_s = s
		_far_tick = _ticks
		return false
	if float(_ticks - _far_tick) * _w.dt < STALL_AFTER:
		return false
	stalled = true
	stopped = not persist
	_note("stall", {"on": _ground_key() if game.player.on_ground else "", "furthest": snappedf(_far_s, 0.1),
		"finish": snappedf((game.course as LevelRun).plan.finish_at, 0.1),
		"why": "alive and no further along the road for %d s" % int(STALL_AFTER)})
	stall = log.back()
	release_all()
	if persist:
		_far_tick = _ticks
		_restart()
	return true

## Playing for coins on a truck at a kicker's lip with coins over the gap
## ahead in its lane: the kicker's id when it is time to jump straight up
## (the front axle at the lip), else "".
func _lip_hop(car: Dictionary) -> String:
	if not coins or not game.player.on_ground:
		return ""
	var me := _w.me
	var lane := _w.run.def.lane_at(float(car.d))
	for k: Dictionary in _w.run.def.data.road.get("kickers", []):
		if _lip_hops.has(String(k.id)) or not LevelKickers.covers(k, lane):
			continue
		var front := float(car.s) + LevelKickers.axles(String(car.kind)).x
		if front < float(k.at) - 0.6 or front > float(k.at) + 0.6:
			continue
		var land := LevelKickers.landing(_w.run.def, _w.road.path, k)
		for coin: Dictionary in _w.coins:
			if float(coin.s) > float(k.at) and float(coin.s) < float(land.at) and absf(float(coin.d) - float((me.p as Vector2).y)) < 2.0:
				return String(k.id)
	return ""

func _new_attempt() -> void:
	_player = game.player
	_restart_sent = null
	_far_s = -INF
	_far_tick = _ticks
	_coin_try = {}
	_kick = {}
	if _w != null:
		_w.coin_skip.clear()
	_target = {}
	_walk = {}
	_pending = {}
	_flight = {}
	_lip_hops = {}
	_lip_hop_tick = -1
	_jump_tick = -1
	_nitro_due = false
	_held_pickup = game.abilities.pickup if game.abilities != null else ""
	_was_ground = true
	_dead_wait = -1
	_virtual = ""
	_sliding = false
	_duck_logged = ""
	_last = _player.stats.duplicate()

## The level's low hazards are being built on another branch; until they are
## solid, a runner whose head is above a live beam has failed all the same.
func _watch_hazards() -> void:
	var hz: Node = (game.course as LevelRun).hazards
	if hz != null:
		if hz.has_signal("struck") and not hz.is_connected("struck", _on_struck):
			hz.connect("struck", _on_struck)
		return
	var head := game.player.global_position.y + game.player.capsule_height()
	var b := _w.beam_hit(_w.me.p, head)
	if not b.is_empty():
		_virtual = "swept off by %s (head %.2f m above the road, clearance %.2f m; the bot's own check while hazards are not solid)" \
			% [b.id, head - float(b.road_y), float(b.clearance)]

func _on_dead(reason: String) -> void:
	if _restart_sent != null and _restart_sent == game.player:
		return                     # the restart key is on its way (a device's event arrives next frame)
	if _dead_wait < 0:
		_deaths += 1
		if not _flight.is_empty():
			_end_flight("died: " + reason)
		var death := {"reason": reason, "time": snappedf(game.run_time, 0.001), "in_game": game.state == Game.State.DEAD}
		if not _struck.is_empty() and _ticks - int(_struck.tick) < 600:
			death.after = "%s by %s at %.1f m" % ["thrown" if String(_struck.effect) == "throw" else "hit", _struck.hazard, float(_struck.s)]
		_note("death", death)
		if _first_death.is_empty():
			_first_death = log.back()
		release_all()
		_dead_wait = RESTART_WAIT
	_dead_wait -= 1
	if _dead_wait > 0:
		return
	if _restarts >= max_restarts and not persist:
		stopped = true
		_note("stop", {"why": "restart limit %d reached" % max_restarts})
		return
	_restart()

## The retry key (or Game.restart), from the last checkpoint.
func _restart() -> void:
	_restarts += 1
	_virtual = ""
	_dead_wait = -1
	_note("restart", {"section": int((game.course as LevelRun).restart_section)})
	if persist:
		_vary()
	if input != null:
		_restart_sent = game.player
		input.tap("restart")
	else:
		game.restart()

## A persistent bot's retry: a new seed (other near-equal targets, other
## reaction ticks) and, every other retry, the safe line with its wider margins.
## A checkpoint restart rebuilds the same world, so the same choices would die
## in the same place.
func _vary() -> void:
	if _base_profile == "":
		_base_profile = profile
	_seed += 7919
	rng.seed = _seed
	profile = SAFE if _restarts % 2 == 1 else _base_profile
	_note("vary", {"seed": _seed, "profile": profile})

## Take-offs, double jumps and landings, read from the player.
func _follow_player() -> void:
	var st: Dictionary = game.player.stats
	if int(st.jumps) > int(_last.get("jumps", 0)):
		_jumps += 1
		_flight = _pending.duplicate() if not _pending.is_empty() else {"to": "", "needs": "jump", "unplanned": true}
		_flight.takeoff_tick = _ticks
		_flight.from = _flight.get("from", _ground_key())
		if not _pending.is_empty():
			_note("takeoff", {"from": _flight.from, "to": _flight.to, "needs": _flight.needs, "window": _flight.window,
				"press_tick": _pending.press_tick})
		if _nitro_due and String(_flight.get("needs", "")) == "nitro":
			_use_held("the boost of the jump to %s" % _flight.get("to", ""))
		_nitro_due = false
		_pending = {}
	if int(st.double_jumps) > int(_last.get("double_jumps", 0)):
		_note("double", {"to": _flight.get("to", ""), "window": _flight.get("double_window", {})})
	if not _pending.is_empty() and _ticks - int(_pending.press_tick) > 6:
		_note("wait", {"why": "the jump press did nothing", "to": _pending.to})
		_pending = {}
	var on := game.player.on_ground
	if not on and _was_ground and game.player.last_takeoff == "updraft" and float(_w.me.vy) > Player.JUMP_SPEED:
		# A vent launches without a jump press. Discard any plan to walk
		# down onto the cab and solve a fresh flight using the actual lift.
		_walk = {}
		_target = {}
		_jump_tick = -1
		_flight = {"needs": "updraft", "to": "", "takeoff_tick": _ticks, "height": _w.me.y}
	if on and not _was_ground:
		_landed()
	_was_ground = on
	_last = st.duplicate()

func _landed() -> void:
	var key := _ground_key()
	if _flight.is_empty():
		return
	if bool(_flight.get("unplanned", false)):
		_flight = {}
		return
	var to := String(_flight.to)
	var got := key.get_slice("/", 0) == to.get_slice("/", 0)
	if got:
		_transfers += 1
		_note("landed", {"on": key, "to": to, "air": snappedf(float(_ticks - int(_flight.takeoff_tick)) / 120.0, 0.01)})
		_flight = {}
	else:
		_end_flight("landed on %s instead" % key)

func _end_flight(what: String) -> void:
	var e := {"from": _flight.get("from", ""), "to": _flight.get("to", ""), "needs": _flight.get("needs", ""),
		"window": _flight.get("window", {}), "takeoff_tick": _flight.get("takeoff_tick", -1), "happened": what}
	if _flight.has("gave_up"):
		e.gave_up = _flight.gave_up
	_note("missed", e)
	if _first_failed.is_empty():
		_first_failed = log.back()
	_flight = {}

func _ground_key() -> String:
	var car: Dictionary = _w.me.car
	if car.is_empty():
		var g := game.player.ground
		return "air" if g == null else String((g as Node).name)
	return "%s/%s" % [car.id, _spot_name(car, int(_w.me.spot))]

static func _spot_name(car: Dictionary, i: int) -> String:
	var list: Array = car.spots
	return String((list[i] as Dictionary).name) if i >= 0 and i < list.size() else "?"

# ---- on a roof ---------------------------------------------------------------------------

func _ground() -> Dictionary:
	var dmp := BotDump.ground(self)
	if not dmp.is_empty():
		return dmp
	var me := _w.me
	if not _kick.is_empty() and _ticks - _kick_tick > 6:
		_kick = {}            # landed: the kick (or the try) is over
	elif not _kick.is_empty():
		# Just taken off for a kick (the feet still read the roof): one press only, or
		# the next would spend the double jump.
		return {"dir": _kick.dir, "slide": false, "jump": false}
	var car: Dictionary = me.car
	var spot := int(me.spot)
	if spot < 0:
		spot = _nearest_spot(car, me.p)
	var reach: Array = (car.shapes.reach as Array)[spot]
	_walk = {}
	# On a dump below a terrace whose kick is coming: the Climb Kick (BotClimb).
	var climb := BotClimb.ground(self, car)
	if not climb.is_empty():
		return climb
	var out := {"dir": Vector2.ZERO, "slide": false, "jump": false}
	var duty := _beam_duty(car, spot, reach)
	if debug:
		_dbg += "duty=%s eta=%s " % [duty.mode, str(snappedf(float(duty.get("eta", -1)), 0.01))]
	var leave := _must_leave(car)
	if String(duty.mode) == "leave":
		leave = "nothing low enough under %s on this vehicle" % duty.beam.id
	if not leave.is_empty() and _duck_logged != "leave:" + leave.left(20):
		_duck_logged = "leave:" + leave.left(20)
		_note("duck", {"mode": "leave", "why": leave, "on": _ground_key()})
	elif ["stand", "go", "slide"].has(String(duty.mode)) and _duck_logged != String(duty.mode) + String(duty.beam.id):
		_duck_logged = String(duty.mode) + String(duty.beam.id)
		_note("duck", {"mode": duty.mode, "beam": duty.beam.id, "eta": snappedf(float(duty.eta), 0.01), "on": _ground_key(),
			"feet": snappedf(float(me.y) - float(duty.beam.road_y), 0.01), "limit": snappedf(_w.feet_limit(duty.beam, false) - float(duty.beam.road_y), 0.01)})

	if LevelAbove.bot_hop(_w, car): _lip_hop_tick = _ticks - LIP_HOP_TICKS + LevelAbove.HOP_QUIET_TICKS; _note("hop", {"on": _ground_key()}); return {"dir": Vector2.ZERO, "slide": false, "jump": true}       # straight up over a laser, no input in the air (hazards/above.gd)

	# Riding a truck over a kicker's gap that makes the far side (2-5's bridge):
	# from the foot of the kicker until it is down, stand over its middle. A
	# truck in the air pitches, and its ends are no place to be.
	if leave.is_empty() and _w.in_flight(car):
		_target = {}
		_jump_tick = -1
		out.dir = _run_to(car, _clamp_in(car.spots[spot], Vector2(float(car.s), float(car.d)), EDGE))
		return out
	var leap := _gate_leap(car, reach)
	if not leap.is_empty():
		return leap
	# A target chosen before landing that is now walkable (often the top landed on) is no target.
	if not _target.is_empty() and String(_target.id) == String(car.id) and reach.has(int(_target.spot)):
		_target = {}
		_jump_tick = -1
	if bool(car.get("flying", false)) and leave == "":
		# Up a kicker and over its gap: ride it out where it stands (nothing
		# beside it moves the way the road does until the landing). Playing for
		# coins, a jump straight up at the lip takes the truck's climb into the
		# coins over the gap and comes down on the same truck (_air steers nothing).
		_target = {}
		_jump_tick = -1
		var lip := _lip_hop(car)
		if lip != "":
			out.jump = true
			_lip_hops[lip] = true
			_lip_hop_tick = _ticks
			_pending = {"from": _ground_key(), "to": _ground_key(), "needs": "jump", "press_tick": _ticks,
				"window": {"lip": lip}, "aim_off": Vector2.INF}
			_note("lip_jump", {"kicker": lip, "on": _ground_key(), "vy": snappedf(float(car.vy), 0.01)})
		return out
	if _target.is_empty() or _ticks % EVAL_EVERY == 0 or _target_bad > 0:
		_choose(car, reach, leave)
	var goal: Vector2 = _front_goal(car, reach)
	goal = LevelAbove.bot_goal(_w, car, reach, goal)       # onto a top a laser coming over this vehicle can be hopped from (hazards/above.gd)
	goal = BotCross.ride_goal(self, car, goal)       # on a cross roof or held at a crossing: wait with a run-up (bot_cross.gd)
	if coins or pickups:
		# Playing for coins: stand under the next one this roof brings. One
		# that is not taken in COIN_TRY ticks of trying is left alone.
		var cg := _w.coin_goal(car, reach)
		if not cg.is_empty():
			if String(_coin_try.get("id", "")) != String(cg.id):
				_coin_try = {"id": cg.id, "tick": _ticks}
			elif float(cg.far) < 100.0 and _ticks - int(_coin_try.tick) > COIN_TRY:
				_w.coin_skip[String(cg.id)] = true
			var coin_at := _clamp_in(car.spots[int(cg.spot)], cg.q, EDGE)
			if LevelHold.active(_w.run.plan):
				# Line up with the trail on the run. Braking for a missed
				# pickup can cost the only transfer off a timed roof.
				if coin_at.x >= (me.p as Vector2).x:
					goal.y = coin_at.y
			else:
				goal = coin_at
	if ["stand", "go", "slide"].has(String(duty.mode)) and bool(duty.now):
		goal = duty.goal
	# Playing for coins: coins on a kick's arc beside a retaining panel are taken by
	# kicking off it (BotKick.teach), when nothing on this roof needs doing first (a
	# roof about to leave the road is no reason not to: the kick leaves it), or when
	# the coin comes before a beam it would duck (the Chimney goes up over the arm).
	if coins:
		var tk := BotKick.teach(game, me, _w.coins, car)
		var ducking := ["stand", "go", "slide"].has(String(duty.mode)) and bool(duty.now)
		if ducking and not tk.is_empty() \
				and float(tk.get("t_coin", float(tk.ahead) / maxf(float((car.vel as Vector2).x), 1.0))) >= float(duty.eta):
			tk = {}
		if not tk.is_empty():
			if bool(tk.jump):
				_kick = tk
				_kick_tick = _ticks
				_kicks_at = int(game.player.stats.wall_kicks)
				_target = {}
				_jump_tick = -1
				_note("kick_for", {"coin": tk.coin, "at": snappedf((me.p as Vector2).x, 0.1)})
			return {"dir": tk.dir, "slide": false, "jump": bool(tk.jump)}
	if not _target.is_empty():
		var ex := _exact(car, _target, leave != "")
		var min_slack := 0.0 if leave != "" else float(_p.min_slack)
		if bool(ex.ok) and float(ex.slack) >= min_slack:
			_target_bad = 0
			var later := _exact(car, _target, leave != "", 2)
			var room := _room(car, reach, me.p, me.h)
			var keep_running := bool(later.ok) and float(later.slack) > float(ex.slack) + 0.03 and room > (me.h as Vector2).length() * _w.dt * 4.0 + 0.35
			if not keep_running and _jump_tick < 0:
				var r: Array = _p.react
				_jump_tick = _ticks + rng.randi_range(int(r[0]), int(r[1]))
			if _jump_tick >= 0 and _ticks >= _jump_tick and _pending.is_empty():
				out.jump = true
				_jump_tick = -1
				_pending = {"from": _ground_key(), "to": "%s/%s" % [_target.id, _target.name], "needs": ex.needs,
					"press_tick": _ticks, "window": _window(ex, _target), "aim_off": ex.off}
				_nitro_due = String(ex.needs) == "nitro"
			out.dir = _steer_dir(ex.w, me.h)
			if (out.dir as Vector2) == Vector2.ZERO:
				out.dir = (ex.w as Vector2).normalized()
			_wait_logged = ""
			return out
		_jump_tick = -1
		if not bool(ex.ok):
			_target_bad += 1
		goal = _target.q if bool(_target.get("now", true)) else _target.wait_at
		if _target_bad > 60 and (me.h as Vector2).length() < 1.0:
			# Standing at the take-off point and the window never opens: try something else.
			_avoid[_tkey(_target)] = _ticks + 120
			_note("wait", {"why": "window did not open: %s" % ex.why, "to": "%s/%s" % [_target.id, _target.name], "est": _target.est})
			_target = {}
			_target_bad = 0
		elif _wait_logged != _tkey(_target) and _target_bad > 30:
			_wait_logged = _tkey(_target)
			_note("wait", {"why": ex.why if not bool(ex.ok) else "slack %.2f m under %.2f m" % [float(ex.slack), min_slack],
				"to": "%s/%s" % [_target.id, _target.name]})
		if ["stand", "go", "slide"].has(String(duty.mode)) and bool(duty.now):
			goal = duty.goal
	if String(duty.mode) == "slide" and bool(duty.now):
		out.dir = Vector2(1.0, 0.0)
		out.slide = float(duty.eta) <= 0.25 or _sliding
		return out
	out.dir = _run_to(car, _arm_hold(car, goal))
	var brake := _edge_brake(car, reach)
	if brake != Vector2.ZERO:
		out.dir = brake
	var target_spot := _spot_at(car, reach, goal)
	if target_spot >= 0 and target_spot != spot:
		_walk = {"id": car.id, "spot": target_spot}
	return out

## The leap through the finish gate from the front edge of `spot` (a top of
## something standing still), at the runner's top speed, on a finish at road
## level: {dist, air, y0, edge} when the jump carries through the gate's plane
## with GATE_REACH to spare, else {}. With the double jump when the profile has
## it. {} while a lift bridge is up: its gate is LevelLift.bot_gate's.
func _gate_reach(spot: Dictionary) -> Dictionary:
	if LevelLift.bot_raised(_w):
		return {}
	var gate := float(_w.run.finish_s)
	var edge := float(spot.a1) - EDGE
	var dist := gate - edge
	if dist <= 0.0 or dist > GATE_RANGE:
		return {}
	var y0 := BotJump.spot_height(spot, edge)
	var fall := y0 - _w.road.path.point(gate).y
	var use_double := bool(_p.double)
	var air := LevelReach.air_time_double(-fall) if use_double else LevelReach.air_time(-fall)
	if air <= 0.0 or float(_w.me.top) * air * GATE_REACH < dist:
		return {}
	return {"dist": dist, "air": air, "y0": y0, "edge": edge, "double": use_double}

## Where the gate is leapt through from the tops of `car` walkable from here
## (`reach`): {spot, edge, go (the speed the feet need at the edge), needs, td
## (seconds into the flight to press the double jump; below 0: at the top of
## the first), window}, or {} when not from here. The finish is a plane and
## crossing it at any height finishes (level rule 8), so this is one question
## for every finish: on the flat, from something standing still with nothing in
## the way (_gate_reach, _flight_blocked); with a lift bridge up, from the lead
## roof on the rising leaf, over the rest of the leaf and the roofs ahead
## (LevelLift.bot_gate).
func _gate_jump(car: Dictionary, reach: Array) -> Dictionary:
	if LevelLift.bot_raised(_w):
		return LevelLift.bot_gate(_w, car, reach, _p, EDGE)
	if absf((car.vel as Vector2).x) > STILL:
		return {}
	var spot := {}
	for k: int in reach:
		var sp: Dictionary = car.spots[k]
		if spot.is_empty() or float(sp.a1) > float(spot.a1):
			spot = sp
	var leap := _gate_reach(spot)
	if leap.is_empty():
		return {}
	var top := float(_w.me.top)
	var p0 := Vector2(float(leap.edge), clampf((_w.me.p as Vector2).y, float(spot.b0) + EDGE, float(spot.b1) - EDGE))
	var t := float(leap.dist) / top
	var est := {"delay": 0.0, "t_land": t, "vel": (car.vel as Vector2) + Vector2(top, 0.0), "p0": p0, "y0": float(leap.y0),
		"needs": "double jump" if bool(leap.double) and t > Player.JUMP_SPEED / BotJump.G_UP else "jump", "skip": _own(car)}
	if not _flight_blocked(est).is_empty():
		return {}
	return {"spot": spot, "edge": float(leap.edge), "go": float(leap.dist) / (float(leap.air) * GATE_REACH), "needs": est.needs, "td": -1.0,
		"window": {"gate": snappedf(float(leap.dist), 0.01), "air": snappedf(float(leap.air), 0.01)}}

## Standing where the finish gate can be leapt through (_gate_jump): run off
## the front edge and jump through it; the flight goes straight on and takes
## the double jump when the plan asks (_air). {} when this is not the place.
##
## The run-up is planned, not tried: the speed the runner will have at the
## edge running flat out from where it is must be the speed the leap needs.
## When the top is too short ahead for that (it has just landed near the front
## of a truck's deck), it runs back to where the run-up starts, braking to
## arrive there, never over the rear edge; and a top too short for any run-up
## that carries through the gate is not the place for the leap.
func _gate_leap(car: Dictionary, reach: Array) -> Dictionary:
	if not _pending.is_empty():
		return {}
	var leap := _gate_jump(car, reach)
	if leap.is_empty():
		return {}
	var me := _w.me
	var spot: Dictionary = leap.spot
	var edge := float(leap.edge)
	var go := float(leap.go)
	var top := float(me.top)
	var accel := Player.GROUND_ACCEL
	var back_x := maxf(edge - (top * top / (2.0 * accel) + 0.3), float(spot.a0) + EDGE)
	var can := minf(top, sqrt(2.0 * accel * maxf(edge - back_x - 0.1, 0.0)))
	if can < go:
		return {}
	_target = {}
	_jump_tick = -1
	var p0 := Vector2(edge, clampf((me.p as Vector2).y, float(spot.b0) + EDGE, float(spot.b1) - EDGE))
	var out := {"dir": Vector2(1.0, clampf((p0.y - (me.p as Vector2).y) * 0.5, -0.4, 0.4)), "slide": false, "jump": false}
	var ahead := edge - (me.p as Vector2).x
	var speed := (me.h as Vector2).x
	# Too fast to stop short of the edge (just landed near the front of the top):
	# turning back for a run-up only carries the feet over the edge, or off the
	# side, so the leap is taken at the edge with the speed there is.
	var committed := speed > 0.0 and speed * speed / (2.0 * maxf(accel, Player.STOP_DECEL)) >= ahead
	var at_edge := minf(top, sqrt(maxf(speed, 0.0) * maxf(speed, 0.0) + 2.0 * accel * maxf(ahead, 0.0)))
	if not committed and at_edge < maxf(go, can * 0.95) and (me.p as Vector2).x > back_x + 0.1:
		out.dir = _run_to(car, Vector2(back_x, p0.y))          # not at speed by the edge from here: back to the run-up's start
		return out
	if ahead <= speed * _w.dt * 2.0 + 0.05 and (speed >= go or committed):
		out.jump = true
		_pending = {"from": _ground_key(), "to": LevelRoutes.GATE, "leap": true, "needs": leap.needs, "td": float(leap.td), "press_tick": _ticks,
			"doubles": int(game.player.stats.get("double_jumps", 0)), "window": leap.window}
	return out

## Standing on something that is not a vehicle (spilled cargo, a prop): jump
## to the best spot reachable from here.
func _ground_other() -> Dictionary:
	var me := _w.me
	var best := {}
	for car: Dictionary in _near_cars():
		if car.wreck or car.leaving:
			continue
		for sp: Dictionary in car.spots:
			if bool(sp.get("hidden", false)):
				continue
			var sol := BotJump.solve(me.p, me.y, Player.JUMP_SPEED, me.frame, me.h, me.cap, sp, _p.margin, _p.pull, _w.dt)
			if bool(sol.ok) and (best.is_empty() or float(sol.slack) > float(best.sol.slack)):
				best = {"sol": sol, "car": car, "sp": sp}
	if best.is_empty():
		return {"dir": Vector2(1.0, 0.0), "slide": false, "jump": false}
	_pending = {"from": _ground_key(), "to": "%s/%s" % [best.car.id, best.sp.name], "needs": "jump", "press_tick": _ticks,
		"window": {"air": snappedf(float(best.sol.t), 0.01), "slack": snappedf(float(best.sol.slack), 0.01)}}
	return {"dir": (best.sol.w as Vector2).normalized(), "slide": false, "jump": true}

## Pick the transfer to prepare: the best target reachable from this vehicle,
## if it is better than staying.
func _choose(car: Dictionary, reach: Array, leave: String) -> void:
	var me := _w.me
	var best := {}
	var kept := {}
	# Standing on something that stands still, with no reason to leave it.
	var stopped := leave == "" and (car.vel as Vector2).length() < STILL
	# Whether the finish gate can be leapt through from here (_gate_reach).
	var leaps_here := false
	if stopped:
		for k: int in reach:
			leaps_here = leaps_here or not _gate_reach(car.spots[k]).is_empty()
	for c: Dictionary in _near_cars():
		if c.wreck or c.leaving or (bool(c.get("flying", false)) and c.id != car.id):
			continue
		if c.id != car.id and leave == "" and (bool(c.get("changing", false)) or bool(car.get("changing", false))):
			continue          # one of the two is changing speed: wait until both hold theirs
		for sp: Dictionary in c.spots:
			if (c.id == car.id and reach.has(int(sp.i))) or bool(sp.get("hidden", false)):
				continue
			var key := "%s/%d" % [c.id, int(sp.i)]
			if int(_avoid.get(key, -1)) > _ticks:
				continue
			var est := _estimate(car, reach, c, sp, leave != "")
			if dump_tick > 0 and absi(_ticks - dump_tick) <= 1:
				print("  cand %s ok=%s why=%s unsafe=%s value=%s s=%.1f d=%.1f" % [key, est.ok, est.get("why", ""),
					_unsafe(c, sp, est) if bool(est.ok) else "-", _value(c, sp, est) if bool(est.ok) else "-", c.s, c.d])
			if not bool(est.ok):
				continue
			if not _unsafe(c, sp, est).is_empty():
				continue
			est.value = _value(c, sp, est)
			if stopped and (c.vel as Vector2).length() < STILL:
				# Nothing here is going anywhere: the place further on is the
				# better one, whatever the jump costs (a queue is walked to
				# its front, a wall across the road is climbed).
				est.value = _front(c, sp)
				# ...and a place the gate can be leapt through from is better than one it
				# cannot (a truck across the road: its high deck, not its low tail).
				if not leaps_here and not _gate_reach(sp).is_empty():
					est.value = float(est.value) + GATE_RANGE
			if not _target.is_empty() and key == _tkey(_target):
				kept = est
			if best.is_empty() or float(est.value) > float(best.value):
				best = est
	var stay := -INF if leave != "" else _stay_value(car, reach)
	if dump_tick > 0 and absi(_ticks - dump_tick) <= 1:
		print("  stay=%s on %s s=%.1f leave=%s" % [stay, car.id, car.s, leave])
	if not kept.is_empty() and float(kept.value) >= float(best.value) - 1.5 and float(kept.value) > stay:
		best = kept
	if best.is_empty() or float(best.value) < stay + (STILL if stopped else float(_p.switch)):
		_target = {}
		_target_bad = 0
		return
	if _target.is_empty() or _tkey(_target) != "%s/%d" % [best.id, int(best.spot)]:
		_target_bad = 0
		_jump_tick = -1
	_target = best

func _tkey(t: Dictionary) -> String:
	return "%s/%d" % [t.id, int(t.spot)]

## Rough window for target spot `sp` from anywhere on the spots in `reach`:
## run to the best take-off point at top speed, then jump (or jump and use
## the double jump at the top).
func _estimate(car: Dictionary, reach: Array, c: Dictionary, sp: Dictionary, urgent: bool) -> Dictionary:
	var me := _w.me
	var top := float(me.top)
	var best := {"ok": false}
	var rel_v: Vector2 = (sp.vel as Vector2) - (car.vel as Vector2)
	var mid := Vector2((float(sp.a0) + float(sp.a1)) * 0.5, (float(sp.b0) + float(sp.b1)) * 0.5)
	var min_slack := 0.0 if urgent else float(_p.min_slack)
	for pass_i: int in reach.size() * 2:
		var i: int = reach[pass_i / 2]
		var standing := pass_i % 2 == 1
		var r: Dictionary = car.spots[i]
		if standing and float(sp.yc) < BotJump.spot_height(r, float(r.a1)) + CLIMB:
			continue
		var t_guess := 0.8
		for k in 2:
			var want := mid + rel_v * t_guess
			var q := _clamp_in(r, want, EDGE)
			var dist := (q - (me.p as Vector2)).length()
			var run_t := dist / top + (0.1 if dist > 0.05 else 0.0)
			var dir := want + rel_v * 0.0 - q
			if dir.length() < 0.05:
				dir = Vector2(1.0, 0.0)
			var speed := top if dist >= 0.6 else clampf(maxf((me.h as Vector2).length(), sqrt(2.0 * Player.GROUND_ACCEL * dist)), 0.0, top)
			if standing:
				speed = 0.0
				run_t += STOP_TIME
			var h := dir.normalized() * speed
			var y0 := BotJump.spot_height(r, q.x) + float(car.vy) * run_t
			var p0 := q + (car.vel as Vector2) * run_t
			# From a tilted top the climb of the run up it, and the top's own rise, go into the jump.
			var up0 := Player.JUMP_SPEED + (float(r.vy) + maxf(h.x * float(r.slope), 0.0) if bool(car.get("pitched", false)) else 0.0)
			var sol := BotJump.solve(p0, y0, up0, car.vel, h, maxf(h.length(), top), sp, _p.margin, _p.pull, run_t)
			var needs := "jump"
			if (not bool(sol.ok) or float(sol.slack) < min_slack) and bool(_p.double):
				var dj := _double_plan(p0, y0, car.vel, h, top, sp, run_t)
				if bool(dj.ok) and float(dj.slack) >= min_slack:
					sol = dj
					needs = "double jump"
			# The Nitro in place of the double jump, or to reach a top neither reaches.
			if (not bool(sol.ok) or float(sol.slack) < min_slack or needs == "double jump") and _has_nitro():
				var boost := _nitro_boost()
				var hn := h + Vector2(boost.x, boost.y)
				var nj := BotJump.solve(p0, y0, up0 + boost.z, car.vel, hn, maxf(hn.length(), top), sp, _p.margin, _p.pull, run_t)
				if bool(nj.ok) and float(nj.slack) >= min_slack + NITRO_SLACK:
					sol = nj
					needs = "nitro"
			if float(sol.t) > 0.0:
				t_guess = run_t + float(sol.t)
			if k == 1 and bool(sol.ok) and float(sol.slack) >= min_slack:
				var land := run_t + float(sol.t)
				if not bool(best.ok) or land < float(best.t_land) - 0.05 or (absf(land - float(best.t_land)) <= 0.05 and float(sol.slack) > float(best.slack)):
					# Waiting point: a short run-up behind the take-off point.
					var back := _clamp_in(r, q - dir.normalized() * 1.2, EDGE)
					var boosted := _nitro_boost() if needs == "nitro" else Vector3.ZERO
					var h_air := h + Vector2(boosted.x, boosted.y)
					best = {"ok": true, "id": c.id, "spot": int(sp.i), "name": sp.name, "q": q, "wait_at": back, "now": true,
						"t_land": land, "t_air": float(sol.t), "slack": float(sol.slack), "needs": needs, "aim": sol.aim,
						"p0": p0, "y0": y0, "up0": up0 + boosted.z, "vel": (car.vel as Vector2) + (h_air + (sol.w as Vector2)) * 0.5, "delay": run_t,
						"skip": _own(car) + ["%s/%d" % [c.id, int(sp.i)]],
						"est": {"run": snappedf(run_t, 0.01), "air": snappedf(float(sol.t), 0.01), "slack": snappedf(float(sol.slack), 0.01), "needs": needs}}
	return best

## A jump now, then the double jump at the top of it, steered toward the spot.
func _double_plan(p0: Vector2, y0: float, frame: Vector2, h: Vector2, top: float, sp: Dictionary, delay: float) -> Dictionary:
	var ta := Player.JUMP_SPEED / BotJump.G_UP
	var pa := p0 + (frame + h) * ta
	var ya := y0 + Player.JUMP_SPEED * Player.JUMP_SPEED / (2.0 * BotJump.G_UP)
	var sol := _double_from(pa, ya, frame, h, top, sp, delay + ta)
	sol.t = float(sol.t) + ta
	return sol

## The double jump pressed at once from this state, toward the spot.
func _double_from(p: Vector2, y: float, frame: Vector2, h: Vector2, top: float, sp: Dictionary, delay: float) -> Dictionary:
	var mid := Vector2((float(sp.a0) + float(sp.a1)) * 0.5, (float(sp.b0) + float(sp.b1)) * 0.5)
	var dir := mid + (sp.vel as Vector2) * (delay + 0.7) - p - frame * 0.7
	var sol := {}
	for i in 2:
		var h2 := BotJump.after_double(h, dir, top)
		sol = BotJump.solve(p, y, Player.DOUBLE_JUMP_SPEED - BotJump.G_UP * _w.dt * 0.5, frame, h2, maxf(h2.length(), top), sp,
			_p.margin, _p.pull, delay)
		sol.dir = dir.normalized()
		sol.h2 = h2
		if (sol.w as Vector2).length() > 0.5:
			dir = sol.w
	return sol

## The window for the target from exactly where the runner is, taking off on
## the next tick (or `later` ticks after that).
func _exact(car: Dictionary, target: Dictionary, urgent: bool, later := 0) -> Dictionary:
	var me := _w.me
	var c: Dictionary = _w.by_id.get(String(target.id), {})
	if c.is_empty() or int(target.spot) >= (c.spots as Array).size():
		return {"ok": false, "slack": -INF, "why": "target gone", "w": Vector2.ZERO, "needs": ""}
	var sp: Dictionary = c.spots[int(target.spot)]
	if bool(sp.get("hidden", false)):
		return {"ok": false, "slack": -INF, "why": "target is under a roof", "w": Vector2.ZERO, "needs": ""}
	var lead := _w.dt * float(1 + later)
	var p: Vector2 = (me.p as Vector2) + ((me.frame as Vector2) + (me.h as Vector2)) * lead
	var y := float(me.y)
	var up0 := Player.JUMP_SPEED + (maxf(float(me.vy), 0.0) if bool(car.get("pitched", false)) else 0.0)
	var sol := BotJump.solve(p, y, up0, me.frame, me.h, me.cap, sp, _p.margin, _p.pull, lead)
	sol.needs = "jump"
	var min_slack := 0.0 if urgent else float(_p.min_slack)
	if (not bool(sol.ok) or float(sol.slack) < min_slack) and bool(_p.double):
		var dj := _double_plan(p, y, me.frame, me.h, me.top, sp, lead)
		if bool(dj.ok) and (not bool(sol.ok) or float(dj.slack) > float(sol.slack)):
			sol = dj
			sol.needs = "double jump"
	var boost := Vector3.ZERO
	if _has_nitro() and String(target.get("needs", "")) == "nitro":
		# The jump this target was chosen for: with the Nitro's boost at the take-off.
		boost = _nitro_boost()
		var hn: Vector2 = (me.h as Vector2) + Vector2(boost.x, boost.y)
		var nj := BotJump.solve(p, y, up0 + boost.z, me.frame, hn, maxf(hn.length(), float(me.top)), sp, _p.margin, _p.pull, lead)
		if bool(nj.ok) and (not bool(sol.ok) or float(nj.slack) > float(sol.slack) or String(sol.needs) == "double jump"):
			sol = nj
			sol.needs = "nitro"
			up0 += boost.z
		else:
			boost = Vector3.ZERO
	if bool(sol.ok):
		var vel: Vector2 = (me.frame as Vector2) + ((me.h as Vector2) + Vector2(boost.x, boost.y) + (sol.w as Vector2)) * 0.5
		# leaf_up0: the jump as solved, with the climb a pitched top gives it, for the rising
		# leaf of a lift bridge (BotWorld.flight_blocked); the other checks keep the plain jump.
		var est := {"t_land": float(sol.t) + lead, "aim": sol.aim, "p0": p, "y0": y, "leaf_up0": up0, "vel": vel, "delay": lead, "needs": sol.needs,
			"skip": _own(car) + ["%s/%d" % [c.id, int(sp.i)]]}
		var why := _unsafe(c, sp, est)
		if not why.is_empty():
			sol.ok = false
			sol.why = why
	return sol

func _window(ex: Dictionary, target: Dictionary) -> Dictionary:
	var c: Dictionary = _w.by_id.get(String(target.id), {})
	var me := _w.me
	return {"air": snappedf(float(ex.t), 0.01), "slack": snappedf(float(ex.slack), 0.01), "needs": ex.needs,
		"aim": [snappedf((ex.aim as Vector2).x, 0.01), snappedf((ex.aim as Vector2).y, 0.01)],
		"rise": snappedf(float(ex.y) - float(me.y), 0.01),
		"rel_speed": snappedf(((c.get("vel", Vector2.ZERO) as Vector2) - (me.frame as Vector2)).x, 0.01) if not c.is_empty() else 0.0,
		"flow": game.player.flow, "top": snappedf(float(me.top), 0.01), "estimate": target.get("est", {})}

## What a flight from `car` need not be checked against: the vehicle taken off
## from (its own tops are left or climbed by the flight, which the landing
## solve already judges). A fixed platform is wide and flat: a flight that
## comes down before it has left it lands on it again, so it is checked.
static func _own(car: Dictionary) -> Array:
	return [] if bool(car.get("fixture", false)) else [String(car.id)]

## Why landing on `sp` at est.t_land would be a mistake ("" when it is fine):
## its vehicle leaves by an exit too soon, the flight passes under a live beam,
## or a beam reaches it with no low spot to get to in time.
func _unsafe(c: Dictionary, sp: Dictionary, est: Dictionary) -> String:
	var t_land := float(est.t_land)
	if c.has("cross") and BotCross.unsafe(self, c, sp, est) != "": return BotCross.unsafe(self, c, sp, est)       # no way off it before its line (bot_cross.gd)
	if LevelSideways.bot_unsafe(c, t_land) != "": return LevelSideways.bot_unsafe(c, t_land)       # its roof moves sideways at the landing (behaviours/sideways.gd)
	if float(c.exit_at) < INF:
		var t_exit := (float(c.exit_at) - float(_p.exit_margin) - (float(c.s) + float(c.half))) / maxf((c.vel as Vector2).x, 1.0)
		if t_exit < t_land + STAY_MIN:
			return "leaves by an exit"
	if float(c.doom_in) < t_land + STAY_MIN + LEAVE_PREP:
		return "the level wrecks it in %.1f s" % float(c.doom_in)
	# A fresh roof on Extreme lasts less than the usual 4.5 s reserve.
	# Keep the minimum landing time and use the remaining budget to leave.
	var reserve := minf(STAY_MIN + LEAVE_PREP, LevelHold.budget(_w.run.plan))
	var hold_risk := LevelHold.bot_unsafe(c, reserve)
	if hold_risk != "":
		return hold_risk

	for z: Array in c.get("kick_zones", []):
		var at := float(c.s) + (c.vel as Vector2).x * t_land
		if at >= float(z[0]) and at <= float(z[1]):
			return "it is up a kicker or flying off one when the runner lands"
	if bool(c.caution):
		return "its lane stops for a wreck ahead"
	var fire := _w.fire_risk(c, t_land, STAY_MIN)
	if not fire.is_empty():
		return fire
	if not ducks:
		return ""
	if est.has("p0"):
		var blocked := _flight_blocked(est)
		if not blocked.is_empty():
			return "the flight " + blocked
	if not bool(c.fixture):
		var roof := _w.roof_over(est.aim, BotJump.spot_height(sp, float(sp.sc)))
		if not roof.is_empty():
			return "the landing is under %s" % roof.id
	var reach: Array = (c.shapes.reach as Array)[int(sp.i)]
	var front := -INF
	var rear := INF
	for k: int in reach:
		front = maxf(front, float((c.spots[k] as Dictionary).a1))
		rear = minf(rear, float((c.spots[k] as Dictionary).a0))
	var speed := (c.vel as Vector2).x
	var aim_now := (est.aim as Vector2) - (c.vel as Vector2) * t_land
	for beam: Dictionary in _w.beams_over(float(c.d)):
		if bool(c.fixture) or float(sp.top) >= float(beam.top) - 0.3:
			continue        # the structure itself, or a top that is above it
		if LevelAbove.bot_hop_spot(c, reach, beam, float(sp.top)) != -2: continue       # a laser a jump clears, from there or another top of it (hazards/above.gd)
		var t_in := _w.eta(beam, front, c)
		var t_out := BotWorld.beam_exit(beam, rear, speed)
		if t_out < t_land - 0.05 or t_in > t_land + 6.0:
			continue
		if not _w.beam_live(beam, maxf(t_in, t_land)):
			continue
		var fine := false
		for k: int in reach:
			var spk: Dictionary = c.spots[k]
			var lp := _w.low_part(spk, beam, false)
			if lp == Vector2.INF:
				# Sliding under: a long enough top, and time after landing to start the slide.
				if bool(_p.slide) and _w.low_part(spk, beam, true) != Vector2.INF and float(spk.a1) - float(spk.a0) >= 4.5 \
						and k == int(sp.i) and _w.eta(beam, aim_now.x, c) - t_land >= 0.7:
					fine = true
					break
				continue
			var ga := clampf(aim_now.x, lp.x + 0.3, maxf(lp.y - 0.3, lp.x + 0.3))
			# Getting there: stopping the landing's run, the way back or on, and any step down.
			var run_speed := DOWN_SPEED if absf(float(spk.slope)) > 0.05 and k != int(sp.i) else maxf(float(_w.me.top), 1.0)
			var travel := absf(ga - aim_now.x) / run_speed + 0.25
			if k != int(sp.i):
				travel += 0.3 + sqrt(2.0 * maxf(BotJump.spot_height(sp, float(sp.sc)) - BotJump.spot_height(spk, ga), 0.0) / BotJump.G_DOWN)
			if t_land + travel <= _w.eta(beam, ga, c) - 0.1:
				fine = true
				break
		if not fine:
			return "no low spot in time for %s" % beam.id
	return ""

## What a planned flight (a jump, and the double jump at its top when it needs
## one) would run into on the way ("" when nothing).
func _flight_blocked(est: Dictionary) -> String:
	var delay := float(est.delay)
	var t := float(est.t_land) - delay
	var vel: Vector2 = est.vel
	var skip: Array = est.get("skip", [])
	# The speed the feet leave at: the jump, and from a tilted top the climb of the run-up too.
	var up := float(est.get("up0", Player.JUMP_SPEED))
	if String(est.get("needs", "jump")) != "double jump":
		var why := _w.flight_blocked(est.p0, float(est.y0), up, vel, t, delay, Player.HEIGHT, float(est.get("leaf_up0", up)))
		return why if not why.is_empty() else _w.flight_hits_cars(est.p0, float(est.y0), up, vel, t, delay, skip)
	var ta := Player.JUMP_SPEED / BotJump.G_UP
	var first := _w.flight_blocked(est.p0, float(est.y0), Player.JUMP_SPEED, vel, ta, delay)
	if first.is_empty():
		first = _w.flight_hits_cars(est.p0, float(est.y0), Player.JUMP_SPEED, vel, ta, delay, skip)
	if not first.is_empty():
		return first
	var pa: Vector2 = (est.p0 as Vector2) + vel * ta
	var ya := float(est.y0) + Player.JUMP_SPEED * Player.JUMP_SPEED / (2.0 * BotJump.G_UP)
	var second := _w.flight_blocked(pa, ya, Player.DOUBLE_JUMP_SPEED, vel, t - ta, delay + ta)
	return second if not second.is_empty() else _w.flight_hits_cars(pa, ya, Player.DOUBLE_JUMP_SPEED, vel, t - ta, delay + ta, skip)

## A chain of four coins used to outweigh 56 m of forward travel. When
## roofs expire, use coins to choose between comparable transfers, never to
## justify giving up a whole truck length or riding back to a stopped queue.
func _coin_value(count: int) -> float:
	var n := mini(count, COIN_MOST)
	if LevelHold.active(_w.run.plan):
		return float(_p.switch) * n / COIN_MOST
	return COIN_WORTH * n

func _value(c: Dictionary, sp: Dictionary, est: Dictionary) -> float:
	var reach: Array = (c.shapes.reach as Array)[int(sp.i)]
	var front := -INF
	for k: int in reach:
		front = maxf(front, float((c.spots[k] as Dictionary).a1))
	var v := front + _travel(c) - float(_p.land_cost) * float(est.t_land)
	if String(est.needs) == "double jump":
		v -= float(_p.double_cost)
	v += minf(float(est.slack), 2.0) * float(_p.slack_weight)
	v += BotClimb.bonus(self, c, est)        # a climbing dump with its kick coming (level_climb.gd)
	v += BotDump.bonus(self, c, sp)
	if String(est.needs) == "nitro":
		v -= float(_p.double_cost)
	if coins or pickups:
		v += _coin_value(_w.coins_for(c, reach, float(_p.horizon), float(sp.a0)) + _w.coins_on_way(sp))
	# On a timed roof a climb can open the only jump out (Spill's
	# empty flatbed to the tanker). Judge that step on its own merits:
	# a seed preference can otherwise tip it below the switch threshold.
	if c.has("hold_left") and c.id == _w.me.car.get("id", "") and float(sp.yc) >= float(_w.me.y) + CLIMB:
		return v
	return v + _noise("%s/%d" % [c.id, int(sp.i)])

## The forward-most point of the tops walkable from a spot.
func _front(c: Dictionary, sp: Dictionary) -> float:
	var front := -INF
	for k: int in (c.shapes.reach as Array)[int(sp.i)]:
		front = maxf(front, float((c.spots[k] as Dictionary).a1))
	return front

func _stay_value(car: Dictionary, reach: Array) -> float:
	if car.has("cross"): return BotCross.stay_value(self, car, reach)       # a cross roof: the ride across (bot_cross.gd)
	var front := -INF
	for k: int in reach:
		front = maxf(front, float((car.spots[k] as Dictionary).a1))
	var v := front + _travel(car)
	v += BotDump.stay_bonus(self, car)
	if coins or pickups:
		v += _coin_value(_w.coins_for(car, reach, float(_p.horizon), (_w.me.p as Vector2).x))
	return v

## How far a vehicle goes on within the profile's horizon: at its speed now,
## but no further than the place the plan parks it at, and never past the
## vehicle ahead of it in its lane (a queue that is stopping, or has stopped,
## is worth where it ends up, not where its speed points).
func _travel(c: Dictionary) -> float:
	if _go_tick != _ticks:
		_go_tick = _ticks
		_go.clear()
		var order: Array = _w.cars.duplicate()
		order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) > float(b.s))
		var lead := {}
		for o: Dictionary in order:
			if bool(o.get("fixture", false)):
				_go[o.id] = 0.0      # a fixed place to stand: traffic drives under it, it leads no lane
				continue
			var speed := maxf((o.vel as Vector2).x, 0.0)
			var go := speed * float(_p.horizon)
			if bool(o.wreck):
				go = minf(go, speed * speed / (2.0 * WRECK_BRAKE))
			var front := float(o.s) + float(o.half)
			if float(o.stops_at) < INF:
				go = minf(go, maxf(float(o.stops_at) - front, 0.0))
			var lane := "%s|%d" % [o.up, roundi(float(o.d) / TRAVEL_LANE)]
			if lead.has(lane):
				var a: Dictionary = lead[lane]
				go = minf(go, float(_go[a.id]) + maxf(float(a.s) - float(a.half) - front, 0.0))
			_go[o.id] = go
			lead[lane] = o
	return float(_go.get(c.id, maxf((c.vel as Vector2).x, 0.0) * float(_p.horizon)))

## A small fixed preference per target for this seed, so near-equal targets
## are chosen differently by different seeds.
func _noise(key: String) -> float:
	return float(("%d|%s" % [_seed, key]).hash() % 1001) / 1000.0 * 0.8 - 0.4

## Why this vehicle must be left soon ("" when it need not).
func _must_leave(car: Dictionary) -> String:
	if car.has("cross"): return BotCross.must_leave(self, car)       # a cross roof: its marked line (bot_cross.gd)
	if bool(car.wreck):
		return "the vehicle is a wreck"
	if bool(car.leaving):
		return "the vehicle is leaving the road"
	if float(car.exit_at) < INF:
		var t := (float(car.exit_at) - float(_p.exit_margin) - (float(car.s) + float(car.half))) / maxf((car.vel as Vector2).x, 1.0)
		if t < LEAVE_PREP:
			return "it moves out to its exit at %.0f m" % float(car.exit_at)
	if float(car.doom_in) < LEAVE_PREP + 1.0:
		return "the level wrecks it in %.1f s" % float(car.doom_in)
	# With short holds, start looking for a way off shortly before the
	# departure signal. Committing earlier skips approaching merge traffic.
	var prep := LEAVE_PREP + 1.0
	if _w.run.difficulty == LevelCatalog.EXTREME:
		prep = LevelHold.budget(_w.run.plan) - LEAVE_PREP
	var warning := LevelHold.bot_must_leave(car, prep)
	if not warning.is_empty():
		return warning
	if bool(car.caution):
		return "its lane stops for a wreck ahead"
	if float(car.get("short_at", INF)) < INF and not bool(car.get("flying", false)) \
			and (float(car.short_at) - float(car.s) - float(car.half)) / maxf((car.vel as Vector2).x, 1.0) < LEAVE_PREP + 2.0:
		return "it falls short of the gap at %.0f m" % float(car.short_at)
	if BotDump.holds(self, car):
		return ""          # kept for a dump move: its kick is coming, or it is the Stamp's truck
	var wall := _w.wall_ahead(car)
	if not wall.is_empty() and (float(wall.s) - float(car.s) - float(car.half)) / maxf((car.vel as Vector2).x, 1.0) < LEAVE_PREP + 1.5:
		return "its lane ends at %s (%.0f m)" % [wall.id, float(wall.s)]
	var under := int(_w.me.spot)
	if String(_w.me.car.get("id", "")) == String(car.id) and under >= 0 and under < (car.spots as Array).size() \
			and bool((car.spots[under] as Dictionary).get("hidden", false)):
		return "the bed underfoot is about to move"
	return _w.fire_risk(car, 0.0, LEAVE_PREP)

## What a beam coming over this vehicle asks of the runner: stand where they
## are (low enough), go to a low spot on this vehicle, slide, or leave.
## `now` says it is time to do it (the beam is about as far off as the move takes).
func _beam_duty(car: Dictionary, spot: int, reach: Array) -> Dictionary:
	var none := {"mode": "none", "now": false}
	if not ducks:
		return none
	var me := _w.me
	var speed := (car.vel as Vector2).x
	for beam: Dictionary in _w.beams_over((me.p as Vector2).y):
		if bool(car.fixture) or float(me.y) >= float(beam.top) - 0.3:
			continue        # standing on the structure, or above it
		if LevelAbove.bot_hop_spot(car, reach, beam, float(me.y)) != -2: continue       # a laser a jump clears, from here or another top of this vehicle (hazards/above.gd)
		var eta := _w.eta(beam, (me.p as Vector2).x, car)
		if eta < -0.3 or eta > 4.0 or not _w.beam_live(beam, maxf(eta, 0.0)):
			continue
		var cur: Dictionary = car.spots[spot]
		var part := _w.low_part(cur, beam, false)
		if part != Vector2.INF and (me.p as Vector2).x >= part.x - 0.05 and (me.p as Vector2).x <= part.y + 0.05:
			var g := Vector2(clampf((me.p as Vector2).x, part.x + 0.2, maxf(part.y - 0.2, part.x + 0.2)), (me.p as Vector2).y)
			return {"mode": "stand", "beam": beam, "eta": eta, "goal": _clamp_in(cur, g, EDGE), "now": eta <= HOLD_LOW}
		var best := {}
		for i: int in reach:
			var sp: Dictionary = car.spots[i]
			var lp := _w.low_part(sp, beam, false)
			if lp == Vector2.INF:
				continue
			var a := clampf((me.p as Vector2).x, lp.x + 0.35, maxf(lp.y - 0.35, lp.x + 0.35))
			var goal := _clamp_in(sp, Vector2(a, (me.p as Vector2).y), EDGE)
			goal.x = a
			var speed_there := DOWN_SPEED if absf(float(sp.slope)) > 0.05 and i != spot else float(me.top)
			var travel := (goal - (me.p as Vector2)).length() / speed_there + 0.2
			var arrive := _w.eta(beam, goal.x, car)
			if travel <= arrive - 0.1 and (best.is_empty() or travel < float(best.travel)):
				best = {"mode": "go", "beam": beam, "eta": eta, "goal": goal, "travel": travel, "now": arrive <= travel + HOLD_LOW}
		if not best.is_empty():
			return best
		var slide := _w.low_part(cur, beam, true)
		if bool(_p.slide) and slide != Vector2.INF and (me.h as Vector2).length() >= 6.5:
			return {"mode": "slide", "beam": beam, "eta": eta, "goal": me.p, "now": eta <= 0.6}
		if eta <= LEAVE_PREP:
			return {"mode": "leave", "beam": beam, "eta": eta, "now": true}
	return none

# ---- in the air ------------------------------------------------------------------------------

func _air() -> Dictionary:
	BotClimb.air(self)       # after a climb kick: a landing on the road above
	var dmp := BotDump.air(self)
	if not dmp.is_empty():
		return dmp
	var me := _w.me
	var out := {"dir": Vector2.ZERO, "slide": false, "jump": false}
	# Lifted off a truck flying a kicker's gap (it pitches under the feet): no
	# input, the runner falls back onto it faster than it falls.
	if bool(_flight.get("unplanned", false)) and _w.by_id.has(String(_flight.get("from", "")).get_slice("/", 0)) \
			and _w.in_flight(_w.by_id[String(_flight.from).get_slice("/", 0)]):
		return out
	if bool(_flight.get("leap", false)):
		# Through the finish gate in the air: straight on, and the double jump when the
		# leap asked for it: at its planned moment (td), else at the top of the first.
		out.dir = Vector2(1.0, 0.0)
		var td := float(_flight.get("td", -1.0))
		var due := float(_ticks - int(_flight.takeoff_tick)) * _w.dt >= td if td >= 0.0 else float(me.vy) <= 0.2
		out.jump = String(_flight.needs) == "double jump" and due \
			and int(game.player.stats.get("double_jumps", 0)) == int(_flight.get("doubles", 0))
		return out
	if _lip_hop_tick >= 0 and _ticks - _lip_hop_tick < LIP_HOP_TICKS:
		return out             # a lip jump: no input, so the feet stay over the truck that flies on under them
	# A deliberate kick under way: into the face, jump on the touch; then on to the
	# opposite face while coins lead on (the Chimney), else land as usual.
	if not _kick.is_empty():
		if int(game.player.stats.wall_kicks) > _kicks_at:
			_note("wall_kick", {"at": snappedf((me.p as Vector2).x, 0.1), "side": snappedf((me.p as Vector2).y, 0.01), "y": snappedf(float(me.y), 0.01), "for": _kick.get("coin", "")})
			_kick = BotKick.next_kick(game, me, _w.coins, _kick)
			_kicks_at = int(game.player.stats.wall_kicks)
		if not _kick.is_empty():
			var kc := BotKick.chase(game, me, _w.coins, _kick)
			if not kc.is_empty():
				# Across at full speed, keeping the along speed it has in its air frame; on
				# the touch, along the road (held into the face the press would be a climb).
				kc.dir = Vector2.ZERO if BotKick.crossing(me, _kick) else _steer_dir(Vector2((me.h as Vector2).x, -float(_kick.side) * float(me.top)), me.h)
				if bool(kc.jump):
					kc.dir = Vector2(1.0, 0.0)
				return kc
			_kick = {}
			if not _flight.is_empty():
				_flight.to = ""       # the kicks are over: the best landing ahead now, not the roof left
	# The landing being flown to: the transfer's target, or the lower spot walked down to.
	var want := {}
	if not _flight.is_empty() and String(_flight.get("to", "")) != "":
		want = {"key": String(_flight.to), "off": _flight.get("aim_off", Vector2.INF)}
	elif not _walk.is_empty():
		var wc: Dictionary = _w.by_id.get(String(_walk.id), {})
		if not wc.is_empty():
			want = {"key": "%s/%s" % [_walk.id, _spot_name(wc, int(_walk.spot))], "off": Vector2.INF}
	if not want.is_empty():
		var hit := _air_solve(String(want.key), want.off)
		if debug and not hit.is_empty():
			var wc2: Dictionary = _w.by_id.get(String(want.key).get_slice("/", 0), {})
			for sp2: Dictionary in wc2.get("spots", []):
				if String(sp2.name) == String(want.key).get_slice("/", 1):
					_dbg += "[spot a=%.2f..%.2f b=%.2f..%.2f yc=%.2f sl=%.2f why=%s t=%.2f] " % [sp2.a0, sp2.a1, sp2.b0, sp2.b1, sp2.yc, sp2.slope, hit.why, hit.t]
		if bool(hit.get("ok", false)) and BotCross.still_good(self, String(want.key), hit):       # a cross landing that still has a way off (bot_cross.gd)
			if not _flight.is_empty():
				_flight.aim_off = hit.off
			out.dir = _steer_dir(hit.w, me.h)
			if debug:
				_dbg += "air->%s t=%.2f aim=(%.2f,%.2f) w=(%.2f,%.2f) sl=%.2f" % [want.key, hit.t, hit.aim.x, hit.aim.y, hit.w.x, hit.w.y, hit.slack]
			return out
		var dj := _air_double(String(want.key)) if _ground_below() > 0.25 else {}
		if not dj.is_empty() and BotCross.still_good(self, String(want.key), dj.sol):       # as above, with the double jump (bot_cross.gd)
			if String(dj.mode) == "press":
				out.jump = true
				out.dir = dj.sol.dir
				if not _flight.is_empty():
					_flight.aim_off = dj.sol.off
					_flight.double_window = {"air": snappedf(float(dj.sol.t), 0.01), "slack": snappedf(float(dj.sol.slack), 0.01)}
			else:
				out.dir = _steer_dir((dj.sol.dir as Vector2) * float(me.top), me.h)
			if debug:
				_dbg = "air-dj(%s)->%s t=%.2f sl=%.2f" % [dj.mode, want.key, dj.sol.t, dj.sol.slack]
			return out
	# Another landing, then: the best reachable one.
	var best := {}
	var worst := {}
	var soon := _ground_below()
	for c: Dictionary in _near_cars():
		if c.get("below_edge", false):
			continue
		for sp: Dictionary in c.spots:
			if bool(sp.get("hidden", false)):
				continue
			var sol := BotJump.solve(me.p, me.y, me.vy, me.frame, me.h, me.cap, sp, _p.margin * 0.6, _p.pull * 0.5)
			var key := "%s/%s" % [c.id, sp.name]
			if float(sol.t) > 0.0 and float(sol.slack) > -0.6:
				soon = minf(soon, float(sol.t))
			if bool(sol.ok):
				var est := {"t_land": float(sol.t), "aim": sol.aim, "needs": "jump", "slack": float(sol.slack)}
				var value := -1000.0 + float(sol.slack)
				var high := false
				if not bool(c.wreck) and not bool(c.leaving) and _unsafe(c, sp, est).is_empty():
					value = _value(c, sp, est)
					# Prefer a safe high landing while the vent gives us the
					# reach. The launch truck can have more speed but no way on.
					high = _flight.get("needs", "") == "updraft" and float(sp.top) > float(_flight.height) + 1.0
				if best.is_empty() or (high and not best.high) or (high == best.high and value > float(best.value)):
					best = {"value": value, "sol": sol, "key": key, "high": high}
			elif float(sol.t) > 0.0 and (worst.is_empty() or float(sol.slack) > float(worst.sol.slack)):
				worst = {"sol": sol, "key": key}
	if not best.is_empty():
		if _flight.get("needs", "") == "updraft" and _flight.to == "":
			_flight.to = best.key
			_note("updraft", {"to": best.key, "vy": me.vy, "height": me.y})
		elif not _flight.is_empty() and String(_flight.get("to", "")) != String(best.key):
			_note("retarget", {"from_target": _flight.get("to", ""), "to": best.key, "why": "no longer reachable"})
			if not _flight.has("gave_up"):
				_flight.gave_up = _flight.get("to", "")
			_flight.to = best.key
		if not _flight.is_empty():
			_flight.aim_off = best.sol.off
		out.dir = _steer_dir(best.sol.w, me.h)
		return out
	# Nothing reachable: a retaining panel beside us is a wall to kick off (BotKick, the Wall Save).
	if float(me.vy) < 1.0:
		var kick := BotKick.rescue(game, me)
		if not kick.is_empty():
			if bool(kick.jump):
				_note("wall_kick", {"at": snappedf((me.p as Vector2).x, 0.1)})
			return kick
	# Nothing reachable as things are: the double jump (not when about to land anyway).
	# Off a top without a jump (a ramp's crest, a step): the top under the feet
	# catches them; a double jump would only throw them up.
	var planned := not _flight.is_empty() and String(_flight.get("to", "")) != ""
	if game.player.double_jump_available() and soon > (0.15 if planned else 0.5):
		var dbest := {}
		var p1: Vector2 = (me.p as Vector2) + ((me.frame as Vector2) + (me.h as Vector2)) * _w.dt
		var y1 := float(me.y) + float(me.vy) * _w.dt
		for c: Dictionary in _near_cars():
			if bool(c.wreck) or bool(c.leaving):
				continue
			for sp: Dictionary in c.spots:
				if bool(sp.get("hidden", false)):
					continue
				var dj := _double_from(p1, y1, me.frame, me.h, me.top, sp, _w.dt)
				if not bool(dj.ok) or not _double_clear(p1, y1, dj, "%s/%s" % [c.id, sp.name]):
					continue
				var est := {"t_land": float(dj.t), "aim": dj.aim, "needs": "double jump", "slack": float(dj.slack)}
				if not _unsafe(c, sp, est).is_empty():
					continue
				var value := _value(c, sp, est)
				if dbest.is_empty() or value > float(dbest.value):
					dbest = {"value": value, "sol": dj, "key": "%s/%s" % [c.id, sp.name], "sp": sp}
		if not dbest.is_empty():
			# Press at the last good moment: a later double jump flies further.
			var p2 := p1 + ((me.frame as Vector2) + (me.h as Vector2)) * _w.dt
			var vy2 := float(me.vy) - (BotJump.G_UP if float(me.vy) > 0.0 else BotJump.G_DOWN) * _w.dt
			var y2 := y1 + vy2 * _w.dt
			var next := _double_from(p2, y2, me.frame, me.h, me.top, dbest.sp, _w.dt * 2.0)
			var wait := bool(next.ok) and float(next.slack) >= float(dbest.sol.slack) and float(me.vy) > -8.0 \
				and _double_clear(p2, y2, next, String(dbest.key))
			if not wait:
				out.jump = true
				out.dir = dbest.sol.dir
				if not _flight.is_empty():
					if String(_flight.get("to", "")) != String(dbest.key) and not _flight.has("gave_up"):
						_flight.gave_up = _flight.get("to", "")
					_flight.to = dbest.key
					_flight.aim_off = dbest.sol.off
					_flight.double_window = {"air": snappedf(float(dbest.sol.t), 0.01), "slack": snappedf(float(dbest.sol.slack), 0.01)}
				return out
			out.dir = _steer_dir(dbest.sol.w, me.h)
			return out
		var ahead: Vector2 = (me.frame as Vector2) + (me.h as Vector2)
		if not worst.is_empty() and float(me.vy) < -2.0 \
				and _w.flight_blocked(me.p, me.y, Player.DOUBLE_JUMP_SPEED, ahead, 1.0).is_empty():
			# Last resort: the extra air time is the only chance left.
			out.jump = true
			out.dir = (worst.sol.w as Vector2).normalized()
			return out
	if not worst.is_empty():
		out.dir = _steer_dir(worst.sol.w, me.h)
	return out

## The double jump toward spot `key`: "press" it now (a later press would not
## do better), or "wait" for a better moment (at the latest the top of the
## jump). {} when the double jump cannot reach it either.
func _air_double(key: String) -> Dictionary:
	var me := _w.me
	if not game.player.double_jump_available():
		return {}
	var c: Dictionary = _w.by_id.get(key.get_slice("/", 0), {})
	if c.is_empty():
		return {}
	for sp: Dictionary in c.spots:
		if String(sp.name) != key.get_slice("/", 1):
			continue
		var p1: Vector2 = (me.p as Vector2) + ((me.frame as Vector2) + (me.h as Vector2)) * _w.dt
		var y1 := float(me.y) + float(me.vy) * _w.dt
		var now := _double_from(p1, y1, me.frame, me.h, me.top, sp, _w.dt)
		if bool(now.ok) and not _double_clear(p1, y1, now, key):
			now.ok = false
		var vy2 := float(me.vy) - (BotJump.G_UP if float(me.vy) > 0.0 else BotJump.G_DOWN) * _w.dt
		var p2 := p1 + ((me.frame as Vector2) + (me.h as Vector2)) * _w.dt
		var y2 := y1 + vy2 * _w.dt
		var next := _double_from(p2, y2, me.frame, me.h, me.top, sp, _w.dt * 2.0)
		# Waiting is no better when the later press no longer clears what lies between.
		if bool(next.ok) and not _double_clear(p2, y2, next, key):
			next.ok = false
		if bool(now.ok):
			var wait := bool(next.ok) and float(next.slack) >= float(now.slack) - 0.02 and float(me.vy) > -6.0
			return {"mode": "wait" if wait else "press", "sol": now if not wait else next}
		if float(me.vy) > 0.0:
			var ta := float(me.vy) / BotJump.G_UP
			var pa: Vector2 = (me.p as Vector2) + ((me.frame as Vector2) + (me.h as Vector2)) * ta
			var ya := float(me.y) + float(me.vy) * float(me.vy) / (2.0 * BotJump.G_UP)
			var apex := _double_from(pa, ya, me.frame, (me.h as Vector2).normalized() * maxf((me.h as Vector2).length(), float(me.top)), me.top, sp, ta)
			if not bool(apex.ok):
				# As the take-off was planned (_double_plan): the speed the feet
				# have now, turned toward the spot by the double jump.
				apex = _double_from(pa, ya, me.frame, me.h, me.top, sp, ta)
			if bool(apex.ok):
				apex.t = float(apex.t) + ta
				return {"mode": "wait", "sol": apex}
		return {}
	return {}

## Seconds until the feet come down on whatever top is under them now (the
## spot's footprint moved along as they fall), INF when nothing is under them.
func _ground_below() -> float:
	var me := _w.me
	var p: Vector2 = me.p
	var best := INF
	for c: Dictionary in _near_cars():
		for sp: Dictionary in c.spots:
			var rel: Vector2 = (me.frame as Vector2) + (me.h as Vector2) - (sp.vel as Vector2)
			for k in 8:
				var u := 0.07 * float(k)
				var q := p + rel * u
				if q.x < float(sp.a0) - 0.1 or q.x > float(sp.a1) + 0.1 or q.y < float(sp.b0) - 0.1 or q.y > float(sp.b1) + 0.1:
					continue
				var top := BotJump.spot_height(sp, q.x)
				var falling := float(me.vy) - (BotJump.G_UP if float(me.vy) > 0.0 else BotJump.G_DOWN) * u < 0.0
				if falling and BotJump.height_at(float(me.y), float(me.vy), u) <= top + 0.05 and float(me.y) >= top - 0.3:
					best = minf(best, u)
					break
	return best

## Whether a double jump pressed now (solution `sol` from _double_from) toward
## spot `key` flies clear of beams and boxes, and over the fixed tops it does
## not land on (a wall across the road) by BotWorld.OVER_FIXED.
func _double_clear(p: Vector2, y: float, sol: Dictionary, key: String) -> bool:
	var vel: Vector2 = (_w.me.frame as Vector2) + ((sol.h2 as Vector2) + (sol.w as Vector2)) * 0.5
	if not _w.flight_blocked(p, y, Player.DOUBLE_JUMP_SPEED, vel, float(sol.t), _w.dt).is_empty():
		return false
	return _w.flight_over_fixed(p, y, Player.DOUBLE_JUMP_SPEED, vel, float(sol.t), _w.dt, [key, String(_flight.get("from", ""))]).is_empty()

## The landing on spot `key` ("car id/spot name") from where the runner is:
## first with the aim kept (`off`), then with any point of the spot.
func _air_solve(key: String, off: Variant) -> Dictionary:
	var me := _w.me
	var c: Dictionary = _w.by_id.get(key.get_slice("/", 0), {})
	if c.is_empty():
		return {}
	for sp: Dictionary in c.spots:
		if String(sp.name) != key.get_slice("/", 1):
			continue
		var fixed: Vector2 = off if off is Vector2 else Vector2.INF
		if fixed.is_finite():
			var sol := BotJump.solve(me.p, me.y, me.vy, me.frame, me.h, me.cap, sp, _p.margin * 0.6, 0.0, 0.0, fixed)
			if bool(sol.ok):
				return sol
		var free := BotJump.solve(me.p, me.y, me.vy, me.frame, me.h, me.cap, sp, _p.margin * 0.5, _p.pull * 0.5)
		if bool(free.ok):
			return free
		return free
	return {}

# ---- moving ------------------------------------------------------------------------------------

## Direction keys that bring the velocity relative to the frame from `h`
## toward `w` (none when close enough).
static func _steer_dir(w: Vector2, h: Vector2) -> Vector2:
	var e := w - h
	return e.normalized() if e.length() > 0.15 else Vector2.ZERO

## Run on the vehicle toward `goal` (road coordinates, now), braking to arrive.
func _run_to(_car: Dictionary, goal: Vector2) -> Vector2:
	var me := _w.me
	var h: Vector2 = me.h
	var top := float(me.top)
	var to := goal - (me.p as Vector2)
	var dist := to.length()
	# Down a ramp or step: slowly, or the run carries the feet off the crest
	# and over the lower part.
	for sp: Dictionary in _car.spots:
		if goal.x >= float(sp.a0) and goal.x <= float(sp.a1) and goal.y >= float(sp.b0) and goal.y <= float(sp.b1) \
				and absf(float(sp.slope)) > 0.05 and BotJump.spot_height(sp, goal.x) < float(me.y) - 0.5:
			top = minf(top, DOWN_SPEED)
	if dist < 0.08 and h.length() < 0.6:
		return Vector2.ZERO
	var want := to.normalized() * minf(top, sqrt(2.0 * 45.0 * maxf(dist - 0.05, 0.0))) if dist > 0.05 else Vector2.ZERO
	var dt := _w.dt
	# One step ahead: holding a direction pulls the velocity toward top speed
	# that way at 80 m/s²; no key brakes it toward rest at 60 m/s².
	var coast := h.move_toward(Vector2.ZERO, Player.STOP_DECEL * dt)
	var e := want - h
	if e.length() < 0.01:
		return want.normalized() if want.length() > 0.1 else Vector2.ZERO
	var en := e.normalized()
	var he := h.dot(en)
	var disc := he * he - h.length_squared() + top * top
	var u := en
	if disc >= 0.0:
		u = (h + en * (-he + sqrt(disc))) / top
	var push := h.move_toward(u * top, Player.GROUND_ACCEL * dt)
	return u.normalized() if (push - want).length() < (coast - want).length() else Vector2.ZERO

## Against the run when braking now is the only way to stay on: the point
## where the feet would stop (braking at the ground rate) is off the walkable
## tops though the point it would stop going straight to the goal is not.
func _edge_brake(car: Dictionary, reach: Array) -> Vector2:
	var me := _w.me
	var h: Vector2 = me.h
	if h.length() < 3.0:
		return Vector2.ZERO
	var stop_at: Vector2 = (me.p as Vector2) + h * (h.length() / (2.0 * Player.GROUND_ACCEL)) + h.normalized() * 0.1
	for k: int in reach:
		var sp: Dictionary = car.spots[k]
		if stop_at.x >= float(sp.a0) and stop_at.x <= float(sp.a1) and stop_at.y >= float(sp.b0) and stop_at.y <= float(sp.b1):
			return Vector2.ZERO
	return -h.normalized()

## The forward-most place on the spots walkable from here.
func _front_goal(car: Dictionary, reach: Array) -> Vector2:
	var best := -1
	for k: int in reach:
		if best < 0 or float((car.spots[k] as Dictionary).a1) > float((car.spots[best] as Dictionary).a1):
			best = k
	var sp: Dictionary = car.spots[best]
	var side := (_w.me.p as Vector2).y
	if bool(car.fixture):
		# On a fixed platform there is nothing to ride: wait at its far edge,
		# over the lane whose queue is let go next.
		var over := _w.leaving_side(float(car.s))
		if not is_nan(over):
			side = over
	return _clamp_in(sp, Vector2(float(sp.a1), side), EDGE)

## Running along a roof that stands still, toward a timed arm across it: the
## run itself is what brings the runner under it. The goal is held back to
## just before the arm until it is up for long enough to run through; a
## runner who fits under it standing is not held.
func _arm_hold(car: Dictionary, goal: Vector2) -> Vector2:
	if not ducks or absf((car.vel as Vector2).x) > 0.5:
		return goal
	var me := _w.me
	var p: Vector2 = me.p
	var r := Player.RADIUS
	for beam: Dictionary in _w.beams_over(p.y):
		if bool(beam.fixed) or float(me.y) <= _w.feet_limit(beam, false) - 0.04:
			continue
		if LevelAbove.bot_hops(beam, float(me.y)): continue       # a laser a jump clears (hazards/above.gd)
		var e0 := float(beam.s) - float(beam.depth) * 0.5 - r - 0.15
		var e1 := float(beam.s) + float(beam.depth) * 0.5 + r + 0.15
		if p.x >= e0 or goal.x <= e0:
			continue
		var top := maxf(float(me.top), 1.0)
		var open := true
		for k in 6:
			if _w.beam_live(beam, lerpf((e0 - p.x) / top - 0.1, (e1 - p.x) / top + 0.2, float(k) / 5.0)):
				open = false
		if not open:
			goal.x = minf(goal.x, e0 - 0.5)
	return goal

## Free run ahead of the feet, along `h`, before leaving the walkable spots.
func _room(car: Dictionary, reach: Array, p: Vector2, h: Vector2) -> float:
	if h.length() < 0.5:
		return 0.0
	var dir := h.normalized()
	var d := 0.0
	while d < 3.0:
		var q := p + dir * (d + 0.2)
		var inside := false
		for k: int in reach:
			var sp: Dictionary = car.spots[k]
			if q.x >= float(sp.a0) + 0.1 and q.x <= float(sp.a1) - 0.1 and q.y >= float(sp.b0) + 0.1 and q.y <= float(sp.b1) - 0.1:
				inside = true
				break
		if not inside:
			return d
		d += 0.2
	return d

static func _clamp_in(sp: Dictionary, q: Vector2, edge: float) -> Vector2:
	var a0 := float(sp.a0) + edge
	var a1 := float(sp.a1) - edge
	var b0 := float(sp.b0) + edge
	var b1 := float(sp.b1) - edge
	var x := clampf(q.x, a0, a1) if a0 <= a1 else (a0 + a1) * 0.5
	var y := clampf(q.y, b0, b1) if b0 <= b1 else (b0 + b1) * 0.5
	return Vector2(x, y)

func _spot_at(car: Dictionary, reach: Array, q: Vector2) -> int:
	for k: int in reach:
		var sp: Dictionary = car.spots[k]
		if q.x >= float(sp.a0) and q.x <= float(sp.a1) and q.y >= float(sp.b0) and q.y <= float(sp.b1):
			return k
	return -1

func _nearest_spot(car: Dictionary, p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for sp: Dictionary in car.spots:
		var d := (_clamp_in(sp, p, 0.0) - p).length()
		if d < best_d:
			best_d = d
			best = int(sp.i)
	return best

func _near_cars() -> Array:
	var me := _w.me
	var out: Array = []
	for c: Dictionary in _w.cars:
		if float(c.s) + float(c.half) < (me.p as Vector2).x - LOOK_RANGE_BEHIND or float(c.s) - float(c.half) > (me.p as Vector2).x + LOOK_RANGE_AHEAD:
			continue
		if absf(float(c.d) - (me.p as Vector2).y) > LOOK_RANGE_SIDE and not BotCross.coming(c, me):       # coming across toward the runner (bot_cross.gd)
			continue
		out.append(c)
	return out

# ---- the controls -------------------------------------------------------------------------------

## Turn the wanted direction (road coordinates) into keys and a view: the view
## stays within 22.5 degrees of the road and the keys pick the nearest of the
## eight directions, the mouse turning the view by the rest.
# ---- pickups ------------------------------------------------------------------------------

func _has_nitro() -> bool:
	return pickups and game.abilities != null and game.abilities.pickup == "nitro"

## What the Nitro adds at the take-off, in road coordinates: (along, right, up),
## along the view (Abilities.view, pitch included) as the ability system adds it.
func _nitro_boost() -> Vector3:
	var v: Vector3 = game.abilities.view() * float(AbilityData.tuned("nitro").speed)
	return Vector3(v.dot(_w.me.fwd), v.dot(_w.me.right), v.y)

## Playing for pickups: note what the slot takes, and use what it holds on the
## line it opens (a Nitro is used by the jump planned with it, see _follow_player).
func _pickup_use() -> void:
	var ab := game.abilities
	if ab == null:
		return
	if ab.pickup != _held_pickup:
		if ab.pickup != "":
			_pickups_taken.append(ab.pickup)
			_note("pickup", {"kind": ab.pickup, "on": _ground_key() if game.player.on_ground else "air"})
		_held_pickup = ab.pickup
	if not pickups or ab.pickup == "" or _pickup_up or _ticks - _pickup_tick < 15:
		return
	var s := game.player_s
	var speed := maxf((_w.me.v as Vector2).x, 1.0)
	var why := ""
	match ab.pickup:
		"shield", "freeze":
			for h: Dictionary in _w.run.plan.hazards:
				var ahead := float(h.at) - s
				if ahead < 0.0 or ahead > speed * PICKUP_AHEAD:
					continue
				if ab.pickup == "shield":
					why = "%s %.0f m ahead" % [h.id, ahead]
					break
				# A Freeze holds a timed hazard where it is: worth it while it is open.
				if bool(LevelCatalog.HAZARDS[String(h.type)].timed) and _w.run.sim.hazard_state(h, _w.run.clock) != "active":
					why = "%s %.0f m ahead is open" % [h.id, ahead]
					break
		"coin_magnet":
			var near := 0
			if _w.run.coins != null:
				var p: Vector3 = game.player.global_position
				for cid: String in _w.run.coins.places:
					var at: Vector3 = _w.run.coins.places[cid]
					var cs := _w.road.track_s(at, s)
					if cs > s - 2.0 and cs < s + MAGNET_AHEAD and absf(_w.road.side_at(at, cs) - (_w.me.p as Vector2).y) < MAGNET_SIDE \
							and absf(at.y - p.y) < MAGNET_SIDE:
						near += 1
			if near >= MAGNET_COINS:
				why = "%d coins within %.0f m" % [near, MAGNET_AHEAD]
	if why != "":
		_use_held(why)

func _use_held(why: String) -> void:
	_pickups_used.append(game.abilities.pickup)
	_note("use_pickup", {"kind": game.abilities.pickup, "why": why, "on": _ground_key() if game.player.on_ground else "air",
		"y": snappedf(float(_w.me.y), 0.01)})
	_pickup_tick = _ticks
	_send_pickup(true)

func _send_pickup(down: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = "use_pickup"
	ev.pressed = down
	Bots.send(ev)
	_pickup_up = down

func _apply(out: Dictionary) -> void:
	var me := _w.me
	var dir: Vector2 = out.dir
	var keys := {}
	var yaw := float(me.heading)
	if dir.length() > 0.01:
		var world: Vector3 = (me.fwd as Vector3) * dir.x + (me.right as Vector3) * dir.y
		var theta := atan2(-world.x, -world.z)
		var rel := wrapf(theta - float(me.heading), -PI, PI)
		var k := roundi(rel / (PI / 4.0))
		if k <= -4:
			k = 4
		# The eyes stay along the road (`yaw`); the keys pick the nearest of the
		# eight directions around it, and the bot's own corrections do the rest.
		var forward := absi(k) <= 1
		var back := absi(k) >= 3
		var left := k >= 1 and k <= 3
		var right := k <= -1 and k >= -3
		keys = {"move_forward": forward, "move_back": back, "move_left": left, "move_right": right}
	_set_keys(keys)
	_look(yaw)
	if bool(out.slide) != _sliding:
		_sliding = bool(out.slide)
		if _sliding:
			_press("slide", true)
			_note("slide", {"on": _ground_key(), "speed": snappedf((me.h as Vector2).length(), 0.01)})
		else:
			_press("slide", false)
	if bool(out.jump):
		_send_jump(true)

func _set_keys(keys: Dictionary) -> void:
	for a: String in MOVES:
		var on := bool(keys.get(a, false))
		if on != bool(_held.get(a, false)):
			_held[a] = on
			_press(a, on)

## Hold or let go of an action: on the bot's device, or the action itself.
func _press(action: String, on: bool) -> void:
	if input != null:
		input.hold(action, on)
	elif on:
		Input.action_press(action)
	else:
		Input.action_release(action)

func _look(yaw: float) -> void:
	var cam := game.camera
	if input != null and input.mode == BotInput.PAD:
		input.stick_look(cam, yaw)
		return
	# What was sent and not yet taken counts as turned already, or every tick
	# would ask for the same turn again (Bots.send hands each event over at
	# once; the camera can still apply it later).
	_look_age += 1
	if cam.yaw != _look_from or _look_age > LOOK_PATIENCE:
		_look_from = cam.yaw
		_look_sent = 0.0
		_look_age = 0
	var delta := wrapf(yaw - cam.yaw - _look_sent, -PI, PI)
	if absf(delta) < 0.0005 or cam.sensitivity <= 0.0:
		return
	_look_sent += delta
	# The viewport scales mouse motion by its stretch (content scale), as it does
	# a real mouse's; send what becomes the wanted turn after that scaling.
	var stretch := game.get_viewport().get_final_transform().x.length()
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(-delta / cam.sensitivity * (stretch if stretch > 0.0001 else 1.0), 0.0)
	# The camera reads the unscaled counts (PlayerCamera._input). Without them the
	# look never turned, and on a road that has turned away from where the run
	# began every "forward" ran off to one side of the lane.
	ev.screen_relative = Vector2(-delta / cam.sensitivity, 0.0)
	if input != null:
		input.sent.mouse_motion += 1
	control_event.emit(ev)
	Bots.send(ev)

func _send_jump(down: bool) -> void:
	_jump_up = down
	if input != null:
		input.hold("jump", down)
		return
	var ev := InputEventAction.new()
	ev.action = "jump"
	ev.pressed = down
	control_event.emit(ev)
	Bots.send(ev)
	_jump_up = down

## Let go of every key the bot holds (also for whoever ends a run early).
func release_all() -> void:
	_set_keys({})
	if _sliding:
		_sliding = false
		_press("slide", false)
	if _jump_up:
		_send_jump(false)
	if input != null:
		input.release_all()
		return
	Input.action_release("jump")
	if _pickup_up:
		_send_pickup(false)

# ---- the record ----------------------------------------------------------------------------------

func _note(what: String, fields: Dictionary) -> void:
	var e := {"tick": _ticks, "t": snappedf(game.run_time, 0.001), "s": snappedf(game.player_s, 0.1), "what": what}
	e.merge(fields)
	log.append(e)

## A hazard hit the runner (a kill or a throw): logged, and a flight under
## way ends as a failed transfer that says so.
func _on_struck(hazard_id: String, effect: String) -> void:
	_note("struck", {"hazard": hazard_id, "effect": effect, "on": _ground_key(),
		"head": snappedf(game.player.global_position.y + game.player.capsule_height() - game.road.path.point(game.player_s).y, 0.01)})
	_struck = log.back()

## The run in one dictionary. `time` is the level timer at the finish (-1
## when not finished); the first failed transfer and the first death are
## the log entries themselves.
func result() -> Dictionary:
	var run := game.course as LevelRun
	var stars := 0
	if _finished:
		stars = 3 if _finish_time <= run.plan.fast else (2 if _finish_time <= run.plan.par else 1)
		stars = mini(stars, int(run.plan.rules.star_cap))
	return {"automated": true, "bot": "level", "seed": _seed, "profile": _base_profile if _base_profile != "" else profile, "build": build_id(),
		"level": run.id, "difficulty": run.difficulty, "finished": _finished,
		"time": snappedf(_finish_time, 0.001) if _finished else -1.0, "stars": stars,
		"fast": run.plan.fast, "par": run.plan.par, "deaths": _deaths, "restarts": _restarts, "ticks": _ticks,
		"transfers": _transfers, "jumps": _jumps,
		"first_failed_transfer": _first_failed, "first_death": _first_death, "stopped": stopped, "ducks": ducks,
		"stalled": stalled, "stall": stall,
		"plays_for_coins": coins, "coins": run.score.coins.size(), "coins_in_level": (run.def.data.coins as Array).size(),
		"plays_for_pickups": pickups, "pickups_taken": _pickups_taken.duplicate(), "pickups_used": _pickups_used.duplicate(),
		"pickups_in_level": (run.def.data.get("pickups", []) as Array).size()}

## The git commit of this checkout when git can tell, else the engine version.
static func build_id() -> String:
	if _build == "":
		var out: Array = []
		var code := OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "--short=12", "HEAD"], out, true)
		var head := String(out[0]).strip_edges() if not out.is_empty() else ""
		_build = head if code == 0 and head.length() >= 7 and not head.contains(" ") else "godot " + String(Engine.get_version_info().string)
	return _build
