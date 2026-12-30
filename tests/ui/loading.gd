## The loading screen between the menus and a level (LoadingScreen,
## LevelLoader), through the real input path on the real levels and a scratch
## Progress: the screen is up on the frame START is pressed and stays up, its
## indicator moving on every frame, while the level is built over many
## frames; the world, the run timer, the plan clock and the beat clock stay at
## zero and no input starts the run until the level is shown; Next, Practice
## and a rebuild after the movement numbers change go through it too. Also:
## the plan's restart formation worked out in steps ends exactly where the
## one-call formation does. Shortcut: the finish is reached by moving the
## player (labelled "teleport": UI coverage, not proof a level is playable).
## Every check counts frames or reads state; nothing waits on a clock.
extends SceneTree

const LOAD_LIMIT := 6000               # frames a load may take before the test gives up

var check := Check.new("ui/loading")
var lab := UiLab.new()
var app: App

func _initialize() -> void:
	await process_frame
	UiLab.fresh_files()
	formation_in_steps()
	app = await lab.start(self)
	check.fact("shortcuts", ["teleport"])
	await start_from_setup()
	await next_level()
	await rebuild_after_tuning()
	await practice()
	await lab.stop()
	check.finish(self)

## Enter on START: the screen is up on that frame, then the level is built.
func start_from_setup() -> void:
	await lab.key(KEY_ENTER)
	check.ok("Enter on Continue opens the run setup", await lab.until(func() -> bool: return app.screen == "setup"))
	await lab.frames(2)
	var pressed := [-1]
	app.run_setup.start.connect(func(_id: String, _d: String) -> void: pressed[0] = Engine.get_process_frames(), CONNECT_ONE_SHOT)
	await lab.key(KEY_ENTER)
	check.ok("START was pressed", pressed[0] >= 0)
	check.ok("the loading screen is up on the first frame after START", app.loading_screen.is_visible_in_tree() and app.is_loading()
		and Engine.get_process_frames() - int(pressed[0]) <= 1, "%d frames" % (Engine.get_process_frames() - int(pressed[0])))
	check.ok("...naming the level", app.loading_screen.code.text == "1-1" and app.loading_screen.title.text == String(app.data.levels[0].name).to_upper(),
		"%s %s" % [app.loading_screen.code.text, app.loading_screen.title.text])
	check.ok("...with its one line", app.loading_screen.line.text == String(app.data.levels[0].get("idea", "")) and app.loading_screen.line.text != "", app.loading_screen.line.text)
	check.ok("the menus are hidden behind it", not app.run_setup.is_visible_in_tree())
	_fits("loading screen", app.loading_screen)
	check.ok("opening card has art and keeps the run stopped", app.broadcast.visible and app.broadcast._picture.texture != null and app.game == null)
	await lab.pad(JOY_BUTTON_A)
	check.ok("pad skips the card", not app.broadcast.visible)
	var r := await _watch_load(true)
	check.ok("the build was spread over many frames", int(r.frames) >= 10, "%d frames" % int(r.frames))
	check.ok("the indicator moved on every frame of the load", int(r.still) == 0, "%d frames without a move" % int(r.still))
	check.ok("the screen stayed up until the level was shown", int(r.hidden) == 0, "%d frames hidden" % int(r.hidden))
	check.ok("no clock ran while loading (timer, physics ticks, plan clock, beat clock)", int(r.clock_ran) == 0, str(r.clock_ran))
	check.ok("W held through the load did not start the run", int(r.started) == 0)
	check.ok("the build ran in its steps (formations, scenery layers, warm-up)", app.loader.stages.has("_formation_advance") and app.loader.stages.has("_layer")
		and app.loader.stages.has("warm-up"), str(app.loader.stages.keys()))
	check.ok("the level was shown to the camera a few materials at a time", app.loader.warm_groups > 1 and app.loader.warm_frames > 1,
		"%d groups in %d frames" % [app.loader.warm_groups, app.loader.warm_frames])
	_shown_state("level 1-1")
	await lab.physics(3)
	check.ok("W (still held) starts the run once the level is shown", game().state == Game.State.RUNNING and game().run_time > 0.0, "%.3f" % game().run_time)
	await lab.key_up(KEY_W)

## The results screen's Next builds the next level behind the screen too.
func next_level() -> void:
	await lab.physics(60)
	var g := game()
	g.player.global_position = g.road.frame(float(g.course.get("finish_s")) + 2.0).origin + Vector3.UP * 4.0     # teleport
	check.ok("a finish shows the results", await lab.until(func() -> bool: return app.results.is_visible_in_tree(), 60))
	await lab.frames(2)
	app.results.buttons.next.grab_focus()
	await lab.frames(1)
	await lab.key(KEY_ENTER)
	check.ok("Next: the loading screen is up at once", app.loading_screen.is_visible_in_tree() and app.is_loading())
	check.ok("...naming level 1-2", app.loading_screen.code.text == "1-2", app.loading_screen.code.text)
	var r := await _watch_load(false)
	check.ok("Next: the indicator moved on every frame", int(r.still) == 0 and int(r.frames) > 2, "%d frames, %d still" % [int(r.frames), int(r.still)])
	check.ok("Next: no clock ran while loading", int(r.clock_ran) == 0)
	_shown_state("level 1-2")

## A restart from the start after the movement numbers changed builds the
## level again: behind the loading screen, in a new run.
func rebuild_after_tuning() -> void:
	var before := app.game
	var preset := Tuning.shared().preset
	Tuning.shared().apply_preset("fastest" if preset != "fastest" else "first")
	app.overlay.restart(true)
	await lab.frames(1)
	check.ok("a rebuild after a tuning change shows the loading screen", app.loading_screen.is_visible_in_tree() and app.is_loading())
	var r := await _watch_load(false)
	check.ok("the rebuild: indicator moving, no clock running", int(r.still) == 0 and int(r.clock_ran) == 0)
	check.ok("the rebuild is a new run of the same level", app.game != before and app.level_id == String(app.data.levels[1].id))
	_shown_state("the rebuilt level")
	Tuning.shared().apply_preset(preset)

