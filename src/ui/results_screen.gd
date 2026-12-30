## The results screen after a finish. Its biggest line is how close the run
## was to the next star ("0.42 s from three stars"); then the stars earned
## (popping in), the time against the best, score and rank, the coins found
## and paid, the checkpoint splits against personal records, new-best markers and
## what the run opened (a world, items on sale, badges, items now affordable).
## After the First Run practice it shows the time only.
##
## Retry, Next level and Levels are each one input away: Retry has the focus
## (Enter / Space / A), and R or Backspace retry, N or Y go to the next level,
## Esc or B go to the level select. Input works from the first frame.
class_name ResultsScreen
extends Control

signal retry
signal shop
signal next_level
signal menu

var summary := {}
var buttons := {}                     # action -> Button
var headline: Label                   # the distance to the next star
var stars: Array[UiIcon] = []
var _title: Label
var _time: Label
var _time_best: Label
var _score: Label
var _rank_next: Label
var _coins: Label
var _badges := HBoxContainer.new()
var _tags: HBoxContainer
var _splits: VBoxContainer
var _top: VBoxContainer               # the five best times, this run's marked
var _news: Label
var _star_gap: Control
var _hints: Label
var _practice := false

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(Ui.NIGHT, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var p := Ui.panel(Vector2(780, 0), Color(0.04, 0.05, 0.1, 0.95), Color(1, 1, 1, 0.16), 24)
	centre.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	_title = Ui.heading("", 18, Ui.MUTED, 2)
	v.add_child(_title)
	headline = Ui.heading("", 52, Ui.AMBER, 2)
	v.add_child(headline)
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 10)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(mid)
	for k in 3:
		var s := UiIcon.make("star", 48)
		mid.add_child(s)
		stars.append(s)
	_star_gap = Control.new()
	_star_gap.custom_minimum_size = Vector2(18, 0)
	mid.add_child(_star_gap)
	var tcol := VBoxContainer.new()
	tcol.add_theme_constant_override("separation", 0)
	tcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(tcol)
	_time = Ui.label("", 34, Ui.INK, true)
	tcol.add_child(_time)
	_time_best = Ui.label("", 15, Ui.MUTED)
	tcol.add_child(_time_best)
	mid.add_child(Ui.spacer())
	var scol := VBoxContainer.new()
	scol.add_theme_constant_override("separation", 4)
	scol.alignment = BoxContainer.ALIGNMENT_CENTER
	scol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(scol)
	_score = Ui.label("", 22, Ui.INK, true)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scol.add_child(_score)
	_rank_next = Ui.label("", 14, Ui.MUTED)
	_rank_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scol.add_child(_rank_next)
	_coins = Ui.label("", 15, Ui.GOLD, true)
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scol.add_child(_coins)
	_tags = HBoxContainer.new()
	_tags.alignment = BoxContainer.ALIGNMENT_END
	_tags.add_theme_constant_override("separation", 6)
	_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scol.add_child(_tags)
	_badges.add_theme_constant_override("separation", 10)
	_badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_badges)
	v.add_child(Ui.rule())
	var tables := HBoxContainer.new()
	tables.add_theme_constant_override("separation", 22)
	tables.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tables)
	_splits = VBoxContainer.new()
	_splits.add_theme_constant_override("separation", 2)
	_splits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_splits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tables.add_child(_splits)
	_top = VBoxContainer.new()
	_top.add_theme_constant_override("separation", 2)
	_top.custom_minimum_size = Vector2(176, 0)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tables.add_child(_top)
	_news = Ui.label("", 16, Ui.GOOD, true)
	_news.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_news.custom_minimum_size = Vector2(720, 0)
	v.add_child(_news)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	for spec: Array in [["retry", "RETRY   R", Ui.AMBER, true, 130], ["next", "NEXT", Ui.NEON, false, 0], ["shop", "SHOP", Ui.GOLD, false, 166], ["menu", "LEVELS   Esc", Ui.NEON, false, 150]]:
		var b := Ui.menu_button(spec[1], spec[3], 20)
		b.custom_minimum_size = Vector2(spec[4], 50)
		if spec[4] == 0:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.pressed.connect(_press.bind(String(spec[0])))
		row.add_child(b)
		buttons[spec[0]] = b
	_hints = Ui.hints("")
	v.add_child(_hints)
	InputGlyphs.notifier.changed.connect(_on_device)

