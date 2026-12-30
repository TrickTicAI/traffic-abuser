## Build 3 play notes. Physical keys at 120 Hz, looking straight down the road.
extends SceneTree

var check := Check.new("driver_input")

func _initialize() -> void:
	await process_frame
	for preset in ["faster", "loose"]:
		check.prefix = preset + ": "
		var lab := ContactLab.open(self, preset)
		await lab.load_target("double", 25.0)
		await _strafe(lab, "right", 1.0)
		await _strafe(lab, "left", -1.0)
		for delay in [0, 5]:
			await _catch(lab, delay)
		var result := await lab.meet("rear", 0.5, 1.6, "kick", 6.0, 0.0, 54)
		check.ok("Space alone vaults over the rear doors after a slow slide",
			result.hold_end == "jump" and result.takeoff == "climb" and result.stood_on_target and result.hold_drop > 0.12 and result.hold_drop < 0.38,
			ContactLab.row("double", result))
		lab.release_keys()
		lab.game.queue_free()
		await process_frame
	check.finish(self)

func _strafe(lab: ContactLab, side: String, sign_x: float) -> void:
	var truck := lab.target
	var at := truck.to_global(Vector3(0, truck.hull.aabb.end.y + 0.04, 7))
	var frame := truck.velocity_at(at)
	var p := lab.respawn(at, frame, frame, 0.0)
	await lab.ticks(40)
	lab.key("forward", true)
	await lab.ticks(16)
	check.ok("starts progressively from rest", p.surface_speed > 0.2 * p.top_speed() and p.surface_speed < 0.7 * p.top_speed(), str(p.surface_speed))
	await lab.ticks(30)
	check.close("reaches full run", p.surface_speed, p.top_speed(), 0.2)
	lab.key("jump", true)
	await lab.ticks(18)
	lab.key("jump", false)
	var start := p.global_position
	lab.key(side, true)
	await lab.ticks(24)
	var delta := p.global_position - start
	check.ok("W + " + side + " moves across in 200 ms without turning or losing forward travel",
		not p.on_ground and absf(p.yaw) < 0.001 and delta.x * sign_x > 1.1 and delta.z < -6.0, str(delta))
	lab.key(side, false)
	var release := p.global_position
	await lab.ticks(20)
	var carry := p.global_position - release
	check.ok("release " + side + " while keeping W returns to forward travel in midair",
		not p.on_ground and absf(carry.x) < 0.55 and absf(p.linear_velocity.x - frame.x) < 0.2, str(carry))
	check.ok("no landing ring or roof strips in ordinary play", not lab.game.feel.marker.visible and lab.game.feel.edges.is_empty())

func _catch(lab: ContactLab, delay: int) -> void:
	# Arrive diagonally from another lane. Release either before contact or
	# five ticks after, while there is still a metre of roof to the right.
	var truck := lab.target
	var at := truck.to_global(Vector3(-0.6, truck.hull.aabb.end.y + 0.36, 5))
	var frame := truck.velocity_at(at)
	var p := lab.respawn(at, frame + Vector3(13, -6, -11), frame, 0.0)
	if delay > 0:
		lab.key("forward", true)
	for tick in 30:
		await physics_frame
		if p.on_ground:
			break
	await lab.ticks(delay)
	lab.release_keys()
	var from := lab.local(truck)
	await lab.ticks(45)
	var drift := (lab.local(truck) - from).length()
	check.ok("angled transfer, release at +%d ticks stays aboard" % delay,
		p.alive and p.ground == truck and drift < 0.38 and p.surface_speed < 0.1, "drift %.3f m" % drift)
