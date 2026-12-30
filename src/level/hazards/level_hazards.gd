## The hazards of a level in the running game: one child per hazard of the
## plan (difficulty variant applied), the warnings on the road's gaps and
## ramps, and the physical side of exploding tankers.
##
## LevelRun makes it in build(), calls reset() from place() once the plan is
## back at a section's start, advance() every physics tick, and explode()
## when the plan says a fuel tanker went off. Every moving part follows the
## plan clock (`run.clock`), so a restart and a replay put it in the same
## place; nothing here waits, loads or keeps a timer of its own.
class_name LevelHazards
extends Node3D

## The runner came within Hazard.NEAR of a kill or throw volume while it was
## dangerous and got away (at most once per cycle or firing).
signal near_miss(hazard_id: String)
## A hazard killed ("kill") or threw ("throw") the runner.
signal struck(hazard_id: String, effect: String)

const SCRIPTS := {
	"low_gantry": preload("res://src/level/hazards/low_gantry.gd"),
	"barrier_arm": preload("res://src/level/hazards/barrier_arm.gd"),
	"roadblock": preload("res://src/level/hazards/roadblock.gd"),
	"crate_spill": preload("res://src/level/hazards/crate_spill.gd"),
	"falling_container": preload("res://src/level/hazards/falling_container.gd"),
	"fire_front": preload("res://src/level/hazards/fire_front.gd"),
	"tanker_blast": preload("res://src/level/hazards/tanker_blast.gd"),
	"traffic_stop": preload("res://src/level/hazards/traffic_stop.gd"),
	"load_spill": preload("res://src/level/hazards/load_spill.gd"),
	"runaway": preload("res://src/level/hazards/runaway.gd"),
	"booth_lamps": preload("res://src/level/hazards/booth_lamps.gd"),
	"head_on": preload("res://src/level/hazards/oncoming_marks.gd"),
	"wreck_pile": preload("res://src/level/hazards/oncoming_marks.gd"),
	"broadside": preload("res://src/level/hazards/oncoming_marks.gd"),
}
## A type that is not listed above is built by the script named after it in
## this folder when there is one, so a new hazard is a new file and no edit here.
const BY_NAME := "res://src/level/hazards/%s.gd"
const PLACEHOLDER := preload("res://src/level/hazards/placeholder.gd")
const ROAD_MARKS := preload("res://src/level/hazards/road_marks.gd")
const BLASTS := preload("res://src/level/hazards/blasts.gd")
const BOOST_PADS := preload("res://src/level/hazards/boost_pads.gd")

var run: LevelRun
## Hazard nodes in plan order.
var list: Array[Hazard] = []
## Types this game cannot build yet; each got a placeholder post.
var problems: Array[String] = []
var road_marks: Node3D
var blasts: Node3D
## Boost trucks' roof pads (signal boosted(vehicle_id)).
var boost_pads: Node3D
var _by_id := {}

static func create(p_run: LevelRun) -> LevelHazards:
	var hz := LevelHazards.new()
	hz.name = "Hazards"
	hz.run = p_run
	hz.add_to_group("hazards")        # the ability system tells this group about a Freeze
	for h: Dictionary in p_run.plan.hazards:
		var type := String(h.type)
		var script: GDScript = SCRIPTS.get(type, null)
		if script == null and ResourceLoader.exists(BY_NAME % type):
			script = load(BY_NAME % type) as GDScript
		if script == null:
			script = PLACEHOLDER
			hz.problems.append("hazard '%s': the game cannot build a %s yet; it shows a placeholder" % [h.id, type])
		var node := script.new() as Hazard
		hz.add_child(node)
		node.setup(hz, p_run, h)
		hz.list.append(node)
		hz._by_id[String(h.id)] = node
	hz.road_marks = ROAD_MARKS.new()
	hz.add_child(hz.road_marks)
	hz.road_marks.call("build", p_run)
	hz.blasts = BLASTS.new()
	hz.blasts.name = "Blasts"
	hz.blasts.set("run", p_run)
	hz.blasts.set("owner_hazards", hz)
	hz.add_child(hz.blasts)
	hz.boost_pads = BOOST_PADS.new()
	hz.boost_pads.name = "BoostPads"
	hz.boost_pads.set("run", p_run)
	hz.add_child(hz.boost_pads)
	return hz

## The Freeze pickup (Abilities calls this on every node in group "hazards"):
## while it is on the hazards' clock stands still, so every arm, beam cycle
## and falling thing stops where it is and goes on from there afterwards.
func set_frozen(on: bool) -> void:
	run.hazards_frozen = on

## Everything back to the plan's state at the current clock; loose things
## (crates, landed containers, fireballs) are removed or put back.
func reset() -> void:
	for h in list:
		h.reset()
	blasts.call("reset")
	boost_pads.call("reset")

func advance(player: Player, dt: float) -> void:
	for h in list:
		h.advance(player, dt)
	road_marks.call("advance")
	blasts.call("advance", player, dt)
	boost_pads.call("advance", player, dt)

func explode(vehicle_id: String, at: Vector3, _radius := 0.0) -> void:
	blasts.call("explode", vehicle_id, at)       # the reach is the ruling's: LevelCatalog.BLAST

func hazard(id: String) -> Node3D:
	return _by_id.get(id, null)
