## Audio events test: every wired game event calls its sound event id. First a
## short bot run on the First Run (runner bot, accelerated: no person plays)
## records the calls the game makes on its own; then the rarer events are
## raised on the real game (player signals, vehicle warnings and wrecks,
## deaths by cause, retry and level restart, pause, Flow, stars); last, the build-2 Clock In fixture, played by its own bot, checks that a level's
## events, hazards, crash, checkpoint and finish reach the sounds. It asserts on Audio's recorded calls, never on sound: headless audio
## plays nothing. It steps physics frames and never reads a clock.
extends SceneTree

const T := 1.0 / 120.0
const LEVEL := "res://tests/level/fixtures/clock_in_build2.gd"

var check := Check.new("audio_events")
var game: Game
var audio: Audio
var sounds: GameSounds

func _initialize() -> void:
	await process_frame
	GameSettings.path = "user://audio_events_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	audio = game.feel.audio
	sounds = game.feel.sounds
	await _bot_run()
	await _player_events()
	await _world_events()
	await _deaths_and_restarts()
	await _run_events()
	await _level_run()
	check.ok("no silent events in either automated run", audio.silent.is_empty(), str(audio.silent))
	audio.stop_all()
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	check.finish(self)

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame

func _count(id: String) -> int:
	return int(audio.counts.get(id, 0))

## Calls of `id` since call number `from` (index into audio.calls).
func _since(from: int, id: String) -> int:
	var n := 0
	for i in range(from, audio.calls.size()):
		if String(audio.calls[i].id) == id:
			n += 1
	return n

func _ids_since(from: int) -> Array[String]:
	var out: Array[String] = []
	for i in range(from, audio.calls.size()):
		out.append(String(audio.calls[i].id))
	return out

# --- A bot run ----------------------------------------------------------------

func _bot_run() -> void:
	game.load_track("run")
	await _ticks(2)
	check.ok("level start: plays level_start and the music is calm while the world waits", _count("level_start") >= 1 and audio.music.state == "calm")
	check.ok("level start: the narrator queues the level's intro", audio.narrator.outcome_of("w1.l1.intro.a") != "" or audio.narrator.outcome_of("w1.l1.intro.b") != "")
	game.set_bot("runner")
	var most_engines := 0
	var most_vehicles := 0
	var most_crashes := 0
	var running_ticks := 0
	var ground_spans: Array[int] = []
	var span := 0
	for i in int(70.0 / T):
		await physics_frame
		if game.player.on_ground and game.player.surface_speed >= 1.0 and not game.player.sliding:
			running_ticks += 1
			span += 1
		elif span > 0:
			ground_spans.append(span)
			span = 0
		most_engines = maxi(most_engines, audio.held("engine:").size())
		most_vehicles = maxi(most_vehicles, audio.in_budget("vehicles"))
		most_crashes = maxi(most_crashes, audio.in_budget("crashes"))
		if game.state == Game.State.FINISHED or game.state == Game.State.DEAD:
			break
	await _ticks(60)
	var outcome := "finished" if game.state == Game.State.FINISHED else String(game.outcome)
	game.set_bot("")
	check.fact("bot_run", outcome)
	check.fact("bot_running_ticks", running_ticks)
	check.fact("bot_ground_spans", ground_spans)
	check.fact("bot_run_calls", audio.counts.duplicate())
	check.ok("bot run (runner bot, accelerated): the First Run ends in a finish", game.state == Game.State.FINISHED, outcome)
	check.ok("bot run: jumps play jump", _count("jump") >= 3)
	check.ok("bot run: landings play land_soft or land_hard", _count("land_soft") + _count("land_hard") >= 3)
	var steps := 0
	for id: String in audio.counts:
		if id.begins_with("step_"):
			steps += int(audio.counts[id])
	check.ok("bot run: footsteps play (the runner bot hops at once; a steady run is checked below)", steps >= 1, str(steps))
	check.ok("bot run: leaving a roof plays roof_leave, catching another plays roof_catch", _count("roof_leave") >= 1 and _count("roof_catch") >= 1)
	check.ok("bot run: the wind layers are held", _count("wind_slow") >= 1 and _count("wind_mid") >= 1 and _count("wind_fast") >= 1)
	check.ok("bot run: engines are held on vehicles by kind", _count("engine_heavy") + _count("engine_van") + _count("engine_bus") >= 3)
	check.ok("bot run: never more than 8 engines at once", most_engines <= GameSounds.ENGINES and most_engines >= 1, str(most_engines))
	check.ok("bot run: the vehicles budget holds (16)", most_vehicles <= 16, str(most_vehicles))
	check.ok("bot run: the crashes budget holds (6)", most_crashes <= 6, str(most_crashes))
	check.ok("bot run: checkpoints play checkpoint", _count("checkpoint") >= 1)
	check.ok("bot run: the finish plays the gate and the stinger", _count("finish_gate") == 1 and _count("finish_stinger") == 1)
	check.ok("bot run: the finish fades the music out", audio.music.state == "finished")
	check.ok("bot run: the music ran with the clock", audio.music.seeks >= 1 and audio.music.clock.seconds() == game.run_time)
	check.ok("bot run: every call has a frame", audio.calls.all(func(c: Dictionary) -> bool: return c.has("frame")))

