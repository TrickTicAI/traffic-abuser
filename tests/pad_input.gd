## the gamepad: any connected controller plays, a
## whole level is played with gamepad events only, and every key the game
## shows switches to the gamepad's button names when a pad is in use (and back
## at the next key press). Every event goes through Input.parse_input_event,
## as a real controller's does; nothing waits on a clock.
##
##   1. Every gamepad binding is for all devices: a button on controller 3 and
##      the right stick of controller 2 reach the game.
##   2. Level 1-1 Clock In, start to finish, played by the level's bot through
##      BotInput on controller 1: the left stick moves, the right stick looks
##      (the road turns by more than 150 degrees), A jumps (and double jumps),
##      B slides when the bot slides, Back restarts; no key, mouse or action
##      event is sent. The teaching prompts are on (forced, into settings that
##      are not saved): they and the HUD name the pad's buttons, and switch to
##      the keys at the next key press.
##   3. A lab on controller 2 for what 1-1 does not ask of the bot: the grab
##      of a truck's back and the climb over it (A), the slide held (B) and
##      toggled, the grab toggled, and the powers (X Air Dash, LT Slow Motion).
extends SceneTree

const L1 := "res://levels/w1/01_clock_in.gd"
const LIMIT_TICKS := 100 * 120

var check := Check.new("pad_input")

func _initialize() -> void:
	await process_frame
	Tuning.pin(Tuning.of(Tuning.DEFAULT))
	await _any_controller()
	await _level_run()
	await _lab()
	check.finish(self)

# --- 1. any controller ---------------------------------------------------------------

func _any_controller() -> void:
	Controls.install()
	Bindings.setup(GameSettings.new())
	InputGlyphs.watch(self)
	var fixed: Array[String] = []
	for a: String in InputMap.get_actions():
		if a.begins_with("ui_"):
			continue
		for e: InputEvent in InputMap.action_get_events(a):
			if (e is InputEventJoypadButton or e is InputEventJoypadMotion) and e.device != -1:
				fixed.append("%s: %s on device %d" % [a, e.as_text(), e.device])
	check.ok("every gamepad binding of every game action is for all controllers (device -1)", fixed.is_empty(), str(fixed))
	_pad_button(3, JOY_BUTTON_A, true)
	await process_frame
	check.ok("A on controller 3 is jump", Input.is_action_pressed("jump"))
	_pad_button(3, JOY_BUTTON_A, false)
	_pad_axis(2, JOY_AXIS_RIGHT_X, 0.8)
	await process_frame
	check.close("the right stick of controller 2 turns the view (PlayerCamera.look_stick)", PlayerCamera.look_stick().x, 0.8, 0.01)
	_pad_axis(2, JOY_AXIS_RIGHT_X, 0.0)
	await process_frame
	check.ok("a pad press says the pad is in use", InputGlyphs.device == InputGlyphs.PAD)
	check.ok("the names a pad player reads: A jump, B slide, X power, LT tool, Y pickup, L-stick, R-stick",
		InputGlyphs.key("jump") == "A" and InputGlyphs.key("slide") == "B" and InputGlyphs.cap("ability") == "X"
		and InputGlyphs.cap("tool") == "LT" and AbilityHud.key_cap("pickup") == "Y" and InputGlyphs.move() == "L-stick" and InputGlyphs.look() == "R-stick",
		InputGlyphs.fill("{jump} {slide} {ability} {tool} {use_pickup} {move} {look}"))
	await _key(KEY_W)
	check.ok("a key press switches back: Space, Ctrl, SHIFT, RMB, Q, WASD, Mouse",
		InputGlyphs.device == InputGlyphs.KBM and InputGlyphs.key("jump") == "Space" and InputGlyphs.key("slide") == "Ctrl"
		and AbilityHud.key_cap("ability") == "SHIFT" and AbilityHud.key_cap("tool") == "RMB" and AbilityHud.key_cap("pickup") == "Q"
		and InputGlyphs.move() == "WASD" and InputGlyphs.look() == "Mouse",
		InputGlyphs.fill("{jump} {slide} {ability} {tool} {use_pickup} {move} {look}"))
	var small := InputEventJoypadMotion.new()
	small.device = 1
	small.axis = JOY_AXIS_LEFT_X
	small.axis_value = 0.2
	Input.parse_input_event(small)
	await process_frame
	check.ok("a resting stick's drift does not switch to the pad", InputGlyphs.device == InputGlyphs.KBM)
	small.axis_value = 0.0
	Input.parse_input_event(small)
	var hint := Ui.hints("Enter: select", "A: select")
	root.add_child(hint)
	var kbm_text := hint.text
	_pad_button(1, JOY_BUTTON_B, true)
	await process_frame
	_pad_button(1, JOY_BUTTON_B, false)
	var pad_text := hint.text
	await _key(KEY_DOWN)
	check.ok("a menu footer follows the device: %s / %s / %s" % [kbm_text, pad_text, hint.text], kbm_text == "Enter: select" and pad_text == "A: select" and hint.text == "Enter: select")
	hint.queue_free()

