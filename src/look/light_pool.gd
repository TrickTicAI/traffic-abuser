## The few real lights of a level's look, under a hard cap.
##
## Every lamp post glows (its lens, a halo, a pool and a streak on the road)
## without a light. Only the lamps nearest the camera get a real spotlight,
## and the vehicles nearest it a headlight, from a fixed pool of lights made
## once.
##
## The cap counts every positional light in the game, the level's own too (a
## hazard's warning glow, a doomed truck's flasher, a beacon). Those come
## first, since they are warnings: the nearest of them light the scene, and a
## further one keeps flashing its lamp but lights nothing (its cull mask is
## emptied; nothing else of it is touched). What they leave goes to the
## headlights and the lamps. So at no frame are more than `cap` lights lit.
class_name LightPool
extends Node3D

const FADE := 4.0                   # 1/s: a light comes up and goes down this fast
const LEVEL_REACH := 170.0           # a light of the level further than this from the camera lights nothing
const LEVEL_SHARE_LEFT := 1         # the level's own lights leave at least this many for the look
const HEADLIGHT_REACH := 55.0       # a vehicle this close to the camera may get a headlight

var cap := 8
var headlights := 2
var lamp_spec := {}
var head_spec := {}
var lamps: Array[Dictionary] = []   # {at, colour, ground, ...} from the dressing
var others := 0                     # the level's own lights that light the scene now
var peak := 0                       # the most lights that ever lit the scene at once, the level's own included

var _lights: Array[SpotLight3D] = []
var _target: Array = []             # per light: a lamp's index, a Vehicle, or null
var _level: Array[float] = []
var _level_lights: Array[Light3D] = []
var _lit: Array[Light3D] = []
var _root: Node

## `p_cap` lights in all; `p_headlights` of them at most on vehicles. A world
## with no lamps of its own (the plain look) makes no lights here.
func setup(p_cap: int, p_headlights: int, world: Dictionary) -> void:
	cap = p_cap
	lamp_spec = world.get("lamp", {})
	head_spec = world.get("headlight", {})
	headlights = mini(p_headlights, p_cap) if not head_spec.is_empty() else 0
	for l in _lights:
		l.free()
	_lights.clear()
	_target.clear()
	_level.clear()
	peak = 0
	if lamp_spec.is_empty() and head_spec.is_empty():
		return
	for i in cap:
		var l := SpotLight3D.new()
		l.name = "Light%d" % i
		l.visible = false
		l.shadow_enabled = false
		l.spot_attenuation = 0.7
		add_child(l)
		_lights.append(l)
		_target.append(null)
		_level.append(0.0)

## How many of the pool's lights are on.
func on() -> int:
	var n := 0
	for l in _lights:
		if l.visible:
			n += 1
	return n

## Take charge of the positional lights under `root` (the game): those there
## now and every one added later, from the moment it is added.
func govern(root: Node) -> void:
	_root = root
	for n in root.find_children("*", "Light3D", true, false):
		_adopt(n)
	if not get_tree().node_added.is_connected(_adopt):
		get_tree().node_added.connect(_adopt)

func _adopt(n: Node) -> void:
	var l := n as Light3D
	if l == null or l is DirectionalLight3D or l.get_parent() == self or _root == null or not _root.is_ancestor_of(l) or _level_lights.has(l):
		return
	l.set_meta("look_mask", l.light_cull_mask)
	l.light_cull_mask = 0
	_level_lights.append(l)

## Every positional light in the tree that lights the scene now (the cap is on this number).
static func lit(root: Node) -> int:
	var n := 0
	for node in root.find_children("*", "Light3D", true, false):
		var l := node as Light3D
		if not (l is DirectionalLight3D) and l.is_visible_in_tree() and l.light_cull_mask != 0:
			n += 1
	return n

func _level_share(eye: Vector3) -> void:
	var near: Array = []
	for i in range(_level_lights.size() - 1, -1, -1):
		var l := _level_lights[i]
		if not is_instance_valid(l):
			_level_lights.remove_at(i)
			continue
		if l.is_inside_tree() and l.is_visible_in_tree():
			var d := (l.global_position - eye).length()
			if d < LEVEL_REACH:
				near.append([d, l])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	others = mini(near.size(), maxi(cap - LEVEL_SHARE_LEFT, 0))
	# Updating a light's mask invalidates its draw state. Only touch it
	# when it enters or leaves the active set.
	var chosen: Array[Light3D] = []
	for i in others:
		chosen.append(near[i][1])
	for l in _lit:
		if is_instance_valid(l) and not chosen.has(l):
			l.light_cull_mask = 0
	for l in chosen:
		if not _lit.has(l):
			l.light_cull_mask = int(l.get_meta("look_mask", 0xFFFFF))
	_lit = chosen

