## Pickups, the save and the shop. (Coins are the level system's: LevelCoins,
## tested in tests/level and here through the Coin Magnet on a real level.)
##
##   1. In a small world: the one pickup slot, taken by the model's `pickup`
##      volume, with the checkpoint and restart rules.
##   2. The save (the level system's Progress, through what the shop and a
##      run use of it): a finished run's coins are paid once per id, and
##      coins, owned items and the loadout come back from the file.
##   3. The shop's rules and prices (AbilityShop, AbilityData).
##   4. The real game on a short course with a checkpoint: the pickup slot is
##      restored at a retry, the saved loadout is what a run plays with; then a
##      level of the level system: its pickups are in the world and the Coin
##      Magnet takes its coins.
##   5. The loadout screen with the keyboard, a gamepad and the mouse, and its
##      button in the pause menu.
##
## Everything is counted in physics ticks or frames; the save is a scratch file.
extends SceneTree

const T := 1.0 / 120.0
const FILE := "user://test-abilities-progress.json"

var lab: Lab
var check: Check
var ui := UiLab.new()
var p: Player
var ab: Abilities
var col: Collectibles
var got: Array[String] = []

func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)            # a headless window is 64x64 otherwise
	ui.tree = self
	check = Check.new("collectibles")
	Tuning.pin(Tuning.of("first"))      # the powers' numbers below are the first build's (AbilityData.run_scale 1.0)
	_forget_file()
	lab = Lab.make(self)
	physics_frame.connect(_tick)
	await _pickup_slot()
	lab.queue_free()
	await physics_frame
	_save_and_load()
	_shop_rules()
	await _in_the_game()
	await _shop_screen()
	await _pause_menu_button()
	_forget_file()
	check.finish(self)

func _forget_file() -> void:
	var dir := DirAccess.open("user://")
	for f in dir.get_files():
		if f.begins_with(FILE.get_file().get_basename()):
			dir.remove(f)

## A finished run of a level, as a level run records it: its coins are paid.
func _finish(save: Progress, level: String, world: int, coin_ids: Array) -> int:
	return int(save.record_run({"level": level, "world": world, "index": 1, "difficulty": "standard", "time": 60.0, "stars": 0, "coins": coin_ids}).coins_gained)

## Coins in hand for the shop's checks.
func _give(save: Progress, coins: int) -> void:
	save.data.coins = save.coins() + coins

# --- helpers ----------------------------------------------------------------------

## What a course does on every running tick.
func _tick() -> void:
	if col != null and is_instance_valid(col) and p != null and is_instance_valid(p):
		col.tick(p, ab, T)

func _world() -> void:
	lab.floor_box(Vector3(0, 0, -100), Vector3(60, 1, 300))
	col = Collectibles.new()
	lab.add_child(col)
	got.clear()
	col.pickup_taken.connect(func(id: String, _kind: String) -> void: got.append(id))

func _runner(at := Vector3.ZERO) -> void:
	p = lab.spawn_player(at)
	if ab != null and is_instance_valid(ab):
		ab.free()
	ab = Abilities.new()
	lab.add_child(ab)
	ab.equip("air_dash", "slow_motion")
	ab.bind(p)

## Run along -Z (or back along +Z) until the feet pass z.
func _run_to(z: float) -> void:
	var action := "move_forward" if z < p.global_position.z else "move_back"
	lab.hold(action)
	for i in 1200:
		await physics_frame
		if (action == "move_forward") == (p.global_position.z <= z):
			break
	lab.release(action)
	await lab.ticks(40)

func _done() -> void:
	lab.release_all()
	col = null
	await lab.clear()

func _press(action: String, pressed := true) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _tap(action: String) -> void:
	_press(action)
	for i in 4:
		await physics_frame
	_press(action, false)

# --- 1. the small world --------------------------------------------------------------

func _visible_token(model: Node3D) -> bool:
	var visible_parts := 0
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree():
			if part.name == &"fx_ring":
				return false
			visible_parts += 1
	return visible_parts > 0

