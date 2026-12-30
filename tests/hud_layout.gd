## HUD layout test: every in-run HUD element shown at once with the longest
## realistic text (a two-line subtitle, three stacked call-outs, the death
## banner with the retry strip or the finish with the result line, the hint
## or a teaching prompt (src/teach.gd, the longest wording on either device),
## all three ability tiles cooling, the effects line, the split, AUTOMATED
## RUN, a hit warning in each of the five threat slots), at 16:9 (1280x720, 1920x1080, 2560x1440), 16:10 (1680x1050,
## 1920x1200), ultrawide (2560x1080, 3440x1440) and 32:9 (5120x1440), each at
## UI scale 0.8, 1.0 and 1.3, and the canvas sizes those become in the game. For each, the rectangle each element draws:
##   - no two intersect;
##   - none leaves the screen;
##   - none enters the middle of the view (HudLayout's centre box round the
##     crosshair) or the hands' band (HudLayout's hands box);
##   - none wanted more room than its slot (so nothing was cut).
## Then: the double-jump cue flanks the crosshair; every bearing takes the
## threat slot it should and its chevron points the way (out to its side, or
## down behind, left or right of the centre as the threat is); the Trick call-outs,
## Subtitles, Subtitle size and HUD scale settings do what they say (the
## combinations again at subtitle size 1.6 and 1.3); the blocks beside the
## hands' band (speed, tiles and effects, call-outs) yield to a hand that rises
## over them (the real hands at the gestures that lift them highest, and a
## stand-in outline), and nothing else does; the real hands in every state
## they stay in are over no threat slot. The elements are the
## real ones (Hud, LevelHud, AbilityHud, the narrator's SubtitlePlate,
## DeathStrip) in a SubViewport of each size. Nothing waits on a clock.
extends SceneTree

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1680, 1050),
	Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(5120, 1440),
	# What the HUD's canvas is in the game (stretch mode canvas_items, aspect
	# expand, 1280x720 base): 16:9 at any resolution is 1280x720, 16:10 is
	# 1280x800, 21:9 is 1706x720 or 1720x720, 32:9 is 2560x720.
	Vector2i(1280, 800), Vector2i(1706, 720), Vector2i(1720, 720), Vector2i(2560, 720)]
const SCALES := [0.8, 1.0, 1.3]
const SCENARIOS := ["death", "finish", "ready", "track", "saved", "brutal", "prompt"]
## The game's own hint before the first move (src/game.gd), the longest one.
## One bearing for each threat slot: ahead-left, behind-left, behind (a little right), behind-right, ahead-right.
const ALL_THREATS: Array[float] = [-1.3, -2.1, 3.0, 2.1, 1.3]
const READY_HINT := "Move to start.   WASD run   Space jump (again in the air: double jump; at a truck's side: wall kick)   Ctrl or C slide   R retry   Backspace restart the run   Esc settings"

var check := Check.new("hud_layout")
var vp: SubViewport
var holder: Node
var hud: Hud
var ability: AbilityHud
var level: LevelHud
var narrator: Narrator
var strip: DeathStrip
var subtitle := ""
var subtitle_size := 1.0              # the Subtitle size setting the combinations run at

func _initialize() -> void:
	await process_frame
	Controls.install()                    # the bindings the prompts and the tiles name
	vp = SubViewport.new()
	vp.disable_3d = true
	vp.size = Vector2i(1280, 720)
	root.add_child(vp)
	# A stand-in for the run: the HUD reads its settings from here.
	var script := GDScript.new()
	script.source_code = "extends Node\nvar settings: GameSettings\nvar hands: Object\n"
	script.reload()
	holder = script.new()
	holder.set("settings", GameSettings.new())
	vp.add_child(holder)
	hud = Hud.new()
	holder.add_child(hud)
	ability = AbilityHud.new()
	hud.add_child(ability)
	level = LevelHud.new()
	holder.add_child(level)
	narrator = Narrator.new()
	narrator.manual = true
	holder.add_child(narrator)
	var strip_layer := CanvasLayer.new()
	strip_layer.layer = 15
	holder.add_child(strip_layer)
	strip = DeathStrip.new()
	strip_layer.add_child(strip)
	subtitle = _longest_line()
	check.fact("subtitle", subtitle)
	await process_frame
	var combos := 0
	for size: Vector2i in SIZES:
		for s: float in SCALES:
			HudLayout.scale_override = s
			vp.size = size
			var bad: Array[String] = []
			for scenario: String in SCENARIOS:
				_show(scenario)
				await _settle()
				bad.append_array(_judge(scenario, Vector2(size), s))
				combos += 1
			check.ok("%dx%d at UI scale %.1f: every element in its own place (death, finish, ready, track, saved and brutal)" % [size.x, size.y, s],
				bad.is_empty(), "; ".join(bad.slice(0, 6)))
	check.fact("combinations", combos)
	_threat_checks()
	await _subtitle_size_checks()
	await _settings_checks()
	await _hands_checks()
	check.finish(self)