## Choose and place the lights for this frame; `vehicles` are the ones that may carry a headlight.
func update(eye: Vector3, forward: Vector3, vehicles: Array, dt: float) -> void:
	_level_share(eye)
	if cap <= 0:
		return
	var room := maxi(cap - others, 0)
	# Headlights: the vehicles nearest the camera.
	var wanted: Array = []
	var cars: Array = []
	for v: Variant in vehicles:
		if is_instance_valid(v) and (v as Node3D).is_inside_tree():
			var d := ((v as Node3D).global_position - eye).length()
			if d < HEADLIGHT_REACH and not bool((v as Node).get("is_wreck")):
				cars.append([d, v])
	cars.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in mini(mini(headlights, room), cars.size()):
		wanted.append(cars[i][1])
	# Lamps: the nearest, those ahead before those behind.
	# Select just the few nearest lamps that can still fit in the pool.
	# Retain the forward preference and the original placement order on ties.
	var slots := room - wanted.size()
	if slots > 0:
		var scores := PackedFloat64Array()
		var indices := PackedInt32Array()
		for i in lamps.size():
			var to: Vector3 = (lamps[i].at as Vector3) - eye
			if to.length_squared() > 220.0 * 220.0:
				continue
			var ahead := to.dot(forward)
			var score := to.length() - ahead * (0.35 if ahead > 0.0 else 2.0)
			var pos := scores.bsearch(score, false)
			if pos >= slots:
				continue
			if scores.size() == slots:
				scores.resize(slots - 1)
				indices.resize(slots - 1)
			scores.insert(pos, score)
			indices.insert(pos, i)
		for i in indices:
			wanted.append(i)
	# A light keeps its target while it is wanted. One whose target is not fades out and is then
	# free, but only while there is room: the cap is never passed, even for a fade.
	var left := room
	var fading: Array[int] = []
	for i in _lights.size():
		var t: Variant = _target[i]
		if t == null:
			continue
		var alive := typeof(t) == TYPE_INT or is_instance_valid(t)
		if alive and wanted.has(t) and left > 0:
			wanted.erase(t)
			left -= 1
			_level[i] = minf(_level[i] + dt * FADE, 1.0)
		elif alive:
			fading.append(i)
		else:
			_target[i] = null
	for i in fading:
		_level[i] = maxf(_level[i] - dt * FADE, 0.0)
		if _level[i] <= 0.0 or left <= 0:
			_target[i] = null
		else:
			left -= 1
	for i in _lights.size():
		if _target[i] == null and not wanted.is_empty() and left > 0:
			_target[i] = wanted.pop_front()
			_level[i] = 0.0
			left -= 1
		_place(i)
	peak = maxi(peak, on() + others)

func _place(i: int) -> void:
	var l := _lights[i]
	var t: Variant = _target[i]
	if t == null or (typeof(t) != TYPE_INT and not is_instance_valid(t)):
		l.visible = false
		_target[i] = null
		return
	l.visible = true
	if typeof(t) == TYPE_INT:
		var lamp: Dictionary = lamps[int(t)]
		l.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), lamp.at)
		l.light_color = lamp_spec.get("colour", lamp.get("colour", Color.WHITE))
		l.light_energy = float(lamp_spec.get("energy", 5.0)) * _level[i]
		l.spot_range = float(lamp_spec.get("range", 30.0))
		l.spot_angle = float(lamp_spec.get("angle", 66.0))
	else:
		var v := t as Node3D
		var half := float(v.get("half_length")) if v.get("half_length") != null else 3.5
		l.global_transform = v.global_transform * Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(0.0, 1.2, -half - 0.3))
		l.light_color = head_spec.get("colour", Color.WHITE)
		l.light_energy = float(head_spec.get("energy", 6.0)) * _level[i]
		l.spot_range = float(head_spec.get("range", 45.0))
		l.spot_angle = float(head_spec.get("angle", 30.0))