func _pickup_slot() -> void:
	_world()
	var shield := col.add_pickup("p.shield", "shield", Vector3(0, 1.0, -6))
	var freeze := col.add_pickup("p.freeze", "freeze", Vector3(0, 1.0, -14))
	_runner()
	await lab.ticks(10)
	var volume := Collectible.volume_of("pickup_shield")
	var hull: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/pickup_shield.hull.json"))
	var named: Array = (hull.volumes as Array).filter(func(v: Dictionary) -> bool: return String(v.name) == "pickup")
	check.ok("a pickup is taken by its model's pickup volume (the box named 'pickup' in its hull file)",
		named.size() == 1 and (volume.half as Vector3).is_equal_approx(Vector3(named[0].size[0], named[0].size[1], named[0].size[2]) * 0.5) and shield.collision_layer == Layers.PICKUPS and shield.half.is_equal_approx(volume.half) and shield.model != null and freeze.kind == "freeze",
		str(volume))
	check.ok("pickup meshes show without suspended ground projections", _visible_token(shield.model) and _visible_token(freeze.model))
	var edge := shield.global_position.x + (shield.centre as Vector3).x - (shield.half as Vector3).x - Player.RADIUS
	check.ok("...reached when the capsule touches that box, not before",
		shield.touches(Vector3(edge + 0.03, 0, -6), Player.HEIGHT) and not shield.touches(Vector3(edge - 0.03, 0, -6), Player.HEIGHT))
	await _run_to(-10.0)
	check.ok("running through a pickup puts it in the slot", ab.pickup == "shield" and got == ["p.shield"] and not shield.present)
	col.checkpoint()
	await _run_to(-18.0)
	check.ok("with the slot full the next pickup stays in the world", ab.pickup == "shield" and freeze.present and got.size() == 1)
	ab.press("pickup")
	await _run_to(-10.0)
	check.ok("once the slot is empty it is taken", ab.pickup == "freeze" and got == ["p.shield", "p.freeze"] and not freeze.present, str(got))
	col.restart(false)
	check.ok("checkpoint restart: the pickup taken before the checkpoint stays taken, the later one is back", not shield.present and freeze.present and col.pickups_held == ["p.shield"])
	col.restart(true)
	check.ok("level restart: every pickup is back", shield.present and freeze.present and col.pickups_held.is_empty())
	await _done()

# --- 2. the save ------------------------------------------------------------------------

func _save_and_load() -> void:
	var s := AbilityShop.open_progress(FILE)
	check.ok("the save is the level system's Progress", s is Progress and s.path == FILE and Progress.START_ITEMS == AbilityData.START_ITEMS and Progress.START_LOADOUT == AbilityData.START_LOADOUT and Progress.COIN_VALUE == int(AbilityData.COIN.value))
	check.ok("a new save: no coins, Air Dash and Slow Motion owned and equipped", s.coins() == 0 and s.owned() == ["air_dash", "slow_motion"] and s.loadout() == {"ability": "air_dash", "tool": "slow_motion"})
	check.ok("a finished run pays 25 for each coin", _finish(s, "t-1", 1, ["c1", "c2"]) == 50 and s.coins() == 50)
	check.ok("the same coins again pay nothing; a new one pays", _finish(s, "t-1", 1, ["c1", "c2"]) == 0 and _finish(s, "t-1", 1, ["c2", "c3"]) == 25 and s.coins() == 75)
	check.ok("the same coin id in another level is another coin", _finish(s, "t-2", 1, ["c1"]) == 25 and s.coins_found("t-1") == ["c1", "c2", "c3"] and s.coins_found("t-2") == ["c1"])
	check.ok("spending: not more than there is, not less than nothing", not s.spend(101) and not s.spend(-1) and s.spend(40) and s.coins() == 60)
	check.ok("an item is granted once; the loadout takes owned items only", s.grant("spring_heels") and not s.grant("spring_heels") and not s.set_loadout("grapple", "slow_motion") and s.set_loadout("spring_heels", "slow_motion"))
	check.ok("the save is written", s.save() == OK and FileAccess.file_exists(FILE))
	var again := AbilityShop.open_progress(FILE)
	check.ok("loaded again: the coins, the coins found, the owned items and the loadout are back",
		again.coins() == 60 and again.coins_found("t-1") == ["c1", "c2", "c3"] and again.owned() == ["air_dash", "slow_motion", "spring_heels"] and again.loadout() == {"ability": "spring_heels", "tool": "slow_motion"},
		JSON.stringify(again.data).left(300))
	check.ok("...and a coin paid before the save still pays nothing after it", _finish(again, "t-1", 1, ["c1", "c3"]) == 0 and again.coins() == 60)
	_forget_file()

