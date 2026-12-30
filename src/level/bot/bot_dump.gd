## What the level bot knows about dump trucks (LevelDump, DumpBed; level 2-2
## Tipper). The fast profile uses them the way a player is meant to:
##   - ramp: a bed that is up and still is a ramp. Standing on it with a
##     vehicle ahead, run up it and jump at the lip (the climb is kept).
##     Tipped beds ahead are worth more as targets (First Launch, the ladder).
##   - kick: before a kick line the bot walks onto the painted pad and stands;
##     it presses jump in the middle of the raise (the measured window is
##     ticks 3 to 33 of the 36-tick raise, on both presets) and steers for a
##     landing in the air (the throw goes back: forward is the way to land on
##     the truck or the one ahead).
##   - the Stamp: the truck the plan says reaches its flow's last kick line
##     ahead of the pile-up (`goal`) is worth much more as a target and as a
##     place to stay; on it the bot rides that kick and holds forward over the
##     wall.
## Every decision reads the plan's bed program on the plan clock, the same
## numbers the game turns the bed with. The safe profile does none of this.
class_name BotDump
extends RefCounted

const RAMP_BONUS := 40.0
const GOAL_BONUS := 150.0
## Seconds before a kick line the bot starts for the pad.
const PREP := 2.0
## The pad: this far up the floor from the hinge (its painted 2 m are 4 to 6 m).
const PAD_R := 5.0
const PAD_NEAR := 0.6
const LIP_R := 5.3
const RAMP_MIN_DEG := 20.0
## Where in the raise the jump is pressed (0 its start, 1 its end).
const PRESS_AT := 0.5
## The cab roof's middle, ahead of the truck's middle (hull: z -4.5 to -1.5).
const CAB_AHEAD := 3.0

static var _goals := {}

## The truck that makes the Stamp on this plan: the first of its flow to
## cross the flow's last kick line whose kick ends before it is wrecked.
## {} when the level has none. {id, up (raise start), end (raise end), line}.
static func goal(run: LevelRun) -> Dictionary:
	if run == null or run.plan == null:
		return {}
	var key := run.plan.get_instance_id()
	if _goals.has(key):
		return _goals[key]
	var last := {}
	for f: Dictionary in run.plan.flows:
		for b: Dictionary in f.get("behaviours", []):
			if String(b.type) == "kick" and not (b.lines as Array).is_empty():
				last[String(f.id)] = float((b.lines as Array).max())
	var out := {}
	if not last.is_empty():
		var sim := LevelSim.new(run.plan)
		sim.reset()
		var crossed := {}
		var order: Array = []
		var wrecked := {}
		while sim.time < run.plan.one_star * 1.3:
			sim.step(LevelPlan.DT)
			for v: Dictionary in sim.vehicles:
				var id := String(v.id)
				if bool(v.wreck) and not wrecked.has(id):
					wrecked[id] = sim.time
				var flow := String(v.get("flow", ""))
				if last.has(flow) and not crossed.has(id) and float(v.s) >= float(last[flow]):
					crossed[id] = v
					order.append(id)
		for id: String in order:
			# Its last kick is the one at the last line.
			var last_seg := {}
			for seg: Dictionary in ((crossed[id] as Dictionary).get("bed", {}) as Dictionary).get("segs", []):
				if String(seg.kind) == "kick" and (last_seg.is_empty() or float(seg.up) > float(last_seg.up)):
					last_seg = seg
			if last_seg.is_empty():
				continue
			var end := float(last_seg.up) + float(last_seg.raise)
			if end < float(wrecked.get(id, INF)):
				out = {"id": id, "up": float(last_seg.up), "end": end}
				break
	_goals[key] = out
	return out

