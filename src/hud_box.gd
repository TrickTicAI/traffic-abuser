## One element of the HUD: it measures what it has to show, takes that much
## of its slot in HudLayout's frame (aligned to the slot's side nearest the
## screen edge it belongs to) and draws itself there. It never grows beyond
## its slot: what does not fit is cut with an ellipsis, so a long name can
## never push into a neighbour. Subclasses override measure() and _paint().
class_name HudBox
extends Control

enum { START, MIDDLE, END }

var slot := ""
var h_align := START
var v_align := START
var frame := {}                       # the last HudLayout.frame()
var r := 1.0                          # pixels per reference pixel
var overflow := Vector2.ZERO          # how much the content wanted beyond its slot (read by tests)
var yields_to_hands := false          # beside the hands' band: fades while a hand is over it
var hands_alpha := 1.0

func _init(p_slot := "", p_h := START, p_v := START) -> void:
	slot = p_slot
	h_align = p_h
	v_align = p_v
	name = "Hud_" + p_slot
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(dt: float) -> void:
	relayout()
	if yields_to_hands:
		yield_step(dt)

## Fade while a hand is over the box, come back when it is not (HudLayout.HANDS_FADE*).
func yield_step(dt: float) -> void:
	if not yields_to_hands:
		return
	hands_alpha = HudLayout.hands_alpha(hands_alpha, showing() and HudLayout.hands_over(self, [get_global_rect()]), dt)
	modulate.a = hands_alpha

## Take this frame's place: the content's size inside the slot.
func relayout() -> void:
	if not is_inside_tree():
		return
	frame = HudLayout.frame(get_viewport_rect().size, HudLayout.scale_for(self), HudLayout.subtitle_scale_for(self))
	r = float(frame.r)
	var area: Rect2 = frame.get(slot, Rect2())
	var want := measure()
	overflow = Vector2(maxf(0.0, want.x - area.size.x), maxf(0.0, want.y - area.size.y))
	var s := Vector2(minf(want.x, area.size.x), minf(want.y, area.size.y))
	var at := area.position
	at.x += (area.size.x - s.x) * (0.0 if h_align == START else (0.5 if h_align == MIDDLE else 1.0))
	at.y += (area.size.y - s.y) * (0.0 if v_align == START else (0.5 if v_align == MIDDLE else 1.0))
	position = at.round()
	size = s.round()
	queue_redraw()

## The size the content wants, in the view's pixels (Vector2.ZERO: nothing to show).
func measure() -> Vector2:
	return Vector2.ZERO

## Whether anything is on screen.
func showing() -> bool:
	return is_visible_in_tree() and size.x > 0.0 and size.y > 0.0

## What is on screen, in the view's pixels: {name: Rect2}. One rectangle for
## most elements; tests read it.
func drawn() -> Dictionary:
	return {slot: get_global_rect()} if showing() else {}

func _draw() -> void:
	if size.x > 0.0 and size.y > 0.0:
		_paint()

func _paint() -> void:
	pass

func px(ref_size: float) -> int:
	return HudLayout.px(ref_size, r)