# --- Player events ---------------------------------------------------------------

func _fresh() -> void:
	game.restart_level()
	await _ticks(2)
	Input.flush_buffered_events()            # a bot's last key event may still be queued
	for a in InputMap.get_actions():
		Input.action_release(a)
	audio.time += 1.0

func _player_events() -> void:
	await _fresh()
	var p := game.player
	var at := audio.calls.size()
	Input.action_press("move_forward")
	var ran := 0
	var footfalls := p.stride.steps
	var on_footfall := true
	var fell := false                    # the clock counted a footfall in the tick before
	for i in 100:
		var steps_before := p.stride.steps
		var calls_before := audio.calls.size()
		await physics_frame
		if p.on_ground and p.surface_speed >= 1.0:
			ran += 1
		# A footstep is heard for each footfall the stride clock counts (the
		# player's tick counts it; the sounds' next tick plays it), and at no other time.
		var heard := false
		for k in range(calls_before, audio.calls.size()):
			heard = heard or String(audio.calls[k].id).begins_with("step_")
		on_footfall = on_footfall and heard == fell
		fell = p.stride.steps != steps_before
	footfalls = p.stride.steps - footfalls
	Input.action_release("move_forward")
	var step_t: Array[float] = []
	for i in range(at, audio.calls.size()):
		if String(audio.calls[i].id).begins_with("step_"):
			step_t.append(float(audio.calls[i].t))
	var spaced := true
	for i in range(1, step_t.size()):
		if step_t[i] - step_t[i - 1] < GameSounds.step_interval(16.0) - 0.01:
			spaced = false
	check.ok("footsteps: running off the start plays footsteps, never closer than the fastest interval", step_t.size() >= 1 and spaced, "%d steps in %d running ticks %s" % [step_t.size(), ran, step_t])
	check.ok("footsteps: one for each footfall of the player's stride clock, on its tick (the clock the hands' arm swing reads)", on_footfall and absi(footfalls - step_t.size()) <= 1 and footfalls >= 1, "%d footfalls, %d steps" % [footfalls, step_t.size()])
	await _fresh()
	p = game.player
	at = audio.calls.size()
	p.jumped.emit("jump")
	audio.time += 0.1
	p.jumped.emit("double")
	audio.time += 0.1
	p.jumped.emit("wall")
	audio.time += 0.1
	p.jumped.emit("slide")
	audio.time += 0.1
	p.landed.emit(15.0, null)
	audio.time += 0.1
	p.landed.emit(4.0, null)
	audio.time += 0.1
	p.face_caught.emit(null)
	p.ledge_assisted.emit(0.4)
	audio.time += 0.1
	p.thrown.emit(null, 12.0)
	audio.time += 0.1
	p.saved.emit("road")
	var got := _ids_since(at)
	for pair in [["jump", "jump"], ["double", "double_jump"], ["wall", "wall_kick"], ["slide jump", "slide_jump_layer"],
			["hard landing (15 m/s)", "land_hard"], ["soft landing (4 m/s)", "land_soft"], ["ledge assist", "ledge_assist"], ["truck grab", "truck_grab"],
			["thrown by a vehicle", "player_thrown"], ["free save", "airbag_deploy"]]:
		check.ok("player: %s plays %s" % pair, pair[1] in got)
	at = audio.calls.size()
	for pair in [["power.air_dash", "air_dash"], ["power.grapple", "grapple_fire"], ["tool.stomp.land", "stomp_impact"],
			["pickup.take.nitro", "pickup_collect"], ["pickup.use.shield", "shield_on"], ["ready.ability", "ability_ready"],
			["refused", "ability_denied"], ["coin.take", "coin"]]:
		audio.time += 0.1
		game.abilities.sound.emit(String(pair[0]))
		check.ok("abilities: the hook's %s plays %s" % pair, _since(at, String(pair[1])) == 1)
	p.slide_started.emit(1.0)
	check.ok("player: a slide holds the slide loop", audio.is_held("slide") and _count("slide") >= 1)
	await _ticks(2)
	check.ok("player: the slide loop is released when the slide ends", not audio.is_held("slide"))
	# Double jump spent -> available again.
	p.set("_double_used", true)
	p.jumped.emit("double")
	await _ticks(2)
	var before := _count("double_jump_ready")
	p.set("_double_used", false)
	await _ticks(2)
	check.ok("player: the double jump coming back plays double_jump_ready", _count("double_jump_ready") == before + 1)
	# Flow.
	at = audio.calls.size()
	p.flow = 2
	await _ticks(2)
	p.flow = 0
	await _ticks(2)
	check.ok("Flow: up plays flow_up, down plays flow_down", _since(at, "flow_up") == 1 and _since(at, "flow_down") == 1)
	# Surfaces.
	check.ok("footsteps: a tanker's grate, a flatbed's boards, a cargo crate, a pad, ice",
		GameSounds.surface_step(_vehicle_of("tanker"), {}) == "step_grate" and GameSounds.surface_step(_vehicle_of("flatbed"), {}) == "step_wood"
		and GameSounds.surface_step(null, {"brake": 0.2}) == "step_ice" and GameSounds.surface_step(_named("CheckpointPad"), {}) == "step_pad"
		and GameSounds.surface_step(_vehicle_of("van"), {}) == "step_metal")
	check.ok("footsteps: faster steps at speed (0.5 s at 1 m/s, 0.36 s at 6 m/s, 0.28 s at 16 m/s)",
		is_equal_approx(GameSounds.step_interval(1.0), 0.5) and is_equal_approx(GameSounds.step_interval(6.0), 0.36) and is_equal_approx(GameSounds.step_interval(16.0), 0.28))

