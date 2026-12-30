## A steam jet (hazard type `steam_jet`, level 2-8 Dam Run's crest): a vent in
## the road of lanes[0] at `at`. On its cycle (period, active, phase) it
## bursts for `active` seconds; for `warn` seconds before, its crack glows and
## it hisses. A runner inside the burst's column (`radius` metres round the
## vent, up to `height` metres) is thrown straight up at `throw` m/s (once a
## burst). It never kills and never touches the traffic: trucks drive through
## the steam.
##
## The look: assets/models/w2_jet.glb (origin on the vent at road level;
## fx_glow shown while it warns, fx_jet and fx_spray while it bursts; volume
## jet_throw 2.4 x 14 x 2.4 m). Without it: a grate, a glowing crack and a
## white column of the same size.
extends Hazard

const STEAM := Color(0.95, 0.97, 1.0, 0.55)
const CRACK := Color(1.0, 0.5, 0.12)

var root: Node3D
var glow_part: Node3D
var jet_part: Node3D
var spray_part: Node3D
var _x := 0.0
var _runner: Player = null
var _was := "off"

func _build() -> void:
	_x = run.def.lane_offset(float(data.lanes[0])) if not (data.lanes as Array).is_empty() else 0.0
	root = Node3D.new()
	root.name = "Jet"
	root.position = Vector3(_x, 0.0, 0.0)
	add_child(root)
	var art := Hazard.model("w2_jet")
	if art != null:
		root.add_child(art)
		glow_part = art.find_child("fx_glow", true, false) as Node3D
		jet_part = art.find_child("fx_jet", true, false) as Node3D
		spray_part = art.find_child("fx_spray", true, false) as Node3D
	var r := float(params.radius)
	var h := float(params.height)
	if glow_part == null:
		box(root, Vector3(r * 1.6, 0.04, r * 1.6), Vector3(0.0, 0.02, 0.0), flat_material(GREY.darkened(0.4)))
		glow_part = box(root, Vector3(r * 1.8, 0.05, 0.25), Vector3(0.0, 0.04, 0.0), flat_material(CRACK, 6.0))
	if jet_part == null:
		jet_part = box(root, Vector3(r * 1.6, h, r * 1.6), Vector3(0.0, h * 0.5, 0.0), flat_material(STEAM, 0.6))
	for p: Node3D in [glow_part, jet_part, spray_part]:
		if p != null:
			p.visible = false

func _reset() -> void:
	_was = "off"

func _pose() -> void:
	var st := state
	if glow_part != null:
		glow_part.visible = st == "warn" or st == "active"
	if jet_part != null:
		jet_part.visible = st == "active"
	if spray_part != null:
		spray_part.visible = st == "active"
	if st != _was and st != "off":
		var a := Audio.shared()
		if a != null:
			a.play("hazard_warn" if st == "warn" else "steam_blast", {"at": root.global_position})
	_was = st

func _warning(player: Player) -> bool:
	_runner = player
	return state == "warn" or state == "active"

## The burst's column while it bursts: a throw to `throw` m/s straight up.
func volumes() -> Array:
	if state != "active":
		return []
	var r := float(params.radius)
	var up := float(params.throw)
	var vy := _runner.linear_velocity.y if _runner != null and is_instance_valid(_runner) else 0.0
	return [{"xform": root.global_transform, "box": AABB(Vector3(-r, 0.0, -r), Vector3(r * 2.0, float(params.height), r * 2.0)),
		"effect": "throw", "throw": Vector3(0.0, maxf(up - vy, 0.0), 0.0), "reason": "steam jet"}]
