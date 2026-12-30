## Speed streaks at the edges of the screen: thin lines that run outward from
## around the view's middle, stronger with Flow and with speed above a run.
## Looks only; Feel sets `intensity` (0..1) every frame, and nothing is drawn at 0.
class_name SpeedLines
extends Control

const LINES := 36
const INNER := 0.58                   # where a streak may begin, as a share of the way from the middle to the corner
const LENGTH := 0.2                   # its length, the same way
const ALPHA := 0.32                   # of a streak at full intensity
const FLOW_SPEED := 2.2               # how many times a second a streak travels its lane

var intensity := 0.0                  # 0..1; set by Feel
var _phase := 0.0
var _angles := PackedFloat32Array()
var _offsets := PackedFloat32Array()

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in LINES:
		_angles.append((float(i) + rng.randf_range(-0.35, 0.35)) * TAU / float(LINES))
		_offsets.append(rng.randf())

func _process(dt: float) -> void:
	var show := intensity > 0.01
	if show:
		_phase = fmod(_phase + dt * FLOW_SPEED * (0.6 + 0.4 * intensity), 1.0)
	if show or visible:
		visible = show
		queue_redraw()

func _draw() -> void:
	if intensity <= 0.01:
		return
	var c := size * 0.5
	var reach := c.length()
	for i in LINES:
		var dir := Vector2(cos(_angles[i]), sin(_angles[i]))
		var t := fmod(_phase + _offsets[i], 1.0)
		var from := reach * (INNER + (1.0 - INNER) * t)
		var to := from + reach * LENGTH * (0.5 + 0.5 * intensity)
		# Fade in as it starts and out as it leaves.
		var fade := sin(PI * t)
		draw_line(c + dir * from, c + dir * to, Color(1.0, 1.0, 1.0, ALPHA * intensity * fade), 2.0, true)