func _vehicle_of(kind: String) -> Vehicle:
	var v := Vehicle.new()
	v.kind = kind
	v.queue_free()
	return v

func _named(n: String) -> Node:
	var x := Node.new()
	x.name = n
	x.queue_free()
	return x

# --- Vehicles ---------------------------------------------------------------------

func _world_events() -> void:
	await _fresh()
	Input.action_press("move_forward")
	await _ticks(2)
	Input.action_release("move_forward")
	await _ticks(30)
	var near: Vehicle = null
	var best := INF
	for v: Vehicle in game.traffic.vehicles:
		if is_instance_valid(v) and not v.is_wreck:
			var d := v.global_position.distance_to(game.player.global_position)
			if d < best:
				best = d
				near = v
	check.ok("vehicles: a vehicle near the runner", near != null)
	var at := audio.calls.size()
	near.warn()
	await _ticks(2)
	check.ok("vehicles: a vehicle in trouble sounds its horn", _since(at, "horn") == 1)
	check.ok("vehicles: and its beacon beeps", _since(at, "hazard_warn") >= 1 or near.get_node_or_null("HazardBeacon") != null)
	at = audio.calls.size()
	near.wreck("crash")
	await _ticks(2)
	var crash := "crash_large" if best < GameSounds.WRECK_NEAR else "crash_small"
	check.ok("vehicles: a wreck nearby plays %s at the vehicle" % crash, _since(at, crash) == 1)
	check.ok("vehicles: a crash wreck squeals its tyres", _since(at, "tyre_squeal") == 1)
	check.ok("vehicles: its engine dies", _since(at, "engine_die") == 1)
	# A threat from behind: the beep comes from where it will hit, not from the listener.
	at = audio.calls.size()
	var behind := game.player.global_position - game.player.global_transform.basis.z * -20.0
	sounds.threat({"body": null, "point": behind})
	var c: Dictionary = audio.calls[-1]
	check.ok("threat from behind: hazard_warn is placed at the threat (3D, locatable)", String(c.id) == "hazard_warn" and c.has("at") and (c.at as Vector3).is_equal_approx(behind))
	var other: Vehicle = null
	for v: Vehicle in game.traffic.vehicles:
		if is_instance_valid(v) and not v.is_wreck and v != near:
			other = v
			break
	sounds.threat({"body": other, "point": other.global_position})
	check.ok("threat from behind: a vehicle threat sounds its horn from the vehicle", _since(at, "horn") == 1 and audio.calls[-1].has("at"))
	# A gantry beam ahead: the warning bell while closing, then a hit when thrown by it.
	var beam := StaticBody3D.new()
	beam.set_meta("beam", {"s": game.player_s + 8.0, "bottom": 2.0, "depth": 1.0})
	game.course.add_child(beam)
	sounds._find_beams()
	game.player.linear_velocity = Vector3(0, 0, -10)
	at = audio.calls.size()
	await _ticks(2)
	check.ok("gantry: closing on a beam holds gantry_warn", _since(at, "gantry_warn") == 1 and not audio.held("hz:beam:").is_empty())
	at = audio.calls.size()
	game.player.thrown.emit(beam, 10.0)
	check.ok("gantry: thrown by the beam plays gantry_hit", _since(at, "gantry_hit") == 1)
	beam.queue_free()

