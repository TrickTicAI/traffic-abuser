## World and level select. Five world tabs (each with its key picture, stars
## earned and, when closed, what opens it), the chosen world's levels as cards
## (name, lock, stars, badges, best time, best score and coins found on the
## chosen difficulty), a detail panel for the focused level (its idea, star times, the
## distance to the next star, best time, score and rank on every difficulty,
## the five best times on the chosen difficulty, badges and a Play button) and the difficulty choice with what it changes.
##
## Worlds open by the design's rule (6 of the previous world's levels finished
## on any difficulty), read from Progress.world_open; inside an open world
## every level is open. A world with no levels in this build shows as locked.
##
## Input: arrows / D-pad / stick move the focus; Enter / A picks the focused
## level (the run setup follows); Q and E or LB and RB change world; X or F changes difficulty; Esc / B
## goes back. The mouse can click anything.
class_name LevelSelect
extends Control

signal picked(level_id: String, difficulty: String)
signal back

const CARD := Vector2(196, 164)

var data: UiData
var world := 1
var difficulty := "standard"
var focused_id := ""
var world_tabs: Array[Button] = []
var cards: Array[Button] = []         # campaign cards followed by the After Hours strip
var card_ids: Array[String] = []
var diff_buttons := {}                # difficulty id -> Button
var play_button: Button
var back_button: Button

var _grid: GridContainer
var _world_title: Label
var _world_note: Label
var _d_title: Label
var _d_sub: Label
var _d_idea: Label
var _d_next: Label
var _d_stars: Label
var _d_rows: VBoxContainer
var _d_top: Label = null              # the five best times on the chosen difficulty (the table's last row)
var _d_badges: HFlowContainer
var _d_words: Label
var _tab_stars: Array[Label] = []
var _tab_locks: Array[Control] = []
var _tab_pics: Array[TextureRect] = []

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Ui.backdrop(self, 0.8)
	var m := Ui.margin(18)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(page)
	# Top bar: back, title, difficulty.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(top)
	back_button = Ui.action_button("BACK", Ui.NEON, false, 16)
	back_button.custom_minimum_size = Vector2(96, 40)
	back_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(func() -> void: back.emit())
	top.add_child(back_button)
	var tcol := VBoxContainer.new()
	tcol.add_theme_constant_override("separation", 0)
	tcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(tcol)
	_world_title = Ui.heading("", 34)
	tcol.add_child(_world_title)
	_world_note = Ui.label("", 15, Ui.MUTED)
	tcol.add_child(_world_note)
	top.add_child(Ui.spacer())
	top.add_child(Ui.heading("DIFFICULTY", 16, Ui.MUTED, 2))
	for d: String in UiData.DIFFICULTY_IDS:
		var b := Ui.action_button(UiData.difficulty_title(d).to_upper(), Ui.AMBER, false, 15)
		b.custom_minimum_size = Vector2(0, 40)
		b.toggle_mode = true
		b.pressed.connect(set_difficulty.bind(d))
		top.add_child(b)
		diff_buttons[d] = b
	# World tabs.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(tabs)
	for w: Dictionary in Ui.WORLDS:
		tabs.add_child(_world_tab(w))
	# Levels and detail.
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(body)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tracks := VBoxContainer.new()
	tracks.add_theme_constant_override("separation", 10)
	tracks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(tracks)
	tracks.add_child(_grid)
	for i in 8:
		_grid.add_child(_card(i))
	var bonus := Ui.button("", Ui.AMBER, false, 16)
	bonus.custom_minimum_size = Vector2(0, 42)
	bonus.focus_entered.connect(_show_detail.bind(8))
	bonus.mouse_entered.connect(bonus.grab_focus)
	bonus.pressed.connect(_play.bind(8))
	tracks.add_child(bonus)
	cards.append(bonus)
	card_ids.append("")
	body.add_child(_detail())
	page.add_child(Ui.hints("Arrows: choose     Enter: play     Q E: world     F: difficulty     Esc: back", "D-pad: choose     A: play     LB RB: world     X: difficulty     B: back"))