## Practice from the main menu: the First Run behind the same screen.
func practice() -> void:
	app.quit_to_levels()
	app.show_main()
	await lab.frames(2)
	await lab.click(app.main_menu.buttons.practice)
	check.ok("Practice: the loading screen is up at once", app.loading_screen.is_visible_in_tree() and app.is_loading())
	check.ok("...saying Practice, First Run and a tip", app.loading_screen.code.text == "PRACTICE" and app.loading_screen.title.text == "FIRST RUN"
		and app.loading_screen.line.text != "", app.loading_screen.line.text)
	_fits("loading screen (practice)", app.loading_screen)
	var r := await _watch_load(false)
	check.ok("Practice: indicator moving, no clock running", int(r.still) == 0 and int(r.clock_ran) == 0)
	_shown_state("the First Run")
	check.ok("...the practice track", String(game().course.get("id")) == "run")

## Run frames until the level is shown, checking every frame. With `hold_w`
## the W key is held down from the third frame of the load on.
func _watch_load(hold_w: bool) -> Dictionary:
	var r := {"frames": 0, "still": 0, "hidden": 0, "clock_ran": [], "started": 0}
	var moves := app.loading_screen.indicator.moves
	while app.is_loading() and int(r.frames) < LOAD_LIMIT:
		await process_frame
		r.frames = int(r.frames) + 1
		if not app.is_loading():
			break
		if hold_w and int(r.frames) == 3:
			_key_event(KEY_W, true)
		if not app.loading_screen.is_visible_in_tree():
			r.hidden = int(r.hidden) + 1
		var m := app.loading_screen.indicator.moves
		if m == moves:
			r.still = int(r.still) + 1
		moves = m
		var g := app.game as Game
		if g == null:
			continue
		if not g.loading:
			(r.clock_ran as Array).append("not held at frame %d" % int(r.frames))
		if g.run_time != 0.0 or g.run_ticks != 0:
			(r.clock_ran as Array).append("timer %.3f at frame %d" % [g.run_time, int(r.frames)])
		if g.course != null and is_instance_valid(g.course) and "clock" in g.course and float(g.course.get("clock")) != 0.0:
			(r.clock_ran as Array).append("plan clock at frame %d" % int(r.frames))
		if Audio.shared() != null and Audio.shared().music.clock.seconds() != 0.0:
			(r.clock_ran as Array).append("beat clock at frame %d" % int(r.frames))
		if g.state != Game.State.READY:
			r.started = int(r.started) + 1
	r.clock_ran = (r.clock_ran as Array).size()
	check.ok("the load ended within %d frames" % LOAD_LIMIT, not app.is_loading(), "%d frames" % int(r.frames))
	return r

func _shown_state(what: String) -> void:
	var g := game()
	check.ok("%s: shown, the loading screen gone" % what, app.screen == "run" and not app.loading_screen.is_visible_in_tree() and g != null and not g.loading)
	check.ok("%s: the 3D view is on again" % what, not root.disable_3d)
	var warm := 0
	for n in g.find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).layers & LevelLoader.WARM_LAYER:
			warm += 1
	var cams := 0
	for c in g.find_children("*", "Camera3D", true, false):
		if (c as Camera3D).cull_mask & LevelLoader.WARM_LAYER == 0:
			cams += 1
	check.ok("%s: every mesh is back on its own render layers and the camera sees them all" % what, warm == 0 and cams == 0, "%d meshes, %d cameras" % [warm, cams])
	check.ok("%s: the run is held at the start, the timer at zero" % what, g.state == Game.State.READY and g.run_time == 0.0 or g.state == Game.State.RUNNING)

## The restart formation in steps (LevelSim.formation_steps, what the loading
## screen runs) reaches the same plan state as running the plan in one call.
func formation_in_steps() -> void:
	var def := LevelBuilder.from_script("res://tests/level/fixtures/double_decker_build2.gd")
	var plan := LevelPlan.make(def, "standard")
	var same := 0
	var checked := 0
	for i: int in plan.checkpoints:
		if i <= 0:
			continue
		var one := LevelSim.new(plan)
		one.reset()
		one.advance_to(float(plan.sections[i].time))
		var staged := LevelSim.new(plan)
		var q := Steps.new(staged.formation_steps(i))
		var pieces := 0
		while not q.is_done() and q.peek() != "_formation_place":
			q.next()
			pieces += 1
		checked += 1
		if pieces > 2 and one.time == staged.time and JSON.stringify(one.vehicles) == JSON.stringify(staged.vehicles) and one.log.size() == staged.log.size():
			same += 1
		var whole := LevelSim.new(plan)
		whole.formation(i)
		q.next()
		if JSON.stringify(whole.vehicles) != JSON.stringify(staged.vehicles):
			same -= 1
	check.ok("a formation worked out in steps equals the one-call run of the plan (1-4)", checked > 0 and same == checked, "%d of %d" % [same, checked])

func game() -> Game:
	return app.game as Game

func _key_event(k: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = pressed
	Input.parse_input_event(e)

func _fits(what: String, c: Control) -> void:
	var out := lab.outside_screen(c)
	check.ok("%s fits 1280x720" % what, out.is_empty(), ", ".join(out.slice(0, 4)))
	var cut := lab.clipped_labels(c)
	check.ok("%s: no text cut off" % what, cut.is_empty(), ", ".join(cut.slice(0, 4)))
