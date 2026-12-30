## Low gantry: a fixed beam across its lanes, underside `clearance` above the
## road, 0.6 m deep. Every vehicle passes under it (the tallest roof is the
## carrier's 3.8 m); a runner whose capsule touches the beam is thrown back off the roof. Slide
## under it or ride a lower roof.
##
## The beam hangs from a frame that spans the whole road high up, on posts
## outside the shoulders, so nothing stands in a lane it does not cover.
## Flashers on its face light from `warn` seconds before the runner reaches
## it at their current speed, and always from `sight` metres.
extends Hazard

const DEPTH := 0.6
const THROW_BACK := 6.0             # m/s back along the road
const THROW_UP := 4.0
const FRAME_ABOVE := 2.2        # the frame's underside above the beam's top
const POST := 0.5

var clearance := 4.6
var beam: StaticBody3D
var _span := Vector2.ZERO

func _build() -> void:
	clearance = float(params.clearance)
	_span = lane_span()
	var width := _span.y - _span.x
	var mid := (_span.x + _span.y) * 0.5
	beam = solid(self, Vector3(width, DEPTH, DEPTH), Vector3(mid, clearance + DEPTH * 0.5, 0.0), Layers.HAZARDS, "Beam")
	# The frame: posts beside the road and a girder over it, out of reach of any roof. Scenery:
	# a side to kick off, a top that kills (Hazard.SCENERY_SOLID).
	var top := clearance + DEPTH + FRAME_ABOVE
	# The posts stand outside everything vehicles drive on there, an exit lane or on-ramp too.
	var left := -(run.side_edge(float(data.at), -1.0) + 0.8)
	var right := run.side_edge(float(data.at), 1.0) + 0.8
	if upper_id != "":
		# On an upper road: the posts stand on its own shoulders.
		left = _span.x - 0.9
		right = _span.y + 0.9
	var frame := Node3D.new()
	frame.name = "Frame"
	add_child(frame)
	for x: float in [left, right]:
		solid(frame, Vector3(POST, top + 0.6, POST), Vector3(x, (top + 0.6) * 0.5, 0.0), SCENERY_SOLID, "Post")
	solid(frame, Vector3(right - left + POST, 0.6, POST), Vector3((left + right) * 0.5, top + 0.3, 0.0), SCENERY_SOLID, "Girder")
	for x in [_span.x + 0.15, _span.y - 0.15]:
		box(frame, Vector3(0.12, FRAME_ABOVE, 0.12), Vector3(x, clearance + DEPTH + FRAME_ABOVE * 0.5, 0.0), flat_material(GREY))
	# Flashers along the face the runner sees (+z), and big ones on the posts.
	var n := maxi(2, roundi(width / 1.8))
	for i in n:
		var x := _span.x + width * (float(i) + 0.5) / float(n)
		lamp(beam, Vector3(x - mid, 0.0, DEPTH * 0.5 + 0.12), 0.5)
	light_bar(beam, Vector3(0.0, -DEPTH * 0.5 + 0.1, DEPTH * 0.5 + 0.04), Vector3(width, 0.16, 0.06))
	for x: float in [left, right]:
		lamp(frame, Vector3(x, top - 0.7, POST * 0.5 + 0.3), 1.0)
	glow(self, Vector3(mid, clearance - 0.5, 2.0))
	var art := model("hz_gantry_arm")
	if art != null:
		# The art's arm (8 m, underside 4.4 m) stretched over the lanes from a
		# tower at the left edge of the span; the collision stays the box.
		art.position = Vector3(_span.x - 0.9, clearance - 4.4, 0.0)
		var arm := art.find_child("arm", true, false) as Node3D
		if arm != null:
			arm.scale.x = (width + 0.9) / 8.0
		add_child(art)
		(beam.get_node("Look") as Node3D).visible = false

func _warning(player: Player) -> bool:
	if state == "off":
		return false
	var ahead := ahead_of_runner()
	if ahead < -DEPTH:
		return false
	var forward := -global_transform.basis.z
	var speed := 0.0
	if player != null:
		speed = maxf(player.linear_velocity.dot(forward), 0.0)
	return ahead <= float(params.sight) or ahead <= speed * float(data.warn)

func volumes() -> Array:
	if state == "off":
		return []
	# A solid beam throws whoever runs into it (the shared rule for solid
	# beams and arms): back off the roof and a little up. Where they come down
	# decides the rest.
	return [{"xform": global_transform, "effect": "throw", "reason": "low gantry",
		"bounce": THROW_BACK, "up": THROW_UP,
		"box": AABB(Vector3(_span.x, clearance, -DEPTH * 0.5), Vector3(_span.y - _span.x, DEPTH, DEPTH))}]
