## A course built from the plain data of src/tracks.gd: the developer fixture
## tracks and the hand-built First Run.
##
## Two things a track may ask for beyond a road with traffic on it:
##   "window": {"behind": 90, "ahead": 260, "rails": 60}   only the vehicles this
##       near the runner have bodies, and of those only the ones within
##       `rails` metres stand on wheel physics (see Vehicle.on_rails). The others are places on the road moving at their
##       lane's speed ("ghosts"); one gets a body when its place comes into the
##       window and gives it up when it has left. A level-length convoy costs
##       what its nearest forty vehicles cost.
##   "events": [{"player_s": 720, "crash": {...}}]   things that happen when the
##       runner passes a distance. "crash" is a signalled crash (see _stage_crash).
##   "pickups"            pickups along the road (see Collectibles.add_from); coins are a level's only
class_name TrackCourse
extends Course

const WINDOW_INTERVAL := 6        # physics ticks between window passes
const TICK_RATE := 120.0          # physics ticks per game second (Slow Motion lowers the engine's rate, never this)
const WINDOW_SLACK := 20.0        # a body gives its place up this far outside where a ghost gets one
const LANE_TOLERANCE := 1.9

var data: Dictionary
var game: Game
## The movement numbers the traffic follows (its speed scale; the First Run's
## spacing). The layout is fetched for them when a section is placed; a change
## of the traffic scale in between reaches the vehicles on the road at once.
var tuning: Tuning = null
var _layout_for := ""             # the tuning values `data` was fetched for
var _live := 1.0                  # the traffic scale now against the one `data` was fetched with
var clock := 0                    # physics ticks the world of this section has run
## A van that crashes slews against the barrier only below this speed, and
## keeps SLEW_CLEAR metres off it until then. The first build's van (23 m/s)
## reaches the barrier at about 12 m/s and scrapes along it to a stop. Faster
## traffic takes longer to brake, not to cross the lane: a van that met the
## barrier at 20 m/s or more was thrown back into its lane as a wreck and the
## vans behind it ran into it.
const SLEW_CLOSE_SPEED := 12.0
const SLEW_CLEAR := 1.2
const SLEW_FULL_RATE_SPEED := 30.0   # above this the van crosses over more slowly, or it overshoots into the barrier

var crash_victim: Vehicle = null  # the vehicle of a signalled crash, from its signal on
var _props: Node3D
var _specs: Array = []            # the traffic list of the section in play
var _bodies := {}                 # index into _specs -> Vehicle, while it has a body
var _ghosts := {}                 # index into _specs -> {"s": metres, "tick": clock when it was there}
var _fired := {}                  # index into data.events -> true
var _staged: Array = []           # [clock tick, Callable]: what a running event still has to do

static func open(track_id: String) -> TrackCourse:
	var c := TrackCourse.new()
	c.tuning = Tuning.active()
	c.tuning.changed.connect(c._on_tuning_changed)
	c.data = Tracks.get_track(track_id, c.tuning)
	c._layout_for = c._layout_key()
	c.id = String(c.data.id)
	c.title = String(c.data.title)
	c.finish_s = float(c.data.finish_s)
	c.kill_depth = float(c.data.get("kill_depth", 25.0))
	return c

func sections() -> int:
	return 1 + (data.get("checkpoints", []) as Array).size()

func section(index: int) -> Dictionary:
	if index <= 0:
		return {"at_s": -INF, "traffic": data.traffic, "start_vehicle": data.start_vehicle}
	return (data.checkpoints as Array)[index - 1]

func build(p_game: Node) -> void:
	game = p_game as Game
	road = Road.new()
	road.name = "Road"
	add_child(road)
	var first_s := 0.0
	for i in sections():
		for spec: Dictionary in section(i).traffic:
			first_s = minf(first_s, float(spec.s))
	road.setup(RoadPath.new(data.origin, data.heading, data.pieces, id), int(data.lanes), data.gaps, first_s - 60.0, NAN, float(data.get("median", 0.0)))
	_props = Node3D.new()
	_props.name = "Props"
	add_child(_props)
	Props.build(_props, road, data)
	if data.has("pickups"):
		collectibles = Collectibles.new()
		add_child(collectibles)
		collectibles.add_from(data, road)

func _layout_key() -> String:
	return "%.4f %.4f" % [tuning.traffic_scale, tuning.gap_extra()]

## The traffic scale changed while the world stands or runs: every vehicle on
## the road takes the new speed (drivers speed up and brake as they do), and
## the ones without bodies keep their places and go on at it.
func _on_tuning_changed() -> void:
	if tuning == null or not data.has("traffic_scale"):
		return
	var live := tuning.traffic_scale / float(data.traffic_scale)
	if is_equal_approx(live, _live):
		return
	for i: int in _ghosts.keys():
		_ghosts[i] = {"s": _ghost_s(i), "tick": clock}
	var ratio := live / _live
	_live = live
	if traffic == null or not is_instance_valid(traffic):
		return
	for v in traffic.vehicles:
		if is_instance_valid(v) and not v.is_wreck:
			v.cruise_speed *= ratio
			if v.has_meta("cruise"):
				v.set_meta("cruise", float(v.get_meta("cruise")) * ratio)