## The two longest lines said during a run, as one (the broadcast cards are
## not in a run): longer than any single line, so it takes two lines.
func _longest_line() -> String:
	var texts: Array[String] = []
	for id: String in narrator.lines:
		var l: Dictionary = narrator.lines[id]
		if String(l.get("category", "")) != "card":
			texts.append(String(l.text))
	texts.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length() or (a.length() == b.length() and a < b))
	return texts[0] + " " + texts[1]

func _settle() -> void:
	for i in 2:
		await process_frame
	for b in _boxes():
		b.relayout()

func _boxes() -> Array[HudBox]:
	var out: Array[HudBox] = []
	out.append_array(hud.boxes())
	out.append_array(level.boxes())
	out.append(narrator.plate)
	out.append(strip)
	return out

## Everything shown at once, worst case first.
func _show(scenario: String) -> void:
	hud.clear_attempt()
	level.clear()
	strip.visible = false
	if not level.is_in_group("level_hud"):
		level.add_to_group("level_hud")
	level.visible = true
	hud.show_run(83.45, 14.2, 39.5, 4, "Double Decker", true, "Custom")
	hud.set_score_flow(4, 5)
	hud.show_checkpoints(2, 3)
	if scenario == "brutal":
		hud.show_checkpoints(0, 0, true)
	else:
		hud.show_split(2, 61.87, 0.44)
	hud.set_double_jump(false, true)
	hud.show_state("", READY_HINT if scenario in ["ready", "track"] else "R retry   Backspace restart the run   Esc settings")
	hud.show_prompt([])
	level.show_score(148705, 4, 17, 20, {"stars": 3, "seconds_left": 12.4})
	level.show_trick("wreck_surf", 1000, 5)
	level.show_trick("slide_jump", 250, 5)
	level.show_trick("long_jump", 850, 5)
	narrator._show_subtitle("dispatch" if scenario == "finish" else "spectator", subtitle, narrator.time + 30.0)
	ability.tiles = {
		"ability": {"id": "spring_heels", "title": "Spring Heels", "state": "cooling", "left": 3.8, "total": 6.0, "charges": 0, "max_charges": 0},
		"tool": {"id": "pulse_launcher", "title": "Pulse Launcher", "state": "spent", "left": 2.4, "total": 4.0, "charges": 0, "max_charges": 3},
		"pickup": {"id": "coin_magnet", "title": "Coin Magnet", "state": "cooling", "left": 9.8, "total": 10.0, "charges": 0, "max_charges": 0},
	}
	ability.effects_text = "SLOW MOTION 2.3   COIN MAGNET 9.8   SHIELD 5.1"
	match scenario:
		"death":
			hud.show_death("CRUSHED", "thrown by a wrecked tanker")
			strip.show_failure(0.62, {"stars": 3, "seconds": 12.42}, true, "R", "Backspace", [16.4, 22.5, 61.87], INF, 2)
		"finish":
			hud.show_finish(83.45, 84.12, "Custom")
			level.show_result({"stars": 3, "score": 148705, "rank": "S", "coins": range(17), "coins_in_level": 20, "automated": true}, {"new_best_time": true})
		"prompt":
			# A run under way in the first level with the longest teaching
			# prompt up (with a hint behind it, which steps aside).
			hud.show_prompt(_longest_prompt())
		"track":
			# A track run: no level HUD (and no coins: coins are a level's only).
			level.remove_from_group("level_hud")
			level.visible = false
	# A hit warning in every slot at once (a death clears them in the game; here they stay, the worst case).
	hud.show_threats(ALL_THREATS)

