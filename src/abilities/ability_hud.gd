## The HUD cues of the ability system, drawn in code in HudLayout's slots
## like the rest of the HUD: three tiles on the right, on the hands' line, for
## the power, the tool and the pickup slot (each with its key in a key cap),
## and a line of the timed effects that are running above them. Coins are
## the level system's (LevelHud's score block, top right): Collectibles holds
## pickups only.
##
## A tile is bright with a full bar when its slot can be used, grey with the
## bar filling and the seconds left while it cools, amber while it is running
## (Slow Motion, Jet Burst, a grapple pull, a dive), and a dim outline when it
## is empty or spent. The Pulse Launcher shows its shots as pips.
##
## The tiles and the effects yield to the hands: while a hand rises over any
## of them (a fall, a throw, a wall kick at a low field of view) they fade to
## HudLayout.HANDS_FADE (hands_alpha), as the speed block does.
##
## Everything shown is also in `tiles` and `effects_text` for
## tests. The real HUD art is the menu and HUD team's; cue() of Abilities is
## the interface they draw from.
class_name AbilityHud
extends Control

## The tiles in order, each with the action it is used with. The key cap
## shows the player's own binding on the device in use (InputGlyphs.cap):
## SHIFT, RMB and Q by default, X, LT and Y on a gamepad.
const KEYS := {"ability": "ability", "tool": "tool", "pickup": "use_pickup"}
const COLOURS := {
	"ready": Color(0.35, 0.95, 1.0), "armed": Color(0.35, 0.95, 1.0), "active": Color(1.0, 0.7, 0.2),
	"cooling": Color(0.62, 0.64, 0.7), "spent": Color(0.62, 0.64, 0.7), "empty": Color(0.45, 0.47, 0.52),
}

var abilities: Abilities = null
var collectibles: Collectibles = null   # Game sets it; the pickup slot is read through Abilities
var tiles := {}                       # slot -> the cue shown
var effects_text := ""

var hands_alpha := 1.0

var _shown: Array = []

func _init() -> void:
	name = "AbilityHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(dt: float) -> void:
	if abilities != null and is_instance_valid(abilities):
		_read()
	yield_step(dt)
	var now := [tiles.duplicate(), effects_text, get_viewport_rect().size, HudLayout.scale_for(self), InputGlyphs.device]
	if now != _shown:
		_shown = now
		queue_redraw()

## Fade while a hand is over a tile or the effects, come back when it is not.
func yield_step(dt: float) -> void:
	hands_alpha = HudLayout.hands_alpha(hands_alpha, HudLayout.hands_over(self, drawn().values()), dt)
	modulate.a = hands_alpha

func _read() -> void:
	for slot: String in KEYS:
		tiles[slot] = abilities.cue(slot)
	var parts: Array[String] = []
	for id: String in abilities.effects:
		parts.append("%s %.1f" % [AbilityData.title(id).to_upper(), float(abilities.effects[id])])
	effects_text = "   ".join(parts)

## Where everything goes this frame (HudLayout's frame for this view and
## scale): the tiles in the "tiles" slot (a row, or a column when a row does
## not fit beside the middle of the view), the effects right-aligned in the
## "effects" slot above them.
func _frame() -> Dictionary:
	return HudLayout.frame(get_viewport_rect().size, HudLayout.scale_for(self))

## What is on screen, in the view's pixels: {name: Rect2} (read by tests).
func drawn() -> Dictionary:
	var out := {}
	if not is_visible_in_tree():
		return out
	var f := _frame()
	var r := float(f.r)
	var i := 0
	for slot: String in KEYS:
		if tiles.has(slot):
			out["tile_" + slot] = HudLayout.tile_rect(f, i)
		i += 1
	if effects_text != "":
		out["effects"] = _effects_rect(f)
	return out

## The effects line: as many effects to a line as fit, at most three lines
## (one effect each), at the bottom of its slot, right-aligned.
func _effects_lines(f: Dictionary) -> Array[String]:
	var r := float(f.r)
	var room: float = (f.effects as Rect2).size.x - 20.0 * r
	var size := HudLayout.px(13, r)
	var lines: Array[String] = []
	for part in effects_text.split("   ", false):
		if not lines.is_empty() and HudLayout.text_width(lines[-1] + "   " + part, size, HudLayout.bold()) <= room:
			lines[-1] += "   " + part
		else:
			lines.append(part)
	return lines.slice(0, 3)

func _effects_rect(f: Dictionary) -> Rect2:
	var r := float(f.r)
	var area: Rect2 = f.effects
	var lines := _effects_lines(f)
	var w := 0.0
	for l in lines:
		w = maxf(w, HudLayout.text_width(l, HudLayout.px(13, r), HudLayout.bold()))
	w = minf(w + 20.0 * r, area.size.x)
	var h := HudLayout.EFFECTS_H * r * lines.size()
	return Rect2(Vector2(area.end.x - w, area.end.y - h), Vector2(w, h))

