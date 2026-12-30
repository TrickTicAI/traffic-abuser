## The Overnight, on top of the loading screen or the finished run.
## Pictures are WebP copies of art/inputs (same basenames, prompts and models
## in the adjacent JSON). The card and level share one narrator channel.
class_name Broadcast
extends Control

signal dismissed

const OPEN := "card.w1.open"
const CLOSE := "card.w1.close"
const DRY_OPEN := "card.w2.open"
const DRY_CLOSE := "card.w2.close"
const TITLES := {OPEN: "NIGHT SHIFT", CLOSE: "LAST EXIT", DRY_OPEN: "DRY RUN", DRY_CLOSE: "DAM RUN"}
const IMAGES := {
	DRY_OPEN: "res://assets/audio/cards/w2-key.webp",
	DRY_CLOSE: "res://assets/audio/cards/w2-sky-b.webp",
	OPEN: "res://assets/audio/cards/story-runner-b.webp",
	CLOSE: "res://assets/audio/cards/w1-lift-bridge.webp",
}

var _audio: Audio
var _line: String
var _caption: Label
var _picture: TextureRect
var _title: Label
var _chunks: Array[String] = []
var _ends: Array[float] = []
var _index := 0

func _init() -> void:
	visible = false
	set_anchors_preset(PRESET_FULL_RECT)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_picture)
	var layout := Ui.margin(42)
	layout.set_anchors_preset(PRESET_FULL_RECT)
	add_child(layout)
	var column := VBoxContainer.new()
	layout.add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	var tag := Ui.panel(Vector2.ZERO, Ui.PANEL, Ui.AMBER, 12)
	row.add_child(tag)
	_title = Ui.label("", 20, Ui.AMBER, true)
	tag.add_child(_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(Ui.button("SKIP   ›", Ui.NEON))
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(gap)
	var panel := Ui.panel(Vector2.ZERO, Ui.PANEL, Ui.EDGE, 18)
	column.add_child(panel)
	_caption = Ui.label("", 26, Ui.INK, true)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(_caption)

func present(audio: Audio, id: String, settings: GameSettings) -> void:
	if settings.commentary == "off":
		return
	_audio = audio
	_line = id
	var narrator := audio.narrator
	_picture.texture = load(IMAGES[id])
	_title.text = "●   THE OVERNIGHT     /     " + String(TITLES[id])
	var text := String(narrator.lines[id].text)
	_chunks.clear()
	_ends.clear()
	var length := 0
	for sentence in text.split(". ", false):
		var part := sentence if sentence.ends_with(".") else sentence + "."
		length += part.length() + (0 if _chunks.is_empty() else 1)
		_chunks.append(part)
		_ends.append(float(length) / text.length())
	_index = 0
	_caption.text = ""
	_caption.get_parent().visible = settings.subtitles or narrator.voice_stream(id, "spectator") == null
	narrator.line_ended.connect(_on_end)
	# On a finish the level's own line is already in the queue. Let it
	# finish before the closing broadcast takes the channel.
	audio.play("broadcast_in")
	narrator.say(id, {"subtitle": false, "delay": 0.9})
	visible = true
	await dismissed

func _process(_dt: float) -> void:
	if not visible:
		return
	var n := _audio.narrator
	if String(n.current.get("id", "")) != _line:
		return
	var fraction := (n.time - float(n.current.started)) / float(n.current.length)
	while _index + 1 < _ends.size() and fraction >= _ends[_index]:
		_index += 1
	_caption.text = _chunks[_index]

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept") or event.is_action_pressed("pause") \
			or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch:
		_dismiss()

func _on_end(id: String, _cut: bool) -> void:
	if id == _line:
		_dismiss()

func _dismiss() -> void:
	visible = false
	_audio.narrator.line_ended.disconnect(_on_end)
	_audio.narrator.restart()
	_audio.play("broadcast_out")
	_picture.texture = null
	_audio = null
	dismissed.emit()
