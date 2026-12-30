## The strip shown the moment an attempt fails: how far you got, and how far
## your best is from the next star. It takes no input and never delays a
## restart (the restart key works on the same frame; App hides the strip on
## attempt_ready). It sits in the HUD's notice slot (HudLayout: top centre,
## under the cause of death, clear of the middle of the view), where the hint
## line steps aside for it.
class_name DeathStrip
extends HudBox

const LINE_SIZE := 15
const DETAIL_SIZE := 12
const SHRINK_TO := 0.75                # a line too wide for the slot gets smaller type, down to this

var line: Label
var detail: Label
var _box: VBoxContainer
var _shown := []                       # what show_failure was given, to say it again for another device

func _init() -> void:
	super("notice", MIDDLE, START)
	name = "DeathStrip"
	add_to_group("hud_notice")
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	line = _label(HudLayout.SODIUM, true)
	detail = _label(HudLayout.INK, false)
	visible = false
	InputGlyphs.notifier.changed.connect(_on_device)

func _on_device(_device: String) -> void:
	if visible and not _shown.is_empty():
		_restart_line(_shown[0], _shown[1], _shown[2], _shown[3])
		relayout()

## The restart keys as the player has them on the device in use: the retry
## from the checkpoint, and the restart of the whole level ("Pause menu" on a
## gamepad, where it has no button of its own by default).
static func restart_names() -> Array[String]:
	var level := InputGlyphs.key("restart_level") if InputGlyphs.has("restart_level") else "Pause menu"
	return [InputGlyphs.key("restart"), level]

func _label(colour: Color, heavy: bool) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", colour)
	if heavy:
		l.add_theme_font_override("font", HudLayout.bold())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(l)
	return l

func measure() -> Vector2:
	var room: float = (frame.get("notice", Rect2()) as Rect2).size.x - 28.0 * r
	_fit(line, LINE_SIZE, room)
	_fit(detail, DETAIL_SIZE, room)
	_box.add_theme_constant_override("separation", roundi(2.0 * r))
	var a := line.get_minimum_size()
	var b := detail.get_minimum_size()
	return Vector2(maxf(a.x, b.x) + 28.0 * r, a.y + b.y + 2.0 * r + 10.0 * r)

func _fit(l: Label, ref_size: int, room: float) -> void:
	var s := px(ref_size)
	var least := roundi(s * SHRINK_TO)
	l.add_theme_font_size_override("font_size", s)
	while s > least and l.get_minimum_size().x > room:
		s -= 1
		l.add_theme_font_size_override("font_size", s)

func relayout() -> void:
	super()
	_box.position = Vector2(14.0 * r, 5.0 * r)
	_box.size = size - Vector2(28.0 * r, 10.0 * r)

## The hint line steps aside while the strip shows.
func holds_notice() -> bool:
	return is_visible_in_tree()

func _restart_line(retry_key: String, level_key: String, splits: Array, saved: int) -> void:
	var names := restart_names()
	if retry_key == "":
		retry_key = names[0]
	if level_key == "":
		level_key = names[1]
	detail.text = "%s / %s  from start" % [retry_key, level_key]
	if saved > 0:
		detail.text = "%s  CP %d   %s  start" % [retry_key, saved, level_key]
	if not splits.is_empty():
		var times: PackedStringArray = []
		for i in splits.size():
			times.append("%d %s" % [i + 1, Ui.time_text(splits[i]).trim_suffix(" s")])
		detail.text += "    Best CP %s" % " · ".join(times)

func _paint() -> void:
	HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), SignalPalette.colour("bad"), "bottom", r)

## fraction: how far along the route the attempt ended (0..1).
## next: Progress.next_star for this level and difficulty ({} at all stars).
## finished_before: whether this level was ever finished on this difficulty.
## retry_key, level_key: the names to show; "" shows the player's own bindings
## on the device in use (restart_names), and follows a change of device.
func show_failure(fraction: float, next: Dictionary, finished_before: bool, retry_key: String, level_key: String, splits: Array = [], best_time := INF, saved := 0) -> void:
	var done := roundi(clampf(fraction, 0.0, 1.0) * 100.0)
	if next.is_empty():
		line.text = "%d%% of the way.  Every star is yours." % done
		if best_time < INF:
			line.text = "%d%% of the way.  All stars!  Beat %s" % [done, Ui.time_text(best_time)]
	elif not finished_before:
		line.text = "%d%% of the way to your first star." % done
	else:
		line.text = "%d%% of the way.  Best is %.2f s off %s." % [done, float(next.seconds), Ui.star_words(int(next.stars))]
	_shown = [retry_key, level_key, splits, saved]
	_restart_line(retry_key, level_key, splits, saved)
	visible = true
	relayout()
