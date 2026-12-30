## Plan positions advance continuously. The road wraps samples and the
## live driver compares positions modulo a lap, including across the seam.
class_name ArenaPlan
extends RefCounted

const VAN_LENGTH := 7.0
const ATTACKS := ["laser", "press", "pulse"]

class Loop extends RoadPath:
	func heading(s: float) -> float:
		return super.heading(fposmod(s, length))
	func point(s: float) -> Vector3:
		return super.point(fposmod(s, length))
	func grade(s: float) -> float:
		return super.grade(fposmod(s, length))
	func forward(s: float) -> Vector3:
		return super.forward(fposmod(s, length))
	func right(s: float) -> Vector3:
		return super.right(fposmod(s, length))
	func frame(s: float, side := 0.0) -> Transform3D:
		return super.frame(fposmod(s, length), side)

var path: RoadPath
var centre: Vector3
var radius: float
var stages: Array
var capacity: int
var recharge: int
var items: Array
var targets: Array
var forks := {}  # extra empty roofs alongside an item
var route: Array[String] = []
var roofs := {}
var pace: float
var hold: float

static func check(def: LevelDef, out: Array[String]) -> void:
	var a: Variant = def.data.arena
	if not a is Dictionary or not a.get("items") is Array or not a.get("targets") is Array \
			or not a.get("stages") is Array or not a.get("capacity") is float:
		out.append("arena: provide items, targets, stages and a capacity")
		return
	if a.items.is_empty() or a.targets.is_empty() or a.stages.is_empty() or a.capacity < 1 or a.capacity != floorf(a.capacity):
		out.append("arena: need items, targets, stages and positive whole capacity")
	var recharge: Variant = a.get("recharge", 1.0)
	if not recharge is float or recharge < 1 or recharge > a.capacity or recharge != floorf(recharge):
		out.append("arena: shield recharge must fit in one whole delivery")
	if not def.road().gaps.is_empty() or def.data.sections.size() != 1:
		out.append("arena: one continuous road section, with a checkpoint per stage")
	elif not a.stages.is_empty() and a.stages[0] is Dictionary and a.stages[0].get("start") != def.data.sections[0].start.get("flow"):
		out.append("arena: first stage must start on the section start")
	var degrees := 0.0
	var rise := 0.0
	var r := 0.0
	for p: Dictionary in def.road().pieces:
		if not p.has("arc") or float(p.arc) <= 0 or (r > 0 and float(p.radius) != r):
			out.append("arena: join left arcs of the same radius")
			return
		r = float(p.radius)
		degrees += float(p.arc)
		rise += float(p.get("rise", 0))
	if not is_equal_approx(degrees, 360.0) or not is_zero_approx(rise):
		out.append("arena: close the road at 360 degrees and the original elevation")
	var roles := []
	for key: Variant in a.items + a.targets:
		if not key is String or def.find("flows", str(key)).is_empty() or roles.has(key):
			out.append("arena: missing or duplicate roof role '%s'" % str(key))
		roles.append(key)
	var speed := -1.0
	for f: Dictionary in def.data.flows:
		if int(f.count) != 1 or f.kinds != ["van"] or float(f.speed) <= 0 or (speed > 0 and float(f.speed) != speed) \
				or float(f.jitter.speed) != 0 or float(f.jitter.gap) != 0 or not f.variants.is_empty() or not f.behaviours.is_empty() or bool(f.on_event) or bool(f.restart_only):
			out.append("arena: use individual vans at one constant positive speed")
		speed = float(f.speed)
	for stage: Variant in a.stages:
		if not stage is Dictionary or not a.targets.has(stage.get("start")) or not ATTACKS.has(stage.get("attack")) \
				or not stage.get("fork", false) is bool or (stage.get("fork", false) and stage.attack == "pulse") \
				or not stage.get("hp") is float or stage.hp <= 0 or stage.hp != floorf(stage.hp) \
				or not stage.get("warn") is float or stage.warn < LevelCatalog.WARN_FORCED_MOVE \
				or not stage.get("rest") is float or stage.rest < LevelCatalog.WARN_SIMPLE:
			out.append("arena: each stage needs a target start, whole health, known attack, full warning and recovery")

