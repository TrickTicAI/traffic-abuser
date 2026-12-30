## Before a level: the level (its idea, star times, your best and coins found),
## the difficulty with what it changes, and the loadout and shop (LoadoutPanel),
## then START. The level select and Continue lead here; START plays the level.
##
## Input: arrows / D-pad / stick move the focus; Enter / A presses (START has
## the focus when the screen opens); F / X changes the difficulty; the
## gamepad's Start button starts; Esc / B goes back. The mouse clicks
## anything.
class_name RunSetup
extends Control

signal start(level_id: String, difficulty: String)
signal back

var mode := ""
var modifier: Button
var data: UiData
var level_id := ""
var difficulty := "standard"
var diff_buttons := {}                # difficulty id -> Button
var start_button: Button
var back_button: Button
var loadout: LoadoutPanel

var _code: Label
var _title: Label
var _idea: Label
var _stars: Label
var _best: Label
var _coins: Label
var _words: Label

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Ui.backdrop(self, 0.82)
	var m := Ui.margin(28)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(page)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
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
	top.add_child(Ui.spacer())
	modifier = Ui.button("", Ui.GOLD, false, 16)
	modifier.pressed.connect(_cycle_mode)
	top.add_child(modifier)
	_code = Ui.heading("", 16, Ui.AMBER, 2)
	tcol.add_child(_code)
	_title = Ui.heading("", 38)
	tcol.add_child(_title)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(body)
	# Left: the level and the difficulty.
	var left := Ui.panel(Vector2(392, 0), Color(0.04, 0.05, 0.1, 0.94), Color(1, 1, 1, 0.14), 18)
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(lv)
	_idea = Ui.label("", 15, Ui.INK)
	_idea.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_idea.custom_minimum_size = Vector2(356, 0)
	lv.add_child(_idea)
	_stars = Ui.label("", 14, Ui.MUTED)
	lv.add_child(_stars)
	_best = Ui.label("", 15, Ui.INK, true)
	lv.add_child(_best)
	_coins = Ui.label("", 14, Ui.GOLD)
	lv.add_child(_coins)
	lv.add_child(Ui.rule())
	lv.add_child(Ui.heading("DIFFICULTY", 16, Ui.AMBER, 2))
	for d: String in UiData.DIFFICULTY_IDS:
		var b := _difficulty_button(d)
		lv.add_child(b)
		diff_buttons[d] = b
	_words = Ui.label("", 13, Ui.MUTED)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size = Vector2(356, 0)
	lv.add_child(_words)
	# Right: the loadout and the shop.
	var right := Ui.panel(Vector2(0, 0), Color(0.04, 0.05, 0.1, 0.94), Color(1, 1, 1, 0.14), 18)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	loadout = LoadoutPanel.new()
	right.add_child(loadout)
	# Start.
	start_button = Ui.menu_button("START", true, 26)
	start_button.custom_minimum_size = Vector2(0, 52)
	start_button.pressed.connect(func() -> void: start.emit(level_id, difficulty))
	page.add_child(start_button)
	page.add_child(Ui.hints("Arrows: choose     Enter: select     F: difficulty     Esc: back", "D-pad: choose     A: select     X: difficulty     Start: play     B: back"))

func _difficulty_button(d: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 46)
	Ui.card_styles(b)
	b.pressed.connect(set_difficulty.bind(d))
	b.mouse_entered.connect(func() -> void:
		if b.is_visible_in_tree():
			b.grab_focus())
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12
	v.offset_right = -12
	v.offset_top = 2
	v.offset_bottom = -2
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var t := Ui.heading(UiData.difficulty_title(d).to_upper(), 16)
	t.name = "Title"
	v.add_child(t)
	v.add_child(Ui.label(String(UiData.DIFFICULTY_LINES[d]), 13, Ui.MUTED))
	return b

