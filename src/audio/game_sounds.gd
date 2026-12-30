## Every game event that makes a sound, in one place: it listens to the Game,
## the player, the traffic and the course (and, duck-typed, the level system's
## hazards and events) and calls Audio by event id. It reads the game and never
## changes it. Feel creates it in attach(); the event ids are the sound bible's
## (assets/audio/manifest.json).
##
## Player: footsteps by surface and speed, jump, double jump (spent) and
## double_jump_ready (back), slide jump, landing by fall speed, slide (held
## while sliding), wall kick, ledge assist, thrown, free save, leaving a roof
## (roof_leave) and catching another (roof_catch), wind by speed, Flow up and
## down. Run: level start, checkpoint, finish gate and stinger, stars, death by
## cause (the shared death plus its cause layer), retry and level restart,
## pause. World: engines on the 8 nearest moving vehicles by kind, speed and
## distance, traffic bed, air brakes, horns (a vehicle in trouble, or a
## vehicle about to hit the runner from outside the view), crashes by distance,
## tyre squeal, the gantry beam's warning and hit, level hazards' warn, strike
## and hit, near misses. Music: calm, run, Flow, death drop, rejoin, finish.
## Narrator: intro, finish, death quips, checkpoint, Flow streak, idle, restart
## acknowledgements and retry milestones, stars, story lines from the level.
##
## A level of the level system (LevelRun, src/level/) is read through what it
## already exposes: `clock` (the beat clock's time), the `action` signal
## (narrate: the line by id, its intro and finish lines included, so this does
## not add its own; music: the cue), `run_recorded` (stars), `hazards`
## (LevelHazards: `list` of hazards with id/type/state/warning, `struck`,
## `near_miss`), the plan's `sim.log` (a tanker that explodes) and the vehicles
## Traffic adds (`child_entered_tree`): their `wrecked` and `warned` signals and
## the "doomed" mark a vehicle wrecked on purpose carries while its hazard
## lights flash.
class_name GameSounds
extends Node

const HARD_LANDING := 11.0            # fall speed (m/s) for land_hard (a flat jump lands at about 10.7)
const SOFT_FLOOR := 2.0               # land_soft gain scales -6 dB to 0 dB from here...
const LEAVE_AIR_TIME := 0.04          # airborne this long off a roof plays roof_leave
const STEP_POINTS := Stride.STEP_POINTS   # v_rel (m/s) : seconds per step (the stride clock's)
const ENGINES := 8
const WEB_ENGINES := 3                 # the traffic bed still includes every vehicle
const ENGINE_RANGE := 70.0
const ENGINE_TICKS := 6
const BED_RANGE := 60.0
const WRECK_SOUND_RANGE := 90.0
const WRECK_NEAR := 30.0
const HORN_REPEAT := 3.0
const BRAKE_DECEL := 5.0              # m/s² over ENGINE_TICKS ticks
const BRAKE_REPEAT := 3.0
const THROW_MEMORY := 1.5
const BEAM_WARN := 2.0                # seconds of closing time ahead of a gantry beam
const HAZARD_BEEP := 0.45
const HAZARD_RANGE := 120.0
## Wind loops: speed (m/s) : gain (dB). Sound bible, "Wind and engine layers".
## The last point of wind_slow is not the bible's: with the movement presets
## the speed over the road reaches 55 m/s, and the wind goes on rising to it.
const WIND := {
	"wind_slow": [[4.0, -30.0], [8.0, -12.0], [20.0, -6.0], [32.0, -3.0], [55.0, 0.0]],
	"wind_mid": [[3.0, -30.0], [6.0, -9.0], [10.0, -3.0], [14.0, -4.0], [20.0, -14.0]],
	"wind_fast": [[10.0, -30.0], [13.0, -10.0], [16.0, -3.0], [22.0, 0.0]],
}
const ENGINE_OF := {"van": "engine_van", "bus": "engine_bus", "sweeper": "engine_sweeper", "boost": "engine_boost"}
const DEATH_LAYER := {"road": "death_road", "fell": "death_fall", "crushed": "player_crush", "laser": "laser_zap", "burn": "burn", "flame": "burn"}
const DEATH_BANK := {"road": "death.road", "fell": "death.fall", "crushed": "death.crush", "water": "death.water", "slag": "death.slag"}
const HAZARD_BANK := {"low_gantry": "death.gantry", "barrier_arm": "death.gantry", "roadblock": "death.block", "crate_spill": "death.crate",
	"falling_container": "death.drop", "hammer": "death.hook", "laser_gate": "death.laser", "crusher": "death.press", "flame_jet": "death.flame",
	"magnet_crane": "death.magnet", "drone": "death.drone", "tanker": "death.tanker",
	"laser": "death.laser", "drop": "death.drop", "wrecking_ball": "death.hook",
	"fire_front": "death.flame", "tanker_blast": "death.tanker", "load_spill": "death.crate"}
