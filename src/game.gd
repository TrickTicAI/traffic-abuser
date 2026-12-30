## The run: loads a course (a road with traffic), puts the player on the start
## vehicle, holds the world still until the first input, runs the timer, and
## ends the attempt on a death or at the finish. A retry rebuilds the traffic
## and the player in place: from the last checkpoint with the timer still
## running, or from the start with everything reset.
##
## Command line (after `--`):
##   --infinite=endless|redline    seeded run (use --seed=N)
##   --track=run|a|b|c    the First Run (default) or a developer fixture track
##   --level=<path>       a level of the level system (needs src/level/level_run.gd)
##   --difficulty=<name>  passed to the level system with --level
##   --bot=runner|careful|runner-safe|random|idle   let a bot play through the real input path
##   --seed=N             seed for the bot
##   --input=pad|kbm      with --bot on a level: the bot's hands are a gamepad (device 1:
##                        buttons, sticks, the right stick's look) or a keyboard and mouse,
##                        sending those devices' events for the bindings (src/bots/bot_input.gd)
##   --pad-device=N       the gamepad device id --input=pad sends as (default 1)
##   --teach              show and record the first level's teaching prompts on a bot's
##                        run too (src/teach.gd), into settings that are not saved
##   --preset=first|faster|fastest|loose   the movement numbers (src/tuning.gd). A bot
##                        runs on the default preset unless this names another;
##                        a person's run starts on their saved numbers, and
##                        this applies (and saves) the preset named
##   --seconds=N          quit after N seconds of game time
##   --quit-on-end        quit when the attempt ends (finish or death)
##   --bot-save           with --bot and --level: the bot's finish (and attempts) are
##                        written to the save, so a later start of the menus shows them
##                        (the release checks checks a saved finish this way). Only
##                        a save that bots made is written: a fresh one, which is marked
##                        "bot_save", or one marked before; a player's save is refused
##   --dev                keys 1, 2, 3 load the fixture tracks, 0 the First Run
##   --menus              open the menus (src/ui/app.tscn) instead of a run
##   --sound-review       play every mapped sound event once, then every voice line
##                        with a file, print the silent ids and quit (for review by ear)
##   --shop               open the loadout and shop screen before the run starts
##   --loadout=power,tool play with these equipped (any item id of AbilityData; for trying things out)
##   --coins=N            play on a scratch save with N coins (for trying the shop out; the real save is not touched)
## On quit a line `TA_RESULT {json}` reports what happened.
class_name Game
extends Node3D

signal attempt_ready                           # world rebuilt (traffic and player exist); after a level restart it waits for the first input
signal attempt_started                         # first input: traffic and the timer start on this tick
signal attempt_ended(outcome: String)          # "finish" or the death reason
signal checkpoint_reached(index: int, seconds: float)
signal finished(seconds: float, best_before: float)   # best_before is INF on a first finish
signal pause_changed(paused: bool)

enum State { READY, RUNNING, DEAD, FINISHED }

const START_INPUTS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "jump", "slide"]
const LEVEL_RUN_SCRIPT := "res://src/level/level_run.gd"   # the level system's course; the core does not depend on it
const TRIAL_SAVE := "user://progress-shop-trial.json"     # --coins plays on this, never on the real save
const RUN_OVERLAY_SCRIPT := "res://src/ui/run_overlay.gd"  # the menus' pause menu and settings over a run
const MENUS_SCENE := "res://src/ui/app.tscn"               # the menus' own start scene