## Show a level on a difficulty, with START focused.
func open(p_data: UiData, id: String, p_difficulty: String) -> void:
	data = p_data
	mode = ""
	modifier.disabled = not Challenge.unlocked(data.progress)
	level_id = id
	difficulty = p_difficulty if data.difficulty_open(p_difficulty) else "standard"
	loadout.progress = data.progress
	loadout.clear_message()
	loadout.refresh()
	loadout.describe(String(AbilityShop.loadout(data.progress).ability))
	var e := data.find(id)
	_code.text = "%d-%d   ·   WORLD %d  %s" % [int(e.world), int(e.index), int(e.world), String(Ui.WORLDS[int(e.world) - 1].title).to_upper()]
	_title.text = String(e.name).to_upper()
	var st: Dictionary = e.get("stars", {})
	_stars.text = "Two stars %s     Three stars %s" % [Ui.time_text(float(st.get("par", INF))), Ui.time_text(float(st.get("fast", INF)))]
	var found := data.coins_found(id)
	_coins.text = "Coins found %d / %d" % [found, int(e.get("coins", 0))]
	_sync()
	Ui.focus_later(start_button)

func set_difficulty(d: String) -> void:
	if not data.difficulty_open(d):
		return
	difficulty = d
	_sync()

func cycle_difficulty() -> void:
	set_difficulty(data.next_difficulty(difficulty))

func _cycle_mode() -> void:
	var modes := [""] + Challenge.MODES
	mode = modes[(modes.find(mode) + 1) % modes.size()]
	_sync()

func _sync() -> void:
	_idea.text = Challenge.directions(data.find(level_id).get("idea", ""), mode)
	modifier.text = "MODIFIER   /   OFF" if mode == "" else "MODIFIER   /   " + String(Challenge.NAMES[mode]).to_upper()
	if modifier.disabled:
		modifier.text = "MODIFIERS   /   CLEAR A WORLD TO UNLOCK"
	for d: String in diff_buttons:
		var b: Button = diff_buttons[d]
		b.disabled = not data.difficulty_open(d)
		var on := d == difficulty
		if d == LevelCatalog.EXTREME:
			(b.get_child(0).get_node("Title") as Label).text = "EXTREME   /   LOCKED" if b.disabled else "EXTREME"
			(b.get_child(0).get_child(1) as Label).text = UiData.EXTREME_LOCK if b.disabled else UiData.DIFFICULTY_LINES[d]
		Ui.card_styles(b)
		if on:
			b.add_theme_stylebox_override("normal", Ui.box(Color(Ui.AMBER, 0.14), Color(Ui.AMBER, 0.75), 2))
		Ui.set_color(b.get_child(0).get_node("Title") as Label, Ui.AMBER if on else Ui.INK)
	var words: Array = UiData.DIFFICULTY_WORDS[difficulty]
	_words.text = _sentence(words)
	var rec := data.record(level_id, difficulty) if data != null else {}
	if bool(rec.get("finished", false)):
		_best.text = "Best on %s  %s   ·   %s" % [UiData.difficulty_title(difficulty), Ui.time_text(float(rec.best_time)), Ui.star_words(int(rec.stars))]
	else:
		_best.text = "Not finished on %s yet" % UiData.difficulty_title(difficulty)
	start_button.text = "START   %s" % UiData.difficulty_title(difficulty).to_upper()
	if mode != "":
		var best := Challenge.record(data.progress, {"mode": mode}, level_id, difficulty)
		_best.text = "Modifier best   " + (Ui.time_text(best.best_time) if best.has("best_time") else "—")
		_words.text = Challenge.RULES[mode] + " Separate times. No campaign rewards."
		start_button.text += "   /   " + String(Challenge.NAMES[mode]).to_upper()

## "Every checkpoint, plus extra ones; hazards give you ... ."
static func _sentence(words: Array) -> String:
	var parts: Array[String] = []
	for i in words.size():
		var w := String(words[i])
		parts.append(w if i == 0 else w.left(1).to_lower() + w.substr(1))
	return "; ".join(parts) + "."

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		back.emit()
	elif LevelSelect._pressed(event, KEY_F, JOY_BUTTON_X):
		cycle_difficulty()
	elif event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START:
		start.emit(level_id, difficulty)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
