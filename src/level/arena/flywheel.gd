## Standalone playtest. No world assignment until the play review.
extends RefCounted

func define(b: LevelBuilder) -> void:
	_build(b, false)

func _build(b: LevelBuilder, rush: bool) -> void:
	b.level("flywheel-rush" if rush else "flywheel", "Flywheel Rush" if rush else "Flywheel").idea("Carry gold shells across the bends to a blue cannon roof.")
	b.look("plain").rules("build3")
	# One pack per quadrant. A drop to a service road on the outside.
	var radius := 4.0 * 58.4 / TAU
	var road := b.road().lanes(3)
	for rise in [1.8, 0.0, -1.8, 0.0]:
		road.arc(90, radius, rise)
	road.exit("spill", 113, "right", 22, 7)
	b.stars(32, 48, 75).finish(233.5).kill_depth(6)
	b.section("loop").at(5)
	var items := []
	var targets := []
	for i in 4:
		var at := 5.0 + 58.4 * i
		var wing := 1 if i % 2 == 0 else 3
		var prefix := "pack%d_" % i
		b.vehicle(prefix + "dock", "van", 2, at, 9.0)
		b.vehicle(prefix + "first", "van", 2, at + 8.0, 9.0)
		b.vehicle(prefix + "fork", "van", wing, at + 19.6, 9.0)
		# The beginner bypass goes straight. Rush splits to opposite sides.
		b.vehicle(prefix + "bypass", "van", 4 - wing if rush else 2, at + 19.6, 9.0)
		b.vehicle(prefix + "return", "van", 2, at + 28.0, 9.0)
		b.vehicle(prefix + "rim", "van", 4 - wing, at + 37.6, 9.0)
		if rush:
			b.vehicle(prefix + "escape", "van", wing, at + 37.6, 9.0)
		b.vehicle(prefix + "lip", "van", 2 if rush else 4 - wing, at + 46.4, 9.0)
		items.append_array([prefix + "first", prefix + "fork", prefix + "rim"])
		targets.append(prefix + "dock")
	# A first payoff after three jumps, before the first attack.
	targets.append("pack0_return")
	b.start_on(targets[0], 0)
	b.moment("across", 63.4, "signature", "Double jump across the open lane onto the cannon roof.")
	if rush:
		b.arena(items, targets, [
			{"start": targets[0], "hp": 3, "attack": "laser", "fork": true, "warn": 1.22, "rest": 0.65},
			{"start": targets[1], "hp": 5, "attack": "press", "fork": true, "warn": 1.08, "rest": 0.65},
			{"start": targets[2], "hp": 6, "attack": "pulse", "warn": 1.65, "rest": 0.75},
		], 3, 3)
		return
	b.arena(items, targets, [
		{"start": targets[0], "hp": 3, "attack": "laser", "warn": 2.7, "rest": 2.1},
		{"start": targets[1], "hp": 3, "attack": "press", "warn": 3.2, "rest": 1.5},
		{"start": targets[2], "hp": 6, "attack": "pulse", "warn": 2.7, "rest": 2.0},
	])
