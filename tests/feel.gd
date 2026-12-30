## Feel test: settings save and load, the pause overlay, each camera switch
## (motion blur and head bob included),
## the readability cues (double-jump pip, landing marker, hit warning, cause
## of death, split and finish) and the sound events, first in a small lab
## world with a stand-in Game, then in the real game. Sounds are counted
## through Audio.counts (headless has no audio device). Nothing waits on a clock.
extends SceneTree

## Another settings object with the same field names (an older menu's, say).
class OtherSettings extends RefCounted:
	var mouse_sensitivity := 1.0
	var stick_sensitivity := 1.0
	var invert_y := false
	var fov := 77.0
	var fov_kick := false
	var camera_roll := false
	var landing_dip := false
	var camera_shake := false

var check := Check.new("feel")
var lab: Lab
var game: Game
var feel: Feel
var hud: Hud

func _initialize() -> void:
	await process_frame
	GameSettings.path = "user://feel_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	_settings_save_load()
	await _lab_tests()
	await _game_tests()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	check.finish(self)

# --- Settings -------------------------------------------------------------------

func _settings_save_load() -> void:
	var file := "user://feel_test_saveload.cfg"
	var a := GameSettings.new()
	check.ok("settings: defaults (fov 90, every effect on)", a.fov == 90.0 and a.fov_kick and a.camera_roll and a.landing_dip and a.camera_shake and not a.invert_y)
	a.set_value("fov", 104.0)
	a.set_value("invert_y", true)
	a.set_value("camera_shake", false)
	a.set_value("landing_dip", false)
	a.set_value("mouse_sensitivity", 1.7)
	a.set_value("stick_sensitivity", 0.6)
	a.set_value("effects_volume", 0.4)
	check.ok("settings: save", a.save_to(file) == OK)
	var b := GameSettings.new()
	check.ok("settings: load", b.load_from(file) == OK)
	var same := true
	for key: String in GameSettings.DEFAULTS:
		if b.get_value(key) != a.get_value(key):
			same = false
			print("  differs: %s %s != %s" % [key, b.get_value(key), a.get_value(key)])
	check.ok("settings: every value survives save and load", same)
	b.set_value("fov", 200.0)
	check.ok("settings: field of view clamps to 110", b.fov == GameSettings.FOV_MAX)
	b.set_value("fov", 10.0)
	check.ok("settings: field of view clamps to 70", b.fov == GameSettings.FOV_MIN)
	var c := GameSettings.new()
	check.ok("settings: a missing file keeps the defaults", c.load_from("user://no_such_settings.cfg") != OK and c.fov == 90.0 and c.camera_shake)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

# --- Lab world with a stand-in Game --------------------------------------------

func _respawn(feet: Vector3, yaw := 0.0, velocity := Vector3.ZERO) -> Player:
	lab.release_all()
	lab.spawn_player(feet, yaw, velocity)
	game.player = lab.player
	game.attempt_ready.emit()
	return lab.player

func _lab_tests() -> void:
	lab = Lab.make(self)
	lab.floor_box(Vector3(0, 0, 0), Vector3(60, 1, 240))
	lab.floor_box(Vector3(200, -0.5, 0), Vector3(20, 1, 20), Layers.DEADLY)
	hud = Hud.new()
	lab.add_child(hud)
	game = Game.new()                  # a state holder only: never added to the tree
	game.state = Game.State.RUNNING
	game.hud = hud
	lab.spawn_player(Vector3(0, 0.01, 0))
	game.player = lab.player
	game.camera = lab.camera
	feel = Feel.new()
	lab.add_child(feel)
	feel.attach(game)
	await lab.ticks(10)
	check.ok("feel: bound to the player on attach", feel.player == lab.player)
	check.ok("feel: a person's run uses the saved settings", lab.camera.settings == GameSettings.shared())
	await _pause_menu()
	await _camera_switches()
	await _speed_effects()
	await _double_jump_cue()
	await _landing_marker()
	await _hit_warning()
	await _lab_sounds()
	lab.clear()
	await lab.ticks(1)
	lab.free()
	game.free()
	await physics_frame