## Level hazard type -> the ids it plays as its state changes and when it hits.
const HAZARD_SOUNDS := {
	"barrier_arm": {"warn": "gantry_warn", "active": "gantry_swing", "hit": "gantry_hit"},
	"low_gantry": {"warn": "gantry_warn", "hit": "gantry_hit"},
	"roadblock": {"warn": "roadblock_alarm", "hit": "crash_medium"},
	"falling_object": {"warn": "falling_whistle"},
	"falling_container": {"warn": "falling_whistle", "active": "impact_container"},
	"crate_spill": {"active": "strap_snap", "hit": "crate_hit"},
	"laser": {"warn": "laser_charge", "loop": "laser_hum", "off": "laser_off"},
	"barrels": {"active": "barrel_roll", "hit": "wreck_impact"},
	"load_spill": {"active": "strap_snap", "hit": "crate_hit"},
	"cluster_ram": {"active": "ram_push", "hit": "crash_medium"},
	"bulldozer": {"active": "tyre_squeal", "hit": "plough_hit"},
	"head_on": {"hit": "crash_large"},
	"fire_front": {"loop": "flame_burst"},
	"tanker_blast": {"warn": "tanker_leak"},
	"drop": {"warn": "falling_whistle", "active": "impact_container"},
	"wrecking_ball": {"warn": "hammer_creak", "active": "hammer_pass", "hit": "hammer_hit"},
}
## The ability system's sound hook (Abilities.sound) -> sound bible ids.
const ABILITY_SOUNDS := {
	"power.air_dash": "air_dash", "power.spring_heels": "spring_heels", "power.jet_burst": "jet_burst",
	"power.grapple": "grapple_fire", "power.grapple.release": "grapple_reel",
	"tool.slow_motion": "slowmo_in", "effect.end.slow_motion": "slowmo_out", "tool.airbag": "airbag_deploy",
	"blocked.airbag": "airbag_deploy", "tool.stomp": "stomp_dive", "tool.stomp.land": "stomp_impact",
	"tool.pulse_launcher": "pulse_fire", "tool.pulse_launcher.hit": "pulse_hit", "tool.truck_call": "truck_call",
	"pickup.use.nitro": "nitro", "pickup.use.shield": "shield_on", "pickup.use.coin_magnet": "magnet_on",
	"pickup.use.freeze": "freeze", "blocked.shield": "shield_block", "refused": "ability_denied", "coin.take": "coin",
}
const QUIP_DELAY := 0.7
const QUIP_GAP := 20.0
const QUIP_MIN_ATTEMPT := 4.0
const ACK_GAP := 15.0
const RETRY_MILESTONES := [10, 25, 50, 100]
const FLOW_STREAK := 6.0
const IDLE_LINE := 6.0
const FINISH_LINE_DELAY := 0.6        # after the stinger (story document, section 6)
const STAR_GAP := 0.45

static var _intro_turn := {}          # level key -> intros played (rotates a, b, c)
static var _finishes := {}            # level key -> finishes this session
static var _three_stars := {}         # level key -> true once three stars were called
static var _causes_heard := {}        # death bank -> true once its .01 line played

var game: Game
var audio: Audio
var feel: Node
var player: Player = null
var enabled := true
var level_key := ""                   # "w1.l1" for the First Run (level 1-1), "" for fixtures

var _seconds := 0.0
var _attempt_t := 0.0                 # _seconds when the attempt became playable
var _course_id := 0
var _attempts_here := 0
var _restarts_in_row := 0
var _deaths_since_line := 0
var _last_quip := -INF
var _last_ack := -INF
var _last_death_had_line := false
var _milestones := {}
var _check_heard := {}
var _check_count := 0
var _near_count := 0
var _last_near := -INF
var _flow_streak_prev := false
var _idle_prev := false
# per attempt
var _ended := false
var _left_vehicle: Object = null
var _leave_played := true
var _steps_heard := 0                 # the stride clock's footfalls already sounded
var _was_sliding := false
var _flow := 0
var _flow4_for := 0.0
var _flow_line := false
var _idle_for := 0.0
var _idle_line := false
var _dj_prev := true
var _dj_spent := false
var _last_throw_by: Object = null
var _throw_at := -INF
var _struck_type := ""
var _tick := 0
var _wind := {}
var _engines := {}                    # vehicle instance id -> key
var _speeds := {}                     # vehicle instance id -> speed at the last engine pass
var _braked := {}
var _horned := {}
var _beams: Array[Node3D] = []
var _hazard_state := {}
var _hazard_beep := {}
var _hooked := {}                     # objects whose signals are connected
var _watched: Node = null             # hazards handed in by watch_hazards()
var _level_narrates := false          # the course narrates its own intro and finish (a level's events)
var _log_seen := 0                    # entries of the level plan's log already read
var _vehicles_hooked := {}            # vehicle instance id -> true
var _doomed_horned := {}

func attach(p_game: Game, p_audio: Audio, p_feel: Node) -> void:
	game = p_game
	audio = p_audio
	feel = p_feel
	process_mode = Node.PROCESS_MODE_ALWAYS
	audio.music.clock.source = sim_seconds
	if "--audio-trace" in OS.get_cmdline_user_args():
		audio.narrator.line_started.connect(func(id: String) -> void:
			print("TA_MIX %.3f %s voiced=%s" % [audio.time, id, audio.narrator.current.audio]))
		audio.played.connect(func(id: String) -> void:
			if id.ends_with("_warn") or id in ["horn", "laser_charge", "falling_whistle", "strap_snap", "bridge_bell", "tanker_leak", "truck_grab"]:
				print("TA_MIX %.3f %s" % [audio.time, id]))
	game.attempt_ready.connect(_on_attempt_ready)
	game.attempt_started.connect(_on_attempt_started)
	game.attempt_ended.connect(_on_attempt_ended)
	game.checkpoint_reached.connect(_on_checkpoint)
	game.finished.connect(_on_finished)
	game.pause_changed.connect(_on_pause_changed)

## Game makes its Abilities after the feel layer: hook it on the first attempt.
func _hook_abilities() -> void:
	var ab: Variant = game.get("abilities")
	if ab is Node and (ab as Node).has_signal("sound") and not _hooked.has((ab as Node).get_instance_id()):
		_hooked[(ab as Node).get_instance_id()] = true
		(ab as Node).connect("sound", ability_sound)
		if ab is Abilities:
			(ab as Abilities).effect_ended.connect(func(id: String) -> void: audio.release("ability:" + id))

