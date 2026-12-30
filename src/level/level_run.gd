## A level being played: the course object the game runs (see Game.load_course
## and src/course.gd, whose members this class has under the same names).
## It builds the road and the statics from a LevelDef, keeps the level's plan
## simulation running, and turns the plan's vehicles into physical ones while
## they are near the runner.
##
## The plan (LevelSim) is the conductor: it knows every vehicle's flow and
## what its driver should want (speed, lane, a wreck, an exit). Near the
## runner a vehicle is a physical Vehicle that the plan only gives orders to;
## its place and speed are read back from the physics. Far away it moves on
## the plan's rails and costs almost nothing.
##
## A checkpoint restart is place(section): the plan's formation for that
## section, built from the definition alone, never from saved world state.
class_name LevelRun
extends Node3D

signal checkpoint_reached(index: int, seconds: float)
signal finished(seconds: float)
signal failed(reason: String)
## An event action the plan does not carry out itself: narrate, music, camera,
## sign, collapse, open. The HUD, sound and hazards listen.
signal action(event_id: String, what: Dictionary)
## A finish: `run` is what Progress.record_run() takes, `result` what it
## returned ({} when the run was not saved: a bot's run, or a headless one).
signal run_recorded(run: Dictionary, result: Dictionary)
## An attempt that ended without a finish (a level restart or leaving the level).
signal attempt_recorded(level_id: String, difficulty: String, died: bool)

const CHECKPOINT_APPROACH := 115.0    # metres of run-up where the next marker is shown
## Plan vehicles become physical inside this stretch around the runner
## (metres behind and ahead) and stop being physical outside the outer one.
const NEAR_BEHIND := 80.0
const NEAR_AHEAD := 260.0
## The road goes on this far past the end of the level's path, and traffic
## leaves the level this far before the road's end: nothing drives off the end
## of the world in sight of the finish.
const ROAD_AFTER := 340.0
const LEAVE_BEFORE_END := 30.0
const FAR_BEHIND := 105.0
const FAR_AHEAD := 295.0
const HEADWAY := 0.05
## At most this many vehicles are physical at once (the design's budget);
## beyond it only those this close to the runner are added.
const MAX_BODIES := 80
## Vehicles with a body further than this from the runner ride on rails (the
## core's Vehicle.on_rails: the same driver, no wheel physics). The runner
## cannot reach one that far off within the second it takes to be back on its
## wheels.
const RAILS_BEYOND := 60.0
## An upper road's surface starts this far before its own line does, and its
## traffic gets bodies from this far before it joins the main road's side.
const UPPER_BEFORE := 400.0
const UPPER_APPROACH := 150.0
const ALWAYS_NEAR := 70.0
## An on-ramp comes in at road level from outside the road, RAMP_LENGTH long,
## closing on the outer lane by RAMP_ANGLE metres per metre, and reaches the
## side lane where it joins. (It cannot come up from below: an exit lane a
## little before it on the same side drops away under it.) An exit lane starts
## LevelSim.EXIT_APPROACH before its nose and runs on a little past its end.
const RAMP_LENGTH := 150.0
const RAMP_ANGLE := 0.12
## The on-ramp's lane runs on at least this far past the joining point: a truck
## needs that long to move wholly into the outer lane.
const MERGE_LENGTH := 110.0
const STRIP_WIDTH := 4.2
const HAZARDS_SCRIPT := "res://src/level/hazards/level_hazards.gd"

var def: LevelDef
var plan: LevelPlan
var difficulty := "standard"
var sim: LevelSim
var road: Road
var traffic: Traffic
## The upper roads (an express viaduct): id -> {"geo": LevelUpper, "road": Road, "traffic": Traffic}.
var uppers := {}
## Oncoming traffic's road, traffic and crashes (null on a level without any).
var oncoming: LevelOncomingRun = null
var cross: LevelCrossRun = null      # a crossing's road, traffic and signal (LevelCrossRun), null without one
## The level's lift bridge in the game, when it has one.
var lift_bridge: LiftBridge
var updrafts: Array[LevelUpdraft] = []
var id := ""
var title := ""
var finish_s := 0.0
var kill_depth := 30.0
## The section a restart returns to (an index into the level's sections).
var restart_section := 0
var checkpoint_markers := {}     # playable section index -> its world marker
## Where on the start vehicle the runner stands; not finite means the vehicle's own stand point.
var start_local := Vector3.INF
## Seconds on the plan clock (the timer of an undisturbed run).
var plan_time: float:
	get:
		return sim.time if sim != null else 0.0
## The plan clock between the plan's steps: what moving hazard parts follow.
var clock: float:
	get:
		return sim.time + _acc if sim != null else 0.0
## The hazards' clock: the plan clock less the time a Freeze has held them.
var hazard_clock: float:
	get:
		return clock - sim.hazard_delay if sim != null else 0.0
## True while a Freeze holds the hazards (LevelHazards.set_frozen sets it).
var hazards_frozen := false
var player_s := 0.0
## The level's hazards (LevelHazards), when that part of the game is present.
var hazards: Node3D = null
## Physical vehicle of a plan vehicle id, while it has one.
var bodies := {}
## The level's fixed structures that are places to stand (LevelFixture), by plan vehicle id.
var fixtures := {}
var problems: Array[String] = []
## Score, Flow, coins and stars of the attempt (see LevelScore).
var score: LevelScore
var challenge := {}
var secret: RoofSecret
var tricks: LevelTricks
var coins: LevelCoins
var hud: LevelHud
## The save. Set it before build() to share one; left null, a run on a screen
## opens the player's own, and a headless run or a bot's run saves nothing.
var progress: Progress = null
## Positions of the attempt ten times a second, for the best run's ghost: [x, y, z, yaw].
var ghost: Array = []
var replay: LevelGhost
var boards := {}                # board id -> Label3D

var web_scenery := {}          # browser export only, keyed by graphics quality
var _formations := {}           # section index -> LevelSim standing at that section's start
var _acc := 0.0
var _lanes := {}                # plan vehicle id -> the lane last ordered
var _seen_log := 0
var _statics: Node3D
var _started := false
var _done := false
var _player: Player = null
var _flashing: Array[Node3D] = []
var _game: Node = null
var _attempt_open := false
var _ghost_acc := 0.0
var _flight: LevelFlight = null      # trucks off kickers in the air (World 2), when the level has kickers

## `source` is a LevelDef, or the path of a level script (.gd) or a saved
## definition (.json). Returns a course even when the level has problems;
## they are in `problems` and the game should not start it.
## What the game calls for `--level=<path> --difficulty=<name>`. A level with
## problems is not played: the problems are printed and a short empty stretch
## of road named after the first problem is loaded in its place.
static func open(path: String, p_difficulty := "") -> LevelRun:
	var run := create(path, p_difficulty if p_difficulty != "" else "standard")
	if run.problems.is_empty():
		return run
	for p in run.problems:
		printerr("LEVEL PROBLEM ", p)
	var b := LevelBuilder.new()
	b.level("level-with-problems", "This level has problems: " + run.problems[0])
	b.road().lanes(3).straight(400)
	b.stars(20.0, 30.0, 40.0)
	b.finish(380)
	b.section("start").at(20)
	b.start_vehicle("van", 2, 15.0)
	var stand_in := create(b.build(), "standard")
	stand_in.problems = run.problems
	return stand_in

