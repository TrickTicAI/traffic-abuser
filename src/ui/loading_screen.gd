## The screen while a level is being built (LevelLoader): the level's code and
## name, one line (the level's idea, or a tip), and a moving indicator, over
## the menus' night backdrop. It is on screen from the first frame drawn after
## START (Retry, Next, Practice) until the level is shown, and takes no input.
## The boot scene (src/ui/boot.gd) shows it too while the menus load.
##
## The indicator is a light running along a lane line, moved every drawn frame
## by the real time since the last one (the engine caps a frame's delta at
## 8 physics steps, which would stall it through a long frame), so it moves
## whenever the game draws at all. It is only a picture: nothing reads it.
class_name LoadingScreen
extends Control

const SPEED := 0.55                    # lane lengths a second

var logo: TextureRect                  # the game's logo instead of a level's title (open_game)
var code: Label
var bar: ColorRect                     # under a level's title (the logo has its own)
var title: Label
var line: Label
var status: Label
var indicator: LoadingIndicator

var _last_usec := 0

func _init() -> void:
	name = "LoadingScreen"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP     # nothing behind it takes a click
	process_mode = Node.PROCESS_MODE_ALWAYS
	Ui.backdrop(self, 0.86)
	var m := Ui.margin(56)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(col)
	logo = Ui.logo(520.0)
	logo.visible = false
	col.add_child(logo)
	code = Ui.label("", 20, Ui.AMBER, true)
	col.add_child(code)
	title = Ui.label("", 52, Ui.INK, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	bar = ColorRect.new()
	bar.color = Ui.AMBER
	bar.custom_minimum_size = Vector2(140, 5)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bar)
	line = Ui.label("", 19, Ui.MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(0, 0)
	col.add_child(line)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	indicator = LoadingIndicator.new()
	indicator.custom_minimum_size = Vector2(420, 18)
	indicator.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(indicator)
	status = Ui.label("BUILDING THE LEVEL", 15, Ui.NEON, true)
	col.add_child(status)
	visible = false

## Show it for the game itself (the boot scene while the menus load): the
## logo, as on the start-up picture before it, and `p_status`.
func open_game(p_status: String) -> void:
	open("", "", "", p_status)
	logo.visible = true
	title.visible = false
	bar.visible = false

## Show it for a level: "1-1", "Clock In", and its one line.
func open(p_code: String, p_title: String, p_line: String, p_status := "BUILDING THE LEVEL") -> void:
	logo.visible = false
	title.visible = true
	bar.visible = true
	code.text = p_code
	code.visible = p_code != ""
	title.text = p_title.to_upper()
	line.text = p_line
	line.visible = p_line != ""
	status.text = p_status
	indicator.phase = 0.0
	indicator.moves = 0
	_last_usec = Time.get_ticks_usec()
	visible = true

func _process(_delta: float) -> void:
	if not visible:
		return
	var now := Time.get_ticks_usec()
	indicator.advance(float(now - _last_usec) / 1000000.0 * SPEED)
	_last_usec = now


## The light running along a lane line: a dim line with dashes, and a bright
## segment with a fading tail that runs left to right and starts again.
class LoadingIndicator:
	extends Control

	var phase := 0.0                   # 0..1 along the line
	var moves := 0                     # how many times it has moved since open()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func advance(by: float) -> void:
		phase = fposmod(phase + maxf(by, 0.0001), 1.0)
		moves += 1
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var mid := size.y * 0.5
		draw_rect(Rect2(0.0, mid - 1.0, w, 2.0), Color(Ui.NEON, 0.18))
		var dash := 26.0
		var x := 0.0
		while x < w:
			draw_rect(Rect2(x, mid - 1.0, dash * 0.5, 2.0), Color(Ui.INK, 0.22))
			x += dash
		var head := 7.0 + phase * (w - 14.0)       # always on the line: a long frame never leaves it empty
		for i in 12:
			var t := float(i) / 12.0
			var at := head - t * 110.0
			var a := (1.0 - t) * 0.9
			var r := Rect2(at - 5.0, mid - 3.0 * (1.0 - t * 0.6), 10.0, 6.0 * (1.0 - t * 0.6))
			if r.end.x > 0.0 and r.position.x < w:
				draw_rect(r.intersection(Rect2(0, 0, w, size.y)), Color(Ui.NEON, a))
		var hr := Rect2(head - 7.0, mid - 5.0, 14.0, 10.0).intersection(Rect2(0, 0, w, size.y))
		if hr.size.x > 0.0:
			draw_rect(hr, Color(Ui.INK, 0.95))