# --- 3. the shop's rules -------------------------------------------------------------------

func _shop_rules() -> void:
	var prices := {}
	var worlds := {}
	for id in AbilityData.items():
		prices[id] = AbilityShop.price(id)
		worlds[id] = AbilityShop.world(id)
	check.ok("prices: Spring Heels 900, Airbag 1,500, Stomp 900, Jet Burst 1,200, Pulse Launcher 1,500, Grapple 2,500, Truck Call 3,000; the two starting items cost nothing",
		prices == {"air_dash": 0, "spring_heels": 900, "jet_burst": 1200, "grapple": 2500, "slow_motion": 0, "airbag": 1500, "stomp": 900, "pulse_launcher": 1500, "truck_call": 3000}, str(prices))
	check.ok("on sale from: World 1 Spring Heels and Airbag, World 2 Stomp and Jet Burst, World 3 Pulse Launcher, World 4 Grapple, World 5 Truck Call",
		worlds == {"air_dash": 0, "spring_heels": 1, "jet_burst": 2, "grapple": 4, "slow_motion": 0, "airbag": 1, "stomp": 2, "pulse_launcher": 3, "truck_call": 5}, str(worlds))
	var s := AbilityShop.open_progress(FILE)
	check.ok("at the start: the starting items are equipped, World 1's are for sale, the rest are locked",
		AbilityShop.state(s, "air_dash") == "equipped" and AbilityShop.state(s, "slow_motion") == "equipped" and AbilityShop.state(s, "spring_heels") == "for_sale"
		and AbilityShop.state(s, "airbag") == "for_sale" and AbilityShop.state(s, "stomp") == "locked" and AbilityShop.state(s, "truck_call") == "locked")
	check.ok("no coins: 900 short for Spring Heels, and nothing changes", AbilityShop.buy(s, "spring_heels") == "900 coins short." and s.owned().size() == 2 and s.coins() == 0)
	check.ok("an item that is not owned cannot be equipped", not AbilityShop.equip(s, "spring_heels") and AbilityShop.loadout(s).ability == "air_dash")
	_give(s, 5000)
	check.ok("with 5,000 coins: Spring Heels is bought for 900", s.coins() == 5000 and AbilityShop.buy(s, "spring_heels") == "" and s.coins() == 4100 and AbilityShop.state(s, "spring_heels") == "owned")
	check.ok("...once", AbilityShop.buy(s, "spring_heels") == "You already own it." and s.coins() == 4100)
	check.ok("a locked item is not sold whatever the balance", AbilityShop.buy(s, "grapple") == "On sale when World 4 opens." and not s.owned().has("grapple") and s.coins() == 4100)
	check.ok("equipping the power keeps the tool", AbilityShop.equip(s, "spring_heels") and AbilityShop.loadout(s) == {"ability": "spring_heels", "tool": "slow_motion"} and AbilityShop.state(s, "air_dash") == "owned")
	for i in 5:
		_finish(s, "w1-%d" % i, 1, [])
	var five := AbilityShop.state(s, "stomp")
	_finish(s, "w1-5", 1, [])
	check.ok("World 2 opens with the sixth level of World 1 finished, not the fifth", five == "locked" and s.world_open(2))
	check.ok("World 2 opens: Stomp and Jet Burst go on sale, World 3's stay locked", AbilityShop.state(s, "stomp") == "for_sale" and AbilityShop.state(s, "jet_burst") == "for_sale" and AbilityShop.state(s, "pulse_launcher") == "locked")
	check.ok("...and Stomp is bought and equipped beside the power", AbilityShop.buy(s, "stomp") == "" and AbilityShop.equip(s, "stomp") and AbilityShop.loadout(s) == {"ability": "spring_heels", "tool": "stomp"} and s.coins() == 3950)
	var again := AbilityShop.open_progress(FILE)
	check.ok("a purchase and a loadout are saved as they are made", again.coins() == 3950 and again.owned().has("stomp") and AbilityShop.loadout(again) == {"ability": "spring_heels", "tool": "stomp"})
	again.data.loadout = {"ability": "grapple", "tool": "nothing"}
	check.ok("a saved loadout that names something not owned plays as the starting one", AbilityShop.loadout(again) == {"ability": "air_dash", "tool": "slow_motion"} and AbilityShop.loadout(null) == {"ability": "air_dash", "tool": "slow_motion"})
	var total := 0
	for id in prices:
		total += int(prices[id])
	check.ok("everything together costs 11,500 coins", total == 11500, str(total))
	_forget_file()

