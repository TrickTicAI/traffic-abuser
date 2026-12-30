extends SceneTree

func _initialize() -> void:
	var c := Check.new("secret_routes")
	var list := LevelList.new()
	for e in list.all():
		var plan := LevelPlan.make(list.load(e.id))
		var runner := LevelRoutes.fast(0)
		runner.wrecks = false
		runner.goal = RoofSecret.spot(e.id)
		var route := LevelRoutes.search(plan.live_trace(), LevelRoutes.start_vehicle(plan, 0), 0, runner)
		var arrived: bool = route.has("arrived") and not route.transfers.is_empty()
		var proof := str(route.transfers.back()) if arrived else str(route.end)
		c.ok(e.id + " edge landing at Flow 0", arrived and absf(runner.goal.x) >= 0.9 and route.transfers.back().to == runner.goal.id, proof)
	c.finish(self)