func _expected(scenario: String) -> Array[String]:
	var e: Array[String] = ["clock", "speed", "cue_left", "cue_right", "subtitle", "tile_ability", "tile_tool", "tile_pickup", "effects"]
	e.append_array(HudLayout.THREATS)
	match scenario:
		"saved":
			e.append_array(["banner", "score", "callouts"])
		"brutal":
			e.append_array(["score", "callouts"])
		"death":
			e.append_array(["banner", "notice:strip", "score", "callouts"])
		"finish":
			e.append_array(["banner", "notice:result", "score", "callouts"])
		"ready":
			e.append_array(["notice:hint", "score", "callouts"])
		"track":
			e.append_array(["notice:hint"])
		"prompt":
			e.append_array(["notice:prompt", "score", "callouts"])
	return e

## The teaching prompt with the most text, over both devices' wordings.
func _longest_prompt() -> Array:
	var best: Array = []
	var best_len := -1
	for device: String in [InputGlyphs.KBM, InputGlyphs.PAD]:
		var was := InputGlyphs.device
		InputGlyphs.device = device
		for move: String in Teach.LINES:
			var line: Array = Teach.LINES[move]
			var parts := Teach.parts(InputGlyphs.text(String(line[0]), String(line[1])))
			var n := 0
			for p: Array in parts:
				n += String(p[0]).length()
			if n > best_len:
				best_len = n
				best = parts
		InputGlyphs.device = was
	return best

## What is on screen: name -> Rect2, and the boxes that wanted more room.
func _rects() -> Array:
	var rects := {}
	var cut: Array[String] = []
	var named := {hud.clock: "clock", hud.speed_box: "speed", hud.banner: "banner", hud.hint_box: "notice:hint", hud.prompt_box: "notice:prompt", hud.cue_left: "cue_left",
		hud.cue_right: "cue_right", level.score_box: "score", level.callouts: "callouts", level.result_box: "notice:result",
		level.subtitle: "subtitle", narrator.plate: "subtitle", strip: "notice:strip"}
	for b in _boxes():
		if b.showing():
			rects[named[b]] = b.get_global_rect()
			if b.overflow != Vector2.ZERO:
				cut.append("%s wanted %s more" % [named[b], b.overflow])
	var f := HudLayout.frame(Vector2(vp.size), HudLayout.scale_for(ability))
	if ability.effects_text != "":
		for l in ability._effects_lines(f):
			if HudLayout.text_width(l, ability._effects_size(f), HudLayout.bold()) > (f.effects as Rect2).size.x - 20.0 * float(f.r) + 1.5:
				cut.append("effects line cut")
	var ad := ability.drawn()
	for k: String in ad:
		rects[k] = ad[k]
	var td: Dictionary = hud._threats.drawn()
	for k: String in td:
		rects[k] = td[k]
	return [rects, cut]

func _judge(scenario: String, size: Vector2, s: float) -> Array[String]:
	var bad: Array[String] = []
	var got: Array = _rects()
	var rects: Dictionary = got[0]
	for c: String in got[1]:
		bad.append("%s: %s" % [scenario, c])
	for want in _expected(scenario):
		if not rects.has(want):
			bad.append("%s: %s is not shown" % [scenario, want])
	var f := HudLayout.frame(size, s)
	var screen := Rect2(Vector2.ZERO, size)
	var names := rects.keys()
	for i in names.size():
		var a: Rect2 = rects[names[i]]
		if not screen.encloses(a):
			bad.append("%s: %s %s leaves the screen" % [scenario, names[i], a])
		if a.intersects(f.centre):
			bad.append("%s: %s %s enters the middle %s" % [scenario, names[i], a, f.centre])
		if a.intersects(f.hands):
			bad.append("%s: %s %s enters the hands' band %s" % [scenario, names[i], a, f.hands])
		for j in range(i + 1, names.size()):
			if a.intersects(rects[names[j]]):
				bad.append("%s: %s %s overlaps %s %s" % [scenario, names[i], a, names[j], rects[names[j]]])
	if subtitle_size == 1.0 and rects.has("subtitle") and narrator.plate.showing() and (narrator.plate._lines.size() != 2 or narrator.plate.pages > 2):
		bad.append("%s: the subtitle shows %d lines in %d pages (want two lines a page)" % [scenario, narrator.plate._lines.size(), narrator.plate.pages])
	if subtitle_size != 1.0 and rects.has("subtitle") and narrator.plate.showing() and narrator.plate._lines.size() != narrator.plate.lines_per_page:
		bad.append("%s: the subtitle's first page shows %d lines (its pages are %d lines)" % [scenario, narrator.plate._lines.size(), narrator.plate.lines_per_page])
	# The double-jump cue is near the crosshair: at its height, within 0.4 H across.
	for side: String in ["cue_left", "cue_right"]:
		if rects.has(side):
			var c := (rects[side] as Rect2).get_center()
			if absf(c.y - size.y * 0.5) > 2.0 or absf(c.x - size.x * 0.5) > 0.4 * size.y:
				bad.append("%s: the double-jump cue %s is not beside the crosshair" % [scenario, side])
	if size == Vector2(1280, 720) and is_equal_approx(s, 1.0) and scenario == "death" and subtitle_size == 1.0:
		check.fact("subtitle_lines_per_page", narrator.plate._lines.size())
		check.fact("subtitle_pages", narrator.plate.pages)
		check.fact("rects_1280x720", JSON.stringify(rects.keys()))
	return bad