# --- 4. the real game ------------------------------------------------------------------------

## A straight road, one van to ride at 20 m/s, pickups in its lane
## at head height above its roof, a checkpoint at 70 m and the finish at 150 m.
func _course() -> TrackCourse:
	var c := TrackCourse.new()
	c.data = {
		"id": "coins-test", "title": "Coins", "origin": Vector3.ZERO, "heading": 0.0,
		"pieces": [{"straight": 400.0}], "lanes": 2, "gaps": [], "finish_s": 150.0,
		"traffic": [{"kind": "van", "lane": 0, "s": 0.0, "speed": 20.0}], "start_vehicle": 0,
		"checkpoints": [{"at_s": 70.0, "traffic": [{"kind": "van", "lane": 0, "s": 72.0, "speed": 20.0}], "start_vehicle": 0}],
		"props": [],
		"pickups": [{"id": "freeze", "kind": "freeze", "s": 40.0, "side": -1.8, "height": 4.3}, {"id": "shield", "kind": "shield", "s": 110.0, "side": -1.8, "height": 4.3}],
	}
	c.id = "coins-test"
	c.title = "Coins"
	c.finish_s = 150.0
	c.kill_depth = 25.0
	return c

func _until(cond: Callable, limit: int) -> bool:
	for i in limit:
		if cond.call():
			return true
		await physics_frame
	return bool(cond.call())

func _in_the_game() -> void:
	var save := AbilityShop.open_progress(FILE)
	var game: Game = load("res://main.tscn").instantiate()
	game.hosted = true
	game.progress = save
	root.add_child(game)
	await physics_frame
	game.load_course(_course())
	await physics_frame
	var c: Collectibles = game.course.collectibles
	check.ok("a track's pickups are in the world (2), and no coins (a level's only)", c != null and c.coins.is_empty() and c.pickups.size() == 2 and game.collectibles == c and game.ability_hud.collectibles == c)
	await _tap("slide")
	check.ok("the run starts", await _until(func() -> bool: return game.state == Game.State.RUNNING, 20))
	check.ok("riding the van: the checkpoint at 70 m is reached", await _until(func() -> bool: return game.checkpoint == 1, 900), "s %.1f" % game.player_s)
	check.ok("the Freeze pickup taken on the way; the checkpoint banks it", c.pickups_banked == ["freeze"] and game.abilities.pickup == "freeze", "%s %s" % [str(c.pickups_held), game.abilities.pickup])
	await process_frame
	check.ok("the HUD shows the pickup in the slot", game.ability_hud.tiles.pickup.id == "freeze")
	await _until(func() -> bool: return game.player_s > 116.0, 600)
	check.ok("the Shield stays in the world, the slot being full", game.abilities.pickup == "freeze" and (c.pickups.shield as Collectible).present)
	game.player.die("test", true)
	await physics_frame
	await physics_frame
	check.ok("the runner dies", game.state == Game.State.DEAD)
	game.restart()
	await physics_frame
	check.ok("retry from the checkpoint: the banked pickup stays taken", game.checkpoint == 1 and c.pickups_held == ["freeze"] and not (c.pickups.freeze as Collectible).present and game.player_s > 60.0, "%s s %.1f" % [str(c.pickups_held), game.player_s])
	check.ok("...and the pickup slot is what it was at the checkpoint", game.abilities.pickup == "freeze")
	await _tap("use_pickup")
	check.ok("Q uses the Freeze", game.abilities.pickup == "" and game.abilities.hazards_frozen)
	check.ok("riding on: the finish", await _until(func() -> bool: return game.state == Game.State.FINISHED, 900), "s %.1f" % game.player_s)
	check.ok("the Shield went into the empty slot", game.abilities.pickup == "shield", game.abilities.pickup)
	check.ok("the run's result names what was collected", game.result().collected.pickups == 2 and game.result().abilities.uses.get("freeze", 0) == 1, str(game.result().collected))
	check.ok("a test track pays nothing and does not write the save (a level's coins are paid by its run)", save.coins() == 0 and not FileAccess.file_exists(FILE))
	game.restart_level()
	await physics_frame
	check.ok("a new run: nothing held, the slot empty, every pickup back", c.pickups_held.is_empty() and game.abilities.pickup == "" and (c.pickups.freeze as Collectible).present)
	# The loadout a run plays with is the save's.
	save.grant("spring_heels")
	save.grant("airbag")
	save.set_loadout("spring_heels", "airbag")
	game.restart_level()
	await physics_frame
	check.ok("a level restart equips the saved loadout", game.abilities.ability == "spring_heels" and game.abilities.tool == "airbag")
	game.loadout_override = {"ability": "grapple", "tool": "stomp"}
	game.restart_level()
	await physics_frame
	check.ok("--loadout plays with any items, whatever is saved", game.abilities.ability == "grapple" and game.abilities.tool == "stomp" and save.loadout().ability == "spring_heels")
	game.loadout_override = {}
	await _a_level(game, save)
	game.queue_free()
	await physics_frame
	await process_frame
	_forget_file()

