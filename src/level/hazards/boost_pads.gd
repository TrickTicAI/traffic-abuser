## Boost trucks: a roof pad that throws the runner forward. Landing on the pad
## (from the air or from another vehicle) adds `pad_speed` m/s along the
## truck's heading, once per landing; it arms again when the runner has left
## the truck. The speed is ordinary over-speed on a surface: it bleeds at the
## player's own rate while they run on, and a jump carries all of it.
extends Node3D

## A pad fired under the runner: the truck's plan id.
signal boosted(vehicle_id: String)

var run: LevelRun
var _on: Object = null          # the vehicle the runner stood on last tick
var _used: Object = null        # the boost truck whose pad has fired for this landing

func advance(player: Player, _dt: float) -> void:
	if player == null or not is_instance_valid(player) or not player.alive:
		_on = null
		_used = null
		return
	var under: Object = player.ground if player.on_ground else null
	if under != _on:
		_on = under
		if under != _used:
			_used = null
	if not (under is Vehicle) or under == _used:
		return
	var truck := under as Vehicle
	var spec: Dictionary = LevelCatalog.VEHICLES.get(String(truck.get_meta("plan_kind", "")), {})
	if not spec.has("pad") or truck.is_wreck:
		return
	# The pad: [from, to, width], metres ahead of the truck's middle (its own -z).
	var pad: Array = spec.pad
	var local := truck.global_transform.affine_inverse() * player.global_position
	if -local.z < float(pad[0]) or -local.z > float(pad[1]) or absf(local.x) > float(pad[2]) * 0.5:
		return
	_used = truck
	var forward := -truck.global_transform.basis.z
	player.linear_velocity += Vector3(forward.x, 0.0, forward.z).normalized() * float(spec.pad_speed)
	boosted.emit(String(truck.get_meta("plan_id", "")))

func reset() -> void:
	_on = null
	_used = null