## Added to the value of landing on spot `sp` of vehicle `c` (LevelBot._value).
static func bonus(bot: LevelBot, c: Dictionary, sp: Dictionary) -> float:
	if c.is_empty():
		return 0.0
	if bot.profile != LevelBot.FAST:
		return _wall_cap(bot, c)
	var run := bot._w.run
	var b := stay_bonus(bot, c)
	var bed := DumpBed.of(c.get("body"))
	if bed != null and String(sp.name) == "bed" and bed.deg >= RAMP_MIN_DEG \
			and not LevelDump.busy(bed._program(), run.clock, run.clock + 1.5) and float(c.s) > float((bot._w.me.p as Vector2).x) + 1.0:
		b += RAMP_BONUS
	return b

## Added to the value of staying on vehicle `c` (LevelBot._stay_value): the Stamp's truck until its kick.
## Both profiles: a vehicle whose lane ends at a rubble wall is worth no
## more than the wall (the bot values a vehicle by where it will be over its
## horizon); in the fast profile the Stamp's truck instead gets GOAL_BONUS.
static func stay_bonus(bot: LevelBot, c: Dictionary) -> float:
	if c.is_empty():
		return 0.0
	if bot.profile == LevelBot.FAST:
		var g := goal(bot._w.run)
		if not g.is_empty() and String(c.id) == String(g.id) and bot._w.run.clock < float(g.end):
			return GOAL_BONUS
	return _wall_cap(bot, c)

static func _wall_cap(bot: LevelBot, c: Dictionary) -> float:
	var wall := bot._w.wall_ahead(c)
	if wall.is_empty():
		return 0.0
	var reach := float(c.s) + float(c.half) + maxf((c.vel as Vector2).x, 0.0) * float(bot._p.horizon)
	return -maxf(reach - float(wall.s), 0.0)

## True while this vehicle is to be kept for a dump move (its kick is coming,
## or it is the Stamp's truck before the Stamp): no leaving for the bed that
## is about to move or for the wall ahead (LevelBot._must_leave).
static func holds(bot: LevelBot, car: Dictionary) -> bool:
	if bot.profile != LevelBot.FAST or car.is_empty():
		return false
	if bot.profile == LevelBot.FAST and stay_bonus(bot, car) > 0.0:
		return true
	var bed := DumpBed.of(car.get("body"))
	if bed == null:
		return false
	var k := _kick(bot, car, bed)
	return not k.is_empty()

## The kick this truck is about to make (or is making), if the bot rides it:
## {line, up, end, stamp}. Not the last line of a truck that is not the
## Stamp's (it is wrecked in the pile before its raise ends).
static func _kick(bot: LevelBot, car: Dictionary, bed: DumpBed) -> Dictionary:
	var run := bot._w.run
	var t := run.clock
	var g := goal(run)
	var is_goal := not g.is_empty() and String(car.id) == String(g.id)
	var now := LevelDump.kick_at(bed._program(), t)
	if not now.is_empty():
		# Which line: the one it crossed when the strobe started. The last one
		# is the Stamp, ridden only on the Stamp's truck.
		var pv0 := run.sim.find(String(car.id)) if run.sim != null else {}
		var lines0 := _lines(run, String(pv0.get("flow", "")))
		var crossed_at := float(car.s) - maxf((car.vel as Vector2).x, 0.0) * (t - float(now.strobe_from))
		var last_line := not lines0.is_empty() and crossed_at >= float(lines0.back()) - 3.0
		if last_line and not is_goal:
			return {}
		var stamp := last_line and is_goal
		return {"up": float(now.up), "end": float(now.end), "stamp": stamp, "announced": true}
	var pv := run.sim.find(String(car.id)) if run.sim != null else {}
	if pv.is_empty():
		return {}
	var lines := _lines(run, String(pv.get("flow", "")))
	var speed := maxf((car.vel as Vector2).x, 1.0)
	for i in lines.size():
		var line := float(lines[i])
		if line < float(car.s):
			continue
		if (line - float(car.s)) / speed > PREP:
			return {}
		var last := i == lines.size() - 1
		if last and not is_goal:
			return {}
		return {"line": line, "stamp": last and is_goal, "announced": false}
	return {}

