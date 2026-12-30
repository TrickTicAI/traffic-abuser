## The bot's Climb Kick (level 2-7 Terraces, LevelClimb): on a dump truck in a
## lane below a terrace whose kick is coming, it walks to the painted pad,
## stands, and presses jump a few ticks into the raise (the press tick varies
## with the seed inside the measured window); in the air it picks a landing
## on the road above and the ordinary air logic flies to it. Before that, a
## climbing dump with a kick coming is worth more to a runner on the low road,
## so the bot gets onto one in time. It reads only what a player sees: the
## dump's amber strobe and lamp (the plan's bed program, as the game shows it),
## where the pad is, and the vehicles around.
class_name BotClimb
extends RefCounted

## Seconds before a raise from which the bot stays on its dump for the kick.
const COMMIT := 4.0
## A climbing dump with a kick this many seconds off (or less, but enough to
## get there) is worth CLIMB_WORTH metres of progress to a runner on the low road.
const LOOK := 8.0
const ARRIVE := 1.5
const CLIMB_WORTH := 60.0
## The press: this many ticks into the 36-tick raise (the measured window is 1 to 35).
const PRESS_FIRST := 4
const PRESS_LAST := 24
## A landing is "up there" when its top is this much above the dump's road.
const ABOVE := 5.0

## The next kick of a dump's bed at plan time t that has not ended: {up, end}
## or {}. A kick already announced is in the bed's program; one still ahead is
## where the truck reaches the next of its flow's kick lines (the amber roof
## lamp and the arrow under the terrace say so before the strobe does).
static func next_kick(bed: DumpBed, t: float) -> Dictionary:
	var best := {}
	for seg: Dictionary in bed._program().get("segs", []):
		if String(seg.kind) != "kick":
			continue
		var end := float(seg.up) + float(seg.raise)
		if end >= t and (best.is_empty() or float(seg.up) < float(best.up)):
			best = {"up": float(seg.up), "end": end}
	if not best.is_empty() or bed.run == null or bed.run.sim == null:
		return best
	var pv := bed.run.sim.find(String(bed.truck.get_meta("plan_id", "")))
	if pv.is_empty() or float(pv.v) < 1.0:
		return best
	var plan := bed.run.sim.plan
	for f: Dictionary in plan.flows:
		if String(f.id) != String(pv.flow):
			continue
		for b: Dictionary in f.behaviours:
			if String(b.type) != "kick":
				continue
			var brutal := plan.difficulty == "brutal"
			var lines: Array = b.lines_brutal if brutal and not (b.get("lines_brutal", []) as Array).is_empty() else b.lines
			var strobe := float(b.get("strobe_easy", 1.2)) if plan.difficulty == "easy" else float(b.get("strobe", 0.8))
			var raise := LevelClimb.settings_of(f, brutal).get("raise", 0.3) as float
			for line: Variant in lines:
				if float(line) > float(pv.s):
					var up := t + (float(line) - float(pv.s)) / float(pv.v) + strobe
					if best.is_empty() or up < float(best.up):
						best = {"up": up, "end": up + raise}
	return best

## The dump body of a BotWorld car when it climbs (a kicking dump in a lane below a terrace), else null.
static func climber(run: LevelRun, car: Dictionary) -> DumpBed:
	var body: Variant = car.get("body")
	if body == null or not is_instance_valid(body) or not body is Vehicle:
		return null
	var bed := DumpBed.of(body)
	if bed == null or not LevelClimb.below_terrace(run.def, run.def.lane_at(float(car.d))):
		return null
	return bed