func _pause_menu() -> void:
	var menu := feel.pause_menu
	game.automated = true
	await lab.ticks(2)
	check.ok("pause: a bot's run uses the default look settings", lab.camera.settings != GameSettings.shared())
	await _press("pause")
	check.ok("pause: does not open while a bot plays", not menu.is_open and not game.paused)
	game.automated = false
	await lab.ticks(2)
	await _press("pause")
	check.ok("pause: Esc opens the overlay and pauses the run", menu.is_open and menu.visible and game.paused)
	check.ok("pause: mouse look is off while it is open", not lab.camera.look_enabled)
	menu.slider("fov").value = 100.0
	menu.switch("camera_roll").button_pressed = false
	await process_frame
	await process_frame
	check.ok("pause: the field-of-view slider applies at once", GameSettings.shared().fov == 100.0 and is_equal_approx(lab.camera.fov, 100.0), "%.1f" % lab.camera.fov)
	check.ok("pause: a switch applies at once", not GameSettings.shared().camera_roll)
	var pad := InputEventJoypadButton.new()
	pad.button_index = PauseMenu.PAD_BUTTON
	pad.pressed = true
	Input.parse_input_event(pad)
	await process_frame
	pad = pad.duplicate()
	pad.pressed = false
	Input.parse_input_event(pad)
	await process_frame
	check.ok("pause: the gamepad's right-stick click resumes", not menu.is_open and not game.paused and lab.camera.look_enabled)
	var saved := GameSettings.new()
	saved.load_from(GameSettings.path)
	check.ok("pause: settings are saved on resume", saved.fov == 100.0 and not saved.camera_roll)
	GameSettings.shared().reset()
	await lab.ticks(2)
	# With the overlay switched off, Feel builds none and leaves pausing alone.
	var other := Game.new()
	other.state = Game.State.RUNNING
	other.player = lab.player
	other.camera = lab.camera
	var bare := Feel.new()
	bare.pause_menu_enabled = false
	lab.add_child(bare)
	bare.attach(other)
	await _press("pause")
	check.ok("pause: with pause_menu_enabled off there is no overlay and no pause", bare.pause_menu == null and bare.find_children("*", "PauseMenu", true, false).is_empty() and not other.paused)
	if menu.is_open:
		menu.close()
	bare.free()
	other.free()
	lab.camera.settings = GameSettings.shared()
	await lab.ticks(2)

func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame

func _camera_switches() -> void:
	var s := GameSettings.shared()
	var cam := lab.camera
	# Field-of-view kick with Flow.
	_respawn(Vector3(0, 0.01, 0))
	lab.player.flow = Player.FLOW_MAX
	await lab.ticks(120)
	check.close("camera: Flow 4 kicks the field of view to 98", cam.fov, 98.0, 0.5)
	s.set_value("fov_kick", false)
	await lab.ticks(2)
	check.close("camera: kick off holds it at the setting", cam.fov, 90.0, 0.001)
	s.set_value("fov_kick", true)
	lab.player.flow = 0
	# Roll into a strafe.
	lab.hold("move_right")
	await lab.ticks(40)
	check.at_most("camera: a strafe rolls the view (rad)", cam.roll, -0.02)
	s.set_value("camera_roll", false)
	await lab.ticks(2)
	check.ok("camera: roll off removes it", cam.roll == 0.0 and is_zero_approx(cam.global_transform.basis.get_euler(EULER_ORDER_YXZ).z), "%.4f" % cam.roll)
	lab.release("move_right")
	s.set_value("camera_roll", true)
	# Landing dip, from a 3 m drop.
	_respawn(Vector3(0, 3.0, 0))
	var dip := 0.0
	for i in 90:
		await lab.ticks(1)
		dip = maxf(dip, cam.dip)
	check.at_least("camera: a landing dips the view (m)", dip, 0.05)
	s.set_value("landing_dip", false)
	_respawn(Vector3(0, 3.0, 0))
	dip = 0.0
	for i in 90:
		await lab.ticks(1)
		dip = maxf(dip, absf(cam.dip))
	check.ok("camera: dip off removes it", dip == 0.0, "%.4f" % dip)
	s.set_value("landing_dip", true)
	# Shake: a hard landing (6 m) shakes; it moves the eye and never turns the view.
	_respawn(Vector3(0, 6.0, 0))
	var shook := 0.0
	var turned := 0.0
	for i in 120:
		await lab.ticks(1)
		shook = maxf(shook, cam.shake_offset.length())
		var want := Basis.from_euler(Vector3(cam.pitch, cam.yaw, cam.roll), EULER_ORDER_YXZ)
		turned = maxf(turned, (cam.global_transform.basis.z - want.z).length())
	check.at_least("camera: a hard landing shakes the eye (m)", shook, 0.003)
	check.at_most("camera: the shake never turns the view", turned, 0.0001)
	await lab.ticks(120)
	check.ok("camera: the shake decays to nothing", cam.shake == 0.0 and cam.shake_offset == Vector3.ZERO)
	s.set_value("camera_shake", false)
	_respawn(Vector3(0, 6.0, 0))
	shook = 0.0
	for i in 120:
		await lab.ticks(1)
		cam.add_shake(1.0)
		shook = maxf(shook, cam.shake_offset.length())
	check.ok("camera: shake off removes it", shook == 0.0, "%.4f" % shook)
	s.set_value("camera_shake", true)
	# Any object with the same fields works.
	cam.settings = OtherSettings.new()
	await lab.ticks(2)
	check.ok("camera: reads any object with the settings' fields", cam.fov == 77.0)
	cam.settings = s
	# attach resets every effect.
	cam.add_shake(1.0)
	await lab.ticks(1)
	_respawn(Vector3(0, 0.01, 0))
	check.ok("camera: attach resets every effect", cam.shake == 0.0 and cam.dip == 0.0 and cam.roll == 0.0 and cam.fov == 90.0)