func _world_tab(w: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 74)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	Ui.card_styles(b, Ui.AMBER)
	var n := int(w.n)
	b.pressed.connect(func() -> void: _choose_world(n, true))
	b.focus_entered.connect(func() -> void: _choose_world(n, false))
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	var pic := TextureRect.new()
	pic.texture = load("res://assets/ui/worlds/w%d.webp" % n)
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.offset_left = 3
	pic.offset_top = 3
	pic.offset_right = -3
	pic.offset_bottom = -3
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.modulate = Color(1, 1, 1, 0.55)
	b.add_child(pic)
	_tab_pics.append(pic)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(Ui.NIGHT, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 12
	col.offset_top = 8
	col.offset_right = -10
	col.offset_bottom = -8
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	col.add_child(_shadowed(Ui.heading("WORLD %d" % n, 12, Ui.AMBER, 2)))
	col.add_child(_shadowed(Ui.heading(String(w.title).to_upper(), 18)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var lock := UiIcon.make("lock", 14)
	row.add_child(lock)
	_tab_locks.append(lock)
	var star := UiIcon.make("star", 15, true)
	row.add_child(star)
	var stars := _shadowed(Ui.label("", 14, Ui.INK, true))
	row.add_child(stars)
	_tab_stars.append(stars)
	world_tabs.append(b)
	return b

func _card(i: int) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = CARD
	Ui.card_styles(b)
	b.pressed.connect(func() -> void: _play(i))
	b.focus_entered.connect(func() -> void: _show_detail(i))
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 14
	col.offset_top = 8
	col.offset_right = -14
	col.offset_bottom = -8
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var num := Ui.heading("", 15, Ui.AMBER, 2)
	num.name = "Num"
	col.add_child(num)
	var title := Ui.heading("", 21)
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(CARD.x - 28, 0)
	col.add_child(title)
	var stars := HBoxContainer.new()
	stars.name = "Stars"
	stars.add_theme_constant_override("separation", 4)
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in 3:
		stars.add_child(UiIcon.make("star", 22))
	stars.add_child(Ui.spacer())
	for kind in ["coins", "no_deaths", "dare"]:
		var ic := UiIcon.make(kind, 15)
		ic.name = kind
		stars.add_child(ic)
	col.add_child(stars)
	col.add_child(Ui.spacer(false))
	var best := Ui.label("", 16, Ui.INK, true)
	best.name = "Best"
	col.add_child(best)
	var score := Ui.label("", 14, Ui.MUTED)
	score.name = "Score"
	col.add_child(score)
	var lock := HBoxContainer.new()
	lock.name = "Lock"
	lock.add_theme_constant_override("separation", 4)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.add_child(UiIcon.make("lock", 15))
	lock.add_child(Ui.label("LOCKED", 15, Ui.MUTED, true))
	col.add_child(lock)
	cards.append(b)
	card_ids.append("")
	return b

func _detail() -> PanelContainer:
	var p := Ui.panel(Vector2(0, 0), Color(0.04, 0.05, 0.1, 0.94), Color(1, 1, 1, 0.14), 18)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	_d_sub = Ui.heading("", 15, Ui.AMBER, 2)
	v.add_child(_d_sub)
	_d_title = Ui.heading("", 28)
	v.add_child(_d_title)
	_d_idea = Ui.label("", 15, Ui.MUTED)
	_d_idea.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_idea.custom_minimum_size = Vector2(300, 0)
	v.add_child(_d_idea)
	_d_next = Ui.label("", 20, Ui.AMBER, true)
	v.add_child(_d_next)
	_d_stars = Ui.label("", 14, Ui.MUTED)
	v.add_child(_d_stars)
	v.add_child(Ui.rule())
	_d_rows = VBoxContainer.new()
	_d_rows.add_theme_constant_override("separation", 3)
	_d_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_d_rows)
	_d_badges = HFlowContainer.new()
	_d_badges.add_theme_constant_override("h_separation", 14)
	_d_badges.add_theme_constant_override("v_separation", 2)
	_d_badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_d_badges)
	v.add_child(Ui.spacer(false))
	_d_words = Ui.label("", 14, Ui.MUTED)
	_d_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_words.custom_minimum_size = Vector2(300, 0)
	v.add_child(_d_words)
	play_button = Ui.action_button("PLAY", Ui.AMBER, true, 22)
	play_button.custom_minimum_size = Vector2(0, 42)
	play_button.pressed.connect(func() -> void: _play(card_ids.find(focused_id)))
	v.add_child(play_button)
	return p

## Show saved progress, on `level_id`'s world with it focused (or the
## suggested level when "").
func refresh(p_data: UiData, level_id := "", p_difficulty := "") -> void:
	data = p_data
	if p_difficulty != "":
		difficulty = p_difficulty if data.difficulty_open(p_difficulty) else "standard"
	var e := data.find(level_id) if level_id != "" else data.suggested()
	focused_id = String(e.get("id", ""))
	world = int(e.get("world", 1))
	for i in world_tabs.size():
		var n := i + 1
		var open := data.world_open(n)
		_tab_locks[i].visible = not open
		_tab_stars[i].text = "%d / %d" % [data.world_stars(n), data.world_levels(n).size() * 3]
		_tab_pics[i].modulate = Color(1, 1, 1, 0.6 if open else 0.25)
	_sync_difficulty()
	_fill_world()
	focus_default()

func focus_default() -> void:
	var i := card_ids.find(focused_id) if focused_id != "" else -1
	if i < 0 and card_ids[0] == "":
		Ui.focus_later(world_tabs[world - 1])      # a world with no levels in this build
		return
	Ui.focus_later(cards[i] if i >= 0 else cards[0])

func set_difficulty(d: String) -> void:
	if not data.difficulty_open(d):
		return
	difficulty = d
	_sync_difficulty()
	_fill_world()
	_show_detail(maxi(card_ids.find(focused_id), 0))

func cycle_difficulty() -> void:
	set_difficulty(data.next_difficulty(difficulty))

func _sync_difficulty() -> void:
	for d: String in diff_buttons:
		var b: Button = diff_buttons[d]
		b.disabled = not data.difficulty_open(d)
		if d == LevelCatalog.EXTREME:
			b.text = "EXTREME  /  LOCKED" if b.disabled else "EXTREME"
			b.tooltip_text = UiData.EXTREME_LOCK if b.disabled else ""
		b.set_pressed_no_signal(d == difficulty)
		Ui.style_button(b, Ui.AMBER, d == difficulty)

func _choose_world(n: int, focus_cards: bool) -> void:
	if n != world:
		world = n
		var levels := data.world_levels(world)
		focused_id = String(levels[0].id) if levels.size() else ""
		_fill_world()
	if focus_cards:
		focus_default()

func _fill_world() -> void:
	var w: Dictionary = Ui.WORLDS[world - 1]
	var open := data.world_open(world)
	_world_title.text = "%d  %s" % [world, String(w.title).to_upper()]
	var count := data.world_levels(world).filter(func(e: Dictionary) -> bool: return e.index != LevelCatalog.AFTER_HOURS).size()
	if count == 0:
		_world_note.text = "%s.   Not in this build yet." % w.place
	elif open:
		_world_note.text = "%s.   %d of %d finished." % [w.place, data.levels_finished(world), count]
	else:
		var prev: Dictionary = Ui.WORLDS[world - 2]
		var need := Progress.WORLD_OPENS_AT
		_world_note.text = "Finish %d in %s on any difficulty  ·  %d/%d" % [need, prev.title, mini(data.levels_finished(world - 1), need), need]
	for i in world_tabs.size():
		Ui.card_styles(world_tabs[i], Ui.AMBER)
		if i + 1 == world:
			world_tabs[i].add_theme_stylebox_override("normal", Ui.box(Color(Ui.AMBER, 0.1), Color(Ui.AMBER, 0.7), 2))
	var levels := data.world_levels(world)
	for i in cards.size():
		var b := cards[i]
		var has := i < levels.size()
		b.visible = has
		if not has:
			card_ids[i] = ""
			continue
		var e: Dictionary = levels[i]
		card_ids[i] = String(e.id)
		# A level held back from the build (or off the build list) is locked
		# inside an open world too.
		var playable := data.level_open(e)
		var rec := data.record(e.id, difficulty)
		if i == 8:
			var status := "Clear all eight on Road Rage in this world"
			if playable:
				status = "BEST  " + Ui.time_text(rec.best_time) if rec.finished else "READY"
			elif e.has("problems"):
				status = "NOT IN THIS BUILD YET"
			else:
				status = "LOCKED   /   " + status
			b.text = "AFTER HOURS    ·    %s        %s" % [String(e.name).to_upper(), status]
			continue
		var col := b.get_child(0)
		(col.get_node("Num") as Label).text = "%d-%d" % [int(e.world), int(e.index)]
		(col.get_node("Title") as Label).text = String(e.name).to_upper()
		(col.get_node("Title") as Label).modulate = Color(1, 1, 1, 1.0 if playable else 0.5)
		var stars := col.get_node("Stars")
		var got := data.stars(e.id)
		for k in 3:
			(stars.get_child(k) as UiIcon).lit = k < got
		var badges := data.badges(e.id)
		for kind: String in ["coins", "no_deaths", "dare"]:
			var ic := stars.get_node(kind) as UiIcon
			ic.lit = badges[kind]
			ic.visible = kind != "dare" or UiData.dare_text(e) != ""
		var best := col.get_node("Best") as Label
		var score := col.get_node("Score") as Label
		(col.get_node("Lock") as Control).visible = not playable
		best.visible = open
		score.visible = open
		var coins := "%d/%d coins" % [data.coins_found(e.id), int(e.get("coins", 0))]
		if bool(rec.get("finished", false)):
			best.text = "BEST  %s" % Ui.time_text(float(rec.best_time))
			score.text = "%s pts%s   %s" % [Ui.thousands(int(rec.best_score)), (" " + String(rec.rank)) if String(rec.get("rank", "")) != "" else "", coins]
			Ui.set_color(best, Ui.INK)
		else:
			best.text = "NOT FINISHED"
			var n := int(rec.get("attempts", 0))
			score.text = "%s   %s" % [("%d %s" % [n, "try" if n == 1 else "tries"]) if n > 0 else "Not played", coins]
			Ui.set_color(best, Ui.MUTED)
		if e.has("held_back"):
			best.text = "NOT IN THIS BUILD YET"
			Ui.set_color(best, Ui.MUTED)
	if card_ids.find(focused_id) < 0 and levels.size():
		focused_id = String(levels[0].id)
	if levels.is_empty():
		_show_empty_world()
		return
	_show_detail(maxi(card_ids.find(focused_id), 0))

## The detail panel for a world that has no levels in this build.
func _show_empty_world() -> void:
	focused_id = ""
	var w: Dictionary = Ui.WORLDS[world - 1]
	_d_sub.text = "WORLD %d" % world
	_d_title.text = String(w.title).to_upper()
	_d_idea.text = "%s. Its levels are not in this build yet." % w.place
	_d_next.text = "LOCKED"
	Ui.set_color(_d_next, Ui.MUTED)
	_d_stars.text = ""
	for c in _d_rows.get_children():
		c.queue_free()
	for c in _d_badges.get_children():
		c.queue_free()
	_d_words.text = ""
	play_button.text = "LOCKED"
	play_button.disabled = true

func _show_detail(i: int) -> void:
	if i < 0 or i >= card_ids.size() or card_ids[i] == "":
		return
	focused_id = card_ids[i]
	var e := data.find(focused_id)
	var open := data.level_open(e)
	_d_sub.text = "WORLD %d  ·  LEVEL %d" % [int(e.world), int(e.index)]
	if e.index == LevelCatalog.AFTER_HOURS:
		_d_sub.text = "WORLD %d  ·  AFTER HOURS" % world
	_d_sub.text += "   ·   SECRET  " + ("1/1" if Career.found(data.progress, e.id) else "0/1")
	_d_title.text = String(e.name).to_upper()
	_d_idea.text = String(e.get("idea", ""))
	var st: Dictionary = e.get("stars", {})
	_d_stars.text = "Two stars %s     Three stars %s" % [Ui.time_text(float(st.get("par", INF))), Ui.time_text(float(st.get("fast", INF)))]
	var ns := data.next_star(focused_id, difficulty)
	if not open:
		_d_next.text = "NOT IN THIS BUILD YET" if e.has("held_back") else "LOCKED"
		Ui.set_color(_d_next, Ui.MUTED)
	elif ns.is_empty():
		_d_next.text = "ALL STARS ON %s" % UiData.difficulty_title(difficulty).to_upper()
		Ui.set_color(_d_next, Ui.GOLD)
	elif not bool(data.record(focused_id, difficulty).get("finished", false)):
		_d_next.text = "Finish it for the first star"
		Ui.set_color(_d_next, Ui.AMBER)
	else:
		_d_next.text = "%.2f s from %s" % [float(ns.seconds), Ui.star_words(int(ns.stars))]
		Ui.set_color(_d_next, Ui.AMBER)
	for c in _d_rows.get_children():
		c.queue_free()
	var head := _row("DIFFICULTY", "BEST TIME", "BEST SCORE", Ui.MUTED, 13)
	_d_rows.add_child(head)
	for d: String in UiData.DIFFICULTY_IDS:
		var rec := data.record(focused_id, d)
		var done := bool(rec.get("finished", false))
		var score := ("%s  %s" % [Ui.thousands(int(rec.best_score)), String(rec.get("rank", ""))]).strip_edges() if done else "—"
		_d_rows.add_child(_row(UiData.difficulty_title(d), Ui.time_text(float(rec.best_time)) if done else "—", score,
			Ui.INK if d == difficulty else Ui.MUTED, 15, int(rec.get("stars", 0))))
	# Under the table: the five best on the chosen difficulty (the row it highlights).
	_d_top = Ui.label(top_times_text(data.record(focused_id, difficulty).get("top_times", [])), 13, Ui.INK)
	_d_top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_top.custom_minimum_size = Vector2(300, 0)
	_d_top.visible = _d_top.text != ""
	_d_rows.add_child(_d_top)
	for c in _d_badges.get_children():
		c.queue_free()
	var badges := data.badges(focused_id)
	var names := {"extreme": "Extreme", "coins": "All coins", "no_deaths": "No deaths", "dare": UiData.dare_text(e)}
	for kind: String in ["coins", "no_deaths", "dare", "extreme"]:
		if String(names[kind]) == "" or (kind == "extreme" and not badges.extreme):
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(UiIcon.make("star" if kind == "extreme" else kind, 15, badges[kind]))
		h.add_child(Ui.label(String(names[kind]), 14, Ui.INK if badges[kind] else Ui.MUTED))
		_d_badges.add_child(h)
	_d_words.text = "%s:  %s." % [UiData.difficulty_title(difficulty), String(UiData.DIFFICULTY_LINES[difficulty])]
	if not data.difficulty_open("extreme"):
		_d_words.text += "\nExtreme unlocks after a full world on Road Rage."
	play_button.text = "PLAY   %s" % UiData.difficulty_title(difficulty).to_upper() if open else "LOCKED"
	play_button.disabled = not open

## "Best times  1:54.61 · 1:55.99 · 1:56.03 · 1:57.50 · 1:58.42" (up to five,
## fastest first, on the difficulty the table highlights), or "" before a finish.
static func top_times_text(times: Array) -> String:
	if times.is_empty():
		return ""
	return "Best times  " + " · ".join(times.map(func(t: Variant) -> String: return Ui.time_text(float(t))))

func _row(a: String, b: String, c: String, color: Color, size: int, stars := -1) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var la := Ui.label(a, size, color, size >= 15)
	la.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(la)
	if stars >= 0:
		for k in 3:
			h.add_child(UiIcon.make("star", 12, k < stars))
	else:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(44, 0)
		h.add_child(gap)
	var lb := Ui.label(b, size, color)
	lb.custom_minimum_size = Vector2(74, 0)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(lb)
	var lc := Ui.label(c, size, color)
	lc.custom_minimum_size = Vector2(88, 0)
	lc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(lc)
	return h

func _play(i: int) -> void:
	if i < 0 or card_ids[i] == "":
		return
	var e := data.find(card_ids[i])
	if not data.level_open(e):
		return
	picked.emit(card_ids[i], difficulty)

static func _shadowed(l: Label) -> Label:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		back.emit()
	elif _pressed(event, KEY_Q, JOY_BUTTON_LEFT_SHOULDER):
		_choose_world(maxi(world - 1, 1), true)
	elif _pressed(event, KEY_E, JOY_BUTTON_RIGHT_SHOULDER):
		_choose_world(mini(world + 1, Ui.WORLDS.size()), true)
	elif _pressed(event, KEY_F, JOY_BUTTON_X):
		cycle_difficulty()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()

static func _pressed(event: InputEvent, key: Key, button: JoyButton) -> bool:
	if event is InputEventKey:
		return event.pressed and (event as InputEventKey).physical_keycode == key
	if event is InputEventJoypadButton:
		return event.pressed and (event as InputEventJoypadButton).button_index == button
	return false
