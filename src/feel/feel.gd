## The readability and sound layer of a run. It reads the game and draws,
## plays and shows; it never changes gameplay state. Game creates one and
## calls attach(game); every attempt (attempt_ready) it binds to the new
## player and traffic.
##
## What it owns: the settings and the pause overlay, the camera's settings and
## shake triggers, the speed lines and the motion blur, developer roof strips and landing marker, the
## double-jump pip, the hit warning, the cause of death, checkpoint splits and
## the finish result (through Hud). Sound: it makes the Audio entry point
## (src/audio/audio.gd) and GameSounds, which turns every game event into an
## event id; Feel only hands it the threats its hit-warning scan finds.
class_name Feel
extends Node

const SHAKE_LANDING := 14.0           # fall speed from which a landing shakes the view
const WRECK_SHAKE_RANGE := 30.0       # metres: a wreck this close shakes the view
const THROW_MEMORY := 1.5             # seconds a throw stays "what hit you"
const SCAN_TICKS := 3                 # hit-warning scan every this many physics ticks
const WARN_REPEAT := 1.5              # seconds before the same body may warn again
const JUMP_LANDING_SHAKE := 8.0       # fall speed from which an ordinary landing gives a small shake
const BLUR_FROM := 22.0               # m/s over the road where the motion blur begins...
const BLUR_FULL := 55.0               # ...and where it is full (at 100 % strength)
const BLUR_DASH := 0.35               # added while a dash or a nitro burst is fresh

var game: Game
var settings: GameSettings            # what the camera uses now (the player's, or defaults for bots)
var audio: Audio                      # every sound goes through it
var sounds: GameSounds                # game events -> event ids
var marker: LandingMarker
var speed_lines: SpeedLines           # streaks at the screen's edge (setting speed_lines)
var motion_blur: MotionBlur           # the blur toward the edges at speed (setting motion_blur)
var roadside: Node3D = null           # the course's roadside objects (setting roadside)
var warning := HitWarning.new()
## Set false before attach() and Feel builds no pause overlay and ignores the
## pause action, so another menu can own pausing.
var pause_menu_enabled := true
var pause_menu: PauseMenu = null
var player: Player = null

# Read by tests.
var death_cue_frame := -1             # physics frame the cause of death was shown
var last_throw_by: Object = null
var warned := 0                       # warning sounds played this attempt
var edges: Array[RoofEdges] = []
var beacons: Array[HazardBeacon] = []

var _tick := 0
var _seconds := 0.0                   # physics seconds since attach (game time)
var _throw_at := -INF
var _warned_at := {}                  # body id -> _seconds of its last warning
var _decorated := {}                  # vehicle id -> true
var _best_splits := {}                # "track:index" -> best split seconds this session
var _attempts_seen := 0
var _automated := false

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

## Hook up to a game. Safe to call before or after its first attempt exists.
func attach(p_game: Game) -> void:
	game = p_game
	audio = Audio.new()
	audio.name = "Audio"
	add_child(audio)
	sounds = GameSounds.new()
	sounds.name = "GameSounds"
	add_child(sounds)
	sounds.attach(game, audio, self)
	marker = LandingMarker.new()
	marker.name = "LandingMarker"
	add_child(marker)
	var layer := CanvasLayer.new()
	layer.name = "SpeedLayer"
	layer.layer = 0                        # under the HUD
	add_child(layer)
	motion_blur = MotionBlur.new()         # first: it reads the 3D picture before the streaks are drawn
	motion_blur.name = "MotionBlur"
	layer.add_child(motion_blur)
	speed_lines = SpeedLines.new()
	speed_lines.name = "SpeedLines"
	layer.add_child(speed_lines)
	if pause_menu_enabled and not game.hosted:        # a menu shell that hosts the game brings its own
		PauseMenu.install_pad_button()
		pause_menu = PauseMenu.new()
		pause_menu.name = "PauseMenu"
		add_child(pause_menu)
	_automated = game.automated
	_choose_settings()
	if pause_menu != null:
		pause_menu.setup(game, GameSettings.shared())
	GameSettings.shared().changed.connect(_on_settings_changed)
	GameSettings.shared().apply_audio()
	game.attempt_ready.connect(_on_attempt_ready)
	game.attempt_ended.connect(_on_attempt_ended)
	game.checkpoint_reached.connect(_on_checkpoint)
	game.finished.connect(_on_finished)
	game.pause_changed.connect(_on_pause_changed)
	if game.player != null and is_instance_valid(game.player):
		_on_attempt_ready()
		sounds._on_attempt_ready()

## Bots and recordings use the default look settings; a person uses theirs.
func _choose_settings() -> void:
	settings = GameSettings.new() if game.automated else GameSettings.shared()
	SignalPalette.apply(settings)           # colour-blind signals and reduce flashing (src/look/signal_palette.gd)
	if game.camera != null:
		game.camera.settings = settings
		game.camera.reset_effects()
	_show_roadside()

func _on_settings_changed() -> void:
	GameSettings.shared().apply_audio()
	SignalPalette.apply(settings)
	_show_roadside()

