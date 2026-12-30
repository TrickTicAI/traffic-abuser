## Results stay on top of the failed run. Retry reuses the loaded course.
class_name InfiniteResults
extends Control

signal retry
signal menu

var again := Ui.button("RETRY", Ui.AMBER, true)
var _title := Ui.label("", 22, Ui.NEON, true)
var _distance := Ui.label("", 54, Ui.INK, true)
var _delta := Ui.label("", 18, Ui.GOOD)
var _score := Ui.label("", 26, Ui.GOLD, true)
var _stats := Ui.label("", 17)
var _board := GridContainer.new()

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(Ui.NIGHT, 0.65)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := Ui.panel(Vector2(860, 0), Ui.PANEL, Ui.EDGE, 32)
	centre.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 42)
	panel.add_child(row)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 11)
	col.custom_minimum_size.x = 412
	row.add_child(col)
	for item in [_title, _distance, _delta, Ui.rule(), _score, _stats, Ui.spacer(false)]:
		col.add_child(item)
	var back := Ui.button("MAIN MENU", Ui.NEON)
	again.pressed.connect(func() -> void: retry.emit())
	back.pressed.connect(func() -> void: menu.emit())
	col.add_child(again)
	col.add_child(back)
	var records := VBoxContainer.new()
	row.add_child(records)
	records.add_child(Ui.label("PERSONAL TOP 10", 20, Ui.NEON, true))
	records.add_child(Ui.rule())
	_board.columns = 3
	_board.add_theme_constant_override("h_separation", 22)
	_board.add_theme_constant_override("v_separation", 9)
	records.add_child(_board)
	for col_name: String in ["#", "METRES", "POINTS"]:
		_board.add_child(Ui.label(col_name, 14, Ui.MUTED))
	for i in 30:
		var l := Ui.label("", 17)
		l.custom_minimum_size.x = 30 if i % 3 == 0 else 118
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_board.add_child(l)

func present(run: InfiniteRun, cause: String, key: String) -> void:
	_title.text = "%s   /   %s" % [run.title.to_upper(), cause.to_upper()]
	_distance.text = "%s m" % Ui.thousands(run.distance)
	var diff := run.distance - int(run.previous.distance)
	if int(run.previous.distance) == 0:
		_delta.text = "First run"
	elif diff == 0:
		_delta.text = "Matched your best"
	elif diff > 0:
		_delta.text = "New record   +%s m" % Ui.thousands(diff)
	else:
		_delta.text = "%s m short of your best" % Ui.thousands(-diff)
	Ui.set_color(_delta, Ui.GOOD if diff >= 0 else Ui.MUTED)
	_score.text = "%s PTS" % Ui.thousands(run.points())
	if run.points() > int(run.previous.score):
		_score.text += "   ·   NEW BEST"
	var trick := "%s   +%d" % [run.top_trick, run.top_points] if run.top_points else "—"
	var reward := "+%d coins" % floori(float(run.distance) / InfiniteRecords.METRES_PER_COIN) if run.saved else "Run could not be saved"
	_stats.text = "Top speed    %d km/h\nBest trick    %s\n%s" % [run.peak, trick, reward]
	again.text = "RETRY   ·   %s" % key
	var rows := InfiniteRecords.table(run.progress, run.id)
	var marked := false
	for i in 10:
		var cells := [str(i + 1), "—", "—"]
		var highlight := false
		if i < rows.size():
			cells[1] = Ui.thousands(rows[i].distance)
			cells[2] = Ui.thousands(rows[i].score)
			highlight = run.saved and not marked and rows[i].distance == run.distance and rows[i].score == run.points()
			marked = marked or highlight
		for j in 3:
			var l := _board.get_child(3 + 3 * i + j) as Label
			l.text = cells[j]
			Ui.set_color(l, Ui.GOLD if highlight else (Ui.MUTED if j == 0 else Ui.INK))
	visible = true
	Ui.focus_later(again)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		menu.emit()
