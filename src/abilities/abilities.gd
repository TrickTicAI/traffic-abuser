## The ability system of the runner: one power on Shift, one tool on the right
## mouse button and one pickup slot on Q, each with its cooldown or charges,
## plus the timed effects of pickups (shield, coin magnet, freeze) and of Slow
## Motion. The numbers are AbilityData's.
##
## A power never moves the player itself. It asks the body for a change of
## velocity (Player.push, launch, lift, dive, pull) and the player's own
## integrator and the physics solver do the rest, with the same contacts and
## the same deaths as a run or a jump (tests/abilities.gd and the power cases
## of tests/never_inside.gd hold it to that).
##
## Game keeps one Abilities for the whole run and binds it to each new player.
## A level restart resets it; a checkpoint restart puts the cooldowns, the
## Pulse shots and the pickup slot back to what snapshot() took when the
## checkpoint was reached, with no timed effect running. Tests may use one
## without a Game: add it to the tree, equip(), bind(player).
##
## For other teams:
##   cue(slot)        what the HUD shows for "ability", "tool" and "pickup"
##   sound(event)     the audio hook: an event id per thing that should be heard
##                    ("power.air_dash", "tool.stomp.land", "pickup.take.nitro",
##                    "ready.ability", "refused", "blocked.shield", ...)
##   tricks.trick     the scoring hook (AbilityTricks)
##   hazards_frozen   true while Freeze runs; nodes in group "hazards" also get
##                    set_frozen(true/false) when they have that method
##   pulse_hit        what a Pulse shot hit; a body with pulse_hit(at, direction)
##                    (a switch, a drone, a fuel tanker) is told directly
class_name Abilities
extends Node

## Something was used: slot "ability", "tool" or "pickup" and the item id. One
## per use (an Airbag going off included): the signal for a hands animation.
signal used(slot: String, id: String)
signal refused(slot: String, id: String, why: String) # pressed and nothing happened: "cooling", "empty", "no anchor", "on a surface", "no room", "passive"
signal became_ready(slot: String, id: String)         # a cooldown ran out, or a Pulse shot came back
signal effect_started(id: String, seconds: float)
signal effect_ended(id: String)
signal pickup_taken(kind: String)
signal blocked(id: String, what: String)              # "shield" or "airbag" took a "deadly" touch or a "throw"
signal pulse_fired(from: Vector3, to: Vector3)
signal pulse_hit(target: Object, at: Vector3)
signal stomp_landed(surface: Object, bounced: Array)  # the bodies the landing bounced
signal van_called(vehicle: Vehicle)
signal sound(event: String)

const ACTIONS := {"ability": "ability", "tool": "tool", "fire": "fire", "use_pickup": "pickup"}
const HOOK_MASK := Layers.VEHICLES | Layers.WRECKS | Layers.STATIC_SAFE | Layers.HAZARDS | Layers.DEADLY
const PULSE_MASK := Layers.SOLID | Layers.TRIGGERS
const SPENT := 0.0001                  # a timer this near zero is over (120 ticks of 1/120 s are one second, not one and a bit)

var player: Player = null
var game: Node = null                  # the Game, when there is one (Truck Call needs its road and traffic)
var ability: String = AbilityData.START_LOADOUT.ability
var tool: String = AbilityData.START_LOADOUT.tool
var pickup := ""                       # the kind in the slot, "" when empty
var cooldown := {"ability": 0.0, "tool": 0.0}   # seconds left
var charges := 0                       # Pulse shots in hand
var recharge := 0.0                    # seconds until the next shot comes back
var effects := {}                      # id -> seconds left: slow_motion, shield, coin_magnet, freeze
var hazards_frozen := false
var uses := {}                         # id -> times used in this run
var tricks := AbilityTricks.new()
var world_pace := 1.0
var world_paused := false              # the run is paused: Slow Motion lets go of the clock meanwhile

var _wanted := {}                      # slot -> true: pressed since the last tick
var _tick_rate := 120                  # the project's physics rate (ticks per game second)

func _init() -> void:
	name = "Abilities"
	_tick_rate = int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 120))
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -10     # before the player and the course on each tick

func _exit_tree() -> void:
	world_pace = 1.0
	_set_time_scale(1.0)

# --- The loadout and the run ---------------------------------------------------

## Equip a power and a tool ("" for none; an unknown id counts as none) and
## start over: everything ready, the slot empty, no effect running.
func equip(ability_id: String, tool_id: String) -> void:
	ability = ability_id if AbilityData.POWERS.has(ability_id) else ""
	tool = tool_id if AbilityData.TOOLS.has(tool_id) else ""
	reset()