static func create(source: Variant, p_difficulty := "standard") -> LevelRun:
	var level: LevelDef = null
	if source is LevelDef:
		level = source
	elif String(source).ends_with(".json"):
		level = LevelDef.load_file(String(source))
	else:
		level = LevelBuilder.from_script(String(source))
	var run: LevelRun
	if level != null and level.data.has("arena"):
		run = (load("res://src/level/arena/arena_run.gd") as GDScript).new()
	else:
		run = LevelRun.new()
	if level == null:
		run.problems.append("%s: not a level" % source)
		return run
	run.problems = LevelBuilder.problems(level)
	if not run.problems.is_empty():
		return run
	run.def = level
	run.difficulty = p_difficulty if LevelCatalog.DIFFICULTY.has(p_difficulty) else "standard"
	run.plan = LevelPlan.make(level, run.difficulty)
	run.id = level.id()
	run.title = String(level.data.name)
	run.finish_s = run.plan.finish_at
	run.kill_depth = float(level.data.kill_depth)
	run.name = "LevelRun"
	return run

# ---- building -------------------------------------------------------------------------

## Make the road and everything that does not move, as children of this node.
func build(game: Node = null) -> void:
	Steps.run_all(build_steps(game))

## build() in steps (see Steps), for a caller that spreads it over frames (the
## menus' loading screen): the same work in the same order.
func build_steps(game: Node = null) -> Array:
	_game = game
	Challenge.prepare(plan, challenge.get("mode", ""))
	if challenge.get("mode") == "mirror":
		Challenge.reflect_world(self)
	if not challenge.is_empty():
		title += "  /  " + Challenge.title(challenge)
	if game is Game:
		_take_over_bot.call_deferred()
	return [_build_road, _build_dressing, _build_scoring, _build_formations]

func _build_road() -> void:
	road = Road.new()
	road.name = "Road"
	add_child(road)
	var gaps: Array = []
	for g: Dictionary in def.data.road.gaps:
		gaps.append([float(g.from), float(g.to)])
	if int(def.data.world) == 1:
		for u: Dictionary in def.data.road.get("upper", []):
			var geo := def.upper_road(u.id)
			road.share_edge(geo.side_sign, geo.from, geo.to, float(u.gap))
	gaps.append_array(LevelCollapse.road_gaps(plan))     # a collapse wave's segments stand over a gap (level_collapse.gd)
	gaps.append_array(LevelLeaf.road_gaps(plan))         # a spillway leaf is the road over its gap (level_leaf.gd)
	road.side_lanes = _strip_list()
	road.side_half = STRIP_WIDTH * 0.5
	road.side_shoulder = Dressing.STRIP_OUT
	for c: Dictionary in LevelCrossing.list(def):
		var half := LevelCrossing.cross_half(c)
		road.junctions.append(Vector2(float(c.at) - half, float(c.at) + half))
	road.setup(plan.path, plan.lanes, gaps, plan.lo - 40.0, plan.path.length + ROAD_AFTER)
	_statics = Node3D.new()
	_statics.name = "Statics"
	add_child(_statics)
	var props: Array = []
	for r: Dictionary in def.data.road.ramps:
		# A ramp of the level ends at `at`; the grey-box wedge starts at its low edge.
		props.append({"kind": "ramp", "s": float(r.at) - float(r.length), "side": plan.lane_offset(float(r.lane)),
			"width": LevelCatalog.LANE_WIDTH - 0.2, "length": float(r.length), "height": float(r.height), "safe": false})
	for p: Dictionary in def.data.props:
		var size: Array = p.size
		props.append({"kind": "block", "s": float(p.at), "side": float(p.side), "y": float(p.height),
			"size": Vector3(size[0], size[1], size[2]), "safe": bool(LevelCatalog.PROPS[String(p.type)].safe)})
	Props.build(_statics, road, {"props": props, "finish_s": finish_s})
	LevelKickers.build(self, _statics)
	LevelGorge.build(self, _statics)          # a lane gap's causeway deck and its gorge (level_gorge.gd)
	if not (def.data.road.get("kickers", []) as Array).is_empty():
		_flight = LevelFlight.make(self)
		add_child(_flight)
	_build_uppers()
	oncoming = LevelOncomingRun.make(self)
	cross = LevelCrossRun.make(self)

func _build_dressing() -> void:
	LevelDressing.build(self, _statics)
	for spec: Dictionary in def.data.road.get("updrafts", []):
		updrafts.append(LevelUpdraft.build(self, spec))
	for p: Dictionary in def.data.props:
		if String(p.type) != "sign":
			continue
		var label := Label3D.new()
		label.name = "Board_" + String(p.id)
		label.text = Challenge.directions(p.text, challenge.get("mode", ""))
		label.font_size = 96
		label.pixel_size = 0.006
		label.modulate = Color(1.0, 0.75, 0.2)
		label.transform = road.frame(float(p.at), float(p.side)) * Transform3D(Basis(), Vector3(0.0, float(p.height) + float(p.size[1]) * 0.5, 0.2))
		_statics.add_child(label)
		boards[String(p.id)] = label
		if p.has("lanes"):
			LevelLaneBoard.build(self, _statics, p, label)

func _build_scoring() -> void:
	var game := _game
	score = LevelScore.new(def, difficulty)
	tricks = LevelTricks.new(self, score)
	add_child(tricks)
	if game is Game and game.hands != null:
		tricks.performed.connect(game.hands.perform)
	score.air_paid.connect(_bank_move)
	secret = RoofSecret.new(id)
	add_child(secret)
	replay = LevelGhost.new()
	add_child(replay)
	coins = LevelCoins.new(self)
	add_child(coins)
	hud = LevelHud.new()
	add_child(hud)
	score.trick.connect(hud.show_trick)
	action.connect(_on_action)
	# The ability system: its tricks pay into this level's score, and its
	# Pulse shots reach the plan's fuel tankers.
	var ab: Variant = game.get("abilities") if game != null else null
	if ab is Abilities:
		(ab as Abilities).tricks.trick.connect(_on_power_trick)
		(ab as Abilities).pulse_hit.connect(_on_pulse_hit)
	if ResourceLoader.exists(HAZARDS_SCRIPT):
		hazards = (load(HAZARDS_SCRIPT) as GDScript).call("create", self) as Node3D
		add_child(hazards)
		if OS.has_feature("web"):
			WebLevel.detail_ranges(hazards)
		if hazards.has_signal("near_miss"):
			hazards.connect("near_miss", func(hazard_id: String) -> void: score.near_miss("hazard:%s:%d" % [hazard_id, roundi(clock * 10.0)]))
	if OS.has_feature("web"):
		WebLevel.detail_ranges(_statics)
		if cross != null:
			WebLevel.detail_ranges(cross)
	if plan.lift != null:
		lift_bridge = LiftBridge.create(self)
		add_child(lift_bridge)

