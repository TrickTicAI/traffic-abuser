## Prints a level's basic facts as one JSON line (`LEVEL_FACTS {...}`), or its
## problems (`PROBLEM ...`). Used by tools/level/evidence.sh.
##   godot --headless --path . --script res://tools/level/facts.gd -- res://levels/w1/01_clock_in.gd
extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("PROBLEM no level given")
		quit(2)
		return
	var def := LevelBuilder.from_script(args[0])
	var problems := LevelBuilder.problems(def)
	for p in problems:
		print("PROBLEM ", p)
	if not problems.is_empty():
		quit(1)
		return
	var d := def.data
	print("LEVEL_FACTS " + JSON.stringify({"id": def.id(), "name": d.name, "world": d.world, "index": d.index,
		"fast": d.stars.fast, "par": d.stars.par, "one_star": d.stars.one_star, "finish": def.finish_at(),
		"coins": (d.coins as Array).size(), "sections": (d.sections as Array).size()}))
	quit(0)