static func _lines(run: LevelRun, flow: String) -> Array:
	for f: Dictionary in run.plan.flows:
		if String(f.id) != flow:
			continue
		for b: Dictionary in f.get("behaviours", []):
			if String(b.type) == "kick":
				var out: Array = (b.lines as Array).duplicate()
				out.sort()
				return out
	return []

## The bot on a vehicle's top: a dump move, or {} to let the bot decide.
static func ground(bot: LevelBot) -> Dictionary:
	var me := bot._w.me
	var car: Dictionary = me.car
	bot._dump_air = ""
	var bed := DumpBed.of(car.get("body"))
	if bed == null:
		return {}
	var run := bot._w.run
	var player := bot.game.player
	var on_bed := player.ground == bed
	var r := -(bed.global_transform.affine_inverse() * player.global_position).z
	if bot.profile != LevelBot.FAST:
		# The safe profile keeps its own choices; only while the bed moves
		# under it does it get to the pad.
		if not LevelDump.busy(bed._program(), run.clock, run.clock + 0.5):
			return {}
		return _hold_pad(bot, car, bed, on_bed, r)
	var k := _kick(bot, car, bed)
	if not k.is_empty():
		var pad := _road_point(bot, bed.floor_point(PAD_R))
		var there := on_bed and absf(r - PAD_R) <= PAD_NEAR
		if bool(k.get("announced", false)) and run.clock >= float(k.up) + (float(k.end) - float(k.up)) * PRESS_AT:
			if on_bed and r >= 3.5:
				bot._dump_air = "stamp" if bool(k.stamp) else "kick"
				bot.set_meta("dump_car", String(car.id) if not g_id(run).is_empty() and String(car.id) == g_id(run) else "")
				bot._pending = {"from": bot._ground_key(), "to": "", "needs": "kick", "press_tick": bot._ticks,
					"window": {"raise_from": snappedf(float(k.up), 0.01), "pressed": snappedf(run.clock, 0.01), "r": snappedf(r, 0.01)}}
				bot._note("dump", {"move": "stamp" if bool(k.stamp) else "kick", "on": bot._ground_key(), "r": snappedf(r, 0.01),
					"after_raise": snappedf(run.clock - float(k.up), 0.001)})
				return {"dir": Vector2.ZERO, "slide": false, "jump": true}
			return {"dir": Vector2.ZERO, "slide": false, "jump": false}     # not on the pad: let it go by, standing
		if there:
			return {"dir": Vector2.ZERO, "slide": false, "jump": false}
		if not on_bed and bed.deg > 2.0:
			# Off the bed (on the cab) while it is still up from the last kick:
			# wait. Behind the cab under a raised bed is the chassis, and the
			# bed comes down on it.
			return {"dir": Vector2.ZERO, "slide": false, "jump": false}
		return {"dir": bot._run_to(car, pad), "slide": false, "jump": false}
	# A ramp: the bed is up and stays up, and there is somewhere to land ahead.
	if on_bed and bed.deg >= RAMP_MIN_DEG and not LevelDump.busy(bed._program(), run.clock, run.clock + 1.0) and _ahead(bot, car):
		var keep := -(float((me.p as Vector2).y) - float(car.d)) * 0.6
		if r >= LIP_R:
			bot._dump_air = "ramp"
			bot._pending = {"from": bot._ground_key(), "to": "", "needs": "ramp", "press_tick": bot._ticks,
				"window": {"deg": snappedf(bed.deg, 0.1), "r": snappedf(r, 0.01)}}
			bot._note("dump", {"move": "ramp", "on": bot._ground_key(), "deg": snappedf(bed.deg, 0.1), "r": snappedf(r, 0.01)})
			return {"dir": Vector2(1.0, keep).normalized(), "slide": false, "jump": true}
		return {"dir": Vector2(1.0, keep).normalized(), "slide": false, "jump": false}
	return _hold_pad(bot, car, bed, on_bed, r)

