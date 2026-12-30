## The level's part of the HUD, in the slots of HudLayout's frame:
##   score     (top right)  the score, the stars the clock still allows with
##                          the seconds left before the next one goes, and
##                          the coins found
##   callouts  (left of the middle of the view, at about the crosshair's
##                          height)  the tricks as they pay: the newest on
##                          top, at most three, each for TRICK_SECONDS; the
##                          "Trick call-outs" setting turns them off
##   notice    (top centre) the result line at the finish
##   subtitle  (top centre) the level's narrated lines (a SubtitlePlate,
##                          like the narrator's; the Subtitles setting hides it)
## The Flow meter and the multiplier are drawn by the game's HUD (Hud's speed
## block, set_score_flow), beside the speed. The *_text fields hold what is
## shown, for tests.
class_name LevelHud
extends CanvasLayer

const TRICK_SECONDS := 1.6
const LINE_SECONDS := 4.0
const FADE_SECONDS := 0.3

## Top right: score, stars, coins.
class ScoreBox extends HudBox:
	var score := ""
	var stars := 0
	var star_note := ""               # "12.4 s" before the next star goes ("" when none can)
	var coins := ""
	func _init() -> void:
		super("score", END, START)
	func _stars_w() -> float:
		return 3.0 * 16.0 * r + (6.0 * r + HudLayout.text_width(star_note, px(12)) if star_note != "" else 0.0)
	func _coins_w() -> float:
		return 16.0 * r + HudLayout.text_width(coins, px(14), HudLayout.bold())
	func measure() -> Vector2:
		if score == "":
			return Vector2.ZERO
		var w := maxf(HudLayout.text_width(score, px(30), HudLayout.digits()), maxf(_stars_w(), _coins_w()))
		var h := HudLayout.line_height(px(30), HudLayout.digits()) + 2.0 * maxf(18.0 * r, HudLayout.line_height(px(14), HudLayout.bold()))
		return Vector2(w + 22.0 * r, h + 10.0 * r)
	func _paint() -> void:
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), HudLayout.NEON, "right", r)
		var right := size.x - 13.0 * r
		var y := 4.0 * r
		var sw := HudLayout.text_width(score, px(30), HudLayout.digits())
		HudLayout.draw_text(self, Vector2(right - sw, y), score, px(30), HudLayout.INK, HudLayout.digits())
		y += HudLayout.line_height(px(30), HudLayout.digits())
		var row := maxf(18.0 * r, HudLayout.line_height(px(14), HudLayout.bold()))
		# Stars: filled for the ones the clock still allows.
		var x := right - _stars_w()
		for i in 3:
			_star(Vector2(x + 8.0 * r + 16.0 * r * i, y + row * 0.5), 6.5 * r, i < stars)
		if star_note != "":
			var nw := HudLayout.text_width(star_note, px(12))
			HudLayout.draw_text(self, Vector2(right - nw, y + (row - HudLayout.line_height(px(12))) * 0.5), star_note, px(12), HudLayout.MUTED)
		y += row
		# Coins.
		var cw := HudLayout.text_width(coins, px(14), HudLayout.bold())
		draw_circle(Vector2(right - cw - 10.0 * r, y + row * 0.5), 5.5 * r, HudLayout.GOLD)
		draw_circle(Vector2(right - cw - 10.0 * r, y + row * 0.5), 2.5 * r, Color(0.55, 0.38, 0.05))
		HudLayout.draw_text(self, Vector2(right - cw, y + (row - HudLayout.line_height(px(14), HudLayout.bold())) * 0.5), coins, px(14), HudLayout.INK, HudLayout.bold())
	func _star(c: Vector2, radius: float, filled: bool) -> void:
		var pts := PackedVector2Array()
		for k in 10:
			var a := -PI * 0.5 + PI * 0.2 * k
			pts.append(c + Vector2(cos(a), sin(a)) * (radius if k % 2 == 0 else radius * 0.45))
		if filled:
			draw_colored_polygon(pts, HudLayout.GOLD)
		else:
			pts.append(pts[0])
			draw_polyline(pts, Color(HudLayout.MUTED, 0.7), maxf(1.0, r), true)