func _on_device(_device: String) -> void:
	_label_buttons()

## The keys on the buttons follow the device in use (InputGlyphs).
func _label_buttons() -> void:
	buttons.retry.text = "RETRY   %s" % InputGlyphs.text(InputGlyphs.key("restart"), "A")
	buttons.menu.text = "%s   %s" % ["MENU" if _practice else "LEVELS", InputGlyphs.text("Esc", "B")]

## Show a finished run. s:
##   level_title, level_code ("1-3"), difficulty_title, time, best_before (INF if none),
##   stars (this run), best_stars_before, max_stars, star_times {2: par, 3: fast},
##   score, rank, next_rank ({rank, points} or {}), new_best_time, new_best_score,
##   splits [{checkpoint, t}], best_splits {checkpoint: seconds} (personal records before this run),
##   top_times (the five best on this difficulty after this run, fastest first; for a
##   run not saved, where it would have gone), top_index (this run's place in them, -1: not among them),
##   coins_run (coins taken in this run), coins_in_level, coins_gained (paid into the
##   save, coins and star tiers), wallet (the balance after), automated (a bot's run:
##   nothing saved), practice (the First Run: no stars, no score, nothing saved),
##   next_title ("" when there is no next level or it is locked), next_locked (the
##   next level's world when it is locked, else 0), news (lines: world opened, badges)
func show_results(s: Dictionary) -> void:
	summary = s
	var got := int(s.get("stars", 1))
	var cap := int(s.get("max_stars", 3))
	var time := float(s.get("time", 0.0))
	_title.text = ("%s  %s  ·  %s  ·  FINISHED%s" % [s.get("level_code", ""), s.get("level_title", ""), s.get("difficulty_title", ""),
		("  ·  " + String(s.preset)) if String(s.get("preset", "")) != "" else ""]).to_upper()
	var practice := bool(s.get("practice", false))
	headline.text = "Practice run.  Nothing is saved" if practice else next_star_text(s)
	Ui.set_color(headline, Ui.GOLD if got >= cap and not practice else Ui.AMBER)
	_splits.visible = not practice
	_star_gap.visible = not practice
	buttons.shop.visible = not practice and not s.get("automated", false)
	if buttons.shop.visible:
		buttons.shop.text = "SHOP  %s" % Ui.thousands(int(s.get("wallet", 0)))
	_show_badges(s)
	_practice = practice
	_label_buttons()
	(_hints as InputGlyphs.Hint).set_lines("Enter or {restart}: retry     N: %s     Esc: %s" % ["play the level" if practice else "next level", "menu" if practice else "levels"],
		"A: retry     Y: %s     B: %s" % ["play the level" if practice else "next level", "menu" if practice else "levels"])
	if practice:
		_title.text = "PRACTICE  ·  FIRST RUN  ·  FINISHED%s" % (("  ·  " + String(s.preset).to_upper()) if String(s.get("preset", "")) != "" else "")
	if s.has("coins_in_level"):
		_coins.text = "COINS %d / %d   +%s" % [int(s.coins_run), int(s.coins_in_level), Ui.thousands(int(s.get("coins_gained", 0)))]
		if bool(s.get("automated", false)):
			_coins.text += "   AUTOMATED RUN, NOT SAVED"
	else:
		_coins.text = ""
	_coins.visible = _coins.text != ""
	for k in 3:
		stars[k].visible = k < cap
		stars[k].lit = k < got
		if k < got:
			stars[k].pop(0.12 + 0.16 * k)
		else:
			stars[k].scale = Vector2.ONE
	_time.text = Ui.time_text(time)
	var best_before := float(s.get("best_before", INF))
	if best_before == INF:
		_time_best.text = "First finish"
	else:
		var d := time - best_before
		_time_best.text = "%s %s   %s" % ["Previous best" if d < 0.0 else "Best", Ui.time_text(best_before), Ui.delta_text(d)]
	var rank := String(s.get("rank", ""))
	var score := int(s.get("score", 0))
	_score.text = "%s pts%s" % [Ui.thousands(score), ("   RANK " + rank) if rank != "" else ""]
	_score.visible = score > 0 or rank != ""
	var nr: Dictionary = s.get("next_rank", {})
	_rank_next.text = "%s more for rank %s" % [Ui.thousands(int(nr.points)), String(nr.rank)] if not nr.is_empty() else ""
	_rank_next.visible = not nr.is_empty()
	for c in _tags.get_children():
		c.queue_free()
	if s.get("new_best_time", false) and not practice:
		_tags.add_child(Ui.tag("NEW BEST TIME", Ui.GOOD))
	if s.get("new_best_score", false):
		_tags.add_child(Ui.tag("NEW BEST SCORE", Ui.GOOD))
	_fill_splits(s)
	_fill_top(s, practice)
	var news: Array = s.get("news", [])
	_news.text = "\n".join(news)
	_news.visible = news.size() > 0
	var nt := String(s.get("next_title", ""))
	var spec: Dictionary = s.get("challenge", {})
	buttons.next.visible = spec.is_empty()
	if not spec.is_empty():
		_badges.hide()
		buttons.menu.text = "MENU   Esc" if spec.has("day") else "LEVELS   Esc"
		_hints.text = "Enter / A   Retry     Esc / B   Leave challenge"
		headline.text = "Challenge complete"
	buttons.next.disabled = nt == ""
	var locked := int(s.get("next_locked", 0))
	if nt != "" and practice:
		buttons.next.text = "PLAY   %s" % nt.to_upper()
	elif nt != "":
		buttons.next.text = "NEXT   %s" % nt.to_upper()
	else:
		buttons.next.text = "WORLD %d LOCKED" % locked if locked > 0 else "LAST LEVEL"
	visible = true
	Ui.focus_later(buttons.retry)