var state := State.READY
var course: Node3D                 # a Course, or anything with its members (see src/course.gd)
var road: Road
var traffic: Traffic
var player: Player
var start_vehicle: Vehicle         # the vehicle the player was last put on
var camera: PlayerCamera
var hud: Hud
var feel: Feel                     # readability cues, sound, settings (reads the game, never changes it)
var abilities: Abilities           # the power, the tool and the pickup slot (one for the whole run)
var hands: Hands                   # the first-person hands under the camera (src/hands)
var ability_hud: AbilityHud
var teach: Teach                   # the first level's teaching prompts (src/teach.gd)
var shop: ShopScreen = null
## The saved progress (the level system's Progress): coins, owned items, the
## loadout. null plays with the starting loadout unless the course brings a
## save of its own (bots, tests, a run the menus host).
var progress: Object = null
## The coins and pickups of the course in play: the course's own (a track's),
## or the pickups a level of the level system lists (see _level_pickups).
var collectibles: Collectibles = null
## Set to play with this loadout whatever is saved ({"ability": id, "tool": id}).
var loadout_override := {}
var bot: Node = null
var look: Look = null              # sky, light, weather, the road's surface and the scenery (src/look)
var run_ticks := 0                 # physics ticks the attempt has run (not counted while dead or paused)
var run_time := 0.0                # the level timer (game seconds)
var player_s := 0.0                # the player's distance along the road
var attempts := 0
var deaths := 0
var outcome := ""
var restart_ticks := -1            # physics ticks the last restart took until control (0: same tick)
var automated := false
var bot_save := false              # --bot-save: a bot's run may write a bot-made save (see the list above)
var paused := false
var checkpoint := 0                # the last checkpoint reached in this attempt (0: none)
var splits := {}                   # checkpoint index -> run_time when it was reached
var challenge := {}
var best_times := {}               # course id -> best finish time this session (seconds)
var dev := false
var hosted := false                # set before adding Game to the tree: a menu shell loads the course itself
var last_restart := ""             # "retry" (R) or "level" (Backspace): which key the last restart came from
## True while the menus' loading screen builds the course (src/ui/level_loader.gd):
## the world stays still, no input starts the run, the clocks stay at zero and
## attempt_ready waits for finish_loading().
var loading := false
## Set by a menu shell: called with (path, difficulty) when a level must be
## built again (the movement numbers changed), in place of load_level().
var rebuild := Callable()

