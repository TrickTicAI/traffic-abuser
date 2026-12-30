## The vehicles of one road: spawns them, tells each who is ahead of it in its
## lane, and removes the ones that fell out of the world.
class_name Traffic
extends Node3D

const LEADER_INTERVAL := 6        # physics ticks between leader updates (20 times a second)
const LANE_TOLERANCE := 1.9       # metres sideways that still counts as "in my lane"
const FALL_LIMIT := 60.0          # metres below the road before a vehicle is removed

var road: Road
var vehicles: Array[Vehicle] = []
var focus_s := NAN                # the runner's distance along the road (the course sets it)
var rails_beyond := INF           # vehicles further than this from the runner ride on rails (see Vehicle)
var _tick := 0
var _plans := {}                  # vehicle instance id -> [plan array, next index]

func setup(p_road: Road) -> void:
	road = p_road

## Add a vehicle of `kind` in `lane`, `s` metres along the road, moving at `speed`.
func spawn(kind: String, lane: int, s: float, speed: float) -> Vehicle:
	var v := Vehicle.create(kind)
	v.name = "%s_%d_%d" % [kind, lane, roundi(s)]
	add_child(v)
	v.place(road, lane, s, speed)
	vehicles.append(v)
	return v

## Give a vehicle a plan: events it carries out as it passes distances along
## the road. {"at_s": 300, "speed": 12} sets its cruising speed; "lane": 2
## starts a lane change; "stop_at": 640 brakes it to a halt with its front at
## that distance; "wreck": true ends its driver; "spill": true cuts its cargo
## loose; "warn": true makes it signal trouble; "blind": true stops its driver
## seeing the vehicle ahead (it will run into it); "crash": 0.5 is a staged
## crash (a wreck that starts with that much yaw spin, rad/s).
func set_plan(v: Vehicle, plan: Array) -> void:
	if plan.is_empty():
		return
	var sorted := plan.duplicate(true)
	for i in sorted.size():
		sorted[i]["_i"] = i
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.at_s) < float(b.at_s) if float(a.at_s) != float(b.at_s) else int(a._i) < int(b._i))
	_plans[v.get_instance_id()] = [sorted, 0]

func _run_plans() -> void:
	for v in vehicles:
		if not is_instance_valid(v) or v.is_wreck:
			continue
		var entry: Array = _plans.get(v.get_instance_id(), [])
		if entry.is_empty():
			continue
		var plan: Array = entry[0]
		while int(entry[1]) < plan.size() and float(plan[entry[1]].at_s) <= v.s:
			var ev: Dictionary = plan[entry[1]]
			entry[1] = int(entry[1]) + 1
			if ev.has("speed"):
				v.cruise_speed = float(ev.speed)
			if ev.has("lane"):
				v.change_lane(int(ev.lane))
			if ev.has("stop_at"):
				v.stop_at = float(ev.stop_at)
			if ev.get("spill", false):
				v.spill_cargo()
			if ev.get("warn", false):
				v.warn()
			if ev.has("blind"):
				v.blind = bool(ev.blind)
			if ev.has("crash"):
				v.crash(float(ev.crash))
			if ev.get("wreck", false):
				v.wreck("event")

## Take one vehicle out of the traffic (far behind the player, gone up an
## exit). It is not counted as fallen or wrecked.
func remove(v: Vehicle) -> void:
	vehicles.erase(v)
	_plans.erase(v.get_instance_id())
	if is_instance_valid(v):
		v.queue_free()

func clear() -> void:
	for v in vehicles:
		if is_instance_valid(v):
			v.queue_free()
	vehicles.clear()
	_plans.clear()
	for c in get_children():
		c.queue_free()

func _physics_process(_dt: float) -> void:
	_tick += 1
	_run_plans()
	if _tick % LEADER_INTERVAL == 0:
		_update_leaders()

func _update_leaders() -> void:
	# Order along the road; ties keep spawn order, so runs repeat exactly
	# (Array.sort_custom is not stable on its own).
	var order: Array = []
	for i in vehicles.size():
		var v := vehicles[i]
		if not is_instance_valid(v):
			continue
		if v.global_position.y < road.path.point(v.s).y - FALL_LIMIT:
			v.queue_free()
			continue
		order.append([v.s, i, v])
	vehicles = vehicles.filter(func(v: Vehicle) -> bool: return is_instance_valid(v) and not v.is_queued_for_deletion())
	order = order.filter(func(e: Array) -> bool: return not (e[2] as Vehicle).is_queued_for_deletion())
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for i in order.size():
		var v: Vehicle = order[i][2]
		if v.is_wreck:
			continue
		# Release the wheels before the nose reaches a gap. A fallen
		# vehicle may pass beneath the far bank, where its station has
		# pavement again. Rails must never pull it up through the deck.
		v.on_rails = not is_nan(focus_s) and absf(v.s - focus_s) > rails_beyond and not v.hazard \
			and road.has_surface(v.s) and road.has_surface(v.s + v.half_length) and road.has_surface(v.s - v.half_length) \
			and absf(v.global_position.y - road.path.point(v.s).y) < Road.Deck.THICKNESS
		v.leader = null
		for j in range(i + 1, order.size()):
			var o: Vehicle = order[j][2]
			if o.s - v.s > 120.0:
				break
			if not o.sliding and (absf(o.side - v.lane_offset) < LANE_TOLERANCE or absf(o.side - v.side) < LANE_TOLERANCE):
				v.leader = o
				break