## On a bed that is up or is about to move, with nothing to do with it (both
## profiles): hold the pad, right behind the cab (the hinge end drops away
## from under you). {} when the bed is flat and still.
static func _hold_pad(bot: LevelBot, car: Dictionary, bed: DumpBed, on_bed: bool, r: float) -> Dictionary:
	var run := bot._w.run
	if on_bed and (bed.deg > 2.0 or LevelDump.busy(bed._program(), run.clock, run.clock + 1.5)):
		if absf(r - PAD_R) <= PAD_NEAR:
			return {"dir": Vector2.ZERO, "slide": false, "jump": false}
		return {"dir": bot._run_to(car, _road_point(bot, bed.floor_point(PAD_R))), "slide": false, "jump": false}
	return {}

## In the air after the Stamp: forward, over the wall and through the finish.
## In the air after a kick on the Stamp's truck: back down onto its own cab
## (the throw goes back; the trucks behind are wrecked in the pile), steered
## by the runner's place and speed relative to the truck.
static func air(bot: LevelBot) -> Dictionary:
	if bot._dump_air == "stamp":
		return {"dir": Vector2(1.0, 0.0), "slide": false, "jump": false}
	if bot._dump_air == "kick" and String(bot.get_meta("dump_car", "")) != "":
		var id := String(bot.get_meta("dump_car"))
		for c: Dictionary in bot._w.cars:
			if String(c.id) != id:
				continue
			return {"dir": _onto_cab(bot, c), "slide": false, "jump": false}
	return {}

## Steering that brings the runner down on the truck's cab roof: where the
## runner will be (relative to the truck) when it falls to the roof's height
## is predicted from its height, vertical speed and speed relative to the
## truck, and the air control needed to move that point to the middle of the
## roof is asked for. It works at any step rate (a film steps the game at its
## frame rate).
static func _onto_cab(bot: LevelBot, c: Dictionary) -> Vector2:
	var me := bot._w.me
	var roof := -INF
	for sp: Dictionary in c.spots:
		if String(sp.get("name", "")) == "cab":
			roof = float(sp.yc)
	if roof == -INF:
		return Vector2.ZERO
	var p := me.p as Vector2
	var rel := (me.v as Vector2) - (c.vel as Vector2)        # the runner's speed relative to the truck
	var y := float(me.y)
	var vy := float(me.vy)
	var g := LevelTuning.value("g_down")
	var up := LevelTuning.value("g_up")
	# Time to the roof's height: the rest of the climb, then the fall.
	var t := 0.0
	var top := y
	if vy > 0.0:
		t = vy / up
		top = y + vy * vy / (2.0 * up)
		if top > roof:
			t += sqrt(2.0 * (top - roof) / g)
	elif y > roof:
		t = (vy + sqrt(vy * vy + 2.0 * g * (y - roof))) / g
	if top <= roof or t <= 0.05:
		return Vector2.ZERO
	var at := p + rel * t
	var want := Vector2(float(c.s) + CAB_AHEAD, float(c.d)) - at
	var accel := want * 2.0 / (t * t)
	return (accel / Tuning.active().air_control).limit_length(1.0)

static func g_id(run: LevelRun) -> String:
	return String(goal(run).get("id", ""))

## A vehicle ahead in this lane or the next to land on from the lip.
static func _ahead(bot: LevelBot, car: Dictionary) -> bool:
	for c: Dictionary in bot._w.cars:
		if String(c.id) == String(car.id) or bool(c.wreck):
			continue
		var gap := float(c.s) - float(c.half) - float(car.s)
		if gap > 2.0 and gap < 30.0 and absf(float(c.d) - float(car.d)) < 4.5:
			return true
	return false

static func _road_point(bot: LevelBot, world: Vector3) -> Vector2:
	var road := bot._w.road
	var s := road.track_s(world, float((bot._w.me.p as Vector2).x))
	return Vector2(s, road.side_at(world, s))
