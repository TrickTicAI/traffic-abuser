class_name CareerScreen
extends Control

signal back

const PAGE := 6
var save: Progress
var offset := 0
var heading: Label
var status: Label
var page: Label
var rows: Array[Button] = []
var meters: Array[ProgressBar] = []
var previous: Button
var more: Button

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Ui.backdrop(self, 0.84)
	var margin := Ui.margin(46)
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	heading = Ui.label("", 34, Ui.INK, true)
	head.add_child(heading)
	head.add_child(Ui.spacer())
	status = Ui.label("", 21, Ui.GOLD, true)
	head.add_child(status)
	col.add_child(Ui.label("Land a trick or find a violet coin to keep it immediately. Finish runs to bank the other goals.", 17, Ui.MUTED))
	for i in PAGE:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 24)
		col.add_child(line)
		var b := Ui.button("", Ui.NEON, false, 18)
		b.custom_minimum_size = Vector2(740, 60)
		b.pressed.connect(_equip.bind(i))
		line.add_child(b)
		rows.append(b)
		var meter := ProgressBar.new()
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.custom_minimum_size.y = 12
		meter.show_percentage = false
		meter.add_theme_stylebox_override("background", Ui.box(Color("323343"), Ui.EDGE, 1))
		meter.add_theme_stylebox_override("fill", Ui.box(Ui.NEON, Ui.NEON, 0))
		line.add_child(meter)
		meters.append(meter)
	col.add_child(Ui.spacer(false))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 24)
	col.add_child(foot)
	var close := Ui.button("BACK", Ui.AMBER, false)
	close.pressed.connect(func() -> void: back.emit())
	foot.add_child(close)
	foot.add_child(Ui.spacer())
	previous = Ui.button("PREVIOUS")
	previous.pressed.connect(_turn.bind(-PAGE))
	foot.add_child(previous)
	page = Ui.label("", 18, Ui.INK, true)
	foot.add_child(page)
	more = Ui.button("NEXT")
	more.pressed.connect(_turn.bind(PAGE))
	foot.add_child(more)
	col.add_child(Ui.hints("Left / Right   Change page       Enter / A   Wear an earned title       Esc / B   Back"))

func open(progress: Progress) -> void:
	save = progress
	offset = 0
	_refresh()
	Ui.focus_later(rows[0])

func _turn(step: int) -> void:
	offset = posmod(offset + step, ceili(float(Career.GOALS.size()) / PAGE) * PAGE)
	_refresh()

func _equip(i: int) -> void:
	var goal: Array = Career.GOALS[offset + i]
	if Career.earned(save, goal):
		save.data.wearing = Career.id(goal)
		save.save()
		_refresh()
	else:
		status.text = "LOCKED   /   " + String(goal[3]).to_upper()

func _refresh() -> void:
	var stats: Dictionary = save.data.get("career", {})
	heading.text = "CAREER    %d / %d" % [save.data.get("titles", {}).size(), Career.GOALS.size()]
	var title := Career.title(save)
	status.text = "TITLE   /   " + (title.to_upper() if title != "" else "ROOKIE")
	page.text = "%02d   /   %02d" % [offset / PAGE + 1, ceili(float(Career.GOALS.size()) / PAGE)]
	for i in rows.size():
		rows[i].get_parent().visible = offset + i < Career.GOALS.size()
		if offset + i >= Career.GOALS.size():
			continue
		var goal: Array = Career.GOALS[offset + i]
		var n := mini(int(stats.get(goal[0], 0)), int(goal[1]))
		var have := Career.earned(save, goal)
		var progress := "EQUIPPED" if title == goal[3] else "WEAR"
		if not have:
			progress = "%s / %s" % [Ui.thousands(n), Ui.thousands(goal[1])]
		rows[i].text = "%s     ·     %s     ·     %s" % [progress, goal[2], goal[3]]
		Ui.style_button(rows[i], Ui.GOLD if have else Ui.NEON, title == goal[3])
		meters[i].max_value = goal[1]
		meters[i].value = n

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		back.emit()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		_turn(PAGE if event.is_action_pressed("ui_right") else -PAGE)
	else:
		return
	get_viewport().set_input_as_handled()
