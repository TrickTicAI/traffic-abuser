## Draws the 2D map of a level: a picture to judge without running the game.
##
##   godot --headless --path <project> --script res://tools/level/map.gd -- \
##       --level=<level .gd or LevelDef .json> --out=<folder> [--difficulty=standard]
##
## <project> is the folder tools/level/dev-scratch.sh prints. Writes
## <level id>.map.png and <level id>.map.svg into the folder and prints their
## paths. A level with data problems is still drawn when it can be, with the
## problems printed; one that cannot be read or drawn ends with exit code 1
## and a plain message.
extends SceneTree

func _init() -> void:
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			args[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
		elif a.begins_with("--"):
			args[a.substr(2)] = "yes"
	quit(run(args))

## Runs the tool with parsed arguments; returns the exit code.
func run(args: Dictionary) -> int:
	if not args.has("level") or not args.has("out"):
		printerr("usage: --level=<level .gd or .json> --out=<folder> [--difficulty=easy|standard|brutal|extreme]")
		return 2
	var path := String(args.level)
	var difficulty := String(args.get("difficulty", "standard"))
	if not LevelCatalog.DIFFICULTY.has(difficulty):
		printerr("unknown difficulty '%s': use easy, standard, brutal or extreme" % difficulty)
		return 2
	var def := read_level(path)
	if def == null:
		printerr("cannot read the level: %s" % _why_unreadable(path))
		return 1
	var problems := LevelBuilder.problems(def)
	var why := LevelMap.cannot_draw(def)
	if why != "":
		for p in problems:
			printerr("problem: " + p)
		printerr("cannot draw %s: %s" % [path.get_file(), why])
		return 1
	if not problems.is_empty():
		print("%s has %d data problem%s (drawn anyway):" % [path.get_file(), problems.size(), "" if problems.size() == 1 else "s"])
		for p in problems:
			print("  - " + p)
	var map := LevelMap.draw(def, difficulty)
	if map.no_traffic != "":
		print("traffic not drawn: " + map.no_traffic)
	var out := String(args.out)
	if out.is_relative_path() and not out.begins_with("res://") and not out.begins_with("user://"):
		out = OS.get_environment("PWD").path_join(out) if OS.get_environment("PWD") != "" else out
	var written := map.save(out)
	if written.is_empty():
		printerr("cannot write the map into %s" % out)
		return 1
	for w in written:
		print(ProjectSettings.globalize_path(w).simplify_path())
	return 0

## A level from a script (.gd) or data (.json); null when it cannot be read.
static func read_level(path: String) -> LevelDef:
	if path.get_extension().to_lower() == "json":
		return LevelDef.load_file(path)
	if path.get_extension().to_lower() != "gd":
		return null
	if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
		return null
	var def := LevelBuilder.from_script(path)
	# A script that cannot be loaded at all gives an empty definition with one problem.
	if def.id() == "" and def.data.road.pieces.is_empty():
		return null
	return def

static func _why_unreadable(path: String) -> String:
	if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
		return "no file at %s" % path
	match path.get_extension().to_lower():
		"json":
			return "%s is not a level in JSON" % path
		"gd":
			return "%s is not a level script (it needs func define(b: LevelBuilder) -> void)" % path
	return "%s is neither a level script (.gd) nor level data (.json)" % path
