## The run's HUD (Game calls show_run and show_state; Feel drives the cues).
## Each element is a HudBox in its own slot of HudLayout's frame:
##   clock   (top left)     the run time, the level and preset, the checkpoint
##                          split, and the AUTOMATED RUN tag on a bot's run
##   speed   (left, on the hands' line)  the speed over the road in large type
##                          with the part on foot beside it, and the Flow meter:
##                          four segments that fill and turn from cyan to
##                          sodium orange, with the level's multiplier
##   banner  (top centre)   the cause of death, the finish, or the state line
##   notice  (top centre)   the hint line (hidden while the retry strip or the
##                          level's result line holds that place), or a
##                          teaching prompt (src/teach.gd) while one is up:
##                          the player's key or button in sodium orange
##   cue_left, cue_right    the double-jump cue: a wing either side of the
##                          middle of the view, at the crosshair's height,
##                          filled while the double jump is there and hollow
##                          once it is spent
##   threat_*               the hit warnings: chevrons in five slots round the
##                          middle of the view (ThreatMarks, HudLayout.THREATS)
## plus the crosshair dot. The level's score, the call-outs, the subtitles and the
## ability tiles are their own layers' (LevelHud, Narrator, AbilityHud) and
## use the same frame.
class_name Hud
extends CanvasLayer

const SAVE_SECONDS := 1.65
const SPLIT_SECONDS := 2.5            # a checkpoint split stays this long
## The meaning colours of the normal palette; what is drawn comes from
## SignalPalette (the colour-blind setting), and every one of them goes with
## a sign or a word: a split is "+0.44" or "-0.44", a better finish says NEW BEST.
const DEATH_COLOUR := Color(1.0, 0.25, 0.2)
const GOOD_COLOUR := Color(0.35, 1.0, 0.45)
const BAD_COLOUR := Color(1.0, 0.45, 0.35)
const SPEED_FONT := 40                # reference pixels: the large number
const FOOT_FONT := 12                 # and the small print beside it
const FLOW_MAX := 4

## Hit warnings: a red chevron with a dark edge in HudLayout's threat slot
## for each threat's bearing (0 = ahead, PI = behind): beside the middle of
## the view pointing out to the side, above the double-jump wing for a threat
## ahead of the shoulder and below it for one behind; or in the rear strip
## under the middle pointing down, left or right of the centre line as the
## threat is. One chevron per side slot; the rear strip shows each threat.
class ThreatMarks extends Control:
	const COLOUR := Color(1.0, 0.2, 0.15, 0.95)
	const EDGE := Color(0, 0, 0, 0.8)
	var bearings: Array[float] = []
	## What was drawn last: slot name (a second rear chevron "threat_rear/1")
	## -> {rect (its bounds), tip, dir (the way it points)}. Read by tests.
	var marks := {}
	func _draw() -> void:
		marks = layout(bearings, size, HudLayout.scale_for(self))
		var r := HudLayout.frame(size, HudLayout.scale_for(self)).r as float
		for key: String in marks:
			var m: Dictionary = marks[key]
			var pts: PackedVector2Array = m.points
			draw_colored_polygon(pts, SignalPalette.swap(COLOUR))
			var edge := pts.duplicate()
			edge.append(pts[0])
			draw_polyline(edge, EDGE, maxf(1.5, 2.0 * r), true)
	## Bounds of each chevron drawn last (slot name -> Rect2).
	func drawn() -> Dictionary:
		var out := {}
		for key: String in marks:
			out[key] = marks[key].rect
		return out
	## The chevrons for `p_bearings` on a view of `view` at UI scale `ui_scale`:
	## key -> {points (the outline), rect, tip, dir}.
	static func layout(p_bearings: Array[float], view: Vector2, ui_scale: float) -> Dictionary:
		var f := HudLayout.frame(view, ui_scale)
		var out := {}
		var rear := 0
		for a in p_bearings:
			var slot := HudLayout.threat_slot(a)
			var box: Rect2 = f[slot]
			if slot == "threat_rear":
				var depth := box.size.y
				var half := depth * 1.6
				var w := wrapf(a, -PI, PI)
				var t := (PI - absf(w)) / (PI - HudLayout.REAR_FROM)        # 0 straight behind, 1 at the slot's edge
				var x := box.get_center().x + signf(w) * t * (box.size.x * 0.5 - half)
				out["threat_rear" if rear == 0 else "threat_rear/%d" % rear] = _chevron(Vector2(x, box.end.y), Vector2.DOWN, depth, half)
				rear += 1
			elif not out.has(slot):
				var depth := box.size.x
				var half := minf(box.size.y * 0.5, depth * 1.1)
				var dir := Vector2.LEFT if slot.begins_with("threat_left") else Vector2.RIGHT
				var tip := Vector2(box.position.x if dir.x < 0.0 else box.end.x, box.get_center().y)
				out[slot] = _chevron(tip, dir, depth, half)
		return out
	## A solid chevron: its tip at `tip` pointing along `dir`, `depth` deep
	## and `half` wide either side, with a notch at the back.
	static func _chevron(tip: Vector2, dir: Vector2, depth: float, half: float) -> Dictionary:
		var side := Vector2(-dir.y, dir.x)
		var back := tip - dir * depth
		var notch := tip - dir * depth * 0.45
		var pts := PackedVector2Array([tip, back + side * half, notch, back - side * half])
		var rect := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			rect = rect.expand(q)
		return {"points": pts, "rect": rect, "tip": tip, "dir": dir}

