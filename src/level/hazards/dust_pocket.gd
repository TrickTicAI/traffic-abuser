## A dust pocket: blown dust thick enough to close the view in to `see`
## metres while the runner is inside it (from `at` to `to`), easing in and out
## over EASE metres at its ends. It thickens the world's own fog (the look's
## Environment, src/look) and puts it back as it was when the runner leaves or
## the level restarts; nothing in src/look changes.
##
## What must still be read stays visible to `lamps` metres: amber lamps on
## every truck near the pocket (their own lights fog out), lane arrows painted
## through it, and the sand of the gust bands (wind_gust draws it without fog).
## Looks only: the plan and the bot read state, not the view.
extends Hazard

const EASE := 15.0
const DUST := Color(0.72, 0.56, 0.38)
const ARROW_EVERY := 20.0
const LAMP := Color(1.0, 0.55, 0.12)

## The fog each environment had before a pocket thickened it, and how thick
## each pocket wants it now: env instance id -> {env, density, colour, sky, want: {hazard id: 0..1}}.
static var _held := {}

var to := 0.0
var see := 70.0
var lamp_range := 120.0
var _lamp_mat: StandardMaterial3D
var _arrow_mat: StandardMaterial3D
var _env: Environment = null

func _build() -> void:
	to = float(params.get("to", float(data.at) + 100.0))
	see = float(params.get("see", 70.0))
	lamp_range = float(params.get("lamps", 120.0))
	_lamp_mat = flat_material(LAMP, 4.0).duplicate()
	_lamp_mat.disable_fog = true
	_arrow_mat = flat_material(Color(1.0, 0.9, 0.6), 1.5).duplicate()
	_arrow_mat.disable_fog = true
	# Lane arrows through the pocket, every ARROW_EVERY metres in each lane.
	var s := float(data.at)
	var holder := Node3D.new()
	holder.name = "Arrows"
	add_child(holder)
	while s <= to:
		for l in run.plan.lanes:
			var xf := transform.affine_inverse() * run.road.frame(s, run.plan.lane_offset(float(l + 1)))
			for part: Array in [[Vector3(0.25, 0.02, 3.0), Vector3(0.0, 0.03, 0.5)], [Vector3(1.4, 0.02, 0.3), Vector3(0.0, 0.03, -1.0)]]:
				var mi := box(holder, part[0], Vector3.ZERO, _arrow_mat)
				mi.transform = xf * Transform3D(Basis(), part[1])
				mi.visibility_range_end = lamp_range
		s += ARROW_EVERY

## 0 outside, 1 inside, easing at the ends: how thick the air is at road distance s.
func thickness(s: float) -> float:
	var a := float(data.at)
	if s < a - EASE or s > to + EASE:
		return 0.0
	if s < a:
		return (s - (a - EASE)) / EASE
	if s > to:
		return 1.0 - (s - to) / EASE
	return 1.0

## The exponential fog density that leaves 5 % of the light at `see` metres.
func density() -> float:
	return 3.0 / maxf(see, 1.0)

func advance(player: Player, dt: float) -> void:
	super.advance(player, dt)
	_mark_trucks()
	var want := 0.0
	if player != null and is_instance_valid(player):
		want = thickness(run.player_s)
	_thicken(want)

func _reset() -> void:
	_thicken(0.0)

func _exit_tree() -> void:
	_thicken(0.0)

## Lamps on the trucks near and in the pocket (once each), seen to `lamps` metres.
func _mark_trucks() -> void:
	for vid: String in run.bodies:
		var body := run.body_of(vid)
		if body == null or body.has_meta("dust_lamps") or body.has_meta("fixture"):
			continue
		if body.s < float(data.at) - lamp_range - 20.0 or body.s > to + 20.0:
			continue
		body.set_meta("dust_lamps", true)
		var box_aabb := body.hull.aabb
		var c := box_aabb.get_center()
		var h := box_aabb.size * 0.5
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var mi := MeshInstance3D.new()
				var mesh := BoxMesh.new()
				mesh.size = Vector3(0.35, 0.3, 0.12)
				mi.mesh = mesh
				mi.material_override = _lamp_mat
				mi.position = Vector3(c.x + x * (h.x - 0.25), box_aabb.end.y + 0.1, c.z + z * (h.z + 0.05))
				mi.visibility_range_end = lamp_range
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				body.add_child(mi)

func _environment() -> Environment:
	if _env != null:
		return _env
	var vp := get_viewport()
	if vp == null:
		return null
	var w := vp.find_world_3d()
	if w != null and w.environment != null:
		_env = w.environment
		return _env
	for n: Node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		if (n as WorldEnvironment).environment != null:
			_env = (n as WorldEnvironment).environment
	return _env

## This pocket's share of the dust; the thickest pocket decides the fog.
func _thicken(want: float) -> void:
	var env := _environment()
	if env == null:
		return
	var key := env.get_instance_id()
	if not _held.has(key):
		if want <= 0.0:
			return
		_held[key] = {"density": env.fog_density, "colour": env.fog_light_color, "sky": env.fog_sky_affect,
			"enabled": env.fog_enabled, "want": {}}
	var held: Dictionary = _held[key]
	(held.want as Dictionary)[id] = want
	var most := 0.0
	for k: String in held.want:
		most = maxf(most, float(held.want[k]))
	if most <= 0.0:
		env.fog_enabled = bool(held.enabled)
		env.fog_density = float(held.density)
		env.fog_light_color = held.colour
		env.fog_sky_affect = float(held.sky)
		_held.erase(key)
		return
	env.fog_enabled = true
	env.fog_density = lerpf(float(held.density), density(), most)
	env.fog_light_color = (held.colour as Color).lerp(DUST, most)
	env.fog_sky_affect = lerpf(float(held.sky), 1.0, most)