## One formation per checkpoint, worked out once: a restart copies it.
func _build_formations() -> Array:
	if OS.has_feature("web"):
		var web_data := WebLevel.read(self)
		if not web_data.is_empty():
			web_scenery = web_data.scenery
			for i: int in plan.checkpoints:
				_formations[i] = WebLevel.restore(plan, web_data.formations[i])
			return []
	var steps: Array = []
	for i: int in plan.checkpoints:
		var s := LevelSim.new(plan)
		_formations[i] = s
		steps.append_array(s.formation_steps(i))
	return steps

# ---- starting and restarting -------------------------------------------------------------

## Clear the traffic and rebuild it as section `section` starts. Returns the
## vehicle the runner starts on.
func place(section: int) -> Vehicle:
	if not _formations.has(section):
		section = 0
	if traffic != null:
		traffic.clear()
		traffic.queue_free()
	traffic = Traffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(road)
	traffic.rails_beyond = RAILS_BEYOND
	traffic.focus_s = float(plan.sections[section].at)
	for uid: String in uppers:
		var up: Dictionary = uppers[uid]
		if up.traffic != null:
			(up.traffic as Traffic).clear()
			(up.traffic as Traffic).queue_free()
		var t := Traffic.new()
		t.name = "Traffic_" + uid
		add_child(t)
		t.setup(up.road as Road)
		t.rails_beyond = RAILS_BEYOND
		t.focus_s = (up.geo as LevelUpper).upper_s(float(plan.sections[section].at))
		up.traffic = t
	if oncoming != null:
		oncoming.place(float(plan.sections[section].at))
	bodies.clear()
	_lanes.clear()
	sim = (_formations[section] as LevelSim).clone()
	_place_fixtures()
	sim.follow_reference = false
	hazards_frozen = false
	restart_section = section
	player_s = float(plan.sections[section].at)
	sim.player_s = player_s
	_seen_log = sim.log.size()
	_acc = 0.0
	_started = section > 0       # a checkpoint restart runs at once; the level start waits for begin()
	_show_checkpoint()
	_done = false
	_player = null
	_sync_bodies()
	if cross != null: cross.place()
	if hazards != null:
		hazards.call("reset")
	if lift_bridge != null:
		lift_bridge.reset()
	for vent in updrafts:
		vent.spent = false
	if section == 0:
		_close_attempt()
		score.reset()
		ghost.clear()
		_ghost_acc = 0.0
		replay.rewind(null if _automated() or not challenge.is_empty() else progress, id, difficulty)
		for p: Dictionary in def.data.props:
			if boards.has(String(p.id)):
				(boards[String(p.id)] as Label3D).text = Challenge.directions(p.text, challenge.get("mode", ""))
	else:
		score.restarted()
	secret.hide()
	coins.reset(score.coins)
	hud.clear()
	_show_score()
	var start_id := LevelRoutes.start_vehicle(plan, section)
	start_local = DumpBed.start_local(body_of(start_id), sim, start_id)    # on a tipped bed: at its foot (INF otherwise)
	return body_of(start_id)

## The old body is gone. Apply Easy's free save and coyote time to the
## actual replacement before its first physics step, even on an instant retry.
func prepare_player(player: Player) -> void:
	_player = player
	player.air_gravity = 0.7 if challenge.get("mode") == "float" else 1.0
	player.mirrored = challenge.get("mode") == "mirror"
	tricks.attach(player)
	_difficulty_on(player)

## Reveal only the next playable line. Saved lines stay gone on backtracking
## and on retries whose starting roof sits a little short of the line.
func _show_checkpoint() -> void:
	var next := plan.checkpoints.find(restart_section) + 1
	for i: int in checkpoint_markers:
		var marker: Node3D = checkpoint_markers[i]
		marker.visible = next < plan.checkpoints.size() and plan.checkpoints[next] == i \
			and float(plan.sections[i].at) - player_s <= CHECKPOINT_APPROACH

## The first movement input: the plan clock starts with the timer.
func begin() -> void:
	_started = true
	_attempt_open = true

# ---- every tick ------------------------------------------------------------------------------

func tick(player: Player, dt: float) -> void:
	if sim == null or not _started or _done:
		return
	if player != _player:
		prepare_player(player)
	_attempt_open = true
	# A truck that fell out of the world was freed by the traffic: forget it
	# before anything reads the table (the plan loses it at its next step).
	for vid: String in bodies.keys():
		if not is_instance_valid(bodies[vid]):
			bodies.erase(vid)
			_lanes.erase(vid)
	score.tick(dt, _in_wait_zone())
	if not _automated():
		replay.seek(score.time, player.global_position, GameSettings.shared().ghost)
	player.flow = score.flow
	tricks.watch(dt)
	if progress != null and not _automated() and not Career.found(progress, id) and secret.update(self, player, dt):
		secret.hide()
		_coin_sound()
		progress.career_news.emit(["Secret found"] + Career.collect(progress, id))
	_flash()
	for coin_id in coins.update(player, score.coins):
		score.coin(coin_id)
		_coin_sound()
	_ghost_acc += dt
	if _ghost_acc >= 0.1:
		_ghost_acc -= 0.1
		var at := player.global_position
		ghost.append([snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), snappedf(player.yaw, 0.001)])
	player_s = road.track_s(player.global_position, player_s)
	sim.player_s = player_s
	traffic.focus_s = player_s
	for uid: String in uppers:
		(uppers[uid].traffic as Traffic).focus_s = (uppers[uid].geo as LevelUpper).upper_s(player_s)
	if oncoming != null:
		oncoming.focus(player_s)
	sim.player_lane = def.lane_at(road.side_at(player.global_position, player_s))
	sim.player_on = String((player.ground as Node).get_meta("plan_id", "")) if player.on_ground and player.ground is Vehicle else ""
	if hazards_frozen:
		sim.hazard_delay += dt         # the hazards' clock stands still
	_acc += dt
	while _acc >= LevelPlan.DT:
		_acc -= LevelPlan.DT
		_read_bodies()
		LevelHold.run_step(self, player)       # roof time under the runner, the order at the hold (behaviours/leave_after_hold.gd)
		sim.step(LevelPlan.DT)
		_tell_actions()
		_sync_bodies()
		_show_score()
	if hazards != null:
		hazards.call("advance", player, dt)
	if oncoming != null:
		oncoming.advance(player, dt)
	if cross != null: cross.advance(player, dt)
	if lift_bridge != null:
		lift_bridge.advance(player, dt)
		if _done:
			return           # the bridge's lamps ran out
	for fid: String in fixtures:
		if (fixtures[fid] as LevelFixture).advance(player, clock) and hazards != null:
			hazards.emit_signal("struck", fid.get_slice("#", 0), "throw")
	if not player.alive:
		return
	# An exit that has already carried the runner away cannot bank a save.
	var under := player.ground as Vehicle
	if under != null and under.has_meta("left_level") and player_s < finish_s:
		_done = true
		failed.emit(String(under.get_meta("left_level")))
		return
	for vent in updrafts:
		if vent.advance(self, player) and _game is Game:
			(_game as Game).feel.audio.play("boost_pad")
	# Checkpoints: the furthest one the runner has passed.
	for i: int in plan.checkpoints:
		if i > restart_section and player_s >= float(plan.sections[i].at):
			restart_section = i
			score.checkpoint(String(plan.sections[i].id))
			_free_save(player)
			checkpoint_reached.emit(i, score.time)
	_show_checkpoint()
	if player_s >= finish_s:
		_done = true
		# Level rule 8: the finish is a line, and crossing its plane at any
		# height finishes. Only a finish that stands over a gap has a floor
		# (b.finish_floor): below it the runner is in the pit, short of the line.
		var feet := player.global_position.y - road.path.point(finish_s).y
		if feet + Player.HEIGHT < plan.finish_low:
			failed.emit("fell short of the finish line")
			return
		_finish()
		return