# --- 2. a whole level on a gamepad --------------------------------------------------

func _level_run() -> void:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(L1, "standard")
	game.teach.forced = true
	var taught := GameSettings.new()
	game.teach.settings = taught
	# Before the first move: a press of the pad's D-pad (no start input) and
	# the hint before the run names the pad.
	_pad_button(1, JOY_BUTTON_DPAD_UP, true)
	await process_frame
	_pad_button(1, JOY_BUTTON_DPAD_UP, false)
	await process_frame
	await process_frame
	var ready_hint := game.hud.hint_box.text if game.state == Game.State.READY else "(the run began: %s)" % Game.State.keys()[game.state]
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	var hands := BotInput.new(BotInput.PAD, 1)
	bot.input = hands
	var running_caps := ""
	var strip_names: Array[String] = []
	var yaw_from := game.camera.yaw
	var turned := 0.0
	var last_yaw := yaw_from
	var stick_ticks := 0
	var ticks := 0
	var devices := {}
	var prompt_seen := ""
	while ticks < LIMIT_TICKS and not bot.stopped and game.state != Game.State.FINISHED:
		await physics_frame
		ticks += 1
		devices[InputGlyphs.device] = true
		if game.state == Game.State.RUNNING and running_caps == "":
			running_caps = "%s %s %s" % [AbilityHud.key_cap("ability"), AbilityHud.key_cap("tool"), AbilityHud.key_cap("pickup")]
			strip_names = DeathStrip.restart_names()
		if game.hud.prompt_text != "" and prompt_seen == "":
			prompt_seen = game.hud.prompt_text
		if absf(PlayerCamera.look_stick().x) > PlayerCamera.STICK_DEADZONE:
			stick_ticks += 1
		turned += absf(wrapf(game.camera.yaw - last_yaw, -PI, PI))
		last_yaw = game.camera.yaw
	var r := bot.result()
	var stats: Dictionary = game.player.stats
	print("  run: %s  sent %s  stats %s  turned %.2f rad, %d ticks of right stick" % [JSON.stringify({"finished": r.finished, "time": r.time, "deaths": r.deaths, "restarts": r.restarts}),
		hands.sent, stats, turned, stick_ticks])
	check.ok("1-1 Clock In played start to finish on controller 1: finished in %.2f s, deaths %d" % [float(r.time), int(r.deaths)],
		bool(r.finished) and game.state == Game.State.FINISHED)
	check.ok("only gamepad events were sent (buttons %d, stick and trigger moves %d; no key, mouse or action event)" % [hands.sent.pad_button, hands.sent.pad_axis],
		int(hands.sent.pad_button) > 0 and int(hands.sent.pad_axis) > 0 and int(hands.sent.key) == 0 and int(hands.sent.mouse_button) == 0 and int(hands.sent.mouse_motion) == 0,
		str(hands.sent))
	check.ok("moved with the left stick, jumped with A (%d jumps, %d double jumps)" % [int(stats.jumps), int(stats.double_jumps)],
		int(stats.jumps) >= 10 and int(stats.double_jumps) >= 1 and float(r.get("transfers", 0)) >= 10)
	check.ok("looked with the right stick: the view turned %.0f degrees in all, %d ticks of stick" % [rad_to_deg(turned), stick_ticks], turned > deg_to_rad(150.0) and stick_ticks > 30)
	check.ok("the pad was the device in use all run long", devices.keys() == [InputGlyphs.PAD], str(devices.keys()))
	check.ok("before the first move the HUD's hint names the pad: %s" % ready_hint, ready_hint.contains("L-stick run") and ready_hint.contains("A jump") and ready_hint.contains("B slide") and ready_hint.contains("Back retry"))
	check.ok("the ability tiles show X, LT and Y: %s" % running_caps, running_caps == "X LT Y")
	check.ok("the failure strip names Back and the pause menu: %s" % [strip_names], strip_names == ["Back", "Pause menu"])
	var first: Dictionary = game.teach.log[0] if not game.teach.log.is_empty() else {}
	check.ok("the first prompt, at the start of the run, is the jump in the pad's button: %s" % first,
		String(first.get("move", "")) == "jump" and String(first.get("text", "")) == "Press A to jump to the next roof" and String(first.get("device", "")) == InputGlyphs.PAD and prompt_seen == String(first.get("text", "")))
	check.ok("moves done are taught and not prompted again: %s; prompts %s" % [taught.taught, game.teach.log.map(func(e: Dictionary) -> String: return e.move)],
		taught.taught.has("jump") and taught.taught.has("double_jump") and game.teach.log.filter(func(e: Dictionary) -> bool: return e.move == "jump").size() == 1)
	check.ok("no prompt is up at the finish", game.hud.prompt_text == "")
	# Back to the keyboard: everything names the keys again.
	await _key(KEY_SPACE)
	await physics_frame
	await process_frame
	check.ok("a key press after the run switches every name back: hint '%s', tiles %s" % [game.hud.hint_box.text, AbilityHud.key_cap("ability")],
		InputGlyphs.device == InputGlyphs.KBM and game.hud.hint_box.text.contains("R retry") and AbilityHud.key_cap("ability") == "SHIFT"
		and DeathStrip.restart_names() == ["R", "Backspace"])
	check.fact("pad_run", {"time": r.time, "sent": hands.sent, "stats": stats, "prompts": game.teach.log, "turned_deg": rad_to_deg(turned)})
	bot.release_all()
	game.queue_free()
	await physics_frame
	await physics_frame