## Top left: the run time, the level and preset, the split, AUTOMATED RUN.
class ClockBox extends HudBox:
	var time := ""
	var caption := ""
	var progress := ""
	var saved := 0
	var split := ""
	var split_colour := Color.WHITE
	var automated := false
	func _init() -> void:
		super("clock", START, START)
	func _tag_w() -> float:
		return HudLayout.text_width("AUTOMATED RUN", px(10), HudLayout.bold()) + 10.0 * r if automated else 0.0
	func measure() -> Vector2:
		if time == "":
			return Vector2.ZERO
		var w := HudLayout.text_width(time, px(28), HudLayout.digits()) + (_tag_w() + 8.0 * r if automated else 0.0)
		w = maxf(w, HudLayout.text_width(caption, px(11)))
		var h := HudLayout.line_height(px(28), HudLayout.digits()) + HudLayout.line_height(px(11))
		if progress != "":
			w = maxf(w, HudLayout.text_width(progress, px(13), HudLayout.bold()))
			h += 3.0 * r + HudLayout.line_height(px(14), HudLayout.bold())
		if split != "":
			w = maxf(w, HudLayout.text_width(split, px(14), HudLayout.bold()))
			h += 2.0 * r + HudLayout.line_height(px(14), HudLayout.bold())
		return Vector2(w + 22.0 * r, h + 12.0 * r)
	func _paint() -> void:
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), HudLayout.SODIUM, "left", r)
		var x := 13.0 * r
		var inner := size.x - x - 8.0 * r
		var y := 6.0 * r
		var tw := HudLayout.draw_text(self, Vector2(x, y), time, px(28), HudLayout.INK, HudLayout.digits(), inner)
		var th := HudLayout.line_height(px(28), HudLayout.digits())
		if automated:
			var tag := Rect2(Vector2(x + tw + 8.0 * r, y + th * 0.5 - 8.0 * r), Vector2(_tag_w(), 16.0 * r))
			if tag.end.x <= size.x:
				draw_rect(tag, Color(HudLayout.SODIUM, 0.16))
				draw_rect(tag, HudLayout.SODIUM, false, 1.0)
				HudLayout.draw_text(self, tag.position + Vector2(5.0 * r, (tag.size.y - HudLayout.line_height(px(10), HudLayout.bold())) * 0.5), "AUTOMATED RUN", px(10), HudLayout.SODIUM, HudLayout.bold())
		y += th
		HudLayout.draw_text(self, Vector2(x, y), caption, px(11), HudLayout.MUTED, null, inner)
		y += HudLayout.line_height(px(11)) + 2.0 * r
		if progress != "":
			HudLayout.draw_text(self, Vector2(x, y), progress, px(13), SignalPalette.colour("good") if saved > 0 else HudLayout.NEON, HudLayout.bold(), inner)
			y += HudLayout.line_height(px(14), HudLayout.bold()) + 3.0 * r
		if split != "":
			HudLayout.draw_text(self, Vector2(x, y), split, px(14), split_colour, HudLayout.bold(), inner)