## On the ground, on vehicle `car`: the climb's controls, or {} when this is
## not a climb.
static func ground(bot: LevelBot, car: Dictionary) -> Dictionary:
	var run := bot.game.course as LevelRun
	var bed := climber(run, car)
	if bed == null:
		return {}
	var k := next_kick(bed, run.clock)
	if k.is_empty() or float(k.up) - run.clock > COMMIT or not _road_above(bot, car):
		return {}
	var me: Dictionary = bot._w.me
	var sp := LevelDump.spec()
	var pad := bed.floor_point(float(sp.length) - float(sp.pad) * 0.5)
	var s := run.road.track_s(pad, (me.p as Vector2).x)
	var goal := Vector2(s, run.road.side_at(pad, s))
	var key := String(car.id)        # one press delay per dump (a second kick on it uses the same)
	if String(bot.get_meta("climb_key", "")) != key:
		bot.set_meta("climb_key", key)
		bot.set_meta("climb_delay", bot.rng.randi_range(PRESS_FIRST, PRESS_LAST))
		bot._note("climb", {"on": car.id, "kick_in": snappedf(float(k.up) - run.clock, 0.01), "press_tick": int(bot.get_meta("climb_delay"))})
	var out := {"dir": Vector2.ZERO, "slide": false, "jump": false}
	var press := float(k.up) + float(bot.get_meta("climb_delay")) * Engine.time_scale / float(Engine.physics_ticks_per_second)
	if run.clock >= press - 0.0001 and bot._pending.is_empty():
		out.jump = true
		bot._pending = {"from": bot._ground_key(), "to": "", "needs": "kick", "press_tick": bot._ticks,
			"window": {"raise": snappedf(float(k.end) - float(k.up), 0.01), "pressed_after": snappedf(run.clock - float(k.up), 0.001)}, "climb": true}
		return out
	if run.clock < float(k.up):
		out.dir = bot._run_to(car, goal)       # to the pad, and stand there
	return out

## True when the road above this dump's lane carries vehicles beside it.
static func _road_above(bot: LevelBot, car: Dictionary) -> bool:
	for c: Dictionary in bot._w.cars:
		if absf(float(c.s) - float(car.s)) > 40.0 or absf(float(c.d) - float(car.d)) > 9.0:
			continue
		for sp: Dictionary in c.spots:
			if float(sp.yc) > float(bot._w.me.y) + ABOVE:
				return true
	return false

## In the air after a climb kick with no landing chosen: the best spot on the
## road above that the flight reaches.
static func air(bot: LevelBot) -> void:
	if not bool(bot._flight.get("climb", false)) or String(bot._flight.get("to", "")) != "":
		return
	var me: Dictionary = bot._w.me
	var floor := float(bot._flight.get("climb_floor", NAN))
	if is_nan(floor):
		floor = float(me.y)
		bot._flight.climb_floor = floor
	var best := {}
	for c: Dictionary in bot._near_cars():
		if bool(c.wreck) or bool(c.leaving):
			continue
		for sp: Dictionary in c.spots:
			if bool(sp.get("hidden", false)) or float(sp.yc) < floor + ABOVE - 2.0:
				continue
			var sol := BotJump.solve(me.p, me.y, me.vy, me.frame, me.h, me.cap, sp, bot._p.margin * 0.6, bot._p.pull * 0.5)
			if bool(sol.ok) and (best.is_empty() or float(sol.slack) > float(best.sol.slack)):
				best = {"sol": sol, "key": "%s/%s" % [c.id, sp.name]}
	if not best.is_empty():
		bot._flight.to = best.key
		bot._flight.aim_off = best.sol.off
		bot._note("climb_target", {"to": best.key, "slack": snappedf(float(best.sol.slack), 0.01)})

## Extra worth of landing on spot `sp` of `c` for the target choice: a
## climbing dump with a kick coming, to a runner on the low road.
static func bonus(bot: LevelBot, c: Dictionary, est: Dictionary) -> float:
	var run := bot.game.course as LevelRun
	var me: Dictionary = bot._w.me
	var on: Dictionary = me.car
	if on.is_empty() or not run.def.upper_of(run.def.lane_at(float(on.d))).is_empty():
		return 0.0
	if climber(run, on) != null:
		return 0.0
	var bed := climber(run, c)
	if bed == null:
		return 0.0
	var k := next_kick(bed, run.clock)
	if k.is_empty():
		return 0.0
	var wait := float(k.up) - run.clock - float(est.get("t_land", 0.0))
	return CLIMB_WORTH if wait >= ARRIVE and wait <= LOOK else 0.0