## The ability system's audio hook: its event names to the bible's ids
## (pickup.take.* -> pickup_collect, ready.* -> ability_ready).
func ability_sound(event: String) -> void:
	if not enabled:
		return
	var id := String(ABILITY_SOUNDS.get(event, ""))
	if id == "" and event.begins_with("pickup.take."):
		id = "pickup_collect"
	elif id == "" and event.begins_with("ready."):
		id = "ability_ready"
	if id == "":
		return
	if id in ["shield_on", "magnet_on", "jet_burst"]:
		audio.hold("ability:" + event.get_slice(".", event.get_slice_count(".") - 1), id)
		return
	if id == "slowmo_in":
		audio.hold("ability:slow_motion", "slowmo_loop")
	if player != null and is_instance_valid(player) and id in ["coin", "pickup_collect"]:
		audio.play(id, {"at": player.global_position})
	else:
		audio.play(id)

## The level's simulation clock: the level system's plan clock when the course
## has one, else the run timer (game ticks; stops while dead or paused).
func sim_seconds() -> float:
	if game == null:
		return 0.0
	if game.course != null and is_instance_valid(game.course):
		var c: Variant = game.course.get("clock")
		if c is float:
			return c
	return game.run_time

# --- Attempts ------------------------------------------------------------------

func _on_attempt_ready() -> void:
	if not enabled:
		return
	var entered := false
	var cid := game.course.get_instance_id() if game.course != null and is_instance_valid(game.course) else 0
	if cid != _course_id:
		entered = true
		_course_id = cid
		level_key = level_key_of(game.course)
		_attempts_here = 0
		_restarts_in_row = 0
		_milestones.clear()
		_check_heard.clear()
		_hook_course()
	_level_narrates = game.course != null and is_instance_valid(game.course) and game.course.has_signal("action")
	_hook_traffic()
	_hook_abilities()
	_log_seen = _plan_log().size()
	_attempts_here += 1
	var cut_line := audio.narrator.busy()
	audio.narrator.settings = feel.get("settings") if feel != null else null
	audio.narrator.restart()
	audio.cancel("attempt")
	audio.set_duck("death", false)
	audio.set_duck("checkpoint", false)
	audio.release_all("ability:")
	audio.release("flow_rush")
	audio.release_all("wind:", 0.04)
	audio.release_all("slide", 0.04)
	audio.release_all("hz:", 0.04)
	audio.release_all("engine:", 0.04)
	_engines.clear()
	_speeds.clear()
	_reset_attempt()
	player = game.player
	if player != null and is_instance_valid(player):
		_steps_heard = player.stride.steps
		player.jumped.connect(_on_jumped)
		player.landed.connect(_on_landed)
		player.hopped.connect(_on_hopped)
		player.slide_started.connect(_on_slide)
		player.ledge_assisted.connect(_on_ledge)
		player.face_caught.connect(func(_body: Object) -> void: audio.play("truck_grab"))
		player.thrown.connect(_on_thrown)
		player.died.connect(_on_died)
		player.saved.connect(_on_saved)
	_find_beams()
	var running := game.state == Game.State.RUNNING
	if entered or game.attempts <= 1:
		var canyon := level_key.begins_with("w2.")
		audio.music.select_world(2 if canyon else 1)
		if canyon:
			audio.hold("canyon", "amb_w2_canyon", {"fade_in": 0.8})
		else:
			audio.release("canyon")
		if running:
			audio.music.start_run()
		else:
			audio.music.calm()
		audio.play("level_start")
		if level_key.begins_with("w1."):
			audio.hold("port", "amb_w1_port", {"fade_in": 0.8})
		else:
			audio.release("port")
		_intro()
		return
	audio.music.restart(running)
	audio.play("restart_level" if String(game.get("last_restart")) == "level" else "restart_whoosh")
	_restart_line(cut_line)

func _reset_attempt() -> void:
	_flow_streak_prev = _flow_line
	_idle_prev = _idle_line
	_ended = false
	_left_vehicle = null
	_leave_played = true
	_was_sliding = false
	_flow = 0
	_flow4_for = 0.0
	_flow_line = false
	_idle_for = 0.0
	_idle_line = false
	_dj_prev = true
	_dj_spent = false
	_last_throw_by = null
	_throw_at = -INF
	_struck_type = ""
	_wind.clear()
	_hazard_state.clear()
	_hazard_beep.clear()
	_attempt_t = _seconds

func _on_attempt_started() -> void:
	if not enabled:
		return
	audio.music.start_run()

func _on_attempt_ended(outcome: String) -> void:
	if outcome != "finish":
		_death(outcome)

func _on_died(reason: String) -> void:
	_death(reason)

func _death(reason: String) -> void:
	if _ended or not enabled:
		return
	_ended = true
	audio.play("death")
	var layer := String(DEATH_LAYER.get(reason, ""))
	if layer != "":
		audio.play(layer)
	audio.set_duck("death", true)
	audio.music.drop()
	audio.release_all("ability:")
	audio.release("flow_rush")
	audio.release_all("wind:", 0.04)
	audio.release_all("slide", 0.04)
	audio.release_all("hz:", 0.06)
	_death_line(reason)

func _on_checkpoint(index: int, _seconds_at: float) -> void:
	if not enabled:
		return
	# Leave hazard warnings alone while the radio chirp climbs above traffic.
	if audio.play("checkpoint", {"volume_db": 3.0}):
		audio.set_duck("checkpoint", true, 1.1)
	if level_key.begins_with("w2."):
		audio.play("amb_w2_detail")
	_check_count += 1
	if not _check_heard.has(index) or _check_count % 4 == 0:
		_check_heard[index] = true
		audio.narrator.say(audio.narrator.pick("check"))

