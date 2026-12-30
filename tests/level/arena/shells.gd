extends SceneTree

func _initialize() -> void:
	var c := Check.new("shells")
	var def := LevelBuilder.from_script("res://src/level/arena/flywheel.gd")
	var a := LevelPlan.make(def).arena
	var f := ArenaFight.new(a)
	var keys := a.items
	c.ok("straight bypass is empty", f.land(a.forks.keys()[0]) == 0 and f.cargo == 0)
	f.land(keys[0])
	f.land(keys[0])
	c.ok("standing on one shell cannot farm it", f.cargo == 1 and not f.available(keys[0]))
	f.land(keys[1])
	f.land(keys[2])
	f.land(keys[3])
	c.ok("capacity leaves fourth on the roof", f.cargo == 3 and f.available(keys[3]))
	f.advance(a.path.length / a.pace + 0.1, "", 0)
	c.ok("collected shell returns after a circuit", f.available(keys[0]))
	var bad := LevelDef.from_json(def.to_json())
	bad.data.arena.items.append("missing")
	c.ok("validator rejects missing item flow", not LevelValidator.validate(bad).ok)
	bad = LevelDef.from_json(def.to_json())
	bad.data.arena.capacity = 0.0
	c.ok("validator rejects an empty bag", not LevelValidator.validate(bad).ok)
	c.finish(self)
