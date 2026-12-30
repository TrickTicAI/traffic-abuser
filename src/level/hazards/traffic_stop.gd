## Traffic stop: the place the traffic in its lanes stops at (LevelIncidents
## works out who stops where; the vehicles' own drivers do the braking). It
## has no body of its own: a roadblock, a closed lane or a marshal is its own
## hazard. What it shows is the brake wave: every vehicle stopping for it, or
## standing in its queue, has its brake lights on.
extends Hazard

const LAMP_SIZE := Vector3(0.55, 0.3, 0.12)

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	if run.sim == null:
		return
	for pv: Dictionary in run.sim.vehicles:
		var body := run.body_of(String(pv.id))
		if body == null:
			continue
		var braking: bool = pv.has("queued") and not bool(pv.wreck)
		var lights := body.get_node_or_null("BrakeLights") as Node3D
		if lights == null:
			if not braking:
				continue
			lights = _brake_lights(body)
		lights.visible = braking

## Two red lamps and a glow at the rear of a vehicle.
func _brake_lights(body: Vehicle) -> Node3D:
	var lights := Node3D.new()
	lights.name = "BrakeLights"
	var hull := body.hull.aabb
	var c := hull.get_center()
	for sx: float in [-1.0, 1.0]:
		var lamp_box := box(lights, LAMP_SIZE, Vector3(c.x + sx * (hull.size.x * 0.5 - 0.45), hull.position.y + 1.25, hull.end.z + 0.07), lamp_material(LAMP_RED, true))
		lamp_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = LAMP_RED
	light.omni_range = 7.0
	light.light_energy = 1.6
	light.position = Vector3(c.x, hull.position.y + 1.3, hull.end.z + 0.8)
	lights.add_child(light)
	body.add_child(lights)
	return lights

func _warning(_player: Player) -> bool:
	return false
