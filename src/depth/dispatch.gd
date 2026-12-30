## The daily and career panel sits beside the original menu column.
class_name DispatchPanel
extends PanelContainer

signal daily
signal career

var play: Button
var goals: Button
var course: Label
var rule: Label
var record: Label
var title: Label
var moves: Label
var data: UiData
var day := -1

func _init() -> void:
	set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	grow_vertical = Control.GROW_DIRECTION_BOTH
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_right = -56
	offset_left = -494
	add_theme_stylebox_override("panel", Ui.box(Color(0.025, 0.035, 0.08, 0.94), Ui.EDGE, 2))
	var m := Ui.margin(24)
	add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	m.add_child(col)
	col.add_child(Ui.label("DAILY RUN     /     RESETS AT 00:00 UTC", 15, Ui.AMBER, true))
	course = Ui.label("", 23, Ui.INK, true)
	col.add_child(course)
	rule = Ui.label("", 16, Ui.INK)
	col.add_child(rule)
	record = Ui.label("", 16, Ui.GOLD, true)
	col.add_child(record)
	play = Ui.button("PLAY DAILY", Ui.NEON, false, 19)
	play.pressed.connect(func() -> void: daily.emit())
	col.add_child(play)
	col.add_child(Ui.rule())
	title = Ui.label("", 17, Ui.GOLD, true)
	col.add_child(title)
	goals = Ui.button("CAREER", Ui.NEON, false, 19)
	goals.pressed.connect(func() -> void: career.emit())
	col.add_child(goals)
	col.add_child(Ui.label("CHAIN TRICKS IN AIR    /    LAND TO SCORE", 15, Ui.AMBER, true))
	moves = Ui.label("", 16, Ui.INK)
	col.add_child(moves)
	InputGlyphs.notifier.changed.connect(_move_keys)

func refresh(d: UiData) -> void:
	data = d
	day = Challenge.today()
	var spec := Challenge.daily(data.levels, day)
	var save := data.progress
	play.disabled = spec.is_empty()
	if not spec.is_empty():
		var e := data.find(spec.level)
		course.text = "%d-%d   %s" % [e.world, e.index, String(e.name).to_upper()]
		rule.text = Challenge.RULES[spec.mode]
		play.text = "PLAY DAILY   /   " + Challenge.title({"mode": spec.mode}).to_upper()
		var r := Challenge.record(save, spec, spec.level, "standard")
		record.text = "BEST  %s       STREAK  %d" % [Ui.time_text(r.best_time) if r.has("best_time") else "—", Challenge.streak(save, day)]
	var worn := Career.title(save)
	title.text = "TITLE   /   " + (worn.to_upper() if worn != "" else "ROOKIE")
	goals.text = "CAREER    %d / %d" % [save.data.get("titles", {}).size(), Career.GOALS.size()]
	_move_keys()

func _move_keys(_device := "") -> void:
	if data == null:
		return
	var keys := []
	for move: String in LevelScore.MOVES:
		keys.append(InputGlyphs.cap(move))
	moves.text = "%s  Punch     %s  Spin     %s  Tuck\n%s  Wave%s" % [keys[0], keys[1], keys[2], keys[3],
		"" if Career.wave_open(data.progress) else "   ·   Land 10 tricks to unlock"]

func _process(_delta: float) -> void:
	if is_visible_in_tree() and data != null and day != Challenge.today():
		refresh(data)