## A new attempt from the level's start.
func reset() -> void:
	cooldown = {"ability": 0.0, "tool": 0.0}
	charges = _max_charges()
	recharge = 0.0
	pickup = ""
	uses.clear()
	_wanted.clear()
	_clear_effects()
	tricks.reset()

## What a checkpoint keeps: the cooldowns, the Pulse shots and the slot.
func snapshot() -> Dictionary:
	return {"ability": ability, "tool": tool, "cooldown": cooldown.duplicate(), "charges": charges, "recharge": recharge, "pickup": pickup}

## Back to a snapshot (a checkpoint restart). No timed effect survives it.
func restore(state: Dictionary) -> void:
	if String(state.get("ability", ability)) != ability or String(state.get("tool", tool)) != tool:
		reset()                      # the loadout changed since: nothing to go back to
		return
	cooldown = (state.cooldown as Dictionary).duplicate()
	charges = int(state.charges)
	recharge = float(state.recharge)
	pickup = String(state.pickup)
	_wanted.clear()
	_clear_effects()
	tricks.restarted()

## Follow a (new) player body.
func bind(p_player: Player, p_game: Node = null) -> void:
	player = p_player
	if p_game != null:
		game = p_game
	_wanted.clear()
	if player == null:
		return
	player.deadly_guard = _guard_deadly
	player.throw_guard = _guard_throw
	player.stomped.connect(_on_stomped)
	player.landed.connect(_on_landed)
	player.pull_ended.connect(func(_why: String) -> void: sound.emit("power.grapple.release"))
	tricks.attach(player)

## The run paused or resumed (Game.pause_changed).
func set_world_paused(on: bool) -> void:
	world_paused = on
	_set_time_scale(1.0 if on or not effects.has("slow_motion") else float(AbilityData.TOOLS.slow_motion.scale))

func active(effect: String) -> bool:
	return effects.has(effect)

# --- What the HUD shows ----------------------------------------------------------

## {id, title, state, left, total, charges, max_charges} for "ability", "tool"
## or "pickup". state: "ready" (press it), "active" (it is running), "cooling"
## (`left` of `total` seconds to go), "spent" (no Pulse shot in hand), "armed"
## (the Airbag, waiting), "empty" (nothing in the slot or equipped).
func cue(slot: String) -> Dictionary:
	var out := {"id": "", "title": "", "state": "empty", "left": 0.0, "total": 0.0, "charges": 0, "max_charges": 0}
	if slot == "pickup":
		if pickup != "":
			out.id = pickup
			out.title = AbilityData.title(pickup)
			out.state = "ready"
		return out
	var id := ability if slot == "ability" else tool
	if id == "":
		return out
	var d := AbilityData.of(id)
	out.id = id
	out.title = String(d.title)
	out.left = float(cooldown[slot])
	out.total = float(d.get("cooldown", 0.0))
	out.state = "cooling" if out.left > 0.0 else "ready"
	match id:
		"pulse_launcher":
			out.charges = charges
			out.max_charges = int(d.charges)
			out.left = recharge
			out.total = float(d.recharge)
			out.state = "ready" if charges > 0 else "spent"
		"airbag":
			if out.state == "ready":
				out.state = "armed"
		"slow_motion":
			if effects.has(id):
				out.state = "active"
		"jet_burst":
			if player != null and is_instance_valid(player) and player.powers.lift_time > 0.0:
				out.state = "active"
		"grapple":
			if player != null and is_instance_valid(player) and player.powers.pulling:
				out.state = "active"
		"stomp":
			if player != null and is_instance_valid(player) and player.powers.diving:
				out.state = "active"
	return out

func result() -> Dictionary:
	return {"ability": ability, "tool": tool, "pickup": pickup, "uses": uses.duplicate(), "tricks": tricks.paid.size(), "trick_points": tricks.points}

# --- Input and the tick -----------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	for action: String in ACTIONS:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			_wanted[ACTIONS[action]] = true

func _physics_process(dt: float) -> void:
	if not _running():
		_wanted.clear()
		if effects.has("slow_motion") and game != null and int(game.get("state")) >= 2:
			_end_effect("slow_motion", true)       # dead or finished: the world gets its clock back
		return
	_tick_timers(dt)
	if game != null and game.get("road") != null:
		tricks.ahead = (game.get("road") as Road).path.forward(float(game.get("player_s")))
	tricks.watch(dt)
	if player.alive and player.controls_enabled:
		for slot: String in _wanted:
			press(slot)
	_wanted.clear()

