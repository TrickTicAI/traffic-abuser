## Level 1-3 "Spill" in the real game on the shipped movement preset: the
## queue before the wall is a way on from every roof it leaves a runner on.
##
## The level's route is the standing queue in lanes 1 and 2 and the jump from
## its front onto the wall of containers. Beside it, in lane 3, a runaway
## carrier rams a short queue: a free collision. No route may depend on where
## a free collision ends, so the runaway hazard holds its wrecks on their own
## lane's line (hazards/runaway.gd). This test plays the level with the bot on
## several seeds into the queue before the wall, puts the runner on the wall,
## leaves it standing there until the queue has formed behind it (QUEUE_AT on
## the level's clock), and reads the plan's vehicles, which follow the real
## bodies there:
## - every wreck before the wall is in the runaway's lane, on its line;
## - lanes 1 and 2 stand unwrecked with their front vehicle at the wall;
## - from every standing, unwrecked vehicle before the wall a runner at Flow 0
##   gets to the wall top with single jumps: roof to roof by the reach rules
##   the validator uses (LevelReach.transfer), and from a front roof onto the
##   wall by the jump's own arc. So a runner is never left alive with no way
##   on, whichever roof the stop leaves them on.
## The runner is put on the wall rather than left to the bot's choice: from the
## front van while it still rolls, a double jump over the wall onto the parked
## convoy's crates is a valid faster line, which the bot takes on some seeds
##, and this test is about the wall and the queue behind it, not
## about whether the bot chooses the wall. The level has no checkpoint on the
## wall (a restart past it would be a passive win), so the runner is moved
## there from the queue's roofs once the bot has played the level that far;
## the traffic is not touched.
## Every run is automated; the move onto the wall is a teleport.
extends "res://tests/level/bot_check.gd"

const LEVEL := "res://tests/level/fixtures/spill_build2.gd"
## [seed, plays for coins]: the runs the maintainer's build check saw stall, and one more.
const RUNS := [[1, false], [4, false], [2, true]]
## Game seconds to reach the wall; the bot stands on it at about 21 s.
const REACH_SECONDS := 45.0
## Metres before the wall's face from which a runner standing on a roof is in
## the queue's reach of the wall, and is moved onto it.
const NEAR_WALL := 60.0
## The level's clock at which the queue is read: the ram is at about 19 s, lane
## 2's front van stops at about 22 s, and by now each lane holds several.
const QUEUE_AT := 30.0
## The stretch before the wall that is read (the documents' metres).
const ZONE := 150.0
## A vehicle slower than this stands.
const STILL := 0.5
## A wreck this far off its lane's line has left its lane (a van is 2.5 m wide in a 3.6 m lane).
const OFF_LINE := 1.0
## Height the feet keep over the wall's edge, and the body's radius kept clear of its face.
const CLEAR := 0.05

func _initialize() -> void:
	await process_frame
	for one: Array in RUNS:
		await _to_the_wall(int(one[0]), bool(one[1]))
	done()

func _to_the_wall(seed_value: int, for_coins: bool) -> void:
	var label := "seed %d%s" % [seed_value, " for coins" if for_coins else ""]
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.hosted = true
	root.add_child(game)
	await physics_frame
	game.load_level(LEVEL, "standard")
	game.set_bot("runner", seed_value)
	var bot := game.bot as LevelBot
	if bot == null:
		bot = LevelBotRun.take_over(game, seed_value)
	bot.coins = for_coins
	var run := game.course as LevelRun
	var wall_node: Node3D = (run.hazards as LevelHazards).hazard("rb1")
	var wall: Dictionary = wall_node.call("top")
	var ticks := 0
	var on_wall := false
	var near := false
	while ticks < int(REACH_SECONDS * 120.0) and not bot.stopped and not on_wall and not near:
		await physics_frame
		ticks += 1
		on_wall = _on_wall(game, wall)
		near = game.player.on_ground and game.player_s >= float(wall.a0) - NEAR_WALL and game.player_s < float(wall.a0)
	not_stalled(bot.result(), "Spill %s" % label)
	ok((on_wall or near) and bot.result().deaths == 0, "%s: the bot plays into the queue's reach of the wall at %.1f s without a death (it is at %.0f m, the wall at %.0f m)" \
		% [label, run.clock, game.player_s, float(wall.a0)])
	bot.stopped = true           # the runner stays where it is put: on the wall, with the queue behind it
	bot.release_all()
	if near and not on_wall and game.player.alive:
		_put_on_wall(game, run, wall)
		for k in 30:
			await physics_frame
			on_wall = _on_wall(game, wall)
			if on_wall:
				break
	ok(on_wall, "%s: the runner stands on the wall at %.1f s (at %.0f m, the wall at %.0f m)" % [label, run.clock, game.player_s, float(wall.a0)])
	while on_wall and run.clock < QUEUE_AT and game.state == Game.State.RUNNING:
		await physics_frame
	if on_wall:
		ok(game.state == Game.State.RUNNING and game.player.alive, "%s: standing on the wall is safe while the queue forms (to %.0f s)" % [label, run.clock])
		_read_queue(run, wall, label)
	game.queue_free()
	await physics_frame
	await physics_frame

func _on_wall(game: Game, wall: Dictionary) -> bool:
	return game.player.on_ground and game.player_s >= float(wall.a0) - 0.2 and game.player_s <= float(wall.a1) + 0.2