## Each bearing in its slot, and its chevron pointing the way: out to its
## side beside the middle, down in the rear strip, and in the rear strip left
## or right of the centre line as the threat is behind-left or behind-right.
func _threat_checks() -> void:
	var size := Vector2(1280, 720)
	var f := HudLayout.frame(size, 1.0)
	var bad: Array[String] = []
	for deg in range(-180, 181, 5):
		var a := deg_to_rad(float(deg))
		var slot := HudLayout.threat_slot(a)
		var want := "threat_rear" if absf(deg) >= 150 else "threat_%s_%s" % ["left" if deg < 0 else "right", "ahead" if absi(deg) < 90 else "behind"]
		var bearings: Array[float] = [a]
		var m: Dictionary = Hud.ThreatMarks.layout(bearings, size, 1.0)
		if slot != want or not m.has(want):
			bad.append("%d° took %s (want %s)" % [deg, slot, want])
			continue
		var mark: Dictionary = m[want]
		var dir: Vector2 = mark.dir
		var way := Vector2(-1.0 if deg < 0 else 1.0, 0.0) if want != "threat_rear" else Vector2.DOWN
		if dir.dot(way) < 0.99:
			bad.append("%d° points %s" % [deg, dir])
		if not (f[want] as Rect2).grow(0.01).encloses(mark.rect):
			bad.append("%d° leaves its slot: %s in %s" % [deg, mark.rect, f[want]])
		if want == "threat_rear" and absi(deg) < 180 and signf((mark.tip as Vector2).x - size.x * 0.5) != signf(float(deg)):
			bad.append("%d° is drawn on the wrong side of the centre line (x %.1f)" % [deg, (mark.tip as Vector2).x])
	check.ok("hit warnings: every bearing (5° steps) takes its slot and its chevron points the way, inside the slot", bad.is_empty(), "; ".join(bad.slice(0, 6)))
	var rear: Rect2 = f.threat_rear
	check.ok("hit warnings: the rear strip is under the middle of the view and above the hands' line, on the centre line",
		rear.position.y >= (f.centre as Rect2).end.y and rear.end.y <= (f.hands as Rect2).position.y and absf(rear.get_center().x - size.x * 0.5) < 0.5 and rear.size.y >= 0.025 * size.y,
		"%s (middle ends %.1f, hands from %.1f)" % [rear, (f.centre as Rect2).end.y, (f.hands as Rect2).position.y])
	check.fact("threat chevrons at 1280x720, scale 1", JSON.stringify(Hud.ThreatMarks.layout(ALL_THREATS, size, 1.0).keys().map(func(k: String) -> String: return "%s %s" % [k, Hud.ThreatMarks.layout(ALL_THREATS, size, 1.0)[k].rect])))