## The attempt is lost for a reason of the level's own (a lift bridge's deadline).
func fail(reason: String) -> void:
	if _done:
		return
	_done = true
	failed.emit(reason)

## The finish: the plan fires its finish events, the score takes its bonuses,
## the run is saved (unless it is a bot's or a headless one) and announced.
func _finish() -> void:
	sim.step(LevelPlan.DT)
	_tell_actions()
	_attempt_open = false
	var automated := _automated()
	var save := _save()
	var record := score.finish(score.time, save.coins_found(id) if save != null else [])
	record.challenge = challenge
	record.loadout = save.loadout() if save != null else Progress.START_LOADOUT.duplicate()
	record.ghost = {"hz": 10, "samples": ghost.duplicate()}
	record.seed = int(def.data.seed)
	record.build = String(ProjectSettings.get_setting("application/config/version", ""))
	record.automated = automated
	var result: Dictionary = save.record_run(record) if save != null else {}
	_show_score()
	hud.show_result(record, result)
	run_recorded.emit(record, result)
	finished.emit(score.time)

## An attempt that was started and is being left without a finish.
func _close_attempt() -> void:
	if not _attempt_open or score == null or score.finished:
		_attempt_open = false
		return
	_attempt_open = false
	var save := _save()
	if save != null and challenge.is_empty():
		save.record_attempt(id, difficulty, score.deaths > 0, score.splits)
		save.save()
	attempt_recorded.emit(id, difficulty, score.deaths > 0)

func accepting_tricks() -> bool:
	return _started and not _done and (not _game is Game or not (_game as Game).paused)

func _bank_move(moves: Array, varied: bool, risky: bool) -> void:
	var save := _save()
	if save != null:
		var titles := Career.tricks(save, moves, varied, risky)
		if not titles.is_empty():
			save.career_news.emit(titles)

func _exit_tree() -> void:
	_close_attempt()

## A coin taken: the ability system's "coin.take" event, which the sound and
## the hands (a streak of coins) listen to.
func _coin_sound() -> void:
	var ab: Variant = _game.get("abilities") if _game != null else null
	if ab is Object and (ab as Object).has_signal("sound"):
		(ab as Object).emit_signal("sound", "coin.take")

func _automated() -> bool:
	return _game != null and bool(_game.get("automated"))

## The save to write to, or null: a bot's run and a headless run never touch
## the player's save unless a test handed one in (or the game runs with
## --bot-save: see _bot_save()).
func _save() -> Progress:
	if _automated():
		return _bot_save() if _game != null and bool(_game.get("bot_save")) else null
	if progress == null and _game != null and DisplayServer.get_name() != "headless":
		progress = Progress.open()
	return progress

## --bot-save: a bot's run writes the save only when bots made it: a fresh
## save (no file yet), which gets the mark "bot_save", or one with that mark.
## A save without the mark is a player's and is never written by a bot.
func _bot_save() -> Progress:
	if progress != null:
		return progress
	var fresh := not FileAccess.file_exists(Progress.DEFAULT_PATH)
	var p := Progress.open()
	if not fresh and not bool(p.data.get("bot_save", false)):
		printerr("--bot-save refused: %s is a player's save (no bot_save mark); nothing is written" % Progress.DEFAULT_PATH)
		_game.set("bot_save", false)
		return null
	p.data["bot_save"] = true
	progress = p
	return progress

func _in_wait_zone() -> bool:
	for z: Dictionary in def.data.wait_zones:
		if player_s >= float(z.from) and player_s <= float(z.to):
			return true
	return false

func _show_score() -> void:
	if hud != null:
		hud.show_score(score.score, score.flow, score.coins.size(), (def.data.coins as Array).size(), score.stars_now())

## Event actions the game shows: a narrator line, a board's new text.
func _on_action(_event_id: String, a: Dictionary) -> void:
	match String(a.type):
		"narrate":
			var line := def.find("narration", String(a.line))
			if not line.is_empty():
				var words := String(line.text)
				if a.line in Challenge.ROUTE_CALLS:
					words = Challenge.directions(words, challenge.get("mode", ""))
				hud.say(String(line.speaker), words)
		"sign":
			if boards.has(String(a.target)):
				(boards[String(a.target)] as Label3D).text = Challenge.directions(a.text, challenge.get("mode", ""))

## What the physics did to the vehicles the plan handed over.
func _read_bodies() -> void:
	for v: Dictionary in sim.vehicles:
		if not v.has("held"):
			continue
		var body := body_of(v.id)
		if body == null or not is_instance_valid(body):
			# Fell out of the world or was freed: the plan loses it too.
			v.gone = "left the road"
			bodies.erase(v.id)
			continue
		if v.has("on"):
			oncoming.read(v, body)       # on the reversed road: its numbers mirrored
		elif v.has("up"):
			var geo: LevelUpper = uppers[String(v.up)].geo
			v.s = geo.main_s(body.s)
			v.side = body.side + geo.centre
			v.v = body.speed
		else:
			v.s = body.s
			v.side = body.side
			v.v = body.speed
		if not v.has("on") and not v.has("up") and (v.has("y") or (_flight != null and _flight.zone(float(v.s)).size() > 0)):
			# Up a kicker or in the air off one: how high it is, for what reads the plan.
			v.y = body.global_position.y - road.path.point(body.s).y
			v.vy = body.linear_velocity.y
		if body.is_wreck and not bool(v.wreck):
			v.wreck = true
			v.wreck_t = sim.time
			v.why = body.wreck_reason

