## The composition of the in-run HUD: one region (a "slot") per element, worked
## out from the size of the view and the UI scale, so that nothing overlaps
## anything else, the middle of the view or the first-person hands, at any
## resolution from 16:10 to ultrawide. Every HUD element (src/hud.gd,
## src/level/level_hud.gd, src/abilities/ability_hud.gd, the subtitle plate in
## src/audio, src/ui/death_strip.gd) asks frame() for its slot and draws
## inside it; tests/hud_layout.gd shows every element at once with its longest
## text and checks the rectangles.
##
## The plan, in units of the view's height (H) so it keeps its shape at every
## resolution; the slots' own sizes are reference pixels at 720 lines times the
## UI scale (0.8 to 1.3):
##
##   +---------------------------------------------------------------+
##   | CLOCK          SUBTITLE (speaker, two lines a page)     SCORE |
##   | time, split    BANNER (death cause, finish, state)      stars |
##   | level, preset  NOTICE (retry strip | result | hint)     coins |
##   |                 +-----------------------+                    |
##   |      CALL-OUTS L| the middle of the view|R  effects          |
##   |                <|     (nothing here)    |>  tiles (or a      |
##   |                L|                       |R    column)        |
##   | SPEED + FLOW    +-------- REAR ---------+                    |
##   |-------------------- HANDS_TOP -------------------------------|
##   |        the hands' band: no HUD element below this line        |
##   +---------------------------------------------------------------+
##
## The middle of the view: CENTRE_HALF_WIDTH either side of the crosshair,
## from CENTRE_TOP to CENTRE_BOTTOM of the height (about the middle third
## across at 16:9, 0.12 H above the crosshair and 0.09 H below it). The
## double-jump cue flanks it at the crosshair's height (the "cue" slots).
##
## The hit warnings (Hud.ThreatMarks) have five slots round the middle of the
## view, so a warning is seen where the eye already is and never lands on
## another element or the hands: L and R, either side of the middle in the
## band the call-outs and the effects keep clear (CUE_CLEAR), one above the
## double-jump wing (a threat ahead of the shoulder) and one below it (behind
## the shoulder), each a chevron pointing out to its side; and REAR, the
## strip between the bottom of the middle and the hands' line, a chevron
## pointing down that sits left or right of the centre line as the threat
## is behind-left or behind-right (threat_slot() says which slot a bearing
## takes). Which slot, and which way the chevron points, is the reading: it
## needs no colour.
##
## The hands: measured with tools/capture/hands_extent.gd. In a runner bot's
## run of level 1-1 (at the camera's own field of view, with sway and every
## gesture) the hands' highest point stays at or below 0.62 H wherever they are
## within 0.55 H of the centre line (the hands' own screen guard holds them
## there in the middle third), below 0.65 H to 0.8 H, and they reach no closer
## than 0.10 H to the centre line. So the band below HANDS_TOP, HANDS_HALF_WIDTH
## either side of the centre, is theirs; the gap between the hands is too
## narrow for text (0.2 H), which is why the subtitle is at the top centre.
##
## Rarer gestures lift a hand higher at the sides: in the same tool's sweep of
## every clip at the default field of view (90), a fall, a throw or a double
## jump reaches into the speed block by up to 0.09 H and into the tiles by up
## to 0.05 H at 16:9 (more at 70); in runner bots' runs of Toll and Tanker Run
## (a wall kick included) the tiles were crossed in 2% of the frames, by up to
## 0.04 H. The blocks beside the hands' band (the speed block, the tiles and
## the effects, the call-outs) do not move for that: they yield. While any
## part of a hand (Hands.screen_outline) is over one, it fades to HANDS_FADE in
## HANDS_FADE_OUT seconds, and comes back in HANDS_FADE_IN once the hand is down.
class_name HudLayout
extends RefCounted

const REF_HEIGHT := 720.0
const SCALE_MIN := 0.8
const SCALE_MAX := 1.3

const CENTRE_HALF_WIDTH := 0.27
const CENTRE_TOP := 0.38
const CENTRE_BOTTOM := 0.59
const HANDS_TOP := 0.62
const HANDS_HALF_WIDTH := 0.80

