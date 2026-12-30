## Route board (World 2, 2-4 Narrows): a picture on a retaining wall that tells
## the runner what to do with what is ahead. Look only: no collision, it never
## hurts. Drawn in code from flat blocks (the pieces' own kit: no model file of
## its own); the stop lamp is w2_stop_lamp by path where the file exists. The
## board hangs on the wall face `offset` metres outside the outer edge of its
## lanes on `side`, its middle `height` metres up, turned `yaw` degrees from
## the wall toward the runner coming up the road. With `follows` (a hazard id)
## its lamps flash while that hazard warns or is down.
##   art "arm"    a barrier arm across between two walls, seen from behind:
##                a van under it with a green arrow down (get low: the low
##                passage), an amber zigzag from wall to wall up over it (the
##                kicks: the high route). Large: read from a roof 150 m out.
##   art "low"    the low cue alone, small, with a stop lamp, beside the arm's
##                own lamps.
##   art "patch"  the place on a teach panel to touch: a bright plate at hand
##                height with the jump key's name (the game's own binding,
##                Bindings.name_of) and "ON CONTACT" on it, and a rebound
##                arrow off the wall toward the roofs ahead.
extends Hazard

const DARK := Color(0.07, 0.07, 0.08)
const FRAME := Color(1.0, 0.78, 0.05)
const CONCRETE := Color(0.7, 0.68, 0.63)
const VAN := Color(0.92, 0.92, 0.9)
const GO := Color(0.25, 1.0, 0.45)
const KICK := Color(1.0, 0.62, 0.05)
const PATCH := Color(0.2, 0.95, 1.0)

var _prompt: Label3D = null        # the patch's words, with the jump binding of the device in use
var _stop: Array[Node3D] = []      # the stop lamps' red parts, lit with the warning
var _go: Array[Node3D] = []        # their green parts, lit otherwise

func _build() -> void:
	var span := lane_span()
	var left := String(params.side) == "left"
	var face := span.x - float(params.offset) if left else span.y + float(params.offset)
	var into := 1.0 if left else -1.0          # from the face toward the lanes
	match String(params.art):
		"arm":
			_arm_board(face, into, 9.0, 6.0)
		"low":
			_low_board(face, into)
		"patch":
			_patch(face, into)

## A canvas on the wall: its picture faces into the lanes and up the road, turned
## `yaw` degrees out from the wall (90: square across the road); y up. Its near
## edge stands `gap` metres off the face; it reaches `width` metres out from there.
func _canvas(face: float, into: float, width: float, gap: float) -> Node3D:
	var c := Node3D.new()
	c.name = "Board"
	var th := _facing(into)
	c.rotation = Vector3(0.0, th, 0.0)
	var out := into * Vector3(cos(th), 0.0, -sin(th))       # along the canvas, from the wall out
	c.position = Vector3(face, float(params.height), 0.0) + out * (gap + width * 0.5)
	add_child(c)
	return c

## The turn about the upright axis that points a canvas's +z (its face) into the
## lanes and up the road, `yaw` degrees out from the wall.
func _facing(into: float) -> float:
	var a := deg_to_rad(float(params.yaw))
	return atan2(into * cos(a), sin(a))

func _arm_board(face: float, into: float, w: float, h: float) -> void:
	var c := _canvas(face, into, w, 0.3)
	box(c, Vector3(w, h, 0.2), Vector3.ZERO, flat_material(DARK))
	_frame(c, w, h, 0.25, FRAME, 0.6)
	# The two walls of the needle and the arm across between them, its lamps lit
	# with the real arm's warning.
	var wall_x := w * 0.5 - 0.9
	for sx: float in [-1.0, 1.0]:
		box(c, Vector3(0.6, h - 0.8, 0.1), Vector3(sx * wall_x, 0.0, 0.14), flat_material(CONCRETE, 0.15))
	box(c, Vector3(wall_x * 2.0 - 0.6, 0.55, 0.1), Vector3(0.0, -0.1, 0.16), stripe_material())
	for k in 4:
		lamp(c, Vector3(lerpf(-wall_x + 0.8, wall_x - 0.8, float(k) / 3.0), -0.48, 0.2), 0.3)
	# Under it: a van with a green arrow down onto it (the low passage).
	box(c, Vector3(2.6, 1.3, 0.1), Vector3(0.0, -2.0, 0.16), flat_material(VAN, 0.3))
	_arrow(c, Vector2(0.0, -0.55), Vector2(0.0, -1.25), 0.22, GO)
	# Over it: the kicks, wall to wall, up and over (the high route).
	var a := Vector2(-wall_x + 0.4, 0.45)
	var b := Vector2(wall_x - 0.4, 1.35)
	var top := Vector2(-0.4, 2.35)
	_stroke(c, a, b, 0.22, KICK)
	_arrow(c, b, top, 0.22, KICK)
	# A lamp at each top corner flashes with the arm.
	for sx: float in [-1.0, 1.0]:
		lamp(c, Vector3(sx * (w * 0.5 - 0.35), h * 0.5 + 0.3, 0.1), 0.5)
	_stop_lamp(c, Vector3(-w * 0.5 - 0.7, -h * 0.5, 0.0), 1.0)

func _low_board(face: float, into: float) -> void:
	var w := 3.6
	var h := 2.6
	var c := _canvas(face, into, w, 0.15)
	box(c, Vector3(w, h, 0.15), Vector3.ZERO, flat_material(DARK))
	_frame(c, w, h, 0.14, GO, 0.8)
	box(c, Vector3(w - 0.6, 0.3, 0.08), Vector3(0.0, 0.75, 0.12), stripe_material())
	box(c, Vector3(1.6, 0.7, 0.08), Vector3(0.0, -0.85, 0.12), flat_material(VAN, 0.3))
	_arrow(c, Vector2(0.0, 0.45), Vector2(0.0, -0.35), 0.16, GO)
	_stop_lamp(c, Vector3(w * 0.5 + 0.7, -h * 0.5 - 0.5, -0.2), 0.8)