## A vehicle about to be wrecked on purpose flashes amber at its four corners
## and above its roof until then (the warning a runner on it or behind it
## reads). Meta "doomed" holds the plan time it wrecks at, for the bot.
func _hazard_lights(body: Vehicle, until: float) -> void:
	if until < INF:
		body.set_meta("doomed", until)
	var lights := Node3D.new()
	lights.name = "HazardLights"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.62, 0.05)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.55, 0.0)
	mat.emission_energy_multiplier = 6.0
	SignalPalette.tint(mat)        # the colour-blind palette's warn colour
	var box := body.hull.aabb
	for corner: Vector3 in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, -1)]:
		var size := Vector3(0.5, 0.35, 0.3) if corner.y == 0.0 else Vector3(1.6, 0.25, 0.25)
		var c := box.get_center()
		var h := box.size * 0.5
		var at := Vector3(c.x + corner.x * (h.x - 0.2), box.position.y + (1.3 if corner.y == 0.0 else box.size.y + 0.2), c.z + corner.z * (h.z + 0.05))
		lights.add_child(FleetLights.lens(at, size, mat))
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.6, 0.1)
	glow.omni_range = 14.0
	glow.light_energy = 3.0
	glow.position = Vector3(0.0, box.position.y + box.size.y + 1.0, 0.0)
	lights.add_child(glow)
	body.add_child(lights)
	_flashing.append(lights)

## Hazard lights blink on the plan clock, three times a second.
func _flash() -> void:
	var on := SignalPalette.blink(clock, 3.0)
	for i in range(_flashing.size() - 1, -1, -1):
		var lights := _flashing[i]
		if not is_instance_valid(lights):
			_flashing.remove_at(i)
		else:
			lights.visible = on

## The physical vehicle of a plan vehicle, or null: when it is on rails, and
## when the traffic freed it (it fell out of the world).
func body_of(vid: String) -> Vehicle:
	var b: Variant = bodies.get(vid, null)
	return (b as Vehicle) if is_instance_valid(b) else null

## What the difficulty changes on the runner: Easy's longer coyote time and
## its one free save per section (the first deadly touch bounces the runner up
## instead). Both are the player's own settings; a build of the player without
## them plays Easy with the standard values.
func _difficulty_on(player: Player) -> void:
	var d: Dictionary = LevelCatalog.DIFFICULTY[difficulty]
	if "coyote_time" in player:
		player.set("coyote_time", float(d.coyote))
	if player.has_signal("saved") and not player.is_connected("saved", _on_saved):
		player.connect("saved", _on_saved)
	_free_save(player)

func _free_save(player: Player) -> void:
	if "free_saves" in player:
		player.set("free_saves", 1 if challenge.get("mode") != "life" and bool(LevelCatalog.DIFFICULTY[difficulty].free_save) else 0)

func _on_saved(_reason: String) -> void:
	hud.say("easy", "Saved. One per section.")

## Orders for physical vehicles, and which plan vehicles are physical.
func _sync_bodies() -> void:
	var alive := {}
	for v: Dictionary in sim.vehicles:
		alive[v.id] = true
		if v.has(LevelCrossing.KEY): continue       # a cross vehicle: LevelCrossRun's
		if v.has("prop"):
			continue             # a landed container: its hazard builds the body, not the traffic
		if v.has("fixture"):
			if not bodies.has(v.id):
				_place_fixtures()        # one the plan has only now (a truck come to rest across the road)
			continue             # a fixed structure: built once (_place_fixtures), never driven
		var rel := float(v.s) - player_s
		var body := body_of(v.id)
		if LevelSlide.run_slide(self, v, body): continue       # sliding off the road: slide_wide() once, then the physics' (behaviours/slide_wide.gd)
		if LevelHold.run_order(self, v, body): continue       # its hold ran out: the move once, then its own (behaviours/leave_after_hold.gd)
		if LevelLift.run_fall(self, v, body): continue       # a lift's last truck falling: LiftBridge has its body, never a new one (level_lift.gd)
		if LevelRoadHazards.run_body(self, v, body): continue       # a bulldozer shoves it: its node poses the body (hazards/road_hazards.gd)
		if body == null:
			if rel < -NEAR_BEHIND or rel > NEAR_AHEAD or v.has("gone") or v.has("leaving") or float(v.s) > road.to_s - LEAVE_BEFORE_END - 20.0:
				continue
			if bodies.size() >= MAX_BODIES and absf(rel) > ALWAYS_NEAR:
				continue
			if bool(v.off) and float(v.s) - float(v.half) < float(_entry_of(v).get("at", -INF)) - RAMP_LENGTH + 2.0:
				continue             # not wholly on the on-ramp yet
			if v.has("up"):
				var up: Dictionary = uppers[String(v.up)]
				var geo: LevelUpper = up.geo
				# A junction can cut an approach short. Wait for the whole
				# truck to fit on its actual deck, even on rails.
				if float(v.s) < geo.from - UPPER_APPROACH or geo.upper_s(float(v.s)) - float(v.half) < (up.road as Road).from_s:
					continue
			if v.has("fly") or (v.has("y") and not v.has("up") and _flight != null):
				continue             # up a kicker or in the air off one: a body would start at road height inside it
			body = _materialise(v)
		elif ((rel < -FAR_BEHIND or rel > FAR_AHEAD) and not _under_runner(body)) or float(v.s) > road.to_s - LEAVE_BEFORE_END:
			_release(v, body)
			continue
		if v.has("on"):
			oncoming.drive(v, body)      # it drives the other way: its orders are mirrored
			continue
		body.cruise_speed = float(v.cruise)
		if v.has("q_line"):
			# A queue's driver (LevelQueue): the speed above already brings it to a
			# stand; the line is the body's own backstop, the gap is the queue's.
			body.min_gap = float(v.keep)
			body.stop_at = float(v.get("stop_at", NAN))
		# Rails follow the road's own lanes: a vehicle on an exit lane or an
		# on-ramp, near a jump ramp or flashing its lights before a crash stays
		# on its wheels (the traffic leaves a vehicle marked `hazard` alone).
		body.hazard = ((bool(v.off) or v.has("leaving")) and not v.has("up")) or v.has("side_target") or v.has("doom_t") \
			or v.has("caution") or _near_ramp(float(v.s)) or LevelTerraces.near_end(def, v)
		# Where to steer: the exit lane or on-ramp beside the road, or its lane.
		var order := "side %.2f" % float(v.side_target) if v.has("side_target") else "lane %d" % int(v.lane)
		if bool(v.off) and not v.has("leaving") and not v.has("up"):
			# On an on-ramp: steer along it, looking as far ahead as the driver does.
			# The driver steers at a point `look` ahead on its line and, a little,
			# against its own distance from that line. On a ramp that comes in at an
			# angle the two pull apart; this is how far ahead the line must be taken
			# for a truck that is on the ramp to keep its wheels straight.
			var look := clampf(body.speed * 0.7, 6.0, 25.0)
			var pursuit := 2.0 * (body.hull.rear_z - body.hull.front_z) / look
			body.lane_offset = ramp_side(_entry_of(v), body.s + look * pursuit / (pursuit + Vehicle.LINE_GAIN * look))
			body.lane_target = body.lane_offset
			_lanes[v.id] = "ramp"
		elif order != String(_lanes.get(v.id, "")):
			_lanes[v.id] = order
			if v.has("side_target"):
				body.lane_target = float(v.side_target)
			elif v.has("up"):
				body.change_lane(_upper_lane(String(v.up), int(v.lane)))
			else:
				body.change_lane(int(v.lane) - 1)
		if v.has("leaving"):
			body.set_meta("leaving", String(v.leaving))       # the exit's id: its cause when it carries the runner off
		# Incidents (LevelIncidents): a runaway's driver does not see the queue; a swerve round a load is quick.
		body.blind = v.has("blind")
		if v.has("side_rate"):
			body.lane_rate = float(v.side_rate)
		if v.has("doom_t") and not body.has_meta("doomed"):
			_hazard_lights(body, float(v.doom_t))
		elif v.has("caution") and not body.has_meta("caution") and not body.has_meta("doomed"):
			body.set_meta("caution", true)        # stopping for hazard lights ahead: it shows its own
			_hazard_lights(body, INF)
		if bool(v.wreck) and not body.is_wreck:
			body.wreck("event")
		LevelSlide.run_signal(self, v, body)       # due to slide: on its wheels, warned, hazard lights (behaviours/slide_wide.gd)
		LevelHold.run_signal(self, v, body)       # its hold ran out: horn, hazard lights, lit strip until it leaves (behaviours/leave_after_hold.gd)
		LevelSideways.run_signal(self, v, body)       # a sideways move: indicators and a lit strip on its side (behaviours/sideways.gd)
	if oncoming != null:
		oncoming.after_step()
	_trim_bodies()
	# Plan vehicles that are gone (left by an exit, exploded, drove out of the level).
	for vid: String in bodies.keys():
		if alive.has(vid):
			continue
		if cross != null and cross.owns(vid): continue
		var body := body_of(vid)
		bodies.erase(vid)
		_lanes.erase(vid)
		if body == null or not is_instance_valid(body):
			continue
		if body.has_meta("leaving") and _under_runner(body):
			# The runner rode it out of the level: the exit's own cause ("wrong turn" on a branch exit).
			body.set_meta("left_level", LevelTerraces.exit_cause(def, String(body.get_meta("leaving"))))
			continue
		if LevelSlide.run_keeps_falling(body): continue       # a slider falls on its own; Traffic frees it (behaviours/slide_wide.gd)
		if LevelHold.run_keeps_going(body): continue       # a swerver or a road-end leaver falls on its own (behaviours/leave_after_hold.gd)
		if LevelLift.run_keeps_falling(body): continue       # a lift's last truck falls on its own; Traffic frees it (level_lift.gd)
		if not road.has_surface(body.s + body.half_length + 1.0) and not body.is_wreck: continue       # at a gap the plan says it falls into: it falls on its own; Traffic frees it
		if not _under_runner(body):
			_remove(body)