func _on_finished(_time: float, _best_before: float) -> void:
	if not enabled:
		return
	_ended = true
	audio.play("finish_gate")
	audio.play("finish_stinger")
	audio.set_duck("finish", true, 3.5)
	audio.music.finish()
	audio.release_all("ability:")
	audio.release("flow_rush")
	audio.release_all("wind:", 0.3)
	audio.release_all("slide", 0.04)
	audio.release_all("hz:", 0.2)
	_restarts_in_row = 0
	if level_key != "":
		var n := int(_finishes.get(level_key, 0)) + 1
		_finishes[level_key] = n
		var which := "a" if n == 1 else ("b" if n == 2 else ("a" if n % 6 == 0 else ("b" if n % 3 == 0 else "")))
		if which != "" and not _level_narrates:
			audio.narrator.say("%s.finish.%s" % [level_key, which], {"delay": FINISH_LINE_DELAY})

func _on_pause_changed(paused: bool) -> void:
	if not enabled:
		return
	audio.play("ui_pause_in" if paused else "ui_pause_out")
	audio.set_paused(paused)

# --- Player events -------------------------------------------------------------

func _on_jumped(how: String) -> void:
	match how:
		"double":
			audio.play("double_jump")
			_dj_spent = true
		"wall":
			audio.play("wall_kick")
		"slide":
			audio.play("jump")
			audio.play("slide_jump_layer")
		_:
			audio.play("jump")

func _on_landed(fall_speed: float, surface: Object) -> void:
	# The thresholds are the first build's: a preset with more gravity lands
	# every jump faster, and that is still an ordinary landing.
	if player != null and is_instance_valid(player) and "tuning" in player:
		fall_speed /= player.tuning.fall_scale()
	if fall_speed >= HARD_LANDING:
		audio.play("land_hard")
	else:
		audio.play("land_soft", {"volume_db": lerpf(-6.0, 0.0, clampf((fall_speed - SOFT_FLOOR) / (HARD_LANDING - SOFT_FLOOR), 0.0, 1.0))})
	if surface is Vehicle and (surface as Vehicle).is_wreck:
		audio.play("land_wreck_layer")

func _on_hopped(_from: Object, _to: Object) -> void:
	audio.play("roof_catch")

func _on_slide(_boost: float) -> void:
	audio.hold("slide", "slide")
	_was_sliding = true

func _on_ledge(_height: float) -> void:
	audio.play("ledge_assist")

func _on_thrown(by: Object, speed: float) -> void:
	_last_throw_by = by
	_throw_at = _seconds
	audio.play("player_thrown", {"volume_db": lerpf(-6.0, 0.0, clampf(speed / 20.0, 0.0, 1.0))})
	if by is Node3D and (by as Node).has_meta("beam"):
		audio.play("gantry_hit", {"at": (by as Node3D).global_position})

func _on_saved(_reason: String) -> void:
	audio.play("airbag_deploy")

## Feel's hit-warning scan found a new threat outside the view: the beep comes
## from where it will hit, and a vehicle sounds its horn, so it can be located.
func threat(t: Dictionary) -> void:
	if not enabled:
		return
	var body: Object = t.get("body", null)
	var at: Vector3 = t.get("point", (body as Node3D).global_position if body is Node3D else Vector3.ZERO)
	audio.play("hazard_warn", {"at": at})
	if body is Vehicle:
		_horn(body as Vehicle)

## Listen to every vehicle of the traffic, those it adds later too (a level
## makes bodies as its plan vehicles come near the runner).
func _hook_traffic() -> void:
	var t := game.traffic
	if t == null or not is_instance_valid(t):
		return
	if not _hooked.has(t.get_instance_id()):
		_hooked[t.get_instance_id()] = true
		t.child_entered_tree.connect(_on_traffic_child)
	for v in t.vehicles:
		_hook_vehicle(v)

func _on_traffic_child(n: Node) -> void:
	if n is Vehicle:
		_hook_vehicle(n as Vehicle)

func _hook_vehicle(v: Vehicle) -> void:
	if not is_instance_valid(v) or _vehicles_hooked.has(v.get_instance_id()):
		return
	_vehicles_hooked[v.get_instance_id()] = true
	v.wrecked.connect(vehicle_wrecked)
	v.warned.connect(vehicle_warned)

## A vehicle signals trouble (hazard lights): its horn.
func vehicle_warned(v: Vehicle) -> void:
	if enabled:
		_horn(v)

## A vehicle became a wreck: a crash by distance, tyres, its engine dies.
func vehicle_wrecked(v: Vehicle, reason: String) -> void:
	if not enabled or player == null or not is_instance_valid(player):
		return
	var d := v.global_position.distance_to(player.global_position)
	if d <= WRECK_SOUND_RANGE:
		audio.play("crash_large" if d < WRECK_NEAR else "crash_small", {"at": v.global_position, "owner": v})
		if reason == "crash":
			audio.play("tyre_squeal", {"follow": v, "owner": v})
		audio.play("engine_die", {"follow": v})
	if d < WRECK_NEAR:
		audio.set_duck("crash", true, 1.4)
	var key := String(_engines.get(v.get_instance_id(), ""))
	if key != "":
		audio.release(key, 0.5)
		_engines.erase(v.get_instance_id())

func _horn(v: Vehicle) -> void:
	var id := v.get_instance_id()
	if _seconds - float(_horned.get(id, -INF)) < HORN_REPEAT:
		return
	_horned[id] = _seconds
	audio.play("horn", {"follow": v, "owner": v})