## A course that lists pickups the way a level does (def.data.pickups).
class LevelLike extends TrackCourse:
	class Def extends RefCounted:
		var data := {}
	var def := Def.new()
	var progress: Object = null

## The level system's side: a level's pickups become world objects here, the
## save is shared with the course, and the Coin Magnet takes a level's coins.
func _a_level(game: Game, save: Progress) -> void:
	var like := LevelLike.new()
	var plain := _course()
	like.data = plain.data.duplicate(true)
	like.data.erase("coins")
	like.data.erase("pickups")
	like.id = "level-like"
	like.title = "Level"
	like.finish_s = 150.0
	like.kill_depth = 25.0
	like.def.data = {"pickups": [{"id": "pk1", "kind": "shield", "at": 40.0, "side": -1.8, "height": 4.3}, {"id": "pk2", "kind": "nitro", "at": 100.0, "side": -1.8, "height": 4.3}]}
	plain.free()
	game.load_course(like)
	await physics_frame
	check.ok("a level's listed pickups are in the world, and the course is handed the game's save", game.collectibles != null and game.collectibles.pickups.size() == 2 and game.collectibles.get_parent() == like and like.progress == save)
	check.ok("...and the run plays with that save's loadout", game.abilities.ability == "spring_heels" and game.abilities.tool == "airbag")
	await _tap("slide")
	await _until(func() -> bool: return game.checkpoint == 1, 900)
	check.ok("riding through the first puts it in the slot", game.abilities.pickup == "shield" and game.collectibles.pickups_held == ["pk1"] and game.collectibles.pickups_banked == ["pk1"], game.abilities.pickup)
	game.player.die("test", true)
	await physics_frame
	await physics_frame
	game.restart()
	await physics_frame
	check.ok("a checkpoint retry keeps it taken and in the slot; the one further on is still there", game.abilities.pickup == "shield" and not (game.collectibles.pickups.pk1 as Collectible).present and (game.collectibles.pickups.pk2 as Collectible).present)
	game.restart_level()
	await physics_frame
	check.ok("a level restart puts both back", (game.collectibles.pickups.pk1 as Collectible).present and game.abilities.pickup == "")
	# A real level: the Coin Magnet on the level system's own coins.
	var path := "res://levels/w1/01_clock_in.gd"
	if not ResourceLoader.exists(path) or not ResourceLoader.exists("res://src/level/level_run.gd"):
		check.ok("no level of the level system in this project: nothing to try the magnet on", true)
		return
	game.load_level(path, "standard")
	await physics_frame
	await _tap("slide")
	await _until(func() -> bool: return game.state == Game.State.RUNNING, 20)
	for i in 5:
		await physics_frame
	var course: Node = game.course
	var places: Dictionary = course.coins.places
	check.ok("level 1-1 is running with its coins in the world", game.state == Game.State.RUNNING and not places.is_empty(), "%d coins" % places.size())
	if places.is_empty():
		return
	var id := String(places.keys()[0])
	check.ok("a moving coin shows without a projection in midair", _visible_token(course.coins.nodes[id]))
	var at: Vector3 = places[id]
	check.fact("level_magnet_shortcut", "teleport: the runner is put 5 m beside coin '%s'" % id)
	game.player.global_position = at + Vector3(0, 0.5, 0) + game.road.path.right(game.road.track_s(at, game.player_s)) * 5.0
	game.player.linear_velocity = Vector3.ZERO
	for i in 6:
		await physics_frame
	check.ok("5 m beside a coin of the level: not taken", not (course.score.coins as Array).has(id) and game.player.alive)
	game.abilities.give_pickup("coin_magnet")
	await _tap("use_pickup")
	var flew := false
	for i in 40:
		await physics_frame
		if (course.score.coins as Array).has(id):
			break
		if (course.coins.nodes[id] as Node3D).global_position.distance_to(at) > 0.5:
			flew = true
	check.ok("with the Coin Magnet running it flies to the runner and the level's score takes it", (course.score.coins as Array).has(id) and flew and game.abilities.uses.get("coin_magnet", 0) == 1, "held %s" % str(course.score.coins))