func _show_badges(s: Dictionary) -> void:
	for child in _badges.get_children():
		child.queue_free()
	_badges.visible = s.has("badges")
	if not _badges.visible:
		return
	var titles := {"coins": "All coins", "no_deaths": "No deaths", "dare": s.dare}
	for kind: String in titles:
		if titles[kind] == "":
			continue
		var earned := bool(s.badges.get(kind, false))
		_badges.add_child(UiIcon.make(kind, 18, earned))
		_badges.add_child(Ui.label(titles[kind], 15, Ui.INK if earned else Ui.MUTED, true))

func return_from_shop(wallet: int) -> void:
	summary.wallet = wallet
	buttons.shop.text = "SHOP  %s" % Ui.thousands(wallet)
	# Keep awards visible after spending. New purchases change affordability.
	_news.text = "\n".join(summary.get("awards", []))
	_news.visible = not _news.text.is_empty()
	visible = true
	Ui.focus_later(buttons.retry)

## "0.42 s from three stars", or what is left to chase at the top.
static func next_star_text(s: Dictionary) -> String:
	var got := int(s.get("stars", 1))
	var cap := int(s.get("max_stars", 3))
	var time := float(s.get("time", 0.0))
	if got >= cap:
		var best_before := float(s.get("best_before", INF))
		if cap < 3:
			return "%s, the most this difficulty gives" % Ui.star_words(got).capitalize()
		if best_before < INF and time > best_before:
			return "Three stars.  %.2f s off your best" % (time - best_before)
		return "Three stars.  Beat %s" % Ui.time_text(time)
	var target := float((s.get("star_times", {}) as Dictionary).get(got + 1, INF))
	if target == INF:
		return Ui.star_words(got).capitalize()
	return "%.2f s from %s" % [maxf(time - target, 0.01), Ui.star_words(got + 1)]

