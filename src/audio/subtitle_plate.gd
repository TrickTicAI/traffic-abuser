## A subtitle: the speaker's name and the line on a dark plate, in the HUD's
## subtitle slot (HudLayout: the top centre, clear of the hands, the tiles and
## the middle of the view), at most SUBTITLE_MAX_W reference pixels wide and
## two lines at a time. A longer line is shown in pages of two lines, each for
## its share of the line's time. The type follows the Subtitle size setting
## (0.8 to 1.6, HudLayout.subtitle_scale_for); the slot grows for it where
## there is room (HudLayout.frame), and where two lines of it would not fit the
## slot a page is one line. The narrator's subtitles and the level's own
## narrated lines both use one; only one shows at a time (a new line replaces
## whatever another plate shows).
class_name SubtitlePlate
extends HudBox

const TEXT_SIZE := HudLayout.SUBTITLE_TEXT
const NAME_SIZE := HudLayout.SUBTITLE_NAME
const LINES_PER_PAGE := HudLayout.LINES_PER_PAGE
const PAD := HudLayout.SUBTITLE_PAD

var speaker := ""                     # "spectator", "dispatch", ... ("" for none)
var text := ""
var seconds := 0.0                    # how long the whole line shows (0: until hidden)
var page := 0
var pages := 1
var _elapsed := 0.0
var _lines: Array = []
var lines_per_page := LINES_PER_PAGE  # two, or one when two lines of a large size do not fit the slot
var text_scale := 1.0                 # the Subtitle size setting, read at each layout

static var _current: WeakRef = null

func _init() -> void:
	super("subtitle", MIDDLE, START)
	name = "SubtitlePlate"
	visible = false

## Show a line for `p_seconds` (0: until hide_line()).
func show_line(p_speaker: String, p_text: String, p_seconds := 0.0) -> void:
	var other: Variant = _current.get_ref() if _current != null else null
	if other is SubtitlePlate and other != self and is_instance_valid(other):
		(other as SubtitlePlate).hide_line()
	_current = weakref(self)
	speaker = p_speaker
	text = p_text
	seconds = p_seconds
	page = 0
	_elapsed = 0.0
	visible = text != ""
	relayout()

func hide_line() -> void:
	text = ""
	speaker = ""
	visible = false

func _process(dt: float) -> void:
	if visible and seconds > 0.0 and pages > 1:
		_elapsed += dt
		page = clampi(int(_elapsed / seconds * pages), 0, pages - 1)
	super(dt)

func _runs() -> Array:
	var dispatch := speaker == "dispatch"
	var body_font := HudLayout.mono() if dispatch else HudLayout.font()
	var body := Color(1.0, 0.68, 0.12) if dispatch else HudLayout.INK
	var runs: Array = []
	if speaker != "":
		runs.append([speaker.to_upper(), HudLayout.bold(), px(NAME_SIZE * text_scale), HudLayout.SODIUM if dispatch else HudLayout.NEON])
	runs.append([text, body_font, px(TEXT_SIZE * text_scale), body])
	return runs

func measure() -> Vector2:
	if text == "":
		_lines = []
		return Vector2.ZERO
	var area: Rect2 = frame.get("subtitle", Rect2())
	text_scale = HudLayout.subtitle_scale_for(self)
	lines_per_page = clampi(floori((area.size.y - 2.0 * PAD.y * r + 0.5) / _line_h()), 1, LINES_PER_PAGE)
	var all := HudLayout.wrap(_runs(), area.size.x - 2.0 * PAD.x * r)
	pages = maxi(1, ceili(float(all.size()) / lines_per_page))
	page = clampi(page, 0, pages - 1)
	_lines = all.slice(page * lines_per_page, (page + 1) * lines_per_page)
	var w := 0.0
	for l: Array in _lines:
		w = maxf(w, HudLayout.line_width(l))
	return Vector2(w + 2.0 * PAD.x * r, _lines.size() * _line_h() + 2.0 * PAD.y * r)

func _line_h() -> float:
	var size := px(TEXT_SIZE * text_scale)
	return maxf(HudLayout.line_height(size), HudLayout.line_height(size, HudLayout.mono()) if speaker == "dispatch" else 0.0)

func _paint() -> void:
	HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), HudLayout.SODIUM if speaker == "dispatch" else HudLayout.NEON, "left", r)
	var asc := HudLayout.font().get_ascent(px(TEXT_SIZE * text_scale))
	for i in _lines.size():
		HudLayout.draw_line_runs(self, Vector2(PAD.x * r, PAD.y * r + i * _line_h()), _lines[i], asc)