## The runner moved onto the middle of the wall's top over the lane it is in, at rest.
func _put_on_wall(game: Game, run: LevelRun, wall: Dictionary) -> void:
	var path := run.road.path
	var s := (float(wall.a0) + float(wall.a1)) * 0.5
	var side := clampf(run.road.side_at(game.player.global_position, game.player_s), float(wall.b0) + 1.0, float(wall.b1) - 1.0)
	game.player.linear_velocity = Vector3.ZERO
	game.player.global_position = path.point(s) + path.right(s) * side + Vector3.UP * (float(wall.y) + 0.05)

func _read_queue(run: LevelRun, wall: Dictionary, label: String) -> void:
	var face := float(wall.a0)
	var runaway := run.sim.find("runaway#0")
	var crash_lane := run.def.lane_at(float(runaway.side)) if not runaway.is_empty() else 3
	var line := run.def.lane_offset(float(crash_lane))
	var strayed: Array = []
	var wrecks := 0
	var standing: Array = []
	var front := {}
	for v: Dictionary in run.sim.vehicles:
		if v.has("up") or v.has("prop") or String(v.get("gone", "")) != "" or bool(v.off):
			continue
		if float(v.s) > face or float(v.s) < face - LevelTuning.along(ZONE):
			continue
		if bool(v.wreck):
			wrecks += 1
			if absf(float(v.side) - line) > OFF_LINE:
				strayed.append("%s in lane %d, %.1f m off the line of lane %d, at %.0f m (%s)" % [v.id, run.def.lane_at(float(v.side)),
					absf(float(v.side) - line), crash_lane, float(v.s), v.why])
			continue
		if absf(float(v.v)) < STILL:
			standing.append(v)
			var lane := run.def.lane_at(float(v.side))
			if not front.has(lane) or float(v.s) > float((front[lane] as Dictionary).s):
				front[lane] = v
	ok(strayed.is_empty(), "%s: every wreck before the wall is in the runaway's lane, on its line (%d wrecks): %s" % [label, wrecks, strayed])
	for lane: int in [1, 2]:
		var f: Dictionary = front.get(lane, {})
		var short := face - (float(f.s) + float(f.half)) if not f.is_empty() else INF
		ok(short < 3.5, "%s: lane %d's queue stands with its front vehicle %.1f m short of the wall (%s)" % [label, lane, short, f.get("id", "none")])

	# The way on from every standing roof. A roof is "at the wall" when a single
	# jump at Flow 0 from one of its tops lands on the wall; any other must reach
	# one that is, roof to roof, by single jumps at Flow 0.
	var speed := LevelReach.run_speed(0)
	var way := {}
	for v: Dictionary in standing:
		if _onto_wall(v, wall, speed):
			way[String(v.id)] = "the wall"
	var at_wall := way.size()
	var grew := true
	while grew:
		grew = false
		for a: Dictionary in standing:
			if way.has(String(a.id)):
				continue
			for b: Dictionary in standing:
				if way.has(String(b.id)) and bool(LevelReach.transfer(a, b, speed, false).ok):
					way[String(a.id)] = String(b.id)
					grew = true
					break
	var lost: Array = []
	for v: Dictionary in standing:
		if not way.has(String(v.id)):
			lost.append("%s (%s, lane %d, %.0f m)" % [v.id, v.kind, run.def.lane_at(float(v.side)), float(v.s)])
	ok(at_wall >= 2, "%s: a single jump at Flow 0 reaches the wall top from %d standing roofs" % [label, at_wall])
	ok(lost.is_empty() and standing.size() >= 8, "%s: from each of the %d standing roofs before the wall there is a way on with single jumps at Flow 0; none from: %s" \
		% [label, standing.size(), lost])

## Can a runner on vehicle `v` (standing, on its wheels) land on the wall with
## one jump at up to `speed`? From each of its tops: the feet must be over the
## wall's height when the body meets its face and come down on its top.
func _onto_wall(v: Dictionary, wall: Dictionary, speed: float) -> bool:
	if float(v.side) < float(wall.b0) or float(v.side) > float(wall.b1):
		return false
	var jump := LevelTuning.value("jump")
	var g_up := LevelTuning.value("g_up")
	var g_down := LevelTuning.value("g_down")
	var apex := jump * jump / (2.0 * g_up)
	for top: Array in LevelCatalog.VEHICLES[String(v.kind)].tops:
		var rise := float(wall.y) - float(top[2]) + CLEAR
		if rise > apex:
			continue
		# Seconds after take-off at which the feet pass the wall's height going up, and coming down.
		var up_t := (jump - sqrt(maxf(jump * jump - 2.0 * g_up * maxf(rise, 0.0), 0.0))) / g_up
		var down_t := jump / g_up + sqrt(2.0 * (apex - rise) / g_down)
		var edge := float(v.s) + float(top[1])          # the top's front edge
		var room := float(top[1]) - float(top[0])       # how far back on it a take-off can be
		var away := float(wall.a0) - edge                # from that edge to the wall's face
		if away < 0.0:
			continue
		for share: float in [1.0, 0.8, 0.6, 0.4]:
			var u := speed * share
			# Take off x metres before the edge: over the face (x + away - body) no sooner than
			# up_t, and down on the top between its face and its far edge, a body's radius in.
			var least := maxf(u * up_t + LevelReach.BODY_RADIUS - away, u * down_t - away - (float(wall.a1) - float(wall.a0)) + LevelReach.BODY_RADIUS)
			var most := minf(room, u * down_t - away - LevelReach.BODY_RADIUS)
			if maxf(least, 0.0) <= most:
				return true
	return false
