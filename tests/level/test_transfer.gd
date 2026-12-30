## Both road changes in the dressed game. Count completed landings, even
## when the bot changes its target in flight. Plan geometry alone cannot
## prove it actually left the through road or got off a crossing in time.
extends "res://tests/level/bot_check.gd"

const FAST_LANE := "res://levels/w1/02_fast_lane.gd"
const SPILL := "res://levels/w1/03_spill.gd"

func _initialize() -> void:
	await process_frame
	for path: String in [FAST_LANE, SPILL]:
		var def := LevelBuilder.from_script(path)
		var plan := LevelPlan.make(def)
		var fast := path == FAST_LANE
		var facts := LevelRules.facts(LevelValidator.Run.new(plan))
		# Keep Fast Lane's original jumps through the tighter bend. Spill's
		# crossing must add to the old 13 hard moments and 10 open leaps.
		ok(facts.timeline.count >= (12 if fast else 14) and facts.leaps.size() >= (13 if fast else 11),
			"%s: %d hard moments, %d open leaps, %d vehicles" % [def.id(), facts.timeline.count, facts.leaps.size(), facts.count.met])
		var beam := "mail_scan" if fast else "seal_scan"
		var sample := {"crossed": false}
		var observe := _scan.bind(beam, sample)
		physics_frame.connect(observe)
		var r := await play(path, "standard", 1, LevelBot.FAST, "", true, 1, true)
		physics_frame.disconnect(observe)
		ok(sample.crossed, "feet cleared the active %s in midair: %s" % [beam, sample])
		ok(r.automated and r.finished and not r.stalled and r.time < r.par,
			"%s automated finish %.2f s, par %.1f, %d deaths" % [def.id(), r.time, r.par, r.deaths])
		ok(r.idle_ticks < 4 * 120, "%s longest standstill %.2f s on %s" % [def.id(), r.idle_ticks / 120.0, r.idle_roof])
		var jumps := _completed(r.log)
		if fast:
			_falls(plan, "harbour_lock", "hoist_tank#0")
			_lock(def, jumps)
		else:
			_falls(plan, "missing_apron", "wash_1#0")
			_falls(plan, "tow_cut", "tow#0")
			_shuttle(plan, jumps)
	# Seed 3 used to pass up the cab climb after the first spill, retreat
	# to the starting vans and stall at 545 m. Check the actual way out.
	if shipped_preset.preset == "faster":
		var run := await play(SPILL, "standard", 3, LevelBot.FAST, "", true, 1, true)
		ok(run.automated and run.finished and not run.stalled,
			"Spill seed 3 finished in %.2f s, stall %s" % [run.time, run.stall])
		ok(_completed(run.log).has("load_crew_2#0 to yard_1#0"),
			"Spill seed 3 leaves the unloaded flatbed for the yard tanker")
	done()

func _completed(log: Array) -> Dictionary:
	var jumps := {}
	var launch := {}
	var transfers := 0
	for e: Dictionary in log:
		match e.what:
			"takeoff":
				launch = e
			"missed", "death":
				launch = {}
			"landed":
				if launch.is_empty():
					continue
				var from_id := String(launch.from).get_slice("/", 0)
				var to_id := String(e.on).get_slice("/", 0)
				if from_id != to_id and from_id.contains("#") and to_id.contains("#"):
					var key := "%s to %s" % [from_id, to_id]
					jumps[key] = [launch, e]
					transfers += 1
					print("  %s at %.2f to %.2f s (%.1f to %.1f m)" % [key, launch.t, e.t, launch.s, e.s])
				launch = {}
	print("  %d completed vehicle changes" % transfers)
	return jumps

## Sample the live beam and runner. Either of two consecutive roof changes
## can carry the runner across it, depending on the take-off from the ramp.
func _scan(id: String, sample: Dictionary) -> void:
	if sample.crossed:
		return
	var game := root.get_node_or_null("Game") as Game
	if game == null or not game.course is LevelRun or game.player == null:
		return
	var run := game.course as LevelRun
	if run.hazards == null:
		return
	var laser := run.hazards.hazard(id) as Hazard
	if laser == null:
		return
	for volume: Dictionary in laser.volumes():
		var box: AABB = volume.box
		var feet: Vector3 = (volume.xform as Transform3D).affine_inverse() * game.player.global_position
		if feet.x < box.position.x or feet.x > box.end.x or feet.z < box.position.z or feet.z > box.end.z:
			continue
		sample.time = run.clock
		sample.clearance = feet.y - box.end.y
		sample.crossed = not game.player.on_ground and game.player.alive and feet.y > box.end.y

func _falls(plan: LevelPlan, gap: String, vehicle: String) -> void:
	var falls := {}
	for e: Dictionary in plan.live_trace().log:
		if e.what == "gone" and e.why == "fell into gap " + gap:
			falls[e.id] = e.t
	ok(falls.has(vehicle), "%s falls into %s at %.1f s in the plan (%d total falls)" % [
		vehicle, gap, falls.get(vehicle, -1.0), falls.size()])

func _lock(def: LevelDef, jumps: Dictionary) -> void:
	var gap := def.find_road("gaps", "harbour_lock")
	var drop: Array = jumps.get("lock_carrier#0 to quay_tank#0", [])
	ok(jumps.has("hoist_tank#0 to lock_load#0") and gap.to - gap.from > 140,
		"leave the doomed tanker for the upper road above %.1f m of water" % (gap.to - gap.from))
	# A load across this deck trapped the runner against the crates until
	# the flatbed wrecked. Check the actual exit as well as the entry.
	var arrival: Array = jumps.get("hoist_tank#0 to lock_load#0", [])
	var departure: Array = jumps.get("lock_load#0 to lock_pilot#0", [])
	ok(not arrival.is_empty() and not departure.is_empty()
			and departure[0].t - arrival[1].t < 3.5,
		"cross the open flatbed and launch for the pilot in under 3.5 s")
	ok(not drop.is_empty(), "leave the high carrier and land on the quay tanker")
	if not drop.is_empty():
		var path := def.road_path()
		var height := def.upper_road("lock_viaduct").height(drop[0].s)
		var angle := absf(rad_to_deg(path.heading(drop[1].s) - path.heading(drop[0].s)))
		ok(height >= 6 and angle >= 10, "roads %.1f m apart vertically and turn %.1f degrees during the jump" % [height, angle])

func _shuttle(plan: LevelPlan, jumps: Dictionary) -> void:
	var board: Array = jumps.get("tow#0 to dock_shuttle#0", [])
	var leave: Array = jumps.get("dock_shuttle#0 to outbound#0", [])
	ok(jumps.has("wash_1#0 to tow#0"), "cross the broken apron from the wash tanker")
	ok(not board.is_empty() and not leave.is_empty(), "board the crossing van and leave it for the outbound deck")
	if not board.is_empty() and not leave.is_empty():
		var ride := float(leave[0].t) - float(board[1].t)
		var crossing := LevelCrossing.find(plan.def, "quarantine")
		var stream: Dictionary = LevelCrossing.streams(crossing, plan.difficulty)[0]
		ok(ride > 0.5, "ride the van %.2f s across %.1f m before jumping left" % [ride, ride * stream.speed])