## Left of the middle: the trick call-outs, newest on top.
class CalloutBox extends HudBox:
	var entries: Array[Dictionary] = []   # {name, points, multiplier, age}, newest first
	func _init() -> void:
		super("callouts", END, MIDDLE)
		yields_to_hands = true
	func _w(e: Dictionary) -> float:
		var w := HudLayout.text_width(String(e.name), px(16), HudLayout.bold()) + 8.0 * r + HudLayout.text_width("+%d" % int(e.points), px(16), HudLayout.digits())
		if int(e.multiplier) > 1:
			w += 6.0 * r + HudLayout.text_width("×%d" % int(e.multiplier), px(13), HudLayout.bold())
		return w + 20.0 * r
	func measure() -> Vector2:
		if entries.is_empty():
			return Vector2.ZERO
		var w := 0.0
		for e in entries:
			w = maxf(w, _w(e))
		return Vector2(w, HudLayout.CALLOUT_H * r * entries.size())
	func _paint() -> void:
		var row := HudLayout.CALLOUT_H * r
		for i in entries.size():
			var e := entries[i]
			var alpha := clampf((TRICK_SECONDS - float(e.age)) / FADE_SECONDS, 0.0, 1.0) * (1.0 if i == 0 else 0.8)
			var w := minf(_w(e), size.x)
			var plate := Rect2(Vector2(size.x - w, i * row + 2.0 * r), Vector2(w, row - 4.0 * r))
			HudLayout.draw_plate(self, plate, HudLayout.SODIUM, "right", r, alpha)
			var y := plate.position.y + (plate.size.y - HudLayout.line_height(px(16), HudLayout.bold())) * 0.5
			var x := plate.position.x + 9.0 * r
			x += HudLayout.draw_text(self, Vector2(x, y), String(e.name), px(16), Color(HudLayout.INK, alpha), HudLayout.bold(), w - 20.0 * r) + 8.0 * r
			x += HudLayout.draw_text(self, Vector2(x, y), "+%d" % int(e.points), px(16), Color(HudLayout.SODIUM, alpha), HudLayout.digits())
			if int(e.multiplier) > 1:
				HudLayout.draw_text(self, Vector2(x + 6.0 * r, y + 2.0 * r), "×%d" % int(e.multiplier), px(13), Color(HudLayout.NEON, alpha), HudLayout.bold())

## Top centre: the result at the finish, in two lines: the score, rank and
## coins, then what was special about it.
class ResultBox extends HudBox:
	var text := ""                    # the first line
	var extra := ""                   # the second ("" for none)
	func _init() -> void:
		super("notice", MIDDLE, START)
		add_to_group("hud_notice")
	func _lines() -> Array[String]:
		var out: Array[String] = [text]
		if extra != "":
			out.append(extra)
		return out
	func measure() -> Vector2:
		if text == "":
			return Vector2.ZERO
		var w := 0.0
		for l in _lines():
			w = maxf(w, HudLayout.text_width(l, px(14), HudLayout.bold()))
		return Vector2(w + 24.0 * r, _lines().size() * HudLayout.line_height(px(14), HudLayout.bold()) + 10.0 * r)
	func showing() -> bool:
		return text != "" and super()
	func holds_notice() -> bool:
		return text != "" and is_visible_in_tree()
	func _paint() -> void:
		HudLayout.draw_plate(self, Rect2(Vector2.ZERO, size), HudLayout.GOLD, "bottom", r)
		var lh := HudLayout.line_height(px(14), HudLayout.bold())
		var lines := _lines()
		for i in lines.size():
			var lw := minf(HudLayout.text_width(lines[i], px(14), HudLayout.bold()), size.x - 24.0 * r)
			HudLayout.draw_text(self, Vector2((size.x - lw) * 0.5, 5.0 * r + i * lh), lines[i], px(14), HudLayout.GOLD if i == 0 else HudLayout.INK, HudLayout.bold(), size.x - 24.0 * r)

var score_text := ""
var flow_text := ""
var stars_text := ""
var coins_text := ""
var trick_text := ""
var line_text := ""
var result_text := ""

var score_box: ScoreBox
var callouts: CalloutBox
var result_box: ResultBox
var subtitle: SubtitlePlate
var _line_left := 0.0
var _trick_left := 0.0

func _init() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("level_hud")
	score_box = ScoreBox.new()
	callouts = CalloutBox.new()
	result_box = ResultBox.new()
	subtitle = SubtitlePlate.new()
	for b: HudBox in [score_box, callouts, result_box, subtitle]:
		add_child(b)

## The HUD elements of this layer (tests read their drawn() rectangles).
func boxes() -> Array[HudBox]:
	return [score_box, callouts, result_box, subtitle]