var _limit_seconds := 0.0
var _quit_on_end := false
var _total_ticks := 0
var _ended_ticks := 0
var _quitting := false
var _best_numbers := ""            # the tuning line the best times were run with
var _level_path := ""              # the level in play ("" on a hand-built track)...
var _level_difficulty := ""
var _level_numbers := ""           # ...and the movement numbers it was built for (LevelTuning.now())
var _checkpoint_abilities := {}    # Abilities.snapshot() at the last checkpoint reached
var _own_collectibles := false     # `collectibles` was made here: this game ticks and restarts it
var _level_magnet := LevelCoinMagnet.new()
var _ready_waiting := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Tuning.use(Tuning.shared())             # a person's own numbers; a bot's are chosen below
	Controls.install()
	InputGlyphs.watch(get_tree())
	if GameSettings.shared().has_method("apply_bindings"):
		GameSettings.shared().call("apply_bindings")
	GameSettings.shared().changed.connect(_apply_input_modes)
	hud = Hud.new()
	add_child(hud)
	camera = PlayerCamera.new()
	add_child(camera)
	camera.make_current()
	feel = Feel.new()
	feel.name = "Feel"
	add_child(feel)
	feel.attach(self)
	abilities = Abilities.new()
	add_child(abilities)
	pause_changed.connect(abilities.set_world_paused)
	hands = Hands.install(camera, abilities)
	ability_hud = AbilityHud.new()
	ability_hud.abilities = abilities
	hud.add_child(ability_hud)
	teach = Teach.new()
	add_child(teach)
	teach.attach(self)
	var args := _args()
	# The world's look (src/look): --look=off (or --look-plain beside a preview) gives the plain grey one, --quality=low|medium|high
	# overrides the setting. A bot's run and a look preview use the default settings.
	look = Look.install(self, "off" if (String(args.get("look", "")) == "off" or args.has("look-plain")) else "", String(args.get("quality", "")),
		args.has("bot") or args.has("look") or args.has("look-plain") or args.has("sound-review"))
	if hosted:
		return
	if args.has("menus") and ResourceLoader.exists(MENUS_SCENE):
		get_tree().change_scene_to_file.call_deferred(MENUS_SCENE)
		return
	_limit_seconds = float(args.get("seconds", "0"))
	_quit_on_end = args.has("quit-on-end")
	dev = args.has("dev")
	if args.has("bot"):
		automated = true
		bot_save = args.has("bot-save")
		# Bots never read the saved numbers (the rule GameSettings has too).
		Tuning.use(Tuning.of(String(args.get("preset", Tuning.DEFAULT))))
	elif args.has("preset"):
		Tuning.shared().apply_preset(String(args.preset))
	if not automated and ResourceLoader.exists(RUN_OVERLAY_SCRIPT):
		# The menus' pause menu and settings screen replace the feel layer's own.
		(load(RUN_OVERLAY_SCRIPT) as Script).call("install", self)
	if args.has("loadout"):
		var ids := String(args.loadout).split(",")
		loadout_override = {"ability": ids[0], "tool": ids[1] if ids.size() > 1 else String(AbilityData.START_LOADOUT.tool)}
	if not automated and DisplayServer.get_name() != "headless":
		progress = AbilityShop.open_progress(TRIAL_SAVE if args.has("coins") else "")
		if args.has("coins"):
			progress.data.coins = int(args.coins)
		shop = ShopScreen.install(self, progress)
		shop.closed.connect(_on_shop_closed)
	if args.get("infinite", "") in InfinitePlan.MODES:
		var kits := InfinitePlan.KITS.keys() if automated else InfinitePlan.unlocked(UiData.open())
		load_course(InfiniteRun.new(args.infinite, int(args.get("seed", "1")), kits))
	elif args.has("level") and ResourceLoader.exists(LEVEL_RUN_SCRIPT):
		load_level(String(args.level), String(args.get("difficulty", "")))
	else:
		load_track(String(args.get("track", Tracks.DEFAULT)))
	if args.has("bot"):
		set_bot(String(args.bot), int(args.get("seed", "1")))
	if args.has("teach"):
		teach.forced = true
		teach.settings = GameSettings.new()
	if args.has("sound-review"):
		automated = true
		feel.sounds.enabled = false
		feel.audio.music.stop()
		feel.audio.start_review(_quit)
	if args.has("shop") and shop != null:
		shop.open.call_deferred()
	if String(args.get("look", "")) in ["fly", "stills"]:
		automated = true
		LookPreview.start(self, args)
	if DisplayServer.get_name() != "headless" and not automated:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

static func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else ""
	return out

## Let a bot play: "runner" finishes courses, "random" presses things, "idle"
## never touches the controls. All of them drive the real input path.
func set_bot(kind: String, seed_value := 1) -> void:
	if bot != null:
		bot.queue_free()
		bot = null
	Bots.release_all()
	automated = kind != ""
	var overlay := get_node_or_null("RunOverlay")
	if overlay != null:
		overlay.set("blocked", automated)      # no pause menu over a bot's run
	if kind == "":
		return
	bot = Bots.create(kind, self, seed_value)
	var args := _args()
	if args.has("input") and "input" in bot:
		bot.set("input", BotInput.new(String(args.input), int(args.get("pad-device", "1"))))
	elif args.has("input"):
		push_warning("--input needs a level's bot (--level with --bot=runner): this bot presses the actions")
	add_child(bot)

## Load the First Run ("run") or a fixture track ("a", "b", "c").
func load_track(id: String) -> void:
	Steps.run_all(track_steps(id))

## Load a level of the level system (its LevelRun.open(path, difficulty)).
func load_level(path: String, difficulty := "") -> void:
	Steps.run_all(level_steps(path, difficulty))

## Run a course from its start. Game takes the node as its child.
func load_course(p_course: Node3D) -> void:
	Steps.run_all(course_steps(p_course))

## load_track(), load_level() and load_course() in steps (see Steps), for the
## menus' loading screen (src/ui/level_loader.gd), which runs a few each frame
## with `loading` set. Every other caller runs them at once.
func track_steps(id: String) -> Array:
	return [_open_track.bind(id)]