func _running() -> bool:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return false
	if game == null:
		return true
	return int(game.get("state")) == 1 and not bool(game.get("paused"))       # Game.State.RUNNING

func _tick_timers(dt: float) -> void:
	for slot: String in cooldown:
		if float(cooldown[slot]) > 0.0:
			cooldown[slot] = float(cooldown[slot]) - dt
			if float(cooldown[slot]) <= SPENT:
				cooldown[slot] = 0.0
				became_ready.emit(slot, ability if slot == "ability" else tool)
				sound.emit("ready." + slot)
	if tool == "pulse_launcher" and charges < _max_charges():
		recharge -= dt
		if recharge <= SPENT:
			charges += 1
			recharge = float(AbilityData.TOOLS.pulse_launcher.recharge) if charges < _max_charges() else 0.0
			became_ready.emit("tool", tool)
			sound.emit("ready.tool")
	for id: String in effects.keys():
		effects[id] = float(effects[id]) - dt
		if float(effects[id]) <= SPENT:
			_end_effect(id)

## Press a slot: "ability", "tool", "fire" (the left mouse button: only the
## Pulse Launcher answers it) or "pickup". True when something was used.
func press(slot: String) -> bool:
	if player == null or not is_instance_valid(player) or not player.alive:
		return false
	match slot:
		"ability":
			return _fire_power()
		"tool":
			return _use_tool(false)
		"fire":
			return _use_tool(true)
		"pickup":
			return _use_pickup()
	return false

# --- Powers -----------------------------------------------------------------------

func _fire_power() -> bool:
	var id := ability
	if id == "":
		return false
	if float(cooldown.ability) > 0.0:
		return _refuse("ability", id, "cooling")
	var d := AbilityData.tuned(id)
	match id:
		"air_dash":
			player.powers.push(view() * float(d.speed), float(d.kick))
		"spring_heels":
			player.powers.launch(float(d.up))
		"jet_burst":
			player.powers.lift(float(d.lift_speed), float(d.thrust), float(d.seconds))
		"grapple":
			if not _grapple(d):
				return _refuse("ability", id, "no anchor")
	cooldown.ability = float(d.cooldown)
	tricks.power_fired(id)
	_note_use("ability", id, "power." + id)
	return true

## The hook flies along the view. It holds on a vehicle, a wreck, cargo or a
## safe or solid prop within range; the road is not an anchor.
func _grapple(d: Dictionary) -> bool:
	var from := eye()
	var q := PhysicsRayQueryParameters3D.create(from, from + view() * float(d.range), HOOK_MASK)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit.collider is Node3D:
		return false
	var body := hit.collider as Node3D
	if (body as CollisionObject3D).collision_layer & Layers.DEADLY:
		return false
	var point := hook_point(body, hit.position, hit.normal, d)
	player.powers.pull(body, point, float(d.far_speed), float(d.near_speed), float(d.ease), float(d.accel), float(d.arrive), float(d.seconds))
	return true

## Where the line reels to, in the body's frame: above the walkable top
## nearest the hook when the body has tops (a vehicle, a prop that lists
## them), above the hook itself on any other top, and just off a face.
static func hook_point(body: Node3D, at: Vector3, normal: Vector3, d: Dictionary) -> Vector3:
	var inverse := body.global_transform.affine_inverse()
	var local := inverse * at
	var tops: Array = []
	if body is Vehicle:
		tops = (body as Vehicle).tops()
	elif body.has_meta("tops"):
		tops = body.get_meta("tops")
	var best := Vector3.INF
	var inset := float(d.inset)
	for t: Dictionary in tops:
		var x0 := float(t.x0)
		var x1 := float(t.x1)
		var z0 := float(t.z0)
		var z1 := float(t.z1)
		var x := (x0 + x1) * 0.5 if x1 - x0 < 2.0 * inset else clampf(local.x, x0 + inset, x1 - inset)
		var z := (z0 + z1) * 0.5 if z1 - z0 < 2.0 * inset else clampf(local.z, z0 + inset, z1 - inset)
		var y := lerpf(float(t.y0), float(t.y1), (z - z0) / maxf(z1 - z0, 0.001))
		var p := Vector3(x, y, z)
		if best == Vector3.INF or p.distance_squared_to(local) < best.distance_squared_to(local):
			best = p
	if best != Vector3.INF:
		return best + Vector3.UP * float(d.above)
	if normal.y >= Player.WALKABLE_NORMAL_Y:
		return inverse * (at + Vector3.UP * float(d.above))
	return inverse * (at + normal * (Player.RADIUS + 0.2))

