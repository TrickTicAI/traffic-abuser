## One fuel tanker set off on purpose (hazard type `tanker_blast`). The plan
## picks the tanker and starts its fuse (LevelFire.fired); the strobe on the
## tank and the blast itself are the same as for every other fuel tanker
## (blasts.gd). This node only says, for the HUD, the bot and the sound, which
## tanker it is and when it goes.
extends Hazard

## The plan id of the tanker it set off ("" before it fires), and the plan time it blows at.
var tanker_id := ""
var blows_at := INF

func _pose() -> void:
	if run.sim == null:
		return
	if tanker_id == "":
		for e: Dictionary in run.sim.log:
			if String(e.what) == "strobe" and String(e.why) == "hazard %s" % id:
				tanker_id = String(e.id)
				blows_at = float(e.until)

func _reset() -> void:
	tanker_id = ""
	blows_at = INF

func _warning(_player: Player) -> bool:
	return tanker_id != "" and run.clock < blows_at