func _fill_splits(s: Dictionary) -> void:
	for c in _splits.get_children():
		c.queue_free()
	var mine: Array = s.get("splits", [])
	var best: Dictionary = s.get("best_splits", {})
	var rows := []
	for i in mine.size():
		var sp: Dictionary = mine[i]
		var b := float(best.get(sp.checkpoint, INF))
		rows.append(["Checkpoint %d" % (i + 1), float(sp.t), b])
	rows.append(["Finish", float(s.get("time", 0.0)), float(s.get("best_before", INF))])
	_splits.add_child(_split_row("SPLITS", "THIS RUN", "BEST", "vs OLD BEST", Ui.MUTED, Ui.MUTED, 13))
	for r: Array in rows:
		var d := "" if r[2] == INF else Ui.delta_text(float(r[1]) - float(r[2]))
		var dc := Ui.MUTED if r[2] == INF else (Ui.GOOD if float(r[1]) <= float(r[2]) else Ui.BAD)
		_splits.add_child(_split_row(r[0], Ui.time_text(r[1]), Ui.time_text(minf(r[1], r[2])), d, Ui.INK, dc, 16))

## The five best times on the difficulty, this run's place marked NEW.
func _fill_top(s: Dictionary, practice: bool) -> void:
	for c in _top.get_children():
		_top.remove_child(c)
		c.queue_free()
	var times: Array = s.get("top_times", [])
	_top.visible = not practice and not times.is_empty()
	if not _top.visible:
		return
	var at := int(s.get("top_index", -1))
	_top.add_child(Ui.label("YOUR FIVE BEST", 13, Ui.MUTED))
	for i in times.size():
		var mine := i == at
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n := Ui.label("%d" % (i + 1), 16, Ui.GOOD if mine else Ui.MUTED, mine)
		n.custom_minimum_size = Vector2(16, 0)
		h.add_child(n)
		var t := Ui.label(Ui.time_text(float(times[i])), 16, Ui.GOOD if mine else Ui.INK, mine)
		t.custom_minimum_size = Vector2(84, 0)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(t)
		if mine:
			h.add_child(Ui.label("NEW", 13, Ui.GOOD, true))
		_top.add_child(h)

## The five best as the screen shows them ("1 41.20 s | 2 41.95 s NEW | ..."), for tests.
func top_text() -> String:
	var rows: Array[String] = []
	for r in _top.get_children():
		if r is Label:
			continue
		rows.append(" ".join(r.get_children().map(func(l: Label) -> String: return l.text)))
	return " | ".join(rows)

func _split_row(a: String, b: String, c: String, d: String, color: Color, dcolor: Color, size: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var la := Ui.label(a, size, color, size >= 16)
	la.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(la)
	for pair: Array in [[b, color], [c, Ui.MUTED if size >= 16 else color], [d, dcolor]]:
		var l := Ui.label(pair[0], size, pair[1], size >= 16 and pair[1] != Ui.MUTED)
		l.custom_minimum_size = Vector2(110, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(l)
	return h

## Everything the screen says, as one line (tests read this).
func text() -> String:
	var parts := [_title.text, headline.text, _time.text, _time_best.text, _score.text, _coins.text]
	for r in _splits.get_children():
		parts.append(" ".join(r.get_children().map(func(l: Label) -> String: return l.text)))
	if _top.visible:
		parts.append("Five best: " + top_text())
	if _news.visible:
		parts.append(_news.text)
	return "  |  ".join(parts)

func _press(what: String) -> void:
	if not visible:
		return
	match what:
		"retry": retry.emit()
		"shop": shop.emit()
		"next":
			if not buttons.next.disabled:
				next_level.emit()
		"menu": menu.emit()

## _input, not _unhandled_input: the retry keys must reach this screen before
## the run's own restart handling, so a retry after a finish is always a full
## restart of the level.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	var what := ""
	if event.is_action_pressed("restart") or event.is_action_pressed("restart_level"):
		what = "retry"
	elif LevelSelect._pressed(event, KEY_N, JOY_BUTTON_Y):
		what = "next"
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		what = "menu"
	if what != "":
		get_viewport().set_input_as_handled()
		_press(what)