## Speed made visible and audible: the view widening with speed over the
## road, the punch and push of a take-off and a landing, the small shake of an
## ordinary landing, the streaks at the screen's edge and the wind; each with
## its own switch, and one strength setting over them all.
func _speed_effects() -> void:
	var s := GameSettings.shared()
	var cam := lab.camera
	check.ok("settings: the speed effects are on, at 100 %", s.speed_lines and s.roadside and s.wind and s.speed_effects == 1.0)
	# Standing still: nothing.
	_respawn(Vector3(0, 0.01, 100))
	await lab.ticks(30)
	var wind := func() -> float: return feel.sounds.wind_db("wind_slow")     # the layer that follows the speed over the road (dB, -80 is silent)
	check.ok("speed effects: standing still there is none (view 90°, no streaks, no wind)", cam.kick == 0.0 and cam.fov == 90.0 and feel.speed_lines.intensity == 0.0 and not feel.speed_lines.visible and wind.call() <= -60.0,
		"kick %.2f, streaks %.2f, wind %.0f dB" % [cam.kick, feel.speed_lines.intensity, wind.call()])
	# 55 m/s over the road, no Flow: the full widening for speed, the full wind.
	_respawn(Vector3(0, 30.0, 100), 0.0, Vector3(0, 0, -55.0))
	await lab.ticks(90)
	check.close("view: 55 m/s over the road widens it by 9° (the target)", cam.kick_target(), PlayerCamera.SPEED_FOV, 0.01)
	check.at_least("view: ...and it is nearly there after 0.75 s (degrees)", cam.kick, 8.5)
	check.close("wind: at 55 m/s it is at its full level (dB)", wind.call(), 0.0, 0.3)
	s.set_value("speed_effects", 2.0)
	_respawn(Vector3(0, 30.0, 100), 0.0, Vector3(0, 0, -55.0))
	await lab.ticks(90)
	check.ok("strength 200 %: the widening doubles and the wind is twice as loud (+6 dB)", is_equal_approx(cam.kick_target(), 18.0) and absf(wind.call() - 6.02) < 0.3, "%.2f°, wind %.2f dB" % [cam.kick_target(), wind.call()])
	s.set_value("speed_effects", 0.0)
	_respawn(Vector3(0, 30.0, 100), 0.0, Vector3(0, 0, -55.0))
	await lab.ticks(90)
	check.ok("strength 0: no widening, no wind", cam.kick_target() == 0.0 and wind.call() <= -60.0, "%.2f°, wind %.0f dB" % [cam.kick_target(), wind.call()])
	s.set_value("speed_effects", 1.0)
	s.set_value("wind", false)
	s.set_value("fov_kick", false)
	_respawn(Vector3(0, 30.0, 100), 0.0, Vector3(0, 0, -55.0))
	await lab.ticks(90)
	check.ok("wind off silences it; the widening has its own switch (the old field-of-view kick)", wind.call() <= -60.0 and cam.kick == 0.0 and cam.fov == 90.0, "wind %.0f dB, kick %.2f" % [wind.call(), cam.kick])
	s.set_value("wind", true)
	s.set_value("fov_kick", true)
	# Half way: 36.5 m/s.
	_respawn(Vector3(0, 30.0, 100), 0.0, Vector3(0, 0, -36.5))
	await lab.ticks(90)
	check.ok("view and wind rise with speed: half the widening at 36.5 m/s and a quieter wind (-2.4 dB), none of the view's below 18 m/s", absf(cam.kick_target() - 4.5) < 0.01 and absf(wind.call() - (-3.0 + 3.0 * 4.5 / 23.0)) < 0.3,
		"%.2f°, wind %.2f dB" % [cam.kick_target(), wind.call()])
	# A take-off: the view opens for a moment and the eye drops as the legs push.
	_respawn(Vector3(0, 0.01, 100))
	await lab.ticks(20)
	var eye := cam.eye_offset.y
	await lab.tap("jump")
	var punch := cam.punch
	var push := 0.0
	var low := eye
	for i in 20:
		await lab.ticks(1)
		push = maxf(push, cam.push)
		low = minf(low, cam.eye_offset.y)
	check.ok("take-off: the view opens by 2° for a moment", punch > 1.7 and punch <= 2.0 and cam.punch < 0.7, "%.2f°, then %.2f°" % [punch, cam.punch])
	check.ok("take-off: the eye drops 4.5 cm as the legs push, and comes back", absf(push - PlayerCamera.PUSH_DEPTH) < 0.004 and absf(eye - low - push) < 0.004 and cam.push == 0.0, "%.3f m" % push)
	# Its landing: the view opens again, and a small shake.
	var landing_punch := 0.0
	var shake := 0.0
	for i in 150:
		await lab.ticks(1)
		landing_punch = maxf(landing_punch, cam.punch)
		shake = maxf(shake, cam.shake)
		if lab.player.on_ground and i > 30:
			break
	await lab.ticks(1)
	landing_punch = maxf(landing_punch, cam.punch)
	shake = maxf(shake, cam.shake)
	check.ok("landing of an ordinary jump: the view opens by 1.5° to 5° and the eye shakes a little", landing_punch > 1.5 and landing_punch < 5.0 and shake > 0.05 and shake <= 0.2, "%.2f°, shake %.2f" % [landing_punch, shake])
	s.set_value("fov_kick", false)
	s.set_value("landing_dip", false)
	s.set_value("camera_shake", false)
	await lab.ticks(60)
	await lab.tap("jump")
	punch = 0.0
	push = 0.0
	shake = 0.0
	for i in 150:
		await lab.ticks(1)
		punch = maxf(punch, cam.punch)
		push = maxf(push, cam.push)
		shake = maxf(shake, cam.shake)
		if lab.player.on_ground and i > 30:
			break
	check.ok("...each off with its switch: the punch with the widening, the push with the landing dip, the shake with the shake", punch == 0.0 and push == 0.0 and shake == 0.0, "%.2f %.3f %.2f" % [punch, push, shake])
	s.set_value("fov_kick", true)
	s.set_value("landing_dip", true)
	s.set_value("camera_shake", true)
	# Streaks: with Flow, at a run.
	_respawn(Vector3(0, 0.01, 100))
	lab.hold("move_forward")
	var streaks := 0.0
	for i in 90:
		lab.player.flow = Player.FLOW_MAX
		await lab.ticks(1)
	streaks = feel.speed_lines.intensity
	var want := 0.75 + 0.25 * clampf((lab.player.surface_speed - lab.player.tuning.run_speed) / (lab.player.tuning.run_speed * 0.4), 0.0, 1.0)
	check.ok("streaks: at full Flow and a run they are nearly full, and drawn", absf(streaks - want) < 0.01 and streaks > 0.9 and feel.speed_lines.visible, "%.2f (%.1f m/s on foot)" % [streaks, lab.player.surface_speed])
	lab.player.flow = 0
	await lab.ticks(90)                       # the speed above a plain run bleeds off
	check.ok("streaks: a plain run without Flow has none", feel.speed_lines.intensity < 0.02 and lab.player.surface_speed > lab.player.tuning.run_speed - 0.2, "%.2f at %.1f m/s" % [feel.speed_lines.intensity, lab.player.surface_speed])
	lab.player.flow = Player.FLOW_MAX
	s.set_value("speed_lines", false)
	await lab.ticks(2)
	check.ok("streaks: off with their switch", feel.speed_lines.intensity == 0.0)
	s.set_value("speed_lines", true)
	lab.player.flow = 0
	lab.release_all()
	check.ok("streaks: looks only (no input taken, under the HUD)", feel.speed_lines.mouse_filter == Control.MOUSE_FILTER_IGNORE and (feel.speed_lines.get_parent() as CanvasLayer).layer < hud.layer)
	await _motion_blur()
	await _head_bob()

