## Endless and Redline are courses with no finish trigger or checkpoint.
## The moving line, incoming sections and pavement each have a bounded window.
class_name InfiniteRun
extends Course

var plan: InfinitePlan
var game: Game
var progress: Progress
var player_s := 0.0
var bodies := {}
var cross: LevelCrossRun
var score := LevelScore.new(LevelDef.new())
var tricks: LevelTricks
var hud := LevelHud.new()
var highway := InfiniteRoad.new()
var distance := 0
var peak := 0
var top_trick := ""
var top_points := 0
var previous := {}
var record_until := 0.0
var saved := false
var _seed_value: int
var _worlds: Array
var _world := 1
var sky: String
var _line := 0.0
var _origin := 0.0
var _pending := []
var _active := []
var _serial := 0
var _prior_tuning: Tuning
var _danger := ""
var _surge_until := 0.0

func _init(mode: String, value: int, kits: Array) -> void:
	id = mode
	title = mode.capitalize()
	_seed_value = value
	_worlds = kits.duplicate()
	if kits.size() > 1 and value % 2 == 0:
		_worlds.push_back(_worlds.pop_front())
	sky = InfinitePlan.KITS[_worlds[0]].sky

func build(host: Node) -> void:
	game = host
	_prior_tuning = Tuning.active()
	Tuning.use(Tuning.of("faster"))
	road = highway
	add_child(road)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.setup(road)
	traffic.rails_beyond = 55.0
	tricks = LevelTricks.new(self, score)
	add_child(tricks)
	if game.hands != null:
		tricks.performed.connect(game.hands.perform)
	score.air_paid.connect(_bank_move)
	add_child(hud)
	score.trick.connect(hud.show_trick)
	score.trick.connect(_trick)
	game.abilities.tricks.trick.connect(score.power_trick)

func accepting_tricks() -> bool:
	return game.state == Game.State.RUNNING and not game.paused

func _bank_move(moves: Array, varied: bool, risky: bool) -> void:
	if progress != null and not game.automated:
		var titles := Career.tricks(progress, moves, varied, risky)
		if not titles.is_empty():
			progress.career_news.emit(titles)

func _exit_tree() -> void:
	if _prior_tuning != null:
		Tuning.use(_prior_tuning)

func place(_section: int) -> Vehicle:
	traffic.clear()
	bodies.clear()
	_active.clear()
	_pending.clear()
	_serial = 0
	_line = 0.0
	player_s = 0.0
	distance = 0
	peak = 0
	top_points = 0
	top_trick = ""
	record_until = 0.0
	_surge_until = 0.0
	_danger = ""
	saved = false
	score.reset()
	hud.clear()
	hud.visible = true
	previous = InfiniteRecords.best(progress, id)
	plan = InfinitePlan.new(id, _seed_value, _worlds)
	_world = _worlds[0]
	highway.reset()
	_pave()
	if game.look.mode != "off":
		game.look.apply_road_surface()
		highway.material = (highway.decks[0].get_node("RoadMesh") as MeshInstance3D).material_override
	var start := _spawn(plan.last, false)
	_origin = -start.stand_point().z
	_fill()
	return start

func prepare_player(player: Player) -> void:
	player.tuning = Tuning.of("faster")
	player.tuning.run_speed = plan.foot_speed
	if plan.fast:
		player.tuning.air_control = 66.0
	tricks.attach(player)

func _pave() -> void:
	highway.stream(player_s, _worlds, 1 if _seed_value % 2 == 0 else -1, game.look.mode != "off")

func _fill() -> void:
	while _pending.is_empty() or float(_pending.back().s) + _line < player_s + 130.0:
		var part := plan.section(distance)
		if part.is_empty():
			return
		for row: Dictionary in part.rows.slice(1):
			row.world = part.world
			_pending.append(row)
	while not _pending.is_empty() and float(_pending.front().s) + _line <= player_s + 130.0:
		var row: Dictionary = _pending.pop_front()
		_spawn(row, false)
		if row.has("bait"):
			row.bait.world = row.world
			_spawn(row.bait, true)

func _spawn(row: Dictionary, doomed: bool) -> Vehicle:
	var model: String = LevelCatalog.VEHICLES[row.kind].get("model", row.kind)
	var v := traffic.spawn(model, row.lane, float(row.s) + _line, plan.speed(distance))
	v.set_meta("plan_kind", row.kind)
	if row.kind == "flatbed_crates":
		_strap_load(v)
	v.blind = true     # the group controls its spacing, including short pairs
	_serial += 1
	var tag := str(_serial)
	v.set_meta("plan_id", tag)
	if doomed:
		v.set_meta("doomed", true)
	bodies[tag] = v
	_active.append({"tag": tag, "row": row, "bait": doomed, "left": INF, "drop": null, "spent": false})
	return v

## The route treats the tops of the tightly packed boxes as one surface.
## Use that same strip for contacts so the 10 cm seams between boxes
## cannot kick the runner into the air at speed. A wreck still spills
## the original individual boxes.
func _strap_load(v: Vehicle) -> void:
	var top := InfinitePlan.landing("flatbed_crates")
	var shape := BoxShape3D.new()
	var strip := CollisionShape3D.new()
	for box in v.cargo_shapes:
		var size := (box.shape as BoxShape3D).size
		if is_equal_approx(box.position.y + size.y * 0.5, top[2]):
			box.disabled = true
			shape.size = Vector3(top[3], size.y, top[1] - top[0])
			strip.position = Vector3(0, box.position.y, -(top[0] + top[1]) * 0.5)
	strip.shape = shape
	v.add_child(strip)
	v.wrecked.connect(func(_v: Vehicle, _reason: String) -> void: strip.queue_free())

