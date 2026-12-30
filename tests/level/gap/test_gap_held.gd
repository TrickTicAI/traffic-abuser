## a held body reaching a road gap with no kicker falls, as the
## plan says (fixture_gap_held.gd). Before, LevelSim.step skipped
## _road_effects for a vehicle the game holds, so the plan kept a held van
## that drove into a gap and the game had it driving on past the gap (Clock
## In, quay_1#0 at 965 m beyond the gap at 702.5-780 m; validation receipt
## dc45e521259640bc8d9a31e677b15d65). Now, on its wheels near the runner and
## on rails far ahead: the plan drops the held vehicle at the gap's edge
## ("fell into gap"), its body falls into the gap (never on the road past
## it) and is freed by the traffic, as the live plan has it. Played at the
## shipped preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/gap/fixture_gap_held.gd")
const TICK := 1.0 / 120.0

var lab: Lab

func _initialize() -> void:
	await process_frame
	lab = Lab.make(self)
	for variant: String in ["", "rails", "release"]:
		await _case(variant)
	lab.release_all()
	done()

func _case(variant: String) -> void:
	var label := {"rails": "on rails far ahead", "release": "let go while it falls"}.get(variant, "on its wheels near the runner") as String
	var def: LevelDef = FIXTURE.make(variant)
	ok(LevelBuilder.problems(def).is_empty(), "%s: the fixture builds clean: %s" % [label, LevelBuilder.problems(def)])
	var fell := {}
	for e: Dictionary in LevelPlan.make(def).live_trace().log:
		if String(e.what) == "gone" and String(e.why).begins_with("fell into gap"):
			fell[String(e.id)] = true
	ok(fell.has("near#0") and fell.has("far#0"), "%s: the live plan drops both vans into the gap: %s" % [label, fell.keys()])
	var run := LevelRun.create(def)
	root.add_child(run)
	run.build()
	await physics_frame
	var start := run.place(0)
	var player := lab.spawn_player(start.global_transform * (start.stand_point() + Vector3.UP * 0.01), 0.0, start.linear_velocity)
	player.kill_height = -1000.0
	run.begin()
	var g_from := LevelTuning.along(FIXTURE.GAP_FROM)
	var g_to := LevelTuning.along(FIXTURE.GAP_TO)
	var m := {}
	for id: String in ["near#0", "far#0"]:
		m[id] = {"held": false, "rails": false, "gone": "", "past": false, "body": null, "low": false, "freed": false, "plan_past": false}
	var seen := run.sim.log.size()
	var ticks := 0
	while ticks < 120 * 25:
		await physics_frame
		run.tick(player, TICK)
		ticks += 1
		for i in range(seen, run.sim.log.size()):
			var e: Dictionary = run.sim.log[i]
			if m.has(String(e.id)) and String(e.what) == "gone":
				m[e.id].gone = String(e.why)
		seen = run.sim.log.size()
		var done_all := ticks > 120 * 4
		for id: String in m:
			var st: Dictionary = m[id]
			var v := run.sim.find(id)
			if not v.is_empty() and v.has("held"):
				st.held = true
			if not v.is_empty() and float(v.s) - float(v.half) > g_to:
				st.plan_past = true
			var b := run.body_of(id)
			if b != null and st.body == null:
				st.body = b
			var body: Variant = st.body
			if body != null and is_instance_valid(body):
				var vb := body as Vehicle
				st.had = true
				st.rails = bool(st.rails) or (vb.on_rails and vb.s > g_from - 40.0)
				var road_y := run.road.path.point(vb.s).y
				st.low = bool(st.low) or vb.global_position.y < road_y - 3.0
				st.past = bool(st.past) or (vb.s - vb.half_length > g_to and vb.global_position.y > road_y - 1.0)
			elif st.has("had"):
				st.freed = true       # (a freed body compares equal to null)
			done_all = done_all and String(st.gone) != "" and (bool(st.low) or bool(st.freed))
		if done_all:
			break
	for id: String in m:
		var st: Dictionary = m[id]
		print("GAP %s %s: held %s, rails near the gap %s, gone '%s', fell below the road %s, freed %s, on the road past the gap %s, in the plan past the gap %s" % [
			label, id, st.held, st.rails, st.gone, st.low, st.freed, st.past, st.plan_past])
		ok(not bool(st.plan_past), "%s: the plan never has %s past the gap" % [label, id])
		ok(bool(st.held) and String(st.gone).begins_with("fell into gap"), "%s: %s is held and the plan drops it into the gap ('%s')" % [label, id, st.gone])
		ok(not bool(st.past) and (bool(st.low) or bool(st.freed)), "%s: %s's body falls into the gap and never drives on past it" % [label, id])
	if variant == "release":
		ok(not run.bodies.has("near#0") and not run.bodies.has("far#0"), "%s: neither is a body any more" % label)
	if variant == "rails":
		ok(bool(m["near#0"].rails) or bool(m["far#0"].rails), "%s: a body rode on rails up to the gap (the case that drove over gaps)" % label)
	run.queue_free()
	await physics_frame
