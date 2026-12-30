## Every level the game ships, read from the level scripts in
## res://levels/w<world>/*.gd. The menus show this list; the game loads a level
## from it by id.
##
## Each entry is plain data:
##   {id, name, world, index, idea, path, stars {fast, par, one_star},
##    ranks {c, b, a, s} (score thresholds; all 0 until set),
##    coins (how many the level has), dare ({} or {id, text})}
## plus `problems` (a list of messages) only when the script has problems. A
## script with problems is listed, never loaded by the game, and never stops
## the list from being built.
## A level held back from the build (LevelBuilder.hold_back(why)) is a sound
## script that the menus must not start: its entry has `held_back` (the
## reason) and that reason as its problem, so everything that locks a broken
## level locks it too. held_back() says which levels those are.
##
## Building the list runs every level script once, so it is kept per root
## folder and shared by every LevelList on that folder; refresh() builds it
## again (after a level file changed).
class_name LevelList
extends RefCounted

const ROOT := "res://levels"
## How a held-back level's problem begins.
const HELD_BACK := "Not in this build yet: "

## root folder -> sorted entries. Shared so each menu screen does not rebuild it.
static var _cache := {}

var root := ROOT

## `folder` is where the w<world> folders are; tests point it at fixtures.
func _init(folder := ROOT) -> void:
	root = folder.trim_suffix("/")

## All levels, sorted by world, then index, then id.
func all() -> Array[Dictionary]:
	if not _cache.has(root):
		_cache[root] = _build()
	var out: Array[Dictionary] = []
	out.assign((_cache[root] as Array).duplicate(true))
	return out

## Builds the list again from the scripts.
func refresh() -> void:
	_cache[root] = _build()

## The entry with this id, or {} when there is none.
func find(id: String) -> Dictionary:
	for e: Dictionary in all():
		if String(e.id) == id:
			return e
	return {}

## The levels held back from the build: sound scripts the menus keep locked.
func held_back() -> Array[Dictionary]:
	return all().filter(func(e: Dictionary) -> bool: return e.has("held_back"))

## A fresh LevelDef for the level, or null when there is no such level or its
## script has problems (LevelBuilder.problems() on a direct build says which).
func load(id: String) -> LevelDef:
	var e := find(id)
	if e.is_empty() or e.has("problems"):
		return null
	var def := LevelBuilder.from_script(String(e.path))
	return def if LevelBuilder.problems(def).is_empty() else null

# ---- internals ----------------------------------------------------------------

func _build() -> Array:
	var entries: Array = []
	for folder: String in DirAccess.get_directories_at(root):
		var world := _world_of(folder)
		if world <= 0:
			continue
		var dir := "%s/%s" % [root, folder]
		for script: String in _scripts(dir):
			entries.append(_entry("%s/%s" % [dir, script], world))
	# sort_custom is not stable: the id (and then the path) break every tie.
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.world) != int(b.world):
			return int(a.world) < int(b.world)
		if int(a.index) != int(b.index):
			return int(a.index) < int(b.index)
		if String(a.id) != String(b.id):
			return String(a.id) < String(b.id)
		return String(a.path) < String(b.path))
	return entries

## "w2" -> 2; any other folder name -> 0.
static func _world_of(folder: String) -> int:
	if not folder.begins_with("w") or not folder.substr(1).is_valid_int():
		return 0
	return int(folder.substr(1))

## The level scripts in a folder, by name. An exported game may list a script
## as name.gd.remap or name.gdc; both are loaded by their .gd path.
static func _scripts(dir: String) -> Array[String]:
	var names := {}
	for f: String in DirAccess.get_files_at(dir):
		var name := f.trim_suffix(".remap")
		if name.ends_with(".gdc"):
			name = name.trim_suffix(".gdc") + ".gd"
		if name.ends_with(".gd"):
			names[name] = true
	var out: Array[String] = []
	out.assign(names.keys())
	out.sort()
	return out

static func _entry(path: String, folder_world: int) -> Dictionary:
	var def := LevelBuilder.from_script(path)
	var d := def.data
	var problems: Array[String] = LevelBuilder.problems(def)
	var file := path.get_file().get_basename()
	var world := int(d.get("world", 0))
	var index := int(d.get("index", 0))
	if world == 0:
		world = folder_world
	elif world != folder_world:
		problems.append("%s: the level says world %d but is in folder w%d" % [path.get_file(), world, folder_world])
	if index == 0:
		# A script that never got as far as world() still sorts by its file name.
		var digits := ""
		for c in file:
			if c < "0" or c > "9":
				break
			digits += c
		index = int(digits) if digits != "" else 99
	var stars: Dictionary = d.get("stars", {})
	var ranks: Dictionary = d.get("ranks", {})
	var entry := {
		"id": String(d.get("id", "")) if String(d.get("id", "")) != "" else file,
		"name": String(d.get("name", "")),
		"world": world,
		"index": index,
		"idea": String(d.get("idea", "")),
		"path": path,
		"stars": {"fast": float(stars.get("fast", 0.0)), "par": float(stars.get("par", 0.0)),
			"one_star": float(stars.get("one_star", 0.0))},
		"ranks": {"c": float(ranks.get("c", 0.0)), "b": float(ranks.get("b", 0.0)), "a": float(ranks.get("a", 0.0)),
			"s": float(ranks.get("s", 0.0))},
		"coins": (d.get("coins", []) as Array).size(),
		"dare": _dare(d.get("dare", {})),
	}
	var held := String(d.get("held_back", ""))
	if held != "":
		entry.held_back = held
		problems.append("%s%s" % [HELD_BACK, held])
	if not problems.is_empty():
		entry.problems = problems
	return entry

## The level's dare as {id, text}, or {} when it has none.
static func _dare(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY or String((value as Dictionary).get("id", "")) == "":
		return {}
	return {"id": String(value.id), "text": String((value as Dictionary).get("text", ""))}