## Motion blur: none at rest, full at 55 m/s over the road, half way between
## 22 and 55, scaled by the strength, off with its switch; under the streaks
## and the HUD, and nothing drawn (nothing reads the screen) while it is 0.
func _motion_blur() -> void:
	var s := GameSettings.shared()
	var blur := feel.motion_blur
	check.ok("motion blur: on by default", s.motion_blur and GameSettings.DEFAULTS.motion_blur)
	_respawn(Vector3(0, 0.01, 100))
	await lab.ticks(20)
	check.ok("motion blur: none standing still, and not drawn", blur.intensity == 0.0 and not blur.visible and blur.corner_smear() == 0.0)
	_respawn(Vector3(0, 30.0, 100), 0.0, Vector3(0, 0, -55.0))
	await lab.ticks(10)
	check.ok("motion blur: full at 55 m/s over the road: drawn, the corners smeared over %d %% of their way to the middle" % roundi(MotionBlur.LENGTH * 100.0),
		is_equal_approx(blur.intensity, 1.0) and blur.visible and is_equal_approx(blur.corner_smear(), MotionBlur.LENGTH)
		and is_equal_approx(float((blur.material as ShaderMaterial).get_shader_parameter("amount")), MotionBlur.LENGTH), "%.2f" % blur.intensity)
	_respawn(Vector3(0, 30.0, 100), 0.0, Vector3(0, 0, -38.5))
	await lab.ticks(10)
	check.close("motion blur: half at 38.5 m/s (it begins at 22)", blur.intensity, 0.5, 0.03)
	s.set_value("speed_effects", 0.5)
	await lab.ticks(2)
	check.close("motion blur: scaled by the speed effects strength (50 %)", blur.intensity, 0.25, 0.03)
	s.set_value("speed_effects", 1.0)
	s.set_value("motion_blur", false)
	await lab.ticks(2)
	check.ok("motion blur: off with its switch, and not drawn", blur.intensity == 0.0 and not blur.visible)
	s.set_value("motion_blur", true)
	var layer := blur.get_parent() as CanvasLayer
	check.ok("motion blur: looks only, under the streaks and the HUD (it reads the 3D picture only)", blur.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and layer == feel.speed_lines.get_parent() and blur.get_index() < feel.speed_lines.get_index() and layer.layer < hud.layer)
	var code := (blur.material as ShaderMaterial).shader.code
	check.ok("motion blur: one canvas pass reading the screen (both renderers)", "hint_screen_texture" in code and "shader_type canvas_item" in code)
	_respawn(Vector3(0, 0.01, 100))
	await lab.ticks(5)

