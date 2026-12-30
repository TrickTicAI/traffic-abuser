## Night Shift signals in the actual levels. Step the plan clock and driver
## speeds explicitly to isolate each transition, independent of render rate.
extends "res://tests/level/check.gd"

func _initialize() -> void:
	await process_frame
	_intrusion()
	_toll()
	await process_frame
	done()

func _level(path: String) -> LevelRun:
	var run := LevelRun.create("res://levels/w1/" + path + ".gd")
	root.add_child(run)
	run.build()
	run.place(0)
	return run

func _intrusion() -> void:
	var run := _level("06_contraflow")
	var h := (run.hazards as LevelHazards).hazard("intrusion") as Hazard
	var left := h.find_child("light_arrow_left", true, false) as MeshInstance3D
	ok(left != null and left.visible and not h.find_child("light_arrow_right", true, false).visible
		and not h.find_child("light_bar", true, false).visible, "only the left arrow shows for the L3 to L2 jink")
	if left != null:
		var sign := h.road_point(left.global_position)
		ok(sign.x > run.road.half_width() and sign.z < h.data.at, "arrow board on the approach, clear of traffic")
	var halos := h.find_children("fx_glow", "MeshInstance3D", true, false)
	ok(halos.size() == 3 and halos.all(func(m: MeshInstance3D) -> bool: return m.material_override is ShaderMaterial),
		"additive glow leaves the arrow and beacon faces visible")
	var paint := h.find_child("light_strip", true, false) as MeshInstance3D
	ok(paint != null, "Contraflow has the red chevron model")
	if paint != null:
		var mark := h.road_point(paint.global_position)
		near(mark.x, run.def.lane_offset(2), 0.1, "chevrons in the invaded lane")
		ok(mark.y > 0 and mark.y < 0.1, "road paint clears the asphalt")
	run.free()

func _toll() -> void:
	var run := _level("05_toll")
	var hz := run.hazards as LevelHazards
	var booth := hz.hazard("green") as Hazard
	var sound := GameSounds.new()
	sound.audio = Audio.new()
	root.add_child(sound.audio)
	sound.player = Player.new()
	root.add_child(sound.player)
	sound.player.global_position = booth.global_position + Vector3.BACK * 10
	sound.watch_hazards(hz)
	sound.watch_hazards(hz)
	run.sim.time = float(booth.data.phase) - 0.1
	booth.reset()
	var strip: MeshInstance3D = booth.get("booths")[1].strip
	ok(strip.mesh is ArrayMesh, "the overhead countdown uses the fleet lens")
	near(strip.scale.x * strip.get_aabb().size.x, 2.8, 0.01, "full width at red")
	var before := sound.audio.calls.size()
	run.sim.time += 0.2
	booth.advance(null, 0.1)
	booth.advance(null, 0.1)
	booth.reset()
	ok(sound.audio.calls.size() == before + 1, "one clack on green, no repeat or restart clack")
	if sound.audio.calls.size() > before:
		var call: Dictionary = sound.audio.calls[before]
		ok(call.id == "bridge_lock" and call.get("file", "") == "bridge_lock.ogg" and call.has("at"),
			"the booth plays the spatial mechanical lock sample")
		near(booth.to_local(call.at).y, float(booth.params.bar_height), 0.01, "clack comes from the lamp bar")
	run.sim.time = float(booth.data.phase) + float(booth.data.active) * 0.5
	booth.advance(null, 0.1)
	near(strip.scale.x * strip.get_aabb().size.x, 1.4, 0.01, "half width halfway through green")
	sound.audio.stop_all()
	sound.audio.free()
	sound.player.free()
	sound.free()
	_queue(run)
	run.free()

func _queue(run: LevelRun) -> void:
	var fleet := FleetLights.new()
	fleet.wet = false
	var vans: Array[Vehicle] = []
	for i in 3:
		var v := run.traffic.spawn("van", 0, 120.0 - i * 18, 16.0)
		v.stop_at = 160.0
		v.speed = 16.0
		vans.append(v)
	fleet.update([run.traffic], 0.05)
	for count in 4:
		for i in 3:
			var lamps := vans[i].visual.find_children("light_brake_*", "MeshInstance3D", true, false)
			ok(lamps.size() == 2 and lamps.all(func(l: Node3D) -> bool: return l.visible == (i < count)),
				"brake wave %d, vehicle %d lights only under braking" % [count, i])
		for i in mini(count + 1, 3):
			vans[i].speed -= 0.5
		fleet.update([run.traffic], 0.05)
	var strip := LevelSlide.Strip.make(vans[0], 1.0)
	var lamps := strip.find_children("*", "MeshInstance3D", false, false)
	ok(lamps.size() > 6 and lamps.all(func(m: MeshInstance3D) -> bool: return m.mesh is ArrayMesh),
		"the slide chase uses the fleet's lens mesh on rear and side")
	strip._process(0.1)
	var lit := lamps.filter(func(l: Node3D) -> bool: return l.visible)
	strip._process(0.2)
	ok(not lit.is_empty() and lit != lamps.filter(func(l: Node3D) -> bool: return l.visible),
		"the lit group moves")
	strip.free()
	fleet.free()