# Reference pixels (720 lines, UI scale 1).
const MARGIN := 16.0
const GAP := 8.0
const CLOCK := Vector2(240, 118)
const SCORE := Vector2(220, 100)
const SUBTITLE_H := 56.0
const SUBTITLE_MAX_W := 760.0          # the width limit of a subtitle line
const SUBTITLE_TEXT := 16.0            # the subtitle's type and its name's, at subtitle size 1
const SUBTITLE_NAME := 12.0
const SUBTITLE_PAD := Vector2(12, 4)
const LINES_PER_PAGE := 2
const SUBTITLE_SIZE_MIN := 0.8
const SUBTITLE_SIZE_MAX := 1.6
const BANNER_H := 66.0
const NOTICE_H := 56.0
const SPEED := Vector2(220, 100)
const CALLOUT_H := 26.0
const CALLOUTS := 3
const TILE := Vector2(104, 38)
const TILE_GAP := 6.0
const EFFECTS_H := 18.0               # one line of the effects; their slot holds three
const CUE := Vector2(12, 20)           # one wing of the double-jump cue
const CUE_GAP := 6.0                   # between the middle of the view and a wing
const CUE_CLEAR := 26.0                # call-outs and effects keep this far from the middle

# The hit warnings.
const THREATS := ["threat_left_ahead", "threat_left_behind", "threat_rear", "threat_right_behind", "threat_right_ahead"]
const REAR_FROM := PI * 5.0 / 6.0      # a bearing this far round or more is behind (150°)
const REAR_HALF_WIDTH := 0.12          # of the view's height either side of the centre line
const THREAT_INSET := 3.0              # reference pixels a side slot keeps from its neighbours

# A block a hand rises into yields: it fades to this, this fast, and comes back.
const HANDS_FADE := 0.3
const HANDS_FADE_OUT := 0.08           # seconds
const HANDS_FADE_IN := 0.25

# The look: a night port. Dark navy plates, sodium-lamp orange and the
# driverless cabs' cyan as the accents (the same as the ability tiles).
const SODIUM := Color(1.0, 0.58, 0.22)
const NEON := Color(0.25, 0.95, 1.0)
const INK := Color(0.94, 0.95, 0.98)
const MUTED := Color(0.68, 0.71, 0.8)
const GOOD := Color(0.45, 1.0, 0.6)
const BAD := Color(1.0, 0.36, 0.3)
const GOLD := Color(1.0, 0.8, 0.25)
const PLATE := Color(0.02, 0.03, 0.07, 0.72)
const PLATE_EDGE := Color(1, 1, 1, 0.10)

## Tests set this to try every scale; otherwise the player's setting is used.
static var scale_override := -1.0

static var _bold: FontVariation = null
static var _digits: FontVariation = null
static var _mono: SystemFont = null

# Every HUD control uses the same slots. Keep the most recent view so
# the clock, the hands and the other controls can share the calculation.
static var _slots := {}
static var _slot_scale := -1.0
static var _slot_subtitle := -1.0