func body_of(tag: String) -> Vehicle:
	return bodies.get(tag) as Vehicle if is_instance_valid(bodies.get(tag)) else null

func tick(player: Player, dt: float) -> void:
	player_s = game.player_s
	var metres := maxi(distance, floori(player_s - _origin))
	if int(previous.distance) > 0 and distance <= int(previous.distance) and metres > int(previous.distance):
		record_until = game.run_time + 2.0
	if plan.fast and floori(metres / InfinitePlan.REDLINE_STEP) > floori(distance / InfinitePlan.REDLINE_STEP):
		_surge_until = game.run_time + 1.5
	distance = metres
	peak = maxi(peak, roundi(Vector2(player.linear_velocity.x, player.linear_velocity.z).length() * 3.6))
	score.tick(dt)
	player.flow = score.flow
	tricks.watch(dt)
	var pace := plan.speed(distance)
	player.tuning.run_speed = plan.runner_speed(distance)
	_line += pace * dt
	traffic.focus_s = player_s
	if game.run_ticks % 600 == 0:
		score.retire_tricks()
		game.feel.retire_traffic()
	_danger = ""
	for j in range(_active.size() - 1, -1, -1):
		var entry: Dictionary = _active[j]
		var v := body_of(entry.tag)
		if v == null or v.s < player_s - 65.0 or v.s > player_s + 220.0:
			if is_instance_valid(entry.drop):
				entry.drop.queue_free()
			if v != null:
				traffic.remove(v)
			bodies.erase(entry.tag)
			_active.remove_at(j)
			continue
		var row: Dictionary = entry.row
		if not v.is_wreck and not v.sliding:
			# Hold formation even on the longer outside lane of a bend.
			v.cruise_speed = pace + clampf(float(row.s) + _line - v.s, -2.0, 2.0)
		if v == player.ground and not entry.bait:
			_world = row.get("world", _world)
		if row.has("drop") and not entry.spent:
			_tick_drop(entry, v, player, dt)
		if entry.bait:
			continue
		if is_inf(entry.left) and (v == player.ground or v.s < player_s - v.half_length):
			v.hazard = true
			entry.left = plan.warning + 0.25
		if float(entry.left) > 0.0 and is_finite(entry.left):
			entry.left -= dt
			if entry.left <= 0.0:
				v.slide_wide(-1.0 if v.lane == 0 else 1.0)
			elif v == player.ground and entry.left < 0.8 and _danger.is_empty():
				_danger = "JUMP  ·  TRUCK LEAVING"
	_pave()
	_fill()

func _tick_drop(entry: Dictionary, v: Vehicle, player: Player, dt: float) -> void:
	var row: Dictionary = entry.row
	var aim: Dictionary = row.drop
	var open: bool = aim.target == "road"
	var ahead := v.s + float(aim.offset) - player_s
	var drop: InfiniteDrop = entry.drop
	if drop == null:
		if ahead > player.tuning.run_speed * plan.warning + 7.0:
			return
		drop = InfiniteDrop.new(InfinitePlan.KITS[row.world].drop, plan.warning)
		entry.drop = drop
		if open:
			traffic.add_child(drop)
		else:
			var top := float(LevelCatalog.VEHICLES[row.kind].top)
			v.add_child(drop)
			drop.position = Vector3(0.0, top, -float(aim.offset))
			if entry.bait:
				v.hazard = true
			drop.reset_physics_interpolation()
	if open:
		drop.global_transform = road.frame(v.s + float(aim.offset), road.lane_offset(aim.lane))
	if drop.elapsed == 0.0:
		# Show the circle on approach. A required roof starts its clock
		# only when boarded or skipped, so a slow approach is still legal.
		if aim.target == "roof" and player.ground != v and ahead > -v.half_length:
			return
		if open:
			drop.reset_physics_interpolation()
		game.feel.audio.play("falling_whistle", {"follow": drop})
	if ahead >= -InfiniteDrop.RADIUS or player.ground == v:
		var label := "ROCKFALL" if drop.rock else "CARGO DROP"
		var where: String = "YOUR ROOF" if not open and player.ground == v else InfiniteDrop.LANES[aim.lane] + " LANE"
		_danger = label + "  ·  " + where
	if drop.advance(dt, drop.to_local(player.global_position), player.capsule_height()):
		failed.emit("rockfall" if drop.rock else "cargo drop")
	if drop.elapsed >= drop.duration:
		entry.spent = true
		entry.drop = null
		game.feel.audio.play("impact_rock" if drop.rock else "impact_container", {"at": drop.global_position})
		drop.impact()
		if entry.bait:
			v.slide_wide(-1.0 if v.lane == 0 else 1.0)

func points() -> int:
	return distance + score.score

func _trick(key: String, value: int, _multiple: int) -> void:
	if value > top_points:
		top_points = value
		top_trick = LevelScore.TITLES.get(key, key.to_upper())

func end_run() -> void:
	hud.visible = false
	if progress != null and not game.automated:
		saved = InfiniteRecords.record(progress, id, distance, points()) == OK

func display(panel: Hud) -> void:
	panel.clock.caption = "%s   ·   %s" % [title.to_upper(), Ui.WORLDS[_world - 1].title.to_upper()]
	if game.run_time < _surge_until:
		panel.clock.caption = "REDLINE   ·   SPEED UP"
	panel.clock.time = "%s m" % Ui.thousands(distance)
	panel.clock.progress = "%s PTS     ×%d FLOW" % [Ui.thousands(points()), score.multiplier]
	panel.set_score_flow(score.flow, score.multiplier)
	if game.state == Game.State.RUNNING:
		var record := "NEW BEST   ·   %s m" % Ui.thousands(distance) if record_until > game.run_time else ""
		panel.show_state(_danger if _danger != "" else record, record if _danger != "" else "")