func level_steps(path: String, difficulty := "") -> Array:
	return [_open_level.bind(path, difficulty)]

func course_steps(p_course: Node3D) -> Array:
	return [_add_course.bind(p_course)]

func _open_track(id: String) -> Array:
	_level_path = ""
	return course_steps(TrackCourse.open(id))

func _open_level(path: String, difficulty: String) -> Array:
	_level_path = path
	_level_difficulty = difficulty
	_level_numbers = str(LevelTuning.now())
	var level_run: Script = load(LEVEL_RUN_SCRIPT)
	return course_steps(level_run.call("open", path, difficulty))

func _add_course(p_course: Node3D) -> Array:
	PhysicsServer3D.set_active(false)
	if course != null:
		course.queue_free()
	if player != null and is_instance_valid(player):
		player.queue_free()
	player = null
	course = p_course
	if course is LevelRun:
		(course as LevelRun).challenge = challenge
	course.name = "Course"
	add_child(course, true)
	var steps: Array = course.call("build_steps", self) if course.has_method("build_steps") else [Callable(course, "build").bind(self)]
	steps.append(_dress_course)
	return steps

func _dress_course() -> Array:
	road = course.get("road")
	var steps := look.dress_steps(course)
	steps.append(_course_ready)
	return steps

func _course_ready() -> void:
	if challenge.get("mode") == "mirror":
		Challenge.reflect_signs(self)
	abilities.world_pace = course.plan.pace if course is LevelRun else 1.0
	collectibles = course.get("collectibles") as Collectibles
	_own_collectibles = collectibles == null
	if _own_collectibles:
		collectibles = _level_pickups()
	if progress != null and "progress" in course and course.get("progress") == null:
		course.set("progress", progress)          # one save for the run and the shop
	course.connect("checkpoint_reached", _on_checkpoint)
	course.connect("finished", _on_course_finished)
	course.connect("failed", _on_course_failed)
	restart_level()

## Back to the start of the course: fresh traffic, the timer at zero, and the
## world held still until the first input.
func restart_level() -> void:
	last_restart = "level"
	if _level_path != "" and _level_numbers != str(LevelTuning.now()):
		# The movement numbers changed since this level was built (a preset
		# or a slider of the Tuning page): build it again for them, behind the
		# menus' loading screen when they host the run.
		if rebuild.is_valid():
			rebuild.call(_level_path, _level_difficulty)
		else:
			load_level(_level_path, _level_difficulty)
		return
	_place(0, true)

## Instant retry. From the last checkpoint with the timer still running; from
## the start when no checkpoint was reached or the run is not under way.
func restart() -> void:
	last_restart = "retry"
	var section := int(course.get("restart_section"))
	if course is LevelRun and not (course as LevelRun).plan.checkpoints.has(section):
		section = 0
	if section <= 0 or state == State.READY or state == State.FINISHED:
		_place(0, true)
	else:
		_place(section, false)

