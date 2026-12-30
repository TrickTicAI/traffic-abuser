## The level bot (R-8, R-9) itself, in the real game on the shipped movement
## preset (bot_check.gd): its result and log carry what the design asks for,
## it finishes levels 1 and 2 on Easy from a checkpoint and with the SAFE
## profile, takes coins when it plays for them, finishes a fixture level it
## was never tuned on, and reports a failure truthfully: a beam that strikes
## it, and a stall (left alive with no way on).
##
## Every real level is played on several seeds by level/test_bot_levels_0 ..
## _7. Every run here is automated (labelled so in its result).
extends "res://tests/level/bot_check.gd"

const L1 := "res://levels/w1/01_clock_in.gd"
const BUILD2 := "res://tests/level/fixtures/clock_in_build2.gd"
const L2 := "res://levels/w1/02_fast_lane.gd"
const FIXTURE := "res://tests/level/fixtures/sample_level.gd"
const BEAM := "res://tests/level/fixtures/bot_beam.gd"
const STRANDED := "res://tests/level/fixtures/bot_stranded.gd"

const RESULT_KEYS := ["seed", "profile", "build", "level", "difficulty", "finished", "time", "deaths", "restarts",
	"ticks", "transfers", "first_failed_transfer", "first_death", "automated", "stalled", "stall"]

func _initialize() -> void:
	await process_frame
	ok(shipped_preset.preset == Tuning.DEFAULT or OS.get_environment("TA_BOT_PRESET") != "",
		"the bot plays the game's default movement preset (%s: run %.1f m/s)" % [shipped_preset.preset, Player.RUN_SPEED])
	var first := await play(L1, "standard", 1, LevelBot.FAST, "", true, 5, true)
	ok(bool(first.finished) and not bool(first.stalled), "Clock In standard seed 1: finished %s in %.2f s" % [first.finished, float(first.time)])
	_check_result(first)

	# Both checkpoint names belong to the build-2 test levels.
	for case: Array in [[BUILD2, "cp_crash"], ["res://tests/level/fixtures/fast_lane_build2.gd", "cp_easy_b"]]:
		var r := await play(case[0], "easy", 1, LevelBot.FAST, case[1])
		ok(bool(r.finished), "%s easy from %s: finished %s in %.2f s, deaths %d" % [r.level, case[1], r.finished, float(r.time), int(r.deaths)])

	for path: String in [L1, L2]:
		var r := await play(path, "standard", 1, LevelBot.SAFE, "", true, 5, true)
		ok(bool(r.finished) and String(r.profile) == "safe",
			"%s with the SAFE profile: finished %s in %.2f s, deaths %d" % [r.level, r.finished, float(r.time), int(r.deaths)])

	# Playing for coins (the evidence command's filmed run): it takes coins a
	# run for the time leaves, and still finishes under the two-star time.
	var rich := await play(BUILD2, "standard", 1, LevelBot.FAST, "", true, 5, false, true)
	ok(bool(rich.finished) and float(rich.time) < float(rich.par) and bool(rich.plays_for_coins) and int(rich.coins) >= 6 and int(rich.coins_in_level) == 20,
		"Clock In played for coins: finished %s in %.2f s with %d of %d coins" % [rich.finished, float(rich.time), int(rich.coins), int(rich.coins_in_level)])

	var fx := await play(FIXTURE, "standard", 1)
	ok(bool(fx.finished), "a fixture level the bot was never tuned on (%s): finished %s in %.2f s, deaths %d" \
		% [fx.level, fx.finished, float(fx.time), int(fx.deaths)])

	# One carrier under one low beam (a fixture): the bot gets down to the low
	# end of the ramp and passes; told not to get low, it is thrown off by the
	# beam, and the log and the result say exactly that.
	var low := await play(BEAM, "standard", 1)
	var stood := false
	for e: Dictionary in low.log:
		stood = stood or (String(e.what) == "duck" and String(e.get("mode", "")) == "stand" and String(e.get("on", "")).ends_with("/ramp"))
	ok(bool(low.finished) and int(low.deaths) == 0 and stood, "under the beam on the low end of the carrier's ramp: finished %s, deaths %d" \
		% [low.finished, int(low.deaths)])
	var bad := await play(BEAM, "standard", 1, LevelBot.FAST, "", false, 0)
	ok(not bool(bad.finished) and bool(bad.stopped), "a bot that ignores the low beam does not finish and stops at its restart limit")
	var hit := {}
	for e: Dictionary in bad.log:
		if String(e.what) == "struck":
			hit = e
			break
	# (The fixture is written in the documents' metres; places along the road scale with the preset's traffic.)
	var beam_at := LevelTuning.along(160.0)
	ok(String(hit.get("hazard", "")) == "g1" and absf(float(hit.get("s", 0.0)) - beam_at) < 3.0 and float(hit.get("head", 0.0)) > 4.4,
		"the log says the beam g1 struck it at %.0f m with its head above the 4.4 m clearance: %s" % [beam_at, hit])
	var death: Dictionary = bad.first_death
	ok(not death.is_empty() and String(death.get("after", "")).contains("g1") and death.has("reason") and death.has("s"),
		"the result's first death is reported in full, with the beam that caused it: %s" % [death])

	# Stranded (a fixture): the runner starts on a van that stands still with
	# no other roof in reach and the finish far ahead. Nothing kills it and
	# nothing moves: the bot says so, as an outcome of its own, and stops.
	var lost := await play(STRANDED, "standard", 1)
	var st: Dictionary = lost.get("stall", {})
	ok(bool(lost.get("stalled", false)) and bool(lost.stopped) and not bool(lost.finished) and int(lost.deaths) == 0,
		"left on a standing roof with no way on, the bot reports a stall, not a death and not a finish: %s" % [_brief(lost)])
	ok(String(st.get("what", "")) == "stall" and String(st.get("on", "")).begins_with("v0") and st.has("s") and st.has("t") \
		and float(st.get("finish", 0.0)) > float(st.get("s", INF)) + 100.0 and float(st.get("t", 0.0)) < LevelBot.STALL_AFTER + 5.0,
		"the stall says where it stood, on what, when and how far the finish is: %s" % [st])
	var noted := false
	for e: Dictionary in lost.log:
		noted = noted or String(e.what) == "stall"
	ok(noted, "and the log has the stall")
	done()