## How strong the speed effects are for this run (0..2).
func strength() -> float:
	return clampf(float(settings.speed_effects), 0.0, 2.0)

## The roadside objects of the course in play, shown or hidden by the setting.
func _show_roadside() -> void:
	roadside = null
	if game == null or game.course == null or not is_instance_valid(game.course):
		return
	roadside = game.course.find_child("Roadside", true, false) as Node3D
	if roadside != null:
		roadside.visible = bool(settings.roadside)

## 0..1: how strong the streaks at the screen's edge are now. Mostly Flow; a
## little for speed on foot above a plain run (a slide, a throw).
func speed_lines_intensity() -> float:
	if not settings.speed_lines or player == null or not is_instance_valid(player) or not player.alive:
		return 0.0
	var run := player.tuning.run_speed
	if player.surface_speed < run * 0.5:
		return 0.0
	var over := clampf((player.surface_speed - run) / (run * 0.4), 0.0, 1.0)
	return clampf((0.75 * float(player.flow) / float(Player.FLOW_MAX) + 0.25 * over) * strength(), 0.0, 1.0)

## 0..1: how strong the motion blur is now. The speed over the road (from
## BLUR_FROM to BLUR_FULL m/s) and a fresh dash, times the strength of the
## speed effects; 0 with its switch off.
func motion_blur_intensity() -> float:
	if not settings.motion_blur or player == null or not is_instance_valid(player) or not player.alive:
		return 0.0
	var over_road := Vector2(player.linear_velocity.x, player.linear_velocity.z).length()
	var fast := clampf((over_road - BLUR_FROM) / (BLUR_FULL - BLUR_FROM), 0.0, 1.0)
	var dash := BLUR_DASH if player.powers.boost_time > 0.0 else 0.0
	return clampf((fast + dash) * strength(), 0.0, 1.0)

# --- Attempt lifecycle --------------------------------------------------------

func _on_attempt_ready() -> void:
	_attempts_seen += 1
	player = game.player
	motion_blur.intensity = 0.0
	if pause_menu != null:
		pause_menu.follow_game()
	if game.camera != null:
		game.camera.reset_effects()
		if pause_menu != null:
			game.camera.look_enabled = not pause_menu.is_open
	if game.hud != null:
		game.hud.clear_attempt()
	death_cue_frame = -1
	last_throw_by = null
	warned = 0
	_throw_at = -INF
	_warned_at.clear()
	_decorated.clear()
	edges.clear()
	beacons.clear()
	warning = HitWarning.new()
	if player != null and is_instance_valid(player):
		player.landed.connect(_on_landed)
		player.thrown.connect(_on_thrown)
		player.died.connect(_on_died)
	_decorate_traffic()
	_show_roadside()
	_update_hud_cues()

func _on_attempt_ended(outcome: String) -> void:
	if outcome != "finish" and death_cue_frame < 0:
		_show_death(outcome)
	marker.scan(null)
	marker.place(0.0)

func _on_pause_changed(paused: bool) -> void:
	if not paused and pause_menu != null:
		pause_menu.follow_game()

# --- Player events -------------------------------------------------------------

func _on_landed(fall_speed: float, _surface: Object) -> void:
	if player != null and is_instance_valid(player):
		fall_speed /= player.tuning.fall_scale()   # in the first build's terms (see Tuning.fall_scale)
	if fall_speed >= SHAKE_LANDING and game.camera != null:
		game.camera.add_shake(clampf((fall_speed - SHAKE_LANDING) / 20.0 + 0.2, 0.2, 0.6))
	elif fall_speed >= JUMP_LANDING_SHAKE and game.camera != null:
		# The landing of an ordinary jump: a small one, so every landing is felt.
		game.camera.add_shake(0.12 * strength())

func _on_thrown(by: Object, speed: float) -> void:
	last_throw_by = by
	_throw_at = _seconds
	if game.camera != null:
		game.camera.add_shake(clampf(speed / 25.0, 0.2, 0.8))

func _on_died(reason: String) -> void:
	_show_death(reason)

## The cause, at once: on the tick of death, before anything else happens.
func _show_death(reason: String) -> void:
	if death_cue_frame >= 0:
		return
	death_cue_frame = Engine.get_physics_frames()
	var cause: String = {"road": "ROAD", "fell": "FELL", "crushed": "CRUSHED"}.get(reason, reason.to_upper())
	var detail := ""
	if last_throw_by != null and _seconds - _throw_at <= THROW_MEMORY:
		detail = "thrown by " + describe(last_throw_by)
	if game.hud != null:
		game.hud.show_death(cause, detail)
	marker.scan(null)

## What a body is, in the player's words.
static func describe(body: Object) -> String:
	if body == null or not is_instance_valid(body):
		return "something"
	if body is Vehicle:
		var v := body as Vehicle
		return ("a wrecked " if v.is_wreck else "a ") + v.kind
	if body is Node and (body as Node).is_in_group("cargo"):
		return "a cargo box"
	if body is CollisionObject3D and ((body as CollisionObject3D).collision_layer & Layers.HAZARDS):
		return "a hazard"
	return "something"