func _place(section: int, fresh: bool) -> void:
	var began := Engine.get_physics_frames()
	if fresh:
		PhysicsServer3D.set_active(false)
	if player != null and is_instance_valid(player):
		player.queue_free()
	start_vehicle = course.call("place", section)
	traffic = course.get("traffic")
	player = Player.new()
	player.name = "Player"
	add_child(player, true)
	var local: Variant = course.get("start_local")
	if not (local is Vector3 and (local as Vector3).is_finite()):
		local = start_vehicle.stand_point()
	var at: Vector3 = start_vehicle.global_transform * ((local as Vector3) + Vector3.UP * 0.01)
	player.global_position = at            # the spawn: the only time a position is set
	player.linear_velocity = start_vehicle.velocity_at(at)
	player.reset_physics_interpolation()
	player.died.connect(_on_died)
	_apply_input_modes()
	if course is LevelRun or course is InfiniteRun:
		course.prepare_player(player)
	abilities.bind(player, self)
	if fresh:
		apply_loadout()
		_checkpoint_abilities = {}
	elif not _checkpoint_abilities.is_empty():
		abilities.restore(_checkpoint_abilities)
	if _own_collectibles and collectibles != null:
		collectibles.restart(fresh)
	_level_magnet.reset()
	ability_hud.collectibles = collectibles
	player_s = road.track_s(at, start_vehicle.s)
	player.kill_height = road.path.point(player_s).y - float(course.get("kill_depth"))
	camera.attach(player, road.path.heading(player_s))
	outcome = ""
	attempts += 1
	if paused:
		paused = false
		pause_changed.emit(false)
	_ended_ticks = 0
	if fresh:
		state = State.READY
		run_ticks = 0
		run_time = 0.0
		checkpoint = 0
		splits.clear()
	else:
		checkpoint = section
		state = State.RUNNING
		PhysicsServer3D.set_active(true)
	_show_checkpoints()
	restart_ticks = Engine.get_physics_frames() - began
	_refresh_hud()
	if loading:
		_ready_waiting = true          # finish_loading() says it once the level is on screen
	else:
		attempt_ready.emit()

## Hold or toggle for the slide and the grab: the player's settings on a
## person's run; a bot's run keeps the default (hold), as it keeps every other
## default (GameSettings' rule for automated runs).
func _apply_input_modes() -> void:
	if player == null or automated:
		return
	var s := GameSettings.shared()
	player.slide_toggle = s.slide_mode == "toggle"
	player.grab_toggle = s.grab_mode == "toggle"

## The loading screen is gone and the level is on screen: from now on the
## first input starts the run (and its clocks), and the attempt is ready.
func finish_loading() -> void:
	if not loading:
		return
	loading = false
	if _ready_waiting:
		_ready_waiting = false
		attempt_ready.emit()

## The saved progress in use: the course's own when it brings one (the level
## system's LevelRun does), else this game's.
func saved_progress() -> Object:
	var own: Variant = course.get("progress") if course != null else null
	return own if own is Object else progress

## A level of the level system lists its pickups (def.data.pickups: id, kind,
## at, side, height) and leaves the world objects to the ability system.
func _level_pickups() -> Collectibles:
	var def: Variant = course.get("def")
	var data: Variant = (def as Object).get("data") if def is Object else null
	if not data is Dictionary or not (data as Dictionary).get("pickups") is Array or ((data as Dictionary).pickups as Array).is_empty():
		return null
	var c := Collectibles.new()
	course.add_child(c)
	for p: Dictionary in (data as Dictionary).pickups:
		if AbilityData.PICKUPS.has(String(p.get("kind", ""))):
			var f := road.frame(float(p.at), float(p.get("side", 0.0)))
			c.add_pickup(String(p.id), String(p.kind), f.origin + f.basis.y * float(p.get("height", 1.0)))
	return c

## Equip what the save says (or `loadout_override`) and make everything
## ready: the start of an attempt from the level's beginning.
func apply_loadout() -> void:
	var l: Dictionary = loadout_override if not loadout_override.is_empty() else AbilityShop.loadout(saved_progress())
	abilities.equip(String(l.get("ability", "")), String(l.get("tool", "")))

func _on_shop_closed() -> void:
	if state == State.READY:
		apply_loadout()                # before the first input the new loadout is in effect at once

func _physics_process(dt: float) -> void:
	if loading:
		return                         # nothing runs and nothing counts while the level is still being built
	_total_ticks += 1
	if paused:
		return
	if state == State.READY:
		for action in START_INPUTS:
			if Input.is_action_pressed(action):
				_begin()
				break
	if state == State.RUNNING:
		run_ticks += 1
		run_time = float(run_ticks) * dt
		player_s = road.track_s(player.global_position, player_s)
		player.kill_height = road.path.point(player_s).y - float(course.get("kill_depth"))
		course.call("tick", player, dt)
		if _own_collectibles and collectibles != null:
			collectibles.tick(player, abilities, dt)
		_level_magnet.tick(course, player, abilities, dt)
	if state == State.DEAD or state == State.FINISHED:
		_ended_ticks += 1
	if _limit_seconds > 0.0 and float(_total_ticks) * dt >= _limit_seconds:
		_quit()
	elif _quit_on_end and _ended_ticks > 60:
		_quit()