## The slots for a view of `size` at UI scale `ui_scale` and subtitle size
## `subtitle_scale` (the setting, 0.8 to 1.6). Every value is a Rect2 in the
## view's pixels except r (pixels per reference pixel), m (the margin), gap
## and tiles_row (whether the ability tiles are a row).
##
## A larger subtitle grows its slot to two lines of its type as far as the
## room above the middle of the view allows (the banner and the notice move
## down with it, never into the middle); where there is not room for two, the
## plate shows one line a page (SubtitlePlate).
static func frame(size: Vector2, ui_scale: float, subtitle_scale := 1.0) -> Dictionary:
	if _slot_scale == ui_scale and _slot_subtitle == subtitle_scale and not _slots.is_empty() and _slots["size"] == size:
		return _slots
	var w := size.x
	var h := maxf(size.y, 1.0)
	var r := clampf(ui_scale, SCALE_MIN, SCALE_MAX) * h / REF_HEIGHT
	var m := MARGIN * r
	var g := GAP * r
	var cx := w * 0.5
	var f := {"r": r, "m": m, "gap": g, "size": size}
	f.centre = Rect2(cx - CENTRE_HALF_WIDTH * h, CENTRE_TOP * h, 2.0 * CENTRE_HALF_WIDTH * h, (CENTRE_BOTTOM - CENTRE_TOP) * h)
	f.hands = Rect2(cx - HANDS_HALF_WIDTH * h, HANDS_TOP * h, 2.0 * HANDS_HALF_WIDTH * h, h * (1.0 - HANDS_TOP))
	var centre: Rect2 = f.centre
	var low := HANDS_TOP * h - g                       # the lowest line of the HUD
	f.clock = Rect2(m, m, CLOCK.x * r, CLOCK.y * r)
	f.score = Rect2(w - m - SCORE.x * r, m, SCORE.x * r, SCORE.y * r)
	# The top centre: a column between the clock and the score.
	var half := minf(cx - (f.clock as Rect2).end.x - g, (f.score as Rect2).position.x - g - cx)
	half = minf(half, SUBTITLE_MAX_W * 0.5 * r)
	var sub_h := SUBTITLE_H * r
	if subtitle_scale > 1.0:
		var want := LINES_PER_PAGE * subtitle_line_h(px(SUBTITLE_TEXT * subtitle_scale, r)) + 2.0 * SUBTITLE_PAD.y * r
		var room := centre.position.y - g - (m + (SUBTITLE_H + BANNER_H + NOTICE_H) * r + 2.0 * g)
		sub_h += clampf(want - sub_h, 0.0, maxf(room, 0.0))
	f.subtitle = Rect2(cx - half, m, 2.0 * half, sub_h)
	# The banner and the notice reach below the clock and the score, where the
	# call-outs and the effects line may be: no wider than the middle of the view.
	var low_half := minf(half, CENTRE_HALF_WIDTH * h + (CUE_CLEAR - GAP) * r)
	f.banner = Rect2(cx - low_half, (f.subtitle as Rect2).end.y + g, 2.0 * low_half, BANNER_H * r)
	f.notice = Rect2(cx - low_half, (f.banner as Rect2).end.y + g, 2.0 * low_half, NOTICE_H * r)
	# The left column: speed and Flow on the hands' line, the call-outs above
	# them, as near the crosshair's height as the column allows.
	f.speed = Rect2(m, low - SPEED.y * r, SPEED.x * r, SPEED.y * r)
	var inner_left := centre.position.x - CUE_CLEAR * r
	var ch := CALLOUT_H * CALLOUTS * r
	var cy := clampf(h * 0.5 - ch * 0.5, (f.clock as Rect2).end.y + g, (f.speed as Rect2).position.y - g - ch)
	f.callouts = Rect2(m, cy, inner_left - m, ch)
	# The right column: the ability tiles on the hands' line (a row when it
	# fits beside the middle, else a column), the running effects above them.
	var right_in := centre.end.x + CUE_CLEAR * r
	var row_w := (3.0 * TILE.x + 2.0 * TILE_GAP) * r
	f.tiles_row = row_w <= w - m - right_in
	if f.tiles_row:
		f.tiles = Rect2(w - m - row_w, low - TILE.y * r, row_w, TILE.y * r)
	else:
		var col_h := (3.0 * TILE.y + 2.0 * TILE_GAP) * r
		f.tiles = Rect2(w - m - TILE.x * r, low - col_h, TILE.x * r, col_h)
	f.effects = Rect2(right_in, (f.tiles as Rect2).position.y - g - 3.0 * EFFECTS_H * r, w - m - right_in, 3.0 * EFFECTS_H * r)   # up to three lines
	# The double-jump cue: a wing either side of the middle, at the crosshair's height.
	var cue := CUE * r
	f.cue_left = Rect2(centre.position.x - CUE_GAP * r - cue.x, h * 0.5 - cue.y * 0.5, cue.x, cue.y)
	f.cue_right = Rect2(centre.end.x + CUE_GAP * r, h * 0.5 - cue.y * 0.5, cue.x, cue.y)
	# The hit warnings: beside the middle above and below the wings, and the rear strip.
	var inset := THREAT_INSET * r
	var side_w := (CUE_CLEAR - 2.0 * THREAT_INSET) * r
	var upper := Rect2(0.0, centre.position.y + inset, side_w, (f.cue_left as Rect2).position.y - g - centre.position.y - inset)
	var lower := Rect2(0.0, (f.cue_left as Rect2).end.y + g, side_w, centre.end.y - inset - (f.cue_left as Rect2).end.y - g)
	f.threat_left_ahead = Rect2(Vector2(centre.position.x - inset - side_w, upper.position.y), upper.size)
	f.threat_left_behind = Rect2(Vector2(centre.position.x - inset - side_w, lower.position.y), lower.size)
	f.threat_right_ahead = Rect2(Vector2(centre.end.x + inset, upper.position.y), upper.size)
	f.threat_right_behind = Rect2(Vector2(centre.end.x + inset, lower.position.y), lower.size)
	var px1 := maxf(1.0, 0.0015 * h)
	f.threat_rear = Rect2(cx - REAR_HALF_WIDTH * h, CENTRE_BOTTOM * h + px1, 2.0 * REAR_HALF_WIDTH * h, (HANDS_TOP - CENTRE_BOTTOM) * h - 2.0 * px1)
	f.make_read_only()
	_slot_scale = ui_scale
	_slot_subtitle = subtitle_scale
	_slots = f
	return f