## Head bob: off by default; on, the eye dips at every footfall of the stride
## clock and sways once a stride while running, and goes in the air; off
## again, nothing.
func _head_bob() -> void:
	var s := GameSettings.shared()
	var cam := lab.camera
	check.ok("head bob: off by default", not s.head_bob and not GameSettings.DEFAULTS.head_bob)
	_respawn(Vector3(0, 0.01, 100))
	lab.hold("move_forward")
	var moved := 0.0
	for i in 90:
		await lab.ticks(1)
		moved = maxf(moved, cam.bob.length())
	check.ok("head bob: off, running moves the eye not at all", moved == 0.0 and lab.player.stride.striding, "%.4f m" % moved)
	s.set_value("head_bob", true)
	var low := 0.0
	var side := 0.0
	var at_footfall: Array[float] = []
	var steps := lab.player.stride.steps
	for i in 240:
		await lab.ticks(1)
		low = minf(low, cam.bob.y)
		side = maxf(side, absf(cam.bob.x))
		if lab.player.stride.steps != steps:
			steps = lab.player.stride.steps
			if i > 60:                     # eased in
				at_footfall.append(cam.bob.y)
	var eye_y := cam.eye_offset.y
	check.ok("head bob: on, running dips the eye %.1f cm and sways it %.1f cm" % [PlayerCamera.HEAD_BOB_DEPTH * 100.0, PlayerCamera.HEAD_BOB_SIDE * 100.0],
		low < -PlayerCamera.HEAD_BOB_DEPTH * 0.95 and side > PlayerCamera.HEAD_BOB_SIDE * 0.9, "dip %.4f, sway %.4f" % [low, side])
	check.ok("head bob: the dip is at each footfall of the stride clock (the footsteps' and the hands')",
		at_footfall.size() >= 4 and at_footfall.all(func(y: float) -> bool: return y < -PlayerCamera.HEAD_BOB_DEPTH * 0.85), str(at_footfall))
	check.ok("head bob: it moves the eye (the camera), never turns it", absf(eye_y - (Player.EYE_HEIGHT - cam.dip - cam.push + cam.bob.y)) < 0.002 + cam.shake_offset.length())
	lab.release_all()
	await lab.tap("jump")
	var in_air := INF
	for i in 60:
		await lab.ticks(1)
		if not lab.player.on_ground:
			in_air = cam.bob.length()
	check.ok("head bob: it goes in the air", in_air < 0.002, "%.4f m" % in_air)
	s.set_value("head_bob", false)
	await lab.ticks(2)
	check.ok("head bob: off again at once", cam.bob == Vector3.ZERO)
	await lab.ticks(60)

func _double_jump_cue() -> void:
	_respawn(Vector3(0, 0.01, 0))
	await lab.ticks(10)
	check.ok("double jump cue: shown and available on the ground", hud.double_jump_shown and hud.double_jump_available)
	await lab.tap("jump")
	await lab.ticks(20)
	check.ok("double jump cue: still available after the first jump", not lab.player.on_ground and hud.double_jump_available)
	await lab.tap("jump")
	await lab.ticks(3)
	check.ok("double jump cue: spent after the double jump", lab.player.stats.double_jumps == 1 and not hud.double_jump_available)
	for i in 200:
		if lab.player.on_ground:
			break
		await lab.ticks(1)
	await lab.ticks(2)
	check.ok("double jump cue: back on landing", lab.player.on_ground and hud.double_jump_available)

func _landing_marker() -> void:
	game.dev = true
	_respawn(Vector3(3, 0.01, 5))
	await lab.ticks(5)
	check.ok("landing marker: hidden on the ground", not feel.marker.visible and not feel.marker.active)
	await lab.tap("jump")
	await lab.ticks(30)
	var m := feel.marker
	check.ok("landing marker: shown in the air over a safe floor", m.active and m.visible and not m.deadly and m.surface == "safe", m.surface)
	check.close("landing marker: sits on the floor (y)", m.global_position.y, 0.03, 0.03)
	check.close("landing marker: straight below the player (x)", m.global_position.x, lab.player.global_position.x, 0.15)
	for i in 120:
		if lab.player.on_ground:
			break
		await lab.ticks(1)
	await lab.ticks(2)
	check.ok("landing marker: gone after landing", not m.visible)
	# Over the road.
	_respawn(Vector3(200, 6.0, 0))
	await lab.ticks(10)
	check.ok("landing marker: flags the road as deadly", m.active and m.visible and m.deadly and m.surface == "road", m.surface)
	check.close("landing marker: sits on the road (y)", m.global_position.y, 0.03 - 0.5, 0.05)
	# Falling onto the road kills: the cause shows on that very tick.
	var died_at := [-1]
	lab.player.died.connect(func(_r: String) -> void: died_at[0] = Engine.get_physics_frames())
	for i in 200:
		if not lab.player.alive:
			break
		await lab.ticks(1)
	check.ok("death cue (lab): ROAD on the tick of death", hud.death_text == "ROAD" and feel.death_cue_frame == died_at[0], "%s at %d, died %d" % [hud.death_text, feel.death_cue_frame, died_at[0]])
	check.ok("landing marker: hidden once dead", not m.visible or not m.active)