func _begin() -> void:
	apply_loadout()                    # the save may have been handed to the course after the world was built (the menus do that)
	state = State.RUNNING
	PhysicsServer3D.set_active(not paused)
	course.call("begin")
	attempt_started.emit()

## Pause or resume the run: the world and the timer stop, the camera still
## looks around. A pause menu calls this; nothing else should stop the physics.
func set_paused(on: bool) -> void:
	if paused == on:
		return
	paused = on
	PhysicsServer3D.set_active(state != State.READY and not paused)
	pause_changed.emit(paused)

func _end(new_state: State, what: String) -> void:
	state = new_state
	outcome = what
	if new_state == State.DEAD:
		deaths += 1
		if course is InfiniteRun:
			(course as InfiniteRun).end_run()
	else:
		# Over the line: nothing that happens now can take the finish away.
		player.controls_enabled = false
		player.immortal = true
		# A best time belongs to the numbers it was run with: other numbers start again.
		var numbers := player.tuning.line()
		if numbers != _best_numbers:
			_best_numbers = numbers
			best_times.clear()
		var key := String(course.get("id"))
		if course is LevelRun:
			key += "/" + course.difficulty
		var best: float = best_times.get(key, INF)
		best_times[key] = minf(best, run_time)
		finished.emit(run_time, best)
	_ended_ticks = 0
	attempt_ended.emit(what)

func _on_died(reason: String) -> void:
	if state == State.RUNNING or state == State.READY:
		_end(State.DEAD, reason)

## Section ids drive the formation and split records. Players count only
## the checkpoints enabled on this difficulty (e.g. skip Easy-only lines).
func _show_checkpoints() -> void:
	if course is LevelRun:
		var level := course as LevelRun
		var lines := level.plan.checkpoints
		hud.show_checkpoints(lines.find(checkpoint), lines.size() - 1, level.difficulty == "brutal", level.difficulty == LevelCatalog.EXTREME)
	elif course is TrackCourse:
		var count := (course as TrackCourse).sections() - 1
		hud.show_checkpoints(checkpoint, count if count > 0 else -1)
	else:
		hud.show_checkpoints(0, -1)

func _on_checkpoint(index: int, _seconds: float) -> void:
	if state != State.RUNNING or index <= checkpoint:
		return
	checkpoint = index
	splits[index] = run_time
	_checkpoint_abilities = abilities.snapshot()
	if collectibles != null:
		collectibles.checkpoint()
	_show_checkpoints()
	checkpoint_reached.emit(index, run_time)

func _on_course_finished(_seconds: float) -> void:
	if state == State.RUNNING and player.alive:
		_end(State.FINISHED, "finish")

func _on_course_failed(reason: String) -> void:
	if state == State.RUNNING:
		player.die(reason, true)

