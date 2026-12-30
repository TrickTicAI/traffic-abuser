## Bots that play through the real input path (Input actions and mouse-motion
## events), reading the game state to decide. They are for tests and for
## videos, and every run they make is labelled automated.
##   runner   finishes a course (takes the fastest ride it can reach)
##   careful  finishes a course without any fast transfer
##   runner-safe   the level system's bot on its safe line (levels only)
## On a level of the level system (a course that is not a TrackCourse),
## "runner" and "runner-safe" are that system's own LevelBot, which reads the
## level's plan; the core does not depend on it.
##   random   presses things at random (the stress test's fuzzer)
##   idle     never touches the movement keys (the passive ride)
class_name Bots

const LEVEL_BOT_SCRIPT := "res://src/level/bot/level_bot.gd"

static func create(kind: String, game: Game, seed_value := 1) -> Node:
	var bot: Node
	match kind:
		"random":
			bot = RandomBot.new()
			bot.rng.seed = seed_value
		"runner", "runner-safe":
			if game.course is LevelRun and (game.course as LevelRun).plan.arena != null:
				bot = ArenaBot.new()
				(bot as ArenaBot).rng.seed = seed_value
			elif game.course is InfiniteRun:
				bot = preload("res://src/infinite/infinite_bot.gd").new()
			elif game.course != null and not (game.course is TrackCourse) and ResourceLoader.exists(LEVEL_BOT_SCRIPT):
				bot = (load(LEVEL_BOT_SCRIPT) as GDScript).new()
				var rng: Variant = bot.get("rng")
				if rng is RandomNumberGenerator:
					(rng as RandomNumberGenerator).seed = seed_value
				if kind == "runner-safe":
					bot.set("profile", "safe")
			else:
				bot = RunnerBot.new()
				bot.careful = kind == "runner-safe"
		"careful":
			bot = RunnerBot.new()
			bot.careful = true
		_:
			bot = IdleBot.new()
	bot.set("game", game)
	bot.name = "Bot_" + kind
	return bot

## Press or release an action as an input event, the way a key does: the game
## hears it in _unhandled_input (jump, restart) and sees it held (movement).
static func press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	send(ev)

static func release(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = false
	send(ev)

## Feed a bot's input event through the real input path and hand it over now.
## Godot passes parsed events on once per drawn frame; a frame below 120 fps
## (the browser) holds several physics ticks, and a jump the bot timed to the
## tick would arrive up to that many ticks late. At one tick a frame (the
## headless tests' --fixed-fps 120) the game sees it before the same tick as
## before: the next one.
static func send(ev: InputEvent) -> void:
	sending = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	sending = false

## True while send() hands an event to the game. In the browser the camera
## takes mouse motion only once the player has clicked the play field (the
## pointer is captured); a bot never clicks, so its look counts while this is
## set (PlayerCamera._input). Without it the browser runner never turned.
static var sending := false

## Release every action a bot may hold.
static func release_all() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "jump", "slide", "restart"]:
		Input.action_release(action)
