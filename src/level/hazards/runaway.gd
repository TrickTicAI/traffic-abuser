## Runaway: a vehicle that does not brake for the queue ahead (LevelIncidents
## says which vehicle, when its horn starts and which queued vehicles it hits).
##
## Through the warning the runaway and the vehicles it will hit flash their
## hazard lights (the plan's `doom_t`, shown by LevelRun), and the runaway
## strobes white from its cab. At the impact, a runner standing on one of the
## vehicles it hits, or on the runaway itself, is thrown forward at `throw`
## m/s. The crash itself is the vehicles' own physics, along the road: every
## wreck of it is held on its lane's line (see _hold_in_lane), so the lanes
## beside it are not touched, whatever the speed of the traffic.
extends Hazard

## A wreck of the ram that is off its lane's line is brought back at this rate
## (1/s of the distance, at most HOLD_SPEED m/s), and one turned off the
## road's direction is turned back (1/s of the angle, at most HOLD_TURN rad/s).
const HOLD_GAIN := 6.0
const HOLD_SPEED := 4.0
const HOLD_TURN_GAIN := 5.0
const HOLD_TURN := 3.0
## Vehicles this far ahead of the runaway, in its lane, are part of the crash
## when they are wrecked (the queue it rams, and what the queue is pushed into).
const HOLD_AHEAD := 90.0
const HOLD_BEHIND := 12.0

var _thrown := false
var _strobe: Node3D = null
## Plan ids of the vehicles of the crash: the runaway and its lane's vehicles ahead of it at the horn.
var _crash: Array = []

func _reset() -> void:
	_thrown = false
	_strobe = null
	_crash = []

func advance(player: Player, dt: float) -> void:
	super(player, dt)
	if run.sim == null:
		return
	var st: Dictionary = run.sim.hazard_switch(id)
	if not st.has("impact_t"):
		return
	var rid := String(st.get("vehicle", ""))
	_hold_in_lane(rid)
	var body := run.body_of(rid)
	if body != null and (_strobe == null or not is_instance_valid(_strobe)) and not body.is_wreck:
		_strobe = _strobes(body)
	if _strobe != null and is_instance_valid(_strobe):
		_strobe.visible = state == "warn" and SignalPalette.blink(run.clock, 6.0)
	var hit := float(st.get("hit_t", -1.0)) >= 0.0 or (body != null and body.is_wreck)
	if not hit or _thrown:
		return
	_thrown = true
	if player == null or not is_instance_valid(player) or not player.alive or not player.on_ground:
		return
	var under := player.ground as Vehicle
	if under == null or not is_instance_valid(under):
		return
	var uid := String(under.get_meta("plan_id", ""))
	if uid == rid or (st.get("hit", []) as Array).has(uid):
		var fwd := run.road.path.forward(run.player_s)
		player.throw(fwd * float(params.throw) + Vector3.UP * 4.0, self)
		_struck["shunt"] = run.clock
		owner_hazards.struck.emit(id, "throw")

## The crash stays in its lane. A carrier at speed into standing vans would
## throw one across the road, where the next lane's queue runs into it: the
## lanes beside the crash are routes (1-3's queue to the wall), and no route
## may depend on where a free collision ends. So every wrecked vehicle of the
## crash keeps its own motion along the road and up and down (it is shoved,
## it rears, it rolls), and loses its motion across the road and its turn off
## the road's direction.
func _hold_in_lane(rid: String) -> void:
	if _crash.is_empty():
		var me := run.sim.find(rid)
		if me.is_empty():
			return
		var lane := run.def.lane_at(float(me.side))
		for v: Dictionary in run.sim.vehicles:
			var ahead := float(v.s) - float(me.s)
			if not v.has("up") and run.def.lane_at(float(v.side)) == lane and ahead > -HOLD_BEHIND and ahead < HOLD_AHEAD:
				_crash.append({"id": String(v.id), "line": run.def.lane_offset(float(lane))})
	for c: Dictionary in _crash:
		var body := run.body_of(String(c.id))
		if body == null or not is_instance_valid(body) or not body.is_wreck or body.sleeping:
			continue
		var right := run.road.path.right(body.s)
		var across := body.linear_velocity.dot(right)
		var want := clampf((float(c.line) - body.side) * HOLD_GAIN, -HOLD_SPEED, HOLD_SPEED)
		body.linear_velocity += right * (want - across)
		var along := run.road.path.forward(body.s)
		var nose := -body.global_transform.basis.z
		var flat := Vector2(nose.dot(along), nose.dot(right))
		if flat.length() > 0.3:           # (standing on its nose it has no direction to hold)
			var off := atan2(flat.y, flat.x)     # positive: its nose points to the right of the road's direction
			var w := body.angular_velocity
			w.y = clampf(off * HOLD_TURN_GAIN, -HOLD_TURN, HOLD_TURN)
			body.angular_velocity = w

## A white strobe bar over the cab and a glare ahead of it.
func _strobes(body: Vehicle) -> Node3D:
	var holder := Node3D.new()
	holder.name = "RunawayStrobe"
	var hull := body.hull.aabb
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.95, 0.9)
	mat.emission_energy_multiplier = 9.0
	box(holder, Vector3(hull.size.x * 0.8, 0.3, 0.3), Vector3(hull.get_center().x, hull.position.y + hull.size.y + 0.25, hull.position.z + 0.6), mat)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.95, 0.9)
	light.omni_range = 22.0
	light.light_energy = 5.0
	light.position = Vector3(hull.get_center().x, hull.position.y + 2.0, hull.position.z - 1.5)
	holder.add_child(light)
	body.add_child(holder)
	return holder

func _warning(_player: Player) -> bool:
	return state == "warn"