func _near_ramp(s: float) -> bool:
	for r: Dictionary in def.data.road.ramps + def.data.road.get("kickers", []):
		if s > float(r.at) - float(r.length) - 40.0 and s < float(r.at) + 60.0:
			return true
	return false

## How far right of the driving line an on-ramp is at s: the side lane where
## it joins, further out before that.
func ramp_side(entry: Dictionary, s: float) -> float:
	var beside := _side_lane(String(entry.get("side", "left")))
	return beside + signf(beside) * RAMP_ANGLE * maxf(float(entry.get("at", 0.0)) - s, 0.0)

## Where an exit lane or an on-ramp runs beside the road (as the plan has it).
func _side_lane(side: String) -> float:
	return plan.lane_offset(float(plan.lanes)) + LevelSim.SIDE_LANE if side == "right" else plan.lane_offset(1.0) - LevelSim.SIDE_LANE

## The on-ramp a plan vehicle's flow comes in by ({} when it has none).
func _entry_of(v: Dictionary) -> Dictionary:
	var f: Dictionary = def.find("flows", String(v.flow))
	return def.find_road("entries", String(f.get("entry", "")))

func _materialise(v: Dictionary) -> Vehicle:
	var kind := String(v.kind)
	var model := String(LevelCatalog.VEHICLES[kind].get("model", kind))
	var lane := def.lane_at(float(v.side)) - 1
	var body: Vehicle
	DumpBed.prepare(kind)          # a dump truck's look, while the art has no moving bed
	if v.has("on"):
		body = oncoming.materialise(v)
	elif v.has("up"):
		# On an upper road: a body on that road's own surface, in its own traffic.
		var up: Dictionary = uppers[String(v.up)]
		lane = _upper_lane(String(v.up), int(v.lane))
		body = (up.traffic as Traffic).spawn(model, lane, (up.geo as LevelUpper).upper_s(float(v.s)), float(v.v))
		body.set_meta("upper", String(v.up))
	else:
		body = traffic.spawn(model, lane, float(v.s), float(v.v))
	body.name = String(v.id).replace("#", "_").replace(".", "_")
	if not bool(LevelCatalog.VEHICLES[kind].get("cargo", false)) and not body.cargo_shapes.is_empty():
		# The kind is the empty one: take the model's strapped cargo off (not a spill).
		for part: Node in body.cargo_shapes + body.cargo_visuals:
			part.queue_free()
		body.cargo_shapes.clear()
		body.cargo_visuals.clear()
	var entry := _entry_of(v) if bool(v.off) and not v.has("leaving") and not v.has("up") else {}
	var side := ramp_side(entry, float(v.s)) if not entry.is_empty() else float(v.side)
	if not v.has("up") and not v.has("on") and absf(side - road.lane_offset(lane)) > 0.05:
		# Between lanes, on an exit lane or an on-ramp: still part of the spawn.
		body.lane_offset = side
		body.lane_target = side
		body.side = side
		var xf := road.frame(float(v.s), side)
		if not entry.is_empty() and float(v.s) < float(entry.at):
			xf.basis = xf.basis * Basis(Vector3.UP, signf(side) * atan(RAMP_ANGLE))      # heading along the ramp, toward the road
		body.global_transform = xf
		body.linear_velocity = -xf.basis.z * float(v.v)
		body.reset_physics_interpolation()
	body.set_meta("plan_id", v.id)
	body.set_meta("plan_kind", kind)
	if LevelDump.has_bed(kind):
		DumpBed.fit(body, self)        # its bed: its own body, turned by the plan's bed program
	body.min_gap = float(v.keep)
	body.headway = HEADWAY
	body.cruise_speed = absf(float(v.cruise))
	if bool(v.wreck):
		body.wreck("event")
	bodies[v.id] = body
	_lanes[v.id] = "lane %d" % (int(v.lane) if v.has("up") else lane + 1)
	v.held = true
	return body

## A game asked for "runner" or "runner-safe" before it had this level loaded
## holds a bot for the hand-built tracks under that name: the level bot takes
## its place. (A game that loads the level first makes the level bot itself.)
func _take_over_bot() -> void:
	if _game is Game and is_instance_valid(_game):
		LevelBotRun.take_over(_game as Game, int(Game._args().get("seed", "1")))