# --- 3. the lab: grab, slide, powers on controller 2 ---------------------------------

func _lab() -> void:
	var lab := ContactLab.open(self)
	lab.hands = BotInput.new(BotInput.PAD, 2)
	await lab.load_target("double", 25.0)
	# The grab of a truck's back and the climb over it: A alone, as Space alone.
	var climb := await lab.meet("rear", 0.5, 1.6, "kick", 6.0, 0.0, 54)
	check.ok("pad: caught a truck's back (the grab) and climbed over it with A: holds %d, end of hold '%s', take-off '%s', stood on it %s" % [int(climb.holds), climb.hold_end, climb.takeoff, climb.stood_on_target],
		int(climb.holds) >= 1 and climb.hold_end == "jump" and climb.takeoff == "climb", ContactLab.row("double", climb))
	# A side: the stick pushed toward it and A climbs.
	var side := await lab.meet("left", 0.5, 1.2, "climb", 6.0, 0.0, 30)
	check.ok("pad: caught a truck's side and climbed it with the stick toward it and A: '%s', '%s'" % [side.hold_end, side.takeoff],
		int(side.holds) >= 1 and side.hold_end == "jump" and side.takeoff == "climb", ContactLab.row("double", side))
	# The grab, hold (the default): B held lets go and passes; a tap before the face does not.
	var held := await lab.meet("left", 0.5, 1.2, "slide", 6.0, 0.0, 30)
	var tapped := await lab.meet("left", 0.5, 1.2, "slide_tap", 6.0, 0.0, 30)
	check.ok("grab on hold: B held passes the face (holds %d); B tapped before it still catches (holds %d)" % [int(held.holds), int(tapped.holds)],
		int(held.holds) == 0 and int(tapped.holds) >= 1)
	lab.spawned = func(p: Player) -> void: p.grab_toggle = true
	var toggled := await lab.meet("left", 0.5, 1.2, "slide_tap", 6.0, 0.0, 30)
	check.ok("grab on toggle: one tap of B in the air lets go and passes the face (holds %d)" % int(toggled.holds), int(toggled.holds) == 0)
	lab.spawned = Callable()
	# The slide, on a flatbed's long deck.
	await lab.load_target("flatbed", 25.0)
	var p := await _on_roof(lab)
	var before := "on the roof %s at %.1f m/s (slides from %.1f)" % [p.on_ground, p.surface_speed, p.tuning.slide_min_speed()]
	lab.key("slide", true)
	await lab.ticks(6)
	var slid := p.sliding
	lab.key("slide", false)
	await lab.ticks(4)
	check.ok("slide on hold: B held slides (%s), let go stands up (%s)" % [slid, not p.sliding], slid and not p.sliding, before)
	lab.spawned = func(q: Player) -> void: q.slide_toggle = true
	p = await _on_roof(lab)
	lab.key("slide", true)
	await lab.ticks(3)
	lab.key("slide", false)
	await lab.ticks(6)
	var still := p.sliding
	lab.key("slide", true)
	await lab.ticks(3)
	lab.key("slide", false)
	await lab.ticks(4)
	check.ok("slide on toggle: a tap of B starts it and it goes on with B let go (%s); the next tap ends it (%s)" % [still, not p.sliding], still and not p.sliding,
		"on the roof %s at %.1f m/s" % [p.on_ground, p.surface_speed])
	lab.spawned = Callable()
	# The powers: X is the Air Dash in the air, LT the Slow Motion.
	var used: Array = []
	lab.game.abilities.used.connect(func(slot: String, id: String) -> void: used.append("%s:%s" % [slot, id]))
	var t := lab.target
	var at := t.to_global(Vector3(0, t.hull.aabb.end.y + 2.5, 4))
	p = lab.respawn(at, t.velocity_at(at) + Vector3.UP * 3.0, t.velocity_at(at), 0.0)
	lab.game.apply_loadout()
	await lab.ticks(4)
	lab.hands.hold("ability", true)
	await lab.ticks(3)
	lab.hands.hold("ability", false)
	await lab.ticks(3)
	lab.hands.hold("tool", true)
	await lab.ticks(3)
	lab.hands.hold("tool", false)
	await lab.ticks(3)
	check.ok("powers on the pad: X used the Air Dash and LT the Slow Motion: %s" % [used], used.has("ability:air_dash") and used.has("tool:slow_motion"))
	lab.release_keys()
	lab.hands.release_all()
	lab.game.queue_free()
	await process_frame

## The runner at the back of a flatbed's deck (11 m long, 1.4 m up), running
## forward along it at 11 m/s with the stick pushed.
func _on_roof(lab: ContactLab) -> Player:
	var t := lab.target
	var at := t.to_global(Vector3(0, 1.44, 3.5))
	var frame := t.velocity_at(at)
	var ahead := t.global_basis * Vector3(0, 0, -1)
	var p := lab.respawn(at, frame + ahead * 11.0, frame, atan2(-ahead.x, -ahead.z))
	lab.key("forward", true)
	await lab.ticks(10)
	return p

# --- events -----------------------------------------------------------------------

func _pad_button(device: int, button: JoyButton, on: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = on
	Input.parse_input_event(e)

func _pad_axis(device: int, axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)

func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await process_frame
