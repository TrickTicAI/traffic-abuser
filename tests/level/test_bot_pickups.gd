## The bot takes and uses each kind of pickup on the line it opens, in the real
## game on the shipped preset (bot_check.gd's play, scenery on, input actions
## only), playing for pickups (LevelBot.pickups). Two World 1 levels between
## them have all four kinds: Contraflow (a Shield before the wrecking ball, a
## Coin Magnet on the crossover deck) and Tanker Run (a Freeze before the
## valve crane, a Nitro on the strobing outlet tanker). Each run must take and
## use its two pickups, the use must do what the kind does (a Freeze holds
## the hazards' clock, a Nitro jump lands where it was aimed), and the run
## must still finish under the two-star time. AUTOMATED runs, judged on what
## happened and the finish, never on exact ticks.
##
## That pickups are in reach and never needed is tests/level/test_pickups.gd;
## the level lines' bot runs take none (bot_check.gd, w2/level_proof.gd).
extends "res://tests/level/bot_check.gd"

const CASES := [
	{"path": "res://levels/w1/06_contraflow.gd", "kinds": ["shield", "coin_magnet"]},
	{"path": "res://levels/w1/07_tanker_run.gd", "kinds": ["freeze", "nitro"]},
]

func _initialize() -> void:
	await process_frame
	var used_kinds := {}
	for c: Dictionary in CASES:
		var r := await play(String(c.path), "standard", 1, LevelBot.FAST, "", true, 5, false, false, true)
		var label := "%s (AUTOMATED, playing for pickups)" % r.level
		ok(bool(r.plays_for_pickups) and int(r.pickups_in_level) >= 2, "%s has %d pickups" % [label, int(r.pickups_in_level)])
		not_stalled(r, label)
		for kind: String in c.kinds:
			ok((r.pickups_taken as Array).has(kind), "%s: the bot takes the %s" % [label, kind])
			var use := _first(r.log, "use_pickup", kind)
			ok(not use.is_empty(), "%s: and uses it%s" % [label, " at %.0f m (%s)" % [float(use.s), use.why] if not use.is_empty() else ""])
			if not use.is_empty():
				used_kinds[kind] = true
		if (c.kinds as Array).has("freeze"):
			near(float(r.hazard_delay), float(AbilityData.PICKUPS.freeze.seconds), 0.05, "%s: the Freeze held the level's hazards for its 3 s" % label)
		if (c.kinds as Array).has("nitro"):
			var jump := _nitro_jump(r.log)
			ok(String(jump.get("landed", "")) != "", "%s: the jump boosted by the Nitro lands on the roof it was aimed at: %s" % [label, jump])
		var par := float(r.get("par", 0.0))
		ok(bool(r.finished) and float(r.time) < par and int(r.restarts) <= MAX_RESTARTS,
			"%s: finished %s in %.2f s (two-star par %.1f), deaths %d, restarts %d" % [label, r.finished, float(r.time), par, int(r.deaths), int(r.restarts)])
	for kind: String in LevelCatalog.PICKUPS:
		ok(used_kinds.has(kind), "the bot took and used a %s on a real level" % kind)
	done()

## The first log entry `what` for a pickup of `kind`, or {}.
func _first(events: Array, what: String, kind: String) -> Dictionary:
	for e: Dictionary in events:
		if String(e.get("what", "")) == what and String(e.get("kind", "")) == kind:
			return e
	return {}

## The take-off planned with the Nitro and how it ended: {from, to, landed} (landed "" when it missed).
func _nitro_jump(events: Array) -> Dictionary:
	for i in events.size():
		var e: Dictionary = events[i]
		if String(e.get("what", "")) != "takeoff" or String(e.get("needs", "")) != "nitro":
			continue
		var out := {"from": e.from, "to": e.to, "landed": ""}
		for j in range(i + 1, events.size()):
			var f: Dictionary = events[j]
			if String(f.what) == "landed":
				out.landed = f.on
				break
			if ["missed", "death"].has(String(f.what)):
				out.why = f.get("happened", f.get("reason", ""))
				break
		return out
	return {}
