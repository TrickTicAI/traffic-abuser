## Bare test roads for the vehicle tests (tests/vehicle): a straight, one arc
## and a straight, with its own Traffic, built without a level the way
## src/tracks.gd builds a road. Vehicles are spawned by their level kind
## (src/level/level_catalog.gd), so a `flatbed` is the empty deck and a
## `flatbed_crates` carries the strapped crates.
class_name BendRig
extends RefCounted

## Every built kind the level catalog drives (fuel_tanker is the tanker's
## model and physics, so it is the tanker here).
const KINDS: Array[String] = ["van", "flatbed", "flatbed_crates", "tanker", "carrier", "boost_truck", "sweeper"]
const ENTRY := 60.0               # metres of straight before the arc
const EXIT := 90.0                # ...and after it

var road: Road
var traffic: Traffic
var radius := 0.0
var arc := 0.0                    # degrees, + turns left

## A road at `origin` heading -Z: ENTRY m straight, an arc of `arc_deg`
## (+ left) at `p_radius` (the centre line's), EXIT m straight.
static func make(parent: Node, origin: Vector3, p_radius: float, arc_deg: float, lanes := 3) -> BendRig:
	var rig := BendRig.new()
	rig.radius = p_radius
	rig.arc = arc_deg
	var spec := [{"straight": ENTRY}]
	if p_radius > 0.0 and arc_deg != 0.0:
		spec.append({"arc": arc_deg, "radius": p_radius})
	spec.append({"straight": EXIT})
	var path := RoadPath.new(origin, 0.0, spec, "bend")
	rig.road = Road.new()
	rig.road.name = "Road"
	parent.add_child(rig.road)
	rig.road.setup(path, lanes)
	rig.traffic = Traffic.new()
	rig.traffic.name = "Traffic"
	parent.add_child(rig.traffic)
	rig.traffic.setup(rig.road)
	return rig

## Where the arc starts and ends along the road.
func arc_start() -> float:
	return ENTRY

func arc_end() -> float:
	return ENTRY + absf(deg_to_rad(arc)) * radius

## A vehicle of level kind `kind` in `lane`, its middle `s` along the road.
func spawn(kind: String, lane: int, s: float, speed: float) -> Vehicle:
	var entry: Dictionary = LevelCatalog.VEHICLES[kind]
	var v := traffic.spawn(String(entry.get("model", kind)), lane, s, speed)
	if not bool(entry.get("cargo", false)):
		v.clear_cargo()
	v.set_meta("level_kind", kind)
	return v

## How far apart two vehicles are (metres, 0 or less when they touch),
## measured between the boxes round their hulls (Hull.aabb: never smaller
## than the hull, so a clearance above 0 means the hulls do not touch):
## points along each box's sides and ends against the other box, both ways.
static func clearance(a: Vehicle, b: Vehicle) -> float:
	return minf(_one_way(a, b), _one_way(b, a))

static func _one_way(a: Vehicle, b: Vehicle) -> float:
	var box := a.hull.aabb
	var other := b.hull.aabb
	var half := other.size * 0.5
	var centre := other.position + half
	var to_b := b.global_transform.affine_inverse() * a.global_transform
	var best := INF
	var y := box.position.y + box.size.y * 0.5
	for x in [box.position.x, box.end.x]:
		var z := box.position.z
		while z <= box.end.z + 0.01:
			var d: Vector3 = (to_b * Vector3(x, y, z) - centre).abs() - half
			best = minf(best, Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0.0))
			z += 0.5
	return best
