## The first five minutes: in the first level a short prompt shows at the
## moment each move is first needed, in the player's own bindings on the
## device in use (InputGlyphs), and goes the moment the move is done. A move
## done once (anywhere, in any level) is never prompted again: it is kept in
## the settings' `taught` list. Prompts are text in the HUD's notice slot
## (Hud.show_prompt); they never pause, slow or steer anything.
##
## The moves and the moment each one is needed (read from the game's state,
## nothing is placed in the level):
##   jump         the run is under way (the first transfer comes within seconds)
##   double_jump  in the air, coming down below the roof left with nothing to
##                land on under the feet, the double jump still there
##   climb        the hands have caught a truck's side or back (the grab is
##                automatic): a jump with a direction toward it climbs over
##   slide        running on a roof at sliding speed with something low ahead
##                (a beam the body hits standing and clears sliding); in the
##                first level also once on a roof at speed after SLIDE_AFTER
##                seconds, as the first level has no such beam
##   dash         coming down short as for the double jump with the double
##                jump spent and the power (Shift) ready
## A prompt for a situation that ends (a landing, the hold let go) goes with
## it and comes back the next time the move is needed; a prompt that stays
## unanswered goes after SHOW_MAX seconds.
##
## Only a person's run is taught and recorded. A bot's run, a test and a
## recording get no prompts and record nothing unless `forced` (the first-run
## demo, the gamepad test): then `settings` is what they record into.
class_name Teach
extends Node

const FIRST_LEVEL := "w1-01-clock-in"
const MOVES := ["jump", "double_jump", "climb", "slide", "dash"]
const SHOW_MAX := 6.0                 # seconds an unanswered prompt stays up
const SHOW_MIN := 1.5                 # seconds a prompt stays up once shown, unless the move is done: long enough to read
const SLIDE_AFTER := 8.0              # run seconds before the first level offers the slide on its own
const LOOK_AHEAD := 1.2               # seconds of travel searched for something low
const SHORT_BELOW := 0.4              # metres below the roof left: coming down short
const SHORT_RAY := 8.0                # metres searched under the arc for a top to land on
const SHORT_TIME := 0.8               # seconds of the fall ahead that are searched
const SHORT_SAMPLES := 8

## The wording, one line per move, for keyboard and mouse and for a gamepad
## (often the same): {action} is the player's binding, shown as a key. The
## owner judges the wording (a taste verdict).
const LINES := {
	"jump": ["Press {jump} to jump to the next roof", "Press {jump} to jump to the next roof"],
	"double_jump": ["Press {jump} again in the air to double jump", "Press {jump} again in the air to double jump"],
	"climb": ["Hold {move_forward} and press {jump} to climb up", "Push {move_forward} and press {jump} to climb up"],
	"slide": ["Hold {slide} to slide", "Hold {slide} to slide"],
	"slide_toggle": ["Press {slide} to slide", "Press {slide} to slide"],
	"dash": ["Press {ability} in the air to dash", "Press {ability} in the air to dash"],
}

var game: Game
## Show and record even on an automated run (the first-run demo, tests).
var forced := false
## Prompt in any level, not only the first (tests in a lab).
var everywhere := false
## What is recorded into: the player's settings unless a test gives its own.
var settings: GameSettings = null
var showing := ""                     # the move whose prompt is up ("" when none)
var log: Array = []                   # [{"move", "text", "t", "device"}] every prompt shown, for tests and the demo
var _player: Player = null
var _shown_for := 0.0
var _left_y := 0.0                    # height of the feet on the last tick on a surface
var _ground_time := 0.0
var _slide_offered := false
var _ray := PhysicsRayQueryParameters3D.new()

func _init() -> void:
	name = "Teach"

func attach(p_game: Game) -> void:
	game = p_game
	InputGlyphs.notifier.changed.connect(_on_device)

func _settings() -> GameSettings:
	return settings if settings != null else GameSettings.shared()

## A person's run, or a forced one: moves are recorded.
func records() -> bool:
	return game != null and (forced or not game.automated)

## Prompts show only in the first level.
func teaches() -> bool:
	return records() and (everywhere or (game.course is LevelRun and (game.course as LevelRun).id == FIRST_LEVEL))

func taught(move: String) -> bool:
	return _settings().taught.has(move)

## Every move done: the prompts are over for good.
func all_taught() -> bool:
	for m: String in MOVES:
		if not taught(m):
			return false
	return true