func _hit_warning() -> void:
	_respawn(Vector3(0, 0.01, 0), 0.0)            # looking along -Z
	await lab.ticks(5)
	var before := int(feel.audio.counts.get("hazard_warn", 0))
	# A sled driven at the player from behind.
	var sled := lab.sled(Vector3(0, 3.05, 40), Vector3(2.5, 3.0, 8.0), Vector3(0, 0, -25))
	var fired_at := -1.0
	var bearing := 0.0
	for i in 150:
		await lab.ticks(1)
		if not hud.threat_bearings.is_empty():
			fired_at = (sled.global_position.z - 4.0 - lab.player.global_position.z) / 25.0
			bearing = hud.threat_bearings[0]
			break
	check.ok("hit warning: fires for a sled from behind", fired_at > 0.0, "%.2f s before contact" % fired_at)
	check.at_least("hit warning: at least half a second ahead (s)", fired_at, 0.5)
	check.at_least("hit warning: the marker points behind (|bearing| rad)", absf(bearing), 2.8)
	check.ok("hit warning: plays the warning sound", int(feel.audio.counts.get("hazard_warn", 0)) == before + 1)
	sled.free()
	await lab.ticks(4)
	check.ok("hit warning: clears when the threat is gone", hud.threat_bearings.is_empty())
	# One passing 3 m to the side: quiet all the way past.
	_respawn(Vector3(0, 0.01, 0), 0.0)
	await lab.ticks(5)
	var warned := feel.warned
	var passing := lab.sled(Vector3(3.0, 3.05, 40), Vector3(2.5, 3.0, 8.0), Vector3(0, 0, -25))
	var flagged := 0
	for i in 300:
		await lab.ticks(1)
		if not hud.threat_bearings.is_empty() or not feel.warning.threats.is_empty():
			flagged += 1
		if passing.global_position.z < -40.0:
			break
	check.ok("hit warning: quiet for a sled passing 3 m to the side", flagged == 0 and feel.warned == warned, "flagged %d ticks" % flagged)
	passing.free()
	# One coming from the front, in view: a threat, but no marker and no sound.
	_respawn(Vector3(0, 0.01, 0), 0.0)
	await lab.ticks(5)
	warned = feel.warned
	var ahead := lab.sled(Vector3(0, 3.05, -40), Vector3(2.5, 3.0, 8.0), Vector3(0, 0, 25))
	var seen := false
	var marked := false
	for i in 60:
		await lab.ticks(1)
		seen = seen or not feel.warning.threats.is_empty()
		marked = marked or not hud.threat_bearings.is_empty()
	check.ok("hit warning: a threat in view gets no marker or sound", seen and not marked and feel.warned == warned)
	ahead.free()
	await lab.ticks(2)

func _lab_sounds() -> void:
	var counts := feel.audio.counts
	_respawn(Vector3(0, 0.01, 60), 0.0)
	await lab.ticks(5)
	var jumps := int(counts.get("jump", 0))
	var lands := int(counts.get("land_soft", 0)) + int(counts.get("land_hard", 0))
	var soft := int(counts.get("land_soft", 0))
	await lab.tap("jump")
	for i in 150:
		await lab.ticks(1)
		if lab.player.on_ground and lab.player.air_time == 0.0 and i > 10:
			break
	await lab.ticks(2)
	check.ok("sound: a jump plays the jump sound", int(counts.get("jump", 0)) == jumps + 1)
	check.ok("sound: a landing plays a landing sound", int(counts.get("land_soft", 0)) + int(counts.get("land_hard", 0)) == lands + 1)
	# A preset with more gravity lands every jump faster (12.2 m/s on Faster, 13.5 on Fastest, 10.7 on the first build):
	# landings are measured against the preset's own ordinary landing, so it stays the soft one.
	var scales := ""
	var ordinary := true
	for name: String in Tuning.ORDER:
		var t := Tuning.of(name)
		scales += "%s %.2f m/s " % [name, t.landing_speed()]
		ordinary = ordinary and absf(t.landing_speed() / t.fall_scale() - 10.74) < 0.01 and t.landing_speed() / t.fall_scale() < GameSounds.HARD_LANDING
	check.ok("sound: the landing of an ordinary jump is the soft one on every preset", int(counts.get("land_soft", 0)) == soft + 1 and ordinary and lab.player.tuning.landing_speed() > GameSounds.HARD_LANDING, scales)
	var hard := int(counts.get("land_hard", 0))
	_respawn(Vector3(0, 8.0, 60))
	for i in 150:
		await lab.ticks(1)
		if lab.player.on_ground:
			break
	await lab.ticks(1)
	check.ok("sound: a hard landing plays the hard landing", int(counts.get("land_hard", 0)) == hard + 1)
	var slides := int(counts.get("slide", 0))
	var steps := int(counts.get("step_metal", 0))
	lab.hold("move_forward")
	await lab.ticks(120)
	check.at_least("sound: footsteps while running", float(int(counts.get("step_metal", 0)) - steps), 2.0)
	lab.hold("slide")
	await lab.ticks(10)
	check.ok("sound: a slide plays the slide sound", lab.player.stats.slides >= 1 and int(counts.get("slide", 0)) == slides + 1)
	lab.release_all()
	var deaths := int(counts.get("death", 0))
	lab.player.die("crushed")
	await lab.ticks(1)
	check.ok("sound: a death plays the death sound", int(counts.get("death", 0)) == deaths + 1)
	check.ok("death cue (lab): CRUSHED", hud.death_text == "CRUSHED")
	# Thrown just before dying names what hit you.
	_respawn(Vector3(0, 0.01, 60))
	await lab.ticks(3)
	var thrower := lab.sled(Vector3(30, 3.05, 90), Vector3(2.5, 3.0, 8.0), Vector3.ZERO)
	lab.player.throw(Vector3(6, 3, 0), thrower)
	await lab.ticks(3)
	lab.player.die("road")
	await lab.ticks(1)
	check.ok("death cue (lab): names what threw you", hud.death_text == "ROAD" and hud.death_detail == "thrown by something", hud.death_detail)
	thrower.free()
	check.ok("sound: the leave and catch tones have files", feel.audio.has_sound("roof_leave") and feel.audio.has_sound("roof_catch"))

