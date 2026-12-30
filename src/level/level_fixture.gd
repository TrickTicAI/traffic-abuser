## A fixed structure of a level that is a place to stand: a toll canopy, a
## gate roof. The plan carries it as a vehicle that never moves (a kind the
## catalog marks `fixture`), and so does the game: this is a Vehicle that is
## frozen in place, so everything that asks "what am I standing on, where can
## I stand on it, how fast is it moving" (the player, the game's restart, the
## bot, the score's hops) gets the answer it gets for a parked truck.
##
## Its solid part is one slab per top, from the kind's `under` height up to
## the top. The roof is safe. A striped valance hangs from the slab's edges
## down to the kind's `skirt` height; it and everything behind it under the
## slab throw whoever is carried in on a roof (the shared rule for solid
## beams), so a rider whose head is above the skirt does not pass under.
## Valance, posts and looks are drawn, not solid: traffic drives through
## underneath untouched.
class_name LevelFixture
extends Vehicle

const THROW_BACK := 6.0
const THROW_UP := 2.0
const ROOF := Color(0.3, 0.32, 0.36)
const EDGE := Color(1.0, 0.82, 0.3)

var plan_id := ""
var spec: Dictionary = {}
var _struck_at := -INF

## `v` is the plan's vehicle entry for it (id, kind, s, side).
static func make(v: Dictionary, p_road: Road) -> LevelFixture:
	var f := LevelFixture.new()
	f.plan_id = String(v.id)
	f.name = "Fixture_" + String(v.id).get_slice("#", 0)
	f.kind = String(v.kind)
	f.spec = LevelCatalog.VEHICLES[f.kind]
	f.road = p_road
	f.s = float(v.s)
	f.side = float(v.side)
	f.lane_offset = f.side
	f.lane_target = f.side
	f.cruise_speed = 0.0
	f.speed = 0.0
	f.half_length = float(f.spec.length) * 0.5
	f.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	f.freeze = true
	f.collision_layer = Layers.STATIC_SAFE
	f.collision_mask = 0
	f.hull = Hull.new()
	f.hull.kind = f.kind
	var under := float(f.spec.get("under", 0.0))
	for top: Array in f.spec.tops:
		var length := float(top[1]) - float(top[0])
		var mid := -(float(top[0]) + float(top[1])) * 0.5
		f.hull.shapes.append(Hull._make_shape({"name": "slab", "type": "box", "center": [0.0, (under + float(top[2])) * 0.5, mid],
			"size": [float(top[3]), float(top[2]) - under, length]}))
		f.hull.tops.append({"name": "roof", "x0": -float(top[3]) * 0.5, "x1": float(top[3]) * 0.5, "z0": -float(top[1]), "z1": -float(top[0]),
			"y0": float(top[2]), "y1": float(top[2])})
	f.hull.aabb = AABB(Vector3(-float(f.spec.width) * 0.5, under, -f.half_length), Vector3(float(f.spec.width), float(f.spec.top) - under, float(f.spec.length)))
	f.hull.attach(f)
	f.set_meta("plan_id", f.plan_id)
	f.set_meta("plan_kind", f.kind)
	f.set_meta("fixture", true)
	f.transform = p_road.frame(f.s, f.side)
	if not bool(f.spec.get("unseen", false)):
		f._look()               # an unseen one stands in for something that draws itself (a truck across the road)
	return f

## A frozen body has no driver and no wheels.
func _integrate_forces(_state: PhysicsDirectBodyState3D) -> void:
	pass

func velocity_at(_world: Vector3) -> Vector3:
	return Vector3.ZERO

## The volume that throws: the footprint of the slab, from the skirt up to its lower edge.
func throw_box() -> AABB:
	var under := float(spec.get("under", 0.0))
	var skirt := float(spec.get("skirt", under))
	return AABB(Vector3(-float(spec.width) * 0.5, skirt, -half_length), Vector3(float(spec.width), maxf(under - skirt, 0.05), float(spec.length)))

## One physics tick: a runner carried into the slab's lower edge is thrown
## back off the roof they stand on. Returns true on the tick it throws.
func advance(player: Player, clock: float) -> bool:
	if player == null or not is_instance_valid(player) or not player.alive or clock - _struck_at < 0.5:
		return false
	# Only a rider: someone in the air who meets the slab's face is stopped by it and falls.
	if not player.on_ground or not (player.ground is Vehicle) or player.ground == self:
		return false
	if Hazard.capsule_distance(player, global_transform, throw_box()) > Hazard.TOUCH:
		return false
	_struck_at = clock
	var back := global_transform.basis.z
	player.throw(back * (maxf(-player.linear_velocity.dot(back), 0.0) + THROW_BACK) + Vector3.UP * THROW_UP, self)
	return true

func reset() -> void:
	_struck_at = -INF

## Grey-box look: the roof slab with a lit edge all round, and posts outside the lanes.
func _look() -> void:
	var under := float(spec.get("under", 0.0))
	var top := float(spec.top)
	var w := float(spec.width)
	var l := float(spec.length)
	Hazard.box(self, Vector3(w, top - under, l), Vector3(0.0, (under + top) * 0.5, 0.0), Hazard.flat_material(ROOF))
	var lit := Hazard.flat_material(EDGE, 2.5)
	for z: float in [-l * 0.5, l * 0.5]:
		Hazard.box(self, Vector3(w + 0.1, top - under + 0.06, 0.12), Vector3(0.0, (under + top) * 0.5, z), lit)
	for x: float in [-w * 0.5, w * 0.5]:
		Hazard.box(self, Vector3(0.12, top - under + 0.06, l + 0.1), Vector3(x, (under + top) * 0.5, 0.0), lit)
		if under <= 0.0:
			continue          # below the road (a ledge): it stands on the gorge wall, no posts
		for z: float in [-l * 0.5 + 0.6, l * 0.5 - 0.6]:
			Hazard.box(self, Vector3(0.5, under, 0.5), Vector3(x + signf(x) * 0.25, under * 0.5, z), Hazard.flat_material(Hazard.GREY))
	# The art, when its file exists (`model` in the catalog, by path); the slab stays as the solid part.
	if spec.has("model"):
		var art := Hazard.model(String(spec.model))
		if art != null:
			art.name = "Art"
			# A ledge's art has its origin at the upstream edge's middle, its deck along -z at y = 0.
			art.position = Vector3(0.0, top, l * 0.5)
			add_child(art)
	# The valance on the two faces traffic passes through.
	var skirt := float(spec.get("skirt", under))
	if skirt < under:
		for z: float in [-l * 0.5 + 0.1, l * 0.5 - 0.1]:
			Hazard.box(self, Vector3(w, under - skirt, 0.2), Vector3(0.0, (under + skirt) * 0.5, z), Hazard.stripe_material())
	# Lane lines on the roof, so the lane below reads from on top.
	var lanes := roundi(w / LevelCatalog.LANE_WIDTH - 0.6)
	for i in range(1, lanes):
		var x := (float(i) - float(lanes) * 0.5) * LevelCatalog.LANE_WIDTH
		Hazard.box(self, Vector3(0.12, 0.02, l - 0.4), Vector3(x, top + 0.011, 0.0), Hazard.flat_material(Color(0.85, 0.85, 0.8)))