func _physics_process(dt: float) -> void:
	if game == null or not is_instance_valid(game.player):
		return
	if game.player != _player:
		_bind(game.player)
	if not records():
		_hide()
		return
	var p := game.player
	if p.on_ground:
		_left_y = p.global_position.y
		_ground_time += dt
	else:
		_ground_time = 0.0
	if not teaches() or game.state != Game.State.RUNNING or game.paused or not p.alive or not p.controls_enabled:
		_hide()
		return
	if showing != "":
		_shown_for += dt
		if (not _still_needed(showing, p) and _shown_for >= SHOW_MIN) or _shown_for > SHOW_MAX:
			_hide()
		return
	var want := _needed(p)
	if want != "":
		_show(want)

## The first move not yet taught whose moment is now.
func _needed(p: Player) -> String:
	if not taught("jump"):
		return "jump"
	if not taught("climb") and p.face_hold:
		return "climb"
	if _short(p):
		if not taught("double_jump") and p.double_jump_available():
			return "double_jump"
		if not taught("dash") and not p.double_jump_available() and _power_ready():
			return "dash"
	if not taught("slide") and _on_roof_at_speed(p):
		if _low_ahead(p) or (not _slide_offered and game.run_time >= SLIDE_AFTER and _ground_time >= 0.5):
			return "slide"
	return ""

func _still_needed(move: String, p: Player) -> bool:
	match move:
		"climb":
			return p.face_hold
		"double_jump":
			return not p.on_ground and p.double_jump_available()
		"dash":
			return not p.on_ground and _power_ready()
		"slide":
			return p.on_ground
	return true

func _show(move: String) -> void:
	showing = move
	_shown_for = 0.0
	if move == "slide":
		_slide_offered = true
	_draw()
	log.append({"move": move, "text": game.hud.prompt_text, "t": snappedf(game.run_time, 0.01), "device": InputGlyphs.device})

func _draw() -> void:
	var key := showing
	if showing == "slide" and _player != null and _player.slide_toggle:
		key = "slide_toggle"
	var line: Array = LINES[key]
	game.hud.show_prompt(parts(InputGlyphs.text(String(line[0]), String(line[1]))))

func _hide() -> void:
	if showing == "":
		return
	showing = ""
	if game != null and game.hud != null:
		game.hud.show_prompt([])

func _on_device(_device: String) -> void:
	if showing != "":
		_draw()

## A template split into [text, is_key] parts, every {action} its binding's name.
static func parts(template: String) -> Array:
	var out: Array = []
	var rest := template
	while true:
		var open := rest.find("{")
		var close := rest.find("}", open + 1) if open >= 0 else -1
		if open < 0 or close < 0:
			break
		if open > 0:
			out.append([rest.substr(0, open), false])
		out.append([InputGlyphs.fill(rest.substr(open, close - open + 1)), true])
		rest = rest.substr(close + 1)
	if rest != "":
		out.append([rest, false])
	return out

## The words of every prompt for a device, as the player would read them now.
static func wording(device: String) -> Dictionary:
	var out := {}
	var was := InputGlyphs.device
	InputGlyphs.device = device
	for move: String in LINES:
		var line: Array = LINES[move]
		var text := ""
		for p: Array in parts(InputGlyphs.text(String(line[0]), String(line[1]))):
			text += String(p[0])
		out[move] = text
	InputGlyphs.device = was
	return out

# --- the moves done ------------------------------------------------------------

func _bind(p: Player) -> void:
	_player = p
	_hide()
	p.jumped.connect(_on_jumped)
	p.slide_started.connect(func(_boost: float) -> void: _done("slide"))
	if game.abilities != null and not game.abilities.used.is_connected(_on_used):
		game.abilities.used.connect(_on_used)

func _on_jumped(how: String) -> void:
	match how:
		"jump", "coyote", "slide":
			_done("jump")
		"double":
			_done("double_jump")
		"wall":
			if _player != null and _player.last_takeoff == "climb":
				_done("climb")

func _on_used(slot: String, _id: String) -> void:
	if slot == "ability":
		_done("dash")

func _done(move: String) -> void:
	if not records():
		return
	if showing == move:
		_hide()
	if not taught(move):
		_settings().mark_taught(move)

# --- the moments -----------------------------------------------------------------