## The hit-warning slot (one of THREATS) for a bearing (radians, 0 ahead,
## positive to the right, PI behind).
static func threat_slot(bearing: float) -> String:
	var a := wrapf(bearing, -PI, PI)
	if absf(a) >= REAR_FROM:
		return "threat_rear"
	return "threat_%s_%s" % ["left" if a < 0.0 else "right", "ahead" if absf(a) < PI * 0.5 else "behind"]

## One tile's rectangle (0 power, 1 tool, 2 pickup) in a frame.
static func tile_rect(f: Dictionary, i: int) -> Rect2:
	var t: Rect2 = f.tiles
	var r := float(f.r)
	var size := TILE * r
	if bool(f.tiles_row):
		return Rect2(t.position + Vector2((TILE.x + TILE_GAP) * r * i, 0.0), size)
	return Rect2(t.position + Vector2(0.0, (TILE.y + TILE_GAP) * r * i), size)

## The UI scale for an element: the test's override, else the settings of the
## run the element belongs to (a bot's run uses the defaults), else 1.
static func scale_for(node: Node) -> float:
	if scale_override > 0.0:
		return clampf(scale_override, SCALE_MIN, SCALE_MAX)
	var v: Variant = setting(node, "hud_scale", 1.0)
	return clampf(float(v), SCALE_MIN, SCALE_MAX)

## The subtitle size for an element: the run's setting (1 without one).
static func subtitle_scale_for(node: Node) -> float:
	return clampf(float(setting(node, "subtitle_size", 1.0)), SUBTITLE_SIZE_MIN, SUBTITLE_SIZE_MAX)

## The height of one subtitle line at `size` pixels (the taller of the
## Spectator's face and Dispatch's).
static func subtitle_line_h(size: int) -> float:
	return maxf(line_height(size), line_height(size, mono()))

## A setting as the run `node` belongs to has it: the game's (Feel's settings:
## the player's, or the defaults for a bot), the menus' (App), or the
## narrator's; `fallback` when there is none.
static func setting(node: Node, key: String, fallback: Variant) -> Variant:
	var s := settings_for(node)
	if s != null and key in s:
		return s.get(key)
	return fallback

static func settings_for(node: Node) -> Object:
	var n := node
	while n != null:
		if "feel" in n:
			var feel: Variant = n.get("feel")
			if feel is Object and is_instance_valid(feel) and "settings" in feel and feel.get("settings") is Object:
				return feel.get("settings")
		if "settings" in n and n.get("settings") is GameSettings:
			return n.get("settings")
		if n is Narrator and (n as Narrator).settings != null:
			return (n as Narrator).settings
		n = n.get_parent()
	return null

## The first-person hands of the run `node` belongs to (an ancestor's
## `hands`, anything with screen_outline()), null when there are none.
static func hands_for(node: Node) -> Object:
	var n := node
	while n != null:
		if "hands" in n:
			var h: Variant = n.get("hands")
			if h is Object and is_instance_valid(h) and (h as Object).has_method("screen_outline"):
				return h
		n = n.get_parent()
	return null

## Whether a hand is over any of `rects` (the view's pixels) on `node`'s view now.
static func hands_over(node: Control, rects: Array) -> bool:
	var hands := hands_for(node)
	if hands == null or rects.is_empty():
		return false
	var size := node.get_viewport_rect().size
	if hands is Hands and size.y > 0.0:
		var bottom := 0.0
		for rect: Rect2 in rects:
			bottom = maxf(bottom, rect.end.y)
		if (hands as Hands).above_hands(bottom / size.y):
			return false
	var outline: Array = hands.call("screen_outline")
	for hull: PackedVector2Array in outline:
		if hull.is_empty():
			continue
		var px := Transform2D(0.0, Vector2.ONE * size.y, 0.0, Vector2(size.x * 0.5, 0.0)) * hull
		var bounds := Rect2(px[0], Vector2.ZERO)
		for q in px:
			bounds = bounds.expand(q)
		for rect: Rect2 in rects:
			if rect.size.x <= 0.0 or rect.size.y <= 0.0 or not bounds.intersects(rect):
				continue
			var poly := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
			if not Geometry2D.intersect_polygons(px, poly).is_empty():
				return true
	return false

## The next alpha of a block that yields to the hands.
static func hands_alpha(alpha: float, over: bool, dt: float) -> float:
	if over:
		return move_toward(alpha, HANDS_FADE, dt * (1.0 - HANDS_FADE) / HANDS_FADE_OUT)
	return move_toward(alpha, 1.0, dt * (1.0 - HANDS_FADE) / HANDS_FADE_IN)

# --- Drawing --------------------------------------------------------------------------

static func font() -> Font:
	return ThemeDB.fallback_font

## The HUD's heavy face (the numbers and names).
static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.7
	return _bold

