extends SceneTree

func _initialize() -> void:
	var c := Check.new("cannon")
	var def := LevelBuilder.from_script("res://src/level/arena/flywheel.gd")
	var a := LevelPlan.make(def).arena
	var f := ArenaFight.new(a)
	var dock := String(a.targets[0])
	c.ok("no empty shot", f.land(dock) == 0 and f.hp == 3)
	f.land(a.items[0])
	c.ok("one shell, one shot", f.land(dock) == 1 and f.hp == 2 and f.cargo == 0)
	c.ok("no automatic repeat", f.land(dock) == 0 and f.deliveries == 1)
	for i in range(1, 4):
		f.land(a.items[i])
	c.ok("volley counts each shell once", f.land(dock) == 3 and f.shots == 4 and f.deliveries == 2)
	c.ok("overkill cannot skip a stage", f.stage == 1 and f.hp == 3)
	var bad := LevelDef.from_json(def.to_json())
	bad.data.arena.targets = [a.items[2]]
	c.ok("reject ambiguous item and delivery target", not LevelValidator.validate(bad).ok)
	bad = LevelDef.from_json(def.to_json())
	bad.data.arena.targets.clear()
	c.ok("validator requires a target", not LevelValidator.validate(bad).ok)
	c.finish(self)