func _power_ready() -> bool:
	if game.abilities == null:
		return false
	var cue: Dictionary = game.abilities.cue("ability")
	return String(cue.get("id", "")) != "" and String(cue.get("state", "")) == "ready"

## Coming down below the roof left, and the rest of the arc finds no top to
## land on: no vehicle's top comes under the feet in the next SHORT_TIME
## seconds of the fall (each judged in its own moving frame), and nothing
## standing is under the arc in the frame of the roof left.
func _short(p: Player) -> bool:
	if not _falling_below(p):
		return false
	var feet := p.global_position
	var g := p.tuning.gravity_down
	for n: Node in get_tree().get_nodes_in_group("vehicles"):
		var car := n as Vehicle
		if car == null or not car.is_inside_tree() or car.global_position.distance_to(feet) > 60.0:
			continue
		var rel := p.linear_velocity - car.velocity_at(feet)
		for k in SHORT_SAMPLES + 1:
			var t := SHORT_TIME * float(k) / float(SHORT_SAMPLES)
			var at := feet + Vector3(rel.x, 0.0, rel.z) * t + Vector3.UP * (p.linear_velocity.y * t - 0.5 * g * t * t)
			var local := car.to_local(at)
			var top := car.hull.top_height(local.x, local.z, false)
			if top > -INF and local.y <= top + 0.3 and local.y >= top - 1.5:
				return false             # a vehicle's top comes under the feet: it lands
	return _nothing_under_arc(p)

func _falling_below(p: Player) -> bool:
	if p.on_ground or p.face_hold or p.air_time < 0.2 or p.linear_velocity.y > -1.0:
		return false
	return p.global_position.y <= _left_y - SHORT_BELOW

## Nothing to stand on under the arc, in the frame of the roof left and in
## the ground's (a pier, a ramp, a stack that does not move).
func _nothing_under_arc(p: Player) -> bool:
	var feet := p.global_position
	var g := p.tuning.gravity_down
	var space := p.get_world_3d().direct_space_state
	_ray.collision_mask = Layers.PLAYER_MASK
	_ray.exclude = [p.get_rid()]
	for frame: Vector3 in [p.air_frame, Vector3.ZERO]:
		var rel := Vector3(p.linear_velocity.x - frame.x, 0.0, p.linear_velocity.z - frame.z)
		for k in SHORT_SAMPLES + 1:
			var t := SHORT_TIME * float(k) / float(SHORT_SAMPLES)
			var at := feet + rel * t + Vector3.UP * (p.linear_velocity.y * t - 0.5 * g * t * t)
			_ray.from = at + Vector3.UP * 0.6
			_ray.to = at - Vector3.UP * SHORT_RAY
			var hit := space.intersect_ray(_ray)
			if hit.is_empty():
				continue
			var body := hit.collider as CollisionObject3D
			if body != null and (body.collision_layer & Layers.NO_FOOTING) == 0:
				return false             # a top under the arc: it lands
	return true

func _on_roof_at_speed(p: Player) -> bool:
	return p.on_ground and p.ground is Vehicle and not p.sliding and p.surface_speed >= p.tuning.slide_min_speed() + 0.5

## Something low ahead within LOOK_AHEAD seconds of travel: it meets the body
## standing (head height) and not sliding (under the sliding height).
func _low_ahead(p: Player) -> bool:
	var v := Vector3(p.linear_velocity.x, 0.0, p.linear_velocity.z)
	if v.length() < 1.0:
		return false
	var reach := v.normalized() * clampf(v.length() * LOOK_AHEAD, 4.0, 45.0)
	var feet := p.global_position
	var space := p.get_world_3d().direct_space_state
	var mask := Layers.SOLID & ~Layers.VEHICLES
	var ex: Array[RID] = [p.get_rid()]
	if p.ground is CollisionObject3D:
		ex.append((p.ground as CollisionObject3D).get_rid())
	_ray.collision_mask = mask
	_ray.exclude = ex
	_ray.from = feet + Vector3.UP * (Player.HEIGHT - 0.15)
	_ray.to = _ray.from + reach
	var high := space.intersect_ray(_ray)
	if high.is_empty():
		return false
	_ray.from = feet + Vector3.UP * (Player.SLIDE_HEIGHT - 0.3)
	_ray.to = _ray.from + reach
	var low := space.intersect_ray(_ray)
	return low.is_empty()