func _unhandled_input(event: InputEvent) -> void:
	if loading:
		return
	if event.is_action_pressed("restart"):
		restart()
	elif event.is_action_pressed("restart_level"):
		restart_level()
	elif dev and event.is_action_pressed("track_1"):
		load_track("a")
	elif dev and event.is_action_pressed("track_2"):
		load_track("b")
	elif dev and event.is_action_pressed("track_3"):
		load_track("c")
	elif dev and event.is_action_pressed("track_0"):
		load_track(Tracks.DEFAULT)
	elif event.is_action_pressed("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event is InputEventMouseButton and event.pressed and not automated and not paused and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_dt: float) -> void:
	_refresh_hud()

func _refresh_hud() -> void:
	if player == null or not is_instance_valid(player) or course == null:
		return
	hud.show_run(run_time, player.surface_speed, Vector2(player.linear_velocity.x, player.linear_velocity.z).length(), player.flow, String(course.get("title")), automated, player.tuning.title())
	# The player's own bindings on the device in use (InputGlyphs): a gamepad
	# shows its buttons from the first press on it.
	var keys := InputGlyphs.fill("{move} run   {jump} jump (again in the air: double jump; at a truck's side: wall kick)   {slide} slide")
	var retry := InputGlyphs.fill(InputGlyphs.text("{restart} retry   {restart_level} restart the run   {pause} settings", "{restart} retry   {pause} pause menu"))
	if OS.has_feature("web") and not InputGlyphs.is_pad():
		# Ctrl+W closes the tab and pointer lock can take Escape (Controls).
		keys = "Click to look   WASD run   Space jump twice   C slide   Shift ability"
		retry = "R retry   Backspace restart   P pause"
	match state:
		State.READY:
			hud.show_state("", "Move to start.   " + keys + "   " + retry)
		State.RUNNING:
			hud.show_state("", "")
		State.DEAD:
			hud.show_state({"road": "ROAD", "fell": "FELL", "crushed": "CRUSHED"}.get(outcome, outcome.to_upper()), retry)
		State.FINISHED:
			hud.show_state("FINISH  %.2f s   %s" % [run_time, player.tuning.title().to_upper()], retry)
	if course is InfiniteRun:
		(course as InfiniteRun).display(hud)

func result() -> Dictionary:
	return {
		"track": String(course.get("id")), "state": State.keys()[state], "outcome": outcome, "seconds": snappedf(run_time, 0.001),
		"preset": Tuning.active().label(), "tuning": Tuning.active().values(),
		"s": snappedf(player_s, 0.1), "finish_s": float(course.get("finish_s")), "attempts": attempts, "deaths": deaths,
		"checkpoint": checkpoint, "splits": splits, "automated": automated, "stats": player.stats if player != null else {},
		"bot": bot.call("result") if bot != null and is_instance_valid(bot) and bot.has_method("result") else {},
		"abilities": abilities.result() if abilities != null else {},
		"collected": collectibles.result() if collectibles != null and is_instance_valid(collectibles) else {},
		"look": look.report() if look != null else {},
		"input": _bot_input_report(),
		"teach": teach.log if teach != null else [],
	}

## With --input: the device the bot played on and the events it sent by kind.
func _bot_input_report() -> Dictionary:
	var input: Variant = bot.get("input") if bot != null and is_instance_valid(bot) and "input" in bot else null
	if not input is BotInput:
		return {}
	return {"mode": (input as BotInput).mode, "device": (input as BotInput).device, "sent": (input as BotInput).sent}

func _quit() -> void:
	if _quitting:
		return
	_quitting = true
	print("TA_RESULT " + JSON.stringify(result()))
	PhysicsServer3D.set_active(true)
	# A sound still playing at exit is reported as a leaked resource: silence
	# the feel layer and let the audio server let go before quitting.
	if is_instance_valid(feel):
		feel.process_mode = Node.PROCESS_MODE_DISABLED
		var audio: Variant = feel.get("audio")
		if audio is Audio:
			(audio as Audio).stop_all()           # a landing during these frames must not start a new sound
	for p in find_children("*", "AudioStreamPlayer", true, false) + find_children("*", "AudioStreamPlayer3D", true, false):
		p.call("stop")
		p.set("stream", null)
	# The audio thread lets go of a stopped sound at its next mixes, on its own
	# clock, however fast frames go by: wait for three mixes (two seconds of
	# real time at most), then two frames for the server to drop them.
	var mixes := 0
	var last := AudioServer.get_time_since_last_mix()
	var until := Time.get_ticks_msec() + 2000
	while mixes < 3 and Time.get_ticks_msec() < until:
		await get_tree().process_frame
		var now := AudioServer.get_time_since_last_mix()
		if now < last:
			mixes += 1
		last = now
	for i in 2:
		await get_tree().process_frame
	get_tree().quit(0)