# --- Every tick ----------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not enabled or game == null or game.paused or audio.reviewing:
		return
	_seconds += dt
	_tick += 1
	if player == null or not is_instance_valid(player):
		return
	if player.alive and not _ended:
		if player.powers.lift_time <= 0.0 and audio.is_held("ability:jet_burst"):
			audio.release("ability:jet_burst")
		_roof_leave()
		_footsteps(dt)
		_slide_end()
		_flow_and_lines(dt)
		_double_jump_ready()
		if not OS.has_feature("web"):
			_wind_layers(dt)
		elif _tick % ENGINE_TICKS == 0:
			_wind_layers(dt * ENGINE_TICKS)
		_beam_warnings()
	_hazards(dt)
	if not _ended and game.course is LevelRun:
		_bridge(game.course as LevelRun)
	_plan_events()
	if _tick % ENGINE_TICKS == 0:
		_engine_pass(dt * float(ENGINE_TICKS))

func _roof_leave() -> void:
	if player.on_ground:
		_left_vehicle = player.ground if player.ground is Vehicle else null
		_leave_played = false
		return
	if not _leave_played and player.air_time >= LEAVE_AIR_TIME:
		_leave_played = true
		if _left_vehicle != null:
			audio.play("roof_leave")

## A footstep on each footfall of the player's stride clock (Stride): the
## hands' arm swing reads the same clock.
func _footsteps(_dt: float) -> void:
	var stride := player.stride
	if stride.steps == _steps_heard:
		return
	_steps_heard = stride.steps
	if not stride.striding:
		return
	audio.play(surface_step(player.ground, player.surface), {"volume_db": lerpf(-4.0, 0.0, clampf((player.surface_speed - 2.0) / 8.0, 0.0, 1.0))})

## Seconds between footsteps at a speed relative to the surface (sound bible).
static func step_interval(v_rel: float) -> float:
	return Stride.interval(v_rel)

## The footstep id for what is under the feet.
static func surface_step(ground: Object, profile: Dictionary) -> String:
	if ground is Node and (ground as Node).has_meta("surface"):
		var m: Variant = (ground as Node).get_meta("surface")
		if m is Dictionary and (m as Dictionary).has("sound"):
			return String(m.sound)
	if float(profile.get("brake", 1.0)) < 0.5:
		return "step_ice"
	if ground is Node and (ground as Node).is_in_group("cargo"):
		return "step_wood"
	if ground is Vehicle:
		match (ground as Vehicle).kind:
			"tanker":
				return "step_grate"
			"flatbed":
				return "step_wood"
		return "step_metal"
	if ground is Node and (String((ground as Node).name).containsn("pad") or String((ground as Node).name).containsn("checkpoint")):
		return "step_pad"
	return "step_metal"

func _slide_end() -> void:
	if _was_sliding and not player.sliding:
		_was_sliding = false
		audio.release("slide", 0.06)

func _double_jump_ready() -> void:
	var now: bool = bool(Feel.double_jump_available(player))
	if now and not _dj_prev and _dj_spent:
		_dj_spent = false
		audio.play("double_jump_ready")
	_dj_prev = now

func _flow_and_lines(dt: float) -> void:
	if player.flow != _flow:
		if player.flow > _flow:
			audio.play("flow_up", {"variation": clampi(player.flow, 1, 4)})
		else:
			audio.play("flow_down")
		_flow = player.flow
		if _flow >= 4:
			audio.hold("flow_rush", "flow_rush", {"fade_in": 0.5})
		else:
			audio.release("flow_rush", 0.4)
	audio.music.set_flow(player.flow)
	if game.state != Game.State.RUNNING:
		return
	_flow4_for = _flow4_for + dt if player.flow >= 4 else 0.0
	if _flow4_for >= FLOW_STREAK and not _flow_line and not _flow_streak_prev:
		_flow_line = true
		audio.narrator.say(audio.narrator.pick("flow"))
	var still := player.on_ground and player.ground is Vehicle
	for a: String in Game.START_INPUTS:
		if Input.is_action_pressed(a):
			still = false
	_idle_for = _idle_for + dt if still else 0.0
	if _idle_for >= IDLE_LINE and not _idle_line and not _idle_prev:
		_idle_line = true
		audio.narrator.say(audio.narrator.pick("idle"))

## How loud the wind is asked to be, as a factor: 0 with its switch off
## (settings "wind"), else the strength of the speed effects (0 to 2).
func wind_scale() -> float:
	var settings: Variant = feel.get("settings") if feel != null else null
	if not settings is Object:
		return 1.0
	if "wind" in settings and not bool(settings.get("wind")):
		return 0.0
	return clampf(float(settings.get("speed_effects")), 0.0, 2.0) if "speed_effects" in settings else 1.0

## The gain a wind layer is at now (dB; -80 is silent).
func wind_db(id: String) -> float:
	return float(_wind.get(id, -80.0))

func _wind_layers(dt: float) -> void:
	var scale := wind_scale()
	var v := player.linear_velocity
	var v_world := Vector2(v.x, v.z).length()
	var v_rel := player.surface_speed
	var v_eff := v_rel if player.on_ground else sqrt(v_rel * v_rel + pow(maxf(-v.y - 5.0, 0.0), 2.0))
	var pitch := 0.94 + 0.12 * clampf(v_eff / 20.0, 0.0, 1.0)
	var k := 1.0 - exp(-dt / 0.12)
	for id: String in WIND:
		var speed := v_world if id == "wind_slow" else v_eff
		var points: Array = WIND[id]
		var g := -80.0 if speed < float(points[0][0]) or scale <= 0.001 else _interp(points, speed) + linear_to_db(scale)
		var cur := float(_wind.get(id, g))
		cur = lerpf(cur, g, k)
		_wind[id] = cur
		var key := "wind:" + id
		if not audio.is_held(key):
			audio.hold(key, id, {"volume_db": cur, "pitch": pitch})
		else:
			audio.set_loop(key, {"volume_db": cur, "pitch": pitch})

## A streaming course never rebuilds the traffic between groups.
func retire_traffic() -> void:
	for id: int in _vehicles_hooked.keys():
		if not is_instance_id_valid(id):
			_vehicles_hooked.erase(id)
			_horned.erase(id)
			_doomed_horned.erase(id)

