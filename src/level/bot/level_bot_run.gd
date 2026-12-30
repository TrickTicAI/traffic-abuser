## Setting up a bot run in the real game, shared by tools/level/bot_run.gd and
## the tests: add a LevelBot to a Game that has a level loaded, or put the run
## at a checkpoint first.
class_name LevelBotRun
extends RefCounted

## A LevelBot playing `game`, seeded, with a profile. The run is labelled automated.
static func make_bot(game: Game, seed_value: int, p_profile := LevelBot.FAST) -> LevelBot:
	var bot := LevelBot.new()
	bot.name = "LevelBot"
	bot.rng.seed = seed_value
	bot.profile = p_profile
	bot.game = game
	game.automated = true
	game.bot = bot
	game.add_child(bot)
	return bot

## Begin the run and restart it at checkpoint section `section`, as a player
## who reached that checkpoint and pressed retry: the section's restart
## formation, the timer still running. Uses the movement key to begin, then
## Game.restart(); nothing else is touched.
static func place_at(tree: SceneTree, game: Game, section: int) -> void:
	Input.action_press("move_forward")
	var guard := 0
	while game.state != Game.State.RUNNING and guard < 30:
		await tree.physics_frame
		guard += 1
	Input.action_release("move_forward")
	(game.course as LevelRun).restart_section = section
	game.restart()
	await tree.physics_frame

## The index of the checkpoint section with id `section_id` in the loaded
## level's plan (for its difficulty), or -1 when it has none.
static func section_index(game: Game, section_id: String) -> int:
	var sections: Array = (game.course as LevelRun).plan.sections
	for i in sections.size():
		if String((sections[i] as Dictionary).get("id", "")) == section_id:
			return i
	return -1

## The bot kinds of the command line (--bot=runner, --bot=runner-safe) that a
## level run plays with a LevelBot, and the profile each one means.
const KINDS := {"runner": LevelBot.FAST, "runner-safe": LevelBot.SAFE}

## For LevelRun: when the game's bot is the placeholder that Game.set_bot made
## for "runner" or "runner-safe" (a node named "Bot_runner" or
## "Bot_runner-safe"), replace it with a LevelBot of that profile, seeded with
## `seed_value` (the --seed the game was given), and return it; otherwise
## return null and leave the game's bot alone. Call it once the level is
## loaded (the bot reads game.course on its first tick).
static func take_over(game: Game, seed_value := 1) -> LevelBot:
	var old: Node = game.bot
	if old == null or old is LevelBot:
		return null
	var kind := String(old.name).trim_prefix("Bot_")
	if not KINDS.has(kind):
		return null
	old.queue_free()
	game.bot = null
	var bot := make_bot(game, seed_value, String(KINDS[kind]))
	var args := Game._args()
	if args.has("input"):
		bot.input = BotInput.new(String(args.input), int(args.get("pad-device", "1")))      # --input=pad|kbm
	return bot
