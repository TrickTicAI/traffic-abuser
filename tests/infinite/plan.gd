extends SceneTree

var check := Check.new("infinite/plan")

func _initialize() -> void:
	Tuning.pin(Tuning.of("faster"))
	var easy := InfinitePlan.new("endless", 7, [1])
	var fast := InfinitePlan.new("redline", 7, [1])
	check.ok("both speeds higher from the start", fast.speed(0) > easy.speed(0) and fast.foot_speed > easy.foot_speed)
	check.ok("shorter readable warnings and speed climbing", fast.warning >= 1.0 and fast.warning < easy.warning and fast.speed(9000) > fast.speed(3000) and easy.speed(3000) > easy.speed(0))
	check.ok("Redline accelerates at each 250 m marker", fast.speed(249) == 36.0 and fast.speed(300) > 39.0 and fast.speed(499) == fast.speed(300) and fast.speed(550) > fast.speed(499) and fast.runner_speed(550) > fast.runner_speed(300))
	check.ok("aim for the boxes", InfinitePlan.landing("flatbed_crates")[2] == 4.0)
	var broken := [easy.last, InfinitePlan.roof("van", 2, 45.0)]
	check.ok("refuse an impossible seam", easy.search(broken).is_empty())
	check.ok("refuse overlapping trucks", easy.search([easy.last, InfinitePlan.roof("carrier", 1, 17.0)]).is_empty())
	var fork := InfinitePlan.roof("van", 2, 16.0)
	fork.bait = InfinitePlan.roof("van", 1, 10.0)
	check.ok("refuse an overlapping drop target", easy.search([easy.last, fork]).is_empty())
	var blocked := InfinitePlan.roof("van", 0, 14.0)
	blocked.drop = {"target": "road", "lane": 1, "offset": -3.5}
	check.ok("reject a road strike clipping another truck", easy.search([easy.last, blocked]).is_empty())
	var edge := InfiniteDrop.RADIUS
	check.ok("red edge is the limit in any direction", InfiniteDrop.touches(Vector3(edge, 0, 0), 1.8, 0, 3.0)
		and not InfiniteDrop.touches(Vector3(0, 0, edge + 0.01), 1.8, 0, 3.0)
		and not InfiniteDrop.touches(Vector3(1.1, 0, 1.1), 1.8, 0, 3.0))
	check.ok("no damage above, below or farther along the same roof", not InfiniteDrop.touches(Vector3(0, 3.1, 0), 1.8, 0, 3.0)
		and not InfiniteDrop.touches(Vector3.ZERO, 1.8, 1.9, 3.0)
		and not InfiniteDrop.touches(Vector3(0, 0, -4), 1.8, 0, 3.0))
	check.ok("a falling object hits a jumping player before impact", InfiniteDrop.touches(Vector3(0, 2, 0), 1.8, 3, 3.0))
	var tested := 0
	var cuts := 0
	var patterns := {}
	var sparse := 0
	var loads := 0
	var lanes := {"road": {}, "roof": {}}
	var types := {}
	var crossings := 0
	var train_clearance := INF
	for mode: String in InfinitePlan.MODES:
		for value in range(1, 101):
			var p := InfinitePlan.new(mode, value, [1, 2])
			for i in 12:
				var previous := p.last
				var section := p.section(i * 800.0)
				if section.is_empty() or section.route.is_empty() or section.rows.front() != previous or section.world != i % 2 + 1:
					check.ok("connected route", false, "%s seed %d section %d" % [mode, value, i])
					break
				tested += 1
				var pattern := []
				var boxes := 0
				var pairs := 0
				var across := false
				for j in range(1, section.rows.size()):
					var row: Dictionary = section.rows[j]
					if row.kind == "flatbed_crates":
						boxes += 1
					if absi(row.lane - section.rows[j - 1].lane) == 2:
						across = true
					if row.has("drop"):
						var aim: Dictionary = row.drop
						lanes[aim.target][aim.lane] = true
						if aim.target == "roof":
							types[row.kind] = true
						pattern.append(j)
					if row.has("bait"):
						pairs += 1
						pattern.append(j)
						if row.bait.kind == "double_trailer":
							var launch: Dictionary = section.rows[j - 1]
							var nose := float(launch.s) + float(LevelCatalog.VEHICLES[launch.kind].length) * 0.5
							train_clearance = minf(train_clearance, float(row.bait.s) - 12.0 - nose)
				if across:
					crossings += 1
				if pairs == 0:
					sparse += 1
				if pattern.size() in [2, 3] and pairs <= 1:
					cuts += 1
				if boxes >= 2:
					loads += 1
				patterns[str(pattern)] = true
	check.ok("2400 checked sections with joined roofs", tested == 2400, str(tested))
	check.ok("two or three drops at varying jumps and at most one pair", cuts == tested and patterns.size() >= 6, str([cuts, patterns.size()]))
	check.ok("sparse stretches with a single target and a two-lane jump", sparse > 1000 and sparse < tested and crossings == tested, str([sparse, crossings]))
	check.ok("every lane can be marked on open road and on a roof", lanes.road.size() == 3 and lanes.roof.size() == 3, str(lanes))
	check.ok("every landing type can be targeted", types.size() == 4, str(types))
	check.ok("each section has at least two loaded trucks", loads == tested, str(loads))
	check.ok("long trailers have room to swing away from the launch truck", is_finite(train_clearance) and train_clearance > 7.0, str(train_clearance))
	var road := InfiniteRoad.new()
	road.reset()
	road.stream(0.0, [1], 1, false)
	check.ok("streamed curves drive the steering model", road.path.max_curve(60.0, 90.0) > 0 and is_equal_approx(road.path.heading(100.0), deg_to_rad(5.0)))
	road.stream(300.0, [1], 1, false)
	var ahead := road.path.point(800.0)
	road.stream(700.0, [1], 1, false)
	check.ok("retiring the first deck keeps the next bend in place", road.from_s == 560.0 and road.path.point(800.0).is_equal_approx(ahead) and is_equal_approx(road.path.heading(800.0), deg_to_rad(20.0)))
	road.free()
	var data := UiData.open("user://infinite-plan-%d.json" % OS.get_process_id())
	check.ok("kits cover every authored world", data.levels.all(func(e: Dictionary) -> bool: return InfinitePlan.KITS.has(int(e.world))))
	check.ok("locked kits excluded", InfinitePlan.unlocked(data) == [1])
	for e: Dictionary in data.world_levels(1).slice(0, 6):
		data.progress.record_run({"level": e.id, "world": 1, "difficulty": "standard", "time": 60.0})
	check.ok("open kits included", InfinitePlan.unlocked(data) == [1, 2])
	UiData.lock_off_list(data.levels, PackedStringArray([data.levels[0].id]))
	check.ok("held-back kits excluded", InfinitePlan.unlocked(data) == [1])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(data.progress.path))
	check.finish(self)
