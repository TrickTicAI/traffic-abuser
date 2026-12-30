## The pickups of one course, and the rules of taking them. (Coins are the
## level system's: LevelCoins in the world, LevelScore holding them, Progress
## paying for them. A fixture track has no coins.)
##
## Taking: the runner's capsule reaches into a pickup's `pickup` volume. It
## goes into the ability system's one slot; while the slot is full it stays
## where it is.
##
## Restarting (the design's "a restart is one defined transaction"):
##   - Reaching a checkpoint banks what is held (checkpoint()).
##   - A checkpoint restart (restart(false)) puts what is held back to the
##     bank: the banked pickups stay taken, the ones taken after the
##     checkpoint are back in the world. The slot itself is the ability
##     system's.
##   - A level restart (restart(true)) starts over with nothing held.
##
## A course adds its pickups once (add_pickup, or add_from for the plain list
## of src/tracks.gd) and calls tick() on every running physics tick.
class_name Collectibles
extends Node3D

signal pickup_taken(id: String, kind: String)

var pickups := {}                  # id -> Collectible
## Always empty: coins are the level system's. Kept for readers that still
## look here (the HUD's coin counter shows nothing while it is empty).
var coins := {}
var held: Array[String] = []
var pickups_held: Array[String] = []      # pickup ids taken in this attempt
var pickups_banked: Array[String] = []

func _init() -> void:
	name = "Collectibles"

func add_pickup(id: String, kind: String, at: Vector3, anchor := Callable()) -> Collectible:
	return _add(pickups, id, kind, at, anchor)

## The list a track writes (src/tracks.gd):
##   "pickups": [{"id": "p1", "kind": "nitro", "s": 300.0, "side": 1.8, "height": 4.5}]
## `side` is metres right of the road's centre line, `height` above the road.
func add_from(data: Dictionary, road: Road) -> void:
	for p: Dictionary in data.get("pickups", []):
		add_pickup(String(p.id), String(p.kind), _on_road(road, p))

static func _on_road(road: Road, spec: Dictionary) -> Vector3:
	var f := road.frame(float(spec.s), float(spec.get("side", 0.0)))
	return f.origin + f.basis.y * float(spec.height)

func _add(into: Dictionary, id: String, kind: String, at: Vector3, anchor: Callable) -> Collectible:
	assert(not into.has(id), "two collectibles with the id " + id)
	var c := Collectible.create(id, kind)
	c.home = at
	c.anchor = anchor
	add_child(c)
	into[id] = c
	_settle(c)
	return c

# --- The attempt ----------------------------------------------------------------

## The runner reached a checkpoint: what is held is banked.
func checkpoint() -> void:
	pickups_banked = pickups_held.duplicate()

## A restart: of the whole level (`fresh`), or from the last checkpoint.
func restart(fresh: bool) -> void:
	if fresh:
		pickups_banked.clear()
	pickups_held = pickups_banked.duplicate()
	for id: String in pickups:
		_settle(pickups[id], not pickups_held.has(id))

## One running physics tick: the runner takes what the capsule reaches.
## `abilities` may be null (no slot: pickups stay).
func tick(player: Player, abilities: Abilities, _dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var feet := player.global_position
	var height := player.capsule_height()
	var middle := feet + Vector3.UP * height * 0.5
	for id: String in pickups:
		var c := pickups[id] as Collectible
		if pickups_held.has(id):
			continue
		_follow(c)
		if not c.present or not player.alive or c.global_position.distance_squared_to(middle) >= 9.0 or not c.touches(feet, height):
			continue
		if abilities != null and abilities.give_pickup(c.kind):
			pickups_held.append(id)
			c.set_present(false)
			pickup_taken.emit(id, c.kind)

func result() -> Dictionary:
	return {"pickups": pickups_held.size(), "pickups_in_course": pickups.size()}

# --- Internals ---------------------------------------------------------------------

## Put a collectible back where it belongs, taken or not.
func _settle(c: Collectible, there := true) -> void:
	c.drawn = false
	var at := c.place()
	c.set_present(there and at.is_finite())
	if at.is_finite():
		_put(c, at)

## A collectible is a marker in the world, not a physical body: it is simply put where it belongs.
static func _put(c: Collectible, at: Vector3) -> void:
	if c.is_inside_tree():
		c.global_position = at
		c.reset_physics_interpolation()
	else:
		c.position = at

## A collectible with an anchor follows it.
func _follow(c: Collectible) -> void:
	if c.drawn or not c.anchor.is_valid():
		return
	var at := c.place()
	if at.is_finite() != c.present:
		c.set_present(at.is_finite())
		if c.present:
			_put(c, at)
			return
	if c.present:
		c.global_position = at
