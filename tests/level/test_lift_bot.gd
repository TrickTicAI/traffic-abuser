## The bot through a raised lift bridge's gate (the lift ported
## from an earlier version onto the finish-line rules): on the lift fixture
## (tests/level/fixtures/lift_last_exit.gd, the old 1-8 script kept as a test
## level), from the checkpoint before the bridge, the bot rides to the
## trigger, climbs the trucks parked up the rising leaf and finishes with the
## one gate leap it uses for every finish (LevelBot._gate_leap): its last
## take-off is to "the gate" and the run finishes before the lamps run out.
## Played on the shipped preset (bot_check.gd), Standard, the FAST profile.
## An automated run: it proves the bot's path, not that a person can play it.
## Reads state only; time is counted in physics ticks.
extends "res://tests/level/bot_check.gd"

const LEVEL := "res://tests/level/fixtures/lift_last_exit.gd"

func _initialize() -> void:
	var r := await play(LEVEL, "standard", 1, LevelBot.FAST, "cp_lift", true, 1)
	ok(bool(r.finished), "the bot finishes the lift fixture from cp_lift: %s" % JSON.stringify(_brief(r)))
	var takeoffs: Array = (r.log as Array).filter(func(e: Dictionary) -> bool: return String(e.what) == "takeoff")
	var last: Dictionary = takeoffs.back() if not takeoffs.is_empty() else {}
	ok(String(last.get("to", "")) == LevelRoutes.GATE, "its last take-off is the gate leap: %s" % JSON.stringify(last))
	ok(not (r.log as Array).any(func(e: Dictionary) -> bool: return String(e.what) == "missed" and String(e.get("to", "")) == LevelRoutes.GATE),
		"no gate leap of the run fell short")
	done()
