## A runner on a cross truck (LevelCrossRun), with the real Player: put on
## a cross flatbed's deck, and on a cross van's roof, the runner is carried
## across the junction without sliding off, and standing on past the marked
## line ends the attempt, "carried off the map" (a hard death: no free save).
## From 2 s before the line the rider's countdown shows 3, 2, then 1 segments
## (LevelCrossRun.deadline_shown) and the roof's lit edges turn red; never before.
## Played at the shipped movement preset; counts physics ticks.
extends "res://tests/level/crossing/check.gd"

const FIXTURE := preload("res://tests/level/crossing/fixtures/run_carry.gd")
const TICK := 1.0 / 120.0

func _initialize() -> void:
	await process_frame
	var def: LevelDef = FIXTURE.make()
	var lab := Lab.make(self)
	var run := LevelRun.create(def)
	ok(run.problems.is_empty(), "the fixture loads: %s" % [run.problems])
	root.add_child(run)
	run.build()
	var c: Dictionary = LevelCrossing.list(def)[0]
	var half := LevelCrossing.main_half(def)
	var u_out := LevelCrossing.exit_u(def, c)
	# ---- the end of a stub: tall lit red posts on both sides of the line, seen side-on ----
	# A rider carried across faces along the main road (side-on to the cross road). Half-way
	# along the stub (ride_out / 2 out; a jump back to the main road is still on before that),
	# the post on the far side of the line ahead of the rider is in the forward view at the
	# default field of view (vertical, 16:9).
	var ride_out := float(c.ride_out)
	var half_v := float(GameSettings.DEFAULTS.fov) * 0.5
	var half_h := rad_to_deg(atan(tan(deg_to_rad(half_v)) * 16.0 / 9.0))
	var f := run.road.frame(float(c.at))
	var posts_seen: Array = []
	var posts_ok := true
	for sigma: float in [1.0, -1.0]:
		var side := "right" if sigma > 0.0 else "left"
		var near_post := run.cross.find_child("EndLamp_%s_0" % side, true, false) as MeshInstance3D
		var far_post := run.cross.find_child("EndLamp_%s_1" % side, true, false) as MeshInstance3D
		var poles := [run.cross.find_child("EndPost_%s_0" % side, true, false), run.cross.find_child("EndPost_%s_1" % side, true, false)]
		if near_post == null or far_post == null or poles.has(null):
			posts_ok = false
			posts_seen.append("%s: posts missing" % side)
			continue
		ok(near_post.mesh is ArrayMesh and far_post.mesh is ArrayMesh, "%s end lights use the fleet lens" % side)
		for m: MeshInstance3D in [near_post, far_post, poles[0], poles[1]]:
			var mat := m.material_override as StandardMaterial3D
			var top := (f.affine_inverse() * (m.global_transform * m.get_aabb().end)).y
			if mat == null or not mat.emission_enabled or top < 6.0:
				posts_ok = false
				posts_seen.append("%s: %s is not lit or only %.1f m tall" % [side, m.name, top])
		var lamp := (f.affine_inverse() * far_post.global_position)
		for st: Dictionary in c.flows:
			if LevelCrossing.dir_of(st) != sigma:
				continue
			var mid := LevelCrossing.lane_s(c, int(st.lane)) - float(c.at)
			for eye_up: float in [1.4 + Player.EYE_HEIGHT, 3.2 + Player.EYE_HEIGHT]:
				var eye := Vector3(sigma * (half + ride_out * 0.5), eye_up, -mid)
				var d := lamp - eye
				var ahead := -d.z
				var across := rad_to_deg(atan2(absf(d.x), ahead))
				var up := rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))
				var seen := ahead > 0.0 and across <= half_h and absf(up) <= half_v
				posts_ok = posts_ok and seen
				posts_seen.append("%s lane %d eye %.1f m: %.0f deg across, %.0f deg up" % [side, int(st.lane), eye_up, across, up])
	print("END POSTS ", posts_seen)
	ok(posts_ok, "each stub's end has a lit red post at least 6 m tall on both sides of the line, and from a roof half-way along the stub, facing along the main road, the post ahead is in the view (%.0f deg across at most): %s" % [half_h, posts_seen])

	var failed: Array = []
	run.failed.connect(func(reason: String) -> void: failed.append(reason))
	for ride: Array in [["xa#0", "a cross flatbed's deck"], ["xb#0", "a cross van's roof"]]:
		var vid := String(ride[0])
		run.place(0)
		run.begin()
		var body: Vehicle = run.cross.bodies().get(vid, null)
		ok(body != null, "%s: its body is on the cross road at the start (%s)" % [ride[1], run.cross.bodies().keys()])
		if body == null:
			continue
		await physics_frame
		var stand := body.stand_point()
		var player := lab.spawn_player(body.global_transform * (stand + Vector3.UP * 0.01), 0.0, body.velocity_at(body.global_transform * stand))
		player.kill_height = -1000.0
		failed.clear()
		var local0 := Vector3.INF
		var drift := 0.0
		var off_ticks := 0
		var crossed := false
		var died_u := NAN
		var guard := 0
		var shown: Array = []          # the countdown's segments, each change in order
		var early := 0
		ok(body.find_child("RoofEdges", false, false) != null, "%s: its roof's edges carry lit strips" % ride[1])
		var lenses := body.get_node("RoofEdges").get_children()
		ok(not lenses.is_empty() and lenses.all(func(l: MeshInstance3D) -> bool: return l.mesh is ArrayMesh),
			"%s: the crossing warning uses the fleet lens mesh" % ride[1])
		while player.alive and guard < 2400:
			await physics_frame
			run.tick(player, TICK)
			guard += 1
			if guard == 1:
				player.free_saves = 1        # (after the run set the difficulty's): a hard death must not spend it
			if not is_instance_valid(body):
				break
			var u := run.cross.front_of(body)
			if guard == 30:
				local0 = body.global_transform.affine_inverse() * player.global_position
			if guard > 30 and player.alive:
				if player.ground != body:
					off_ticks += 1
				var local := body.global_transform.affine_inverse() * player.global_position
				drift = maxf(drift, Vector2(local.x - local0.x, local.z - local0.z).length())
			if u - float(LevelCatalog.VEHICLES[String(body.get_meta("plan_kind"))].length) > half:
				crossed = true           # its rear is past the main road's far edge
			var n: int = run.cross.deadline_shown
			if shown.is_empty() or int(shown[-1]) != n:
				shown.append(n)
			var left: float = (u_out - float(run.cross.plan_front(vid))) / float(LevelCrossing.find(def, "x1").flows[0 if vid.begins_with("xa") else 1].speed)
			if player.alive and ((left > LevelCrossRun.DEADLINE + 0.02 and n > 0) or (left <= LevelCrossRun.DEADLINE - 0.02 and left > 0.02 and n == 0)):
				early += 1
			if not player.alive and is_nan(died_u):
				died_u = float(run.cross.plan_front(vid))
		ok(crossed and off_ticks == 0 and drift < 0.3,
			"on %s the runner is carried across the junction without sliding off (%d ticks off it, drifted %.3f m)" % [ride[1], off_ticks, drift])
		ok(not player.alive and player.death_reason == LevelCrossRun.REASON and player.free_saves == 1,
			"standing on past the marked line ends the attempt: '%s' (a hard death, the free save kept)" % player.death_reason)
		ok(not is_nan(died_u) and died_u >= u_out and died_u < u_out + 0.3,
			"at the line: the plan's front was %.2f m across, the line %.2f m" % [died_u, u_out])
		ok(early == 0 and str(shown).begins_with("[0, 3, 2, 1"), "%s: the countdown shows from 2 s before the line, 3, 2, then 1 segments (%s; %d ticks out of step)" % [ride[1], shown, early])
		print("RIDE %s ended after %d ticks" % [vid, guard])
	lab.release_all()
	done()