func _engine_pass(span: float) -> void:
	var traffic := game.traffic
	if traffic == null or not is_instance_valid(traffic) or player == null or not is_instance_valid(player):
		return
	var listener := player.global_position
	var near: Array = []
	var bed := 0
	for v: Vehicle in traffic.vehicles:
		if not is_instance_valid(v) or v.is_wreck:
			continue
		var d := listener.distance_to(v.global_position)
		if v.has_meta("doomed") and d < ENGINE_RANGE and not _doomed_horned.has(v.get_instance_id()):
			_doomed_horned[v.get_instance_id()] = true          # a level's vehicle about to be wrecked on purpose
			_horn(v)
		if d < BED_RANGE:
			bed += 1
		if d < ENGINE_RANGE:
			near.append([d, v])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and (a[1] as Object).get_instance_id() < (b[1] as Object).get_instance_id()))
	var keep := {}
	for i in mini(WEB_ENGINES if OS.has_feature("web") else ENGINES, near.size()):
		var v: Vehicle = near[i][1]
		var id := v.get_instance_id()
		var key := "engine:%d" % id
		keep[id] = key
		var speed := absf(v.speed)
		var pitch := clampf(0.6 + 0.4 * speed / 24.0, 0.6, 1.25)
		var gain := linear_to_db(clampf(0.5 + 0.5 * speed / 24.0, 0.5, 1.2))
		if _speeds.has(id):
			var decel := (float(_speeds[id]) - speed) / span
			if decel >= BRAKE_DECEL and speed > 4.0 and _seconds - float(_braked.get(id, -INF)) >= BRAKE_REPEAT:
				_braked[id] = _seconds
				audio.play("brake_air", {"follow": v, "owner": v})
			if decel < -1.0:
				pitch *= 1.03
				gain += 2.0
		_speeds[id] = speed
		if audio.is_held(key):
			audio.set_loop(key, {"volume_db": gain, "pitch": pitch})
		else:
			audio.hold(key, String(ENGINE_OF.get(v.kind, "engine_heavy")), {"follow": v, "volume_db": gain, "pitch": pitch,
				"fade_in": 0.2, "from": float(id % 977) * 0.0137})
	for id: int in _engines:
		if not keep.has(id):
			audio.release(String(_engines[id]), 0.3)
			_speeds.erase(id)
	_engines = keep
	var bed_db := lerpf(-20.0, 0.0, clampf(float(bed) / 12.0, 0.0, 1.0))
	if audio.is_held("traffic_bed"):
		audio.set_loop("traffic_bed", {"volume_db": bed_db})
	else:
		audio.hold("traffic_bed", "traffic_bed", {"volume_db": bed_db})

## Vehicles whose engines play now (for tests).
func engine_vehicles() -> Array:
	return _engines.keys()

# --- A level's plan ------------------------------------------------------------

func _plan_log() -> Array:
	if game.course == null or not is_instance_valid(game.course):
		return []
	var sim: Variant = game.course.get("sim")
	if not sim is Object:
		return []
	var l: Variant = (sim as Object).get("log")
	return l if l is Array else []

## What the plan did since the last tick that has a sound and no signal: a
## vehicle that explodes (a fuel tanker).
func _plan_events() -> void:
	var entries: Array = _plan_log()
	if entries.size() < _log_seen:
		_log_seen = entries.size()           # the plan was put back (a restart)
	while _log_seen < entries.size():
		var e: Dictionary = entries[_log_seen]
		_log_seen += 1
		if String(e.get("what", "")) != "explode" or not game.course.has_method("body_of"):
			continue
		var body: Variant = game.course.call("body_of", String(e.id))
		var at := Vector3.INF
		if body is Node3D and is_instance_valid(body):
			at = (body as Node3D).global_position
		elif e.has("s") and game.course is LevelRun:
			at = game.road.frame(float(e.s), float(e.side)).origin
		if at.is_finite() and is_instance_valid(player) and at.distance_to(player.global_position) <= HAZARD_RANGE:
			audio.play("explosion", {"at": at, "owner": body})
			if at.distance_to(player.global_position) < WRECK_NEAR:
				audio.set_duck("crash", true, 1.4)

# --- Hazards -------------------------------------------------------------------

func _find_beams() -> void:
	_beams.clear()
	if game.course == null or not is_instance_valid(game.course):
		return
	for n in game.course.find_children("*", "StaticBody3D", true, false):
		if n.has_meta("beam"):
			_beams.append(n as Node3D)

## A fixed gantry ahead: its warning bell while the runner closes on it.
func _beam_warnings() -> void:
	var speed := maxf(Vector2(player.linear_velocity.x, player.linear_velocity.z).length(), 1.0)
	for b in _beams:
		if not is_instance_valid(b):
			continue
		var ahead := float((b.get_meta("beam") as Dictionary).s) - game.player_s
		var key := "hz:beam:%d" % b.get_instance_id()
		if ahead > 0.0 and ahead / speed <= BEAM_WARN:
			if not audio.is_held(key):
				audio.hold(key, "gantry_warn", {"at": b.global_position + Vector3.UP * float((b.get_meta("beam") as Dictionary).bottom)})
		elif audio.is_held(key):
			audio.release(key, 0.2)

## The lift runs on plan time, so a checkpoint restart also restores the
## correct phase of its bell and motor.
func _bridge(run: LevelRun) -> void:
	var lift := run.plan.lift
	if lift == null:
		return
	var t := lift.since(run.sim)
	if t < 0:
		return
	var at := run.road.frame(lift.pivot).origin
	_hazard_loop("hz:lift:bell", "bridge_bell", t < lift.delay, at)
	if audio.is_held("hz:lift:motor") and lift.angle(t) >= lift.max_angle:
		audio.play("bridge_lock", {"at": at})
	_hazard_loop("hz:lift:motor", "bridge_motor", lift.turning(t) > 0, at)