# --- Tools ------------------------------------------------------------------------

func _use_tool(from_fire: bool) -> bool:
	var id := tool
	if id == "" or (from_fire and id != "pulse_launcher"):
		return false
	var d := AbilityData.tuned(id)
	if id == "pulse_launcher":
		if charges <= 0:
			return _refuse("tool", id, "empty")
		if charges == _max_charges():
			recharge = float(d.recharge)
		charges -= 1
		_pulse(d)
		_note_use("tool", id, "tool." + id)
		return true
	if id == "airbag":
		return _refuse("tool", id, "passive")
	if float(cooldown.tool) > 0.0:
		return _refuse("tool", id, "cooling")
	match id:
		"slow_motion":
			_start_effect(id, float(d.seconds))
		"stomp":
			if not player.powers.dive(player, float(d.dive), float(d.bounce)):
				return _refuse("tool", id, "on a surface")
		"truck_call":
			if not _call_truck(d):
				return _refuse("tool", id, "no room")
	cooldown.tool = float(d.cooldown)
	_note_use("tool", id, "tool." + id)
	return true

## One Pulse shot: straight along the view, at once.
func _pulse(d: Dictionary) -> void:
	var from := eye()
	var direction := view()
	var to := from + direction * float(d.range)
	var q := PhysicsRayQueryParameters3D.create(from, to, PULSE_MASK)
	q.collide_with_areas = true
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	pulse_fired.emit(from, hit.position if not hit.is_empty() else to)
	if hit.is_empty():
		return
	var target: Object = hit.collider
	var told := false
	if target.has_method("pulse_hit"):
		target.call("pulse_hit", hit.position, direction)          # a switch, a drone, a fuel tanker
		told = true
	elif target is RigidBody3D and (target as RigidBody3D).mass <= float(d.max_mass):
		var body := target as RigidBody3D
		body.sleeping = false
		body.apply_impulse(direction * float(d.impulse), (hit.position as Vector3) - body.global_position)   # loose cargo
		told = true
	pulse_hit.emit(target, hit.position)
	sound.emit("tool.pulse_launcher.hit")
	if told:
		tricks.pulse_hit(target)

## Truck Call: a van appears above the road ahead, in the lane the runner is
## over (a neighbouring one when that is taken), already moving at the speed of
## the runner's ride, and drops onto its wheels. False when no lane has room.
func _call_truck(d: Dictionary) -> bool:
	if game == null or not game.get("road") is Road or not game.get("traffic") is Traffic:
		return false
	var road := game.get("road") as Road
	var traffic := game.get("traffic") as Traffic
	var here := float(game.get("player_s"))
	var s := here + float(d.ahead)
	var hull := Hull.of(String(d.kind))
	var half := maxf(-hull.aabb.position.z, hull.aabb.end.z)
	var ride := player.ground_velocity if player.on_ground else player.air_frame
	var speed := clampf(ride.dot(road.path.forward(here)), float(d.min_speed), float(d.max_speed))
	var mine := road.lane_at(road.side_at(player.global_position, here))
	for lane: int in [mine, mine - 1, mine + 1]:
		if lane < 0 or lane >= road.lanes:
			continue
		var at := INF
		for shift: float in d.shift:
			var middle := s + float(shift)
			if road.has_surface(middle - half) and road.has_surface(middle + half) and _lane_free(traffic, road.lane_offset(lane), middle, half + float(d.clear)):
				at = middle
				break
		if at == INF:
			continue
		var v := traffic.spawn(String(d.kind), lane, at, speed)
		# The spawn: placed above the road, to fall onto it.
		v.global_transform = v.global_transform.translated(v.global_transform.basis.y * float(d.drop))
		v.reset_physics_interpolation()
		v.set_meta("called", true)
		van_called.emit(v)
		return true
	return false

static func _lane_free(traffic: Traffic, side: float, s: float, room: float) -> bool:
	for o in traffic.vehicles:
		if is_instance_valid(o) and absf(o.side - side) < Traffic.LANE_TOLERANCE + 1.0 and absf(o.s - s) < o.half_length + room:
			return false
	return true

