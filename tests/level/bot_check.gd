## Shared by the bot tests (test_bot and test_bot_levels_0 .. _7): one
## automated run of the real game (main.tscn, the level loaded as a menu
## would, the bot pressing only input actions), and the rule a level's runs
## are judged by.
##
## These tests play what ships. The other level tests are written in the
## documents' units and pin the "first" movement preset (check.gd); a bot run
## here is on the game's default preset (Tuning.DEFAULT), pinned, so neither
## "first" nor a tuning saved on this machine is what gets played.
## TA_BOT_PRESET=first|faster|fastest|loose plays another preset.
##
## A level's runs (level_runs): Standard, the FAST profile, through the game's
## own --bot=runner path, on SEEDS (TA_BOT_SEEDS=1,2,3,4 plays others). Each
## must finish under the two-star time with at most MAX_RESTARTS restarts,
## and must never stall: a bot left alive with no way on is a failure of its
## own, named with the place, apart from a death. One more run plays for
## coins (the evidence command's filmed run): it must finish and not stall.
## Three runs a level keep a suite line under about five minutes on a loaded
## runner (the heaviest level, Double Decker, took 94 s a run on one).
##
## The levels are spread over SLOTS suite lines as the levels guard's are
## (levels_check.gd): a level's slot is its place in the sorted list of level
## scripts, modulo SLOTS. A new level needs no new line.
##
## TA_BOT_LOGS=<folder> writes each run's log there (diagnostics only).
##
## The physics is not assumed bit-identical across machines: each run is judged
## on finishing, its time against par and its restarts, never on exact ticks.
extends "res://tests/level/check.gd"

const SLOTS := 8
const PER_SLOT := 2
## A world whose levels have bot lines of their own is left out here (as in levels_check.gd).
const OWN_LINES := ["w2"]
## Standard seeds: the bot must beat two-star par on every one.
var SEEDS: Array = [1, 2]
## The seed of the run that plays for coins.
const COIN_SEED := 2
## The most checkpoint restarts a Standard run may use and still count.
const MAX_RESTARTS := 1
## Safety net per run (game seconds); no run that makes its way comes near it.
const LIMIT_SECONDS := 100.0
## Maximum fraction of a clean run spent barely moving relative to a roof.
## The booth queues on Toll deliberately include longer holds.
const SLOW_LIMIT := {
	"w1-01-clock-in": 0.32,
	"w1-02-fast-lane": 0.32,
	"w1-05-toll": 0.41,
	"w1-07-tanker-run": 0.31,
}

## A level held back from the build (LevelBuilder.hold_back(why): merged, but
## not yet passing at the shipped preset) is NOT played by these lines. It is
## the same flag that keeps it locked in the menus, so the two cannot differ
## (test_held_back checks the menus' side). The pull request that fixes the
## level removes the call; nothing else may be held back to make a line green.
const HELD_BACK_MOST := 1

## A member's initialiser so that it runs after check.gd's own pin (see there).
var shipped_preset := _pin_shipped()

static func _pin_shipped() -> Tuning:
	var named := OS.get_environment("TA_BOT_PRESET")
	if not Tuning.PRESETS.has(named):
		named = Tuning.DEFAULT
	OS.set_environment("TA_PRESET", named)
	return Tuning.pin(Tuning.of(named))

