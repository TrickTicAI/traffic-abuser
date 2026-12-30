## Build 4 playtest. Measure what is there before a jump, including the
## return swing on a crane and the gaps at the last Contraflow checkpoint.
extends "res://tests/level/check.gd"

func _initialize() -> void:
	await process_frame
	ok(Tuning.DEFAULT == "faster", "Faster is the maintainer's choice on a new profile")
	Tuning.pin(Tuning.of(Tuning.DEFAULT))
	var cranes := 0
	for path in DirAccess.get_files_at("res://levels/w1"):
		if not path.ends_with(".gd"):
			continue
		var def := LevelBuilder.from_script("res://levels/w1/" + path)
		var plan := LevelPlan.make(def, "standard")
		for h: Dictionary in plan.hazards:
			if h.type != "wrecking_ball":
				continue
			cranes += 1
			var start := float(h.phase)
			var period := float(h.period)
			var first := LevelAbove.ball_pose(def, h, start)
			var before := LevelAbove.ball_pose(def, h, start - 0.01)
			var back := LevelAbove.ball_pose(def, h, start + period)
			var again := LevelAbove.ball_pose(def, h, start + 2.0 * period)
			ok(start >= 0 and absf(before.x - first.x) < 0.05, "%s begins on the side it warned about" % h.id)
			# A cycle can contain several swings. Check every reversal and
			# include the hold between cycles in the longest crossing gap.
			var passes := int(LevelAbove.param(h, "passes"))
			var swing := float(h.active) / passes
			var longest := period - float(h.active) + swing
			var previous := first
			for i in range(1, passes + 1):
				var tip := LevelAbove.ball_pose(def, h, start + i * swing)
				var target := back if i % 2 == 1 else first
				ok(absf(previous.x - tip.x) > 3.0 and absf(tip.x - target.x) < 0.05,
					"%s crosses to the other side on pass %d" % [h.id, i])
				previous = tip
			ok(longest <= 6.0 and absf(first.x - back.x) > 3.0 and absf(first.x - again.x) < 0.05,
				"%s sweeps both ways with at most %.2f s between crossings" % [h.id, longest])
		var late: Array = []
		for f: Dictionary in plan.flows:
			if f.on_event:
				late.append(f.id)
		ok(late.is_empty(), "%s has no sudden vehicle dispatches on the route %s" % [path, late])
		if def.data.index == 6:
			var trace := plan.live_trace()
			# A late arrival misses the mixer. The rail van must still carry
			# the runner close enough to jump to the departing inspection van.
			for step in range(30, 34):
				var t := 0.5 * step
				var cars: Dictionary = trace.frame_at(t).by_id
				var rail: Dictionary = cars.get("rail_van#0", {})
				var inspection: Dictionary = cars.get("inspection#0", {})
				if rail.is_empty() or inspection.is_empty():
					ok(false, "late route past the crane present at %.1f s" % t)
					continue
				var jump := LevelReach.transfer(rail, inspection, LevelReach.run_speed(0), true, 0.9)
				ok(bool(jump.ok), "inspection in reach at %.1f s (%.2f m spare)" % [t, jump.slack])
			# From the carrier's top deck, with no Flow or powers and 10%
			# reach in reserve. Test the window, not a single lucky instant.
			for step in range(85, 91):
				var t := 0.5 * step
				var cars: Dictionary = trace.frame_at(t).by_id
				var plates: Dictionary = cars.get("steel_plates#0", {})
				var pilot: Dictionary = cars.get("convoy_pilot#0", {})
				if plates.is_empty() or pilot.is_empty():
					ok(false, "both roofs are present at %.1f s" % t)
					continue
				var jump := LevelReach.transfer(plates, pilot, LevelReach.run_speed(0), true, 0.9, 0.3, 0)
				ok(bool(jump.ok), "pilot in reach at %.1f s (%.2f m spare)" % [t, jump.slack])
				if t >= 45.0:
					near(float(pilot.v), float(plates.v), 0.5, "pilot matches the carrier")
	ok(cranes == 6, "all six World 1 cranes checked")
	done()