## The exit lanes and on-ramps as [from, to, side at s, height at s, nose, optional entry nose].
func _strip_list() -> Array:
	if road != null and road.body != null:
		return road.side_lanes
	var strips: Array = []
	for e: Dictionary in def.data.road.exits:
		var at := float(e.at)
		var slope := float(e.drop) / maxf(float(e.length), 1.0)
		var beside := _side_lane(String(e.side))
		var start := at - LevelSim.EXIT_APPROACH - 10.0
		strips.append([start, at + float(e.length) + 40.0,
			func(_s: float) -> float: return beside,
			func(s: float) -> float: return -maxf(s - at, 0.0) * slope, at])
	# Close exits on the same side share a single service lane. A second
	# approach cannot sit directly on top of the first or cut through its
	# trucks as it descends. Keep independent ramps with overhead clearance.
	strips.sort_custom(func(a: Array, b: Array) -> bool: return a[4] < b[4])
	var last := {}
	var merged: Array = []
	for lane: Array in strips:
		var side := float((lane[2] as Callable).call(lane[0]))
		if last.has(side):
			var prev: Array = merged[last[side]]
			if lane[0] < prev[1] and float((prev[3] as Callable).call(lane[0])) > -Dressing.CLEAR:
				lane[0] = prev[0]
				merged[last[side]] = lane
				continue
		last[side] = merged.size()
		merged.append(lane)
	strips = merged
	for e: Dictionary in def.data.road.entries:
		var at := float(e.at)
		var end := at + maxf(float(e.length), MERGE_LENGTH)
		var side := func(s: float) -> float: return ramp_side(e, s)
		# At slower traffic presets the merge can extend straight into
		# the next exit. Join both at the nose, keeping both grade breaks.
		var joined := false
		for lane: Array in strips:
			if at <= lane[0] and lane[0] <= end and is_equal_approx(float((lane[2] as Callable).call(at)), float(side.call(at))):
				lane[0] = at - RAMP_LENGTH
				lane[2] = side
				lane.append(at)
				joined = true
				break
		if not joined:
			strips.append([at - RAMP_LENGTH, end, side, func(_s: float) -> float: return 0.0, at])
	return strips

## The exit lanes and on-ramps, for what is built beside the road (src/look):
## [from, to, metres right of the driving line at s, height above the road at s, nose].
func strips() -> Array:
	return _strip_list()

## A tick with nobody playing: the plan, its traffic and the hazards run as if
## a runner were at `focus_s` (the look preview's camera flies there).
func watch(focus_s: float, dt: float) -> void:
	if sim == null:
		return
	player_s = focus_s
	sim.player_s = focus_s
	traffic.focus_s = focus_s
	for uid: String in uppers:
		(uppers[uid].traffic as Traffic).focus_s = (uppers[uid].geo as LevelUpper).upper_s(focus_s)
	_flash()
	_acc += dt
	while _acc >= LevelPlan.DT:
		_acc -= LevelPlan.DT
		_read_bodies()
		sim.step(LevelPlan.DT)
		_tell_actions()
		_sync_bodies()
	if hazards != null:
		hazards.call("advance", null, dt)
	if cross != null: cross.advance(null, dt)

## How far from the road's middle the ground that vehicles drive on reaches at
## `s` on one side (`side_sign` -1 left, +1 right): the road's edge, or the
## outer edge of an exit lane or on-ramp that runs there. Anything standing
## beside the road (a hazard's post, a tower) goes outside this.
func side_edge(s: float, side_sign: float, margin := 8.0) -> float:
	var edge := road.half_width()
	for strip: Array in _strip_list():
		if s < float(strip[0]) - margin or s > float(strip[1]) + margin:
			continue
		for ds: float in [-margin, 0.0, margin]:
			var at := clampf(s + ds, float(strip[0]), float(strip[1]))
			var x := float((strip[2] as Callable).call(at))
			if signf(x) == signf(side_sign):
				edge = maxf(edge, absf(x) + STRIP_WIDTH * 0.5)
	return edge

## Back onto the plan's rails: it carries on from where the physics left it.
## The plan's fixed structures (a toll canopy): one frozen body each, built
## the first time and kept. Every placing puts them back in the table of
## bodies, where the game's restart, the bot and the hazards find them.
func _place_fixtures() -> void:
	for v: Dictionary in sim.vehicles:
		if not v.has("fixture"):
			continue
		var fx: LevelFixture = fixtures.get(String(v.id), null)
		if fx == null:
			fx = LevelFixture.make(v, road)
			_statics.add_child(fx)
			fixtures[String(v.id)] = fx
		fx.reset()
		fx.visible = true
		fx.collision_layer = Layers.STATIC_SAFE
		bodies[String(v.id)] = fx
	# One the plan does not have (yet, on this attempt) is not there.
	for fid: String in fixtures:
		if not bodies.has(fid):
			(fixtures[fid] as LevelFixture).visible = false
			(fixtures[fid] as LevelFixture).collision_layer = 0

## Keep to the budget on a road with many lanes: those near the runner are
## always physical, so when they alone push the count over it, the furthest
## bodies give way, those behind the runner (out of the camera's sight) first.
## The plan keeps driving them, and they get a body again when there is room.
func _trim_bodies() -> void:
	if bodies.size() <= MAX_BODIES:
		return
	var far: Array = []
	for v: Dictionary in sim.vehicles:
		var body := body_of(v.id)
		if v.has(LevelCrossing.KEY): continue
		var rel := float(v.s) - player_s
		if body == null or absf(rel) <= ALWAYS_NEAR or bool(v.wreck) or _under_runner(body) or v.has("fixture"):
			continue
		far.append([-rel * 4.0 if rel < 0.0 else rel, v, body])
	far.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and String(a[1].id) < String(b[1].id)))
	for item: Array in far:
		if bodies.size() <= MAX_BODIES:
			break
		_release(item[1], item[2])

func _release(v: Dictionary, body: Vehicle) -> void:
	v.erase("held")
	bodies.erase(v.id)
	_lanes.erase(v.id)
	if bool(v.wreck):
		v.gone = "wreck left behind"
	_remove(body)

func _remove(body: Vehicle) -> void:
	if body.has_meta("oncoming") and oncoming != null:
		oncoming.remove(body)
	elif body.has_meta("upper") and uppers.has(String(body.get_meta("upper"))):
		(uppers[String(body.get_meta("upper"))].traffic as Traffic).remove(body)
	else:
		traffic.remove(body)

## AbilityTricks.trick: a hop made with a power, a Stomp landing or a Pulse
## hit, already held to the trick rules (once per vehicle or target in 10 s,
## only going forward). The points are before the Flow multiplier.
func _on_power_trick(trick_name: String, points: int, what: String, title: String) -> void:
	if _started and not _done:
		score.power_trick(trick_name, points, what, title)

