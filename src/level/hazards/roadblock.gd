## Roadblock: a wall across its lanes with its face at `at`, `height` tall and
## `depth` along the road (0.8 m unless the level says otherwise). From 2 m
## deep it is a stack of freight containers lying across the road, a top wide
## enough to stand and run on. It is solid for vehicles: a vehicle that drives into it is
## wrecked by the impact (Vehicle's own rule), and the plan wrecks the ones it
## moves on rails. The wall's top is safe to stand on, and the wrecks piled
## against it are a ramp, so the wall never kills the runner by itself.
##
## Beacons on its top and a 3 m light column at each end flash whenever the
## runner is within `sight` metres.
## A runner who clears it closely in the air earns a near miss.
extends Hazard

const THICK := 0.8
## From this depth the wall is built of containers (6.1 m long, 2.6 m tall, 2.45 m deep each).
const STACK_FROM := 2.0
const CONTAINER := Vector3(6.105, 2.602, 2.447)

var height := 2.4
var thick := THICK
var wall: StaticBody3D
var _span := Vector2.ZERO

func _build() -> void:
	height = float(params.height)
	thick = float(params.get("depth", THICK))
	_span = lane_span()
	var width := _span.y - _span.x
	var mid := (_span.x + _span.y) * 0.5
	wall = solid(self, Vector3(width, height, thick), Vector3(mid, height * 0.5, -thick * 0.5), Layers.STATIC_SAFE, "Wall")
	var art := model("hz_container") if thick >= STACK_FROM else model("hz_roadblock")
	if art != null and thick >= STACK_FROM:
		# Containers lying across the road, stacked to the wall's height and fitted to its box.
		(wall.get_node("Look") as Node3D).visible = false
		var rows := maxi(roundi(height / CONTAINER.y), 1)
		var per_row := maxi(ceili(width / CONTAINER.x - 0.05), 1)
		var size := Vector3(width / float(per_row), height / float(rows), thick)
		for r in rows:
			for c in per_row:
				var seg := model("hz_container")
				seg.scale = Vector3(size.x / CONTAINER.x, size.y / CONTAINER.y, size.z / CONTAINER.z)
				seg.position = Vector3(_span.x + size.x * (float(c) + 0.5), size.y * float(r), -thick * 0.5)
				add_child(seg)
		art.free()
	elif art != null:
		# One 3.6 m, 3.2 m tall segment per lane, stretched to the wall's height.
		(wall.get_node("Look") as Node3D).visible = false
		for l: Variant in data.lanes:
			var seg := model("hz_roadblock")
			seg.position = Vector3(run.def.lane_offset(float(l)), 0.0, -thick * 0.5)
			seg.scale = Vector3(1.0, height / 3.2, 1.0)
			add_child(seg)
		art.free()
	# Beacons along the top, and a light column at each end.
	for l: Variant in data.lanes:
		# (On a wall deep enough to run on, the beacons stand at its front edge, out of the way.)
		lamp(self, Vector3(run.def.lane_offset(float(l)), height + 0.5, -thick * 0.5) if thick < STACK_FROM
			else Vector3(run.def.lane_offset(float(l)) + LevelCatalog.LANE_WIDTH * 0.5, height + 0.15, -0.15), 0.9 if thick < STACK_FROM else 0.3)
	for x in [_span.x + 0.2, _span.y - 0.2]:
		light_bar(self, Vector3(x, height + 1.5, -thick * 0.5), Vector3(0.35, 3.0, 0.35))
		lamp(self, Vector3(x, height * 0.5, 0.15), 0.4, LAMP_RED)
	glow(self, Vector3(mid, height + 1.0, 1.0))

func _warning(_player: Player) -> bool:
	var ahead := ahead_of_runner()
	return ahead >= -thick and ahead <= float(params.sight)

func volumes() -> Array:
	var mid := (_span.x + _span.y) * 0.5
	var width := _span.y - _span.x
	return [{"xform": global_transform, "effect": "block", "key": "wall",
		"box": AABB(Vector3(mid - width * 0.5, 0.0, -thick), Vector3(width, height, thick))}]

## Where a runner can stand on it, in road coordinates: {a0, a1 (along the
## road), b0, b1 (right of the driving line), y (height above the road)}.
func top() -> Dictionary:
	return {"a0": float(data.at), "a1": float(data.at) + thick, "b0": _span.x, "b1": _span.y, "y": height}