# --- Run events ----------------------------------------------------------------

func _on_checkpoint(index: int, seconds: float) -> void:
	var key := "%s:%d:%s" % [String(game.course.get("id")), index, Tuning.active().line()]   # a best split belongs to its numbers
	var best: float = _best_splits.get(key, INF)
	_best_splits[key] = minf(best, seconds)
	if game.hud != null:
		game.hud.show_split(index, seconds, NAN if is_inf(best) else seconds - best)

func _on_finished(seconds: float, best_before: float) -> void:
	if game.hud != null:
		game.hud.show_finish(seconds, best_before, game.player.tuning.title() if game.player != null and is_instance_valid(game.player) else "")

## A vehicle signals trouble: the blinking bar and the beep that say "this one
## is about to crash", before it does (GameSounds sounds its horn).
func _on_vehicle_warned(v: Vehicle) -> void:
	if v.get_node_or_null("HazardBeacon") == null:
		beacons.append(HazardBeacon.attach(v, audio))

func _on_vehicle_wrecked(v: Vehicle, _reason: String) -> void:
	if player == null or not is_instance_valid(player):
		return
	var d := v.global_position.distance_to(player.global_position)
	if d < WRECK_SHAKE_RANGE and game.camera != null:
		game.camera.add_shake(lerpf(0.7, 0.15, d / WRECK_SHAKE_RANGE))

# --- Every tick ----------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if game == null:
		return
	if game.automated != _automated:
		_automated = game.automated
		_choose_settings()
	if game.paused or game.loading:
		return                         # (loading: the menus' loading screen is still building the level; attempt_ready comes after it)
	_tick += 1
	_seconds += dt
	if _tick % 30 == 0:
		_decorate_traffic()
	if player == null or not is_instance_valid(player):
		return
	if game.dev:
		marker.scan(player)
	if _tick % SCAN_TICKS == 0:
		_scan_threats()

func _scan_threats() -> void:
	if not player.alive or game.state == Game.State.DEAD or game.state == Game.State.FINISHED:
		if game.hud != null:
			game.hud.show_threats([])
		return
	warning.scan(player, game.camera)
	var bearings: Array[float] = []
	for t in warning.unseen():
		bearings.append(float(t.bearing))
		var id: int = (t.body as Object).get_instance_id()
		if _seconds - float(_warned_at.get(id, -INF)) >= WARN_REPEAT:
			_warned_at[id] = _seconds
			warned += 1
			sounds.threat(t)
	if game.hud != null:
		game.hud.show_threats(bearings)

## Streaming traffic continually replaces vehicles. Drop references to
## the ones the course has already freed, including their warning lights.
func retire_traffic() -> void:
	for key: int in _decorated.keys():
		if not is_instance_id_valid(key):
			_decorated.erase(key)
			_warned_at.erase(key)
	sounds.retire_traffic()
	beacons = beacons.filter(is_instance_valid)
	edges = edges.filter(is_instance_valid)

func _decorate_traffic() -> void:
	if game.traffic == null or not is_instance_valid(game.traffic):
		return
	for v in game.traffic.vehicles:
		if not is_instance_valid(v) or _decorated.has(v.get_instance_id()):
			continue
		_decorated[v.get_instance_id()] = true
		if game.dev:
			edges.append(RoofEdges.decorate(v))
		v.wrecked.connect(_on_vehicle_wrecked)
		v.warned.connect(_on_vehicle_warned)
		if v.hazard and (not game.course is InfiniteRun or v.has_meta("doomed")):
			_on_vehicle_warned(v)

# --- Every drawn frame ---------------------------------------------------------

func _process(_dt: float) -> void:
	if game == null or player == null or not is_instance_valid(player):
		return
	var feet := player.get_global_transform_interpolated().origin
	marker.place(feet.y - marker.hit_point.y)
	var frame := player.ground_velocity if player.on_ground else player.air_frame
	frame.y = 0.0
	var blink := SignalPalette.blink(_seconds, 3.0)
	for e in edges:
		if is_instance_valid(e) and e.vehicle.global_position.distance_squared_to(feet) < 3600.0:
			e.update_pull(frame, feet, blink)
		elif is_instance_valid(e) and e.pulling_away:
			e.update_pull(e.vehicle.linear_velocity, feet, blink)
	speed_lines.intensity = speed_lines_intensity()
	motion_blur.intensity = motion_blur_intensity()
	_update_hud_cues()

func _update_hud_cues() -> void:
	if game.hud == null or player == null or not is_instance_valid(player):
		return
	game.hud.set_double_jump(double_jump_available(player), player.alive and game.state != Game.State.FINISHED)

## Whether the player still has the double jump (it re-arms on landing).
static func double_jump_available(p: Player) -> bool:
	if p.has_method("double_jump_available"):
		return p.call("double_jump_available")
	return p.alive and not bool(p.get("_double_used"))