func place(index: int) -> Vehicle:
	if tuning != null and _layout_for != "" and _layout_key() != _layout_for:
		# The numbers changed since the layout was made: this attempt gets the
		# layout for the numbers in use (the road and its props do not move).
		data = Tracks.get_track(id, tuning)
		_layout_for = _layout_key()
	_live = 1.0
	if traffic != null:
		traffic.clear()
		traffic.queue_free()
	traffic = Traffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(road)
	var sec := section(index)
	if data.has("window"):
		traffic.rails_beyond = float(data.window.get("rails", INF))
		traffic.focus_s = float((sec.traffic as Array)[int(sec.start_vehicle)].s)
	_specs = sec.traffic
	_bodies.clear()
	_ghosts.clear()
	_fired.clear()
	_staged.clear()
	crash_victim = null
	clock = 0
	var events: Array = data.get("events", [])
	for i in events.size():
		if float(events[i].player_s) <= float(sec.at_s):
			_fired[i] = true
	var start_i := int(sec.start_vehicle)
	var ref := float(_specs[start_i].s)
	for i in _specs.size():
		var s := float(_specs[i].s)
		if data.has("window") and not _in_window(s, ref):
			_ghosts[i] = {"s": s, "tick": 0}
		else:
			_spawn(i, s)
	restart_section = index
	start_local = sec.get("start_local", Vector3.INF)
	if collectibles != null:
		collectibles.restart(index == 0)
	return _bodies[start_i]

## Give vehicle `i` of the section's list its body, `s` metres along the road.
func _spawn(i: int, s: float) -> Vehicle:
	var spec: Dictionary = _specs[i]
	var v := traffic.spawn(String(spec.kind), int(spec.lane), s, float(spec.speed) * _live)
	if spec.has("headway"):
		v.headway = float(spec.headway)
	if spec.has("min_gap"):
		v.min_gap = float(spec.min_gap)
	if spec.has("cruise"):
		v.cruise_speed = float(spec.cruise) * _live
	if spec.has("stop_at"):
		v.stop_at = float(spec.stop_at)
	if not bool(spec.get("cargo", true)):
		v.clear_cargo()
	if bool(spec.get("broken", false)):
		v.warn()
		v.wreck("broken")
	if spec.has("flow"):
		v.set_meta("flow", String(spec.flow))
	traffic.set_plan(v, spec.get("plan", []))
	v.on_rails = not is_nan(traffic.focus_s) and absf(s - traffic.focus_s) > traffic.rails_beyond and not v.is_wreck
	_bodies[i] = v
	return v

func tick(player: Player, dt: float) -> void:
	if collectibles != null:
		collectibles.tick(player, game.abilities, dt)
	for i in range(restart_section + 1, sections()):
		if game.player_s >= float(section(i).at_s) and player.alive and player.on_ground:
			restart_section = i
			checkpoint_reached.emit(i, game.run_time)
	var events: Array = data.get("events", [])
	for i in events.size():
		if not _fired.has(i) and game.player_s >= float(events[i].player_s):
			_fired[i] = true
			if events[i].has("crash"):
				_stage_crash(events[i].crash)
	if player.alive and game.player_s >= finish_s:
		finished.emit(game.run_time)

## The course's own clock: it runs whenever the world does (also while the
## runner lies dead and the traffic drives on), so a staged crash plays out.
func _physics_process(_dt: float) -> void:
	if game == null or traffic == null or game.paused or game.state == Game.State.READY:
		return
	clock += 1
	if data.has("window"):
		traffic.focus_s = game.player_s
	while not _staged.is_empty() and int(_staged[0][0]) <= clock:
		var step: Array = _staged.pop_front()
		(step[1] as Callable).call()
	if crash_victim != null and is_instance_valid(crash_victim) and crash_victim.has_meta("slewing") and not crash_victim.is_wreck:
		if String(crash_victim.get_meta("slewing")) == "out" and crash_victim.speed < SLEW_CLOSE_SPEED:
			crash_victim.pull_over(road.left_edge() + 1.3, 5.0)
			crash_victim.set_meta("slewing", "in")
		# Into the barrier, or all but stopped short of it: the end of its drive.
		elif (String(crash_victim.get_meta("slewing")) == "in" and crash_victim.side <= crash_victim.lane_target + 0.3) or crash_victim.speed < 2.0:
			crash_victim.crash(0.2)
	if data.has("window") and clock % WINDOW_INTERVAL == 0:
		_window_pass()

func _after(seconds: float, what: Callable) -> void:
	var at := clock + roundi(seconds * TICK_RATE)
	var i := _staged.size()
	while i > 0 and int(_staged[i - 1][0]) > at:
		i -= 1
	_staged.insert(i, [at, what])

