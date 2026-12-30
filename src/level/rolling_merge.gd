## A row of trucks joining at speed from staggered positions. A merge is
## specified by when the truck reaches cruise speed and its final clearance
## from the preceding truck. Before that, the gap is still closing. Distances
## entered by a designer use document units, vehicle lengths stay physical.
extends RefCounted

var builder: LevelBuilder
var pace: float
var nose: float
var positions := {}
var arrivals := {}
var ramps := {}

func _init(b: LevelBuilder, speed: float, start: float) -> void:
	builder = b
	pace = speed
	nose = start

func add(id: String, kind: String, lane: int, time: float, gap := 6.4, approach := 4.0) -> LevelBuilder.FlowPart:
	var scale := LevelTuning.traffic()
	var length := float(LevelCatalog.vehicle(kind).length) / scale
	if time > 0:
		nose += length + LevelTuning.gap(gap) / scale
	positions[id] = nose - length * 0.5
	arrivals[id] = time
	# Work backwards from the nose at cruise speed. Acceleration starts
	# when the centre crosses the start of the speed zone.
	var delta := minf(pace - approach, time * LevelSim.ACCEL / scale)
	var ramp := LevelTuning.along(delta) / LevelSim.ACCEL
	ramps[id] = ramp
	var front := nose + delta * (time - ramp * 0.5)
	var truck := builder.vehicle(id, kind, lane, front, pace - delta)
	if delta > 0:
		var trigger := front - length * 0.5 + (pace - delta) * (time - ramp)
		truck.speed_zone(trigger, 3000, pace)
	return truck

func at(id: String, later := 0.0) -> float:
	return float(positions[id]) + pace * (float(arrivals[id]) + later)

func checkpoint(id: String, roof: String, later := 0.0) -> void:
	builder.section(id).at(at(roof, later)).time(float(arrivals[roof]) + later)
	builder.start_on(roof, 0)

## Position of the centre relative to the time the truck reaches cruise.
## For a point before the merge, account for the slower approach, both
## during the ramp and before its start.
func centre(id: String, later: float) -> float:
	var ramp := minf(maxf(-later, 0.0), float(ramps[id]))
	var delta := ramp * LevelSim.ACCEL / LevelTuning.traffic()
	return at(id, later) + delta * (-later - ramp * 0.5)

## Seconds relative to the merge when the centre crosses a given point.
## The movement preset scales bumper gaps and road distances differently.
## A gate after the merge on one preset can be inside the ramp on another.
func crossing_time(id: String, distance: float) -> float:
	if distance >= at(id):
		return (distance - at(id)) / pace
	# Invert the same monotone approach used for the trigger, once at build time.
	var lo := -float(arrivals[id])
	var hi := 0.0
	while hi - lo > 0.0001:
		var mid := (lo + hi) * 0.5
		if centre(id, mid) < distance:
			lo = mid
		else:
			hi = mid
	return hi

## Start the warning three seconds before the named roof passes the gate.
func scanner(id: String, roof: String, distance: float, lanes: Array, height: float, thick: float, road := "") -> void:
	var beam := builder.hazard(id, "laser").at(distance).lanes(lanes).cycle(60, 2.4).warn(2).starts_off() \
			.param("height", height).param("thick", thick)
	if road != "":
		beam.param("road", road)
	var trigger := centre(roof, crossing_time(roof, distance) - 3.0)
	builder.event(id + "_approach").when_vehicle_enters(roof, trigger, trigger + pace).hazard(id, "fire")
