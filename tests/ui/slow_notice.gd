## The browser version's slow-computer notice (SlowNotice): fed recorded frame
## patterns, never the clock. A steady 60 fps or 1x-browser profile never
## shows it; the 3x-slowed browser profile measured (mean
## about 40 fps, a fifth of the time below 30) shows it once, naming the
## download version, and suggests Low first when Low is not chosen. Warm-up
## frames (shaders preparing) and single long hitches do not trigger it.
extends SceneTree

var check := Check.new("ui/slow_notice")

class FakeGame:
	extends RefCounted
	var state := Game.State.RUNNING

class FakeApp:
	extends Node
	var settings := {"look_quality": "low"}
	var screen := "run"
	var game: Variant = FakeGame.new()
	var paused := false
	func is_paused() -> bool:
		return paused
	func is_loading() -> bool:
		return false

func _initialize() -> void:
	meter_patterns()
	await banner()
	check.finish(self)

## Feed `seconds` of a repeating frame pattern; true when any window was slow.
func play(m: SlowNotice.Meter, pattern: Array, seconds: float) -> bool:
	var slow := false
	var t := 0.0
	var i := 0
	while t < seconds:
		var f: float = pattern[i % pattern.size()]
		slow = m.add(f) or slow
		t += f
		i += 1
	return slow

func meter_patterns() -> void:
	var m := SlowNotice.Meter.new()
	check.ok("a steady 60 fps run is never slow", not play(m, [1.0 / 60.0], 60.0))
	m.reset()
	# 1x browser on the GTX 1060 lab machine: 60 fps with a 1% low near 35 fps.
	var quick := []
	for k in 99:
		quick.append(1.0 / 60.0)
	quick.append(1.0 / 35.0)
	check.ok("the 1x browser profile is not slow", not play(m, quick, 60.0))
	m.reset()
	# 3x slowed: mostly 45-48 fps, one 22 fps frame in ten (a fifth of the time).
	var heavy := [0.021, 0.021, 0.022, 0.021, 0.022, 0.021, 0.021, 0.021, 0.045, 0.021]
	check.ok("the 3x-slowed browser profile is slow", play(m, heavy, 30.0))
	check.close("its frame rate is reported", m.fps, 10.0 / heavy.reduce(func(a: float, b: float) -> float: return a + b, 0.0), 1.0)
	m.reset()
	check.ok("slow frames inside the warm-up are ignored", not play(m, [0.08], SlowNotice.WARM_UP - 0.1))
	m.reset()
	var hitch := []
	for k in 400:
		hitch.append(1.0 / 60.0)
	hitch.append(2.5)
	for k in 1200:
		hitch.append(1.0 / 60.0)
	check.ok("one long hitch in a fast run is not slow", not play(m, hitch, 25.0))

func banner() -> void:
	var app := FakeApp.new()
	root.add_child(app)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var n := SlowNotice.attach(app, layer)
	n.set_process(false)
	await process_frame
	for k in 2000:
		n.feed(1.0 / 60.0)
	check.ok("no banner at 60 fps", not n._box.visible)
	for k in 2000:
		n.feed(0.05)
	check.ok("the banner shows on a slow run", n._box.visible)
	check.ok("on Low it names the download version", "download version" in n._text.text and "even on the Low setting" in n._text.text, n._text.text)
	n._box.visible = false
	for k in 2000:
		n.feed(0.05)
	check.ok("it is shown once for a setting", not n._box.visible)
	app.settings.look_quality = "high"
	for k in 2000:
		n.feed(0.05)
	check.ok("a changed setting may show it again", n._box.visible)
	check.ok("above Low it suggests Low first", "Choose Low" in n._text.text and "download version" in n._text.text, n._text.text)
	check.ok("it does not quote an average frame rate", not "about" in n._text.text and "below 30" in n._text.text, n._text.text)
	check.ok("a running attempt is measured", n.measuring())
	for state in [Game.State.READY, Game.State.DEAD, Game.State.FINISHED]:
		app.game.state = state
		check.ok("not measured in state %d (before the first move, death strip, results)" % state, not n.measuring())
	app.game.state = Game.State.RUNNING
	app.paused = true
	check.ok("not measured while paused", not n.measuring())
	app.paused = false
	app.screen = "levels"
	check.ok("not measured in the menus", not n.measuring())
	app.queue_free()
	layer.queue_free()
