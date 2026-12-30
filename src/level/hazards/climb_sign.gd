## Climb sign (level 2-7 Terraces): an amber up-arrow and a lamp hung on the
## rock face under a terrace's inner edge, above a kick line of the climbing
## dumps in the road below (`at`, lanes[0] a lane of that terrace). It faces
## the low road and the terrace above's drop, so the climb is announced from
## below and from before the split. The look is the `w2_climb_sign` model (by
## path), or a stand-in of its footprint: a 3 m arrow and a lamp. The lamp
## flashes while a climbing dump below it strobes or kicks within `reach` m.
## Nothing here can hurt: it is a sign.
extends Hazard

const AMBER := Color(1.0, 0.62, 0.08)

var _lamp: MeshInstance3D

func _build() -> void:
	var w := LevelCatalog.LANE_WIDTH
	# The terrace's inner paved edge, relative to the lane: toward the main road.
	var lane := int(data.lanes[0])
	var inward := 1.0 if lane < 1 else -1.0
	var edge := run.def.lane_offset(float(lane)) + inward * (w * 0.5 + Road.SHOULDER + 0.3)
	var holder := Node3D.new()
	holder.name = "Sign"
	# Under the deck, on the rock face, turned to face the low road (and up the road).
	holder.position = Vector3(edge, -3.2, 0.0)
	holder.rotation = Vector3(0.0, -inward * PI * 0.5, 0.0) if inward > 0.0 else Vector3(0.0, PI * 0.5, 0.0)
	add_child(holder)
	var art := model("w2_climb_sign")
	if art != null:
		holder.add_child(art)
	else:
		var lit := flat_material(AMBER, 2.5)
		# An up-arrow: a shaft and a head, 3 m tall, on a dark plate.
		box(holder, Vector3(2.6, 3.6, 0.15), Vector3(0.0, 0.0, -0.1), flat_material(Color(0.08, 0.07, 0.06)))
		box(holder, Vector3(0.7, 1.9, 0.1), Vector3(0.0, -0.6, 0.0), lit)
		box(holder, Vector3(2.0, 0.6, 0.1), Vector3(0.0, 0.55, 0.0), lit)
		box(holder, Vector3(1.2, 0.5, 0.1), Vector3(0.0, 1.05, 0.0), lit)
	_lamp = lamp(holder, Vector3(0.0, 2.3, 0.1), 0.7, AMBER)
	glow(holder, Vector3(0.0, 2.3, 1.0), AMBER, 20.0)

## Lit while a dump below strobes or kicks near this line; else a slow steady blink.
func _warning(_player: Player) -> bool:
	if run.sim == null:
		return false
	for v: Dictionary in run.sim.vehicles:
		if not v.has("bed") or absf(float(v.s) - float(data.at)) > float(params.reach):
			continue
		if LevelDump.strobing(v.bed, run.clock) or not LevelDump.kick_at(v.bed, run.clock).is_empty():
			return true
	return absf(ahead_of_runner()) <= float(params.sight) and fposmod(run.clock, 2.0) < 1.0
