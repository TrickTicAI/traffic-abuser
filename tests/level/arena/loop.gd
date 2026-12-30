extends SceneTree

func _initialize() -> void:
	var c := Check.new("loop")
	var def := LevelBuilder.from_script("res://src/level/arena/flywheel.gd")
	var report := LevelValidator.validate(def)
	if not c.ok("all arena routes and restarts", report.ok, LevelValidator.summary(report)):
		c.finish(self)
		return
	var plan := LevelPlan.make(def)
	var l := plan.path.length
	for s in [-0.1, 0.0, 3.0, l*8]:
		c.close("seam", plan.path.point(s).distance_to(plan.path.point(s+l)), 0, 0.001)
		c.close("tangent", plan.path.forward(s).distance_to(plan.path.forward(s+l)), 0, 0.001)
	var broken := LevelDef.from_json(def.to_json())
	broken.road().pieces[0].arc = 89
	c.ok("no open seam", not LevelValidator.validate(broken).ok)
	c.finish(self)