# --- A level of the level system ----------------------------------------------

## Build-2 Clock In played by the level system's own bot (accelerated,
## no person plays): its events, hazards, crash, checkpoint, finish and stars
## reach the entry point by their ids through what the level exposes.
func _level_run() -> void:
	var stars_before := _count("star_award") + _count("star_empty")
	var said_from := audio.narrator.log.size()
	game.load_level(LEVEL, "standard")
	await _ticks(2)
	var course := game.course as LevelRun
	check.ok("level: Clock In loads as a LevelRun with its hazards", course != null and course.hazards != null)
	check.ok("level: the beat clock reads the level's plan clock", audio.clock.seconds() == course.clock)
	var narrated: Array[String] = []
	course.action.connect(func(_e: String, what: Dictionary) -> void:
		if String(what.get("type", "")) == "narrate":
			narrated.append(String(what.line)))
	var bot := LevelBotRun.make_bot(game, 1, LevelBot.FAST)
	var at := audio.calls.size()
	var clock_ok := true
	var gantry_held := false
	var seen_doomed := false
	for i in int(90.0 / T):
		await physics_frame
		if absf(audio.clock.seconds() - course.clock) > 1e-6:
			clock_ok = false
		if not audio.held("hz:g1").is_empty():
			gantry_held = true
		for v in game.traffic.vehicles:
			if is_instance_valid(v) and v.has_meta("doomed"):
				seen_doomed = true
		if game.state == Game.State.FINISHED or bot.stopped:
			break
	await _ticks(int(4.0 / T))
	var ids := _ids_since(at)
	check.fact("level_calls", ids.reduce(func(d: Dictionary, id: String) -> Dictionary:
		d[id] = int(d.get(id, 0)) + 1
		return d, {}))
	check.fact("level_narrator", audio.narrator.log.slice(maxi(0, audio.narrator.log.size() - 12)))
	check.ok("level bot (accelerated): Clock In finished", game.state == Game.State.FINISHED, str(game.outcome))
	check.ok("level: the beat clock stayed on the plan clock every tick", clock_ok)
	var intros: Array = audio.narrator.log.slice(said_from).filter(func(e: Dictionary) -> bool: return String(e.id).begins_with("w1.l1.intro."))
	check.ok("level: its intro event says w1.l1.intro.a through the narrator, and the game adds no second intro",
		"w1.l1.intro.a" in narrated and intros.size() == 1 and String(intros[0].id) == "w1.l1.intro.a" and String(intros[0].outcome).begins_with("played"), str(intros))
	check.ok("level: its finish event says w1.l1.finish.a", "w1.l1.finish.a" in narrated and audio.narrator.outcome_of("w1.l1.finish.a") != "")
	check.ok("level: the low gantry g1 holds its warning bell while its warning shows", gantry_held and "gantry_warn" in ids)
	check.ok("level: the signalled crash: the doomed van sounds its horn and its wreck a crash", seen_doomed and "horn" in ids and ("crash_small" in ids or "crash_large" in ids))
	check.ok("level: the checkpoint plays checkpoint", "checkpoint" in ids)
	check.ok("level: the last-stretch music event tightens the music", "last_stretch" in audio.music.cues)
	check.ok("level: the finish plays the stinger", "finish_stinger" in ids)
	check.ok("level: run_recorded plays the stars", _count("star_award") + _count("star_empty") >= stars_before + 3)
	check.ok("level: the run's engines are capped at 8 in a level of many vehicles", audio.held("engine:").size() <= GameSounds.ENGINES)
	# The real LevelHazards' signals: a strike and a near miss by hazard id.
	at = audio.calls.size()
	course.hazards.struck.emit("g1", "throw")
	course.hazards.near_miss.emit("g1")
	check.ok("level hazards: a strike by g1 (a low gantry) plays gantry_hit, a near miss near_miss_whoosh", _since(at, "gantry_hit") == 1 and _since(at, "near_miss_whoosh") == 1)
	game.set_bot("")
	sounds._struck_type = ""