# --- 5. the loadout screen ----------------------------------------------------------------------

func _shop_screen() -> void:
	var save := AbilityShop.open_progress(FILE)
	_give(save, 2450)
	var shop := ShopScreen.new()
	shop.progress = save
	root.add_child(shop)
	var events := [0, 0]
	shop.changed.connect(func() -> void: events[0] += 1)
	shop.closed.connect(func() -> void: events[1] += 1)
	await ui.frames(2)
	check.ok("the screen is hidden until it is opened", not shop.is_open and not shop.buttons.air_dash.is_visible_in_tree())
	shop.open()
	await ui.frames(4)
	check.ok("opened: every power and tool is a button (9), the equipped power has the focus", shop.is_open and shop.buttons.size() == 9 and ui.focused() == shop.buttons.air_dash, str(ui.focused()))
	var st := func(id: String) -> String: return shop.panel.state_text(id)
	check.ok("it says what each is: equipped, its price, or the world that sells it",
		st.call("air_dash") == "EQUIPPED" and st.call("spring_heels") == "900" and st.call("grapple") == "WORLD 4" and st.call("truck_call") == "WORLD 5",
		"%s | %s | %s" % [st.call("air_dash"), st.call("spring_heels"), st.call("grapple")])
	check.ok("...with its key and one line about it", LoadoutPanel.key_text("air_dash").begins_with("SHIFT") and LoadoutPanel.key_text("airbag") == "AUTOMATIC"
		and shop.buttons.stomp.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == String(AbilityData.of("stomp").line)), LoadoutPanel.key_text("air_dash"))
	check.ok("nothing is off the screen or cut off", ui.outside_screen(shop._root).is_empty() and ui.clipped_labels(shop._root).is_empty(), "%s %s" % [str(ui.outside_screen(shop._root)), str(ui.clipped_labels(shop._root))])
	# Keyboard.
	await ui.key(KEY_DOWN)
	check.ok("keyboard: Down moves to the next power", ui.focused() == shop.buttons.spring_heels, str(ui.focused()))
	await ui.key(KEY_ENTER)
	check.ok("keyboard: Enter buys and equips it (2450 - 900 coins)", save.coins() == 1550 and save.owned().has("spring_heels") and save.loadout().ability == "spring_heels" and shop.message == "Spring Heels bought and equipped." and st.call("spring_heels") == "EQUIPPED" and st.call("air_dash") == "OWNED", shop.message)
	await ui.key(KEY_DOWN)
	await ui.key(KEY_ENTER)
	check.ok("keyboard: Enter on a locked item says when it goes on sale and takes nothing", ui.focused() == shop.buttons.jet_burst and shop.message == "On sale when World 2 opens." and save.coins() == 1550, shop.message)
	await ui.key(KEY_RIGHT)
	check.ok("keyboard: Right moves to the tools", (shop.buttons.values() as Array).has(ui.focused()) and AbilityData.slot_of(shop.buttons.find_key(ui.focused())) == "tool", str(ui.focused()))
	await ui.key(KEY_ESCAPE)
	check.ok("keyboard: Esc closes", not shop.is_open and not shop.buttons.air_dash.is_visible_in_tree() and events[1] == 1)
	# Gamepad.
	shop.open()
	await ui.frames(4)
	check.ok("opened again: the focus is on the power now equipped", ui.focused() == shop.buttons.spring_heels)
	await ui.pad(JOY_BUTTON_DPAD_UP)
	await ui.pad(JOY_BUTTON_A)
	check.ok("gamepad: D-pad up and A equip Air Dash again", save.loadout().ability == "air_dash" and shop.message == "Air Dash equipped." and save.coins() == 1550, shop.message)
	await ui.pad(JOY_BUTTON_B)
	check.ok("gamepad: B closes", not shop.is_open and events[1] == 2)
	# Mouse.
	shop.open()
	await ui.frames(4)
	await ui.click(shop.buttons.airbag)
	check.ok("mouse: a click on Airbag buys and equips it (1550 - 1500 coins)", save.coins() == 50 and save.loadout() == {"ability": "air_dash", "tool": "airbag"} and shop._coins.text == "50 COINS", "%d %s" % [save.coins(), str(save.loadout())])
	await ui.click(shop.buttons.spring_heels)
	check.ok("mouse: a click on an owned item equips it", save.loadout().ability == "spring_heels")
	await ui.click(shop.buttons.spring_heels)
	check.ok("mouse: a click on the equipped item changes nothing", save.loadout().ability == "spring_heels" and shop.message == "Spring Heels is equipped." and events[0] == 4, "%s %d" % [shop.message, events[0]])
	await ui.click(shop.close_button)
	check.ok("mouse: Close closes", not shop.is_open and events[1] == 3)
	var again := AbilityShop.open_progress(FILE)
	check.ok("what was bought and equipped on the screen is in the save file", again.coins() == 50 and again.owned().has("airbag") and again.owned().has("spring_heels") and again.loadout() == {"ability": "spring_heels", "tool": "airbag"})
	shop.queue_free()
	await ui.frames(2)
	_forget_file()

