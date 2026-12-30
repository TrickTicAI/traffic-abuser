## The loadout and the shop as one panel of the menus: every power and tool as
## a row (its name, its key, what it does in one line, and on the right
## EQUIPPED, OWNED, its price in coins or the world that puts it on sale), the
## coin balance, a line about the focused item, and the last thing the shop
## said. Enter / A / a click on a row equips an owned item, or buys and equips
## one on sale when the coins are there.
##
## Two screens use it: the run setup of the menus (RunSetup, before a level)
## and the loadout screen over a run (ShopScreen). It works on the level
## system's Progress through AbilityShop.
class_name LoadoutPanel
extends VBoxContainer

signal changed                        # something was bought or equipped

const ROW := Vector2(0, 58)

var progress: Object = null
var buttons := {}                     # item id -> Button (a row)
var message := ""                     # the last thing the panel told the player
var coins_label: Label
var about: Label
var message_label: Label
var columns: Array[VBoxContainer] = []
var title: Label                      # "LOADOUT" over the panel (a screen with its own title hides it)

var _states := {}                     # item id -> Label (EQUIPPED, OWNED, a price, WORLD n)
var _prices := {}                     # item id -> UiIcon (the coin before a price)
var _keys := {}                       # item id -> Label (the key it is on)
var _locks := {}                      # item id -> UiIcon

func _init() -> void:
	InputGlyphs.notifier.changed.connect(_on_device)
	add_theme_constant_override("separation", 8)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)
	title = Ui.heading("LOADOUT", 18, Ui.INK, 2)
	head.add_child(title)
	head.add_child(Ui.spacer())
	head.add_child(UiIcon.make("coins", 18, true))
	coins_label = Ui.label("", 18, Ui.GOLD, true)
	head.add_child(coins_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for column: Array in [["POWER", AbilityData.POWERS], ["TOOL", AbilityData.TOOLS]]:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 6)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(box)
		columns.append(box)
		box.add_child(Ui.heading(column[0], 16, Ui.AMBER, 2))
		for id: String in AbilityData.items():
			if (column[1] as Dictionary).has(id):
				box.add_child(_row(id))
	about = Ui.label("", 14, Ui.MUTED)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(0, 40)
	add_child(about)
	message_label = Ui.label("", 15, Ui.GOOD, true)
	add_child(message_label)

func _row(id: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = ROW
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.card_styles(b)
	b.pressed.connect(press.bind(id))
	b.focus_entered.connect(describe.bind(id))
	b.mouse_entered.connect(func() -> void:
		if b.is_visible_in_tree():
			b.grab_focus())
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -12
	h.offset_top = 6
	h.offset_bottom = -6
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	top.add_child(Ui.heading(AbilityData.title(id).to_upper(), 19))
	var key := Ui.label("", 12, Ui.NEON)
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(key)
	_keys[id] = key
	var line := Ui.label(String(AbilityData.of(id).get("line", "")), 13, Ui.MUTED)
	line.clip_text = true
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(line)
	var lock := UiIcon.make("lock", 14)
	h.add_child(lock)
	_locks[id] = lock
	var coin := UiIcon.make("coins", 15, true)
	h.add_child(coin)
	_prices[id] = coin
	var state := Ui.label("", 14, Ui.INK, true)
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(state)
	_states[id] = state
	buttons[id] = b
	return b

## Show the saved state of every item.
func refresh() -> void:
	if progress == null:
		return
	coins_label.text = "%s COINS" % Ui.thousands(int(progress.call("coins")))
	for id: String in buttons:
		var state := AbilityShop.state(progress, id)
		var l := _states[id] as Label
		(_prices[id] as Control).visible = state == "for_sale"
		(_locks[id] as Control).visible = state == "locked"
		match state:
			"equipped":
				l.text = "EQUIPPED"
				Ui.set_color(l, Ui.GOOD)
			"owned":
				l.text = "OWNED"
				Ui.set_color(l, Ui.INK)
			"for_sale":
				l.text = Ui.thousands(AbilityShop.price(id))
				Ui.set_color(l, Ui.GOLD if AbilityShop.price(id) <= int(progress.call("coins")) else Ui.MUTED)
			_:
				l.text = "WORLD %d" % AbilityShop.world(id)
				Ui.set_color(l, Ui.MUTED)
		(_keys[id] as Label).text = key_text(id)

## What the panel shows on the right of an item: EQUIPPED, OWNED, its price,
## or WORLD n.
func state_text(id: String) -> String:
	return (_states[id] as Label).text

## The key an item is used with, as the player has it bound on the device in
## use (InputGlyphs): "SHIFT" with keyboard and mouse, "X" with a gamepad.
static func key_text(id: String) -> String:
	if id == "airbag":
		return "AUTOMATIC"
	var action := "ability" if AbilityData.slot_of(id) == "ability" else "tool"
	var s := GameSettings.shared()
	var code := ""
	for device: String in [InputGlyphs.device, InputGlyphs.PAD if InputGlyphs.device == InputGlyphs.KBM else InputGlyphs.KBM]:
		code = String(Bindings.codes(s, action, device)[0])
		if code != "":
			break
	return Bindings.name_of(code).to_upper() if code != "" else "—"

func _on_device(_device: String) -> void:
	for id: String in _keys:
		(_keys[id] as Label).text = key_text(id)

## The item the focus starts on: the equipped power.
func first_focus() -> Control:
	var equipped := String(AbilityShop.loadout(progress).ability) if progress != null else ""
	return buttons.get(equipped, buttons.values()[0])

## Enter on an item: equip it when owned, buy and equip it when it is on sale
## and there are coins enough, else say why not.
func press(id: String) -> void:
	if progress == null:
		return
	match AbilityShop.state(progress, id):
		"equipped":
			say("%s is equipped." % AbilityData.title(id), true)
		"owned":
			AbilityShop.equip(progress, id)
			say("%s equipped." % AbilityData.title(id), true)
			changed.emit()
		_:
			var why := AbilityShop.buy(progress, id)
			if why != "":
				say(why, false)
			else:
				AbilityShop.equip(progress, id)
				say("%s bought and equipped." % AbilityData.title(id), true)
				changed.emit()
	refresh()

func describe(id: String) -> void:
	if AbilityData.slot_of(id) == "":
		return
	var d := AbilityData.of(id)
	var numbers := ""
	if d.has("charges"):
		numbers = "%d shots, %s s each to recharge" % [int(d.charges), str(d.recharge)]
	elif d.has("cooldown"):
		numbers = "%s s cooldown" % str(d.cooldown)
	about.text = "%s   %s  (%s)" % [AbilityData.title(id).to_upper(), String(d.about), numbers]

func say(text: String, good: bool) -> void:
	message = text
	message_label.text = text
	Ui.set_color(message_label, Ui.GOOD if good else Ui.BAD)

func clear_message() -> void:
	message = ""
	message_label.text = ""