## The teach panel's patch: on the face itself, the plate square to the lanes, the
## words turned toward a runner coming up the road.
func _patch(face: float, into: float) -> void:
	var y := float(params.height)
	var plate := box(self, Vector3(0.06, 2.2, 3.2), Vector3(face + into * 0.04, y, 0.0), flat_material(PATCH, 0.45))
	# (plate, frame and words all lie on the face, read from the lanes)
	plate.name = "Patch"
	_frame_on_wall(face + into * 0.06, y, 2.2, 3.2, 0.12)
	var l := Label3D.new()
	l.name = "Prompt"
	l.text = "%s\nON CONTACT" % _jump_key()
	_prompt = l
	if not InputGlyphs.notifier.changed.is_connected(_on_device):
		InputGlyphs.notifier.changed.connect(_on_device)
	l.font_size = 96
	l.outline_size = 0
	l.pixel_size = 0.0055
	l.modulate = DARK
	l.position = Vector3(face + into * 0.1, y, 0.0)
	l.rotation = Vector3(0.0, into * PI * 0.5, 0.0)     # flat on the face, reading up the road
	l.double_sided = true
	add_child(l)
	# The rebound: an arrow off the wall below the plate, out over the lanes and on along the road.
	var from := Vector3(face + into * 0.5, y - 1.5, 0.0)
	var to := from + Vector3(into * 2.6, 0.0, -2.6)
	_flat_arrow(from, to, 0.3, FRAME)

## A flat arrow lying level from a to b (the hazard's frame), its head at b.
func _flat_arrow(a: Vector3, b: Vector3, t: float, color: Color) -> void:
	_bar(a, b, t, color)
	var d := (b - a).normalized()
	for sg: float in [-1.0, 1.0]:
		_bar(b - d.rotated(Vector3.UP, sg * deg_to_rad(35.0)) * t * 3.5, b, t, color)

func _bar(a: Vector3, b: Vector3, t: float, color: Color) -> void:
	var d := b - a
	var mi := box(self, Vector3(d.length() + t, t * 0.5, t), (a + b) * 0.5, flat_material(color, 1.0))
	mi.rotation = Vector3(0.0, atan2(-d.z, d.x), 0.0)

## The name of the key (or button) jump is on now, as the settings show it,
## on the device in use (InputGlyphs).
static func _jump_key() -> String:
	return InputGlyphs.cap("jump") if InputMap.has_action("jump") else "JUMP"

func _on_device(_device: String) -> void:
	if _prompt != null and is_instance_valid(_prompt):
		_prompt.text = "%s\nON CONTACT" % _jump_key()

func _frame(c: Node3D, w: float, h: float, t: float, color: Color, glow_energy: float) -> void:
	var m := flat_material(color, glow_energy)
	for sy: float in [-1.0, 1.0]:
		box(c, Vector3(w, t, 0.08), Vector3(0.0, sy * (h - t) * 0.5, 0.13), m)
	for sx: float in [-1.0, 1.0]:
		box(c, Vector3(t, h, 0.08), Vector3(sx * (w - t) * 0.5, 0.0, 0.13), m)

func _frame_on_wall(x: float, y: float, h: float, l: float, t: float) -> void:
	var m := flat_material(DARK)
	for sy: float in [-1.0, 1.0]:
		box(self, Vector3(0.04, t, l), Vector3(x, y + sy * (h - t) * 0.5, 0.0), m)
	for sz: float in [-1.0, 1.0]:
		box(self, Vector3(0.04, h, t), Vector3(x, y, sz * (l - t) * 0.5), m)

## A painted line from a to b (canvas metres), `t` wide.
func _stroke(c: Node3D, a: Vector2, b: Vector2, t: float, color: Color) -> void:
	var d := b - a
	var mi := box(c, Vector3(d.length() + t, t, 0.06), Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0.2), flat_material(color, 1.0))
	mi.rotation = Vector3(0.0, 0.0, d.angle())

## A line from a to b with an arrow head at b.
func _arrow(c: Node3D, a: Vector2, b: Vector2, t: float, color: Color) -> void:
	_stroke(c, a, b, t, color)
	var d := (b - a).normalized()
	var head := t * 3.0
	for s: float in [-1.0, 1.0]:
		var back := b - d.rotated(s * deg_to_rad(35.0)) * head
		_stroke(c, back, b, t, color)

## w2_stop_lamp by path (a post with red and green heads) or nothing; its red head
## is lit with the warning, the green one otherwise.
func _stop_lamp(c: Node3D, at: Vector3, s: float) -> void:
	var art := model("w2_stop_lamp")
	if art == null:
		return
	art.position = at
	art.scale = Vector3.ONE * s
	c.add_child(art)
	var stop := art.find_child("light_stop", true, false) as Node3D
	var go := art.find_child("light_go", true, false) as Node3D
	if stop != null:
		_stop.append(stop)
	if go != null:
		_go.append(go)

func _warning(_player: Player) -> bool:
	var f := String(params.get("follows", ""))
	if f == "" or owner_hazards == null:
		return false
	var h := owner_hazards.get_node_or_null("Hazard_" + f) as Hazard
	return h != null and (h.warning or h.state == "active")

func _show_lamps(on: bool) -> void:
	super._show_lamps(on)
	var lit := on and flash_on()
	for n in _stop:
		n.visible = lit
	for n in _go:
		n.visible = not on
