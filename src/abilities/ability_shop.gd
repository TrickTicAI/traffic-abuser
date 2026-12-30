## The shop and the loadout as rules, with no screen: what is owned, what is
## on sale, what an item costs, buying and equipping. It works on the saved
## progress, the level system's Progress, through its public methods (coins,
## spend, owned, grant, loadout, set_loadout, world_open, save).
##
## The economy (prices and worlds are in AbilityData):
##   - Air Dash and Slow Motion are owned from the start.
##   - A world puts its items on sale when it opens (world 1 is always open).
##     Nothing is ever given or locked by a level, and no level needs an item:
##     what a purchase buys is speed and score.
##   - An item is bought once, for coins, and then equipped freely: one power
##     and one tool.
class_name AbilityShop

## The saved progress. `file` "" is the player's save (Progress.DEFAULT_PATH).
static func open_progress(file := "") -> Progress:
	return Progress.open(file) if file != "" else Progress.open()

static func price(id: String) -> int:
	return int(AbilityData.of(id).get("price", 0))

## The world that puts the item on sale (0: owned from the start).
static func world(id: String) -> int:
	return int(AbilityData.of(id).get("world", 0))

## "equipped", "owned", "for_sale" (its world is open) or "locked".
static func state(progress: Object, id: String) -> String:
	var l: Dictionary = progress.call("loadout")
	if String(l.get("ability", "")) == id or String(l.get("tool", "")) == id:
		return "equipped"
	if (progress.call("owned") as Array).has(id):
		return "owned"
	return "for_sale" if world(id) <= 1 or bool(progress.call("world_open", world(id))) else "locked"

## "" when the item can be bought now, else why not, in the player's words.
static func cannot_buy(progress: Object, id: String) -> String:
	if AbilityData.slot_of(id) == "":
		return "No such item."
	match state(progress, id):
		"equipped", "owned":
			return "You already own it."
		"locked":
			return "On sale when World %d opens." % world(id)
	var short := price(id) - int(progress.call("coins"))
	return "%d coins short." % short if short > 0 else ""

## Buys an item: takes the coins, adds it to the owned ones and saves.
## Returns "" or why it was refused (nothing changes then).
static func buy(progress: Object, id: String) -> String:
	var why := cannot_buy(progress, id)
	if why != "":
		return why
	if not bool(progress.call("spend", price(id))):
		return "Not enough coins."
	progress.call("grant", id)
	progress.call("save")
	return ""

## Equips an owned item in its slot, keeps the other slot, and saves.
static func equip(progress: Object, id: String) -> bool:
	var slot := AbilityData.slot_of(id)
	if slot == "" or not (progress.call("owned") as Array).has(id):
		return false
	var l := loadout(progress)
	l[slot] = id
	if not bool(progress.call("set_loadout", String(l.ability), String(l.tool))):
		return false
	progress.call("save")
	return true

## The loadout to play with: the saved one where it names owned, known items,
## the starting one elsewhere (also for a null progress).
static func loadout(progress: Object) -> Dictionary:
	var out: Dictionary = AbilityData.START_LOADOUT.duplicate()
	if progress == null:
		return out
	var saved: Dictionary = progress.call("loadout")
	var have: Array = progress.call("owned")
	for slot: String in ["ability", "tool"]:
		var id := String(saved.get(slot, ""))
		if AbilityData.slot_of(id) == slot and have.has(id):
			out[slot] = id
	return out
