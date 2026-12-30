## A small drawn icon: a star, one of the three badges, or a lock. Drawn with
## polygons so it never depends on a font having the glyph. `lit` shows it
## earned (filled); unlit is an outline.
class_name UiIcon
extends Control

const KINDS := ["star", "coins", "no_deaths", "dare", "lock"]
const COLORS := {
	"star": Color(1.0, 0.8, 0.25),
	"coins": Color(1.0, 0.72, 0.3),
	"no_deaths": Color(0.45, 1.0, 0.6),
	"dare": Color(0.25, 0.95, 1.0),
	"lock": Color(0.66, 0.69, 0.8),
}

var kind := "star":
	set(v):
		kind = v
		queue_redraw()
var lit := false:
	set(v):
		lit = v
		queue_redraw()
var color := Color.TRANSPARENT:       # overrides the kind's colour when set
	set(v):
		color = v
		queue_redraw()

static func make(p_kind: String, size: float, p_lit := false) -> UiIcon:
	var i := UiIcon.new()
	i.kind = p_kind
	i.lit = p_lit
	i.custom_minimum_size = Vector2(size, size)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	i.pivot_offset = Vector2(size, size) * 0.5
	return i

func _draw() -> void:
	var c: Color = color if color.a > 0.0 else COLORS.get(kind, Color.WHITE)
	var r := minf(size.x, size.y) * 0.5
	var o := size * 0.5
	var pts := PackedVector2Array()
	match kind:
		"star":
			for i in 10:
				var a := -PI / 2.0 + i * PI / 5.0
				var rr := r * (1.0 if i % 2 == 0 else 0.45)
				pts.append(o + Vector2(cos(a), sin(a)) * rr)
		"coins":
			for i in 24:
				var a := i * TAU / 24.0
				pts.append(o + Vector2(cos(a), sin(a)) * r * 0.86)
		"no_deaths":                       # a shield
			pts = PackedVector2Array([o + Vector2(-0.8, -0.85) * r, o + Vector2(0.8, -0.85) * r,
				o + Vector2(0.8, 0.05) * r, o + Vector2(0.0, 0.95) * r, o + Vector2(-0.8, 0.05) * r])
		"dare":                            # a lightning bolt
			pts = PackedVector2Array([o + Vector2(0.15, -0.95) * r, o + Vector2(-0.65, 0.15) * r,
				o + Vector2(-0.05, 0.15) * r, o + Vector2(-0.2, 0.95) * r, o + Vector2(0.65, -0.2) * r,
				o + Vector2(0.05, -0.2) * r])
		"lock":
			var body := Rect2(o + Vector2(-0.7, -0.1) * r, Vector2(1.4, 1.05) * r)
			draw_arc(o + Vector2(0, -0.15) * r, r * 0.45, PI, TAU, 16, c, maxf(r * 0.18, 1.5), true)
			draw_rect(body, c, true)
			return
	if lit:
		draw_colored_polygon(pts, c)
	else:
		draw_colored_polygon(pts, Color(c, 0.12))
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, Color(c, 1.0 if lit else 0.55), maxf(r * 0.1, 1.2), true)

## Pop in: from nothing to a little too big, then settle (results screen).
func pop(delay: float) -> void:
	scale = Vector2.ZERO
	var t := create_tween()
	t.tween_interval(delay)
	t.tween_property(self, "scale", Vector2(1.3, 1.3), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "scale", Vector2.ONE, 0.1)
