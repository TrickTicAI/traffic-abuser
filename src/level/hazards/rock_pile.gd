## Rock pile: a rockslide lying across its lanes, its face at `at` and
## `depth` metres along the road, `height` tall. Deadly sandstone to touch
## (level 2-7 Terraces closes the low road with one). Vehicles that reach it
## wreck (the plan's lane_block; a traffic_stop in front of it makes them
## queue instead). The look is the `w2_rock_pile_a` and `w2_rock_pile_b`
## models (by path, laid alternately over the deadly box), or a grey stand-in
## of the same footprint. Beacons flash on it whenever the runner is within
## `sight` metres.
extends Hazard

const ROCK := Color(0.6, 0.33, 0.22)

var height := 4.0
var depth := 30.0
var _span := Vector2.ZERO

func _build() -> void:
	height = float(params.height)
	depth = float(params.depth)
	_span = lane_span()
	if not run.def.upper_of(int(data.lanes[0])).is_empty() or int(data.lanes[0]) == 1:
		_span.x -= Road.SHOULDER
	if int(data.lanes[-1]) == run.def.lanes():
		_span.y += Road.SHOULDER
	var width := _span.y - _span.x
	var mid := (_span.x + _span.y) * 0.5
	var body := solid(self, Vector3(width, height, depth), Vector3(mid, height * 0.5, -depth * 0.5), Layers.DEADLY, "Pile")
	var look := body.get_node("Look") as Node3D
	var n := maxi(ceili(depth / 12.0), 1)
	var placed := 0
	for i in n:
		var wide := width > LevelCatalog.LANE_WIDTH * 1.5
		var art := model("w2_rock_pile_a" if wide else "w2_rock_pile_b")
		if art == null:
			continue
		# Both meshes start at their upstream face. Fit the authored
		# envelope so an invisible half-module cannot catch a jump.
		art.scale = Vector3(width / (7.2 if wide else 3.6), height / (5.0 if wide else 4.0), depth / (12.0 * n))
		art.position = Vector3(mid, 0.0, -depth * float(i) / float(n))
		add_child(art)
		placed += 1
	if placed > 0:
		look.visible = false
	else:
		# Stand-in: sandstone blocks of the footprint, a little uneven on top.
		look.visible = false
		for i in n:
			for j in 3:
				var h := height * (0.75 + 0.25 * float((i + j) % 2))
				box(self, Vector3(width / 3.0 + 0.4, h, depth / float(n) + 0.4),
					Vector3(_span.x + width * (float(j) + 0.5) / 3.0, h * 0.5, -depth * (float(i) + 0.5) / float(n)), flat_material(ROCK))
	for l: Variant in data.lanes:
		lamp(self, Vector3(run.def.lane_offset(float(l)), height + 0.4, 0.3), 0.5, LAMP_AMBER)
	glow(self, Vector3(mid, height + 1.5, 1.0), LAMP_AMBER, 24.0)

func _warning(_player: Player) -> bool:
	var ahead := ahead_of_runner()
	return ahead >= -depth and ahead <= float(params.sight)

func volumes() -> Array:
	var mid := (_span.x + _span.y) * 0.5
	var width := _span.y - _span.x
	return [{"xform": global_transform, "effect": "kill", "key": "pile", "reason": "rock",
		"box": AABB(Vector3(mid - width * 0.5, 0.0, -depth), Vector3(width, height, depth))}]
