## Retaining panels (LevelPanels, hazards/retaining_wall.gd) on a fixture:
## the layout (8 m panels, 0.5 m joints, faces 0.9 m outside the slot's lane
## edges, 5.2 m apart in the needle, 1.4 m out on Brutal), the kick in
## numbers for the route search (a hop too long for a jump is made with one
## kick: the Wall Save) and the Chimney's two kicks. Then in the running
## game, measured: a kick off a panel with the jump pressed 0.1 s before the
## touch leaves 7 m/s back over the lanes and 8.5 m/s up with the speed along
## the road kept; a press 0.25 s before is no kick (the buffer is 0.15 s); a
## panel never kills or throws; and the Chimney's two kicks in the needle.
## Reads state; counts physics ticks.
extends "res://tests/level/check.gd"

const FIXTURE := "res://tests/level/fixtures/w2_panels.gd"
const TICK := 1.0 / 120.0

var lab: Lab
var run: LevelRun

func _initialize() -> void:
	await process_frame
	var def := LevelBuilder.from_script(FIXTURE)
	ok(LevelBuilder.problems(def).is_empty(), "the panels fixture is sound: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var walls := LevelPanels.walls(plan)
	ok(walls.size() == 2, "b.panels() makes retaining_wall hazards")

	# ---- layout -----------------------------------------------------------------------
	var slot: Dictionary = walls[0]
	var faces := LevelPanels.faces(plan, slot)
	near(float(faces[0][0]), -8.1, 0.001, "the slot's left face stands 0.9 m outside L1's edge")
	near(float(faces[1][0]), 0.9, 0.001, "its right face 0.9 m outside L2's edge")
	near(float(faces[1][0]) - float(faces[0][0]), 9.0, 0.001, "the slot's walls are 9.0 m apart")
	var nf := LevelPanels.faces(plan, walls[1])
	near(float(nf[1][0]) - float(nf[0][0]), 5.2, 0.001, "the needle's walls are 5.2 m apart")
	var panels := LevelPanels.layout(plan, slot)
	var left := panels.filter(func(p: Dictionary) -> bool: return float(p.dir) > 0.0)
	ok(left.size() == 36, "300 m of wall is 36 panels a side (%d)" % left.size())
	near(float(left[0].s1) - float(left[0].s0), 8.0, 0.001, "a panel is 8 m long")
	near(float(left[1].s0) - float(left[0].s1), 0.5, 0.001, "with a 0.5 m joint before the next")
	ok(LevelPanels.faces_at(plan, 104.0).size() == 2 and LevelPanels.faces_at(plan, 108.25).is_empty(), "a joint is no face to kick")
	var brutal := LevelPanels.faces(LevelPlan.make(def, "brutal"), LevelPanels.walls(LevelPlan.make(def, "brutal"))[0])
	near(float(brutal[0][0]), -8.6, 0.001, "Brutal moves the slot's walls to 1.4 m out")

	# ---- the kick in numbers ---------------------------------------------------------------
	var ch := LevelPanels.chimney(3.2 + 1.92, 5.2, 0.7)
	near(float(ch.apart), 0.645, 0.01, "the Chimney's kicks are about 0.65 s apart")
	ok(float(ch.low) >= 5.0, "kicking at the jump's top off a van roof, the feet stay above 5.0 m from the first kick to 0.7 s after the second (lowest %.2f m)" % float(ch.low))
	var a := {"id": "a", "kind": "van", "s": 200.0, "side": plan.lane_offset(1.0), "v": 16.0}
	var reach_plain := 0.0
	var reach_kick := 0.0
	var g := 4.0
	while g < 30.0:
		var b := {"id": "b", "kind": "van", "s": 200.0 + 7.0 + g, "side": plan.lane_offset(1.0), "v": 16.0}
		if bool(LevelReach.transfer(a, b, LevelReach.run_speed(0), false, 1.0, 0.3, LevelReach.main_top("van")).ok):
			reach_plain = g
		if bool(LevelPanels.kick(plan, a, b, LevelReach.run_speed(0), 1.0, 0.3).ok):
			reach_kick = g
		g += 0.25
	ok(reach_kick > reach_plain + 2.0, "a single jump crosses a bumper gap of %.2f m between L1 vans; with a kick off the wall it is %.2f m (the Wall Save)" % [reach_plain, reach_kick])
	var bare := LevelPlan.make(LevelBuilder.from_script("res://tests/level/fixtures/w2_taper.gd"), "standard")
	ok(not bool(LevelPanels.kick(bare, a, {"id": "b", "kind": "van", "s": 220.0, "side": -1.8, "v": 16.0}, 10.0).ok), "no panels, no kick")

	# ---- data checks ---------------------------------------------------------------------
	var bb := LevelBuilder.new()
	bb.level("bad-panels", "Bad").world(2, 4)
	bb.road().lanes(2).straight(400)
	bb.stars(30.0, 40.0, 60.0)
	bb.finish(300)
	bb.section("s").at(0)
	bb.start_vehicle("van", 1, 20.0)
	bb.panels("w", 100, 104, [1, 2], "middle", 0.2)
	var probs := LevelBuilder.problems(bb.build())
	has_text(probs, "at least one panel", "a wall runs at least one panel")
	has_text(probs, "side 'middle'", "the side is left, right or both")
	has_text(probs, "in the traffic's way", "a face too close to the lanes is refused")

	# ---- the running game ------------------------------------------------------------------
	lab = Lab.make(self)
	run = LevelRun.create(FIXTURE)
	ok(run.problems.is_empty(), "the fixture loads in the game: %s" % [run.problems])
	root.add_child(run)
	run.build()
	var node := run.hazards.call("hazard", "slot") as Node3D
	var bodies: Array = node.get("panels") if node != null else []
	ok(bodies.size() == 72, "the game builds 72 slot panels (%d)" % bodies.size())
	var p0: StaticBody3D = bodies[0].body
	ok(p0.collision_layer == Hazard.SCENERY_SOLID and not (p0.collision_layer & Layers.DEADLY), "a panel is solid roadside scenery, never deadly: its face is kicked off (%d)" % p0.collision_layer)
	var top := p0.global_transform * Vector3(0.0, 30.0, 0.0)
	near(top.y - run.road.path.point(104.0).y, 30.0, 0.05, "a panel is 30 m tall")

	# The player's own kick: a press with the double jump in hand double-jumps
	# at once, so the buffer shows with it spent (as after a jump and a double
	# toward the wall); a press on the touch kicks either way.
	var k := await _kick_at(194.0, -8.1, 1.0, 0.10, true)
	ok(int(k.kicks) == 1, "with the double jump spent, a press 0.1 s before the touch kicks off the panel")
	near(float(k.away), Player.WALL_KICK_AWAY, 0.35, "the kick leaves back over the lanes at about 7 m/s")
	near(float(k.up), Player.WALL_KICK_UP, 0.35, "and about 8.5 m/s up")
	near(float(k.along), 14.0, 0.5, "with the speed along the road kept")
	ok(bool(k.alive) and int(k.throws) == 0, "the panel neither kills nor throws")
	var late := await _kick_at(194.0, -8.1, 1.0, 0.25, true)
	ok(int(late.kicks) == 0, "a press 0.25 s before the touch is no kick: the buffer is 0.15 s (%d kicks)" % [late.kicks])
	var touch := await _kick_at(228.0, -8.1, 1.0, -0.03, false)
	ok(int(touch.kicks) == 1 and int(touch.doubles) == 0, "with the double jump in hand, a press on the touch kicks (and keeps the double jump)")
	var right := await _kick_at(262.0, 0.9, -1.0, 0.05, true)
	ok(int(right.kicks) == 1 and float(right.away) > 6.5, "the right-hand panels kick the other way")

	# The Chimney in the needle: two kicks, left then right.
	var cn := await _chimney(502.0)
	ok(int(cn.kicks) == 2, "two kicks in the needle, left then right (%d)" % int(cn.kicks))
	near(float(cn.apart), 0.645, 0.08, "measured %.3f s apart" % float(cn.apart))
	ok(float(cn.low) >= 4.9, "the feet stay above about 5 m from the first kick to 0.7 s after the second (lowest %.2f m)" % float(cn.low))
	done()

## The runner in the air `gap` metres short of a face at `face` (dir +1: a
## left wall), feet 5 m up, 14 m/s along the road and 4 m/s toward the face,
## jump pressed `lead` seconds before the touch (negative: after it), with
## the double jump spent first when `spend_double`. Measures the kick in the
## road's frame on the tick after it.
func _kick_at(s: float, face: float, dir: float, lead: float, spend_double: bool) -> Dictionary:
	var gap := 1.4
	var xf := run.road.frame(s, face + dir * (Player.RADIUS + gap))
	var feet := xf.origin + xf.basis.y * 5.0
	var vel := xf.basis * Vector3(-dir * 4.0, 0.0, -14.0)
	var player := lab.spawn_player(feet, 0.0, vel)
	player.kill_height = -1000.0
	var to_touch := gap / 4.0
	var press_at := maxi(roundi((to_touch - lead) * 120.0), 0)
	var out := {"kicks": 0, "doubles": 0, "away": 0.0, "up": 0.0, "along": 0.0, "alive": true, "throws": 0}
	if spend_double:
		await lab.tap("jump", 1)
		await physics_frame
	for tick in 120:
		if tick == press_at:
			lab.tap("jump", 2)
		await physics_frame
		if int(player.stats.wall_kicks) > 0 and int(out.kicks) == 0:
			out.kicks = 1
			var here := run.road.frame(run.road.track_s(player.global_position, s))
			var lv := here.basis.inverse() * player.linear_velocity
			out.away = lv.x * dir
			out.up = lv.y + Player.GRAVITY_RISING * TICK * 0.5
			out.along = -lv.z
		if tick > 60:
			break
	out.doubles = int(player.stats.double_jumps) - (1 if spend_double else 0)
	out.alive = player.alive
	out.throws = int(player.stats.throws)
	lab.release_all()
	return out

## The Chimney: start at the top of a jump off a van roof (feet 5.1 m) a
## little short of the needle's left face, 14 m/s along and 4 toward it;
## jump pressed on each touch (the double jump stays in hand throughout).
func _chimney(s: float) -> Dictionary:
	var left_face := -8.0
	var right_face := -2.8
	var xf := run.road.frame(s, left_face + Player.RADIUS + 0.4)
	var player := lab.spawn_player(xf.origin + xf.basis.y * 5.12, 0.0, xf.basis * Vector3(-4.0, 0.0, -14.0))
	player.kill_height = -1000.0
	var first_t := -1
	var second_t := -1
	var low := INF
	var presses := 0
	for tick in 240:
		await physics_frame
		var here_s := run.road.track_s(player.global_position, s)
		var side := run.road.side_at(player.global_position, here_s)
		var height := player.global_position.y - run.road.path.point(here_s).y
		var kicks := int(player.stats.wall_kicks)
		if first_t < 0 and kicks >= 1:
			first_t = tick
		if second_t < 0 and kicks >= 2:
			second_t = tick
		# Press on the touch: the capsule within a centimetre or two of the face it is heading for.
		var face := left_face if kicks == 0 else right_face
		if presses == kicks and kicks < 2 and absf(side - face) <= Player.RADIUS + 0.03:
			lab.tap("jump", 1)
			presses += 1
		if first_t >= 0 and (second_t < 0 or tick <= second_t + 84):
			low = minf(low, height)
		if second_t >= 0 and tick > second_t + 84:
			break
	lab.release_all()
	return {"kicks": int(player.stats.wall_kicks), "apart": float(second_t - first_t) * TICK if second_t >= 0 else -1.0, "low": low}
