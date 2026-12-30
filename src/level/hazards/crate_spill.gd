## Crate spill: `count` loose crates lying over `length` metres around `at`
## on its lanes. Each is a rigid body on the wrecks layer: safe to stand on
## and hop across, light enough that a van ploughs through without being
## wrecked, heavy enough that a crate pushes a runner it hits. The physics
## does the pushing; a crate that throws the runner (the player's own rule: it
## hit them at 4 m/s or more) is reported as a throw, and one flying that fast
## that passes within a metre as a near miss. reset() puts every crate back
## where the level put it.
##
## The places come from the level's seed and the hazard's id, so they are the
## same in every run. A flashing amber lamp on each shoulder marks the spill.
extends Hazard

const SIZE := 1.3               # the crate model's cube (assets/models/crate.json)
const MASS := 80.0
const FLYING := 4.0             # m/s: a crate this fast is a danger to the runner

var crates: Array[RigidBody3D] = []
var _watched: Player = null
## Where each crate starts (local to this node).
var homes: Array[Transform3D] = []

func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d|%s" % [int(run.def.data.seed), id]).hash()
	var count := maxi(int(params.count), 0)
	var length := float(params.length)
	var lanes: Array = data.lanes
	var rows := maxi(ceili(float(count) / float(maxi(lanes.size(), 1))), 1)
	var pitch := length / float(rows)
	for i in count:
		var lane := float(lanes[i % lanes.size()])
		var row := i / lanes.size()
		var along := -length * 0.5 + pitch * (float(row) + 0.5) + rng.randf_range(-0.3, 0.3) * maxf(pitch - SIZE, 0.0)
		var side := run.def.lane_offset(lane) + rng.randf_range(-0.8, 0.8)
		var yaw := rng.randf_range(-0.6, 0.6)
		homes.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(side, SIZE * 0.5 + 0.001, -along)))
	for sx: float in [-1.0, 1.0]:
		var post := Vector3(sx * (run.side_edge(float(data.at), sx) + 0.8), 0.0, length * 0.5 + 6.0)
		box(self, Vector3(0.2, 2.2, 0.2), post + Vector3(0.0, 1.1, 0.0), stripe_material())
		lamp(self, post + Vector3(0.0, 2.5, 0.0), 0.5, LAMP_AMBER)
	glow(self, Vector3(0.0, 3.0, length * 0.5 + 6.0), LAMP_AMBER, 18.0)
	_spawn()

func _spawn() -> void:
	for i in homes.size():
		var c := RigidBody3D.new()
		c.name = "Crate%d" % i
		c.mass = MASS
		c.collision_layer = Layers.WRECKS
		c.collision_mask = Layers.VEHICLE_MASK
		c.add_to_group("cargo")
		c.add_to_group("hazard_loose")
		var pm := PhysicsMaterial.new()
		pm.friction = 0.6
		c.physics_material_override = pm
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		var shape := BoxShape3D.new()
		shape.size = Vector3.ONE * SIZE
		cs.shape = shape
		c.add_child(cs)
		var look := model("crate")
		if look != null:
			c.add_child(look)
		else:
			grey_box(c, Vector3.ONE * SIZE, Vector3.ZERO)
		c.transform = homes[i]
		add_child(c)
		# Asleep where the level put it until something touches it.
		c.sleeping = true
		c.reset_physics_interpolation()
		crates.append(c)

func _reset() -> void:
	for c in crates:
		if is_instance_valid(c):
			remove_child(c)
			c.free()
	crates.clear()
	_spawn()

func _warning(_player: Player) -> bool:
	var ahead := ahead_of_runner()
	return ahead >= -float(params.length) * 0.5 and ahead <= float(params.sight)

func advance(player: Player, dt: float) -> void:
	if player != _watched and player != null and is_instance_valid(player):
		_watched = player
		player.thrown.connect(_on_thrown)
	super(player, dt)

## The player says something threw it: one of our crates is a strike.
func _on_thrown(by: Object, _speed: float) -> void:
	if not by is RigidBody3D:
		return
	var i := crates.find(by as RigidBody3D)
	if i < 0 or _struck.has("crate%d" % i):
		return
	var key := "crate%d" % i
	_struck[key] = true
	_paid[key] = true
	if _near_key == key:
		_near_key = ""
	owner_hazards.struck.emit(id, "throw")

## Crates flying fast enough to push the runner hard: a close pass is a near miss.
func volumes() -> Array:
	var out: Array = []
	for i in crates.size():
		var c := crates[i]
		if not is_instance_valid(c) or c.linear_velocity.length() < FLYING:
			continue
		var half := Vector3.ONE * SIZE * 0.5
		out.append({"xform": c.global_transform, "box": AABB(-half, half * 2.0), "effect": "near", "key": "crate%d" % i})
	return out