## Left, on the hands' line: speed and Flow.
class SpeedBox extends HudBox:
	var speed := ""
	var foot := ""
	var flow := 0
	var multiplier := 0                # 0: no score multiplier (not a level)
	func _init() -> void:
		super("speed", START, END)
		yields_to_hands = true
	func _number_w() -> float:
		return HudLayout.text_width(speed, px(SPEED_FONT), HudLayout.digits())
	func _flow_row_w() -> float:
		var w := HudLayout.text_width("FLOW", px(10), HudLayout.bold()) + 6.0 * r + FLOW_MAX * 22.0 * r + (FLOW_MAX - 1) * 4.0 * r
		if multiplier > 0:
			w += 8.0 * r + HudLayout.text_width("×%d" % multiplier, px(20), HudLayout.bold())
		return w
	func measure() -> Vector2:
		if speed == "":
			return Vector2.ZERO
		var side := maxf(HudLayout.text_width("km/h", px(13), HudLayout.bold()), HudLayout.text_width(foot, px(FOOT_FONT)))
		var w := maxf(_number_w() + 6.0 * r + side, _flow_row_w())
		var h := HudLayout.line_height(px(SPEED_FONT), HudLayout.digits()) + 2.0 * r + maxf(14.0 * r, HudLayout.line_height(px(20), HudLayout.bold()))
		return Vector2(w + 22.0 * r, h + 12.0 * r)
	func colour() -> Color:
		return HudLayout.NEON.lerp(HudLayout.SODIUM, clampf(float(flow) / FLOW_MAX, 0.0, 1.0))
	func _paint() -> void:
		var hot := colour() if flow > 0 else HudLayout.MUTED
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), hot, "left", r)
		var x := 13.0 * r
		var y := 6.0 * r
		var nh := HudLayout.line_height(px(SPEED_FONT), HudLayout.digits())
		var nw := HudLayout.draw_text(self, Vector2(x, y - 2.0 * r), speed, px(SPEED_FONT), HudLayout.INK, HudLayout.digits())
		var sx := x + nw + 6.0 * r
		var unit_y := y + nh * 0.18
		HudLayout.draw_text(self, Vector2(sx, unit_y), "km/h", px(13), HudLayout.INK, HudLayout.bold(), size.x - sx - 4.0 * r)
		HudLayout.draw_text(self, Vector2(sx, unit_y + HudLayout.line_height(px(13), HudLayout.bold())), foot, px(FOOT_FONT), HudLayout.MUTED, null, size.x - sx - 4.0 * r)
		# The Flow meter.
		y += nh + 2.0 * r
		var row_h := maxf(14.0 * r, HudLayout.line_height(px(20), HudLayout.bold()))
		var lw := HudLayout.draw_text(self, Vector2(x, y + (row_h - HudLayout.line_height(px(10), HudLayout.bold())) * 0.5), "FLOW", px(10), HudLayout.MUTED, HudLayout.bold())
		var sx2 := x + lw + 6.0 * r
		var seg := Vector2(22.0 * r, 12.0 * r)
		var top := y + (row_h - seg.y) * 0.5
		var lean := 5.0 * r
		for i in FLOW_MAX:
			var at := Vector2(sx2 + i * (seg.x + 4.0 * r), top)
			var pts := PackedVector2Array([at + Vector2(lean, 0), at + Vector2(seg.x, 0), at + Vector2(seg.x - lean, seg.y), at + Vector2(0, seg.y)])
			if i < flow:
				draw_colored_polygon(pts, colour())
			else:
				pts.append(pts[0])
				draw_polyline(pts, Color(HudLayout.NEON, 0.35), maxf(1.0, r), true)
		if multiplier > 0:
			var mx := sx2 + FLOW_MAX * (seg.x + 4.0 * r) + 4.0 * r
			HudLayout.draw_text(self, Vector2(mx, y), "×%d" % multiplier, px(20), colour() if flow > 0 else HudLayout.INK, HudLayout.bold())

