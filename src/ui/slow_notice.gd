## The browser version's honest answer to a weak computer: while a level is
## played it measures how long frames really take (wall clock, not game time,
## so slow motion does not count), and when the run spends too much of its
## time below 30 frames per second it says once, in a banner over the run,
## that the download version is the better choice on this computer (and, if
## the Low setting is not chosen yet, to try it first).
##
## Only the web build installs it (App._build); tests drive Meter directly and
## the banner through `feed`. Loading, the pause menu and the first seconds of
## every attempt (shaders still preparing) are not measured.
class_name SlowNotice
extends Control

const WARM_UP := 5.0                   # seconds of play ignored after a level starts or resumes
const WINDOW := 10.0                   # seconds of play judged at once
const SLOW_FRAME := 1.0 / 30.0         # a frame longer than this is below 30 fps
const SLOW_SHARE := 0.1                # share of the window's time in slow frames that is too much
const FRAME_CAP := 0.1                 # one hitch counts at most this long
const SHOWN_FOR := 14.0                # seconds the banner stays up

## Judges frame times. Feed it each frame's real duration while play is
## measured; `reset` when play stops (loading, pause, a new attempt).
class Meter:
	extends RefCounted
	var warm := 0.0
	var time := 0.0
	var slow_time := 0.0
	var frames := 0
	## The last full window's frames per second (0 until one is judged).
	var fps := 0.0

	func reset() -> void:
		warm = 0.0
		time = 0.0
		slow_time = 0.0
		frames = 0

	## True when the window just completed was too slow.
	func add(seconds: float) -> bool:
		if warm < WARM_UP:
			warm += seconds
			return false
		var t := minf(seconds, FRAME_CAP)
		time += t
		frames += 1
		if seconds > SLOW_FRAME:
			slow_time += t
		if time < WINDOW:
			return false
		fps = frames / time
		var slow := slow_time / time >= SLOW_SHARE
		time = 0.0
		slow_time = 0.0
		frames = 0
		return slow

var meter := Meter.new()
var app: Node                          # App: screen, is_paused(), is_loading(), settings
var told := false                      # shown once per session for this quality setting
var _told_quality := ""
var _box: PanelContainer
var _text: Label
var _left := 0.0
var _last_usec := 0

static func attach(p_app: Node, layer: CanvasLayer) -> SlowNotice:
	var n := SlowNotice.new()
	n.app = p_app
	layer.add_child(n)
	return n

func _init() -> void:
	name = "SlowNotice"
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = Ui.panel(Vector2(760, 0), Color(Ui.NIGHT, 0.94), Ui.AMBER, 18)
	_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.offset_top = 92
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_box.add_child(col)
	col.add_child(Ui.label("THIS COMPUTER IS SLOW FOR THE BROWSER VERSION", 20, Ui.AMBER, true))
	_text = Ui.label("", 18, Ui.INK)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(720, 0)
	col.add_child(_text)
	_box.visible = false

func quality() -> String:
	var s: Variant = app.get("settings") if app else null
	return String(s.look_quality) if s else "low"

## Whether the run is in play right now (not loading, paused, in a menu or
## on the death strip or results: a run that is under way).
func measuring() -> bool:
	if app == null or app.get("screen") != "run" or app.is_paused() or app.is_loading():
		return false
	var game: Variant = app.get("game")
	return game != null and int(game.get("state")) == Game.State.RUNNING

func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	var seconds := (now - _last_usec) / 1e6 if _last_usec else 0.0
	_last_usec = now
	if _box.visible:
		_left -= seconds
		if _left <= 0.0:
			_box.visible = false
	if not measuring():
		meter.reset()
		return
	feed(seconds)

## One frame of play lasting `seconds` (wall clock).
func feed(seconds: float) -> void:
	if quality() != _told_quality:
		told = false
	if meter.add(seconds) and not told:
		show_notice(meter.fps)

func show_notice(fps: float) -> void:
	told = true
	_told_quality = quality()
	# Not the average (`fps`, kept for the log): a computer averaging 45 can
	# still stutter below 30 a tenth of the time, which is what is judged.
	print("TA_SLOW_NOTICE %s %.1f" % [quality(), fps])
	if quality() == "low":
		_text.text = "The game often drops below 30 frames per second here, even on the Low setting. " + \
			"The download version for Windows or Linux is the better choice on this computer: it runs much faster."
	else:
		_text.text = "The game often drops below 30 frames per second here. Choose Low in Settings, Video first. " + \
			"If it stays slow, the download version for Windows or Linux is the better choice: it runs much faster."
	_box.visible = true
	_left = SHOWN_FOR