static func level_scripts(folder: String, into: Array[String]) -> void:
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() == "gd":
			into.append(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		if not OWN_LINES.has(d):
			level_scripts(folder.path_join(d), into)

## The suite line of one slot: every level in it, played.
func check_slot(slot: int) -> void:
	await process_frame
	if OS.get_environment("TA_BOT_SEEDS") != "":
		SEEDS = Array(OS.get_environment("TA_BOT_SEEDS").split(",")).map(func(x: String) -> int: return int(x))
	var paths: Array[String] = []
	level_scripts("res://levels", paths)
	paths.sort()        # paths are unique, so the order is fixed
	var mine: Array[String] = []
	for i in paths.size():
		if i % SLOTS == slot:
			mine.append(paths[i])
	print("levels found: %d; slot %d of %d plays %s on the %s preset, seeds %s" % [paths.size(), slot, SLOTS,
		mine.map(func(p: String) -> String: return p.get_file()), shipped_preset.preset, SEEDS])
	if slot == 0:
		ok(not paths.is_empty(), "there are levels under res://levels (%d)" % paths.size())
		ok(paths.size() <= SLOTS * PER_SLOT, "no slot holds more than %d levels (%d levels over %d slots); add slots when this fails" % [PER_SLOT, paths.size(), SLOTS])
		ok(shipped_preset.preset == Tuning.DEFAULT or OS.get_environment("TA_BOT_PRESET") != "",
			"the bot plays the game's default movement preset (%s)" % shipped_preset.preset)
		var held: Array = []
		for path in paths:
			if String(LevelBuilder.from_script(path).data.get("held_back", "")) != "":
				held.append(path.get_file())
		ok(held.size() <= HELD_BACK_MOST, "at most %d level is held back from the build to pass at the shipped preset later: %s" % [HELD_BACK_MOST, held])
	if mine.is_empty():
		ok(true, "no level falls in slot %d yet" % slot)
	for path in mine:
		var held_why := String(LevelBuilder.from_script(path).data.get("held_back", ""))
		if held_why != "":
			print("NOT PLAYED %s: held back from the build (locked in the menus). %s" % [path.get_file(), held_why])
			ok(true, "%s is held back from the build and not played" % path.get_file())
			continue
		await level_runs(path)
	done()

## Every run a real level must pass.
func level_runs(path: String) -> void:
	for s: int in SEEDS:
		var r := await play(path, "standard", s, LevelBot.FAST, "", true, 5, true)
		not_stalled(r, "%s standard seed %d" % [r.level, s])
		if path.begins_with("res://levels/w1/") and shipped_preset.preset == Tuning.DEFAULT:
			var idle_limit := 3 if SLOW_LIMIT.has(r.level) else 5
			ok(int(r.idle_ticks) < idle_limit * 120, "%s seed %d: longest standstill %.2f s on %s (under %d s)" % [
				r.level, s, float(r.idle_ticks) / 120.0, r.idle_roof, idle_limit])
			if SLOW_LIMIT.has(r.level):
				ok(float(r.slow_fraction) <= SLOW_LIMIT[r.level],
					"%s seed %d: %.1f%% of the run at or below 2 m/s on roofs" % [r.level, s, r.slow_fraction * 100.0])
		var par := float(r.get("par", 0.0))
		ok(bool(r.finished) and float(r.time) < par and int(r.restarts) <= MAX_RESTARTS,
			"%s standard seed %d: finished %s in %.2f s (two-star par %.1f), deaths %d, restarts %d" \
			% [r.level, s, r.finished, float(r.time), par, int(r.deaths), int(r.restarts)])
		ok((r.pickups_used as Array).is_empty(), "%s standard seed %d: a finish without a pickup (%d stars; the bot uses none unless told to)" % [r.level, s, int(r.stars)])
	var rich := await play(path, "standard", COIN_SEED, LevelBot.FAST, "", true, 5, true, true)
	not_stalled(rich, "%s played for coins" % rich.level)
	ok(bool(rich.finished) and bool(rich.plays_for_coins),
		"%s played for coins: finished %s in %.2f s with %d of %d coins, deaths %d" \
		% [rich.level, rich.finished, float(rich.time), int(rich.coins), int(rich.coins_in_level), int(rich.deaths)])

## A stall is its own failure: alive, the attempt running, no way on.
func not_stalled(r: Dictionary, label: String) -> void:
	var st: Dictionary = r.get("stall", {})
	ok(not bool(r.get("stalled", false)), "%s: the bot never stalls (alive with no way on)%s" % [label,
		"" if st.is_empty() else ": it stood at %.0f m on %s, furthest %.0f m, the finish is at %.0f m" \
		% [float(st.get("s", 0.0)), st.get("on", "?"), float(st.get("furthest", 0.0)), float(st.get("finish", 0.0))]])

## One automated run: a fresh game with `path` loaded, optionally restarted at
## checkpoint `checkpoint`, played by a LevelBot until it finishes, stops, or
## LIMIT_SECONDS pass. Returns the bot's result() plus "log", "stopped" and
## "preset". A bot that stalls (alive, no further along the road for
## LevelBot.STALL_AFTER seconds) stops there, so the run ends then.
func play(path: String, difficulty: String, seed_value: int, profile := LevelBot.FAST, checkpoint := "",
		ducks := true, max_restarts := 5, via_hook := false, for_coins := false, for_pickups := false) -> Dictionary:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(path, difficulty)
	# These runs are played with the level's scenery on (src/look): a finish here is a finish with it.
	if game.look == null or game.look.built == null:
		ok(false, "%s is played without its scenery" % path.get_file())
	if checkpoint != "":
		var section := LevelBotRun.section_index(game, checkpoint)
		ok(section > 0, "%s has the checkpoint %s on %s" % [path.get_file(), checkpoint, difficulty])
		await LevelBotRun.place_at(self, game, section)
	var bot: LevelBot
	if via_hook:
		# The command line's way: on a loaded level Game.set_bot("runner") makes the level's own bot
		# (were the level loaded after the bot, LevelRun would swap the core's placeholder for it).
		game.set_bot("runner" if profile == LevelBot.FAST else "runner-safe", seed_value)
		bot = game.bot as LevelBot
		if bot == null:
			bot = LevelBotRun.take_over(game, seed_value)
		ok(bot != null and game.bot == bot and bot.profile == profile, "--bot=%s becomes a LevelBot (%s)" % [
			"runner" if profile == LevelBot.FAST else "runner-safe", profile])
	else:
		bot = LevelBotRun.make_bot(game, seed_value, profile)
	bot.ducks = ducks
	bot.coins = for_coins
	bot.pickups = for_pickups
	bot.max_restarts = max_restarts
	var limit := int(LIMIT_SECONDS * 120.0)
	# A truck can keep making progress on the road while the player has
	# nothing to do. Count consecutive physics ticks at rest on one roof.
	var slow_ticks := 0
	var idle := 0
	var longest := 0
	var previous: Vehicle
	var roof := "-"
	var ticks := 0
	while ticks < limit and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		var player := game.player
		var riding := player.alive and player.on_ground and player.ground is Vehicle
		if riding and player.surface_speed <= 2.0:
			slow_ticks += 1
		if riding and player.surface_speed <= 0.5:
			idle = idle + 1 if player.ground == previous else 1
			previous = player.ground
			if idle > longest:
				longest = idle
				roof = str(previous.get_meta("plan_id", previous.name))
		else:
			idle = 0
			previous = null
	var r := bot.result()
	r.slow_fraction = float(slow_ticks) / maxi(ticks, 1)
	r.idle_ticks = longest
	r.idle_roof = roof
	var score := (game.course as LevelRun).score
	r.points = score.score
	r.taken = score.coins
	r.loadout = [game.abilities.ability, game.abilities.tool]
	r.hazard_delay = (game.course as LevelRun).sim.hazard_delay
	r.log = bot.log
	r.stopped = bot.stopped
	r.preset = shipped_preset.preset
	print("  run %s %s seed %d %s%s: %s" % [path.get_file(), difficulty, seed_value, profile,
		" from " + checkpoint if checkpoint != "" else "", JSON.stringify(_brief(r))])
	var dir := OS.get_environment("TA_BOT_LOGS")
	if dir != "":
		# Diagnostics on request: each run's whole log, one JSON line per entry.
		var f := FileAccess.open("%s/%s-%s-%d-%s%s.jsonl" % [dir, path.get_file().get_basename(), difficulty, seed_value, profile,
			"-" + checkpoint if checkpoint != "" else ("" if ducks else "-noduck")], FileAccess.WRITE)
		if f != null:
			for e: Dictionary in bot.log:
				f.store_line(JSON.stringify(e))
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame
	return r

func _brief(r: Dictionary) -> Dictionary:
	var out := {}
	for k: String in ["finished", "time", "fast", "par", "stars", "points", "taken", "loadout", "deaths", "restarts", "transfers", "stopped", "stalled", "preset", "pickups_taken", "pickups_used"]:
		out[k] = r.get(k)
	if bool(r.get("stalled", false)):
		out.stall = r.stall
	if not (r.first_death as Dictionary).is_empty():
		out.first_death = r.first_death
	return out