## Top centre: the cause of death, the finish or the state line.
class BannerBox extends HudBox:
	var main := ""
	var detail := ""
	var main_colour := Color.WHITE
	var detail_colour := Color.WHITE
	var accent := HudLayout.NEON
	var main_size := 26
	func _init() -> void:
		super("banner", MIDDLE, START)
	func measure() -> Vector2:
		if main == "":
			return Vector2.ZERO
		var w := HudLayout.text_width(main, px(main_size), HudLayout.bold())
		var h := HudLayout.line_height(px(main_size), HudLayout.bold())
		if detail != "":
			w = maxf(w, HudLayout.text_width(detail, px(14)))
			h += HudLayout.line_height(px(14))
		return Vector2(w + 32.0 * r, h + 6.0 * r)
	func _paint() -> void:
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), accent, "bottom", r)
		var y := 2.0 * r
		var mw := HudLayout.text_width(main, px(main_size), HudLayout.bold())
		HudLayout.draw_text(self, Vector2(maxf(4.0 * r, (size.x - mw) * 0.5), y), main, px(main_size), main_colour, HudLayout.bold(), size.x - 8.0 * r)
		if detail != "":
			y += HudLayout.line_height(px(main_size), HudLayout.bold())
			var dw := HudLayout.text_width(detail, px(14))
			HudLayout.draw_text(self, Vector2(maxf(4.0 * r, (size.x - dw) * 0.5), y), detail, px(14), detail_colour, null, size.x - 8.0 * r)

## Top centre, under the banner: the hint line, wrapped (three lines fit).
class HintBox extends HudBox:
	var text := ""
	var _lines: Array = []
	func _init() -> void:
		super("notice", MIDDLE, START)
	func measure() -> Vector2:
		if text == "" or _held():
			_lines = []
			return Vector2.ZERO
		var area: Rect2 = frame.get("notice", Rect2())
		var width := minf(area.size.x, 640.0 * r) - 20.0 * r
		_lines = HudLayout.wrap([[text, HudLayout.font(), px(11), HudLayout.MUTED]], width)
		var w := 0.0
		for l: Array in _lines:
			w = maxf(w, HudLayout.line_width(l))
		return Vector2(w + 20.0 * r, _lines.size() * HudLayout.line_height(px(11)) + 6.0 * r)
	## The retry strip or the result line has this place now.
	func _held() -> bool:
		for n in get_tree().get_nodes_in_group("hud_notice"):
			if n.has_method("holds_notice") and bool(n.call("holds_notice")):
				return true
		return false
	func _paint() -> void:
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), HudLayout.NEON, "", r, 0.8)
		var lh := HudLayout.line_height(px(11))
		for i in _lines.size():
			if 3.0 * r + (i + 1) * lh > size.y + 0.5:
				break
			var lw := HudLayout.line_width(_lines[i])
			HudLayout.draw_line_runs(self, Vector2((size.x - lw) * 0.5, 3.0 * r + i * lh), _lines[i], HudLayout.font().get_ascent(px(11)))

