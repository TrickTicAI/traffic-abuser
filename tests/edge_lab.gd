## Fixture for jumps at the edges of real, moving vehicles: a straight (or
## curved) road with a few vehicles of the First Run's kinds at its speeds, the
## real Game around them, and a runner driven by key and mouse events, the way
## the menus' tests press keys. One call plays one jump and returns what was
## measured, in the frame of the vehicle that was left.
class_name EdgeLab
extends RefCounted

const T := 1.0 / 120.0
const SETTINGS_FILE := "user://test-edge-settings.cfg"
const KEYS := {"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE, "slide": KEY_CTRL, "ability": KEY_SHIFT}
## Outward direction of each edge in the vehicle's frame (front is -Z).
const OUT := {"rear": Vector3(0, 0, 1), "front": Vector3(0, 0, -1), "left": Vector3(-1, 0, 0), "right": Vector3(1, 0, 0)}

var tree: SceneTree
var game: Game
var mine: Vehicle
var jumps: Array[String] = []
var landings: Array = []          # [surface, fall speed]
var ledges := 0
## Set to play with a gamepad's events instead of keys (BotInput "pad": the
## same names press the bindings' buttons and stick directions).
var hands: BotInput = null
## Called with each new runner (RoadsideLab.respawn): a test sets the
## runner's own options there (hold or toggle).
var spawned := Callable()
var _down := {}
const ACTIONS := {"forward": "move_forward", "back": "move_back", "left": "move_left", "right": "move_right", "jump": "jump", "slide": "slide", "ability": "ability"}

static func make(p_tree: SceneTree, preset := "first") -> EdgeLab:
	var lab := EdgeLab.new()
	lab.tree = p_tree
	if FileAccess.file_exists(SETTINGS_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	GameSettings.path = SETTINGS_FILE
	Tuning.pin(Tuning.of(preset))
	lab.game = load("res://main.tscn").instantiate()
	lab.game.hosted = true
	p_tree.root.add_child(lab.game)
	return lab

# --- keys and mouse -----------------------------------------------------------

func key(name: String, pressed: bool) -> void:
	if _down.get(name, false) == pressed:
		return
	_down[name] = pressed
	if hands != null:
		hands.hold(ACTIONS[name], pressed)
		return
	var e := InputEventKey.new()
	e.physical_keycode = KEYS[name]
	e.keycode = KEYS[name]
	e.pressed = pressed
	Input.parse_input_event(e)

func release_keys() -> void:
	for name: String in KEYS:
		key(name, false)

## Turn the view to a yaw with one mouse movement.
func look(yaw: float) -> void:
	var turn := angle_difference(game.camera.yaw, yaw)
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(-turn / game.camera.sensitivity, 0.0)
	e.screen_relative = e.relative
	Input.parse_input_event(e)

func ticks(n: int) -> void:
	for i in n:
		await tree.physics_frame

# --- the world ------------------------------------------------------------------

## One vehicle of a test road, placed by its middle.
static func vehicle(kind: String, lane: int, s: float, speed: float, extra := {}) -> Dictionary:
	var out := {"kind": kind, "lane": lane, "s": s, "speed": speed, "cargo": false, "min_gap": 1.0, "headway": 0.02}
	out.merge(extra, true)
	return out

## Load a road with `traffic` (the runner starts on its first vehicle) and let
## the world run until the suspension has settled.
func load_road(traffic: Array, pieces: Array = [{"straight": 4000.0}]) -> void:
	release_keys()
	var c := TrackCourse.new()
	c.data = {"id": "edge", "title": "Edge", "origin": Vector3.ZERO, "heading": 0.0, "pieces": pieces, "lanes": 3, "gaps": [],
		"finish_s": 3900.0, "kill_depth": 4.0, "traffic": traffic, "start_vehicle": 0, "props": []}
	c.id = "edge"
	c.title = "Edge"
	c.finish_s = 3900.0
	c.kill_depth = 4.0
	game.load_course(c)
	mine = game.start_vehicle
	jumps.clear()
	landings.clear()
	ledges = 0
	var p := game.player
	p.jumped.connect(func(how: String) -> void: jumps.append(how))
	p.landed.connect(func(fall: float, on: Object) -> void: landings.append([on, fall]))
	p.ledge_assisted.connect(func(_h: float) -> void: ledges += 1)
	await ticks(2)
	key("slide", true)                # a first input that moves nothing: the world starts
	await ticks(3)
	key("slide", false)
	await ticks(50)

func local(v: Vehicle = null) -> Vector3:
	var body := mine if v == null else v
	return body.global_transform.affine_inverse() * game.player.global_position

## The runner's velocity relative to a vehicle, in that vehicle's frame.
func relative_velocity(v: Vehicle = null) -> Vector3:
	var body := mine if v == null else v
	return body.global_transform.basis.inverse() * (game.player.linear_velocity - body.velocity_at(game.player.global_position))

## Metres from the feet to an edge of a top of the vehicle stood on (negative past it).
func to_edge(edge: String, top: Dictionary) -> float:
	var q := local()
	match edge:
		"rear": return float(top.z1) - q.z
		"front": return q.z - float(top.z0)
		"left": return q.x - float(top.x0)
		_: return float(top.x1) - q.x

## World yaw that looks out over an edge of the vehicle stood on.
func yaw_out(edge: String) -> float:
	var d: Vector3 = mine.global_transform.basis * (OUT[edge] as Vector3)
	return atan2(-d.x, -d.z)

func top_named(name: String) -> Dictionary:
	for t: Dictionary in mine.hull.tops:
		if String(t.name) == name:
			return t
	return mine.hull.tops[0]

## Run at an edge of the top stood on and press jump there.
##   edge      "rear", "front", "left" or "right"
##   how       "turn" looks out over the edge and holds W; "keys" keeps looking
##             down the road and holds the key that runs that way (S for the rear)
##   press     {"before": metres} presses jump that far before the edge;
##             {"after": seconds} that long after the feet left the top;
##             {"standing": metres} walks to that far from the edge, stops, jumps
##             with no direction held ("with_key": the direction goes down
##             with the jump); {"none": true} never presses ("let_go_at":
##             metres before the edge at which the direction is let go)
##   hold_air  keep the direction held through the flight (a person running on does)
## Returns: fired (kinds of take-off), how (the first one: "jump", "coyote",
## "double", "wall", "climb"), take_d (metres before the edge at the press),
## take_out and take_up (velocity relative to the vehicle left), apex (m above
## the top left), far (metres beyond the edge at the landing, in the frame of
## the vehicle left), air (s), on (kind of what was landed on, "" for none),
## on_top (the top's name), in (metres inside that top from its near edge),
## dead (reason or ""), drop (m the feet were below the top at the take-off),
## left_at, out_at_leave, fall_at_leave (where and how fast the feet left the
## top when they walked off it), sink (m the feet went below the top while
## still on it), ledges (ledge assists), kept (alive on a vehicle afterwards).
func jump(edge: String, how: String, press: Dictionary, top_name := "", hold_air := true, settle_ticks := 90) -> Dictionary:
	var p := game.player
	var top := top_named(top_name)
	var top_y := float(top.y0)
	var out: Vector3 = OUT[edge]
	var held := "forward"
	if how == "turn":
		look(yaw_out(edge))
	else:
		look(yaw_out("front"))
		held = {"rear": "back", "front": "forward", "left": "left", "right": "right"}[edge]
	await ticks(2)
	var r := {"fired": [], "take_d": NAN, "take_out": NAN, "take_up": NAN, "apex": -INF, "far": NAN, "air": NAN, "on": "", "on_top": "", "in": NAN,
		"dead": "", "drop": NAN, "ledges": 0, "left_at": NAN, "sink": 0.0, "fall_at_leave": NAN, "out_at_leave": NAN, "how": ""}
	var pressed := false
	var left_tick := -1
	var take_tick := -1
	var standing := press.has("standing")
	var stopped := 0
	jumps.clear()
	landings.clear()
	ledges = 0
	key(held, true)
	for i in 1200:
		await tree.physics_frame
		if not p.alive:
			r.dead = p.death_reason
			break
		var d := to_edge(edge, top)
		var q := local()
		if take_tick < 0 and left_tick < 0 and p.on_ground:
			r.sink = maxf(r.sink, top_y - q.y)
		if left_tick < 0 and not p.on_ground and jumps.is_empty():
			left_tick = i
			r.left_at = d
			r.fall_at_leave = relative_velocity().y
			r.out_at_leave = relative_velocity().dot(out)
		if not pressed:
			var go := false
			if press.has("before"):
				go = d <= float(press.before)
			elif press.has("after"):
				go = left_tick >= 0 and i - left_tick >= roundi(float(press.after) / T)
			elif press.has("let_go_at") and d <= float(press.let_go_at):
				key(held, false)              # coasting to the edge with no key held
			elif standing:
				# Feathering the key, as a person edging up to a drop does: let go
				# where the stop ends at the wanted place.
				var speed := relative_velocity().dot(out)
				key(held, d - speed * speed / (2.0 * p.tuning.stop_decel()) - speed * T > float(press.standing) + 0.02)
				var rv0 := relative_velocity()
				stopped = stopped + 1 if Vector2(rv0.x, rv0.z).length() < 0.05 and d <= float(press.standing) + 0.06 else 0
				go = stopped >= 12
			if go:
				pressed = true
				r.take_d = d
				if bool(press.get("with_key", false)):
					key(held, true)           # the direction and the jump go down together
				key("jump", true)
		elif i % 4 == 0:
			key("jump", false)
		if take_tick < 0 and not jumps.is_empty():
			take_tick = i
			landings.clear()              # a landing before the take-off (a step down onto a cab roof) is not this jump's
			var rv := relative_velocity()
			r.take_out = rv.dot(out)
			r.take_up = rv.y
			r.how = p.last_takeoff
			r.drop = top_y - q.y
			if not hold_air:
				key(held, false)
		if take_tick >= 0 or left_tick >= 0:
			r.apex = maxf(r.apex, q.y - top_y)
		if (take_tick >= 0 or (press.has("none") and left_tick >= 0)) and not landings.is_empty():
			var body: Object = landings[0][0]
			r.air = float(i - (take_tick if take_tick >= 0 else left_tick)) * T
			r.far = -to_edge(edge, top)
			if body is Vehicle:
				var v := body as Vehicle
				r.on = v.kind + ("" if v != mine else " (the same)")
				var ql := local(v)
				for t: Dictionary in v.tops():
					if ql.x >= float(t.x0) - 0.4 and ql.x <= float(t.x1) + 0.4 and ql.z >= float(t.z0) - 0.4 and ql.z <= float(t.z1) + 0.4 and absf(ql.y - float(t.y0)) < 0.5:
						r.on_top = String(t.name)
						# Metres inside the top from the edge first met, travelling along `out` of the vehicle left.
						var along: Vector3 = v.global_transform.basis.inverse() * (mine.global_transform.basis * out)
						if absf(along.z) > absf(along.x):
							r["in"] = (ql.z - float(t.z0)) if along.z > 0.0 else (float(t.z1) - ql.z)
							r["room"] = float(t.z1) - float(t.z0)
						else:
							r["in"] = (ql.x - float(t.x0)) if along.x > 0.0 else (float(t.x1) - ql.x)
							r["room"] = float(t.x1) - float(t.x0)
			else:
				r.on = String((body as Node).name) if body is Node else "?"
			break
		if standing and i > 900:
			break
	key("jump", false)
	r.fired = jumps.duplicate()
	r.ledges = ledges
	# What became of the landing: hands off the keys (the touchdown catch
	# stops the runner), still on it and alive a moment later.
	release_keys()
	for i in settle_ticks:
		await tree.physics_frame
		if not p.alive:
			r.dead = p.death_reason
			break
	r["kept"] = p.alive and p.on_ground and p.ground is Vehicle
	r["all_fired"] = jumps.duplicate()
	release_keys()
	return r

## A jump that falls short: run off the front of the vehicle stood on and jump
## at its edge, toward `target` ahead; when the runner meets its back below
## the roof, press jump `delay` ticks later, the direction still held or let go.
## Returns touched_below (m under the target's roof at the touch, NAN when it
## never touched), fired, how (the last take-off), on_roof, dead.
func fall_short(target: Vehicle, delay: int, hold: bool) -> Dictionary:
	var p := game.player
	var roof_y := float((target.tops()[0] as Dictionary).y0)
	look(yaw_out("front"))
	await ticks(2)
	var top := top_named("")
	key("forward", true)
	var jumped := false
	var hit_tick := -1
	var pressed := false
	var r := {"touched_below": NAN, "fired": [], "how": "", "on_roof": false, "dead": ""}
	jumps.clear()
	for i in 900:
		await tree.physics_frame
		if not p.alive:
			r.dead = p.death_reason
			break
		if not jumped and to_edge("front", top) <= 0.1 and p.on_ground:
			jumped = true
			key("jump", true)
		elif jumped and not pressed and i % 3 == 0:
			key("jump", false)
		if jumped and hit_tick < 0 and not p.on_ground and not jumps.is_empty() and absf(relative_velocity(target).z) < 0.5:
			hit_tick = i
			r.touched_below = roof_y - local(target).y
			if not hold:
				key("forward", false)
		if hit_tick >= 0 and not pressed and i - hit_tick >= delay:
			pressed = true
			key("jump", true)
		if pressed and p.on_ground:
			r.on_roof = p.ground == target and absf(local(target).y - roof_y) < 0.1
			break
	r.fired = jumps.duplicate()
	r.how = p.last_takeoff
	release_keys()
	return r
