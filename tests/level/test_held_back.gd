## A level held back from the build (LevelBuilder.hold_back(why)): merged,
## sound, but not yet passing at the movement the game ships with. One flag in
## the level's own file does two things, and this test holds them together:
## the menus keep the level locked (the level list gives it a problem, the
## path a broken script takes), and the bot lines do not play it
## (bot_check.gd reads the same flag). A direct start still loads it.
##
## On fixtures, and on the real levels: every held-back level is locked in
## the menus' data, no level is locked without being held back, and Continue
## never leads to one.
extends "res://tests/level/check.gd"

const FIXTURES := "res://tests/level/fixtures/held_back"
const SAVE := "user://test_held_back_progress.json"

func _initialize() -> void:
	await process_frame
	# ---- the flag on fixtures ----------------------------------------------------------
	var def := LevelBuilder.from_script(FIXTURES + "/w1/02_held.gd")
	ok(LevelBuilder.problems(def).is_empty() and String(def.data.held_back) == "it does not pass at the shipped preset yet",
		"a held-back level is a sound level that carries the reason: %s" % [LevelBuilder.problems(def)])
	ok(String(LevelBuilder.from_script(FIXTURES + "/w1/01_open.gd").data.held_back) == "", "a level is in the build unless it says otherwise")
	var b := LevelBuilder.new()
	b.level("fx-silent", "Silent").world(1, 3).hold_back("  ")
	has_text(LevelBuilder.problems(b.build()), "say why", "holding a level back without a reason is a mistake in the script")
	var list := LevelList.new(FIXTURES)
	var held := list.find("fx-held")
	ok(held.get("held_back", "") == "it does not pass at the shipped preset yet" and held.get("problems", []) == [LevelList.HELD_BACK + "it does not pass at the shipped preset yet"],
		"the level list gives it the reason as its one problem: %s" % [held.get("problems", [])])
	ok(not list.find("fx-open").has("problems") and not list.find("fx-open").has("held_back"), "and nothing to the level beside it")
	ok(list.load("fx-held") == null and list.load("fx-open") != null, "the list does not load a held-back level (the menus' way in)")
	ok(list.held_back().map(func(e: Dictionary) -> String: return e.id) == ["fx-held"], "held_back() names the held-back levels")
	var direct := LevelRun.create(FIXTURES + "/w1/02_held.gd")
	ok(direct.problems.is_empty() and direct.def != null, "a direct start by its path loads it: %s" % [direct.problems])
	direct.free()

	# ---- the real levels, as the menus read them ----------------------------------------
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var data := UiData.open(SAVE)
	var real_held: Array = []
	var locked_otherwise: Array = []
	var open_but_held: Array = []
	for e: Dictionary in data.levels:
		var is_held := String(LevelBuilder.from_script(String(e.path)).data.get("held_back", "")) != ""
		if is_held:
			real_held.append(String(e.id))
			if data.level_open(e):
				open_but_held.append(String(e.id))
		elif e.has("problems"):
			locked_otherwise.append("%s: %s" % [e.id, e.problems])
	print("held back from the build: %s" % [real_held])
	ok(open_but_held.is_empty(), "every level held back from the build is locked in the menus: %s" % [open_but_held])
	ok(locked_otherwise.is_empty(), "no level is locked by a problem without being held back: %s" % [locked_otherwise])
	var first_world_open := 0
	for e: Dictionary in data.world_levels(1):
		if data.level_open(e):
			first_world_open += 1
	ok(first_world_open >= Progress.WORLD_OPENS_AT, "World 1 still has the %d open levels that open World 2 (%d)" % [Progress.WORLD_OPENS_AT, first_world_open])
	var go := data.suggested()
	ok(not go.is_empty() and not real_held.has(String(go.id)), "Continue leads to an open level (%s)" % go.get("id", "none"))
	for id: String in real_held:
		var run := LevelRun.create(String(data.find(id).path))
		ok(run.problems.is_empty(), "%s still loads by a direct start, for the bot and the tools: %s" % [id, run.problems])
		run.free()
	done()