# --- Deaths, retries, pause -------------------------------------------------------

func _deaths_and_restarts() -> void:
	for pair in [["road", "death_road"], ["fell", "death_fall"], ["crushed", "player_crush"]]:
		await _fresh()
		Input.action_press("move_forward")
		await _ticks(2)
		Input.action_release("move_forward")
		await _ticks(10)
		var at := audio.calls.size()
		game.player.die(String(pair[0]))
		await _ticks(1)
		check.ok("death by %s: plays death and %s" % pair, _since(at, "death") == 1 and _since(at, String(pair[1])) == 1, ", ".join(_ids_since(at)))
		check.ok("death by %s: ducks the world and drops the music" % pair[0], audio.ducked("death") and audio.ducked("death_music"))
		at = audio.calls.size()
		game.restart()
		check.ok("retry after %s: restart_whoosh on the same frame, control at once" % pair[0], _since(at, "restart_whoosh") == 1 and game.state != Game.State.DEAD)
		check.ok("retry after %s: the world duck lifts at once" % pair[0], not audio.ducked("death"))
	var at := audio.calls.size()
	game.restart_level()
	check.ok("level restart: plays restart_level", _since(at, "restart_level") == 1)
	await _ticks(2)
	Input.action_press("move_forward")
	await _ticks(2)
	Input.action_release("move_forward")
	at = audio.calls.size()
	game.set_paused(true)
	check.ok("pause: ui_pause_in, the world's sounds pause", _since(at, "ui_pause_in") == 1 and audio.ducked("pause"))
	game.set_paused(false)
	check.ok("pause: ui_pause_out on resume", _since(at, "ui_pause_out") == 1 and not audio.ducked("pause"))

# --- Results ------------------------------------------------------------------------

func _run_events() -> void:
	var at := audio.calls.size()
	sounds._on_run_recorded({"stars": 2}, {})
	await _ticks(int(3.0 / T))
	check.ok("stars: two stars play star_award twice and star_empty once", _since(at, "star_award") == 2 and _since(at, "star_empty") == 1)
	var awards: Array = []
	for i in range(at, audio.calls.size()):
		if String(audio.calls[i].id) == "star_award":
			awards.append(audio.calls[i])
	check.ok("stars: one after another (0.45 s apart)", awards.size() == 2 and absf(float(awards[1].t) - float(awards[0].t) - GameSounds.STAR_GAP) < 0.03)
	sounds._on_run_recorded({"stars": 3}, {})
	await _ticks(int(4.0 / T))
	check.ok("stars: three stars call a three-star line once", audio.narrator.log.any(func(e: Dictionary) -> bool: return String(e.id).begins_with("stars3.")))
	at = audio.narrator.log.size()
	sounds._on_course_action("e1", {"type": "narrate", "line": "story.w1.l8.reroute"})
	check.ok("level events: a narrate action says its line (the level shows the text)", audio.narrator.log.size() > at or not audio.narrator._incoming.is_empty())