# ---- the window ----------------------------------------------------------------------

func _in_window(s: float, ref: float, slack := 0.0) -> bool:
	var w: Dictionary = data.window
	return s >= ref - float(w.behind) - slack and s <= ref + float(w.ahead) + slack

## Where a ghost is now: it has kept its lane's speed since it was last seen.
func _ghost_s(i: int) -> float:
	var g: Dictionary = _ghosts[i]
	return float(g.s) + float(_specs[i].speed) * _live * float(clock - int(g.tick)) / TICK_RATE

func _window_pass() -> void:
	var ref := game.player_s
	for i: int in _bodies.keys():
		var v: Vehicle = _bodies[i]
		if not is_instance_valid(v) or v.is_queued_for_deletion():
			_bodies.erase(i)          # it fell out of the world
			continue
		if _in_window(v.s, ref, WINDOW_SLACK) or v == game.start_vehicle or v.has_meta("held"):
			continue
		_bodies.erase(i)
		if not v.is_wreck and not v.hazard:
			_ghosts[i] = {"s": v.s, "tick": clock}
		traffic.remove(v)
	for i: int in _ghosts.keys():
		var s := _ghost_s(i)
		if _in_window(s, ref) and _room_for(i, s):
			_ghosts.erase(i)
			_spawn(i, s)

## Nothing with a body stands where ghost `i` would get one.
func _room_for(i: int, s: float) -> bool:
	var spec: Dictionary = _specs[i]
	var side := road.lane_offset(int(spec.lane))
	var half := float(Tracks.LENGTH.get(String(spec.kind), 14.0)) * 0.5
	for o in traffic.vehicles:
		if is_instance_valid(o) and absf(o.side - side) < LANE_TOLERANCE and absf(o.s - s) < o.half_length + half + 1.0:
			return false
	return true

# ---- a signalled crash ----------------------------------------------------------------

## The vehicles of one flow that have bodies and still drive, front one first.
func flow_bodies(flow: String) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	for v in traffic.vehicles:
		if is_instance_valid(v) and not v.is_wreck and String(v.get_meta("flow", "")) == flow:
			out.append(v)
	out.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.s > b.s)
	return out

## A signalled crash, as a level sheet writes one:
##   {"flow": "l1_vans", "ahead": 60, "lights": 2.0, "brake": 9.0,
##    "follow_brake": 7.0, "stagger": 0.08, "hold": 10.0}
## The nearest vehicle of the flow whose rear is at least `ahead` metres in
## front of the runner signals (hazard lights, beacon, beeps) for `lights`
## seconds, then brakes at `brake` m/s² and slews left into the median barrier,
## a wreck. Each vehicle of the flow behind it brakes to a stop at
## `follow_brake`, `stagger` seconds after the one in front of it, stands until
## `hold` seconds after it began to brake, and drives on.
func _stage_crash(c: Dictionary) -> void:
	var flow := flow_bodies(String(c.flow))
	flow.reverse()
	for v in flow:
		if v.s - v.half_length >= game.player_s + float(c.ahead):
			crash_victim = v
			break
	if crash_victim == null:
		return
	crash_victim.warn()
	crash_victim.set_meta("held", true)
	_after(float(c.lights), _crash_begins.bind(c))

func _crash_begins(c: Dictionary) -> void:
	var victim := crash_victim
	if not is_instance_valid(victim):
		return
	if not victim.is_wreck:
		victim.brake = float(c.brake)
		victim.cruise_speed = 0.0
		# Out of its lane at once, but a metre short of the barrier while it
		# is fast (see SLEW_CLOSE_SPEED).
		victim.pull_over(road.left_edge() + 1.3 + SLEW_CLEAR, 5.0 * clampf(SLEW_FULL_RATE_SPEED / maxf(victim.speed, 1.0), 0.5, 1.0))
		victim.set_meta("slewing", "out")
	var k := 0
	for f in flow_bodies(String(c.flow)):
		if f == victim or f.s > victim.s:
			continue
		k += 1
		f.set_meta("held", true)
		_after(float(c.stagger) * float(k), _hold.bind(f, c))
	# The ones still far behind would only join the back of the queue, out of sight.
	for i: int in _ghosts.keys():
		if String(_specs[i].get("flow", "")) == String(c.flow) and _ghost_s(i) < victim.s:
			_ghosts.erase(i)

func _hold(f: Vehicle, c: Dictionary) -> void:
	if not is_instance_valid(f) or f.is_wreck:
		return
	f.set_meta("cruise", f.cruise_speed)
	f.brake = float(c.follow_brake)
	f.cruise_speed = 0.0
	_after(float(c.hold), _release.bind(f))

func _release(f: Vehicle) -> void:
	if not is_instance_valid(f) or f.is_wreck:
		return
	f.brake = Vehicle.BRAKE
	f.cruise_speed = float(f.get_meta("cruise", f.cruise_speed))
	f.remove_meta("held")