func _init(plan: LevelPlan) -> void:
	var a: Dictionary = plan.def.data.arena
	items = a.items
	targets = a.targets
	stages = a.stages
	capacity = int(a.capacity)
	recharge = int(a.get("recharge", 1))
	hold = LevelHold.hold_time(plan)
	var road := plan.def.road()
	path = Loop.new(plan.path.point(0), float(road.heading), road.pieces, road.id)
	radius = float(road.pieces[0].radius)
	centre = path.point(0) - path.right(0) * radius
	for f: Dictionary in plan.flows:
		var key := String(f.id)
		pace = plan.nominal_speed(f, 0)
		roofs[key] = {"s": plan.nominal_s(f, 0, 0, 0), "kind": plan.kind_of(f, 0),
			"lane": int(f.lane) - 1, "side": plan.lane_offset(f.lane), "v": pace}
		route.append(key)
	route.sort_custom(func(x: String, y: String) -> bool: return roofs[x].s < roofs[y].s)

	# Two side-by-side vans occupy a single step of the route. The
	# collector takes the item line. Its neighbour is an optional landing.
	for key in route.duplicate():
		if items.has(key) or targets.has(key):
			continue
		for item in items:
			if is_equal_approx(roofs[item].s, roofs[key].s):
				forks[key] = item
				route.erase(key)
				break

func after(key: String) -> String:
	return route[(route.find(forks.get(key, key)) + 1) % route.size()]

func position(key: String, time: float) -> float:
	return float(roofs[key].s) + pace * time

func spacing(key: String) -> float:
	return fposmod(float(roofs[after(key)].s) - float(roofs[key].s), path.length)

func findings(plan: LevelPlan) -> Array:
	var reach := []
	var traffic := []
	var leaps := 0
	var hard := 0
	var cluster := 0
	var largest := 0
	for k in route + route:
		cluster += 1 + forks.values().count(k)
		largest = maxi(largest, cluster)
		if spacing(k) - VAN_LENGTH > LevelRules.LINK:
			cluster = 0
	for key in route:
		var a: Dictionary = roofs[key]
		var b: Dictionary = roofs[after(key)].duplicate()
		var distance := spacing(key)
		b.s = float(a.s) + distance
		var transfer := LevelReach.transfer(a, b, LevelReach.run_speed(0), true)
		reach.append(LevelValidator._f(transfer.ok, "%s to %s: %s" % [key, after(key), transfer.needs]))
		traffic.append(LevelValidator._f(distance * (1.0 + minf(a.side, b.side) / radius) > VAN_LENGTH,
			"%s: %.1f m to next van on driving line" % [key, distance]))
		if distance - VAN_LENGTH >= LevelRules.OPEN_ROAD:
			leaps += 1
		if transfer.needs == "double jump":
			hard += 1
	for key: String in forks:
		var inner: Dictionary = roofs[key]
		var other: Dictionary = roofs[forks[key]]
		traffic.append(LevelValidator._f(absf(inner.side - other.side) >= LevelCatalog.LANE_WIDTH - 0.01,
			"%s has its own lane" % key))
		var prev := route[route.find(forks[key]) - 1]
		for pair in [[prev, key], [key, after(key)]]:
			var a: Dictionary = roofs[pair[0]]
			var b: Dictionary = roofs[pair[1]].duplicate()
			b.s = float(a.s) + spacing(pair[0])
			reach.append(LevelValidator._f(LevelReach.transfer(a, b, LevelReach.run_speed(0), true).ok,
				"Bypass %s to %s" % pair))
	var restart := []
	var warning := []
	for st: Dictionary in stages:
		var first_strike := maxf(ArenaFight.OPENING + float(st.warn), ArenaFight.SAFE_START)
		if st.get("fork", false):
			warning.append(LevelValidator._f(not forks.is_empty(), "Guarding a fork requires a second lane"))
		restart.append(LevelValidator._f(targets.has(st.start) and first_strike >= LevelValidator.RESTART_SAFE_TIME and hold + LevelCatalog.LEAVE_SIGNAL >= LevelValidator.RESTART_SAFE_TIME,
			"Fresh pack on %s with %d health" % [st.start, st.hp]))
		warning.append(LevelValidator._f(st.warn >= LevelCatalog.WARN_FORCED_MOVE, "%s locks on landing for %.1f s" % [st.attack, st.warn]))
	var shapes := LevelRules.shapes(plan.def)
	var rules := [
		LevelValidator._f(largest <= LevelRules.CLUSTER_MAX, "Largest cluster %d" % largest),
		LevelValidator._f(shapes.size() >= LevelRules.SHAPES_MIN, "Shapes %s" % str(shapes.keys())),
		LevelValidator._f(leaps >= LevelRules.LEAPS_MIN and hard >= LevelRules.HARD_MIN, "%d open transfers, %d doubles at Flow 0" % [leaps, hard])]
	return [[LevelValidator._f(not items.is_empty() and hold > 0, "Deliveries require transfers. Roof leaves after %.1f + %.1f s" % [hold, LevelCatalog.LEAVE_SIGNAL])],
		reach, warning, restart, traffic, [LevelValidator._f(plan.def.road().gaps.is_empty(), "Continuous deck under the orbit")], rules]