func _hazard_loop(key: String, id: String, wanted: bool, at: Vector3) -> void:
	if wanted:
		if not audio.is_held(key):
			audio.hold(key, id, {"at": at})
		else:
			audio.set_loop(key, {"at": at})
	elif audio.is_held(key):
		audio.release(key, 0.12)

## Each obstacle has a distinct warning and active phase. Follow moving
## threats rather than leaving their sound at the plan trigger.
func _hazards(dt: float) -> void:
	var hz: Variant = _hazards_node()
	if not hz is Node or player == null or not is_instance_valid(player):
		return
	var list: Variant = (hz as Node).get("list")
	if not list is Array:
		return
	for h: Variant in list:
		if not h is Node3D or not is_instance_valid(h):
			continue
		var node := h as Node3D
		var hid := String(node.get("id"))
		var type := String(node.get("type"))
		var st := String(node.get("state"))
		var kit: Dictionary = HAZARD_SOUNDS.get(type, {})
		var key := "hz:" + hid
		var at := node.global_position
		if type == "fire_front" and node.get("fire") is Node3D:
			at = (node.get("fire") as Node3D).global_position
		elif type == "cluster_ram" and node.get("ram") is Node3D:
			at = (node.get("ram") as Node3D).global_position
		var near := at.distance_to(player.global_position) <= HAZARD_RANGE and player.alive and not _ended
		if type == "wind_gust" and node is Hazard:
			# A band can blow continuously. Cue the approach once, then
			# hold only while the runner is in the actual lane rectangle.
			var gust := node as Hazard
			var p := gust.road_point(player.global_position)
			var ahead := gust.ahead_of_runner()
			var inside := st == "active" and LevelWind.inside(node.get("band"), Vector2(p.z, p.x))
			if near and ahead > 0 and ahead <= player.linear_velocity.length() * 0.6 and st != "off" and not _hazard_state.has(hid):
				audio.play("gust_warn", {"at": at})
				_hazard_state[hid] = "heard"
			_hazard_loop(key, "gust_loop", near and inside, at)
			continue
		var warning := bool(node.get("warning"))
		var previous := String(_hazard_state.get(hid, "off"))
		if near and st != previous:
			if st == "active" and kit.has("active"):
				audio.play(String(kit.active), {"at": at})
			if previous == "active" and kit.has("off"):
				audio.play(String(kit.off), {"at": at})
		_hazard_state[hid] = st
		var warn := st == "warn" or (warning and (st != "active" or type == "low_gantry"))
		# Crossover lamps stay lit permanently after firing. Once the
		# runner is through the cones, they are no longer a threat.
		if type == "head_on" and node is Hazard and (node as Hazard).ahead_of_runner() < -5.0:
			warn = false
		if kit.has("warn"):
			_hazard_loop(key, String(kit.warn), near and warn, at)
		if kit.has("loop"):
			var active := warning if type == "fire_front" else st == "active"
			_hazard_loop(key + ":active", String(kit.loop), near and active, at)
		if warn and near and not kit.has("warn") and type != "fire_front":
			var t := float(_hazard_beep.get(hid, 0.0)) - dt
			if t <= 0.0:
				t = HAZARD_BEEP
				audio.play("hazard_warn", {"at": at, "owner": node})
			_hazard_beep[hid] = t
		else:
			_hazard_beep.erase(hid)

func _hook_course() -> void:
	var c := game.course
	if c == null or not is_instance_valid(c) or _hooked.has(c.get_instance_id()):
		return
	_hooked[c.get_instance_id()] = true
	if c.has_signal("action"):
		c.connect("action", _on_course_action)
	if c.has_signal("run_recorded"):
		c.connect("run_recorded", _on_run_recorded)
	if c is LevelRun:
		var run := c as LevelRun
		run.score.coin_taken.connect(func(_id: String) -> void: ability_sound("coin.take"))
		run.score.trick.connect(_on_trick)
	var hz: Variant = c.get("hazards")
	if hz is Node:
		watch_hazards(hz as Node)

func _on_trick(_title: String, points: int, multiplier: int) -> void:
	var id := "trick_big" if points >= 500 else ("trick_medium" if points >= 200 else "trick_small")
	audio.play(id, {"pitch": 1.0 + 0.04 * multiplier, "volume_db": -5.0})

## Listen to a hazards node (the level system's LevelHazards, or anything with
## `list` of hazards, `hazard(id)` and the signals `struck` and `near_miss`).
## The course's own `hazards` is watched without asking.
func watch_hazards(hz: Node) -> void:
	_watched = hz
	if _hooked.has(hz.get_instance_id()):
		return
	_hooked[hz.get_instance_id()] = true
	if hz is LevelHazards:
		var level := hz as LevelHazards
		level.boost_pads.connect("boosted", func(_id: String) -> void: audio.play("boost_pad"))
		for h in level.list:
			if h.has_signal("lane_opened"):
				h.connect("lane_opened", _on_lane_opened)
			if h.has_signal("boom_broken"):
				h.connect("boom_broken", _on_boom.bind(h))
	if hz.has_signal("struck"):
		hz.connect("struck", _on_hazard_struck)
	if hz.has_signal("near_miss"):
		hz.connect("near_miss", _on_near_miss)

func _on_lane_opened(at: Vector3) -> void:
	if enabled and not _ended and is_instance_valid(player) and player.alive and player.global_position.distance_to(at) <= HAZARD_RANGE:
		# Shorten the mechanical lock's clunk to a relay clack at the green lamp.
		audio.play("bridge_lock", {"at": at, "pitch": 1.75, "volume_db": -2.0})