## Abilities.pulse_hit: a Pulse shot hit `target`. A fuel tanker of the plan
## goes off as if it had been wrecked: it strobes for the tanker's own two
## seconds and blows. Pays the Pulse hit, once per tanker, when the runner is
## going up the road. (A switch or a drone takes the shot itself: Hazard.takes_pulses.)
func _on_pulse_hit(target: Object, _at: Vector3) -> void:
	if sim == null or not _started or _done or not target is Vehicle or not (target as Vehicle).has_meta("plan_id"):
		return
	var vid := String((target as Vehicle).get_meta("plan_id"))
	var v := sim.find(vid)
	if v.is_empty() or not bool(LevelCatalog.VEHICLES[String(v.kind)].get("explodes", false)):
		return
	if not sim.set_off(vid, 0.0, "pulse"):
		return
	_tell_actions()
	_sync_bodies()
	var going := _player != null and is_instance_valid(_player) and _player.linear_velocity.dot(road.path.forward(player_s)) > 0.0
	if going:
		score.power_trick("pulse_hit", int(AbilityData.TRICKS.pulse_hit.points), vid, "PULSE HIT")

## Where a body is in the main road's terms: (distance along it, metres right
## of its driving line). A body on an upper road keeps its own road's numbers
## in `s` and `side`; this is the one ruler the plan and the bot use.
func place_of(body: Vehicle) -> Vector2:
	if body.has_meta("oncoming") and oncoming != null:
		return oncoming.place_of(body)
	if body.has_meta("cross") and cross != null: return cross.place_of(body)
	if lift_bridge != null and lift_bridge.held.has(body.get_instance_id()):
		return lift_bridge.place_of(body)
	if body.has_meta("upper") and uppers.has(String(body.get_meta("upper"))):
		# Where it really is beside the main road: on the stretch where its road
		# swings in or away that is not its lane's place.
		var geo: LevelUpper = uppers[String(body.get_meta("upper"))].geo
		var s := road.track_s(body.global_position, geo.main_s(body.s))
		return Vector2(s, road.side_at(body.global_position, s))
	return Vector2(body.s, body.side)

## The lane number on an upper road's own Road (0 at its left) of a level lane.
func _upper_lane(upper_id: String, lane: int) -> int:
	return lane - def.upper_lanes(def.find_road("upper", upper_id)).x

## Each upper road has its own solid deck. Dressing supplies the girders and piers.
func _build_uppers() -> void:
	for u: Dictionary in def.data.road.get("upper", []):
		var geo := def.upper_road(String(u.id))
		var r := Road.new()
		r.name = "Road_" + String(u.id)
		add_child(r)
		if int(def.data.world) == 1:
			r.share_edge(-geo.side_sign, geo.s_from, geo.s_to, float(u.gap))
		var extent := _upper_extent(geo)
		r.setup(geo.path, geo.lanes, LevelTerraces.surface_gaps(u, geo), extent.x, extent.y)
		uppers[String(u.id)] = {"geo": geo, "road": r, "traffic": null}
		_plain_columns(r, geo)
		var end := geo.path.length
		if u.has("end") and float(u.end.land) < 0:
			end = geo.upper_s(float(u.end.at))
			LevelGapMarks.broken_end(r, _statics, end, geo.lanes, -1 if u.side == "left" else 1)
	LevelTerraces.build(self, _statics)       # terraces: rock steps, road ends, tunnels (level_terraces.gd)


## The plain preview keeps its supports until the look installs the port
## kit. The slab itself belongs to Road in both looks.
func _plain_columns(upper: Road, geo: LevelUpper) -> void:
	var holder := Node3D.new()
	holder.name = "Deck_" + geo.id
	_statics.add_child(holder)
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.42, 0.43, 0.46)
	var s := maxf(0.0, upper.from_s)
	while s < minf(geo.path.length, upper.to_s):
		var at := geo.path.point(s)
		var ground := road.path.point(road.track_s(at, geo.main_s(s))).y
		var height := at.y - ground - Road.Deck.THICKNESS
		var over_crossing := false
		for c: Dictionary in LevelCrossing.list(def):
			var local := road.frame(float(c.at)).affine_inverse() * at
			if absf(local.z) <= LevelCrossing.cross_half(c) + LevelCrossRun.CLEAR_MARGIN + 1.0:
				over_crossing = true
				break
		if height > 0.8 and not over_crossing:
			var column := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(1.4, height, 1.4)
			column.mesh = mesh
			column.material_override = concrete
			column.transform = Transform3D(Basis(Vector3.UP, geo.path.heading(s)), Vector3(at.x, ground + height * 0.5, at.z))
			holder.add_child(column)
		s += 30.0

func _upper_extent(geo: LevelUpper) -> Vector2:
	var start := -UPPER_BEFORE
	var end := geo.path.length + 60.0
	var half := geo.lanes * Road.LANE_WIDTH * 0.5 + Road.SHOULDER
	for c: Dictionary in LevelCrossing.list(def):
		var at := float(c.at)
		var local := road.frame(at).affine_inverse()
		var reach := 0.0
		for lane in range(1, int(c.lanes) + 1):
			reach = maxf(reach, LevelCrossRun._reach(c, lane, geo.side_sign))
		var margin := half + LevelCrossRun.CLEAR_MARGIN + Road.STEP
		var incoming := start
		var s := start
		while s < end:
			var p := local * geo.path.point(s)
			if absf(p.z) < LevelCrossing.cross_half(c) + margin and absf(p.x) < road.half_width() + reach + margin:
				if s < geo.s_from:
					incoming = s + Road.STEP
				elif s > geo.s_to:
					end = s - Road.STEP
			s += Road.STEP
		if incoming <= start:
			continue
		# The yard van approaches beneath the service pier. Carry the
		# incoming viaduct over the street instead of severing it in view.
		# Leave headroom for the girders and end the grade before traffic.
		if int(def.data.world) == 1 and reach == LevelCrossRun.APPROACH \
				and geo.bridge_approach(incoming - Road.STEP, geo.s_from - UPPER_APPROACH - 9.0, road.path.point(at).y + 10.0):
			continue
		start = incoming
	return Vector2(start, end)

func _under_runner(body: Vehicle) -> bool:
	return _player != null and is_instance_valid(_player) and _player.ground == body

## Pass on what the plan logged since the last step: event actions the game acts on.
func _tell_actions() -> void:
	while _seen_log < sim.log.size():
		var e: Dictionary = sim.log[_seen_log]
		_seen_log += 1
		if e.what == "explode" and hazards != null:
			var gone := body_of(e.id)
			var where: Vector3 = gone.global_position if gone != null and is_instance_valid(gone) else Vector3.INF
			if where == Vector3.INF and e.has("s"):
				where = road.frame(float(e.s), float(e.side)).origin       # too far off to have a body: where the plan has it
			if where != Vector3.INF:
				hazards.call("explode", String(e.id), where, LevelSim.EXPLOSION_RADIUS)
		if e.what != "event":
			continue
		var ev := def.find("events", String(e.id))
		for a: Dictionary in ev.get("actions", []):
			if not ["spawn", "wreck", "hazard"].has(String(a.type)):
				action.emit(String(e.id), a)
