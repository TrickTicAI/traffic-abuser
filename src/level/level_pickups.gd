## A level's pickups on the plan (Nitro, Shield, Coin Magnet, Freeze): the
## rule a level places them by and the checks the validator makes of them.
##
## The rule (the design notes, "Pickups in a level"): a pickup
## hangs where it opens a faster or riskier line, never on a place the safe
## line needs, and the level is finished on the safe line and earns three
## stars without it. So, on the plan:
##   - each pickup is in reach: a top some vehicle (or fixture) carries passes
##     under it, within a standing runner's reach of it or a jump's, at a time
##     a runner between the three-star and the one-star pace is there;
##   - none is needed: the route search takes no pickup, so the safe line it
##     finds (rule 2) is a line without one, and its Flow 4 time is a
##     three-star time without one (a note when the plan cannot show it: the
##     bot's finishes, which never use a pickup unless told to, are the proof).
## The bot takes and uses them only when told to (LevelBot.pickups).
class_name LevelPickups
extends RefCounted

## Metres to the side of a top's edge a pickup still counts as over it (the
## runner's radius less a little).
const SIDE_SLACK := 0.3
## A pickup this far below a top's surface is still touched by the feet.
const BELOW := 0.3
## Seconds either side of the pace window a pickup's carrier is looked for in.
const TIME_SLACK := 3.0

## The highest a runner's body reaches above the top it stands on: standing,
## and at the top of a single jump.
static func standing_reach() -> float:
	return Player.HEIGHT + 0.3

static func jump_reach() -> float:
	return standing_reach() + Player.JUMP_SPEED * Player.JUMP_SPEED / (2.0 * Player.GRAVITY_RISING)

## The first vehicle top that carries a runner to pickup `p` on `trace`,
## between plan times t_lo and t_hi: {ok, id, kind, top (its height above the
## road), t, rise (the pickup above the top), jump (a jump is needed to touch
## it)}. ok false with the closest miss (or nothing to try) when there is none.
static func carrier(plan: LevelPlan, trace: LevelTrace, p: Dictionary, t_lo: float, t_hi: float) -> Dictionary:
	var at := float(p.at)
	var side := float(p.side)
	var height := float(p.height)
	var best := {"ok": false, "miss": INF}
	for i in range(trace.index_at(maxf(t_lo, 0.0)), trace.index_at(t_hi) + 1):
		var frame: Dictionary = trace.frames[i]
		for v: Dictionary in frame.vehicles:
			if bool(v.off) or bool(v.get("wreck", false)):
				continue
			var spec: Dictionary = LevelCatalog.VEHICLES.get(String(v.kind), {})
			if spec.is_empty() or absf(float(v.s) - at) > float(spec.length):
				continue
			var x := at - float(v.s)
			var dside := absf(side - float(v.side))
			var base := float(v.get("y", 0.0))
			for top: Array in spec.tops:
				if x < float(top[0]) or x > float(top[1]) or dside > float(top[3]) * 0.5 + SIDE_SLACK:
					continue
				var rise := height - (base + float(top[2]))
				if rise >= -BELOW and rise <= jump_reach():
					return {"ok": true, "id": String(v.id), "kind": String(v.kind), "top": base + float(top[2]), "t": float(frame.t),
						"rise": rise, "jump": rise > standing_reach()}
				var miss := rise - jump_reach() if rise > 0.0 else -BELOW - rise
				if miss < float(best.miss):
					best = {"ok": false, "miss": miss, "id": String(v.id), "kind": String(v.kind), "top": base + float(top[2]), "t": float(frame.t), "rise": rise}
	return best

## The times a runner at a pace between three-star and one-star is near a
## place along the road: [earliest, latest].
static func window(plan: LevelPlan, at: float) -> Vector2:
	var t_ref := plan.ref_time(at)
	return Vector2(maxf(t_ref - TIME_SLACK, 0.0), t_ref * plan.one_star / maxf(plan.fast, 0.001) + TIME_SLACK)

## The validator's findings for a level's pickups (rule 2): one per pickup,
## and one that they are never needed. `safe` and `fast4` are the route
## searches rule 2 made (LevelRoutes: no pickup in either).
static func findings(plan: LevelPlan, safe: Dictionary, fast4: Dictionary) -> Array:
	var out: Array = []
	var list: Array = plan.def.data.get("pickups", [])
	if list.is_empty():
		return out
	var live := plan.live_trace()
	for p: Dictionary in list:
		var w := window(plan, float(p.at))
		var c := carrier(plan, live, p, w.x, w.y)
		var name := "Pickup '%s' (%s, %s m, %s m up, lane %s)" % [p.id, String(p.kind).replace("_", " "), _n0(float(p.at)),
			_n(float(p.height)), _n(snappedf(plan.def.lane_fraction(float(p.side)), 0.01))]
		if bool(c.ok):
			out.append({"ok": true, "text": "%s: in reach from %s (%s, top %s m) at %s s, %s m above the top%s." % [
				name, c.id, c.kind, _n(float(c.top)), _n(float(c.t)), _n(float(c.rise)), ", with a jump" if bool(c.jump) else ", standing"],
				"at": float(p.at), "t": float(c.t), "ids": [String(p.id), String(c.id)]})
		else:
			var what := "nothing passes under it" if not c.has("id") \
				else "the closest is %s (%s) at %s s, %s m out of reach" % [c.id, c.kind, _n(float(c.t)), _n(float(c.miss))]
			out.append({"ok": false, "text": "%s: no roof carries a runner to it between %s and %s s (the three-star to one-star pace there); %s. Fix: hang it over a lane a line rides through there, between %s m and %s m above that roof (%s m standing)." % [
				name, _n(w.x), _n(w.y), what, _n(-BELOW), _n(jump_reach()), _n(standing_reach())],
				"at": float(p.at), "t": null, "ids": [String(p.id)]})
	var three := bool(fast4.get("finished", false)) and float(fast4.finish_t) <= plan.fast + 0.001
	var text := "No pickup is needed: the route search takes none, so the safe line %s without one" % (
		"finishes at %s s" % _n(float(safe.finish_t)) if bool(safe.get("finished", false)) else "is judged above")
	text += "; and Flow 4 %s." % ("reaches %s s, under the three-star %s s, without one" % [_n(float(fast4.finish_t)), _n(plan.fast)] if three \
		else "does not reach the three-star time on the plan (with or without one): the bot's finishes, which take no pickup unless told to, show three stars")
	out.append({"ok": true, "text": text, "at": null, "t": null, "ids": list.map(func(p: Dictionary) -> String: return String(p.id))})
	return out

static func _n(x: float) -> String:
	return str(snappedf(x, 0.01))

static func _n0(x: float) -> String:
	return str(roundi(x))
