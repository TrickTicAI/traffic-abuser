## The build list (levels/build_levels.txt, UiData.BUILD_LIST): the levels an
## exported build lets the menus start. On the real levels and a scratch
## Progress: the file's format (ids, "#" comments, blank lines); the list the
## game ships names real, sound levels; run from the project the menus read no
## list; with a list of one id every other level is locked exactly as a level
## held back from the build is (the same "Not in this build yet" problem),
## Continue and Next stay inside the build (Next skips a level off the list
## and stops at the last one), and the level select shows it through the real
## App; with no file, or a file of comments only, every level opens as before.
extends SceneTree

const ONE := "user://test-build-list-one.txt"
const TWO := "user://test-build-list-two.txt"
const EMPTY := "user://test-build-list-empty.txt"
const MISSING := "user://test-build-list-missing.txt"
const SAVE := "user://test-build-list-progress.json"
const FIRST := "w1-01-clock-in"

var check := Check.new("ui/build_list")
var lab := UiLab.new()

func _initialize() -> void:
	await process_frame
	var plain := UiData.build_list
	check.ok("run from the project the menus read no build list (only an exported game does)", plain == "" and not OS.has_feature("template"), plain)
	var real := LevelList.new().all()
	var third := _by_code(real, 1, 3)
	_write(ONE, "# a test build\n\n  %s   # the first level\n#w1-02-fast-lane\n" % FIRST)
	_write(TWO, "%s\n%s\n%s\n" % [FIRST, String(third.id), FIRST])
	_write(EMPTY, "# nothing in this build yet\n\n")
	if FileAccess.file_exists(MISSING):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MISSING))
	file_format()
	shipped_list(real)
	with_no_list(real)
	with_one(real)
	with_two(third)
	await through_the_app()
	UiData.build_list = plain
	check.finish(self)

func file_format() -> void:
	check.ok("ids one per line; comments, blank lines and spaces are skipped", UiData.read_build_list(ONE) == PackedStringArray([FIRST]), str(UiData.read_build_list(ONE)))
	check.ok("an id listed twice counts once", UiData.read_build_list(TWO).size() == 2, str(UiData.read_build_list(TWO)))
	check.ok("an absent file, a file of comments and no path list nothing",
		UiData.read_build_list(MISSING).is_empty() and UiData.read_build_list(EMPTY).is_empty() and UiData.read_build_list("").is_empty())

## The file the game ships: only ids of real levels with no problems (a typo
## would lock every level of the build).
func shipped_list(real: Array) -> void:
	var ids := UiData.read_build_list(UiData.BUILD_LIST)
	var bad: Array = []
	for id: String in ids:
		var e := _by_id(real, id)
		if e.is_empty() or e.has("problems"):
			bad.append(id)
	check.ok("the shipped build list names only real levels with no problems", not ids.is_empty() and bad.is_empty(), "%s (bad: %s)" % [ids, bad])
	var campaign := PackedStringArray([FIRST, "w1-02-fast-lane", "w1-03-spill", "w1-04-double-decker",
		"w1-05-toll", "w1-06-contraflow", "w1-07-tanker-run", "w1-08-last-exit", "w1-09-black-tide",
		"w2-01-dust-off", "w2-02-tipper", "w2-03-rockfall", "w2-04-narrows",
		"w2-05-bridge-out", "w2-06-devils-draft", "w2-07-terraces", "w2-08-dam-run", "w2-09-freefall"])
	check.ok("the shipped build lists both worlds with After Hours in order", ids == campaign, str(ids))

func with_no_list(real: Array) -> void:
	for path: String in ["", MISSING, EMPTY]:
		UiData.build_list = path
		var data := _open()
		var same := data.levels.size() == real.size()
		for i in mini(data.levels.size(), real.size()):
			same = same and data.levels[i] == real[i]
		check.ok("no build list (%s): the menus' levels are the level list's, untouched" % (path if path != "" else "no path"), same and data.build_ids.is_empty())
		var w1 := data.world_levels(1)
		check.ok("...every World 1 level opens unless it is held back in its own script (%s)" % path,
			w1.all(func(e: Dictionary) -> bool: return data.level_open(e) != (e.has("held_back") or e.index == LevelCatalog.AFTER_HOURS)))

