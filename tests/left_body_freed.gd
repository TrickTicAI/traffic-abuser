## The vehicle the runner jumped from is freed while he is in the air (an
## off_map vehicle, or one that leaves after a hold, is freed when it is gone):
## his next landing must not touch the freed body. Three parked vans and a safe
## platform past the last one, real key events (tests/edge_lab.gd):
##   - van 1 to van 2 with van 1 freed under the jump and a dive onto van 2:
##     no script error, no hop (there is nothing to hop from), the stomp names
##     van 2;
##   - van 2 to van 3, both alive: one hop, `hopped` names van 2 and van 3;
##   - off van 3 with van 3 freed under the jump, onto the platform: no hop.
## Counts physics ticks only.
extends SceneTree

const GAP := 2.5                    # m between one van's back and the next one's front
var check := Check.new("left_body_freed")

func _initialize() -> void:
	await process_frame
	var lab := EdgeLab.make(self)
	var game := lab.game
	game.automated = true
	var spacing := float(Tracks.LENGTH.van) + GAP
	var fleet := []
	for i in 3:
		fleet.append(EdgeLab.vehicle("van", 1, 300.0 + spacing * i, 0.0))
	await lab.load_road(fleet)
	var p := game.player
	var vans: Array[Vehicle] = []
	vans.assign(game.traffic.vehicles.slice(0, 3))
	var last := vans[2]
	# The ground past the last van: a safe slab, its top a metre over the road.
	var slab := StaticBody3D.new()
	slab.collision_layer = Layers.STATIC_SAFE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 1.0, 30.0)
	shape.shape = box
	slab.add_child(shape)
	game.add_child(slab)
	slab.global_transform = Transform3D(last.global_transform.basis,
			last.to_global(Vector3(0.0, 0.5, -last.half_length - 1.0 - 15.0)))
	var hops: Array = []
	var stomps: Array = []
	p.hopped.connect(func(from: Object, to: Object) -> void: hops.append([from, to]))
	p.stomped.connect(func(surface: Object, _fall: float) -> void: stomps.append(surface))
	lab.key("forward", true)

	# 1. Van 1 is freed under the jump; a dive lands on van 2.
	check.ok("starts on van 1", p.alive and p.ground == vans[0])
	await _jump_off(lab, vans[0])
	check.ok("in the air off van 1", p.alive and not p.on_ground)
	game.traffic.remove(vans[0])
	await process_frame
	await physics_frame
	check.ok("van 1 is freed while the runner is in the air", not is_instance_valid(vans[0]) and not p.on_ground)
	var dived := false
	for tick in 240:
		if p.on_ground or not p.alive:
			break
		if not dived and p.linear_velocity.y < 0.0 and _over(lab, vans[1]):
			dived = p.powers.dive(p, 20.0, 4.0)
		await physics_frame
	check.ok("dived over van 2", dived)
	check.ok("the dive lands on van 2", p.alive and stomps.size() == 1 and stomps[0] == vans[1], "stomps %s" % [stomps])
	check.ok("no hop from a freed van", hops.is_empty() and p.stats.hops == 0, "hops %s, stats %d" % [hops, p.stats.hops])
	for tick in 240:
		await physics_frame
		if p.on_ground and p.ground == vans[1] and p.linear_velocity.y <= 0.01:
			break
	check.ok("back on van 2 after the bounce", p.alive and p.on_ground and p.ground == vans[1])
	check.ok("the bounce back onto van 2 is no hop", hops.is_empty() and p.stats.hops == 0)

	# 2. Van 2 to van 3, both alive: an ordinary hop, as before.
	await _jump_off(lab, vans[1])
	await _land(p)
	check.ok("lands on van 3", p.alive and p.ground == last)
	check.ok("one hop, from van 2 to van 3", hops.size() == 1 and hops[0][0] == vans[1] and hops[0][1] == last and p.stats.hops == 1,
			"hops %s, stats %d" % [hops, p.stats.hops])

	# 3. Van 3 is freed under the jump; he lands on the slab.
	await _jump_off(lab, last)
	game.traffic.remove(last)
	await process_frame
	await physics_frame
	check.ok("van 3 is freed while the runner is in the air", not is_instance_valid(last) and not p.on_ground)
	await _land(p)
	check.ok("lands on the ground past it", p.alive and p.on_ground and p.ground == slab)
	check.ok("still one hop", hops.size() == 1 and p.stats.hops == 1)
	check.ok("one stomp in all", stomps.size() == 1)

	lab.release_keys()
	game.queue_free()
	await process_frame
	check.finish(self)

## Run to the front edge of `v`'s roof and jump; returns on the first airborne tick.
func _jump_off(lab: EdgeLab, v: Vehicle) -> void:
	var p := lab.game.player
	var front := float(v.tops()[0].z0)
	for tick in 360:
		if lab.local(v).z <= front + 0.55 or not p.alive:
			break
		await physics_frame
	lab.key("jump", true)
	for tick in 8:
		await physics_frame
		if not p.on_ground:
			break
	lab.key("jump", false)

func _land(p: Player) -> void:
	for tick in 240:
		if p.on_ground or not p.alive:
			return
		await physics_frame

func _over(lab: EdgeLab, v: Vehicle) -> bool:
	var top: Dictionary = v.tops()[0]
	var at := lab.local(v)
	return at.z >= float(top.z0) + 0.5 and at.z <= float(top.z1) - 0.5