## A run started on its own (not from the menus) has the menus' pause menu;
## the loadout screen adds its button there.
func _pause_menu_button() -> void:
	if not ResourceLoader.exists("res://src/ui/run_overlay.gd"):
		check.ok("no pause menu of the menus in this project: nothing to hook", true)
		return
	var save := AbilityShop.open_progress(FILE)
	var game: Game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await ui.frames(3)
	var overlay := game.get_node_or_null("RunOverlay")
	var shop := ShopScreen.install(game, save)
	await ui.frames(3)
	check.ok("the pause menu has a LOADOUT button after Settings", overlay != null and shop.pause_button != null and shop.pause_button.get_index() == (overlay.pause_screen.buttons.settings as Button).get_index() + 1)
	if overlay == null or shop.pause_button == null:
		game.queue_free()
		return
	await ui.key(KEY_W, 4)
	await ui.physics(10)
	check.ok("the run is under way", game.state == Game.State.RUNNING)
	await ui.key(KEY_ESCAPE)
	await ui.frames(3)
	check.ok("Esc pauses", game.paused and overlay.pause_screen.is_visible_in_tree() and ui.focused() == overlay.pause_screen.buttons.resume)
	for i in 3:
		await ui.key(KEY_DOWN)
	check.ok("Down three times is still Settings", ui.focused() == overlay.pause_screen.buttons.settings, str(ui.focused()))
	await ui.key(KEY_DOWN)
	check.ok("once more is LOADOUT", ui.focused() == shop.pause_button, str(ui.focused()))
	check.ok("the pause menu still fits the screen", ui.outside_screen(overlay.pause_screen).is_empty(), str(ui.outside_screen(overlay.pause_screen)))
	await ui.key(KEY_ENTER)
	await ui.frames(4)
	check.ok("Enter opens the loadout screen over the paused run", shop.is_open and game.paused and not overlay.pause_screen.is_visible_in_tree() and ui.focused() == shop.buttons.air_dash)
	var t := game.run_time
	await ui.physics(30)
	await ui.key(KEY_ESCAPE)
	await ui.frames(4)
	check.ok("Esc closes it back to the pause menu, the run still paused, the clock where it was", not shop.is_open and game.paused and overlay.pause_screen.is_visible_in_tree() and ui.focused() == shop.pause_button and game.run_time == t)
	await ui.key(KEY_ESCAPE)
	await ui.frames(3)
	check.ok("Esc again resumes the run", not game.paused and not overlay.pause_screen.is_visible_in_tree())
	# Opened on its own (the run flag --shop does this at the start).
	shop.open()
	await ui.frames(4)
	check.ok("opened without the pause menu it pauses the run itself", shop.is_open and game.paused and not overlay.pause_screen.is_visible_in_tree())
	await ui.key(KEY_ESCAPE)
	await ui.frames(3)
	check.ok("...and closing it resumes", not shop.is_open and not game.paused and not overlay.pause_screen.is_visible_in_tree())
	game.queue_free()
	await ui.frames(3)
	_forget_file()