## The result and the log carry what the design asks for.
func _check_result(r: Dictionary) -> void:
	var missing: Array = []
	for k: String in RESULT_KEYS:
		if not r.has(k):
			missing.append(k)
	ok(missing.is_empty(), "the result has every required field (missing: %s)" % [missing])
	ok(bool(r.get("automated", false)), "the result is labelled automated")
	ok(String(r.get("build", "")) != "", "the result names the build: %s" % r.get("build", ""))
	var log: Array = r.log
	var whats := {}
	var bad_entry := {}
	for e: Dictionary in log:
		whats[String(e.get("what", ""))] = true
		if bad_entry.is_empty() and not (e.has("tick") and e.has("t") and e.has("s") and e.has("what")):
			bad_entry = e
	ok(not log.is_empty() and bad_entry.is_empty(), "every log entry has tick, t, s and what (%d entries; first bad: %s)" % [log.size(), bad_entry])
	ok(whats.has("takeoff") and whats.has("landed") and whats.has("finish"), "the log has take-offs, landings and the finish: %s" % [whats.keys()])
	var takeoff := {}
	for e: Dictionary in log:
		if String(e.what) == "takeoff":
			takeoff = e
			break
	ok(takeoff.has("from") and takeoff.has("to") and takeoff.has("needs") and (takeoff.get("window", {}) as Dictionary).has("air"),
		"a take-off records where from, where to, what it needs and its window: %s" % [takeoff])
	ok(int(r.transfers) > 5, "it moved between vehicles: %d transfers" % int(r.transfers))