## Top centre, in the notice slot while it is up: a teaching prompt (Teach).
## Larger than the hint, the key or button names in sodium orange, wrapped
## to two lines at most. The hint steps aside for it (it is a "hud_notice");
## it steps aside for the retry strip and the result line.
class PromptBox extends HudBox:
	const SIZE := 16
	var parts: Array = []              # [[text, is_key], ...]
	var _lines: Array = []
	func _init() -> void:
		super("notice", MIDDLE, START)
		add_to_group("hud_notice")
	func holds_notice() -> bool:
		return not parts.is_empty()
	func _others_hold() -> bool:
		for n in get_tree().get_nodes_in_group("hud_notice"):
			if n != self and n.has_method("holds_notice") and bool(n.call("holds_notice")) and not n is HintBox:
				return true
		return false
	func measure() -> Vector2:
		if parts.is_empty() or _others_hold():
			_lines = []
			return Vector2.ZERO
		var area: Rect2 = frame.get("notice", Rect2())
		var runs: Array = []
		for p: Array in parts:
			runs.append([String(p[0]), HudLayout.bold() if bool(p[1]) else HudLayout.font(), px(SIZE), HudLayout.SODIUM if bool(p[1]) else HudLayout.INK])
		_lines = HudLayout.wrap(runs, area.size.x - 28.0 * r).slice(0, 2)
		var w := 0.0
		for l: Array in _lines:
			w = maxf(w, HudLayout.line_width(l))
		return Vector2(w + 28.0 * r, _lines.size() * HudLayout.line_height(px(SIZE), HudLayout.bold()) + 8.0 * r)
	func _paint() -> void:
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), HudLayout.SODIUM, "bottom", r)
		var lh := HudLayout.line_height(px(SIZE), HudLayout.bold())
		for i in _lines.size():
			var lw := HudLayout.line_width(_lines[i])
			HudLayout.draw_line_runs(self, Vector2((size.x - lw) * 0.5, 4.0 * r + i * lh), _lines[i], HudLayout.bold().get_ascent(px(SIZE)))

## A wing of the double-jump cue: an upward chevron.
class CueWing extends HudBox:
	var available := true
	func _init(p_slot: String) -> void:
		super(p_slot, MIDDLE, MIDDLE)
	func measure() -> Vector2:
		return HudLayout.CUE * r
	func _paint() -> void:
		var w := size.x
		var h := size.y
		var outer := PackedVector2Array([Vector2(w * 0.5, 0), Vector2(w, h * 0.55), Vector2(w, h), Vector2(w * 0.5, h * 0.5), Vector2(0, h), Vector2(0, h * 0.55)])
		if available:
			draw_colored_polygon(outer, Color(HudLayout.NEON, 0.95))
		else:
			outer.append(outer[0])
			draw_polyline(outer, Color(0.65, 0.66, 0.7, 0.75), maxf(1.0, 1.2 * r), true)

var clock: ClockBox
var speed_box: SpeedBox
var banner: BannerBox
var hint_box: HintBox
var prompt_box: PromptBox
var cue_left: CueWing
var cue_right: CueWing
var _threats: ThreatMarks
var _dot: ColorRect
var _banner := false
var _split_left := 0.0
var _state_text := ""
var _level_flow := -1                 # the level's Flow when a level runs (set_score_flow), else -1

# Read by tests.
var death_text := ""                  # the cause shown now ("" when none)
var death_detail := ""
var split_text := ""
var finish_text := ""
var preset_text := ""                 # the tuning preset shown ("Faster", "Custom", ...)
var speed_text := ""                  # the large speed shown: km/h over the road
var foot_text := ""                   # the secondary line: the part on foot
var double_jump_available := true
var double_jump_shown := false
var prompt_text := ""                 # the teaching prompt shown, as one line ("" when none)
var threat_bearings: Array[float] = []

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("ta_hud")
	_threats = ThreatMarks.new()
	_threats.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_threats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_threats)
	_dot = ColorRect.new()
	_dot.color = Color(1, 1, 1, 0.8)
	_dot.size = Vector2(4, 4)
	_dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_dot.position -= Vector2(2, 2)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dot)
	clock = ClockBox.new()
	speed_box = SpeedBox.new()
	banner = BannerBox.new()
	hint_box = HintBox.new()
	prompt_box = PromptBox.new()
	cue_left = CueWing.new("cue_left")
	cue_right = CueWing.new("cue_right")
	for b: HudBox in [clock, speed_box, banner, hint_box, prompt_box, cue_left, cue_right]:
		add_child(b)
	set_double_jump(true, false)