## Digits of one width, so a running clock does not shake.
static func digits() -> Font:
	if _digits == null:
		_digits = FontVariation.new()
		_digits.base_font = ThemeDB.fallback_font
		_digits.variation_embolden = 0.7
		_digits.opentype_features = {"tnum": 1}
	return _digits

## Dispatch speaks in a terminal's type.
static func mono() -> Font:
	if _mono == null:
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["monospace", "DejaVu Sans Mono", "Consolas"])
		_mono.fallbacks = [ThemeDB.fallback_font]
	return _mono

static func text_width(text: String, size: int, f: Font = null) -> float:
	return (f if f != null else font()).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

static func line_height(size: int, f: Font = null) -> float:
	return (f if f != null else font()).get_height(size)

## A font size in pixels for a size in reference pixels.
static func px(size: float, r: float) -> int:
	return maxi(1, roundi(size * r))

## Draw `text` with its top-left corner at `at` (not the baseline), cut to
## `max_width` with an ellipsis when it would not fit.
static func draw_text(ci: CanvasItem, at: Vector2, text: String, size: int, colour: Color, f: Font = null, max_width := -1.0) -> float:
	var fnt := f if f != null else font()
	var shown := text
	if max_width > 0.0 and text_width(shown, size, fnt) > max_width + 1.5:      # a pixel of rounding is not a cut
		while shown.length() > 1 and text_width(shown + "…", size, fnt) > max_width:
			shown = shown.substr(0, shown.length() - 1)
		shown += "…"
	ci.draw_string(fnt, at + Vector2(0.0, fnt.get_ascent(size)), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, size, colour)
	return text_width(shown, size, fnt)

## The backing plate: dark navy, a hairline edge and an accent bar on one side
## ("left", "right", "top", "bottom" or "").
static func draw_plate(ci: CanvasItem, rect: Rect2, accent: Color, side := "left", r := 1.0, alpha := 1.0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(PLATE, PLATE.a * alpha)
	box.border_color = Color(PLATE_EDGE, PLATE_EDGE.a * alpha)
	box.set_border_width_all(1)
	box.set_corner_radius_all(maxi(2, roundi(4.0 * r)))
	box.anti_aliasing = true
	ci.draw_style_box(box, rect)
	if side == "":
		return
	var t := maxf(2.0, 3.0 * r)
	var bar: Rect2
	match side:
		"left":
			bar = Rect2(rect.position + Vector2(0, 3.0 * r), Vector2(t, rect.size.y - 6.0 * r))
		"right":
			bar = Rect2(Vector2(rect.end.x - t, rect.position.y + 3.0 * r), Vector2(t, rect.size.y - 6.0 * r))
		"top":
			bar = Rect2(rect.position + Vector2(3.0 * r, 0), Vector2(rect.size.x - 6.0 * r, t))
		_:
			bar = Rect2(Vector2(rect.position.x + 3.0 * r, rect.end.y - t), Vector2(rect.size.x - 6.0 * r, t))
	ci.draw_rect(bar, Color(accent, accent.a * alpha))

## Words wrapped to `width`: the lines, each a list of [word, font, size, colour] runs.
## `runs` is a list of [text, font, size, colour]; each run's words keep its style.
static func wrap(runs: Array, width: float) -> Array:
	var lines: Array = []
	var line: Array = []
	var line_w := 0.0
	for run: Array in runs:
		var fnt: Font = run[1]
		var size: int = run[2]
		var space := text_width(" ", size, fnt)
		for word: String in String(run[0]).split(" ", false):
			var ww := text_width(word, size, fnt)
			var add := ww + (space if not line.is_empty() else 0.0)
			if not line.is_empty() and line_w + add > width:
				lines.append(line)
				line = []
				line_w = 0.0
				add = ww
			line.append([word, fnt, size, run[3]])
			line_w += add
	if not line.is_empty():
		lines.append(line)
	return lines

static func line_width(line: Array) -> float:
	var w := 0.0
	for i in line.size():
		var run: Array = line[i]
		w += text_width(String(run[0]), int(run[2]), run[1])
		if i > 0:
			w += text_width(" ", int(run[2]), run[1])
	return w

static func draw_line_runs(ci: CanvasItem, at: Vector2, line: Array, ascent: float, alpha := 1.0) -> void:
	var x := at.x
	for i in line.size():
		var run: Array = line[i]
		var fnt: Font = run[1]
		var size: int = run[2]
		if i > 0:
			x += text_width(" ", size, fnt)
		var c: Color = run[3]
		ci.draw_string(fnt, Vector2(x, at.y + ascent), String(run[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(c, c.a * alpha))
		x += text_width(String(run[0]), size, fnt)