# --- The real game -------------------------------------------------------------

func _game_tests() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	var own: Variant = game.get("feel")
	if own is Feel:
		feel = own
	else:
		feel = Feel.new()
		feel.name = "Feel"
		game.add_child(feel)
		feel.attach(game)
	hud = game.hud
	await physics_frame
	check.ok("game: feel bound to the game's player", feel.player == game.player)
	check.ok("no roof outlines in ordinary play", feel.edges.is_empty())
	game.dev = true
	game.attempt_ready.emit()
	# Roof edges on every vehicle in developer mode, looks only.
	var all_marked := true
	var no_collision := true
	var hull_kept := true
	var carrier_ok := true
	for v in game.traffic.vehicles:
		var e := v.get_node_or_null(RoofEdges.NODE_NAME) as RoofEdges
		if e == null or e.leading.is_empty() or e.trailing.is_empty():
			all_marked = false
			continue
		for n in e.find_children("*", "", true, false):
			if n is CollisionObject3D or n is CollisionShape3D:
				no_collision = false
		var shapes := 0
		for c in v.get_children():
			if c is CollisionShape3D:
				shapes += 1
		if shapes != v.hull.shapes.size() + v.cargo_shapes.size():
			hull_kept = false
		if v.kind == "carrier" and (e.leading.size() != 1 or e.trailing.size() != 1):
			carrier_ok = false
		if v.kind == "van" and (e.leading.size() != 2 or e.trailing.size() != 2):
			carrier_ok = false
	check.ok("roof edges: every vehicle has leading and trailing strips", all_marked)
	check.ok("roof edges: no collision in the strips", no_collision)
	check.ok("roof edges: the hull shapes are unchanged", hull_kept)
	check.ok("roof edges: one strip per real edge (van 2+2, carrier deck-to-ramp joint skipped)", carrier_ok)
	# Beside the road, at regular spacing, looks only.
	var side := feel.roadside as Roadside
	var road := game.road
	var solid := 0
	if side != null:
		for n in side.find_children("*", "", true, false):
			if n is CollisionObject3D or n is CollisionShape3D:
				solid += 1
	var stations := func(every: float) -> int: return int(floorf(road.to_s / every)) - int(ceilf(road.from_s / every)) + 1
	check.ok("roadside: lamp posts every 30 m and reflector posts every 7.5 m on both sides, bold lane dashes every 9 m, sign frames over the road",
		side != null and side.visible and side.lamps == 2 * int(stations.call(Roadside.LAMP_EVERY)) and side.posts == 2 * int(stations.call(Roadside.POST_EVERY))
		and side.dashes >= (road.lanes - 1) * (int(stations.call(Roadside.DASH_EVERY)) - 2) and side.signs >= 3,
		"%d lamps, %d posts, %d dashes, %d sign frames" % [side.lamps, side.posts, side.dashes, side.signs] if side != null else "none")
	check.ok("roadside: boxes only, nothing to touch", solid == 0 and side != null and side.get_child_count() >= 7, str(solid))
	var gantry_clear := true
	for p: Dictionary in game.course.data.get("props", []):
		if String(p.kind) == "gantry":
			var near := fposmod(float(p.s), Roadside.SIGN_EVERY)
			gantry_clear = gantry_clear and (minf(near, Roadside.SIGN_EVERY - near) >= Roadside.SIGN_KEEP_FROM_GANTRY or side.signs < int(stations.call(Roadside.SIGN_EVERY)))
	check.ok("roadside: no sign frame stands within 80 m of a gantry, and each is 9 m clear (a gantry is 4.4 m)", gantry_clear and Roadside.SIGN_CLEAR >= 9.0)
	GameSettings.shared().set_value("roadside", false)
	await physics_frame
	check.ok("roadside: hidden with its switch", side != null and not side.visible)
	GameSettings.shared().set_value("roadside", true)
	await physics_frame
	check.ok("roadside: and back", side != null and side.visible)
	# Run off the side until the road or the drop ends the attempt.
	var ended := [-1]
	game.attempt_ended.connect(func(_o: String) -> void: ended[0] = Engine.get_physics_frames(), CONNECT_ONE_SHOT)
	Input.action_press("move_right")
	var engines := 0
	var pulled := false
	var shown := ""
	for i in 2400:
		await physics_frame
		if i == 20 and game.state == Game.State.RUNNING and game.player.alive:
			var over_road := Vector2(game.player.linear_velocity.x, game.player.linear_velocity.z).length() * 3.6
			shown = "%s km/h shown at %.0f, '%s' at %.0f" % [hud.speed_text, over_road, hud.foot_text, game.player.surface_speed * 3.6]
			check.ok("HUD: the large number is the speed over the road in km/h, the part on foot is the small print under it",
				hud.speed_text.is_valid_int() and absf(float(hud.speed_text) - over_road) <= 4.0 and over_road > 60.0
				and hud.foot_text.begins_with("on foot ") and hud.foot_text.ends_with(" km/h") and absf(float(hud.foot_text.trim_prefix("on foot ").trim_suffix(" km/h")) - game.player.surface_speed * 3.6) <= 4.0
				and Hud.SPEED_FONT >= 3 * Hud.FOOT_FONT, shown)
		engines = maxi(engines, feel.sounds.engine_vehicles().size())
		for e in feel.edges:
			if is_instance_valid(e) and e.pulling_away:
				pulled = true
		if game.state == Game.State.DEAD:
			break
	Input.action_release("move_right")
	check.ok("game: the run ended in a death", game.state == Game.State.DEAD, game.outcome)
	check.ok("HUD: the speed was read during the run", shown != "", shown)
	check.fact("game_death", game.outcome)
	check.ok("death cue: cause shown on the tick of death", feel.death_cue_frame == ended[0] and hud.death_text in ["ROAD", "FELL", "CRUSHED"], "%s cue %d end %d" % [hud.death_text, feel.death_cue_frame, ended[0]])
	check.ok("sound: engines follow the nearest vehicles", engines >= 2, str(engines))
	check.ok("roof edges: some roof ahead was marked pulling away", pulled)
	# Restart on the very next tick.
	await physics_frame
	var restarts := int(feel.audio.counts.get("restart_whoosh", 0))
	game.restart()
	check.ok("restart: ready on the next tick, cue cleared", game.state == Game.State.READY and game.player.alive and hud.death_text == "" and feel.player == game.player)
	check.ok("restart: plays the restart sound", int(feel.audio.counts.get("restart_whoosh", 0)) == restarts + 1)
	Input.action_press("move_forward")
	await physics_frame
	await physics_frame
	Input.action_release("move_forward")
	check.ok("restart: the new attempt starts at once", game.state == Game.State.RUNNING, Game.State.keys()[game.state])
	var jumps := int(feel.audio.counts.get("jump", 0))
	game.player.press_jump()
	await physics_frame
	await physics_frame
	check.ok("restart: sounds follow the new player", int(feel.audio.counts.get("jump", 0)) == jumps + 1)
	# Split and finish display (the signals are emitted here directly).
	game.checkpoint_reached.emit(1, 12.34)
	check.ok("split: shows the checkpoint time", hud.split_text.contains("12.34"), hud.split_text)
	game.checkpoint_reached.emit(1, 11.90)
	check.ok("split: shows the difference to the session best split", hud.split_text.contains("-0.44"), hud.split_text)
	game.finished.emit(38.5, INF)
	check.ok("finish: first finish shows the time and the best", hud.finish_text.contains("38.50") and hud.finish_text.contains("FIRST FINISH"), hud.finish_text)
	game.finished.emit(37.9, 38.5)
	check.ok("finish: shows best and the difference", hud.finish_text.contains("37.90") and hud.finish_text.contains("-0.60") and hud.finish_text.contains("NEW BEST"), hud.finish_text)
	check.ok("sound: checkpoint and finish play", int(feel.audio.counts.get("checkpoint", 0)) == 2 and int(feel.audio.counts.get("finish_stinger", 0)) == 2)
	# A bot's run: default look settings and no pause.
	game.set_bot("idle")
	await physics_frame
	await physics_frame
	check.ok("game: a bot's run uses default look settings", game.camera.settings != GameSettings.shared())
	await _press("pause")
	check.ok("game: on a played run the menus' overlay replaces the feel layer's own pause menu", game.get_node_or_null("RunOverlay") != null and not is_instance_valid(feel.pause_menu))
	check.ok("game: pause does not open while a bot plays", not game.paused)
	check.fact("sounds_played", feel.audio.counts)
	check.fact("sounds_silent", feel.audio.silent.keys())
