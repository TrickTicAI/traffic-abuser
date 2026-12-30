## The level validator as a command:
##
##   godot --headless --path <project> --script res://tools/level/validate.gd -- \
##       --level=<level .gd, LevelDef .json or a folder> [--out=<folder>] [--difficulty=all]
##   godot ... --script res://tools/level/validate.gd -- --all [--out=<folder>]
##
## One level: prints its report as text. A folder (or --all, which is
## res://levels/): validates every level script (.gd) under it, prints each
## level's verdict and failures, then a summary. With --out every level's
## <level id>.validation.json and <level id>.validation.txt are written there.
## --difficulty is all (the default), one of easy, standard, brutal, extreme, or a
## comma list.
##
## Exit codes: 0 no hard rule fails on any level and difficulty asked for; 1 a
## hard rule fails; 2 the command could not run (bad arguments, a level that
## cannot be read).
extends SceneTree

func _init() -> void:
	quit(_run())

func _run() -> int:
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			return _usage("unexpected argument '%s'" % a)
		var kv := a.trim_prefix("--").split("=", true, 1)
		if not ["level", "out", "difficulty", "all", "tuning"].has(kv[0]):
			return _usage("unknown option '%s'" % a)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("tuning"):
		# Another movement preset: the level scripts are built again with these numbers.
		var changes := LevelTuning.parse(String(args.tuning))
		if changes.is_empty():
			return _usage("--tuning takes numbers such as run=12.5,traffic=1.25 (keys: %s)" % ", ".join(LevelTuning.BASE.keys()))
		LevelTuning.use(changes)
	if args.has("all"):
		args.level = "res://levels"
	if String(args.get("level", "")) == "":
		return _usage("--level or --all is required")
	var diffs: Array = []
	var asked := String(args.get("difficulty", "all"))
	for d: String in (LevelValidator.DIFFICULTIES if asked == "all" else Array(asked.split(","))):
		if not LevelValidator.DIFFICULTIES.has(d.strip_edges()):
			return _usage("unknown difficulty '%s'" % d)
		if not diffs.has(d.strip_edges()):
			diffs.append(d.strip_edges())
	var out := String(args.get("out", ""))
	if out != "" and not (out.is_absolute_path() or out.begins_with("res://") or out.begins_with("user://")):
		out = OS.get_environment("PWD").path_join(out)
	var level := _project_path(String(args.level))
	if DirAccess.dir_exists_absolute(level):
		return _many(level, diffs, out)
	var def := _load(level, String(args.level))
	if def == null:
		return 2
	var report := LevelValidator.validate(def, diffs)
	var text := LevelValidator.text(report)
	print(text)
	if out != "" and not _save(out, def, report, text, String(args.level)):
		return 2
	return 0 if bool(report.ok) else 1

## Every level script under a folder: each one's verdict and failures, then a summary.
func _many(folder: String, diffs: Array, out: String) -> int:
	var paths: Array[String] = []
	_scripts(folder, paths)
	paths.sort()         # paths are unique, so the order is fixed
	if paths.is_empty():
		print("validate: no level scripts under %s" % folder)
		return 0
	var failed: Array[String] = []
	var unreadable := 0
	for path in paths:
		var def := _load(path, path)
		if def == null:
			unreadable += 1
			continue
		var report := LevelValidator.validate(def, diffs)
		print(LevelValidator.summary(report) + "  (%s)" % path)
		if out != "" and not _save(out, def, report, LevelValidator.text(report), path):
			return 2
		if not bool(report.ok):
			failed.append(def.id() if def.id() != "" else path.get_file())
	print("validate: %d level%s on %s: %d pass, %d fail%s%s" % [paths.size(), "" if paths.size() == 1 else "s", ", ".join(diffs),
		paths.size() - failed.size() - unreadable, failed.size(), " (%s)" % ", ".join(failed) if not failed.is_empty() else "",
		", %d could not be read" % unreadable if unreadable > 0 else ""])
	if unreadable > 0:
		return 2
	return 0 if failed.is_empty() else 1

func _scripts(folder: String, into: Array[String]) -> void:
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() == "gd":
			into.append(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		_scripts(folder.path_join(d), into)

func _save(dir: String, def: LevelDef, report: Dictionary, text: String, asked: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		printerr("validate: cannot make the folder %s" % dir)
		return false
	var name := def.id() if def.id() != "" else asked.get_file().get_basename()
	if not _write(dir.path_join(name + ".validation.json"), JSON.stringify(report, "\t", false) + "\n") \
			or not _write(dir.path_join(name + ".validation.txt"), text):
		return false
	print("validate: wrote %s.validation.json and .txt in %s" % [name, dir])
	return true

## A level script runs through the builder; a .json file is a saved LevelDef.
func _load(p: String, path: String) -> LevelDef:
	if p.get_extension() == "json":
		var def := LevelDef.load_file(p)
		if def == null:
			printerr("validate: %s is not a readable LevelDef JSON file" % path)
		return def
	if p.get_extension() != "gd":
		printerr("validate: --level must be a level script (.gd) or a LevelDef (.json), not %s" % path)
		return null
	if not FileAccess.file_exists(p):
		printerr("validate: no level script at %s" % path)
		return null
	return LevelBuilder.from_script(p)

## Scripts load best by their res:// path: a path inside the game folder
## (or a relative one) is turned into one.
func _project_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return path.trim_suffix("/")
	var abs := path if path.is_absolute_path() else OS.get_environment("PWD").path_join(path)
	abs = abs.simplify_path().trim_suffix("/")
	var local := ProjectSettings.localize_path(abs)
	if local.begins_with("res://"):
		return local
	# The scratch project links the game's folders, so match on the game folder's name.
	var marker := "/traffic-abuser/"
	var at := (abs + "/").rfind(marker)
	if at >= 0:
		var candidate := ("res://" + (abs + "/").substr(at + marker.length())).trim_suffix("/")
		if FileAccess.file_exists(candidate) or DirAccess.dir_exists_absolute(candidate):
			return candidate
	return abs

func _write(path: String, content: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("validate: cannot write %s" % path)
		return false
	f.store_string(content)
	return true

func _usage(problem: String) -> int:
	printerr("validate: %s\nusage: godot --headless --path <project> --script res://tools/level/validate.gd -- --level=<level .gd, .json or folder> | --all [--out=<folder>] [--difficulty=all|easy|standard|brutal|extreme] [--tuning=run=12.5,traffic=1.25]" % problem)
	return 2