## The effects' type size (kept for tests).
func _effects_size(f: Dictionary) -> int:
	return HudLayout.px(13, float(f.r))

func _draw() -> void:
	var f := _frame()
	var r := float(f.r)
	var i := 0
	for slot: String in KEYS:
		if tiles.has(slot):
			_tile(HudLayout.tile_rect(f, i), slot, tiles[slot], r)
		i += 1
	if effects_text != "":
		var e := _effects_rect(f)
		HudLayout.draw_plate(self, e, COLOURS.active, "right", r)
		var es := _effects_size(f)
		var lines := _effects_lines(f)
		var row := HudLayout.EFFECTS_H * r
		for k in lines.size():
			var lw := HudLayout.text_width(lines[k], es, HudLayout.bold())
			HudLayout.draw_text(self, Vector2(e.end.x - 10.0 * r - minf(lw, e.size.x - 20.0 * r), e.position.y + row * k + (row - HudLayout.line_height(es, HudLayout.bold())) * 0.5), lines[k], es, COLOURS.active, HudLayout.bold(), e.size.x - 20.0 * r)

## The key cap of a tile: the binding of its action on the device in use.
static func key_cap(slot: String) -> String:
	return InputGlyphs.cap(String(KEYS[slot]))

func _tile(rect: Rect2, slot: String, cue: Dictionary, r: float) -> void:
	var state := String(cue.state)
	var colour: Color = COLOURS.get(state, COLOURS.empty)
	var box := StyleBoxFlat.new()
	box.bg_color = HudLayout.PLATE
	box.border_color = colour if state != "empty" else Color(colour, 0.6)
	box.set_border_width_all(2 if state in ["ready", "armed", "active"] else 1)
	box.set_corner_radius_all(maxi(2, roundi(4.0 * r)))
	draw_style_box(box, rect)
	# The bar along the bottom: full when ready, filling while it cools.
	var share := 1.0
	if (state == "cooling" or state == "spent" or int(cue.max_charges) > 0) and float(cue.total) > 0.0:
		share = 1.0 - clampf(float(cue.left) / float(cue.total), 0.0, 1.0)
	if state == "empty":
		share = 0.0
	if int(cue.max_charges) > 0 and int(cue.charges) >= int(cue.max_charges):
		share = 1.0
	var bar_h := maxf(2.0, 4.0 * r)
	draw_rect(Rect2(rect.position + Vector2(2.0 * r, rect.size.y - bar_h - 2.0 * r), Vector2((rect.size.x - 4.0 * r) * share, bar_h)), colour)
	var title := String(cue.title).to_upper() if String(cue.id) != "" else "EMPTY"
	var pad := 7.0 * r
	# The name in one line: a long one gets smaller type (down to 8.5) before it is cut.
	var ts := HudLayout.px(11, r)
	while ts > HudLayout.px(8.5, r) and HudLayout.text_width(title, ts, HudLayout.bold()) > rect.size.x - 2.0 * pad:
		ts -= 1
	HudLayout.draw_text(self, rect.position + Vector2(pad, 4.0 * r + (HudLayout.line_height(HudLayout.px(11, r), HudLayout.bold()) - HudLayout.line_height(ts, HudLayout.bold())) * 0.5), title, ts, colour, HudLayout.bold(), rect.size.x - 2.0 * pad)
	# The key in a key cap, then the seconds or the state.
	var key := key_cap(slot)
	var ks := HudLayout.px(9, r)
	var kw := HudLayout.text_width(key, ks, HudLayout.bold()) + 6.0 * r
	var ky := rect.position.y + 4.0 * r + HudLayout.line_height(HudLayout.px(11, r), HudLayout.bold()) + 1.0 * r
	var kh := HudLayout.line_height(ks, HudLayout.bold())
	var cap := Rect2(Vector2(rect.position.x + pad, ky), Vector2(kw, kh))
	draw_rect(cap, Color(1, 1, 1, 0.12))
	draw_rect(cap, Color(1, 1, 1, 0.35), false, 1.0)
	HudLayout.draw_text(self, cap.position + Vector2(3.0 * r, 0.0), key, ks, HudLayout.INK, HudLayout.bold())
	var detail := ""
	if state == "cooling":
		detail = "%.1f s" % float(cue.left)
	elif state == "active":
		detail = "ON"
	elif state == "armed":
		detail = "ARMED"
	if detail != "":
		HudLayout.draw_text(self, Vector2(cap.end.x + 5.0 * r, ky - 1.0 * r), detail, HudLayout.px(11, r), Color(0.85, 0.87, 0.92), HudLayout.digits())
	for i in int(cue.max_charges):
		var at := Vector2(rect.end.x - pad - 3.5 * r - 10.0 * r * float(i), ky + kh * 0.5)      # beside the key, clear of the name
		if i < int(cue.charges):
			draw_circle(at, 3.5 * r, colour)
		else:
			draw_arc(at, 3.5 * r, 0.0, TAU, 12, COLOURS.empty, 1.0)