func _on_stomped(surface: Object, _fall_speed: float) -> void:
	var d: Dictionary = AbilityData.TOOLS.stomp
	var bounced: Array = []
	var at := player.global_position
	for group: String in ["vehicles", "cargo"]:
		for n: Node in get_tree().get_nodes_in_group(group):
			var body := n as RigidBody3D
			if body == null or not body.is_inside_tree():
				continue
			var reach := (body as Vehicle).half_length if body is Vehicle else 1.0
			if body.global_position.distance_to(at) > float(d.radius) + reach:
				continue
			body.sleeping = false
			body.apply_central_impulse(Vector3.UP * body.mass * float(d.vehicle_bounce))
			bounced.append(body)
	stomp_landed.emit(surface, bounced)
	sound.emit("tool.stomp.land")
	tricks.stomped(surface)

func _on_landed(_fall_speed: float, surface: Object) -> void:
	tricks.landed(surface)

# --- Pickups and timed effects ------------------------------------------------------

## Put a pickup in the slot. False when the slot is full or the kind unknown.
func give_pickup(kind: String) -> bool:
	if pickup != "" or not AbilityData.PICKUPS.has(kind):
		return false
	pickup = kind
	pickup_taken.emit(kind)
	sound.emit("pickup.take." + kind)
	return true

func _use_pickup() -> bool:
	var kind := pickup
	if kind == "":
		return _refuse("pickup", "", "empty")
	var d := AbilityData.tuned(kind)
	if kind == "nitro":
		player.powers.push(view() * float(d.speed), float(d.kick))
	else:
		_start_effect(kind, float(d.seconds))
	pickup = ""
	_note_use("pickup", kind, "pickup.use." + kind)
	return true

func _start_effect(id: String, seconds: float) -> void:
	effects[id] = seconds
	match id:
		"slow_motion":
			_set_time_scale(float(AbilityData.TOOLS.slow_motion.scale))
		"freeze":
			_freeze(true)
	effect_started.emit(id, seconds)

func _end_effect(id: String, quiet := false) -> void:
	if not effects.has(id):
		return
	effects.erase(id)
	match id:
		"slow_motion":
			_set_time_scale(1.0)
		"freeze":
			_freeze(false)
	effect_ended.emit(id)
	if not quiet:
		sound.emit("effect.end." + id)

func _clear_effects() -> void:
	for id: String in effects.keys():
		_end_effect(id, true)
	_set_time_scale(1.0)

func _freeze(on: bool) -> void:
	hazards_frozen = on
	if is_inside_tree():
		for n: Node in get_tree().get_nodes_in_group("hazards"):
			if n.has_method("set_frozen"):
				n.call("set_frozen", on)

## Slow Motion slows the whole world's clock. The engine then takes fewer
## physics ticks a real second (54 for 45 %), each still 1/120 of a game
## second: every tick-counted and game-time number stays what it is, and the
## run's timer slows with the world.
func _set_time_scale(scale: float) -> void:
	if not world_paused:
		scale *= world_pace
	if not is_equal_approx(Engine.time_scale, scale):
		Engine.time_scale = scale
		Engine.physics_ticks_per_second = maxi(roundi(float(_tick_rate) * scale), 1)

func _guard_deadly(_reason: String) -> bool:
	if effects.has("shield"):
		_end_effect("shield", true)
		blocked.emit("shield", "deadly")
		sound.emit("blocked.shield")
		return true
	if tool == "airbag" and float(cooldown.tool) <= 0.0:
		cooldown.tool = float(AbilityData.TOOLS.airbag.cooldown)
		blocked.emit("airbag", "deadly")
		_note_use("tool", "airbag", "blocked.airbag")
		return true
	return false

func _guard_throw(_by: Object) -> bool:
	if not effects.has("shield"):
		return false
	_end_effect("shield", true)
	blocked.emit("shield", "throw")
	sound.emit("blocked.shield")
	return true

# --- Helpers ------------------------------------------------------------------------

func _max_charges() -> int:
	return int(AbilityData.TOOLS.pulse_launcher.charges) if tool == "pulse_launcher" else 0

func _note_use(slot: String, id: String, event: String) -> void:
	uses[id] = int(uses.get(id, 0)) + 1
	used.emit(slot, id)
	sound.emit(event)

func _refuse(slot: String, id: String, why: String) -> bool:
	refused.emit(slot, id, why)
	sound.emit("refused")
	return false

## Where the view points, including pitch.
func view() -> Vector3:
	return Basis.from_euler(Vector3(player.pitch, player.yaw, 0.0), EULER_ORDER_YXZ) * Vector3.FORWARD

func eye() -> Vector3:
	return player.global_position + Vector3.UP * player.eye_height()