func _on_boom(_lane: int, booth: Node3D) -> void:
	audio.play("boom_break", {"at": booth.global_position})

func _hazards_node() -> Variant:
	if _watched != null and is_instance_valid(_watched):
		return _watched
	return game.course.get("hazards") if game.course != null and is_instance_valid(game.course) else null

func _hazard_node(hid: String) -> Node3D:
	var hz: Variant = _hazards_node()
	if hz is Node and (hz as Node).has_method("hazard"):
		return (hz as Node).call("hazard", hid) as Node3D
	return null

func _on_hazard_struck(hid: String, _effect: String) -> void:
	var h := _hazard_node(hid)
	if h == null:
		return
	_struck_type = String(h.get("type"))
	var kit: Dictionary = HAZARD_SOUNDS.get(_struck_type, {})
	if kit.has("hit"):
		audio.play(String(kit.hit), {"at": h.global_position})

func _on_near_miss(_hid: String) -> void:
	audio.play("near_miss_whoosh")
	_near_count += 1
	if _near_count % 4 == 1 and _seconds - _last_near >= 20.0:
		_last_near = _seconds
		audio.narrator.say(audio.narrator.pick("near"))

## The level system's event actions: a narrated line plays its voice (the
## level shows the text itself, so no second subtitle).
func _on_course_action(_event_id: String, what: Dictionary) -> void:
	match String(what.get("type", "")):
		"narrate":
			if game.challenge.get("mode") == "mirror" and what.get("line") in Challenge.ROUTE_CALLS:
				return
			audio.narrator.say(String(what.get("line", "")), {"subtitle": false})
		"music":
			audio.music.cue(String(what.get("cue", "")))

## The level system's results: a star sound per star, then the results line.
func _on_run_recorded(record: Dictionary, result: Dictionary) -> void:
	if bool(result.get("new_best_time", false)) or bool(result.get("new_best_score", false)):
		audio.play("new_best", {"delay": 2.5, "tag": "attempt", "volume_db": -5.0})
	var stars := int(record.get("stars", 0))
	for i in 3:
		if i < stars:
			audio.play("star_award", {"variation": i + 1, "delay": 1.0 + STAR_GAP * float(i)})
		else:
			audio.play("star_empty", {"delay": 1.0 + STAR_GAP * float(i)})
	var after := 1.0 + STAR_GAP * 3.0 + 1.2
	if stars >= 3 and level_key != "" and not _three_stars.has(level_key):
		_three_stars[level_key] = true
		audio.narrator.say(audio.narrator.pick("stars3"), {"delay": after})
	elif int(_finishes.get(level_key, 0)) == 1 and _attempts_here >= 5:
		audio.narrator.say(audio.narrator.pick("first"), {"delay": after})

# --- Narrator rules ------------------------------------------------------------

## "w1.l1" for the First Run (level 1-1) and for level ids that name a world
## and a level ("1-1", "w1/01_clock_in", "w1.l1"); "" otherwise.
static func level_key_of(course: Node) -> String:
	if course == null or not is_instance_valid(course):
		return ""
	var id := String(course.get("id"))
	if id == "run":
		return "w1.l1"
	var re := RegEx.new()
	re.compile("^w?([1-5])\\D+?l?0*([1-8])(\\D|$)")
	var m := re.search(id)
	return "w%s.l%s" % [m.get_string(1), m.get_string(2)] if m != null else ""

func _intro() -> void:
	if level_key == "" or _level_narrates:
		return
	var n := int(_intro_turn.get(level_key, 0))
	_intro_turn[level_key] = n + 1
	audio.narrator.say("%s.intro.%s" % [level_key, ["a", "b", "c"][n % 3]], {"delay": 0.3})

func _death_line(reason: String) -> void:
	var bank := String(DEATH_BANK.get(reason, "death.road"))
	if _struck_type != "" and HAZARD_BANK.has(_struck_type):
		bank = String(HAZARD_BANK[_struck_type])
	elif _last_throw_by != null and _seconds - _throw_at <= THROW_MEMORY and reason in ["road", "fell"]:
		bank = "death.thrown"
	_deaths_since_line += 1
	var lasted := _seconds - _attempt_t
	var first := not _causes_heard.has(bank)
	var speak := lasted >= QUIP_MIN_ATTEMPT and not _last_death_had_line and _seconds - _last_quip >= QUIP_GAP \
		and (first or _deaths_since_line >= 3)
	_last_death_had_line = speak
	if not speak:
		return
	_deaths_since_line = 0
	_last_quip = _seconds
	_causes_heard[bank] = true
	var id := audio.narrator.first_of(bank) if first else audio.narrator.pick(bank)
	audio.narrator.say(id, {"delay": QUIP_DELAY})

func _restart_line(cut_line: bool) -> void:
	_restarts_in_row += 1
	if _attempts_here in RETRY_MILESTONES and not _milestones.has(_attempts_here):
		_milestones[_attempts_here] = true
		audio.narrator.say("retry.%d" % _attempts_here)
		return
	if cut_line or _last_death_had_line or _restarts_in_row < 3 or _seconds - _last_ack < ACK_GAP:
		return
	if _restarts_in_row % 6 == 3:
		_last_ack = _seconds
		audio.narrator.say(audio.narrator.pick("restart"))

static func _interp(points: Array, x: float) -> float:
	if x <= float(points[0][0]):
		return float(points[0][1])
	for i in range(1, points.size()):
		if x <= float(points[i][0]):
			var a: Array = points[i - 1]
			var b: Array = points[i]
			return lerpf(float(a[1]), float(b[1]), (x - float(a[0])) / (float(b[0]) - float(a[0])))
	return float(points[-1][1])