## The HUD elements of this layer (tests read their drawn() rectangles).
func boxes() -> Array[HudBox]:
	return [clock, speed_box, banner, hint_box, prompt_box, cue_left, cue_right]

func _process(dt: float) -> void:
	if _split_left > 0.0:
		var showing_save := _showing_save()
		_split_left -= dt
		if showing_save and not _showing_save():
			_set_banner(_state_text, "", Color.WHITE, Color.WHITE, HudLayout.NEON, 26)
		if _split_left <= 0.0:
			clock.split = ""
			split_text = ""

# --- Game's lines ------------------------------------------------------------

func show_run(seconds: float, speed: float, world_speed: float, flow: int, track_title: String, automated: bool, preset := "") -> void:
	clock.time = _clock(seconds)
	preset_text = preset
	clock.caption = track_title.to_upper() + ("  ·  " + preset.to_upper() if preset != "" else "")
	clock.automated = automated
	# The speed over the road is the number; the runner's own part is the small print.
	speed_text = "%d" % roundi(world_speed * 3.6)
	foot_text = "on foot %d km/h" % roundi(speed * 3.6)
	speed_box.speed = speed_text
	speed_box.foot = "on foot %d" % roundi(speed * 3.6)
	if _level_flow < 0:
		speed_box.flow = clampi(flow, 0, FLOW_MAX)

## The level's Flow and score multiplier (LevelHud calls this; a level's Flow
## is the one that pays, so the meter shows it while a level runs).
func set_score_flow(flow: int, multiplier: int) -> void:
	_level_flow = flow
	speed_box.flow = clampi(flow, 0, FLOW_MAX)
	speed_box.multiplier = multiplier

## The big state line and the hint. While a death or finish banner is up the
## banner speaks for the state, so the state line stays hidden.
func show_state(text: String, hint := "") -> void:
	_state_text = text
	if not _banner and not _showing_save():
		_set_banner(text, "", Color.WHITE, Color.WHITE, HudLayout.NEON, 26)
	hint_box.text = hint

## A teaching prompt (Teach): `parts` are [text, is_key] pairs, read in order
## ("Press ", "Space" (a key), " to jump"); an empty list takes it down.
func show_prompt(parts: Array) -> void:
	prompt_box.parts = parts.duplicate(true)
	var line := ""
	for p: Array in parts:
		line += String(p[0])
	prompt_text = line

# --- Feel's cues -------------------------------------------------------------

func set_double_jump(available: bool, shown: bool) -> void:
	double_jump_available = available
	double_jump_shown = shown
	for w: CueWing in [cue_left, cue_right]:
		w.visible = shown
		if w.available != available:
			w.available = available
			w.queue_redraw()

## Bearings (radians, 0 ahead, positive to the right, PI behind) of threats
## outside the view; an empty list clears the markers.
func show_threats(bearings: Array[float]) -> void:
	if bearings == threat_bearings:
		return
	threat_bearings = bearings.duplicate()
	_threats.bearings = threat_bearings
	_threats.queue_redraw()

func show_death(cause: String, detail := "") -> void:
	_clear_banner()
	_banner = true
	death_text = cause
	death_detail = detail
	var red := death_colour()
	_set_banner(cause, detail, red, HudLayout.INK, red, 26)
	show_threats([])

