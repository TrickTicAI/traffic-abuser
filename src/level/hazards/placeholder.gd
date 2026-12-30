## A hazard type the game cannot build yet (the catalog has it, marked
## `built: false`): a striped post beside its lanes with the type's name on
## it, so a level that uses one still loads and shows where it would be. It
## never hurts and never warns.
extends Hazard

func _build() -> void:
	var span := lane_span()
	var x := span.y + 0.6
	box(self, Vector3(0.4, 4.0, 0.4), Vector3(x, 2.0, 0.0), stripe_material())
	label(self, "%s (not built yet)" % type, Vector3(x, 4.6, 0.0))

func _warning(_player: Player) -> bool:
	return false