## The running numbers. `stars`: {stars, seconds_left} from LevelScore.stars_now().
func show_score(score: int, flow: int, coins: int, coins_in_level: int, stars: Dictionary) -> void:
	score_text = "%s" % _thousands(score)
	flow_text = "FLOW %s  x%d" % ["#".repeat(flow) + "-".repeat(LevelScore.FLOW_MAX - flow), 1 + flow]
	coins_text = "COINS %d/%d" % [coins, coins_in_level]
	var n := int(stars.stars)
	stars_text = "STARS %s" % ("*".repeat(n) + ".".repeat(3 - n))
	score_box.star_note = ""
	if is_finite(float(stars.seconds_left)):
		stars_text += "  %.1f s left" % maxf(float(stars.seconds_left), 0.0)
		score_box.star_note = "%.1f s left" % maxf(float(stars.seconds_left), 0.0)
	score_box.score = score_text
	score_box.stars = n
	score_box.coins = "%d/%d" % [coins, coins_in_level]
	var hud := _game_hud()
	if hud != null:
		hud.set_score_flow(flow, 1 + flow)

func show_trick(trick_name: String, points: int, multiplier: int) -> void:
	var title := String(LevelScore.TITLES.get(trick_name, trick_name.to_upper()))
	trick_text = "%s  +%d%s" % [title, points, "  (x%d)" % multiplier if multiplier > 1 else ""]
	_trick_left = TRICK_SECONDS
	if not bool(HudLayout.setting(self, "trick_callouts", true)):
		return
	# Repeated gestures paid together on one landing share a row.
	if trick_name in LevelScore.MOVES and not callouts.entries.is_empty():
		var last: Dictionary = callouts.entries.front()
		if last.age == 0.0 and last.get("move") == trick_name:
			last.count += 1
			last.name = "%s ×%d" % [title, last.count]
			last.points += points
			trick_text = "%s  +%d" % [last.name, last.points]
			return
	callouts.entries.push_front({"name": title, "points": points, "multiplier": multiplier, "age": 0.0, "move": trick_name, "count": 1})
	if callouts.entries.size() > HudLayout.CALLOUTS:
		callouts.entries.resize(HudLayout.CALLOUTS)

## The narrator's line as a subtitle.
func say(speaker: String, text: String) -> void:
	line_text = "%s: %s" % [speaker.capitalize(), text]
	_line_left = LINE_SECONDS
	if bool(HudLayout.setting(self, "subtitles", true)):
		subtitle.show_line(speaker, text, LINE_SECONDS)

## The run as Progress.record_run() takes it, and what that returned ({} for a run that was not saved).
func show_result(run: Dictionary, result: Dictionary) -> void:
	var n := int(run.stars)
	var parts: Array[String] = ["%s  SCORE %s" % ["*".repeat(n) + ".".repeat(3 - n), _thousands(int(run.score))]]
	if String(run.rank) != "":
		parts.append("RANK %s" % run.rank)
	parts.append("COINS %d/%d" % [(run.coins as Array).size(), int(run.coins_in_level)])
	if bool(result.get("new_best_time", false)):
		parts.append("NEW BEST TIME")
	if bool(run.get("automated", false)):
		parts.append("AUTOMATED RUN (not saved)")
	result_text = "   ".join(parts)
	var first := "%s   %s" % ["★".repeat(n) + "☆".repeat(3 - n), _thousands(int(run.score))]
	if String(run.rank) != "":
		first += "   RANK %s" % run.rank
	first += "   COINS %d/%d" % [(run.coins as Array).size(), int(run.coins_in_level)]
	var second: Array[String] = []
	if bool(result.get("new_best_time", false)):
		second.append("NEW BEST TIME")
	if bool(run.get("automated", false)):
		second.append("AUTOMATED, NOT SAVED")
	result_box.text = first
	result_box.extra = "  ·  ".join(second)

func clear() -> void:
	trick_text = ""
	line_text = ""
	result_text = ""
	callouts.entries.clear()
	result_box.text = ""
	result_box.extra = ""
	if subtitle.text != "":
		subtitle.hide_line()

func _process(dt: float) -> void:
	for e in callouts.entries:
		e.age = float(e.age) + dt
	while not callouts.entries.is_empty() and float(callouts.entries.back().age) >= TRICK_SECONDS:
		callouts.entries.pop_back()
	if _trick_left > 0.0:
		_trick_left -= dt
		if _trick_left <= 0.0:
			trick_text = ""
	if _line_left > 0.0:
		_line_left -= dt
		if _line_left <= 0.0:
			line_text = ""
			if subtitle.text != "":
				subtitle.hide_line()

## The game's HUD, where the Flow meter is.
func _game_hud() -> Hud:
	var n: Node = get_parent()
	while n != null:
		if "hud" in n and n.get("hud") is Hud:
			return n.get("hud")
		n = n.get_parent()
	return null

static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