## The cause of death's colour: DEATH_COLOUR, or the colour-blind palette's
## bad (a lighter text colour than its lamp red).
static func death_colour() -> Color:
	return DEATH_COLOUR if SignalPalette.mode == "normal" else SignalPalette.colour("bad")

## Kept through death, pause and retry. Only a new run changes the count
## back to zero. Developer tracks without checkpoints leave this row empty.
func show_checkpoints(saved: int, total: int, brutal := false, extreme := false) -> void:
	clock.saved = saved
	if total > 0:
		clock.progress = "CHECKPOINTS  %d/%d   ·   %d LEFT" % [saved, total, total - saved]
	elif extreme:
		clock.progress = "EXTREME · ONE LIFE"
	elif brutal:
		clock.progress = "ROAD RAGE · NO CHECKPOINTS"
	else:
		clock.progress = "NO CHECKPOINTS" if total == 0 else ""

func _showing_save() -> bool:
	return not _banner and _split_left > SPLIT_SECONDS - SAVE_SECONDS

func show_split(index: int, seconds: float, delta_best := NAN) -> void:
	var number := clock.saved if clock.saved > 0 else index
	split_text = "CHECKPOINT %d SAVED   %s" % [number, _time(seconds)]
	if not is_nan(delta_best):
		split_text += "   %s" % _delta(delta_best)
	clock.split = "SPLIT  %.2f s%s" % [seconds, "" if is_nan(delta_best) else "   " + _delta(delta_best)]
	clock.split_colour = Color.WHITE if is_nan(delta_best) else SignalPalette.colour("good" if delta_best <= 0.0 else "bad")
	_split_left = SPLIT_SECONDS
	if not _banner:
		_set_banner("CHECKPOINT %d SAVED" % number, "", SignalPalette.colour("good"), HudLayout.INK, SignalPalette.colour("good"), 22)

## The finish: the time, the session best and the difference to the best
## before this run (best_before is INF on a first finish).
func show_finish(seconds: float, best_before: float, preset := "") -> void:
	_clear_banner()
	_banner = true
	finish_text = "FINISH  %s" % _time(seconds)
	if preset != "":
		finish_text += "   %s" % preset.to_upper()
	var main := finish_text
	var detail: String
	var colour := Color.WHITE
	if is_inf(best_before):
		detail = "FIRST FINISH   BEST %s" % _time(seconds)
	else:
		var diff := seconds - best_before
		detail = "BEST %s   %s%s" % [_time(minf(seconds, best_before)), _delta(diff), "   NEW BEST" if diff < 0.0 else ""]
		colour = SignalPalette.colour("good" if diff < 0.0 else "bad")
	_set_banner(main, detail, HudLayout.INK, colour, HudLayout.NEON, 24)
	finish_text += "\n" + detail

## A new attempt: every banner and cue from the last one goes.
func clear_attempt() -> void:
	_clear_banner()
	clock.split = ""
	split_text = ""
	_split_left = 0.0
	show_threats([])

func _clear_banner() -> void:
	_banner = false
	death_text = ""
	death_detail = ""
	finish_text = ""
	_set_banner(_state_text, "", Color.WHITE, Color.WHITE, HudLayout.NEON, 26)

func _set_banner(main: String, detail: String, main_colour: Color, detail_colour: Color, accent: Color, main_size: int) -> void:
	banner.main = main
	banner.detail = detail
	banner.main_colour = main_colour
	banner.detail_colour = detail_colour
	banner.accent = accent
	banner.main_size = main_size

## The run time: seconds and hundredths, minutes once a run is that long.
static func _clock(seconds: float) -> String:
	if seconds < 60.0:
		return "%05.2f" % seconds
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]

static func _time(seconds: float) -> String:
	return "%.2f s" % seconds

static func _delta(d: float) -> String:
	return "%s%.2f" % ["+" if d >= 0.0 else "-", absf(d)]