## The Subtitle size setting at its largest (1.6) and a middle size (1.3):
## every combination again with everything in its own place and nothing cut,
## the type that much larger, two lines a page where the room above the middle
## allows it and one line a page where it does not.
func _subtitle_size_checks() -> void:
	var st: GameSettings = holder.get("settings")
	HudLayout.scale_override = 1.0
	vp.size = Vector2i(1920, 1080)
	_show("death")
	await _settle()
	var normal_h := narrator.plate._line_h()
	var normal_rect := narrator.plate.get_global_rect()
	for size_setting: float in [1.6, 1.3]:
		st.set_value("subtitle_size", size_setting)
		subtitle_size = size_setting
		_show("death")
		await _settle()
		if is_equal_approx(size_setting, 1.6):
			check.ok("Subtitle size 160 %: the subtitle's type is 1.6 times as large and its plate taller (1920x1080, HUD scale 1)",
				absf(narrator.plate._line_h() / normal_h - 1.6) < 0.08 and narrator.plate.get_global_rect().size.y > normal_rect.size.y,
				"line %.1f -> %.1f, plate %s -> %s" % [normal_h, narrator.plate._line_h(), normal_rect.size, narrator.plate.get_global_rect().size])
		var per_page := {}
		for size: Vector2i in SIZES:
			for s: float in SCALES:
				HudLayout.scale_override = s
				vp.size = size
				var bad: Array[String] = []
				for scenario: String in SCENARIOS:
					_show(scenario)
					await _settle()
					bad.append_array(_judge(scenario, Vector2(size), s))
				var k := "%d" % narrator.plate.lines_per_page
				per_page[k] = int(per_page.get(k, 0)) + 1
				check.ok("subtitle size %d %%, %dx%d at UI scale %.1f: every element in its own place, nothing cut" % [roundi(size_setting * 100.0), size.x, size.y, s],
					bad.is_empty(), "; ".join(bad.slice(0, 6)))
		check.fact("subtitle size %.1f: combinations by lines a page" % size_setting, JSON.stringify(per_page))
	st.set_value("subtitle_size", 1.0)
	subtitle_size = 1.0
	st.set_value("subtitle_size", 9.0)
	check.ok("Subtitle size: clamped to 0.8..1.6", is_equal_approx(st.subtitle_size, GameSettings.SUBTITLE_SIZE_MAX), str(st.subtitle_size))
	st.set_value("subtitle_size", 1.0)
	HudLayout.scale_override = -1.0

## The settings: call-outs off, subtitles off, the scale from the settings.
func _settings_checks() -> void:
	HudLayout.scale_override = -1.0
	vp.size = Vector2i(1920, 1080)
	var st: GameSettings = holder.get("settings")
	_show("ready")
	await _settle()
	var normal := hud.clock.size
	st.set_value("hud_scale", 1.3)
	await _settle()
	check.ok("HUD scale 1.3 from the settings: the clock is 1.3 times as large", absf(hud.clock.size.y / normal.y - 1.3) < 0.08, "%s -> %s" % [normal, hud.clock.size])
	st.set_value("hud_scale", 3.0)
	check.ok("HUD scale: clamped to 0.8..1.3", is_equal_approx(st.hud_scale, GameSettings.HUD_SCALE_MAX), str(st.hud_scale))
	st.set_value("hud_scale", 1.0)
	st.set_value("trick_callouts", false)
	level.clear()
	level.show_trick("hop", 50, 2)
	await _settle()
	check.ok("Trick call-outs off: no call-out shows (the trick still counts)", not level.callouts.showing() and level.trick_text.begins_with("HOP"), level.trick_text)
	st.set_value("trick_callouts", true)
	level.show_trick("hop", 50, 2)
	await _settle()
	check.ok("Trick call-outs on: it shows", level.callouts.showing())
	for i in 5:
		level.show_trick("long_jump", 500 + i, 5)
	await _settle()
	check.ok("call-outs stack three at most, the newest on top", level.callouts.entries.size() == HudLayout.CALLOUTS and int(level.callouts.entries[0].points) == 504)
	# They go after their time (game time, frames' delta).
	for i in 3:
		level._process(LevelHud.TRICK_SECONDS * 0.6)
	await _settle()
	check.ok("call-outs go after %.1f s" % LevelHud.TRICK_SECONDS, not level.callouts.showing())
	st.set_value("subtitles", false)
	narrator.plate.hide_line()
	level.say("spectator", "One hop. Do not fall.")
	await _settle()
	check.ok("Subtitles off: the level's line is not shown (its text is still kept)", not level.subtitle.showing() and level.line_text == "Spectator: One hop. Do not fall.")
	st.set_value("subtitles", true)
	level.say("spectator", "One hop. Do not fall.")
	await _settle()
	check.ok("Subtitles on: it is shown, with the speaker", level.subtitle.showing() and level.subtitle.speaker == "spectator")
	narrator._show_subtitle("dispatch", "Runaway in lane three.", narrator.time + 3.0)
	await _settle()
	check.ok("one subtitle at a time: the narrator's line replaces the level's", narrator.plate.showing() and not level.subtitle.showing())
	# A long line is paged two lines at a time over its time.
	vp.size = Vector2i(1280, 720)
	narrator._show_subtitle("spectator", (subtitle + " ") .repeat(3).strip_edges(), narrator.time + 9.0)
	await _settle()
	var pages := narrator.plate.pages
	narrator.plate._process(8.0)
	await _settle()
	check.ok("a line longer than two lines is shown in pages of two, in turn", pages >= 2 and narrator.plate.page == pages - 1 and narrator.plate._lines.size() <= 2, "pages %d, at %d" % [pages, narrator.plate.page])

