## The split box (hazard type `split_shell`, hazards/split_shell.gd) on 2-5's
## bridge fixture (tests/level/fixtures/w2_shell.gd): the third L2 van
## carries the shell in place of its box; while closed its roof is its own
## (the cargo box's collision); in the air at the top of its flight the two
## halves turn outward to 70 degrees, the box's collision goes and a floor
## at 1.12 m takes its place. Look only: the plan has no trace of it.
## Reads state and counts physics ticks only.
extends "res://tests/level/check.gd"

const FIXTURE := "res://tests/level/fixtures/w2_shell.gd"

func _initialize() -> void:
	await process_frame
	var run := LevelRun.create(FIXTURE)
	ok(run.problems.is_empty(), "the shell fixture loads: %s" % [run.problems])
	if not run.problems.is_empty():
		done()
		return
	root.add_child(run)
	run.build()
	run.place(0)
	run.traffic.rails_beyond = INF
	var node: Node = run.hazards.call("hazard", "shell")
	ok(node != null, "the shell is a hazard of the level")
	if node == null:
		done()
		return
	var lip := 500.0
	var ticks := 0
	var mounted := false
	var closed_roof := false
	var hidden := 0
	var open_t := -1
	var open_s := NAN
	var apex_vy := NAN
	var flying := false
	var full := false
	var floor_ok := false
	var cargo_off := false
	while ticks < 120 * 14:
		var b := run.body_of("vans#2")
		var focus := b.s if b != null else 20.0 + float(ticks) / 120.0 * 25.0
		run.watch(focus, 1.0 / 120.0)
		await physics_frame
		ticks += 1
		b = run.body_of("vans#2")
		if b == null:
			if open_t >= 0:
				break
			continue
		if node.get("body") == b and not mounted:
			mounted = true
			hidden = (node.get("_hidden") as Array).size()
			var cargo := b.get_node_or_null("Hull_cargo") as CollisionShape3D
			closed_roof = cargo != null and not cargo.disabled and float(node.get("angle_now")) == 0.0
		if open_t < 0 and bool(node.call("is_open")):
			open_t = ticks
			open_s = b.s
			apex_vy = b.linear_velocity.y
			flying = b.wheels_down == 0
		if open_t >= 0 and ticks >= open_t + 90:
			full = absf(float(node.get("angle_now")) - 70.0) < 0.01
			var cargo := b.get_node_or_null("Hull_cargo") as CollisionShape3D
			cargo_off = cargo != null and cargo.disabled
			var fl := b.get_node_or_null("ShellFloor") as CollisionShape3D
			floor_ok = fl != null and absf(fl.position.y + (fl.shape as BoxShape3D).size.y * 0.5 - 1.12) < 0.01
			break
	ok(mounted and hidden > 0, "the third L2 van carries the shell in place of its box (%d parts of its look hidden)" % hidden)
	ok(closed_roof, "closed, its roof is the van's own (the cargo box's collision is on)")
	ok(open_t >= 0 and flying and open_s > lip and absf(apex_vy) < 0.5,
		"it splits at the top of its flight over the gorge (%.1f m past the lip, climbing %.2f m/s, in the air %s)" % [open_s - lip, apex_vy, flying])
	ok(full, "both halves turn out to 70 degrees")
	ok(cargo_off and floor_ok, "open, the box's collision is gone and the floor at 1.12 m is walkable")
	var plan_has := false
	for e: Dictionary in run.sim.log:
		plan_has = plan_has or String(e.get("id", "")) == "shell"
	ok(not plan_has, "look only: the plan's log never names it")
	run.place(0)
	run.watch(20.0, 1.0 / 120.0)
	await physics_frame
	ok(node.get("body") == null or float(node.get("angle_now")) == 0.0, "a restart closes it again")
	run.queue_free()
	await physics_frame
	done()
