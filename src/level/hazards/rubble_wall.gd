## Rubble wall: a rockfall across the road with its face at `at`, `height`
## tall and `depth` along the road, deadly to touch. It closes its lanes and
## both shoulders; one lane, `needle_lane`, passes through the needle, a gap
## `needle_width` wide and `needle_height` high whose rock ceiling is solid
## but safe: a jump inside the needle stops against it, it does not kill
## (the level design notes, 2-2 Tipper; the ruling
## on struck solids: rock kills, a ceiling stops upward speed).
##
## Vehicles that reach it in its lanes are wrecked by the impact (the plan
## wrecks the ones on rails: effect lane_block). A spur of rubble runs
## `spur` metres back from the face along the needle's edge on the closed
## lanes' side, so a vehicle that strikes the face beside the needle is not
## thrown into it and does not plug the open lane (it is solid and safe: a
## wall to land on). Red lamps along its top and an amber frame round the
## needle light from `sight` metres.
extends Hazard

const ROCK := Color(0.55, 0.3, 0.2)
const ROCK_DARK := Color(0.36, 0.19, 0.13)
const CEILING := 0.6           # the safe slab under the needle's rock, metres thick
const BEYOND := 6.0            # the rock runs on this far past the road's edges
const SPUR_HIGH := 3.5         # the spur's height, metres: a truck climbing a wreck ahead does not ride over it
const SPUR_WIDE := 0.3         # its width; it stands just inside the needle's edge

var height := 8.0
var depth := 6.0
var needle := Vector2.ZERO      # x range of the needle (local)
var needle_height := 6.0
var _rocks: Array = []          # [AABB] of the deadly rock, local

func _build() -> void:
	height = float(params.height)
	depth = float(params.depth)
	needle_height = float(params.needle_height)
	var at := float(data.at)
	var left := -(run.side_edge(at, -1.0) + BEYOND)
	var right := run.side_edge(at, 1.0) + BEYOND
	var nl := int(params.needle_lane)
	var centre := run.def.lane_offset(float(nl)) if nl > 0 else INF
	var half := float(params.needle_width) * 0.5
	needle = Vector2(centre - half, centre + half) if nl > 0 else Vector2(INF, INF)
	var parts: Array = []
	if nl > 0:
		parts.append(AABB(Vector3(left, 0.0, -depth), Vector3(needle.x - left, height, depth)))
		parts.append(AABB(Vector3(needle.y, 0.0, -depth), Vector3(right - needle.y, height, depth)))
		parts.append(AABB(Vector3(needle.x, needle_height + CEILING, -depth), Vector3(needle.y - needle.x, height - needle_height - CEILING, depth)))
		# The needle's ceiling: solid, safe to bump.
		var slab := solid(self, Vector3(needle.y - needle.x, CEILING, depth), Vector3(centre, needle_height + CEILING * 0.5, -depth * 0.5), Layers.STATIC_SAFE, "Ceiling")
		(slab.get_node("Look") as Node3D).visible = false
		box(slab, Vector3(needle.y - needle.x, CEILING, depth), Vector3.ZERO, flat_material(ROCK_DARK))
	else:
		parts.append(AABB(Vector3(left, 0.0, -depth), Vector3(right - left, height, depth)))
	_rocks = parts
	for i in parts.size():
		var b: AABB = parts[i]
		var body := solid(self, b.size, b.get_center(), Layers.STATIC_SAFE, "Rock%d" % i)
		(body.get_node("Look") as Node3D).visible = false
		box(body, b.size, Vector3.ZERO, flat_material(ROCK))
		_rubble(b)
	# Lamps: red along the top over the closed lanes, amber round the needle.
	for l: Variant in data.lanes:
		lamp(self, Vector3(run.def.lane_offset(float(l)), height + 0.4, 0.2), 0.9)
	if nl > 0:
		light_bar(self, Vector3(needle.x + 0.15, needle_height * 0.5, 0.15), Vector3(0.25, needle_height, 0.12), LAMP_AMBER)
		light_bar(self, Vector3(needle.y - 0.15, needle_height * 0.5, 0.15), Vector3(0.25, needle_height, 0.12), LAMP_AMBER)
		light_bar(self, Vector3(centre, needle_height - 0.1, 0.15), Vector3(needle.y - needle.x, 0.2, 0.12), LAMP_AMBER)
		glow(self, Vector3(centre, needle_height - 1.0, 2.0), LAMP_AMBER, 18.0)
		var spur := float(params.spur)
		if spur > 0.0:
			# On the side of the needle the closed lanes are on.
			var closed_right := (data.lanes as Array).any(func(l: Variant) -> bool: return int(l) > nl)
			var x := needle.y - SPUR_WIDE * 0.5 - 0.05 if closed_right else needle.x + SPUR_WIDE * 0.5 + 0.05
			var body := solid(self, Vector3(SPUR_WIDE, SPUR_HIGH, spur), Vector3(x, SPUR_HIGH * 0.5, spur * 0.5), Layers.STATIC_SAFE, "Spur")
			(body.get_node("Look") as Node3D).visible = false
			box(body, Vector3(SPUR_WIDE, SPUR_HIGH, spur), Vector3.ZERO, flat_material(ROCK_DARK))
			for i in int(spur / 4.0):
				light_bar(self, Vector3(x, SPUR_HIGH + 0.05, 2.0 + 4.0 * float(i)), Vector3(SPUR_WIDE, 0.08, 1.2), LAMP_AMBER)
	glow(self, Vector3(0.0, height + 1.0, 1.0))

## Loose rocks on the face and the top, so it reads as a rockfall and not a box.
func _rubble(b: AABB) -> void:
	var n := maxi(int(b.size.x / 2.2), 1)
	for i in n:
		var x := b.position.x + b.size.x * (float(i) + 0.5) / float(n)
		var h := 1.2 + 0.9 * float((i * 7 + int(b.position.x * 3.0)) % 4) / 3.0
		box(self, Vector3(1.8, h, 1.6), Vector3(x, b.end.y + h * 0.4, -depth * 0.5 + float(i % 3) - 1.0), flat_material(ROCK_DARK))
		if b.position.y < 0.1:
			box(self, Vector3(1.6, 1.4, 1.2), Vector3(x + 0.4, 0.6, 0.3), flat_material(ROCK_DARK))

func _warning(_player: Player) -> bool:
	var ahead := ahead_of_runner()
	return ahead >= -depth and ahead <= float(params.sight)

func volumes() -> Array:
	var out: Array = []
	for i in _rocks.size():
		out.append({"xform": global_transform, "effect": "kill", "key": "rock%d" % i, "box": _rocks[i], "reason": "rubble"})
	return out

## The needle as the bot and tests read it: {x0, x1 (local side), height}.
func needle_gap() -> Dictionary:
	return {"x0": needle.x, "x1": needle.y, "height": needle_height}