## A stand-in for the hands: an outline set by the test (height units, as
## Hands.screen_outline gives it).
class FakeHands extends RefCounted:
	var outline: Array[PackedVector2Array] = []
	func screen_outline() -> Array[PackedVector2Array]:
		return outline
	## A rectangle of the view (pixels) as an outline of `size`'s view.
	func cover(rect: Rect2, size: Vector2) -> void:
		var a := Vector2((rect.position.x - size.x * 0.5) / size.y, rect.position.y / size.y)
		var b := Vector2((rect.end.x - size.x * 0.5) / size.y, rect.end.y / size.y)
		outline = [PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])]

## The blocks beside the hands' band yield to a hand over them.
func _hands_checks() -> void:
	HudLayout.scale_override = 1.0
	var size := Vector2(1280, 720)
	vp.size = Vector2i(size)
	_show("death")
	await _settle()
	var yielding := {"speed": hud.speed_box, "callouts": level.callouts}
	# The real hands at the default field of view (90), every 1/30 s of the
	# clips that lift them highest and of the ordinary ones.
	var view := SubViewport.new()
	view.size = Vector2i(size)
	root.add_child(view)
	var cam := Camera3D.new()
	cam.fov = 90.0
	view.add_child(cam)
	var hands := Hands.new()
	cam.add_child(hands)
	await process_frame
	holder.set("hands", hands)
	var over := {}                     # block -> [clip, time] of the first pose over it
	var ordinary_clear := true
	var states: Array = hands._clips.keys().filter(func(c: String) -> bool: return c != "kill_switch_hold" and (hands._clips[c] as Animation).loop_mode == Animation.LOOP_LINEAR)   # what the hands stay in
	var frame := HudLayout.frame(size, 1.0)
	var threat_slots: Array = HudLayout.THREATS.map(func(k: String) -> Rect2: return frame[k])
	for clip: String in hands._clips:
		var length: float = (hands._clips[clip] as Animation).length
		for k in int(length * 30.0) + 1:
			hands.preview(clip, float(k) / 30.0, 90.0)
			var hit := {"speed": HudLayout.hands_over(hud.speed_box, [hud.speed_box.get_global_rect()]),
				"callouts": HudLayout.hands_over(level.callouts, [level.callouts.get_global_rect()]),
				"tiles": HudLayout.hands_over(ability, ability.drawn().values()),
				"threats": HudLayout.hands_over(hud._threats, threat_slots)}
			for block: String in hit:
				if hit[block]:
					if clip in states:
						ordinary_clear = false
						print("a state over a HUD block: %s at %.2f s over %s" % [clip, float(k) / 30.0, block])
					if not over.has(block):
						over[block] = [clip, float(k) / 30.0]
	check.ok("the hands in every state they stay in (standing, jogging, running, sprinting, in the air, sliding; fov 90, 1280x720) are over no HUD block and no hit-warning slot", ordinary_clear)
	check.fact("blocks a gesture rises over at fov 90 (1280x720, scale 1)", JSON.stringify(over))
	if over.has("speed"):
		hands.preview(String(over.speed[0]), float(over.speed[1]), 90.0)
		hud.speed_box.yield_step(HudLayout.HANDS_FADE_OUT)
		hud.clock.yield_step(HudLayout.HANDS_FADE_OUT)
		check.ok("the real hands at %s %.2f s: the speed block fades to %.1f" % [over.speed[0], over.speed[1], HudLayout.HANDS_FADE],
			is_equal_approx(hud.speed_box.modulate.a, HudLayout.HANDS_FADE), str(hud.speed_box.modulate.a))
	if over.has("tiles"):
		hands.preview(String(over.tiles[0]), float(over.tiles[1]), 90.0)
		ability.yield_step(HudLayout.HANDS_FADE_OUT)
		check.ok("the real hands at %s %.2f s: the tiles fade to %.1f" % [over.tiles[0], over.tiles[1], HudLayout.HANDS_FADE],
			is_equal_approx(ability.modulate.a, HudLayout.HANDS_FADE), str(ability.modulate.a))
	hands.preview("idle", 0.0, 90.0)
	hud.speed_box.yield_step(HudLayout.HANDS_FADE_IN)
	ability.yield_step(HudLayout.HANDS_FADE_IN)
	check.ok("the hands down again: the speed block and the tiles come back in %.2f s" % HudLayout.HANDS_FADE_IN,
		is_equal_approx(hud.speed_box.modulate.a, 1.0) and is_equal_approx(ability.modulate.a, 1.0))
	view.queue_free()
	# A stand-in outline over each block in turn: that block fades, nothing else.
	var fake := FakeHands.new()
	holder.set("hands", fake)
	var all: Array[HudBox] = _boxes()
	var targets := {"speed": hud.speed_box.get_global_rect(), "callouts": level.callouts.get_global_rect(),
		"tile_pickup": (ability.drawn() as Dictionary).tile_pickup, "effects": (ability.drawn() as Dictionary).effects}
	for block: String in targets:
		var rect: Rect2 = targets[block]
		fake.cover(rect.grow(-2.0), size)
		for b in all:
			b.yield_step(HudLayout.HANDS_FADE_OUT * 0.5)
		ability.yield_step(HudLayout.HANDS_FADE_OUT * 0.5)
		var half := {"speed": hud.speed_box.modulate.a, "callouts": level.callouts.modulate.a, "ability": ability.modulate.a}
		for b in all:
			b.yield_step(HudLayout.HANDS_FADE_OUT * 0.5)
		ability.yield_step(HudLayout.HANDS_FADE_OUT * 0.5)
		var faded: Array[String] = []
		for b in all:
			if b.modulate.a < 0.999:
				faded.append(b.slot)
		if ability.modulate.a < 0.999:
			faded.append("ability")
		var want := "ability" if block in ["tile_pickup", "effects"] else block
		var mid: float = half.get(want, 0.0)
		var fully: float = ability.modulate.a if want == "ability" else (yielding[want] as HudBox).modulate.a
		check.ok("a hand over the %s: it fades (half way at half the time, %.1f after %.2f s) and nothing else does" % [block, HudLayout.HANDS_FADE, HudLayout.HANDS_FADE_OUT],
			faded.size() == 1 and faded[0] == want and absf(mid - (1.0 + HudLayout.HANDS_FADE) * 0.5) < 0.01 and is_equal_approx(fully, HudLayout.HANDS_FADE), "faded %s, half %.2f, then %.2f" % [faded, mid, fully])
		fake.outline = []
		for b in all:
			b.yield_step(HudLayout.HANDS_FADE_IN)
		ability.yield_step(HudLayout.HANDS_FADE_IN)
	# The middle of the view and the hands' band are the hands' own: a hand there fades nothing.
	var f := HudLayout.frame(size, 1.0)
	fake.cover((f.hands as Rect2).grow(-1.0), size)
	for b in all:
		b.yield_step(HudLayout.HANDS_FADE_OUT)
	ability.yield_step(HudLayout.HANDS_FADE_OUT)
	var any := ability.modulate.a < 0.999
	for b in all:
		any = any or b.modulate.a < 0.999
	check.ok("a hand anywhere in its own band fades nothing", not any)
	holder.set("hands", null)