func with_one(real: Array) -> void:
	UiData.build_list = ONE
	var data := _open()
	check.ok("one id: the list read is that id", data.build_ids == PackedStringArray([FIRST]), str(data.build_ids))
	var first := data.find(FIRST)
	check.ok("its level opens and carries nothing new", data.level_open(first) and first == _by_id(real, FIRST))
	var wrong: Array = []
	for e: Dictionary in data.levels:
		if String(e.id) == FIRST:
			continue
		var before := _by_id(real, String(e.id))
		var problems: Array = e.get("problems", [])
		var held_text := LevelList.HELD_BACK + UiData.NOT_ON_BUILD_LIST
		var as_held := data.level_open(e) == false and e.has("held_back") and problems.size() > 0 and String(problems[0]).begins_with(LevelList.HELD_BACK)
		if before.has("held_back"):
			as_held = as_held and e == before            # held back in its own script: left as it was
		else:
			as_held = as_held and String(e.held_back) == UiData.NOT_ON_BUILD_LIST and problems.has(held_text)
		if not as_held:
			wrong.append("%s %s" % [e.id, problems])
	check.ok("every other level, in every world, is locked as a held-back level is: 'Not in this build yet'", wrong.is_empty() and data.levels.size() > 1, str(wrong))
	var next := data.next_of(FIRST)
	check.ok("Next after 1-1 stops: nothing else is in the build, not even a closed world's first level", next.is_empty(), str(next.get("id", "none")))
	check.ok("Continue offers 1-1", data.suggested().get("id", "") == FIRST, str(data.suggested().get("id", "none")))
	check.ok("the level list itself is unchanged (bot suites, guards and --level starts read it)",
		LevelList.new().all() == real and LevelList.new().find(String(_by_code(real, 1, 2).id)).get("held_back", "") != UiData.NOT_ON_BUILD_LIST)

func with_two(third: Dictionary) -> void:
	UiData.build_list = TWO
	var data := _open()
	var two := data.levels.filter(data.level_open).map(func(e: Dictionary) -> String: return String(e.id))
	check.ok("two ids: exactly those levels open", two == [FIRST, String(third.id)], str(two))
	var next := data.next_of(FIRST)
	check.ok("Next after 1-1 skips 1-2 (off the list) to 1-3", next.get("id", "") == third.id and data.level_open(next), str(next.get("id", "none")))
	check.ok("Next after 1-3 stops (the last level in the build)", data.next_of(String(third.id)).is_empty(), str(data.next_of(String(third.id)).get("id", "none")))

## The real App on the one-id list: the level select locks the second card
## with the held-back text, it cannot be started, and the results screen's
## Next is "last level"; then, with no list, every World 1 level opens again.
func through_the_app() -> void:
	UiData.build_list = ONE
	UiLab.fresh_files()
	var app: App = await lab.start(self)
	check.ok("App reads the build list", app.data.build_ids == PackedStringArray([FIRST]), str(app.data.build_ids))
	check.ok("main menu: Continue names 1-1", "1-1" in app.main_menu.buttons.continue.text, app.main_menu.buttons.continue.text)
	app.show_levels()
	await lab.frames(2)
	var ls := app.level_select
	var c0 := ls.cards[0].get_child(0)
	var c1 := ls.cards[1].get_child(0)
	check.ok("level select: 1-1's card is open", ls.card_ids[0] == FIRST and not (c0.get_node("Lock") as Control).visible and (c0.get_node("Best") as Label).text == "NOT FINISHED")
	check.ok("level select: 1-2's card is locked and says it is not in this build",
		(c1.get_node("Lock") as Control).visible and (c1.get_node("Best") as Label).text == "NOT IN THIS BUILD YET", (c1.get_node("Best") as Label).text)
	ls.cards[1].grab_focus()
	await lab.frames(2)
	check.ok("level select: 1-2's detail says NOT IN THIS BUILD YET and PLAY is locked",
		ls.focused_id == ls.card_ids[1] and ls._d_next.text == "NOT IN THIS BUILD YET" and ls.play_button.disabled, ls._d_next.text)
	await lab.key(KEY_ENTER)
	await lab.frames(2)
	check.ok("Enter on 1-2 starts nothing", app.screen == "levels" and app.game == null, app.screen)
	app.show_setup(String(ls.card_ids[1]), "standard")
	check.ok("its run setup cannot be opened", app.screen == "levels")
	app.level_id = FIRST
	check.ok("the results screen's Next after 1-1 leads nowhere (LAST LEVEL)", app._next().is_empty(), str(app._next().get("id", "none")))
	app.next_level()
	await lab.frames(2)
	check.ok("...and pressing it starts nothing", app.game == null and app.screen == "levels", app.screen)
	await lab.stop()

	UiData.build_list = ""
	UiLab.fresh_files()
	app = await lab.start(self)
	app.show_levels()
	await lab.frames(2)
	var w1 := app.data.world_levels(1)
	c1 = app.level_select.cards[1].get_child(0)
	check.ok("no build list: every World 1 level opens as before (held back in its own script aside)",
		app.data.build_ids.is_empty() and w1.all(func(e: Dictionary) -> bool: return app.data.level_open(e) != (e.has("held_back") or e.index == LevelCatalog.AFTER_HOURS))
		and (c1.get_node("Lock") as Control).visible == w1[1].has("held_back"))
	await lab.stop()

func _open() -> UiData:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	return UiData.open(SAVE)

static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

static func _by_id(levels: Array, id: String) -> Dictionary:
	for e: Dictionary in levels:
		if String(e.id) == id:
			return e
	return {}

static func _by_code(levels: Array, world: int, index: int) -> Dictionary:
	for e: Dictionary in levels:
		if int(e.world) == world and int(e.index) == index:
			return e
	return {}
